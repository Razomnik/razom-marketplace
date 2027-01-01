-- RAZOM · Teil 213: 18 Felder des Auftrags kommen an, bleiben vor der Übernahme verborgen und lassen sich nicht missbrauchen.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   213 %', label; else raise exception 'FAIL 213 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set A '\'00000000-0000-0000-0000-000000213001\''
\set B '\'00000000-0000-0000-0000-000000213002\''
\set K '\'00000000-0000-0000-0000-000000213009\''
insert into auth.users (id, email) values (:A, 'a213@x.de'), (:B, 'b213@x.de'), (:K, 'k213@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:A, 'a213@x.de', 'Anna Eins', 'translator', true, true, 'Stuttgart', '71/213/00001', true, true),
  (:B, 'b213@x.de', 'Berta Zwei', 'translator', true, true, 'Stuttgart', '71/213/00002', true, true), (:K, 'k213@x.de', 'Karla Kundin', 'client', true, false, null, null, false, false);
update public.platform_settings set marketplace_public = true;
set role authenticated; set request.jwt.claim.sub = :K;
insert into public.orders (id, client_id, status, client_name, language, description, event_address, service_type, order_date, event_time, case_number, cost_center, is_b2b, privacy_strict, delivery_mode, delivery_address, refund_percent, package_minutes_used, package_use) values
  ('k213-1', :K, 'offen', 'Karla Kundin', 'Russisch', 'x', 'Geheimweg 9, 71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '6 days', 'YYYY-MM-DD'), '11:00', 'AZ-4711', 'KST-9', true, true, 'post', 'Lieferweg 3, 70173 Stuttgart', 100, 60, '[{"id":"p","min":60}]');
select pg_temp.t('Eingaben des Kunden gespeichert', (select case_number = 'AZ-4711' and cost_center = 'KST-9' and is_b2b and privacy_strict and delivery_mode = 'post' and delivery_address like 'Lieferweg%' from public.orders where id = 'k213-1'));
select pg_temp.t('Erstattung und Paketminuten setzt niemand selbst', (select refund_percent is null and package_minutes_used is null and package_use is null from public.orders where id = 'k213-1'));
update public.orders set refund_percent = 100, package_minutes_used = 60 where id = 'k213-1';
select pg_temp.t('… auch nicht später', (select refund_percent is null and package_minutes_used is null from public.orders where id = 'k213-1'));
reset role; reset request.jwt.claim.sub; update public.orders set preferred_translator_id = :A, direct_request = true where id = 'k213-1';
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Persönliche Anfrage: weder Lieferadresse noch Aktenzeichen', (select count(*) = 1 and bool_and(j::text !~ 'Lieferweg|AZ-4711|KST-9|Geheimweg') from public.razom_direct_requests() j where j ->> 'id' = 'k213-1'));
select pg_temp.t('… die Tabelle selbst bleibt zu', (select count(*) = 0 from public.orders where id = 'k213-1'));
reset role; reset request.jwt.claim.sub; update public.orders set preferred_translator_id = null, direct_request = false where id = 'k213-1';
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('Börse: weder Lieferadresse noch Aktenzeichen', (select count(*) = 1 and bool_and(j::text !~ 'Lieferweg|AZ-4711|KST-9|Geheimweg') from public.razom_market_orders() j where j ->> 'id' = 'k213-1'));
select pg_temp.t('… die Tabelle selbst bleibt zu (Börse)', (select count(*) = 0 from public.orders where id = 'k213-1'));
-- Beauftragt: Angaben des Dolmetschers, danach Rückgabe
reset role; reset request.jwt.claim.sub;
alter table public.offers add column if not exists translator_data jsonb;
insert into public.offers (id, order_id, translator_id, price, translator_data) values ('f213', 'k213-1', :A, 50, '{"phone":"+4915100000213","bd":{"total":50}}');
update public.orders set translator_id = :A, status = 'angenommen', translator_data = null where id = 'k213-1';
\ir ../../supabase/migrations/20270101100213_teil213_auftrag_spalten.sql
select pg_temp.t('Angaben aus dem Angebot wiederhergestellt', (select translator_data::jsonb -> 'bd' ->> 'total' = '50' and translator_data !~ '0213' from public.orders where id = 'k213-1'));
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Beauftragt: sieht die Lieferadresse', (select delivery_address like 'Lieferweg%' from public.orders where id = 'k213-1'));
update public.orders set arrival_status = 'enroute' where id = 'k213-1';
select pg_temp.t('Ankunft gespeichert', (select arrival_status = 'enroute' from public.orders where id = 'k213-1'));
reset role; reset request.jwt.claim.sub;
begin; update public.profiles set erased_at = now() where id = :A;
select pg_temp.t('Löschung des Kontos leert die Kopie', (select translator_data is null from public.orders where id = 'k213-1')); rollback;
update public.orders set translator_id = null, status = 'offen' where id = 'k213-1';
select pg_temp.t('Zurück in die Börse: Telefon und Ankunft weg', (select translator_data is null and arrival_status is null and delivery_address is not null from public.orders where id = 'k213-1'));
delete from public.offers where id = 'f213'; delete from public.orders where id = 'k213-1'; update public.platform_settings set marketplace_public = false;
