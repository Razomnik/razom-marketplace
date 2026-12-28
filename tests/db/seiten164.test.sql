-- RAZOM · Teil 164: persönliche Seiten der Dolmetscher. Läuft nach den übrigen Tests in derselben Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   164 %', label; else raise exception 'FAIL 164 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.pg(tx jsonb, pub boolean default true, bl jsonb default '["reviews","services_and_prices","faq"]') returns text language sql as $$
  select format('select public.razom_page_save(%L::jsonb)', jsonb_build_object('published', pub, 'preset', 'warm_trust', 'style', 'formal', 'blocks', bl, 'texts', tx)) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set A '\'00000000-0000-0000-0000-000000164001\''
\set B '\'00000000-0000-0000-0000-000000164002\''
\set K '\'00000000-0000-0000-0000-000000164003\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:A, 'a164@x.de'), (:B, 'b164@x.de'), (:K, 'k164@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified) values (:A, 'a164@x.de', 'Anna Seite', 'translator', true, true), (:B, 'b164@x.de', 'Boris Seite', 'translator', true, true), (:K, 'k164@x.de', 'Karl Kunde', 'client', true, false);
insert into public.translator_prices (owner_id, price_key, price, hidden) select :A, key, 33, false from public.price_list where active and item_type = 'service' and unit = 'hour' order by sort limit 1;
insert into public.translator_prices (owner_id, price_key, price, hidden) select :A, key, 7, true from public.price_list where active and item_type = 'service' and unit <> 'hour' order by sort limit 1;
insert into public.translator_services (owner_id, title, item_type, category, unit, price, active) values (:A, 'Jobcenter-Paket', 'service', 'translation', 'fixed', 90, true), (:A, 'Alt', 'service', 'translation', 'fixed', 5, false), (:A, 'Treuerabatt', 'discount', 'discounts', 'fixed', 5, true);

set role anon;
select pg_temp.t('ohne Seite: nichts öffentlich', public.razom_page_get(:A) is null);
select pg_temp.t('Gast speichert nicht und liest die Tabelle nicht', pg_temp.err(pg_temp.pg('{}')) like '%permission denied%' and pg_temp.err('select * from public.translator_pages') like '%permission denied%' and pg_temp.err('select public.razom_page_prices(null)') like '%permission denied%');
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde hat keine Seite', pg_temp.err(pg_temp.pg('{}')) = 'RAZOM_PAGE:access');
select pg_temp.t('fremde Seite nicht änderbar', pg_temp.err(format('select public.razom_page_save(''{}'', %L)', :A)) = 'RAZOM_PAGE:access');
set request.jwt.claim.sub = :A;
select pg_temp.t('Entwurf mit Standardwerten', (select x ->> 'exists' = 'false' and x ->> 'own' = 'true' and x ->> 'preset' = 'clean_light' and jsonb_array_length(x -> 'prices') = 2 from public.razom_page_get(:A) x));
select pg_temp.t('direktes Schreiben gesperrt', pg_temp.err(format('insert into public.translator_pages (owner_id) values (%L)', :A)) like '%permission denied%');
select pg_temp.t('Telefon, Link, Messenger abgelehnt', pg_temp.err(pg_temp.pg('{"de":{"headline":"Ruf an 0176 1234567"}}')) = 'RAZOM_PAGE:contact:headline:de' and pg_temp.err(pg_temp.pg('{"ru":{"subheadline":"Пишите в Вайбер"}}')) = 'RAZOM_PAGE:contact:subheadline:ru'
  and pg_temp.err(pg_temp.pg('{"uk":{"faq":[{"q":"Де сайт?","a":"mein-dolmetscher.de"}]}}')) = 'RAZOM_PAGE:contact:faq:uk' and pg_temp.err(pg_temp.pg('{"de":{"summary":"anna (at) web (dot) de"}}')) = 'RAZOM_PAGE:contact:summary:de');
select pg_temp.t('beeidigt nur mit Nachweis', pg_temp.err(pg_temp.pg('{"ru":{"headline":"Присяжный переводчик"}}')) = 'RAZOM_PAGE:sworn:headline:ru');
select pg_temp.t('zu lang, falsches Design, doppelter Block', pg_temp.err(pg_temp.pg(jsonb_build_object('de', jsonb_build_object('headline', repeat('x', 71))))) = 'RAZOM_PAGE:long:headline:de'
  and pg_temp.err('select public.razom_page_save(''{"published":true,"preset":"neon","style":"formal","blocks":[]}'')') = 'RAZOM_PAGE:invalid' and pg_temp.err(pg_temp.pg('{}', true, '["faq","faq"]')) = 'RAZOM_PAGE:invalid' and pg_temp.err(pg_temp.pg('{}', true, '["hero"]')) = 'RAZOM_PAGE:invalid');
