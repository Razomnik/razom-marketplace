-- =====================================================================================
-- RAZOM · Teil 210: Timer in der Auftragskarte, der Kunde sieht dieselbe Zeit live (nur ansehen)
--   1. order_times: timer_status (idle = keine Zeile | running | paused | stopped), timer_started_at (UTC, Beginn des laufenden Abschnitts) und
--      timer_elapsed_seconds (gezählte Sekunden bis zum Beginn dieses Abschnitts, ohne Pausen). Ein Trigger berechnet sie aus Beginn, Pausen und Ende:
--      Anzeige = timer_elapsed_seconds + (jetzt - timer_started_at), auf allen Geräten gleich.
--   2. razom_time_act: zusätzlich „undo“ (aus Versehen gestartet, 10 Minuten); Pause und Fortsetzen melden sich über Realtime.
--   3. razom_my_times: Uhrzeit des Servers; für den Kunden während des Termins der vereinbarte Preis oder der Stundentarif (nur, wenn der Dolmetscher ihn zeigt).
--   4. orders_a210_timer: die Zeitspalten eines Auftrags ändert nur der zugewiesene Dolmetscher oder der Admin.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
alter table public.order_times add column if not exists timer_status text not null default 'running';
alter table public.order_times add column if not exists timer_started_at timestamptz;
alter table public.order_times add column if not exists timer_elapsed_seconds integer not null default 0;
alter table public.order_times drop constraint if exists order_times_t210_status;
alter table public.order_times add constraint order_times_t210_status check (timer_status in ('running', 'paused', 'stopped') and timer_elapsed_seconds >= 0);

create or replace function public.order_times_b210_state() returns trigger language plpgsql set search_path = public as $$
declare till timestamptz;
begin
  new.timer_status := case when new.actual_ended_at is not null then 'stopped' when new.paused_at is not null then 'paused' else 'running' end;
  -- Beginn des laufenden Abschnitts: das Ende der letzten Pause, sonst der Beginn des Termins
  till := coalesce(new.actual_ended_at, new.paused_at, greatest(new.actual_started_at, (select max((x ->> 1)::timestamptz) from jsonb_array_elements(new.pauses) x)));
  new.timer_started_at := case when new.timer_status = 'running' then till end;
  new.timer_elapsed_seconds := greatest(0, round(extract(epoch from till - new.actual_started_at) - coalesce((select sum(greatest(0, extract(epoch from
      least((x ->> 1)::timestamptz, till) - greatest((x ->> 0)::timestamptz, new.actual_started_at)))) from jsonb_array_elements(new.pauses) x), 0)));
  return new;
end $$;
revoke all on function public.order_times_b210_state() from public, anon, authenticated;
drop trigger if exists order_times_b210_state on public.order_times;
create trigger order_times_b210_state before insert or update on public.order_times for each row execute function public.order_times_b210_state();
update public.order_times set order_id = order_id;   -- vorhandene Zeilen berechnen

create or replace function public.razom_time_json(x public.order_times) returns jsonb language sql volatile set search_path = public as $$
  select (to_jsonb(x) - 'client_id' - 'translator_id') || jsonb_build_object('now', clock_timestamp()) $$;   -- Uhr des Servers für die Anzeige
revoke all on function public.razom_time_json(public.order_times) from public, anon, authenticated;

