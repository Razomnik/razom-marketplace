-- RAZOM · Teil 181: Struktur der Anfragen, Sprachen aus den Einstellungen, vor der Übernahme nur der Ort. Läuft nach den übrigen Tests.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   181 %', label; else raise exception 'FAIL 181 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set A '\'00000000-0000-0000-0000-000000181001\''
\set B '\'00000000-0000-0000-0000-000000181002\''
\set K '\'00000000-0000-0000-0000-000000181009\''
insert into auth.users (id, email) values (:A, 'a181@x.de'), (:B, 'b181@x.de'), (:K, 'k181@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:A, 'a181@x.de', 'Anna Eins', 'translator', true, true, 'Stuttgart', '71/181/00001', true, true),
  (:B, 'b181@x.de', 'Berta Zwei', 'translator', true, true, 'Stuttgart', '71/181/00002', true, true), (:K, 'k181@x.de', 'Karla Kundin', 'client', true, false, null, null, false, false);
select pg_temp.t('Start: Ukrainisch und Russisch', (select bool_and(intake_languages = array['Ukrainisch', 'Russisch']) from public.platform_settings));
select pg_temp.t('leere Liste abgelehnt', pg_temp.err('update public.platform_settings set intake_languages = ''{}''') like '%t181_langs%');
select pg_temp.t('Ort ohne Straße, Hausnummer, PLZ', (select bool_and(public.razom_city_public(a, c) = r) from (values
  ('Musterweg 5, 71638 Ludwigsburg', '', 'Ludwigsburg'), ('70173 Stuttgart Königstr. 5', '', 'Stuttgart'), ('Praxis Dr. X, Weg 5, 2. OG, 70374 Stuttgart-Bad Cannstatt, Deutschland', '', 'Stuttgart-Bad Cannstatt'),
  ('Hauptstraße 5', '', ''), ('', 'Hauptstraße 5', ''), ('', 'Stuttgart, Weg 3', 'Stuttgart'), ('Nach Absprache (persönlich)', '', 'Nach Absprache (persönlich)'), ('Remote / Telefon', '', 'Remote / Telefon')) v(a, c, r)));
set role authenticated; set request.jwt.claim.sub = :K;
insert into public.orders (id, client_id, status, client_name, contact_phone, language, description, event_address, service_type, order_date, event_time, category_key, health_consent_at, preferred_translator_id, direct_request, estimate_breakdown) values
  ('k181-1', :K, 'offen', 'Karla Kundin', '+4915100000181', 'Russisch', 'Vertrauliche Angaben', 'Geheimweg 9, 71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '5 days', 'YYYY-MM-DD'), '10:00', 'arzt', now(), :A, true, null),
  ('k181-2', :K, 'offen', 'Karla Kundin', '+4915100000181', 'Ukrainisch', 'Hilfe', 'Nach Absprache (persönlich)', 'oral_onsite', null, null, 'behoerde', null, :A, true, '{"city":"Stuttgart"}'),
  ('k181-3', :K, 'offen', 'Karla Kundin', '+4915100000181', 'Ukrainisch', 'Brief', '', 'written_doc', null, null, 'sonst', null, :B, true, null);
select pg_temp.t('vollständig: nichts fehlt, neutraler Titel', (select missing_fields = '{}' and short_title = 'Begleitung zu einem Termin' and format = 'in_person' and city_public = 'Ludwigsburg' and source_language = 'ru' and target_language = 'de' and urgency = 'normal' from public.order_intakes where order_id = 'k181-1'));
select pg_temp.t('Tag, Uhrzeit und Ort fehlen: eine Rückfrage', (select missing_fields = array['date', 'time', 'city'] and follow_up_question ->> 'ru' = 'На какой день нужна помощь?' and short_title = 'Termin bei einer Behörde' from public.order_intakes where order_id = 'k181-2'));
select pg_temp.t('Dokument: ohne Uhrzeit und Ort', (select missing_fields = array['date'] and format = 'document' from public.order_intakes where order_id = 'k181-3'));
select pg_temp.t('Kunde sieht seine volle Adresse', (select r -> 'private_address' ->> 'street' = 'Geheimweg' and r -> 'private_address' ->> 'house_number' = '9' and r -> 'private_address' ->> 'postal_code' = '71638' and r -> 'private_address' ->> 'city' = 'Ludwigsburg' and r ->> 'category' = 'arzt' from public.razom_order_intake('k181-1') r));
select pg_temp.t('Richtung aus dem Text', (public.razom_intake_set('k181-3', '{"source_language":"de","target_language":"uk","source":"text"}') ->> 'ok')::boolean);
select pg_temp.t('… gespeichert', (select source_language = 'de' and target_language = 'uk' and source = 'text' from public.order_intakes where order_id = 'k181-3'));
select pg_temp.t('fremde Sprache abgelehnt', public.razom_intake_set('k181-3', '{"source_language":"de","target_language":"ru"}') ->> 'reason' = 'language');
select pg_temp.t('kein direktes Schreiben', pg_temp.err('update public.order_intakes set city_public = ''x''') like '%permission denied%');
set request.jwt.claim.sub = :A;
select pg_temp.t('Gewählte vor der Übernahme: nur Ort und Titel', (select count(*) = 2 and bool_and(j::text !~* 'Geheimweg|71638|Vertraulich|Kundin|15100000181|arzt') from public.razom_direct_requests() j));
select pg_temp.t('… mit Titel und Richtung', (select j ->> 'event_address' = 'Ludwigsburg' and j ->> 'short_title' = 'Begleitung zu einem Termin' and j ->> 'source_language' = 'ru' from public.razom_direct_requests() j where j ->> 'id' = 'k181-1'));
select pg_temp.t('… private_address bleibt leer', (select r -> 'private_address' = 'null' and r ->> 'city_public' = 'Ludwigsburg' and r ->> 'category' = 'sonst' and r::text !~ '71638' from public.razom_order_intake('k181-1') r));
select pg_temp.t('Tabelle für Dolmetscher leer', (select count(*) = 0 from public.order_intakes));
set request.jwt.claim.sub = :B;
select pg_temp.t('Unbeteiligte sehen nichts', public.razom_order_intake('k181-1') is null and public.razom_intake_set('k181-1', '{"source_language":"de","target_language":"ru"}') ->> 'reason' = 'access');
set request.jwt.claim.sub = :A;
select pg_temp.t('Übernahme', (public.razom_request_accept('k181-1') ->> 'ok')::boolean);
select pg_temp.t('danach volle Adresse', (select r -> 'private_address' ->> 'full' = 'Geheimweg 9, 71638 Ludwigsburg' from public.razom_order_intake('k181-1') r));
-- Börse: auch geprüfte Dolmetscher sehen nie die Straße, gleich wie der alte Schalter steht
reset role; reset request.jwt.claim.sub;
update public.platform_settings set marketplace_public = true, show_full_address = true;
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Freigabe', (public.razom_request_release('k181-2') ->> 'ok')::boolean);
insert into public.orders (id, client_id, status, client_name, language, description, event_address, service_type, order_date, event_time) values ('k181-4', :K, 'offen', 'Karla Kundin', 'Russisch', 'x', 'Geheimweg 9, 71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '6 days', 'YYYY-MM-DD'), '11:00');
reset role; reset request.jwt.claim.sub; update public.orders set preferred_translator_id = null, direct_request = false where id = 'k181-4';
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('Börse: Schalter ohne Wirkung', (select j ->> 'event_address' = 'Ludwigsburg' and j::text !~ 'Geheimweg|71638' from public.razom_market_orders() j where j ->> 'id' = 'k181-4'));
reset role; reset request.jwt.claim.sub;
delete from public.orders where id = 'k181-4';
select pg_temp.t('Auftrag gelöscht: Übersicht auch', not exists (select 1 from public.order_intakes where order_id = 'k181-4'));
set role anon;
select pg_temp.t('Gast: nichts', pg_temp.err('select * from public.order_intakes') like '%permission denied%' and pg_temp.err('select public.razom_order_intake(''k181-1'')') like '%permission denied%');
reset role; update public.platform_settings set marketplace_public = false, show_full_address = false;
