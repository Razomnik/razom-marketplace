-- RAZOM · Teil 168: Kunde bleibt Kunde, bis der Admin die Bewerbung als Dolmetscher freigibt. Läuft nach den übrigen Tests in derselben Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   168 %', label; else raise exception 'FAIL 168 %', label; end if; end $$;
create function pg_temp.denied(label text, q text) returns void language plpgsql as $$
declare n integer; begin
  begin execute q; get diagnostics n = row_count; exception when insufficient_privilege or check_violation then raise notice 'ok   168 %', label; return; end;
  if n = 0 then raise notice 'ok   168 %', label; else raise exception 'FAIL 168 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000168001\''
\set K2 '\'00000000-0000-0000-0000-000000168002\''
\set ALT '\'00000000-0000-0000-0000-000000168003\''
\set LEER '\'00000000-0000-0000-0000-000000168004\''
\set AKTIV '\'00000000-0000-0000-0000-000000168005\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
\set F '\'{"full_name":"Olena Muster","city":"Stuttgart","languages":"Ukrainisch,Russisch","phone":"+4915112345678","tax_number":"","is_sworn":true,"sworn_court":"LG Stuttgart","about":"5 Jahre Jobcenter","partner_terms_version":"2026-12-28","role":"admin","status":"approved"}\''
insert into auth.users (id, email) values (:K, 'k168@x.de'), (:K2, 'm168@x.de'), (:ALT, 'a168@x.de'), (:LEER, 'l168@x.de'), (:AKTIV, 'z168@x.de');