-- ---------- Dolmetscher: start | pause | resume | finish | undo ----------
create or replace function public.razom_time_act(p_order text, p_act text, p_at timestamptz default null, p_takt integer default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; x public.order_times; at timestamptz := date_trunc('second', coalesce(p_at, now())); tr uuid; cl uuid; old_end timestamptz; ps jsonb;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if p_act is null or p_act not in ('start', 'pause', 'resume', 'finish', 'undo') then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  select to_jsonb(y) into o from public.orders y where y.id::text = p_order for update;
  tr := nullif(o ->> 'translator_id', '')::uuid; cl := nullif(o ->> 'client_id', '')::uuid;
  if o is null or tr is null or not (tr = auth.uid() or (public.razom_is_admin() and public.razom_own_tr(tr))) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if o ->> 'status' is distinct from 'angenommen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if at > now() + interval '2 minutes' then return jsonb_build_object('ok', false, 'reason', 'future'); end if;
  at := least(at, now());
  select * into x from public.order_times where order_id = p_order for update;
  if x.order_id is null and p_act <> 'start' and o ->> 'timer_started_at' is not null and o ->> 'timer_stopped_at' is null then   -- Timer lief schon vor Teil 195
    insert into public.order_times (order_id, translator_id, client_id, actual_started_at) values (p_order, tr, cl, (o ->> 'timer_started_at')::timestamptz) returning * into x;
  end if;

  if p_act = 'start' then
    if x.order_id is not null then return jsonb_build_object('ok', x.actual_ended_at is null, 'reason', case when x.actual_ended_at is null then 'running' else 'ended' end, 'time', public.razom_time_json(x)); end if;
    if o ->> 'timer_started_at' is not null then return jsonb_build_object('ok', false, 'reason', case when o ->> 'timer_stopped_at' is null then 'running' else 'ended' end); end if;
    if coalesce(o ->> 'service_type', '') = 'written_doc' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
    if at < now() - interval '12 hours' then return jsonb_build_object('ok', false, 'reason', 'past'); end if;
    insert into public.order_times (order_id, translator_id, client_id, actual_started_at) values (p_order, tr, cl, at) returning * into x;
    perform public.razom_time_sync(x, p_takt);
    return jsonb_build_object('ok', true, 'time', public.razom_time_json(x));
  end if;

  if x.order_id is null then return jsonb_build_object('ok', false, 'reason', 'not_started'); end if;
  if p_act = 'undo' then   -- aus Versehen eingeschaltet: nur in den ersten 10 Minuten, der Kunde wird nicht gefragt
    if x.actual_ended_at is not null then return jsonb_build_object('ok', false, 'reason', 'ended', 'time', public.razom_time_json(x)); end if;
    if x.actual_started_at < now() - interval '10 minutes' then return jsonb_build_object('ok', false, 'reason', 'undo_late', 'time', public.razom_time_json(x)); end if;
    delete from public.order_times where order_id = p_order;
    perform set_config('razom.trusted', '1', true);
    update public.orders set timer_started_at = null, timer_stopped_at = null, actual_duration_minutes = null, billed_minutes = null, timer_takt = null where id::text = p_order;
    perform set_config('razom.trusted', '', true);
    return jsonb_build_object('ok', true);
  end if;
  if p_act in ('pause', 'resume') then
    if x.actual_ended_at is not null then return jsonb_build_object('ok', false, 'reason', 'ended', 'time', public.razom_time_json(x)); end if;
    at := greatest(at, x.actual_started_at, (select max((y ->> 1)::timestamptz) from jsonb_array_elements(x.pauses) y));
    if p_act = 'pause' and x.paused_at is null then
      if jsonb_array_length(x.pauses) >= 50 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
      update public.order_times set paused_at = at, updated_at = now() where order_id = p_order returning * into x;
    elsif p_act = 'resume' and x.paused_at is not null then
      update public.order_times set pauses = pauses || jsonb_build_array(jsonb_build_array(paused_at, greatest(at, paused_at))), paused_at = null, updated_at = now() where order_id = p_order returning * into x;
    end if;
    perform public.razom_time_sync(x);   -- meldet die Änderung über Realtime (orders) an den Kunden
    return jsonb_build_object('ok', true, 'time', public.razom_time_json(x));
  end if;

  -- finish
  if at < x.actual_started_at then return jsonb_build_object('ok', false, 'reason', 'before_start'); end if;
  if x.client_state in ('confirmed', 'differs', 'resolved') then return jsonb_build_object('ok', false, 'reason', 'answered', 'time', public.razom_time_json(x)); end if;
  old_end := x.actual_ended_at;
  if old_end is not distinct from at then return jsonb_build_object('ok', true, 'time', public.razom_time_json(x)); end if;   -- nachgereicht, schon da
  if old_end is null then ps := x.pauses || case when x.paused_at is not null then jsonb_build_array(jsonb_build_array(x.paused_at, greatest(now(), x.paused_at))) else '[]'::jsonb end; else ps := x.pauses; end if;
  update public.order_times set pauses = ps, paused_at = null, actual_ended_at = at, duration_minutes = public.razom_time_minutes(actual_started_at, at, ps), updated_at = now(),
         client_state = case when cl is null then 'none' else 'asked' end, asked_at = case when cl is null then null else now() end where order_id = p_order returning * into x;
  perform public.razom_time_sync(x, p_takt);
  if cl is not null then
    delete from public.order_notices where order_id = p_order and event = 'time_ask' and sent_at is null;
    perform public.razom_notice(p_order, cl, 'time_ask', jsonb_build_object('ended', x.actual_ended_at));
  end if;
  return jsonb_build_object('ok', true, 'time', public.razom_time_json(x));
end $$;

-- ---------- Tarif für die laufende Anzeige ----------
-- { fixed } = schon vereinbarter Preis; sonst { price, minutes, takt, min } = Preis je „minutes“ Minuten, Aufrundung auf „takt“, Mindestbetrag; null = nicht bekannt oder ausgeblendet
create or replace function public.razom_time_rate(p_order text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o jsonb; p jsonb; l public.price_list; s jsonb; f numeric; st integer; tk integer; m integer; tr uuid;
begin
  select to_jsonb(y) into o from public.orders y where y.id::text = p_order;
  if o is null then return null; end if;
  f := public.razom_fixed_total(o);
  if f > 0 then return jsonb_build_object('fixed', f); end if;
  tr := nullif(o ->> 'translator_id', '')::uuid;
  if tr is null or coalesce(o ->> 'service_type', 'oral_onsite') <> 'oral_onsite' then return null; end if;   -- Telefon / Video: eigener Preis je Anruf
  select to_jsonb(y) into p from public.profiles y where y.id = tr;
  select greatest(max(time_step_min), 1) into st from public.platform_settings;
  tk := greatest(coalesce((p ->> 'billing_takt')::integer, 15), coalesce(st, 1));
  if tr::text = coalesce(public.razom_default_tr(), '') then
    select * into l from public.price_list where key = 'begleitung' and active and client_visible and unit = 'hour' and price > 0;
    return case when l.key is not null then jsonb_build_object('price', l.price, 'minutes', 60, 'takt', tk, 'min', l.min_eur) end;
  end if;
  if not coalesce((p ->> 'hourly_rate')::numeric > 0, false) or not public.razom_pref_show(tr, 'price')
     or exists (select 1 from public.translator_pages g where g.owner_id = tr and g.published and not 'services_and_prices' = any (g.blocks)) then return null; end if;
  s := public.razom_rate_step(p -> 'custom_tariffs', 'l43_hour', (p ->> 'hourly_rate')::numeric);
  m := case s ->> 'unit' when 'minute' then 1 when 'interval_15' then 15 when 'interval_30' then 30 when 'interval_n' then (s ->> 'ul')::integer else 60 end;
  return jsonb_build_object('price', case when m = 60 then (p ->> 'hourly_rate')::numeric else (s ->> 'price')::numeric end, 'minutes', m, 'takt', tk, 'min', coalesce((
    select (e ->> 'minAmt')::numeric from jsonb_array_elements(case when jsonb_typeof(p -> 'custom_tariffs') = 'array' then p -> 'custom_tariffs' else '[]'::jsonb end) e
     where e ->> 'id' = 'l43_hour' and e ->> 'minAmt' ~ '^\d{1,6}(\.\d{1,4})?$' limit 1), 0));
end $$;
revoke all on function public.razom_time_rate(text) from public, anon, authenticated;

-- Eigene Termine der letzten 30 Tage, als Dolmetscher oder als Kunde
create or replace function public.razom_my_times() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(public.razom_time_json(x) || jsonb_build_object('role', case when x.client_id = auth.uid() then 'client' else 'translator' end)
      || case when x.client_id = auth.uid() and x.actual_ended_at is null then jsonb_build_object('rate', public.razom_time_rate(x.order_id)) else '{}'::jsonb end order by x.updated_at desc), '[]'::jsonb) from public.order_times x
   where auth.uid() is not null and x.updated_at > now() - interval '30 days' and (x.translator_id = auth.uid() or x.client_id = auth.uid() or (public.razom_is_admin() and public.razom_own_tr(x.translator_id))) $$;
revoke all on function public.razom_time_act(text, text, timestamptz, integer), public.razom_my_times() from public, anon;
grant execute on function public.razom_time_act(text, text, timestamptz, integer), public.razom_my_times() to authenticated, service_role;

-- ---------- Zeitspalten am Auftrag: nur der zugewiesene Dolmetscher oder der Admin ----------
create or replace function public.orders_a210_timer() returns trigger language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    if new.translator_id::text is distinct from me::text then
      new.timer_started_at := null; new.timer_stopped_at := null; new.actual_duration_minutes := null; new.billed_minutes := null; new.timer_takt := null;
    end if;
    return new;
  end if;
  if old.translator_id::text = me::text or row(new.timer_started_at, new.timer_stopped_at, new.actual_duration_minutes, new.billed_minutes, new.timer_takt)
       is not distinct from row(old.timer_started_at, old.timer_stopped_at, old.actual_duration_minutes, old.billed_minutes, old.timer_takt) then return new; end if;
  if new.translator_id is distinct from old.translator_id and new.timer_started_at is null then return new; end if;   -- neuer Dolmetscher, die Zeit beginnt von vorn
  new.timer_started_at := old.timer_started_at; new.timer_stopped_at := old.timer_stopped_at; new.actual_duration_minutes := old.actual_duration_minutes;
  new.billed_minutes := old.billed_minutes; new.timer_takt := old.timer_takt;
  return new;
end $$;
revoke all on function public.orders_a210_timer() from public, anon, authenticated;
drop trigger if exists orders_a210_timer on public.orders;
create trigger orders_a210_timer before insert or update on public.orders for each row execute function public.orders_a210_timer();

notify pgrst, 'reload schema';
