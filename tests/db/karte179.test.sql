-- RAZOM · Teil 179: Preisliste im Katalog, Anfrage „Kurz“ ohne Tag. Läuft nach katalog178 in derselben Datenbank, eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   179 %', label; else raise exception 'FAIL 179 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set A '\'00000000-0000-0000-0000-000000179001\''
\set B '\'00000000-0000-0000-0000-000000179002\''
\set K '\'00000000-0000-0000-0000-000000179009\''
insert into auth.users (id, email) values (:A, 'a179@x.de'), (:B, 'b179@x.de'), (:K, 'k179@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:A, 'a179@x.de', 'Anna Preis', 'translator', true, true, 'Stuttgart', '71/179/00001', true, true),
  (:B, 'b179@x.de', 'Boris Ungeprüft', 'translator', true, false, 'Stuttgart', null, false, false),
  (:K, 'k179@x.de', 'Karla Kundin', 'client', true, false, 'Ludwigsburg', null, false, false);
insert into public.translator_prices (owner_id, price_key, price, hidden) select o, key, 33, false from public.price_list, (values (:A::uuid), (:B::uuid)) v(o) where active and item_type = 'service' order by sort limit 8;

set role anon;
select pg_temp.t('Gast liest keine Preisliste', pg_temp.err(format('select public.razom_client_prices(%L)', :A)) like '%permission denied%');
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('interne Funktion bleibt gesperrt', pg_temp.err(format('select public.razom_page_prices(%L)', :A)) like '%permission denied%');
select pg_temp.t('Kundin sieht alle eigenen Preise mit Einheit', (select jsonb_array_length(j) = 4 and not exists (select 1 from jsonb_array_elements(j) x where x ->> 'unit' is null or (x ->> 'price')::numeric <> 33) from public.razom_client_prices(:A) j));
select pg_temp.t('ungeprüfte Person: nichts', public.razom_client_prices(:B) is null);
reset role; set session_replication_role = replica;
insert into public.translator_pages (owner_id, published, blocks) values (:A, true, array['faq']);
set session_replication_role = origin; set role authenticated;
select pg_temp.t('Preise auf der eigenen Seite ausgeblendet: auch hier nicht', public.razom_client_prices(:A) = '[]'::jsonb);
reset role; update public.profiles set is_visible_in_catalog = false where id = :A; set role authenticated;
select pg_temp.t('nicht im Katalog: nichts', public.razom_client_prices(:A) is null);
reset role; update public.profiles set is_visible_in_catalog = true where id = :A; set role authenticated;

insert into public.orders (id, client_id, status, client_name, contact_phone, language, description, event_address, service_type, order_date, event_time, preferred_translator_id, direct_request, estimate_breakdown)
  values ('k179-1', :K, 'offen', 'Karla Kundin', '+4915100000179', 'Russisch', 'Vertraulich: Geheimweg 9, Anruf 0151', 'Stuttgart', 'oral_onsite', null, null, :A, true, '{"quick": true, "city": "Stuttgart", "files": [{"path": "x/k179-1/brief.jpg"}]}');
select pg_temp.t('Anfrage ohne Tag gespeichert und zugeordnet', (pg_temp.o('k179-1')).direct_request and (pg_temp.o('k179-1')).preferred_translator_id::text = :A and (pg_temp.o('k179-1')).order_date is null);
set request.jwt.claim.sub = :A;
select pg_temp.t('vor der Übernahme: Zeile nicht lesbar', (select count(*) = 0 from public.orders where id = 'k179-1'));
select pg_temp.t('… Anfrage kommt an, ohne Text, Anhang und Nummer', (select count(*) = 1 and not bool_or(j::text ~ 'Vertraulich|Geheimweg|brief.jpg|15100000179|Karla') from public.razom_direct_requests() j));
select pg_temp.t('Übernahme ohne Tag', (public.razom_request_accept('k179-1') ->> 'ok')::boolean);
select pg_temp.t('danach Text und Anhang lesbar', (select description like '%Geheimweg%' and estimate_breakdown -> 'files' -> 0 ->> 'path' = 'x/k179-1/brief.jpg' from public.orders where id = 'k179-1'));
reset role; reset request.jwt.claim.sub;
