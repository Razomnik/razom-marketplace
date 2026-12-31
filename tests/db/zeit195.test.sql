-- Teil 195: Zeiterfassung mit Pause, Bestätigung durch den Kunden, Koordinaten der Terminadresse
create or replace function pg_temp.t(n text, ok boolean) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FAIL 195 %', n; end if; raise notice 'ok   195 %', n; end $$;
\set K '''19500000-0000-0000-0000-000000000001'''
\set U '''19500000-0000-0000-0000-000000000002'''
\set V '''19500000-0000-0000-0000-000000000003'''
\set N '''00000000-0000-0000-0000-0000000000ad'''
insert into auth.users (id, email) values (:K, 'k195@x.de'), (:U, 'u195@x.de'), (:V, 'v195@x.de');
insert into public.profiles (id, email, full_name, role, is_verified) values (:K, 'k195@x.de', 'Kunde Zeit', 'client', false), (:U, 'u195@x.de', 'Dolm Zeit', 'translator', true), (:V, 'v195@x.de', 'Andere', 'translator', true);
insert into public.orders (id, client_id, client_name, status, translator_id, service_type, order_date, event_time, event_address) values
  ('z195-a', :K, 'K', 'angenommen', :U, 'oral_onsite', to_char(now() at time zone 'Europe/Berlin', 'YYYY-MM-DD'), '12:00', 'Musterweg 1, 71638 Ludwigsburg'),
  ('z195-b', :K, 'K', 'angenommen', :U, 'oral_onsite', to_char(now() at time zone 'Europe/Berlin', 'YYYY-MM-DD'), '12:00', 'Musterweg 2, 71638 Ludwigsburg'),
  ('z195-c', :K, 'K', 'angenommen', :U, 'oral_onsite', to_char(now() at time zone 'Europe/Berlin', 'YYYY-MM-DD'), '12:00', 'Musterweg 3, 71638 Ludwigsburg'),
  ('z195-d', :K, 'K', 'angenommen', :U, 'oral_onsite', to_char(now() at time zone 'Europe/Berlin', 'YYYY-MM-DD'), '12:00', 'Musterweg 4, 71638 Ludwigsburg'),
  ('z195-e', :K, 'K', 'angenommen', :U, 'oral_onsite', to_char(now() at time zone 'Europe/Berlin', 'YYYY-MM-DD'), '12:00', 'Musterweg 5, 71638 Ludwigsburg');
create temp table m195 as select date_trunc('second', now()) as j; grant select on m195 to authenticated;

