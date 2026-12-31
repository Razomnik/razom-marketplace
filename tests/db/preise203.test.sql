-- RAZOM · Teil 203: Preise mit freiem Abrechnungsschritt, Mindestpreis, Speicher für Nachweise. Eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
alter table public.profiles add column if not exists custom_tariffs jsonb;   -- Altbestand, fehlt im Gerüst stub.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   203 %', label; else raise exception 'FAIL 203 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set A '\'00000000-0000-0000-0000-000000203001\''
\set B '\'00000000-0000-0000-0000-000000203002\''
\set K '\'00000000-0000-0000-0000-000000203009\''
insert into auth.users (id, email) values (:A, 'a203@x.de'), (:B, 'b203@x.de'), (:K, 'k203@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:A, 'a203@x.de', 'Anna Schritt', 'translator', true, true, 'Stuttgart', '71/203/00001', true, true),
  (:B, 'b203@x.de', 'Boris Alt', 'translator', true, true, 'Stuttgart', '71/203/00002', true, true),
  (:K, 'k203@x.de', 'Karla Kundin', 'client', true, false, 'Ludwigsburg', null, false, false);
create temp table sett as select id, remote_min_price from public.platform_settings;
select pg_temp.t('neue Umgebung ohne Mindestpreis', (select column_default = '0' from information_schema.columns where table_schema = 'public' and table_name = 'platform_settings' and column_name = 'remote_min_price'));
update public.platform_settings set remote_min_price = 0;

set role authenticated; set request.jwt.claim.sub = :A;
update public.profiles set remote_available = true, remote_price = 5, custom_tariffs = '[{"id":"l43_call","name":"Telefonanruf (Pauschale)","unit":"piece","price":5,"fixed":true}]' where id = :A;
select pg_temp.t('Telefonanruf für 5 €', (select remote_price = 5 from public.profiles where id = :A));
update public.profiles set hourly_rate = 30, billing_takt = 30, remote_price = 0.5,
  custom_tariffs = '[{"id":"l43_hour","name":"Dolmetschen","unit":"interval_30","price":15},{"id":"l43_call","name":"Telefonanruf","unit":"minute","price":0.5}]' where id = :A;
select pg_temp.t('0,50 € je Minute', (select remote_price = 0.5 from public.profiles where id = :A));
update public.profiles set billing_takt = 45, hourly_rate = 26.67 where id = :A;
select pg_temp.t('Takt 45 Minuten', (select billing_takt = 45 from public.profiles where id = :A));
select pg_temp.t('Takt 0 abgelehnt', pg_temp.err(format('update public.profiles set billing_takt = 0 where id = %L', :A)) like '%profiles_prices_chk%');
select pg_temp.t('Preis 0 abgelehnt', pg_temp.err(format('update public.profiles set remote_price = 0 where id = %L', :A)) like '%remote_price_min%');
select pg_temp.t('über 9.999 € abgelehnt', pg_temp.err(format('update public.profiles set remote_price = 10000 where id = %L', :A)) like '%remote_price_min%');
update public.profiles set hourly_rate = 30, billing_takt = 30 where id = :A;
reset role; reset request.jwt.claim.sub; update public.platform_settings set remote_min_price = 20;
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Mindestpreis der Verwaltung gilt nicht für den Preis je Minute', pg_temp.err(format('update public.profiles set remote_price = 0.6 where id = %L', :A)) = '');
set request.jwt.claim.sub = :B;
select pg_temp.t('… aber für die Pauschale', pg_temp.err(format('update public.profiles set remote_available = true, remote_price = 19 where id = %L', :B)) like '%remote_price_min%');
update public.profiles set hourly_rate = 40, remote_available = true, remote_price = 25, custom_tariffs = '[{"id":"l43_hour","name":"Dolmetschen (pro Stunde)","unit":"hour","price":40},{"id":"l43_call","name":"Telefonanruf (Pauschale)","unit":"piece","price":25,"fixed":true}]' where id = :B;
reset role; reset request.jwt.claim.sub; update public.platform_settings p set remote_min_price = s.remote_min_price from sett s where s.id = p.id;

set role authenticated; set request.jwt.claim.sub = :K;
create temp table cat as select j from public.razom_client_catalog() j;
select pg_temp.t('Katalog: Preis je Schritt und Anruf', (select j -> 'price' = '{"hour":30.00,"step":{"price":15,"unit":"interval_30"},"call":{"price":0.5,"unit":"minute"}}'::jsonb from cat where j ->> 'id' = :A));
select pg_temp.t('altes Profil: Stundensatz wie bisher', (select j -> 'price' ->> 'hour' = '40' and not (j -> 'price') ? 'step' and j -> 'price' -> 'call' = '{"price":25,"unit":"piece"}'::jsonb from cat where j ->> 'id' = :B));
select pg_temp.t('Hilfsfunktion gesperrt', pg_temp.err('select public.razom_rate_step(''[]'', ''l43_hour'')') like '%permission denied%');
select pg_temp.t('Kundin sieht keine Nachweise des Profils', (select count(*) = 0 from public.profiles where id = :A));
reset role;
select pg_temp.t('Schritt 20 Minuten', public.razom_rate_step('[{"id":"l43_hour","unit":"interval_n","ul":"20","price":10}]', 'l43_hour', 30) = '{"price":10,"unit":"interval_n","ul":"20"}');
select pg_temp.t('Stundensatz später geändert: Schritt gilt nicht mehr', public.razom_rate_step('[{"id":"l43_hour","unit":"interval_30","price":15}]', 'l43_hour', 45) is null);
select pg_temp.t('kaputte Angaben ergeben nichts', public.razom_rate_step('[{"id":"l43_call","unit":"interval_n","ul":"x","price":5},7]', 'l43_call') is null and public.razom_rate_step('[{"id":"l43_call","unit":"piece","price":"abc"}]', 'l43_call') is null and public.razom_rate_step('"x"', 'l43_call') is null);
insert into public.user_preferences (user_id, translator) values (:A, '{"show":{"price":false}}') on conflict (user_id) do update set translator = excluded.translator;
select pg_temp.t('Vorliebe greift', not public.razom_pref_show(:A, 'price'));
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Preise ausgeblendet: auch Schritt und Anruf', (select j -> 'price' = 'null'::jsonb from public.razom_client_catalog() j where j ->> 'id' = :A));
reset role; reset request.jwt.claim.sub;
drop table cat; drop table sett;
