-- =====================================================================================
-- RAZOM · Teil 195: Zeiterfassung mit Pause, Bestätigung der Endzeit durch den Kunden, Ortsabgleich auf dem Gerät
--   1. orders: fehlende Spalten der Zeiterfassung aus Teil 22 (timer_stopped_at, billed_minutes, timer_takt). Ohne sie ging jedes „Stop“ verloren.
--   2. order_times: actual_started_at, Pausen, actual_ended_at, duration_minutes und die Antwort des Kunden. Schreiben nur über Funktionen:
--      razom_time_act (Dolmetscher), razom_time_answer (Kunde, auch über den Bot), razom_time_decide (Admin).
--      Weicht die Zeit des Kunden ab, wird nur markiert: keine Abzüge, keine Sperre. Bei hinterlegter Zahlung hält der vorhandene
--      Streitfall-Vermerk (orders.dispute_status) die Auszahlung an, bis RAZOM entschieden hat.
--   3. order_geo: Koordinaten der TERMINADRESSE (kommen aus dem Adressvorschlag, den der Kunde ohnehin auswählt). Der Standort des Dolmetschers
--      wird nie übertragen: Der Abgleich läuft auf seinem Gerät. Gelöscht beim Ende des Termins, spätestens zwei Tage danach.
--   4. platform_settings.geo_timer_on (Start: aus): erst nach Freigabe des Datenschutztextes 10ag einschalten.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
alter table public.orders add column if not exists timer_started_at timestamptz;
alter table public.orders add column if not exists timer_stopped_at timestamptz;
alter table public.orders add column if not exists actual_duration_minutes numeric;
alter table public.orders add column if not exists billed_minutes numeric;
alter table public.orders add column if not exists timer_takt numeric;
alter table public.platform_settings add column if not exists geo_timer_on boolean not null default false;
comment on column public.platform_settings.geo_timer_on is 'Teil 195: Timer mit Ortsabgleich und Koordinaten der Terminadresse; Abschnitt 10ag der Datenschutzerklärung erscheint nur, wenn eingeschaltet';

create table if not exists public.order_times (
  order_id          text primary key,
  translator_id     uuid references auth.users (id) on delete set null,
  client_id         uuid references auth.users (id) on delete set null,
  actual_started_at timestamptz not null,
  pauses            jsonb not null default '[]',
  paused_at         timestamptz,
  actual_ended_at   timestamptz,
  duration_minutes  integer,
  client_state      text not null default 'none' check (client_state in ('none', 'asked', 'confirmed', 'differs', 'resolved')),
  client_ended_at   timestamptz,
  client_note       text not null default '',
  asked_at          timestamptz,
  answered_at       timestamptz,
  decided_at        timestamptz,
  updated_at        timestamptz not null default now(),
  check (actual_ended_at is null or actual_ended_at >= actual_started_at)
);
comment on column public.order_times.pauses is 'Teil 195: abgeschlossene Pausen [[von, bis], …]; eine laufende Pause steht in paused_at';
create index if not exists order_times_t195_differs on public.order_times (answered_at) where client_state = 'differs';
alter table public.order_times enable row level security;   -- keine Policy: gelesen wird über razom_my_times
revoke all on public.order_times from public, anon, authenticated;
grant all on public.order_times to service_role;

create table if not exists public.order_geo (
  order_id   text primary key,
  lat        double precision not null check (lat between 47 and 56),
  lon        double precision not null check (lon between 5 and 16),
  created_at timestamptz not null default now()
);
alter table public.order_geo enable row level security;   -- keine Policy: nur über die Funktionen unten
revoke all on public.order_geo from public, anon, authenticated;
grant all on public.order_geo to service_role;

-- ---------- Rechnen ----------
-- Minuten zwischen Beginn und Ende ohne Pausen; Pausen nach dem Ende zählen nicht
create or replace function public.razom_time_minutes(p_start timestamptz, p_end timestamptz, p_pauses jsonb) returns integer
  language sql immutable set search_path = public as $$
  select greatest(1, round((extract(epoch from p_end - p_start) - coalesce((select sum(greatest(0, extract(epoch from least((x ->> 1)::timestamptz, p_end) - greatest((x ->> 0)::timestamptz, p_start))))
    from jsonb_array_elements(coalesce(p_pauses, '[]'::jsonb)) x), 0)) / 60))::integer $$;
revoke all on function public.razom_time_minutes(timestamptz, timestamptz, jsonb) from public, anon, authenticated;

create or replace function public.razom_time_json(x public.order_times) returns jsonb language sql stable set search_path = public as $$
  select to_jsonb(x) - 'client_id' - 'translator_id' $$;
