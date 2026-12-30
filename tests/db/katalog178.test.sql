-- RAZOM · Teil 178: Katalog für Kunden, persönliche Anfrage ohne Vorab-Einblick. Läuft nach den übrigen Tests in derselben Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   178 %', label; else raise exception 'FAIL 178 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
create function pg_temp.c(p uuid) returns jsonb language sql as $$ select j from public.razom_client_catalog() j where j ->> 'id' = p::text $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set A '\'00000000-0000-0000-0000-000000178001\''
\set B '\'00000000-0000-0000-0000-000000178002\''
\set C '\'00000000-0000-0000-0000-000000178003\''
\set E '\'00000000-0000-0000-0000-000000178004\''
\set H '\'00000000-0000-0000-0000-000000178005\''
\set K '\'00000000-0000-0000-0000-000000178009\''
\set K2 '\'00000000-0000-0000-0000-000000178010\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:A, 'a178@x.de'), (:B, 'b178@x.de'), (:C, 'c178@x.de'), (:E, 'e178@x.de'), (:H, 'h178@x.de'), (:K, 'k178@x.de'), (:K2, 'k2178@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, phone, address, city, tax_number, has_tax_number, tax_verified) values
  (:A, 'a178@x.de', 'Anna Katalog', 'translator', true, true, '+4915100000178', 'Privatweg 8', 'Stuttgart', '71/178/00001', true, true),
  (:B, 'b178@x.de', 'Boris Ungeprüft', 'translator', true, false, null, null, 'Stuttgart', null, false, false),
  (:C, 'c178@x.de', 'Clara Gesperrt', 'translator', true, true, null, null, 'Stuttgart', null, false, false),
  (:E, 'e178@x.de', 'Emil Weg', 'translator', true, true, null, null, 'Stuttgart', null, false, false),
  (:H, 'h178@x.de', 'Hanna Verborgen', 'translator', true, true, null, null, 'Stuttgart', null, false, false),
  (:K, 'k178@x.de', 'Karla Kundin', 'client', true, false, '+4915100000179', 'Geheimweg 9', 'Ludwigsburg', null, false, false),
  (:K2, 'k2178@x.de', 'Kuno Kunde', 'client', true, false, null, null, 'Ludwigsburg', null, false, false);
set session_replication_role = replica;
update public.profiles set suspended = true where id = :C;
update public.profiles set erased_at = now() where id = :E;
update public.profiles set is_visible_in_catalog = false where id = :H;
update public.profiles set is_sworn = true, sworn_status = 'pending' where id = :A;
insert into public.translator_documents (id, translator_id, kind, title, storage_path, mime, size_bytes, status, visibility) values
  (gen_random_uuid(), :A, 'certificate', 'Zertifikat C1', 'x/geheim-1', 'application/pdf', 10, 'approved', 'public'), (gen_random_uuid(), :A, 'other', 'Ehrenamtsausweis', 'x/2', 'application/pdf', 10, 'approved', 'public'),
  (gen_random_uuid(), :A, 'other', 'Reisepass', 'x/3', 'application/pdf', 10, 'approved', 'public'), (gen_random_uuid(), :A, 'other', 'Steuerbescheid', 'x/4', 'application/pdf', 10, 'approved', 'public'),
  (gen_random_uuid(), :A, 'diploma', 'Nur nach Angebot', 'x/5', 'application/pdf', 10, 'approved', 'after_offer'), (gen_random_uuid(), :A, 'diploma', 'Verborgen', 'x/6', 'application/pdf', 10, 'approved', 'hidden'), (gen_random_uuid(), :A, 'diploma', 'Ungeprüft', 'x/7', 'application/pdf', 10, 'pending', 'public');
set session_replication_role = origin;
insert into public.translator_prices (owner_id, price_key, price, hidden) select :A, key, 33, false from public.price_list where active and item_type = 'service' and unit = 'hour' order by sort limit 1;

select pg_temp.t('Schalter ist nach der Migration aus', (select column_default = 'false' from information_schema.columns where table_schema = 'public' and table_name = 'platform_settings' and column_name = 'client_catalog'));
set role anon;
select pg_temp.t('Gast liest den Katalog nicht', pg_temp.err('select public.razom_client_catalog()') like '%permission denied%' and pg_temp.err('select public.razom_direct_requests()') like '%permission denied%');
select pg_temp.t('öffentliche Liste ohne gelöschtes Konto, auch nicht über die Kennung', (select count(*) = 0 from public.razom_public_translators(:E)));
select pg_temp.t('öffentliche Liste ohne PLZ des Wohnorts', (select count(*) = 1 and bool_and(not j ? 'postal_code' and j ? 'avg_rating') from public.razom_public_translators(:A) j));
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('nur freigegeben, aktiv, sichtbar, nicht gelöscht', pg_temp.c(:A) is not null and pg_temp.c(:B) is null and pg_temp.c(:C) is null and pg_temp.c(:E) is null and pg_temp.c(:H) is null);
select pg_temp.t('nur die festgelegten Felder', (select bool_and((select array_agg(k order by k) from jsonb_object_keys(j) k) = array['availability','avatar','away_until','bundesland','checked','city','display_name','docs','id','languages','online_only','price','rating','remote_available','reviews','service_cities','services','specs','sworn','sworn_kind']) from public.razom_client_catalog() j));
select pg_temp.t('keine Kontakt-, Adress- oder Steuerdaten im Inhalt', (select not bool_or(j::text ~* 'a178@|15100000178|Privatweg|71/178|geheim-1') from public.razom_client_catalog() j));
select pg_temp.t('beeidigt erst nach bestätigtem Nachweis', (pg_temp.c(:A) ->> 'sworn')::boolean = false and pg_temp.c(:A) -> 'sworn_kind' = 'null');
select pg_temp.t('nur selbst freigegebene, geprüfte Nachweise, keine Ausweise', (select array_agg(d ->> 'title' order by d ->> 'title') from jsonb_array_elements(pg_temp.c(:A) -> 'docs') d) = array['Ehrenamtsausweis', 'Zertifikat C1']);
select pg_temp.t('Preis: Stundensatz', (pg_temp.c(:A) -> 'price' ->> 'hour')::numeric = 33);
reset role; set session_replication_role = replica; update public.profiles set sworn_status = 'approved' where id = :A; set session_replication_role = origin;
set role authenticated;
select pg_temp.t('beeidigt nach Bestätigung, Fachgebiet Gericht', (pg_temp.c(:A) ->> 'sworn')::boolean and pg_temp.c(:A) -> 'specs' ? 'court');

