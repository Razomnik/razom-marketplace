-- RAZOM · Teil 182: Vorlieben. Läuft nach den übrigen Tests.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
\ir ../../supabase/migrations/20270101100182_teil182_vorlieben.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   182 %', label; else raise exception 'FAIL 182 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
\set A '\'00000000-0000-0000-0000-000000182001\''
\set K '\'00000000-0000-0000-0000-000000182009\''
create function pg_temp.c() returns jsonb language sql as $$ select x from public.razom_client_catalog() x where x ->> 'id' = '00000000-0000-0000-0000-000000182001' $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
set session_replication_role = replica;
insert into auth.users (id, email) values (:A, 'a182@x.de'), (:K, 'k182@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, is_visible_in_catalog, city, phone, address, tax_number, has_tax_number, tax_verified, hourly_rate) values
  (:A, 'a182@x.de', 'Anna Eins', 'translator', true, true, true, 'Stuttgart', '+4915100000182', 'Privatweg 1, 70173 Stuttgart', '71/182/00001', true, true, 40), (:K, 'k182@x.de', 'Karla Kundin', 'client', true, false, false, null, null, null, null, false, false, null);
insert into public.translator_documents (id, translator_id, kind, title, storage_path, mime, size_bytes, status, visibility) values
  (gen_random_uuid(), :A, 'certificate', 'Zertifikat C1', 'x182/1', 'application/pdf', 10, 'approved', 'public'), (gen_random_uuid(), :A, 'other', 'Ehrenamtsausweis', 'x182/2', 'application/pdf', 10, 'approved', 'public'),
  (gen_random_uuid(), :A, 'other', 'Грамота от мэра', 'x182/3', 'application/pdf', 10, 'approved', 'public'), (gen_random_uuid(), :A, 'other', 'Reisepass', 'x182/4', 'application/pdf', 10, 'approved', 'public');
set session_replication_role = origin;

set role anon;
select pg_temp.t('Gast: kein Zugriff', pg_temp.err('select * from public.user_preferences') like '%permission denied%' and pg_temp.err('select public.razom_prefs_set(''client'', ''{}'')') like '%permission denied%');
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('direktes Schreiben geht nicht', pg_temp.err('insert into public.user_preferences (user_id) values (auth.uid())') like '%permission denied%');
select pg_temp.t('Kunde speichert, Fremdes fällt weg', (select (r ->> 'ok')::boolean and r -> 'value' = '{"preset":"compact","lang":"Russisch","fmt":"remote","city":"","sworn":true,"sort":"rating","detail":"compact","hints":false,"bonus":true}'
  from public.razom_prefs_set('client', '{"preset":"compact","lang":"Russisch","fmt":"remote","city":"<b>x</b>","sworn":true,"sort":"rating","detail":"compact","hints":false,"bonus":"ja","phone":"+49151","role":"admin"}') r));
select pg_temp.t('Kunde schreibt keinen Dolmetscher-Bereich', public.razom_prefs_set('translator', '{}') ->> 'reason' = 'access');
select pg_temp.t('falsche Eingabe', public.razom_prefs_set('admin', '{}') ->> 'reason' = 'input' and public.razom_prefs_set('client', '[]') ->> 'reason' = 'input');
select pg_temp.t('Katalog: ohne Einstellung alles Freigegebene, nie der Ausweis', (select pg_temp.c() -> 'price' ->> 'hour' = '40' and jsonb_array_length(pg_temp.c() -> 'docs') = 3));

set request.jwt.claim.sub = :A;
select pg_temp.t('Dolmetscher speichert', (select r -> 'value' -> 'langs' = '["Russisch"]' and r -> 'value' -> 'cities' = '["Esslingen", "Stuttgart"]' and r -> 'value' ->> 'min_rate' = '30' and r -> 'value' -> 'radius' = 'null' and r -> 'value' -> 'cats' = '["behoerde"]'
    and r -> 'value' -> 'quiet' = '{"on":true,"from":"22:00","to":"08:00"}' and (r -> 'value' -> 'blocks' ->> 'news')::boolean = false and (r -> 'value' -> 'blocks' ->> 'kpi')::boolean
  from public.razom_prefs_set('translator', '{"langs":["Russisch","Klingonisch"],"cities":["Stuttgart","Esslingen","Weg 5"],"min_rate":"30","radius":"-4","cats":["behoerde","diagnose"],"blocks":{"news":false},"show":{"price":false,"volunteer":false,"thanks":false,"phone":true},"quiet":{"on":true,"from":"25:99"}}') r));
select pg_temp.t('fremde Zeile nicht lesbar', (select count(*) = 1 from public.user_preferences));
set request.jwt.claim.sub = :K;
select pg_temp.t('Katalog: Preis, Dankschreiben und Ehrenamtsausweis ausgeblendet', (select pg_temp.c() -> 'price' = 'null' and pg_temp.c() -> 'docs' = '[{"kind":"certificate","title":"Zertifikat C1"}]'));
select pg_temp.t('Nachweise auch direkt nicht lesbar', (select count(*) = 1 and not bool_or(title ~ 'Грамота|Ehrenamt|Reisepass') from public.translator_documents where translator_id = :A));
select pg_temp.t('Preise auch in Karte und Liste weg', (select public.razom_client_prices(:A) = '[]' and not bool_or(j ? 'hourly_rate' or j ? 'custom_tariffs') from public.razom_public_translators(:A) j));
select pg_temp.t('Kontakt, Adresse, Steuer nie dabei', (select not (pg_temp.c()::text || j::text) ~* '15100000182|Privatweg|71/182|a182@' from public.razom_public_translators(:A) j));
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Ruhezeit über Mitternacht', (select bool_and(public.razom_quiet_at('{"on":true,"from":"22:00","to":"08:00"}', x) = y) from (values ('21:59'::time, false), ('22:00', true), ('03:00', true), ('08:00', false)) v(x, y))
  and not public.razom_quiet_at('{"on":false,"from":"22:00","to":"08:00"}', '23:00') and public.razom_quiet_at('{"on":true,"from":"12:00","to":"14:00"}', '13:00') and not public.razom_quiet_now(:K));
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('steht im Datenexport', (select jsonb_array_length(public.razom_my_data_export() -> 'data' -> 'preferences') = 1));
reset role; reset request.jwt.claim.sub;
set session_replication_role = replica; set session_replication_role = origin;
update public.profiles set erased_at = now() where id = :A;
select pg_temp.t('mit dem Konto gelöscht', (select count(*) = 0 from public.user_preferences where user_id = :A));
