-- RAZOM · Teil 184: persönliche Anfragen retten (keine Antwort, Absage, Wahl des Kunden, Aufgabe für den Admin), Ausgeblendetes melden
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
delete from public.order_notices where event in ('replace_call', 'replace_admin', 'replaced');   -- Teil 184 kennt diese Ereignisse noch nicht
\ir ../../supabase/migrations/20270101100189_teil184_rettung.sql
\ir ../../supabase/migrations/20270101100198_teil198_rueckgabe_ersatz.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   184 %', label; else raise exception 'FAIL 184 %', label; end if; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
create function pg_temp.r(p text) returns public.order_rescues language sql security definer as $$ select x from public.order_rescues x where x.order_id = p $$;
create function pg_temp.age(p text, m integer) returns void language sql security definer as $$ select set_config('razom.trusted', '1', true); update public.order_rescues set asked_at = asked_at - make_interval(mins => m), offered_at = offered_at - make_interval(mins => m), choice_at = choice_at - make_interval(mins => m) where order_id = p $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000184001\''
\set T '\'00000000-0000-0000-0000-000000184002\''
\set U '\'00000000-0000-0000-0000-000000184003\''
\set N '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:K, 'k184@x.de'), (:T, 't184@x.de'), (:U, 'u184@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, tax_number, has_tax_number, tax_verified) values (:K, 'k184@x.de', 'Kira Kundin', 'client', true, false, null, false, false),
  (:T, 't184@x.de', 'Toni Gewählt', 'translator', true, true, '71/184/00002', true, true), (:U, 'u184@x.de', 'Ute Andere', 'translator', true, true, '71/184/00003', true, true);
update public.platform_settings set rescue_notify = false, leak_flags_on = false, marketplace_public = true;
select pg_temp.t('Start: Fenster 120 und 15 Minuten', (select rescue_min = 120 and rescue_urgent_min = 15 from public.platform_settings limit 1));
insert into public.orders (id, client_id, client_name, status, language, order_date, event_time, service_type, event_address, preferred_translator_id, direct_request, created_at) values
  ('r184-a', :K, 'K', 'offen', 'Russisch', (current_date + 9)::text, '10:00', 'oral_onsite', 'Hauptstr. 5, 71638 Ludwigsburg', :T, true, now() - interval '30 minutes'),
  ('r184-b', :K, 'K', 'offen', 'Russisch', (current_date + 9)::text, '12:00', 'oral_onsite', 'Hauptstr. 5, 71638 Ludwigsburg', :T, true, now() - interval '3 hours'),
  ('r184-c', :K, 'K', 'offen', 'Russisch', public.razom_berlin_today()::text, '23:59', 'oral_onsite', 'Hauptstr. 5, 71638 Ludwigsburg', :T, true, now() - interval '30 minutes'),
  ('r184-d', :K, 'K', 'offen', 'Russisch', (current_date + 9)::text, '16:00', 'oral_onsite', 'Hauptstr. 5, 71638 Ludwigsburg', :T, true, now() - interval '30 minutes');
set role authenticated; set request.jwt.claim.sub = :K;
create temp table m184 as select public.razom_my_rescues() j;
select pg_temp.t('Normal erst nach 2 Stunden, eilig nach 15 Minuten', (select string_agg(x ->> 'order_id', ',' order by x ->> 'order_id') = 'r184-b,r184-c' and bool_and(x ->> 'reason' = 'no_answer') from m184, jsonb_array_elements(j) x));
select pg_temp.t('Nichts geht von selbst an andere', (pg_temp.o('r184-b')).direct_request and not public.razom_wave_ok('r184-b', :U) and public.razom_wave_ok('r184-b', :T));

