-- RAZOM · Teil 212: fehlende Spalten. Stellt den alten Stand der echten Datenbank nach (ohne bio_*, Chat mit "text") und spielt die Migration ein.
\set ON_ERROR_STOP 1
create or replace function pg_temp.t(n text, ok boolean) returns void language plpgsql as $$ begin raise notice '% %', case when ok then '✓' else 'FAIL' end, n; end $$;
begin;
\set T '''00000000-0000-0000-0000-000000212101'''
\set A '''00000000-0000-0000-0000-000000212102'''
insert into auth.users (id) values (:T), (:A) on conflict do nothing;
insert into public.profiles (id, full_name, role) values (:T, 'Test Dolmetscher', 'client'), (:A, 'Test Admin', 'client') on conflict (id) do nothing;
update public.profiles set role = 'translator' where id = :T; update public.profiles set role = 'admin' where id = :A;
alter table public.profiles drop column if exists bio_de cascade, drop column if exists bio_ua cascade, drop column if exists bio_ru cascade;
alter table public.messages rename column content to "text";
alter table public.messages alter column "text" set not null;
insert into public.messages (id, order_id, sender_id, sender_role, "text") values ('m212', 'x212', :T, 'translator', 'Alte Nachricht');
\ir ../../supabase/migrations/20270101100211_teil212_fehlende_spalten.sql
select pg_temp.t('Alte Chattexte bleiben lesbar', (select content = 'Alte Nachricht' from public.messages where id = 'm212'));
insert into public.messages (id, order_id, sender_id, sender_role, content) values ('m212b', 'x212', :T, 'translator', 'Neu');
select pg_temp.t('Neue Nachricht nur mit content', (select content = 'Neu' from public.messages where id = 'm212b'));
select pg_temp.t('Nie gespeicherte Beschreibung ist NULL', (select bio_de is null and bio_ua is null and bio_ru is null from public.profiles where id = :T));
select set_config('request.jwt.claims', json_build_object('sub', :T, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', :T, true);
set local role authenticated;
update public.profiles set bio_de = 'Hallo', bio_ru = 'Привет', online_only = true, verification_status = 'approved', admin_note = 'selbst', b2b_verified = true where id = :T;
select pg_temp.t('Beschreibung wird gespeichert', (select bio_de = 'Hallo' and bio_ru = 'Привет' and online_only from public.profiles where id = :T));
select pg_temp.t('Status, Hinweis und Firmenprüfung setzt niemand selbst', (select verification_status is null and admin_note is null and b2b_verified is null from public.profiles where id = :T));
select set_config('request.jwt.claims', json_build_object('sub', :A, 'role', 'authenticated')::text, true), set_config('request.jwt.claim.sub', :A, true);
update public.profiles set verification_status = 'clarify', admin_note = 'Bitte Foto' where id = :T;
reset role;
select pg_temp.t('Admin darf beides setzen', (select verification_status = 'clarify' and admin_note = 'Bitte Foto' from public.profiles where id = :T));
rollback;
