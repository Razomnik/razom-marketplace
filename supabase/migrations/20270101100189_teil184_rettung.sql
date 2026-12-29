-- =====================================================================================
-- RAZOM · Teil 184: Persönliche Anfragen retten, Umgehung sichtbar machen
--   1. order_rescues: eine Zeile je persönlicher Anfrage, die nicht vorankommt. Der gewählte Dolmetscher antwortet nicht (Fenster
--      rescue_min, eilig rescue_urgent_min) oder lehnt ab. Der Kunde entscheidet: alle fragen, Zeit/Form ändern oder RAZOM suchen lassen.
--      Nichts geht von selbst an andere. Findet sich weiter niemand, wird daraus eine dringende Aufgabe für den Admin (task_at).
--   2. Lehnt ein selbst gewählter Dolmetscher ab, bleibt die Anfrage geschlossen, bis der Kunde entscheidet (vorher: gleich in die Börse).
--   3. rescue_notify (Start: aus): Nachricht an den Kunden über den Bot. leak_flags_on (Start: aus): ausgeblendete Kontakte im Chat vor der
--      Bestätigung kommen auch auf die Liste „Texte prüfen“. Beides erst nach Freigabe einschalten.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
alter table public.platform_settings add column if not exists rescue_min integer not null default 120;
alter table public.platform_settings add column if not exists rescue_urgent_min integer not null default 15;
alter table public.platform_settings add column if not exists rescue_notify boolean not null default false;
alter table public.platform_settings add column if not exists leak_flags_on boolean not null default false;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'platform_settings_t184_rescue') then
    alter table public.platform_settings add constraint platform_settings_t184_rescue check (rescue_min between 15 and 2880 and rescue_urgent_min between 5 and 720);
  end if;
end $$;

create table if not exists public.order_rescues (
  order_id    text primary key,
  chosen_id   uuid references auth.users (id) on delete set null,
  asked_at    timestamptz not null,
  reason      text check (reason in ('no_answer', 'declined')),
  offered_at  timestamptz,
  choice      text check (choice in ('all', 'team')),
  choice_at   timestamptz,
  changes     integer not null default 0,
  task_reason text check (task_reason in ('client_silent', 'client_team', 'no_offers')),
  task_at     timestamptz,
  outcome     text check (outcome in ('taken', 'cancelled', 'expired', 'admin')),
  closed_at   timestamptz,
  created_at  timestamptz not null default now()
);
create index if not exists order_rescues_t184_task on public.order_rescues (task_at) where closed_at is null;
alter table public.order_rescues enable row level security;
drop policy if exists order_rescues_t184_admin on public.order_rescues;
create policy order_rescues_t184_admin on public.order_rescues for select to authenticated using (public.razom_is_admin());
revoke all on public.order_rescues from public, anon, authenticated;
grant select on public.order_rescues to authenticated;
grant all on public.order_rescues to service_role;

-- order_date ist je nach Datenbankstand Text oder Datum, auch leer
create or replace function public.razom_rescue_day(p text) returns date language sql immutable set search_path = public as $$ select case when p ~ '^\d{4}-\d{2}-\d{2}' then left(p, 10)::date end $$;
revoke all on function public.razom_rescue_day(text) from public, anon, authenticated;
-- Wartezeit: eilig oder Termin in weniger als 24 Stunden → kurzes Fenster
create or replace function public.razom_rescue_window(o public.orders) returns interval language sql stable security definer set search_path = public as $$
  select make_interval(mins => case when to_jsonb(o) ->> 'is_urgent' = 'true' or coalesce((public.razom_rescue_day(o.order_date::text)::text || ' ' || case when left(o.event_time::text, 5) ~ '^([01]\d|2[0-3]):[0-5]\d$' then left(o.event_time::text, 5) else '23:59' end)::timestamp at time zone 'Europe/Berlin' < now() + interval '24 hours', false)
    then coalesce((select max(rescue_urgent_min) from public.platform_settings), 15) else coalesce((select max(rescue_min) from public.platform_settings), 120) end) from (select ($1).*) o $$;
revoke all on function public.razom_rescue_window(public.orders) from public, anon, authenticated;