revoke all on function public.razom_time_json(public.order_times) from public, anon, authenticated;

-- Beginn, Ende und Dauer zurück an den Auftrag (Teil 22): Belege und Ortsstatistik lesen dort
create or replace function public.razom_time_sync(x public.order_times, p_takt integer default null) returns void
  language plpgsql security definer set search_path = public as $$
declare st numeric;
begin
  select greatest(case when p_takt in (1, 15, 30, 60) then p_takt end, nullif(to_jsonb(o) ->> 'timer_takt', '')::numeric * (case when p_takt is null then 1 end), (select max(time_step_min) from public.platform_settings), 1)
    into st from public.orders o where o.id::text = x.order_id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set timer_started_at = x.actual_started_at, timer_stopped_at = x.actual_ended_at, actual_duration_minutes = x.duration_minutes,
         timer_takt = case when x.actual_ended_at is not null then st end, billed_minutes = case when x.actual_ended_at is not null then ceil(x.duration_minutes / st) * st end
   where id::text = x.order_id;
  perform set_config('razom.trusted', '', true);
end $$;
revoke all on function public.razom_time_sync(public.order_times, integer) from public, anon, authenticated;

-- ---------- Dolmetscher: start | pause | resume | finish ----------
-- p_at: Zeitpunkt auf dem Gerät (kein Netz im Amt: der Schritt wird nachgereicht). „finish“ darf die Endzeit korrigieren, solange der Kunde nicht geantwortet hat.
create or replace function public.razom_time_act(p_order text, p_act text, p_at timestamptz default null, p_takt integer default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; x public.order_times; at timestamptz := date_trunc('second', coalesce(p_at, now())); tr uuid; cl uuid; old_end timestamptz; ps jsonb;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if p_act is null or p_act not in ('start', 'pause', 'resume', 'finish') then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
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
  if p_act in ('pause', 'resume') then
    if x.actual_ended_at is not null then return jsonb_build_object('ok', false, 'reason', 'ended', 'time', public.razom_time_json(x)); end if;
    at := greatest(at, x.actual_started_at, (select max((y ->> 1)::timestamptz) from jsonb_array_elements(x.pauses) y));
    if p_act = 'pause' and x.paused_at is null then
      if jsonb_array_length(x.pauses) >= 50 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
      update public.order_times set paused_at = at, updated_at = now() where order_id = p_order returning * into x;
    elsif p_act = 'resume' and x.paused_at is not null then
      update public.order_times set pauses = pauses || jsonb_build_array(jsonb_build_array(paused_at, greatest(at, paused_at))), paused_at = null, updated_at = now() where order_id = p_order returning * into x;
    end if;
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
  delete from public.order_geo where order_id = p_order;
  if cl is not null then
    delete from public.order_notices where order_id = p_order and event = 'time_ask' and sent_at is null;
    perform public.razom_notice(p_order, cl, 'time_ask', jsonb_build_object('ended', x.actual_ended_at));
  end if;
  return jsonb_build_object('ok', true, 'time', public.razom_time_json(x));
end $$;

-- ---------- Kunde: Ja oder andere Uhrzeit ----------
-- p_seen = die Endzeit, die der Kunde gesehen hat. App: eigenes Konto. Bot: service_role mit p_client.
create or replace function public.razom_time_answer(p_order text, p_seen timestamptz, p_yes boolean, p_ended timestamptz default null, p_note text default '', p_client uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare x public.order_times; me uuid := coalesce(auth.uid(), p_client); at timestamptz := date_trunc('minute', p_ended);
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  perform 1 from public.orders where id::text = p_order for update;
  select * into x from public.order_times where order_id = p_order for update;
  if x.order_id is null or x.client_id is distinct from me or x.translator_id is not distinct from me then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if x.client_state <> 'asked' then return jsonb_build_object('ok', false, 'reason', 'answered', 'time', public.razom_time_json(x)); end if;
  if p_seen is distinct from x.actual_ended_at then return jsonb_build_object('ok', false, 'reason', 'changed', 'time', public.razom_time_json(x)); end if;   -- inzwischen korrigiert
  if p_yes is null or (not p_yes and (at is null or at < date_trunc('minute', x.actual_started_at) or at > now() + interval '2 minutes' or at > x.actual_ended_at + interval '12 hours')) then
    return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if not p_yes and at = date_trunc('minute', x.actual_ended_at) then p_yes := true; end if;   -- dieselbe Minute ist keine Abweichung
  update public.order_times set client_state = case when p_yes then 'confirmed' else 'differs' end, client_ended_at = case when p_yes then actual_ended_at else at end,
         client_note = case when p_yes then '' else left(btrim(coalesce(p_note, '')), 500) end, answered_at = now(), updated_at = now() where order_id = p_order returning * into x;
  if not p_yes then   -- nur bei hinterlegter Zahlung: die Auszahlung wartet auf die Prüfung
    perform set_config('razom.trusted', '1', true);
    update public.orders o set dispute_status = 'open', dispute_by = 'client', dispute_at = now(), dispute_note = 'Endzeit'
     where o.id::text = p_order and to_jsonb(o) ->> 'payment_status' = 'escrow_held' and o.dispute_status is distinct from 'open';
    perform set_config('razom.trusted', '', true);
  end if;
  return jsonb_build_object('ok', true, 'time', public.razom_time_json(x));
end $$;

-- Eigene Termine der letzten 30 Tage, als Dolmetscher oder als Kunde
create or replace function public.razom_my_times() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(public.razom_time_json(x) || jsonb_build_object('role', case when x.client_id = auth.uid() then 'client' else 'translator' end) order by x.updated_at desc), '[]'::jsonb) from public.order_times x
   where auth.uid() is not null and x.updated_at > now() - interval '30 days' and (x.translator_id = auth.uid() or x.client_id = auth.uid() or (public.razom_is_admin() and public.razom_own_tr(x.translator_id))) $$;

-- ---------- Admin ----------
create or replace function public.razom_time_reviews() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('order_id', x.order_id, 'date', o.order_date, 'client', coalesce(o.client_name, ''), 'translator', coalesce(p.full_name, ''), 'started', x.actual_started_at,
      'ended', x.actual_ended_at, 'client_ended', x.client_ended_at, 'note', x.client_note, 'minutes', x.duration_minutes, 'hold', coalesce(to_jsonb(o) ->> 'payment_status', '') = 'escrow_held') order by x.answered_at)
    from public.order_times x join public.orders o on o.id::text = x.order_id left join public.profiles p on p.id = x.translator_id where x.client_state = 'differs'), '[]'::jsonb);
