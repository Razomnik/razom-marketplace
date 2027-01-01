-- Teil 210: Zustand des Timers, Live-Ansicht des Kunden, Schreibrechte
\ir ../../supabase/migrations/20270101100210_teil210_timer_karte.sql
create or replace function pg_temp.t(n text, ok boolean) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FAIL 210 %', n; end if; raise notice 'ok   210 %', n; end $$;
\set K '''21000000-0000-0000-0000-000000000001'''
\set L '''21000000-0000-0000-0000-000000000004'''
\set U '''21000000-0000-0000-0000-000000000002'''
\set V '''21000000-0000-0000-0000-000000000003'''
insert into auth.users (id, email) values (:K, 'k210@x.de'), (:L, 'l210@x.de'), (:U, 'u210@x.de'), (:V, 'v210@x.de');
insert into public.profiles (id, email, full_name, role, is_verified) values (:K, 'k210@x.de', 'Kunde Timer', 'client', false), (:L, 'l210@x.de', 'Anderer Kunde', 'client', false),
  (:U, 'u210@x.de', 'Dolm Timer', 'translator', true), (:V, 'v210@x.de', 'Andere', 'translator', true);
update public.profiles set hourly_rate = 40, billing_takt = 15, custom_tariffs = '[{"id":"l43_hour","name":"Dolmetschen","unit":"interval_15","price":10,"minAmt":25}]' where id = :U;
insert into public.orders (id, client_id, client_name, status, translator_id, service_type, order_date, event_time, event_address)
  select 'z210-' || x, :K, 'K', 'angenommen', :U, 'oral_onsite', to_char(now() at time zone 'Europe/Berlin', 'YYYY-MM-DD'), '12:00', 'Musterweg 1, 71638 Ludwigsburg' from unnest(array['a', 'b', 'c']) x;
create temp table m210 as select date_trunc('second', now()) as j; grant select on m210 to authenticated;

set role authenticated; set request.jwt.claim.sub = :U;
select pg_temp.t('Start: läuft, ab Beginn, null Sekunden', r ->> 'timer_status' = 'running' and (r ->> 'timer_started_at')::timestamptz = (select j - interval '60 minutes' from m210) and (r ->> 'timer_elapsed_seconds')::int = 0)
  from (select public.razom_time_act('z210-a', 'start', (select j - interval '60 minutes' from m210), 15) -> 'time' r) q;
select pg_temp.t('Pause: 1200 Sekunden, kein laufender Abschnitt', r ->> 'timer_status' = 'paused' and r ->> 'timer_started_at' is null and (r ->> 'timer_elapsed_seconds')::int = 1200)
  from (select public.razom_time_act('z210-a', 'pause', (select j - interval '40 minutes' from m210)) -> 'time' r) q;
set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde sieht die Pause und den Tarif mit Mindestbetrag', x ->> 'timer_status' = 'paused' and (x ->> 'timer_elapsed_seconds')::int = 1200 and x ->> 'role' = 'client' and x ->> 'now' is not null
  and x -> 'rate' = '{"price": 10, "minutes": 15, "takt": 15, "min": 25}'::jsonb and not x ? 'translator_id') from (select public.razom_my_times() -> 0 x) q;
select pg_temp.t('Kunde bedient den Timer nicht', bool_and(public.razom_time_act('z210-a', a) ->> 'reason' = 'access')) from unnest(array['start', 'pause', 'resume', 'finish', 'undo']) a;
update public.orders set timer_started_at = now() - interval '9 hours', timer_stopped_at = now(), actual_duration_minutes = 1, billed_minutes = 1 where id in ('z210-a', 'z210-b');
do $$ begin update public.order_times set timer_elapsed_seconds = 1; raise exception 'FAIL direktes Schreiben'; exception when insufficient_privilege then null; end $$;
set request.jwt.claim.sub = :L; select pg_temp.t('Anderer Kunde sieht nichts', public.razom_my_times() = '[]');
set request.jwt.claim.sub = :V; select pg_temp.t('Anderer Dolmetscher sieht und ändert nichts', public.razom_my_times() = '[]' and public.razom_time_act('z210-a', 'resume') ->> 'reason' = 'access');
do $$ begin perform public.razom_time_rate('z210-a'); raise exception 'FAIL Tarif direkt'; exception when insufficient_privilege then null; end $$;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Direktes Schreiben des Kunden am Auftrag bleibt ohne Wirkung', (select timer_started_at = (select j - interval '60 minutes' from m210) and timer_stopped_at is null and billed_minutes is null from public.orders where id = 'z210-a')
  and (select timer_started_at is null and timer_stopped_at is null and actual_duration_minutes is null from public.orders where id = 'z210-b'));

set role authenticated; set request.jwt.claim.sub = :U;
select pg_temp.t('Weiter: neuer Abschnitt, Sekunden bleiben', r ->> 'timer_status' = 'running' and (r ->> 'timer_started_at')::timestamptz = (select j - interval '30 minutes' from m210) and (r ->> 'timer_elapsed_seconds')::int = 1200)
  from (select public.razom_time_act('z210-a', 'resume', (select j - interval '30 minutes' from m210)) -> 'time' r) q;
select pg_temp.t('Nach 10 Minuten kein Zurücksetzen', public.razom_time_act('z210-a', 'undo') ->> 'reason' = 'undo_late');
select pg_temp.t('Ende: 50 Minuten, gestoppt', r ->> 'timer_status' = 'stopped' and (r ->> 'timer_elapsed_seconds')::int = 3000 and (r ->> 'duration_minutes')::int = 50 and r ->> 'timer_started_at' is null)
  from (select public.razom_time_act('z210-a', 'finish', (select j from m210), 15) -> 'time' r) q;
select public.razom_time_act('z210-b', 'start');
select pg_temp.t('Aus Versehen gestartet: zurückgesetzt', (public.razom_time_act('z210-b', 'undo') ->> 'ok')::boolean);
select pg_temp.t('… und nicht mehr in der Liste', jsonb_array_length(public.razom_my_times()) = 1);
select pg_temp.t('Danach wieder startbar', (public.razom_time_act('z210-b', 'start') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Auftrag: 50 Minuten, berechnet 60; keine Frage an den Kunden für den zurückgesetzten', (select actual_duration_minutes = 50 and billed_minutes = 60 from public.orders where id = 'z210-a')
  and not exists (select 1 from public.order_notices where order_id = 'z210-b' and event = 'time_ask'));

-- ausgeblendeter Preis, vereinbarter Preis
select pg_temp.t('Vereinbarter Preis statt Tarif', public.razom_time_rate('z210-c') ->> 'price' = '10');
update public.orders set estimate_breakdown = '{"src":"l67","total":60}' where id = 'z210-c';
select pg_temp.t('Festpreis geht vor', public.razom_time_rate('z210-c') = '{"fixed": 60}'::jsonb);
insert into public.translator_pages (owner_id, published, blocks) values (:U, true, '{reviews}');
select pg_temp.t('Ausgeblendeter Preis bleibt ausgeblendet', public.razom_time_rate('z210-b') is null);