-- wartet die Anfrage auf eine Entscheidung des Kunden oder auf RAZOM? Dann sieht sie niemand sonst.
create or replace function public.razom_rescue_held(p_order text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.order_rescues r where r.order_id = p_order and r.closed_at is null and ((r.reason = 'declined' and r.choice is null) or r.choice = 'team')) $$;
revoke all on function public.razom_rescue_held(text) from public, anon, authenticated;
do $$
declare d text; a text;
begin
  d := pg_get_functiondef('public.orders_b144_direct()'::regprocedure);
  if position('razom_rescue_held' in d) = 0 then
    a := 'if pref = '''' or (new.status = ''offen'' and old.status is distinct from ''offen'') then new.direct_request := false; end if;';
    if position(a in d) = 0 then raise exception 'Teil 184: orders_b144_direct unerwartet'; end if;
    execute replace(d, a, 'if (pref = '''' and not (new.status = ''offen'' and old.direct_request and new.direct_request and public.razom_rescue_held(new.id::text))) or (new.status = ''offen'' and old.status is distinct from ''offen'') then new.direct_request := false; end if;   -- Teil 184');
  end if;
end $$;

-- ---------- Ablauf ----------
create or replace function public.razom_rescue_sweep(p_client uuid default null) returns integer language plpgsql security definer set search_path = public as $$
declare n integer := 0; m integer; r record; bids boolean := to_regclass('public.offers') is not null;
begin
  -- 1. erledigt, abgesagt oder vorbei
  update public.order_rescues x set closed_at = now(), chosen_id = null, outcome = case when o.id is null or o.status = 'storniert' then 'cancelled' when o.translator_id is not null or o.status <> 'offen' then 'taken' else 'expired' end
    from public.order_rescues y left join public.orders o on o.id::text = y.order_id
   where x.order_id = y.order_id and x.closed_at is null and (p_client is null or o.client_id::text = p_client::text) and (o.id is null or o.status <> 'offen' or o.translator_id is not null or public.razom_rescue_day(o.order_date::text) < public.razom_berlin_today());
  -- 2. keine Antwort im Fenster
  for r in select o.id::text id, o.client_id, o.preferred_translator_id::text pref from public.orders o left join public.order_rescues x on x.order_id = o.id::text
            where o.status = 'offen' and o.direct_request and o.translator_id is null and o.preferred_translator_id is not null and o.preferred_translator_id::text is distinct from public.razom_default_tr()
              and (p_client is null or o.client_id::text = p_client::text) and o.created_at > now() - interval '60 days' and coalesce(public.razom_rescue_day(o.order_date::text) >= public.razom_berlin_today(), true)
              and x.reason is null and x.closed_at is null and coalesce(x.asked_at, o.created_at) + public.razom_rescue_window(o) < now() loop
    insert into public.order_rescues (order_id, chosen_id, asked_at, reason, offered_at) select r.id, r.pref::uuid, o.created_at, 'no_answer', now() from public.orders o where o.id::text = r.id
      on conflict (order_id) do update set reason = 'no_answer', offered_at = now(), chosen_id = excluded.chosen_id where order_rescues.reason is null;
    get diagnostics m = row_count; n := n + m; if m > 0 then perform public.razom_rescue_tell(r.id, r.client_id); end if;
  end loop;
  -- 3. niemand gefunden oder keine Entscheidung: Aufgabe für den Admin
  update public.order_rescues x set task_at = now(), task_reason = case when x.choice = 'all' then 'no_offers' else 'client_silent' end from public.orders o
   where o.id::text = x.order_id and x.closed_at is null and x.task_at is null and (p_client is null or o.client_id::text = p_client::text)
     and ((x.choice is null and x.offered_at + public.razom_rescue_window(o) < now()) or (x.choice = 'all' and x.choice_at + public.razom_rescue_window(o) < now() and not public.razom_rescue_bid(x.order_id)));
  return n;
