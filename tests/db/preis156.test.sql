-- RAZOM · Teil 156: Preis bestätigen oder ablehnen. Läuft nach den übrigen Tests in derselben Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   156 %', label; else raise exception 'FAIL 156 %', label; end if; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select * from public.orders where id = p $$;
create function pg_temp.f(p text) returns public.order_price_offers language sql security definer as $$ select * from public.order_price_offers where order_id = p order by created_at desc, id limit 1 $$;
create function pg_temp.offer(p text) returns uuid language sql security definer as $$ select price_offer_id from public.orders where id = p $$;
create function pg_temp.note(p text, e text) returns integer language sql security definer as $$ select count(*)::int from public.order_notices where order_id = p and event = e $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000156001\''
\set K2 '\'00000000-0000-0000-0000-000000156002\''
\set N '\'00000000-0000-0000-0000-0000001560d0\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
\set JA '\'{"accepted":true,"consumer":true,"early":true,"terms":"27.12.2026","button":"Zahlungspflichtig bestellen"}\''
insert into auth.users (id, email) values (:K, 'k156@x.de'), (:K2, 'k156b@x.de'), (:N, 'n156@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified) values (:K, 'k156@x.de', 'Kira Preis', 'client', true, false), (:K2, 'k156b@x.de', 'Karl Preis', 'client', true, false), (:N, 'n156@x.de', 'Standard Konto', 'translator', true, true);
update public.platform_settings set default_translator_id = :N, production_mode = true, pilot_mode = false, payment_methods = '{stripe,bar}';
select set_config('t.d', ((now() at time zone 'Europe/Berlin')::date + 6)::text, false);
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, status, client_name, language, service_type, event_address, order_date, event_time, estimate_breakdown)
select 'x' || i, case when i <> 8 then :K::uuid end, 'offen', 'Kira Preis', 'Russisch', 'oral_onsite', 'Musterstraße 5, 71638 Ludwigsburg', case when i = 7 then '2026-01-02' else current_setting('t.d') end, '14:00',
  '{"src":"l67","place":"Jobcenter","total":80,"list":80,"dur":60,"items":[{"key":"a","name":"A","eur":80}]}'::jsonb from generate_series(1, 9) i;
update public.orders set estimate_breakdown = '{"src":"l67","pending":true}' where id = 'x6';
select set_config('razom.trusted', '', false);

set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('nur die Verwaltung fragt an', public.razom_price_ask('x1', 80) ->> 'reason' = 'admin');
set request.jwt.claim.sub = :ADM;
select pg_temp.t('ohne Preis, nach dem Termin, ohne Konto, falsche Summe: keine Bitte', public.razom_price_ask('x6', 0) ->> 'reason' = 'price' and public.razom_price_ask('x7', 80) ->> 'reason' = 'past'
  and public.razom_price_ask('x8', 80) ->> 'reason' = 'no_client' and public.razom_price_ask('x1', 70) ->> 'reason' = 'changed');
select pg_temp.t('Bitte angelegt, Nachricht im Postausgang', public.razom_price_ask('x1', 80) ->> 'state' = 'sent' and pg_temp.offer('x1') = (pg_temp.f('x1')).id and pg_temp.note('x1', 'price_ask') = 1);
select pg_temp.t('neue Bitte ersetzt die alte samt Nachricht', public.razom_price_ask('x1', 80) ->> 'state' = 'sent' and pg_temp.note('x1', 'price_ask') = 1 and (select count(*) = 1 from public.order_price_offers where order_id = 'x1' and status = 'sent'));

set request.jwt.claim.sub = :K2;
select pg_temp.t('Fremde sehen und beantworten nichts', (select count(*) = 0 from public.order_price_offers) and public.razom_price_answer(pg_temp.offer('x1'), false) ->> 'reason' = 'state' and public.razom_price_answer(pg_temp.offer('x1'), false, null, :K) ->> 'reason' = 'state');
set request.jwt.claim.sub = :K;
update public.orders set price_offer_id = null, price_confirmed_at = now(), billing_snapshot = '{"total":1}' where id = 'x1';
select pg_temp.t('Kundin umgeht die Bestätigung nicht', pg_temp.offer('x1') is not null and (pg_temp.o('x1')).price_confirmed_at is null and (pg_temp.o('x1')).billing_snapshot is null);
select pg_temp.t('Ja nur mit Bestellung und Beginn vor Ablauf der Widerrufsfrist', public.razom_price_answer(pg_temp.offer('x1'), true) ->> 'reason' = 'consent' and public.razom_price_answer(pg_temp.offer('x1'), true, '{"accepted":true,"consumer":true}') ->> 'reason' = 'early');
select pg_temp.t('Ja: Preis fest, Termin beim Dolmetscher', public.razom_price_answer(pg_temp.offer('x1'), true, :JA) ->> 'state' = 'confirmed' and (pg_temp.o('x1')).status = 'angenommen' and (pg_temp.o('x1')).translator_id = :N
  and (pg_temp.o('x1')).price_confirmed_at is not null and (pg_temp.o('x1')).agb_accepted_at is not null and ((pg_temp.o('x1')).billing_snapshot ->> 'total')::numeric = 80 and pg_temp.offer('x1') is null);
select pg_temp.t('… beide Seiten erfahren es, Zustimmung ist gespeichert', pg_temp.note('x1', 'price_ok') = 1 and pg_temp.note('x1', 'price_yes') = 1 and (pg_temp.f('x1')).consent ->> 'button' = 'Zahlungspflichtig bestellen');
select pg_temp.t('zweite Antwort zählt nicht', public.razom_price_answer((pg_temp.f('x1')).id, false) ->> 'reason' = 'state');

