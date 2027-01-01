-- RAZOM · Teil 212: „Kunden zeigen“ je Nachweis, gleiche Regel für Liste und Datei. Eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
\ir ../../supabase/migrations/20270101100214_teil212_nachweise_zeigen.sql
-- (nochmals, weil frühere Tests ältere Migrationen wiederholen)
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   212 %', label; else raise exception 'FAIL 212 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.slot(p uuid, s text) returns public.translator_documents language sql security definer as $$ select x from public.translator_documents x where x.translator_id = p and x.profile_slot = s $$;
create function pg_temp.files() returns text[] language sql as $$ select coalesce(array_agg(name order by name), '{}') from storage.objects where bucket_id = 'translator-docs' and name like '00000000-0000-0000-0000-000000212%' $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000212001\''
\set T '\'00000000-0000-0000-0000-000000212002\''
\set U '\'00000000-0000-0000-0000-000000212003\''
\set A '\'00000000-0000-0000-0000-000000212009\''
insert into auth.users (id, email) values (:K, 'k212@x.de'), (:T, 't212@x.de'), (:U, 'u212@x.de'), (:A, 'a212@x.de');
set session_replication_role = replica;
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, is_sworn, sworn_status, sworn_doc_base64, diploma_doc_base64) values
  (:K, 'k212@x.de', 'Karla Kundin', 'client', true, false, 'Ludwigsburg', false, 'none', null, null),
  (:T, 't212@x.de', 'Toni Wahl', 'translator', true, true, 'Stuttgart', true, 'approved', 'storage:00000000-0000-0000-0000-000000212002/nw-urk.pdf#2000', 'data:image/jpeg;base64,AAAA'),
  (:U, 'u212@x.de', 'Uli Neu', 'translator', true, true, 'Stuttgart', false, 'none', null, 'storage:00000000-0000-0000-0000-000000212002/nw-urk.pdf#2000'),
  (:A, 'a212@x.de', 'Ada Admin', 'admin', true, true, '', false, 'none', null, null);
set session_replication_role = origin;
insert into storage.objects (bucket_id, name) select 'translator-docs', '00000000-0000-0000-0000-000000212002/' || x from unnest(array['nw-urk.pdf', 'pub.pdf', 'aus.pdf', 'alt.pdf', 'pass.pdf', 'ang.pdf']) x;
set session_replication_role = replica;
insert into public.translator_documents (translator_id, kind, title, storage_path, mime, size_bytes, status, visibility, valid_until) values
  (:T, 'certificate', 'B2', '00000000-0000-0000-0000-000000212002/pub.pdf', 'application/pdf', 1, 'approved', 'public', null), (:T, 'bdue', 'BDÜ', '00000000-0000-0000-0000-000000212002/aus.pdf', 'application/pdf', 1, 'approved', 'hidden', null),
  (:T, 'certificate', 'Abgelaufen', '00000000-0000-0000-0000-000000212002/alt.pdf', 'application/pdf', 1, 'approved', 'public', current_date - 5), (:T, 'other', 'Reisepass', '00000000-0000-0000-0000-000000212002/pass.pdf', 'application/pdf', 1, 'approved', 'public', null),
  (:T, 'certificate', 'Nach Angebot', '00000000-0000-0000-0000-000000212002/ang.pdf', 'application/pdf', 1, 'approved', 'after_offer', null);
set session_replication_role = origin;