end $$;
create or replace function public.razom_rescue_bid(p_order text) returns boolean language sql stable security definer set search_path = public as $$ select exists (select 1 from public.offers f where f.order_id::text = p_order and f.status = 'offen') $$;
create or replace function public.razom_rescue_tell(p_order text, p_client uuid) returns void language plpgsql security definer set search_path = public as $$
begin if exists (select 1 from public.platform_settings where rescue_notify) then perform public.razom_notice(p_order, p_client, 'rescue_ask', '{}'); end if; end $$;
revoke all on function public.razom_rescue_sweep(uuid), public.razom_rescue_bid(text), public.razom_rescue_tell(text, uuid) from public, anon, authenticated;
grant execute on function public.razom_rescue_sweep(uuid) to service_role;

alter table public.order_notices drop constraint if exists order_notices_event_check;
alter table public.order_notices add constraint order_notices_event_check check (event in ('prepay_ask', 'prepay_ok', 'prepay_paid', 'prepay_no', 'prepay_late', 'prepay_refund', 'returned',
  'price_ask', 'price_ok', 'price_yes', 'price_no', 'rescue_ask'));

-- Absage: Hat der Kunde diesen Dolmetscher selbst gewählt, entscheidet der Kunde, wie es weitergeht (egal, was der Dolmetscher angetippt hat)
do $$ begin
  if to_regprocedure('public.razom_request_decline_t144(text, text, text)') is null then alter function public.razom_request_decline(text, text, text) rename to razom_request_decline_t144; end if;
end $$;
revoke all on function public.razom_request_decline_t144(text, text, text) from public, anon, authenticated;
create or replace function public.razom_request_decline(p_order text, p_mode text, p_message text default '') returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.orders; msg text := left(btrim(coalesce(p_message, '')), 500);
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into o from public.orders where id::text = p_order for update;
  if o.id is null or o.status is distinct from 'offen' or o.translator_id is not null or o.client_id is null or not coalesce(o.direct_request, false)
     or o.preferred_translator_id::text is distinct from auth.uid()::text or auth.uid()::text = coalesce(public.razom_default_tr(), '') then return public.razom_request_decline_t144(p_order, p_mode, p_message); end if;
  if coalesce(p_mode, '') not in ('market', 'cancel') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if msg <> '' then insert into public.messages (order_id, sender_id, sender_role, content) values (o.id, auth.uid(), 'translator', msg); end if;
  update public.offers set status = 'zurueckgezogen' where order_id::text = p_order and translator_id = auth.uid() and status = 'offen';
  insert into public.order_rescues (order_id, chosen_id, asked_at, reason, offered_at) values (p_order, auth.uid(), o.created_at, 'declined', now())
    on conflict (order_id) do update set reason = 'declined', offered_at = now(), chosen_id = excluded.chosen_id, choice = null, choice_at = null, task_at = null, task_reason = null, closed_at = null, outcome = null;
  perform set_config('razom.trusted', '1', true);
  update public.orders set preferred_translator_id = null, declined_by = (case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) || to_jsonb(auth.uid()::text) where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  perform public.razom_rescue_tell(p_order, o.client_id);
  return jsonb_build_object('ok', true, 'mode', 'client');
end $$;
revoke all on function public.razom_request_decline(text, text, text) from public, anon;
grant execute on function public.razom_request_decline(text, text, text) to authenticated;

-- ---------- Kunde ----------
create or replace function public.razom_my_rescues() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return '[]'; end if;
  perform public.razom_rescue_sweep(auth.uid());
  return coalesce((select jsonb_agg(jsonb_build_object('order_id', x.order_id, 'reason', x.reason, 'choice', x.choice, 'chosen_id', x.chosen_id)) from public.order_rescues x join public.orders o on o.id::text = x.order_id
    where o.client_id::text = auth.uid()::text and x.closed_at is null and x.reason is not null), '[]');
