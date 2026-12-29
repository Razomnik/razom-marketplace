-- RAZOM · Teil 187: Abschlusscode getrennt vom Auftrag, freigegebene Nachweise ohne Prüfvermerk. Eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   187 %', label; else raise exception 'FAIL 187 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
create function pg_temp.c(p text) returns public.order_codes language sql security definer as $$ select x from public.order_codes x where x.order_id = p $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000187001\''
\set T '\'00000000-0000-0000-0000-000000187002\''
insert into auth.users (id, email) values (:K, 'k187@x.de'), (:T, 't187@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:K, 'k187@x.de', 'Karla Kundin', 'client', true, false, 'Ludwigsburg', null, false, false), (:T, 't187@x.de', 'Toni Wahl', 'translator', true, true, 'Stuttgart', '71/187/00001', true, true);
insert into public.orders (id, client_id, translator_id, status, agreed_price, payment_status, completion_code) values
  ('o187a', :K, :T, 'angenommen', 80, 'escrow_held', '4711'), ('o187b', :K, :T, 'angenommen', 80, 'escrow_held', '0815'), ('o187c', :K, :T, 'angenommen', 80, 'escrow_held', '1234');
select pg_temp.t('Code liegt nicht mehr am Auftrag', (pg_temp.o('o187a')).completion_code is null and (pg_temp.c('o187a')).code = '4711');

set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher bekommt keine Codes', public.razom_my_codes() = '{}'::jsonb and pg_temp.err('select 1 from public.order_codes') like '%permission denied%');
update public.orders set completion_code = '9999' where id = 'o187a';
select pg_temp.t('… und setzt keinen', (pg_temp.c('o187a')).code = '4711');
update public.orders set status = 'bezahlt', payment_status = 'paid_out', completion_confirmed_at = now() where id = 'o187a';
select pg_temp.t('ohne Prüfung kein Abschluss', (pg_temp.o('o187a')).status = 'angenommen');
select pg_temp.t('falscher Code', public.razom_complete_check('o187a', '0000') ->> 'reason' = 'wrong' and (pg_temp.c('o187a')).tries = 1);
select pg_temp.t('richtiger Code', public.razom_complete_check('o187a', ' 4711 ') ->> 'ok' = 'true');
update public.orders set status = 'bezahlt', payment_status = 'paid_out', completion_confirmed_at = now() where id = 'o187a';
select pg_temp.t('danach Abschluss mit Auszahlungsfrist', o.status = 'bezahlt' and o.payout_due_at > now() + interval '23 hours') from pg_temp.o('o187a') o;
select count(public.razom_complete_check('o187b', '1111')) from generate_series(1, 5);
select pg_temp.t('nach fünf Versuchen gesperrt, auch mit richtigem Code', public.razom_complete_check('o187b', '0815') ->> 'reason' = 'tries');
set request.jwt.claim.sub = :K;
select pg_temp.t('Kundin sieht ihre Codes', public.razom_my_codes() = '{"o187b": "0815", "o187c": "1234"}'::jsonb);
select pg_temp.t('Kundin prüft nicht für den Dolmetscher', public.razom_complete_check('o187c', '1234') ->> 'reason' = 'state');
update public.orders set online_confirmed_at = now() where id = 'o187b';
set request.jwt.claim.sub = :T;
select pg_temp.t('online bestätigt: ohne Code', public.razom_complete_check('o187b') ->> 'ok' = 'true');
reset role; reset request.jwt.claim.sub;
update public.orders set status = 'offen', translator_id = null, payment_status = 'unpaid' where id = 'o187c';
select pg_temp.t('zurückgelegt: Code entfällt', (pg_temp.c('o187c')).code is null);
delete from public.orders where id = 'o187a';
select pg_temp.t('Auftrag gelöscht: Code auch', (pg_temp.c('o187a')).code is null);
-- Bestand
alter table public.orders disable trigger user; update public.orders set completion_code = '7777', status = 'angenommen' where id = 'o187c'; alter table public.orders enable trigger user;
\ir ../../supabase/migrations/20270101100187_teil187_abschlusscode.sql
select pg_temp.t('vorhandener Code wird verschoben', (pg_temp.c('o187c')).code = '7777' and (pg_temp.o('o187c')).completion_code is null);
-- Nachweise
set session_replication_role = replica;
insert into public.translator_documents (translator_id, kind, title, storage_path, mime, size_bytes, status, visibility, review_note) values
  (:T, 'diploma', 'Offen', 'x187/a', 'application/pdf', 1, 'approved', 'public', 'intern'), (:T, 'diploma', 'Kunden', 'x187/b', 'application/pdf', 1, 'approved', 'after_offer', 'intern'),
  (:T, 'diploma', 'Verborgen', 'x187/c', 'application/pdf', 1, 'approved', 'hidden', 'intern'), (:T, 'diploma', 'Ungeprüft', 'x187/d', 'application/pdf', 1, 'pending', 'public', '');
set session_replication_role = origin;
set role anon;
select pg_temp.t('Gast: nur Öffentliches', (select array_agg(title) = array['Offen'] from public.razom_shared_docs(:T)) and pg_temp.err('select id from public.translator_documents') like '%permission denied%');
reset role;
insert into public.user_preferences (user_id, translator) values (:T, '{"show": {"cert": false}}') on conflict (user_id) do update set translator = excluded.translator;
set role anon;
select pg_temp.t('im Profil ausgeblendet: auch hier nicht (Teil 182)', (select count(*) = 0 from public.razom_shared_docs(:T)));
reset role; delete from public.user_preferences where user_id = :T;
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kundin mit Auftrag: auch „nach Angebot“', (select count(*) = 2 from public.razom_shared_docs(:T)));
select pg_temp.t('… Tabelle selbst bleibt zu', (select count(*) = 0 from public.translator_documents));
set request.jwt.claim.sub = :T;
select pg_temp.t('eigene Nachweise vollständig', (select count(*) = 4 from public.translator_documents where translator_id = :T));
reset role; reset request.jwt.claim.sub;