set role anon;
select pg_temp.t('Gast: nur der eingeschaltete Nachweis, auch im Speicher', pg_temp.files() = array['00000000-0000-0000-0000-000000212002/pub.pdf'] and (select array_agg(title) = array['B2'] from public.razom_shared_docs(:T)));
select pg_temp.t('Gast ruft razom_doc_show nicht auf', pg_temp.err('select public.razom_doc_show(''sworn'', ''public'')') like '%permission denied%');
select pg_temp.t('razom_doc_open ist intern', pg_temp.err('select public.razom_doc_open(null)') like '%permission denied%');
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kundin ohne Angebot ebenso', pg_temp.files() = array['00000000-0000-0000-0000-000000212002/pub.pdf']);
select pg_temp.t('Kundin darf nichts zeigen', pg_temp.err('select public.razom_doc_show(''sworn'', ''public'')') = 'RAZOM_DOC:access');
set request.jwt.claim.sub = :T;
select pg_temp.t('Urkunde ist von selbst aus', (pg_temp.slot(:T, 'sworn')).id is null);
select pg_temp.t('Foto im alten Format: bitte neu hochladen', public.razom_doc_show('diploma', 'public') ->> 'reason' = 'file');
select pg_temp.t('falsche Werte', pg_temp.err('select public.razom_doc_show(''pass'', ''public'')') = 'RAZOM_DOC:value' and pg_temp.err('select public.razom_doc_show(''sworn'', null)') = 'RAZOM_DOC:value');
select pg_temp.t('einschalten: wartet auf RAZOM', public.razom_doc_show('sworn', 'public') -> 'doc' ->> 'status' = 'pending');
select pg_temp.t('zweimal einschalten: ein Eintrag', (public.razom_doc_show('sworn', 'public') ->> 'ok')::boolean and (select count(*) = 1 from public.translator_documents where translator_id = :T and profile_slot = 'sworn'));
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('vor der Prüfung nicht sichtbar', pg_temp.files() = array['00000000-0000-0000-0000-000000212002/pub.pdf']);
set role authenticated; set request.jwt.claim.sub = :A;
update public.translator_documents set status = 'approved' where translator_id = :T and profile_slot = 'sworn';
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('nach der Prüfung sichtbar', '00000000-0000-0000-0000-000000212002/nw-urk.pdf' = any (pg_temp.files()) and (select count(*) = 2 from public.razom_shared_docs(:T)));
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('ausschalten', (public.razom_doc_show('sworn', 'hidden') ->> 'ok')::boolean);
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('… sofort wieder zu', pg_temp.files() = array['00000000-0000-0000-0000-000000212002/pub.pdf']);
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('wieder einschalten: neue Prüfung', public.razom_doc_show('sworn', 'after_offer') -> 'doc' ->> 'status' = 'pending');
select pg_temp.t('Beeidigung bleibt dabei bestätigt', (select sworn_status = 'approved' from public.profiles where id = :T));
update public.profiles set sworn_doc_base64 = 'storage:00000000-0000-0000-0000-000000212002/nw-neu.pdf#9' where id = :T;
select pg_temp.t('neue Datei ist wieder aus', (pg_temp.slot(:T, 'sworn')).id is null);
set request.jwt.claim.sub = :U;
select pg_temp.t('fremde Datei geht nicht', public.razom_doc_show('diploma', 'public') ->> 'reason' = 'file');
-- Verweis auf fremden Ordner öffnet die Datei nicht
reset role; reset request.jwt.claim.sub;
set session_replication_role = replica;
insert into public.translator_documents (translator_id, kind, title, storage_path, mime, size_bytes, status, visibility) values (:U, 'certificate', 'Trick', '00000000-0000-0000-0000-000000212002/nw-urk.pdf', 'application/pdf', 1, 'approved', 'public');
set session_replication_role = origin;
select pg_temp.t('fremder Verweis öffnet nichts', not public.razom_doc_shared('00000000-0000-0000-0000-000000212002/nw-urk.pdf'));
-- Gruppenschalter aus Teil 182
insert into public.user_preferences (user_id, translator) values (:T, '{"show": {"cert": false, "price": false}, "radius": 20}') on conflict (user_id) do update set translator = excluded.translator;
\ir ../../supabase/migrations/20270101100214_teil212_nachweise_zeigen.sql
select pg_temp.t('ausgeblendete Gruppe: Dokument ist aus, Gruppe geht auf, Preis und Rest bleiben', (select visibility = 'hidden' from public.translator_documents where translator_id = :T and title = 'B2')
  and (select translator -> 'show' ->> 'cert' = 'true' and translator -> 'show' ->> 'price' = 'false' and translator ->> 'radius' = '20' from public.user_preferences where user_id = :T));