end $$;

create or replace function public.razom_time_decide(p_order text, p_end timestamptz) returns jsonb language plpgsql security definer set search_path = public as $$
declare x public.order_times;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  perform 1 from public.orders where id::text = p_order for update;
  select * into x from public.order_times where order_id = p_order and client_state = 'differs' for update;
  if x.order_id is null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if p_end is null or p_end < x.actual_started_at or p_end > now() + interval '2 minutes' then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  update public.order_times set actual_ended_at = p_end, duration_minutes = public.razom_time_minutes(actual_started_at, p_end, pauses), client_state = 'resolved', decided_at = now(), updated_at = now()
   where order_id = p_order returning * into x;
  perform public.razom_time_sync(x);
  update public.orders set dispute_status = 'resolved' where id::text = p_order and dispute_status = 'open' and dispute_note = 'Endzeit';
  return jsonb_build_object('ok', true, 'time', public.razom_time_json(x));
end $$;

-- ---------- Adresse → Koordinaten ----------
create or replace function public.razom_geo_set(p_order text, p_lat double precision, p_lon double precision) returns jsonb language plpgsql security definer set search_path = public as $$
declare o jsonb;
begin
  if not exists (select 1 from public.platform_settings where geo_timer_on) then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  select to_jsonb(y) into o from public.orders y where y.id::text = p_order;
  if auth.uid() is null or o is null or not (o ->> 'client_id' = auth.uid()::text or public.razom_is_admin()) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if o ->> 'status' not in ('offen', 'awaiting_prepayment', 'angenommen') or coalesce(o ->> 'event_address', '') = '' or p_lat is null or p_lon is null or p_lat not between 47 and 56 or p_lon not between 5 and 16 then
    return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  insert into public.order_geo (order_id, lat, lon) values (p_order, p_lat, p_lon) on conflict (order_id) do update set lat = excluded.lat, lon = excluded.lon, created_at = now();
  return jsonb_build_object('ok', true);
end $$;

-- Dolmetscher: Punkte nur zu eigenen angenommenen Terminen von gestern bis morgen
create or replace function public.razom_timer_geo() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(g.order_id, jsonb_build_array(g.lat, g.lon)), '{}'::jsonb) from public.order_geo g join public.orders o on o.id::text = g.order_id
   where exists (select 1 from public.platform_settings where geo_timer_on) and o.status = 'angenommen' and o.translator_id is not null
     and (o.translator_id::text = auth.uid()::text or (public.razom_is_admin() and public.razom_own_tr(o.translator_id::text::uuid)))
     and abs(extract(epoch from public.razom_order_start(to_jsonb(o)) - now())) < 172800 $$;