end $$;
-- p_choice: all | team | change (mit p_date, p_time, p_phone)
create or replace function public.razom_rescue_choose(p_order text, p_choice text, p_date text default '', p_time text default '', p_phone boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.orders; x public.order_rescues; def text := coalesce(public.razom_default_tr(), ''); d date; bd jsonb;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into o from public.orders where id::text = p_order and client_id::text = auth.uid()::text for update;
  select * into x from public.order_rescues where order_id = p_order and closed_at is null and reason is not null for update;
  if o.id is null or x.order_id is null or o.status <> 'offen' or o.translator_id is not null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if p_choice = 'change' then
    if coalesce(p_date, '') !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(p_time, '') !~ '^([01]\d|2[0-3]):[0-5]\d$' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    begin d := p_date::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'invalid'); end;
    if d < public.razom_berlin_today() or d > public.razom_berlin_today() + 730 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    if x.chosen_id is null or x.choice is not null or x.changes >= 5 then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
    bd := coalesce(to_jsonb(o) -> 'estimate_breakdown', '{}'); if jsonb_typeof(bd) <> 'object' then bd := '{}'; end if;
    -- die Zeile zuerst: Danach gilt die Anfrage nicht mehr als „wartet auf den Kunden“
    update public.order_rescues set asked_at = now(), reason = null, offered_at = null, task_at = null, task_reason = null, changes = changes + 1 where order_id = p_order;
    perform set_config('razom.trusted', '1', true);
    o := jsonb_populate_record(o, jsonb_build_object('order_date', d, 'event_time', p_time));
    update public.orders set order_date = o.order_date, event_time = o.event_time, preferred_translator_id = x.chosen_id, direct_request = true, passed_on_at = null,
        declined_by = coalesce((select jsonb_agg(e) from jsonb_array_elements(case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) e where e #>> '{}' <> x.chosen_id::text), '[]') where id::text = p_order;
    if p_phone and o.service_type = 'oral_onsite' then   -- Fahrt und Betrag gelten nicht mehr, den Preis nennt RAZOM bzw. der Dolmetscher neu
      update public.orders set service_type = 'oral_phone', event_address = 'Remote / Telefon', estimate_min = null, estimate_max = null,
        estimate_breakdown = jsonb_build_object('src', bd ->> 'src', 'pending', true) || case when bd ? 'files' then jsonb_build_object('files', bd -> 'files') else '{}' end where id::text = p_order;
    end if;
    perform set_config('razom.trusted', '', true);
    return jsonb_build_object('ok', true, 'choice', 'change');
  elsif p_choice in ('all', 'team') then
    update public.order_rescues set choice = p_choice, choice_at = now(), task_at = case when p_choice = 'team' then now() end, task_reason = case when p_choice = 'team' then 'client_team' end where order_id = p_order;
    perform set_config('razom.trusted', '1', true);
    if p_choice = 'all' then update public.orders set preferred_translator_id = null, direct_request = false, passed_on_at = now() where id::text = p_order;
    else update public.orders set preferred_translator_id = nullif(def, '')::uuid, direct_request = true, passed_on_at = now() where id::text = p_order; end if;
    perform set_config('razom.trusted', '', true);
    return jsonb_build_object('ok', true, 'choice', p_choice);
  end if;
  return jsonb_build_object('ok', false, 'reason', 'invalid');
end $$;
-- früher Knopf „Für alle freigeben“ (Teil 144/178): gleiche Wirkung wie bisher, auch nach einer Absage, und die Zeile läuft mit
create or replace function public.razom_request_release(p_order text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not exists (select 1 from public.orders where id::text = p_order and client_id::text = auth.uid()::text and status = 'offen' and translator_id is null and direct_request) then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  insert into public.order_rescues (order_id, chosen_id, asked_at, choice, choice_at) select p_order, case when preferred_translator_id::text is distinct from public.razom_default_tr() then preferred_translator_id end, created_at, 'all', now() from public.orders where id::text = p_order
    on conflict (order_id) do update set choice = 'all', choice_at = now(), task_at = null, task_reason = null;
  perform set_config('razom.trusted', '1', true);
  update public.orders set preferred_translator_id = null, direct_request = false, passed_on_at = now() where id::text = p_order and client_id::text = auth.uid()::text and status = 'offen' and translator_id is null and direct_request;
  get diagnostics n = row_count;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', n = 1, 'reason', case when n = 1 then '' else 'state' end);
end $$;

-- ---------- Admin ----------
create or replace function public.razom_rescue_list() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  perform public.razom_rescue_sweep();
  return jsonb_build_object('ok', true,
    'tasks', coalesce((select jsonb_agg(jsonb_build_object('order_id', x.order_id, 'reason', x.reason, 'task_reason', x.task_reason, 'task_at', x.task_at, 'chosen', coalesce(p.full_name, ''), 'date', o.order_date, 'time', left(o.event_time::text, 5), 'language', o.language, 'client', coalesce(o.client_name, ''))
        order by o.order_date::text nulls last, o.event_time::text) from public.order_rescues x join public.orders o on o.id::text = x.order_id left join public.profiles p on p.id = x.chosen_id where x.closed_at is null and x.task_at is not null), '[]'),
    'stats', (select jsonb_build_object('no_answer', count(*) filter (where reason = 'no_answer'), 'declined', count(*) filter (where reason = 'declined'), 'no_offers', count(*) filter (where task_reason = 'no_offers'), 'client_silent', count(*) filter (where task_reason = 'client_silent'),
        'client_team', count(*) filter (where task_reason = 'client_team'), 'taken', count(*) filter (where outcome = 'taken'), 'lost', count(*) filter (where outcome in ('cancelled', 'expired'))) from public.order_rescues where created_at > now() - interval '90 days'));
end $$;
create or replace function public.razom_rescue_done(p_order text) returns jsonb language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  update public.order_rescues set closed_at = now(), outcome = 'admin', chosen_id = null where order_id = p_order and closed_at is null and task_at is not null and (choice is not null or reason <> 'declined'); get diagnostics n = row_count;
  return jsonb_build_object('ok', n = 1, 'reason', case when n = 1 then '' else 'state' end);
end $$;
revoke all on function public.razom_my_rescues(), public.razom_rescue_choose(text, text, text, text, boolean), public.razom_request_release(text), public.razom_rescue_list(), public.razom_rescue_done(text) from public, anon;
grant execute on function public.razom_my_rescues(), public.razom_rescue_choose(text, text, text, text, boolean), public.razom_request_release(text), public.razom_rescue_list(), public.razom_rescue_done(text) to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-rescue-sweep', '*/5 * * * *', $job$ select public.razom_rescue_sweep(); $job$);
    perform cron.schedule('razom-rescue-cleanup', '55 3 * * *', $job$ delete from public.order_rescues where created_at < now() - interval '1 year'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 184: Zeitplan nicht angelegt (%).', sqlerrm; end $$;

-- ---------- Umgehung: auch Ausgeblendetes auf die Liste (Schalter leak_flags_on) ----------
create or replace function public.razom_text_leaks(p text) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_agg(distinct jsonb_build_object('type', case when m.x[1] = 'Text' then 'off_platform_payment' else 'contact_leakage' end, 'fragment', '[' || m.x[1] || ' ausgeblendet]'))
    from regexp_matches(coalesce(p, ''), '\[(Kontakt|Link|Nummer|Text) ausgeblendet\]', 'g') m(x) where exists (select 1 from public.platform_settings where leak_flags_on)), '[]'::jsonb) $$;
revoke all on function public.razom_text_leaks(text) from public, anon, authenticated;
do $$
declare d text; a text;
begin
  d := pg_get_functiondef('public.razom_text160_after()'::regprocedure);
  if position('razom_text_leaks' in d) = 0 then
    a := 'and public.razom_text_hits(j ->> k) <> ''[]'' then'; if position(a in d) = 0 then raise exception 'Teil 184: razom_text160_after unerwartet'; end if;
    execute replace(d, a, 'and (public.razom_text_hits(j ->> k) <> ''[]'' or (src = ''message'' and public.razom_text_leaks(j ->> k) <> ''[]'')) then');
  end if;
  d := pg_get_functiondef('public.razom_text_reviews(boolean)'::regprocedure);
  if position('razom_text_leaks' in d) = 0 then
    a := 'h := public.razom_text_hits(txt);'; if position(a in d) = 0 then raise exception 'Teil 184: razom_text_reviews unerwartet'; end if;
    execute replace(d, a, 'h := public.razom_text_hits(txt) || case when r.source = ''message'' then public.razom_text_leaks(txt) else ''[]''::jsonb end;');
  end if;
end $$;

notify pgrst, 'reload schema';