set request.jwt.claim.sub = :T;
select pg_temp.t('Absage ohne Weitergabe', public.razom_request_decline('r184-a', 'market', 'Leider keine Zeit') ->> 'mode' = 'client');
select pg_temp.t('… Anfrage wartet auf den Kunden, niemand sieht sie', (pg_temp.o('r184-a')).direct_request and (pg_temp.o('r184-a')).preferred_translator_id is null and (pg_temp.o('r184-a')).status = 'offen' and not public.razom_wave_ok('r184-a', :T) and not public.razom_wave_ok('r184-a', :U));
set request.jwt.claim.sub = :U;
select pg_temp.t('… auch nicht in der Börse', (select count(*) = 0 from public.razom_market_orders() x where x ->> 'id' like 'r184-%') and public.razom_rescue_choose('r184-a', 'all') ->> 'reason' = 'state');
set request.jwt.claim.sub = :K;
update public.orders set description = 'Bitte pünktlich' where id = 'r184-a';
select pg_temp.t('Eine andere Änderung öffnet die Anfrage nicht', (pg_temp.o('r184-a')).direct_request);
select pg_temp.t('a) an alle passenden Dolmetscher', public.razom_rescue_choose('r184-a', 'all') ->> 'choice' = 'all');
select pg_temp.t('… jetzt für andere offen, für den Absagenden nicht', not (pg_temp.o('r184-a')).direct_request and public.razom_wave_ok('r184-a', :U) and not public.razom_wave_ok('r184-a', :T));
select pg_temp.t('b) Zeit und Form ändern: ungültiges Datum', public.razom_rescue_choose('r184-b', 'change', '2027-02-31', '10:00') ->> 'reason' = 'invalid' and public.razom_rescue_choose('r184-b', 'change', '2020-01-01', '10:00') ->> 'reason' = 'invalid');
select pg_temp.t('b) am Telefon statt vor Ort', (public.razom_rescue_choose('r184-b', 'change', (current_date + 12)::text, '09:30', true) ->> 'ok')::boolean);
select pg_temp.t('… derselbe Dolmetscher wird neu gefragt', (select o.preferred_translator_id = :T and o.direct_request and o.order_date::text = (current_date + 12)::text and left(o.event_time::text, 5) = '09:30' and o.service_type = 'oral_phone' and o.event_address = 'Remote / Telefon' from pg_temp.o('r184-b') o) and (pg_temp.r('r184-b')).reason is null);
create temp table m184b as select public.razom_my_rescues() j;
select pg_temp.t('… mit neuem Fenster', (select j::text !~ 'r184-b' from m184b));
select pg_temp.t('c) RAZOM sucht: sofort Aufgabe, für andere zu', (public.razom_rescue_choose('r184-c', 'team') ->> 'ok')::boolean and (pg_temp.r('r184-c')).task_reason = 'client_team' and not public.razom_wave_ok('r184-c', :U));
set request.jwt.claim.sub = :T;
select pg_temp.t('„Nur ablehnen“ schließt die Anfrage nicht mehr', (public.razom_request_decline('r184-d', 'cancel', '') ->> 'ok')::boolean and (pg_temp.o('r184-d')).status = 'offen');
reset role; reset request.jwt.claim.sub; select pg_temp.age('r184-a', 200); select pg_temp.age('r184-d', 200);
select public.razom_rescue_sweep();
select pg_temp.t('Keine Angebote bzw. keine Entscheidung: dringende Aufgabe', (pg_temp.r('r184-a')).task_reason = 'no_offers' and (pg_temp.r('r184-d')).task_reason = 'client_silent');
set role authenticated; set request.jwt.claim.sub = :U;
select pg_temp.t('Liste nur für den Admin', public.razom_rescue_list() ->> 'reason' = 'admin' and (select count(*) = 0 from public.order_rescues));
set request.jwt.claim.sub = :N;
create temp table l184 as select public.razom_rescue_list() j;
select pg_temp.t('Admin: drei Aufgaben und Zahlen', (select (select count(*) = 3 from jsonb_array_elements(j -> 'tasks') x where x ->> 'order_id' like 'r184-%') and (j -> 'stats' ->> 'declined')::int >= 2 and (j -> 'stats' ->> 'no_offers')::int >= 1 from l184));
select pg_temp.t('Admin schließt eine Aufgabe', (public.razom_rescue_done('r184-a') ->> 'ok')::boolean and (pg_temp.r('r184-a')).outcome = 'admin');
select pg_temp.t('… aber nicht, solange der Kunde noch entscheiden kann', public.razom_rescue_done('r184-d') ->> 'reason' = 'state');
reset role; reset request.jwt.claim.sub;
select set_config('razom.trusted', '1', false); update public.orders set translator_id = :U, status = 'angenommen' where id = 'r184-c'; update public.orders set status = 'storniert' where id = 'r184-d'; select set_config('razom.trusted', '', false);
select public.razom_rescue_sweep();
select pg_temp.t('Vergeben oder storniert: Zeile zu, ohne Person', (pg_temp.r('r184-c')).outcome = 'taken' and (pg_temp.r('r184-d')).outcome = 'cancelled' and (pg_temp.r('r184-d')).chosen_id is null);
select pg_temp.t('Ohne Schalter keine Nachricht', (select count(*) = 0 from public.order_notices where event = 'rescue_ask'));
update public.platform_settings set rescue_notify = true; select pg_temp.age('r184-b', 200); update public.order_rescues set asked_at = now() - interval '4 hours' where order_id = 'r184-b';
select public.razom_rescue_sweep();
select pg_temp.t('Mit Schalter genau eine Nachricht an den Kunden', (select count(*) = 1 from public.order_notices where event = 'rescue_ask' and user_id = :K));
update public.platform_settings set rescue_notify = false;

-- Ausgeblendetes
insert into public.orders (id, client_id, client_name, status, language, translator_id, agreed_price) values ('r184-m', :K, 'K', 'angenommen', 'Russisch', :U, 50);
set role authenticated; set request.jwt.claim.sub = :U;
insert into public.messages (id, order_id, sender_id, sender_role, content) values ('m184-1', 'r184-m', :U, 'translator', 'Mein Telefon: +49 151 23456789');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Nummer wird ausgeblendet, ohne Schalter kein Eintrag', (select content !~ '23456789' from public.messages where id = 'm184-1') and (select count(*) = 0 from public.text_reviews where ref_id = 'm184-1'));
update public.platform_settings set leak_flags_on = true;
set role authenticated; set request.jwt.claim.sub = :U;
insert into public.messages (id, order_id, sender_id, sender_role, content) values ('m184-2', 'r184-m', :U, 'translator', 'Schreiben Sie an a.b@gmail.com'), ('m184-3', 'r184-m', :U, 'translator', 'Bis morgen um 10 Uhr');
set request.jwt.claim.sub = :N;
select pg_temp.t('Mit Schalter: Hinweis für den Admin ohne den Kontakt, Harmloses nicht', (select count(*) = 1 and bool_and(x ->> 'text' !~ 'gmail' and x -> 'hits' @> '[{"fragment": "[Kontakt ausgeblendet]"}]') from jsonb_array_elements(public.razom_text_reviews()) x where x ->> 'order_id' = 'r184-m'));
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Niemand wird deshalb gesperrt oder eingeschränkt', (select not coalesce(suspended, false) and not is_temporarily_restricted from public.profiles where id = :U));
update public.platform_settings set leak_flags_on = false;