revoke all on function public.razom_time_act(text, text, timestamptz, integer), public.razom_time_answer(text, timestamptz, boolean, timestamptz, text, uuid), public.razom_time_reviews(), public.razom_my_times(),
  public.razom_time_decide(text, timestamptz), public.razom_geo_set(text, double precision, double precision), public.razom_timer_geo() from public, anon;
grant execute on function public.razom_time_act(text, text, timestamptz, integer), public.razom_time_answer(text, timestamptz, boolean, timestamptz, text, uuid), public.razom_time_reviews(), public.razom_my_times(),
  public.razom_time_decide(text, timestamptz), public.razom_geo_set(text, double precision, double precision), public.razom_timer_geo() to authenticated, service_role;

-- ---------- Folgen am Auftrag ----------
create or replace function public.orders_zz195_time() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    delete from public.order_geo where order_id = old.id::text; delete from public.order_times where order_id = old.id::text; return null;
  end if;
  if new.event_address is distinct from old.event_address or new.status not in ('offen', 'awaiting_prepayment', 'angenommen') then delete from public.order_geo where order_id = new.id::text; end if;
  if new.status in ('offen', 'awaiting_prepayment', 'storniert') or new.translator_id is distinct from old.translator_id then   -- zurückgegeben oder abgesagt
    delete from public.order_times where order_id = new.id::text and actual_ended_at is null;
  elsif not public.razom_trusted() and ((new.timer_stopped_at is not null and old.timer_stopped_at is null) or new.status is distinct from old.status) then   -- über den alten Weg beendet (Abschlusscode, Leistung erbracht)
    update public.order_times t set pauses = z.ps, paused_at = null, actual_ended_at = z.e, duration_minutes = public.razom_time_minutes(t.actual_started_at, z.e, z.ps), updated_at = now()
      from (select y.order_id, greatest(coalesce(new.timer_stopped_at, now()), y.actual_started_at) e,
              y.pauses || case when y.paused_at is not null then jsonb_build_array(jsonb_build_array(y.paused_at, greatest(now(), y.paused_at))) else '[]'::jsonb end ps from public.order_times y) z
     where z.order_id = t.order_id and t.order_id = new.id::text and t.actual_ended_at is null;
  end if;
  return null;
end $$;
revoke all on function public.orders_zz195_time() from public, anon, authenticated;
drop trigger if exists orders_zz195_time on public.orders;
create trigger orders_zz195_time after update or delete on public.orders for each row execute function public.orders_zz195_time();

-- ---------- Nachricht, Auskunft, Löschung ----------
do $$
declare d text; a text;
begin
  select pg_get_constraintdef(oid) into d from pg_constraint where conname = 'order_notices_event_check' and conrelid = 'public.order_notices'::regclass;
  if d is null or position('ARRAY[' in d) = 0 then raise exception 'Teil 195: order_notices_event_check unerwartet'; end if;
  if position('time_ask' in d) = 0 then
    alter table public.order_notices drop constraint order_notices_event_check;
    execute 'alter table public.order_notices add constraint order_notices_event_check ' || regexp_replace(d, 'ARRAY\[', 'ARRAY[''time_ask''::text, ');
  end if;
  d := pg_get_functiondef('public.razom_retention_run()'::regprocedure);
  if position('order_geo' in d) = 0 then
    a := 'return jsonb_set(r, ''{deleted}''';
    if position(a in d) = 0 then raise exception 'Teil 195: razom_retention_run unerwartet'; end if;
    execute replace(d, a, 'delete from public.order_geo g where g.created_at < now() - interval ''1 day'' and not exists (select 1 from public.orders o where o.id::text = g.order_id'
      || ' and o.status in (''offen'', ''awaiting_prepayment'', ''angenommen'') and public.razom_order_start(to_jsonb(o)) > now() - interval ''1 day'');   -- Teil 195' || E'\n  ' || a);
  end if;
end $$;

-- umbenannt statt überschrieben: andere Teile dürfen sich davor oder dahinter einreihen
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t194()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t194; end if;
end $$;
create or replace function public.razom_my_data_export() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t194();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,order_times}', public.razom_rows('order_times', 'translator_id::text = $1 or client_id::text = $1', auth.uid()::text, array['translator_id', 'client_id']));
end $$;
revoke all on function public.razom_my_data_export(), public.razom_my_data_export_t194() from public, anon, authenticated;
grant execute on function public.razom_my_data_export() to authenticated;

create or replace function public.profiles_t195_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin update public.order_times set client_note = '' where client_id = new.id and client_note <> ''; return null; end $$;
revoke all on function public.profiles_t195_erase() from public, anon, authenticated;
drop trigger if exists profiles_t195_erase on public.profiles;
create trigger profiles_t195_erase after update of erased_at on public.profiles for each row when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t195_erase();

notify pgrst, 'reload schema';