set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Koordinaten bei ausgeschaltetem Schalter abgelehnt', public.razom_geo_set('z195-a', 48.9, 9.19) ->> 'reason' = 'off');
set request.jwt.claim.sub = :N; update public.platform_settings set geo_timer_on = true;
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde speichert den Punkt seiner Adresse', (public.razom_geo_set('z195-a', 48.9, 9.19) ->> 'ok')::boolean and (public.razom_geo_set('z195-b', 48.9, 9.19) ->> 'ok')::boolean);
select pg_temp.t('Punkt außerhalb Deutschlands abgelehnt', public.razom_geo_set('z195-a', 10, 9) ->> 'reason' = 'input');
select pg_temp.t('Kunde sieht keine Dolmetscher-Punkte und startet keinen Timer', public.razom_timer_geo() = '{}' and public.razom_time_act('z195-a', 'start') ->> 'reason' = 'access');
set request.jwt.claim.sub = :V;
select pg_temp.t('Fremder Dolmetscher: kein Punkt, kein Schreiben, kein Start', public.razom_timer_geo() = '{}' and public.razom_geo_set('z195-a', 48.9, 9.19) ->> 'reason' = 'access' and public.razom_time_act('z195-a', 'start') ->> 'reason' = 'access');
set request.jwt.claim.sub = :U;
select pg_temp.t('Dolmetscher des Termins bekommt den Punkt', public.razom_timer_geo() -> 'z195-a' = '[48.9, 9.19]');
select pg_temp.t('Start vor zwei Stunden (nachgereicht)', (public.razom_time_act('z195-a', 'start', (select j - interval '2 hours' from m195)) ->> 'ok')::boolean);
select pg_temp.t('Doppelter Start ist kein Fehler und ändert nichts', (r ->> 'ok')::boolean and (r -> 'time' ->> 'actual_started_at')::timestamptz = (select j - interval '2 hours' from m195)) from (select public.razom_time_act('z195-a', 'start') r) q;
select pg_temp.t('Zukunft abgelehnt', public.razom_time_act('z195-a', 'finish', now() + interval '1 hour') ->> 'reason' = 'future');
select pg_temp.t('Pause und weiter', (public.razom_time_act('z195-a', 'pause', (select j - interval '90 minutes' from m195)) -> 'time' ->> 'paused_at') is not null and (public.razom_time_act('z195-a', 'resume', (select j - interval '75 minutes' from m195)) -> 'time' ->> 'paused_at') is null);
select pg_temp.t('Ende vor dem Beginn abgelehnt', public.razom_time_act('z195-a', 'finish', (select j - interval '3 hours' from m195)) ->> 'reason' = 'before_start');
select pg_temp.t('Ende: 110 Minuten minus 15 Minuten Pause', (r ->> 'ok')::boolean and (r -> 'time' ->> 'duration_minutes')::int = 95 and r -> 'time' ->> 'client_state' = 'asked') from (select public.razom_time_act('z195-a', 'finish', (select j - interval '10 minutes' from m195), 15) r) q;
do $$ begin insert into public.order_times (order_id, actual_started_at) values ('z195-x', now()); raise exception 'FAIL direktes Schreiben'; exception when insufficient_privilege then null; end $$;
do $$ begin perform 1 from public.order_geo; raise exception 'FAIL direktes Lesen der Punkte'; exception when insufficient_privilege then null; end $$;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Auftrag: Beginn, Ende, Dauer und Takt übernommen', actual_duration_minutes = 95 and billed_minutes >= 95 and billed_minutes % 15 = 0 and timer_stopped_at = (select j - interval '10 minutes' from m195)) from public.orders where id = 'z195-a';
select pg_temp.t('Punkt nach dem Termin gelöscht, der andere bleibt', (select array_agg(order_id) = '{z195-b}' from public.order_geo));
select pg_temp.t('Eine Nachricht an den Kunden', (select count(*) = 1 and bool_and(user_id = :K) from public.order_notices where event = 'time_ask' and order_id = 'z195-a'));

set role authenticated; set request.jwt.claim.sub = :U;
select pg_temp.t('Korrektur vor der Antwort möglich', (public.razom_time_act('z195-a', 'finish', (select j - interval '20 minutes' from m195), 15) -> 'time' ->> 'duration_minutes')::int = 85);
select pg_temp.t('Dolmetscher bestätigt nicht selbst', public.razom_time_answer('z195-a', (select j - interval '20 minutes' from m195), true) ->> 'reason' = 'access');
set request.jwt.claim.sub = :V; select pg_temp.t('Fremde sehen keine Zeiten', public.razom_my_times() = '[]');
set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde sieht seinen Termin', (select jsonb_array_length(x) = 1 and x -> 0 ->> 'role' = 'client' and not (x -> 0) ? 'translator_id' from public.razom_my_times() x));
do $$ begin perform 1 from public.order_times; raise exception 'FAIL direktes Lesen der Zeiten'; exception when insufficient_privilege then null; end $$;
select pg_temp.t('Alte Uhrzeit wird nicht bestätigt', public.razom_time_answer('z195-a', (select j - interval '10 minutes' from m195), true) ->> 'reason' = 'changed');
select pg_temp.t('Kunde bestätigt', public.razom_time_answer('z195-a', (select j - interval '20 minutes' from m195), true) -> 'time' ->> 'client_state' = 'confirmed');
select pg_temp.t('Zweite Antwort zählt nicht', public.razom_time_answer('z195-a', (select j - interval '20 minutes' from m195), false, now()) ->> 'reason' = 'answered');
set request.jwt.claim.sub = :U; select pg_temp.t('Nach der Antwort keine Korrektur', public.razom_time_act('z195-a', 'finish') ->> 'reason' = 'answered');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Nur noch eine Nachricht offen', (select count(*) = 1 from public.order_notices where event = 'time_ask' and order_id = 'z195-a'));