set role authenticated; set request.jwt.claim.sub = :K;
insert into public.profiles (id, email, full_name, role, is_verified) values (:K, 'k168@x.de', 'Olena M', 'translator', true);
select pg_temp.t('neues Konto ist Kunde', role = 'client' and translator_status = 'none') from public.profiles where id = :K;
select pg_temp.t('Pflichtfelder', r ->> 'reason' = 'fields' and r -> 'fields' = '["full_name","city","languages","phone","tax_number","partner_terms_version"]') from public.razom_application_save('{"tax_number":"12"}') r;
select pg_temp.t('Bewerbung gespeichert, nur bekannte Felder', (r ->> 'ok')::boolean and r #>> '{application,status}' = 'pending' and not (r #> '{application,data}') ? 'role' and r #>> '{application,data,partner_terms_accepted_at}' is not null) from public.razom_application_save(:F) r;
select pg_temp.t('wartet, Rolle bleibt Kunde', role = 'client' and translator_status = 'pending' and coalesce(tax_number, '') = '') from public.profiles where id = :K;
select pg_temp.denied('Status nicht direkt änderbar', $q$update public.translator_applications set status = 'approved'$q$);
select pg_temp.denied('nicht direkt einfügbar', $q$insert into public.translator_applications (user_id) values (auth.uid())$q$);
update public.profiles set role = 'translator', translator_status = 'approved', is_verified = true where id = :K;
select pg_temp.t('Selbst-Freigabe wirkungslos', role = 'client' and translator_status = 'pending') from public.profiles where id = :K;
select pg_temp.t('Entscheiden nur Admin', public.razom_application_decide(:K, 'approve') ->> 'reason' = 'admin');
select pg_temp.t('keine Börse, kein Arbeitsbereich', not public.razom_market_access() and (select count(*) from public.razom_market_orders()) = 0 and not public.razom_is_active_translator());
insert into public.translator_documents (translator_id, storage_path, mime, size_bytes) values (:K, :K || '/a.pdf', 'application/pdf', 100);
select pg_temp.t('Datenkopie enthält die Bewerbung', jsonb_array_length(r #> '{data,translator_application}') = 1) from public.razom_my_data_export() r;

set request.jwt.claim.sub = :K2;
insert into public.profiles (id, email, full_name, role) values (:K2, 'm168@x.de', 'Mark Zwei', 'client');
select pg_temp.t('fremde Bewerbung unsichtbar', (select count(*) from public.translator_applications) = 0);
select public.razom_application_save(:F); insert into public.translator_documents (translator_id, storage_path, mime, size_bytes) values (:K2, :K2 || '/a.pdf', 'application/pdf', 100);
select public.razom_application_withdraw();
select pg_temp.t('zurückziehen löscht alles', (select count(*) from public.translator_applications) = 0 and (select count(*) from public.translator_documents where translator_id = :K2) = 0 and (select translator_status from public.profiles where id = :K2) = 'none');
select public.razom_application_save(:F);

set request.jwt.claim.sub = :ADM;
select pg_temp.t('Plan für heute zeigt die Bewerbung', exists (select 1 from jsonb_array_elements(r -> 'items') x where x ->> 'entity_id' = :K and x ->> 'code' = 'no_tax' and x ->> 'name' = 'Olena Muster')
  or (r ->> 'total')::int > 30) from public.razom_day_plan() r;
select pg_temp.t('ohne Steuernummer keine Freigabe', public.razom_application_decide(:K, 'approve') ->> 'reason' = 'app_tax');
select public.razom_application_decide(:K, 'ask', 'Bitte Steuernummer');
select pg_temp.t('Rückfrage', (select note = 'Bitte Steuernummer' and status = 'pending' from public.translator_applications where user_id = :K));
select pg_temp.t('Ablehnen', public.razom_application_decide(:K2, 'reject', 'Zurzeit kein Bedarf') ->> 'translator_status' = 'rejected' and public.razom_application_decide(:K2, 'approve') ->> 'reason' = 'app_state');
set request.jwt.claim.sub = :K2;
select public.razom_application_save(:F);
select pg_temp.t('nach Ablehnung neu bewerben', (select note = '' and status = 'pending' from public.translator_applications) and (select translator_status from public.profiles where id = :K2) = 'pending');
set request.jwt.claim.sub = :K;
select public.razom_application_save(jsonb_set(:F, '{tax_number}', '"71/123/45678"'));
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Freigabe', r ->> 'role' = 'translator' and r ->> 'translator_status' = 'approved' and (r ->> 'is_verified')::boolean) from public.razom_application_decide(:K, 'approve') r;
select pg_temp.t('Angaben im Profil, Beeidigung bleibt zu prüfen', p.city = 'Stuttgart' and to_jsonb(p) ->> 'languages' = 'Russisch,Ukrainisch' and p.tax_number = '71/123/45678' and p.tax_verified and p.sworn_status = 'pending' and p.partner_terms_version = '2026-12-28') from public.profiles p where id = :K;
select pg_temp.t('keine zweite Kopie', data = '{}'::jsonb and status = 'approved') from public.translator_applications where user_id = :K;
set request.jwt.claim.sub = :K;
select pg_temp.t('freigegeben: keine neue Bewerbung, kein Zurückziehen', public.razom_application_save(:F) ->> 'reason' = 'role' and public.razom_application_withdraw() ->> 'reason' = 'role');
update public.profiles set tax_number = '71/123/45999' where id = :K;
select pg_temp.t('neue Steuernummer: Arbeitsbereich bleibt offen', role = 'translator' and translator_status = 'approved') from public.profiles where id = :K;
set request.jwt.claim.sub = :ADM;
select public.admin_member_set(:K, 'role_client');
select pg_temp.t('zurück zum Kunden', (select role = 'client' and translator_status = 'none' from public.profiles where id = :K));

-- Bestand: nie freigegebene Konten werden Kunden, tätige bleiben Dolmetscher
reset role; reset request.jwt.claim.sub;
insert into public.profiles (id, email, full_name, role, is_verified, has_tax_number, tax_number, city, languages) values (:ALT, 'a168@x.de', 'Alt Wartend', 'translator', false, true, '71/123/45111', 'Bonn', '["Russisch","Ukrainisch"]'), (:LEER, 'l168@x.de', 'Leer Neu', 'translator', false, false, '', '', '[]'), (:AKTIV, 'z168@x.de', 'Zoe Aktiv', 'translator', false, true, '71/123/45222', '', '[]');
insert into public.orders (id, client_id, translator_id, status) values ('o168', :K2, :AKTIV, 'angenommen');
\set QUIET on
\ir ../../supabase/migrations/20270101100168_teil168_dolmetscher_bewerbung.sql
select pg_temp.t('wartendes Konto wird Bewerbung', p.role = 'client' and p.translator_status = 'pending' and p.is_verified and a.data ->> 'tax_number' = '71/123/45111' and a.data ->> 'languages' = 'Russisch, Ukrainisch' and exists (select 1 from public.clients c where c.profile_id = p.id)) from public.profiles p join public.translator_applications a on a.user_id = p.id where p.id = :ALT;
select pg_temp.t('leeres Konto wird Kunde ohne Bewerbung', role = 'client' and translator_status = 'none') from public.profiles where id = :LEER;
select pg_temp.t('Konto mit Aufträgen bleibt Dolmetscher', role = 'translator' and translator_status = 'approved') from public.profiles where id = :AKTIV;
update public.profiles set erased_at = now() where id = :ALT;
select pg_temp.t('Konto gelöscht: Bewerbung weg', not exists (select 1 from public.translator_applications where user_id = :ALT));
update public.translator_applications set status = 'rejected', decided_at = now() - interval '7 months' where user_id = :K2;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('abgelehnt: nach 6 Monaten gelöscht', (public.razom_retention_run() #>> '{deleted,translator_applications}')::int = 1);
reset role; reset request.jwt.claim.sub;
set role anon; select pg_temp.denied('ohne Anmeldung kein Zugriff', 'select razom_application_save(''{}'')'); reset role;
\echo ok   TEIL 168 BESTANDEN