-- späterer neuer Preis, abgelehnt: der bestätigte gilt weiter
set request.jwt.claim.sub = :ADM;
select pg_temp.t('gleicher Preis: keine neue Frage', public.razom_price_ask('x1', 80) ->> 'state' = 'same');
update public.orders set estimate_breakdown = estimate_breakdown || '{"total":120,"list":120}', estimate_min = 120, estimate_max = 120 where id = 'x1';
select public.razom_price_ask('x1', 120);
set request.jwt.claim.sub = :K;
select pg_temp.t('neuer Preis abgelehnt: alter Preis und Dolmetscher bleiben', public.razom_price_answer(pg_temp.offer('x1'), false) ->> 'state' = 'kept' and (pg_temp.o('x1')).status = 'angenommen' and (pg_temp.o('x1')).translator_id = :N
  and ((pg_temp.o('x1')).estimate_breakdown ->> 'total')::numeric = 80 and (pg_temp.o('x1')).estimate_min = 80 and (pg_temp.o('x1')).estimate_breakdown ->> 'place' = 'Jobcenter');

-- Nein mit Guthaben
reset role; reset request.jwt.claim.sub;
insert into public.clients (full_name, phone, profile_id) select 'Kira Preis', '+4917015600001', :K where not exists (select 1 from public.clients where profile_id = :K);
select public.razom_client_money((select id from public.clients where profile_id = :K), 30, 'prepay');
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('10 € Guthaben verrechnet', (public.crm_order_credit('x2', 80, 10) ->> 'applied')::numeric = 10);
update public.orders set estimate_breakdown = estimate_breakdown || '{"total":70,"credit":{"eur":10,"own":10,"gift":0}}', estimate_min = 70 where id = 'x2';
select public.crm_take_order('x2');
select pg_temp.t('auch nach „Beauftragt“ lässt sich fragen', public.razom_price_ask('x2', 70) ->> 'state' = 'sent');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Bot: „Ja“ ist dort nicht möglich', public.razom_price_answer(pg_temp.offer('x2'), true, :JA, :K) ->> 'reason' = 'consent');
select pg_temp.t('Bot: Nein öffnet die Anfrage wieder', public.razom_price_answer(pg_temp.offer('x2'), false, null, :K) ->> 'state' = 'open' and (pg_temp.o('x2')).status = 'offen' and (pg_temp.o('x2')).translator_id is null
  and (pg_temp.o('x2')).declined_by ? '00000000-0000-0000-0000-0000001560d0' and pg_temp.note('x2', 'price_no') = 1);
select pg_temp.t('… kein Preis, kein Abzug, Guthaben zurück', (pg_temp.o('x2')).estimate_breakdown ->> 'pending' = 'true' and (pg_temp.o('x2')).estimate_breakdown ->> 'total' is null and not (pg_temp.o('x2')).estimate_breakdown ? 'credit'
  and (pg_temp.o('x2')).estimate_min is null and (pg_temp.o('x2')).credit_applied_eur = 0 and (select balance_eur = 30 from public.profiles where id = :K) and (pg_temp.o('x2')).estimate_breakdown ->> 'place' = 'Jobcenter');

-- überholte Bitten
set role authenticated; set request.jwt.claim.sub = :ADM;
select public.razom_price_ask('x3', 80);
update public.orders set estimate_breakdown = estimate_breakdown || '{"total":90}' where id = 'x3';
select pg_temp.t('Preis geändert: offene Bitte verfällt', pg_temp.offer('x3') is null and (pg_temp.f('x3')).status = 'cancelled');
select public.razom_price_ask('x4', 80);
select public.crm_take_order('x4');
select pg_temp.t('Dolmetscher übernimmt selbst: Bitte bleibt offen', pg_temp.offer('x4') is not null and (pg_temp.o('x4')).status = 'angenommen');
select public.razom_order_return('x4');
select pg_temp.t('zurückgegeben: Bitte verfällt', pg_temp.offer('x4') is null and (pg_temp.f('x4')).status = 'cancelled');

-- nur mit Anzahlung
select public.razom_prepay_set('{"on":true,"kind":"percent","value":25}');
select public.razom_price_ask('x5', 80);
set request.jwt.claim.sub = :K;
select pg_temp.t('Ja bei „nur mit Anzahlung“: gleich weiter zur Anzahlung', (select r ->> 'state' = 'awaiting_prepayment' and (r ->> 'amount')::numeric = 20 from public.razom_price_answer(pg_temp.offer('x5'), true, :JA) r)
  and (pg_temp.o('x5')).status = 'awaiting_prepayment' and (pg_temp.o('x5')).price_confirmed_at is not null);
select pg_temp.t('Anzahlung abgelehnt: Bestätigung gilt nicht weiter', (public.razom_prepay_decline('x5') ->> 'ok')::boolean and (pg_temp.o('x5')).status = 'offen' and (pg_temp.o('x5')).price_confirmed_at is null);
reset role; reset request.jwt.claim.sub; update public.platform_settings set payment_methods = '{bar}'; set role authenticated; set request.jwt.claim.sub = :ADM;
select public.razom_price_ask('x9', 80);
set request.jwt.claim.sub = :K;
select pg_temp.t('Anzahlung nicht möglich: Auftrag bleibt nicht hängen', public.razom_price_answer(pg_temp.offer('x9'), true, :JA) ->> 'state' = 'confirmed' and (pg_temp.o('x9')).status = 'angenommen');
do $$ begin insert into public.order_price_offers (order_id, translator_id, client_id, total, snapshot) values ('x9', auth.uid(), auth.uid(), 1, '{}'); raise exception 'FAIL 156 Tabelle beschreibbar'; exception when insufficient_privilege then raise notice 'ok   156 Tabelle nur lesbar'; end $$;
reset role; reset request.jwt.claim.sub;