-- Abweichung, bezahlt hinterlegt
alter table public.orders add column if not exists payment_status text; alter table public.orders disable trigger user; update public.orders set payment_status = 'escrow_held' where id = 'z195-b'; alter table public.orders enable trigger user;
set role authenticated; set request.jwt.claim.sub = :U;
select public.razom_time_act('z195-b', 'start', (select j - interval '2 hours' from m195)); select public.razom_time_act('z195-b', 'finish', (select j from m195), 15);
set request.jwt.claim.sub = :K;
select pg_temp.t('Andere Uhrzeit ohne Angabe abgelehnt', public.razom_time_answer('z195-b', (select j from m195), false) ->> 'reason' = 'input');
select pg_temp.t('Andere Uhrzeit wird markiert', public.razom_time_answer('z195-b', (select j from m195), false, (select j - interval '30 minutes' from m195), 'früher fertig') -> 'time' ->> 'client_state' = 'differs');
select pg_temp.t('Kunde sieht die Prüfliste nicht und entscheidet nicht', public.razom_time_reviews() = '[]' and public.razom_time_decide('z195-b', now()) ->> 'reason' = 'admin');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Dauer unverändert, Auszahlung angehalten, niemand eingeschränkt', (select actual_duration_minutes = 120 and dispute_status = 'open' and status = 'angenommen' from public.orders where id = 'z195-b')
  and (select bool_and(not coalesce(suspended, false) and not is_temporarily_restricted) from public.profiles where id in (:K, :U)));
set role authenticated; set request.jwt.claim.sub = :N;
select pg_temp.t('Admin sieht den Fall', (select count(*) = 1 from jsonb_array_elements(public.razom_time_reviews()) x where x ->> 'order_id' = 'z195-b' and (x ->> 'hold')::boolean));
select pg_temp.t('Admin legt die Zeit fest', (public.razom_time_decide('z195-b', (select j - interval '30 minutes' from m195)) -> 'time' ->> 'duration_minutes')::int = 90);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Danach Vermerk erledigt und Dauer übernommen', (select dispute_status = 'resolved' and actual_duration_minutes = 90 from public.orders where id = 'z195-b'));

-- Rückgabe, alter Weg, Bot
\o /dev/null
set role authenticated; set request.jwt.claim.sub = :U; select public.razom_time_act('z195-c', 'start'); select public.razom_time_act('z195-d', 'start', (select j - interval '1 hour' from m195)); select public.razom_time_act('z195-e', 'start', (select j - interval '1 hour' from m195)); select public.razom_time_act('z195-e', 'finish', (select j from m195)); reset role; reset request.jwt.claim.sub;
\o
update public.orders set status = 'storniert' where id = 'z195-c'; update public.orders set timer_stopped_at = now() where id = 'z195-d';
select pg_temp.t('Abgesagt: laufende Messung weg; alter Weg: Messung beendet', not exists (select 1 from public.order_times where order_id = 'z195-c') and (select actual_ended_at is not null and duration_minutes = 60 from public.order_times where order_id = 'z195-d'));
select pg_temp.t('Bot bestätigt für das verknüpfte Konto', public.razom_time_answer('z195-e', (select j from m195), true, p_client => :K) -> 'time' ->> 'client_state' = 'confirmed');

-- Adresse geändert, Aufbewahrung, Auskunft
insert into public.order_geo values ('z195-d', 48.9, 9.2, now()), ('weg-195', 48.9, 9.2, now() - interval '3 days') on conflict (order_id) do nothing; update public.orders set event_address = 'Neuer Weg 9, 70173 Stuttgart' where id = 'z195-d';
select pg_temp.t('Neue Adresse löscht den alten Punkt', not exists (select 1 from public.order_geo where order_id = 'z195-d'));
set role authenticated; set request.jwt.claim.sub = :N; select public.razom_retention_run(); 
set request.jwt.claim.sub = :K; select pg_temp.t('Auskunft enthält die Zeiten', (select jsonb_array_length(public.razom_my_data_export() #> '{data,order_times}') = 4));
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Alte Punkte werden aufgeräumt', not exists (select 1 from public.order_geo where order_id = 'weg-195'));
set role anon; do $$ begin perform public.razom_time_answer('z195-e', now(), true, null, '', '19500000-0000-0000-0000-000000000001'); raise exception 'FAIL Gast'; exception when insufficient_privilege then null; end $$; reset role;
set role authenticated; set request.jwt.claim.sub = :N; update public.platform_settings set geo_timer_on = false; reset role; reset request.jwt.claim.sub;