select pg_temp.t('normale Zahlen sind kein Kontakt', pg_temp.err(pg_temp.pg('{"de":{"headline":"Seit 2015 in 71638 Ludwigsburg, ab 30,00 € je Std.","summary":"Mo.–Fr. 09:00–17:00, ab 01.02.2027, z.B. Jobcenter"}}', false)) = '');
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('ausgeschaltet: nicht öffentlich', public.razom_page_get(:A) is null);
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('gespeichert', pg_temp.err(pg_temp.pg('{"de":{"headline":" Ruhig   zum Amt ","summary":"Hilfe beim Jobcenter","faq":[{"q":"Wie schnell?","a":"Meist am selben Tag."},{"q":"","a":""}]},"fr":{"headline":"x"}}')) = '');
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('öffentlich, Reihenfolge und Texte', (select x ->> 'preset' = 'warm_trust' and x -> 'blocks' = '["reviews","services_and_prices","faq"]' and x #>> '{texts,de,headline}' = 'Ruhig zum Amt' and jsonb_array_length(x #> '{texts,de,faq}') = 1 and not x -> 'texts' ? 'fr' and not x ? 'own' from public.razom_page_get(:A) x));
select pg_temp.t('nur eigene, sichtbare Preise', (select jsonb_agg((y ->> 'price')::numeric order by y ->> 'price') = '[33, 90]' and bool_and(y ->> 'note_de' = '') from jsonb_array_elements(public.razom_page_get(:A) -> 'prices') y));
select pg_temp.t('Kurztext in der Liste', public.razom_page_summaries() #>> array[:A, 'de'] = 'Hilfe beim Jobcenter');
set role authenticated; set request.jwt.claim.sub = :A; select pg_temp.t('Datenkopie mit Seite und Stufe', (select x #>> '{data,own_page,0,preset}' = 'warm_trust' and x -> 'data' ? 'translator_tier' and x -> 'data' ? 'own_services' from public.razom_settings_export() x));
select pg_temp.t('Preisblock aus', pg_temp.err(pg_temp.pg('{}', true, '["reviews"]')) = '');
set role anon; reset request.jwt.claim.sub; select pg_temp.t('dann auch keine Preise in der Antwort', public.razom_page_get(:A) -> 'prices' = '[]');
set role authenticated; set request.jwt.claim.sub = :B; select pg_temp.t('Tabelle: nur die eigene Zeile', (select count(*) = 0 from public.translator_pages));
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin speichert für einen Dolmetscher', (public.razom_page_save('{"published":true,"preset":"official_pro","style":"friendly","blocks":["services_and_prices"],"texts":{}}', :B) ->> 'preset') = 'official_pro');
reset role; reset request.jwt.claim.sub;
create temp table def164 as select id, default_translator_id from public.platform_settings;
update public.platform_settings set default_translator_id = :B;
set role anon;
select pg_temp.t('Standard-Konto: Preisliste für Kunden, ohne verborgene Tarife und Rabatte', (select jsonb_array_length(public.razom_page_get(:B) -> 'prices') = (select count(*) from public.price_list where active and client_visible and item_type in ('service', 'surcharge') and unit <> 'percent')) and jsonb_array_length(public.razom_page_get(:B) -> 'prices') > 3);
reset role;
update public.platform_settings s set default_translator_id = d.default_translator_id from def164 d where d.id = s.id;
-- Nachweis bestätigt, dann entzogen
select set_config('razom.trusted', '1', false);
update public.profiles set is_sworn = true, sworn_status = 'approved' where id = :B;
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('mit Nachweis erlaubt', pg_temp.err(pg_temp.pg('{"de":{"headline":"Beeidigter Dolmetscher"}}')) = '');
reset role; reset request.jwt.claim.sub; update public.profiles set sworn_status = 'rejected' where id = :B;
set role anon; select pg_temp.t('Nachweis entzogen: Text verschwindet', public.razom_page_get(:B) -> 'texts' = '{}');
reset role; update public.profiles set suspended = true where id = :B;
set role anon; select pg_temp.t('gesperrt: keine Seite', public.razom_page_get(:B) is null);
reset role; update public.profiles set erased_at = now() where id = :A;
select pg_temp.t('Konto gelöscht: Seite weg', not exists (select 1 from public.translator_pages where owner_id = :A));
select set_config('razom.trusted', '', false);