-- Persönliche Anfrage
insert into public.orders (id, client_id, status, client_name, contact_phone, language, description, event_address, service_type, order_date, event_time, preferred_translator_id, direct_request) values
  ('k178-1', :K, 'offen', 'Karla Kundin', '+4915100000179', 'Russisch', 'Vertrauliche Beschreibung', 'Geheimweg 9, 71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '5 days', 'YYYY-MM-DD'), '10:00', :A, true),
  ('k178-2', :K, 'offen', 'Karla Kundin', '+4915100000179', 'Russisch', 'x', 'Geheimweg 9, 71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '6 days', 'YYYY-MM-DD'), '10:00', :A, true),
  ('k178-3', :K, 'offen', 'Karla Kundin', '+4915100000179', 'Russisch', 'x', 'Geheimweg 9, 71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '7 days', 'YYYY-MM-DD'), '10:00', :C, true);
select pg_temp.t('Auswahl gespeichert, nur für diese Person', (pg_temp.o('k178-1')).direct_request and (pg_temp.o('k178-1')).preferred_translator_id::text = :A);
select pg_temp.t('gesperrte Person nicht wählbar: allgemeine Anfrage', not (pg_temp.o('k178-3')).direct_request and (pg_temp.o('k178-3')).preferred_translator_id::text is distinct from :C);
update public.orders set preferred_translator_id = :E, direct_request = true where id = 'k178-3';
select pg_temp.t('… auch nicht nachträglich', (pg_temp.o('k178-3')).preferred_translator_id::text is distinct from :E and not (pg_temp.o('k178-3')).direct_request);
select pg_temp.t('Kundin sieht ihre Anfrage vollständig', (select description like '%Vertraulich%' from public.orders where id = 'k178-1'));
set request.jwt.claim.sub = :A;
select pg_temp.t('vor der Übernahme: Zeile nicht lesbar', (select count(*) = 0 from public.orders where id like 'k178-%'));
with u as (update public.orders set description = 'y' where id = 'k178-1' returning 1) select count(*) from u;
select pg_temp.t('… und nicht änderbar', (pg_temp.o('k178-1')).description like '%Vertraulich%');
select pg_temp.t('Anfrage kommt an: nur Termin, PLZ und Ort', (select count(*) = 2 and bool_and(j ->> 'event_address' = 'Ludwigsburg' and j ->> 'description' = '' and (j ->> 'direct_view')::boolean and not j ?| array['client_name', 'contact_phone', 'client_id', 'client_phone', 'estimate_breakdown', 'health_consent_at', 'notes']) and not bool_or(j::text ~ 'Vertraulich|Geheimweg|Karla|15100000179') from public.razom_direct_requests() j));
select pg_temp.t('übernehmen', (public.razom_request_accept('k178-1') ->> 'ok')::boolean);
select pg_temp.t('danach vollständig lesbar', (select description like '%Vertraulich%' and event_address like 'Geheimweg%' from public.orders where id = 'k178-1'));
select pg_temp.t('ablehnen und weitergeben', (public.razom_request_decline('k178-2', 'market', '') ->> 'ok')::boolean);
select pg_temp.t('… danach nicht mehr bei mir', (pg_temp.o('k178-2')).preferred_translator_id is null and (select count(*) = 0 from public.razom_direct_requests()));
set request.jwt.claim.sub = :K2;
select pg_temp.t('andere Kunden sehen nichts', (select count(*) = 0 from public.orders where id like 'k178-%') and (select count(*) = 0 from public.razom_direct_requests()) and not (public.razom_request_release('k178-2') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
insert into public.orders (id, client_id, status, client_name, language, event_address, service_type, order_date, event_time, preferred_translator_id, direct_request) values ('k178-4', :K, 'offen', 'Karla Kundin', 'Russisch', 'Geheimweg 9, 71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '8 days', 'YYYY-MM-DD'), '10:00', :A, true);
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('keine Antwort: Kundin öffnet sie für alle', (public.razom_request_release('k178-4') ->> 'ok')::boolean);
select pg_temp.t('… Auswahl entfernt', (pg_temp.o('k178-4')).preferred_translator_id is null);
set request.jwt.claim.sub = :A;
select pg_temp.t('danach nicht mehr persönlich', (select count(*) = 0 from public.razom_direct_requests()));
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin sieht alle Anfragen', (select count(*) = 4 from public.orders where id like 'k178-%'));
reset role; reset request.jwt.claim.sub;
