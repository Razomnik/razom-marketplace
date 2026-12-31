-- RAZOM · Teil 192: Protokoll der Zustimmungen. Läuft nach den übrigen Tests.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub; reset request.jwt.claims;
\ir ../../supabase/migrations/20270101100192_teil192_zustimmungen.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   192 %', label; else raise exception 'FAIL 192 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.p(x jsonb default '{}') returns jsonb language sql as $$ select '{"accepted":true,"screen":"2026-12-31","agb":"2026-12-27","privacy":"2026-12-30","variant":"direct","language":"ru"}'::jsonb || x $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set N '\'00000000-0000-0000-0000-000000192001\''
\set O '\'00000000-0000-0000-0000-000000192002\''
\set T '\'00000000-0000-0000-0000-000000192003\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
update public.platform_settings set activation_mode = 'new', activation_since = now() - interval '1 day';
set session_replication_role = replica;
insert into auth.users (id, email) values (:N, 'n192@x.de'), (:O, 'o192@x.de'), (:T, 't192@x.de');
insert into public.profiles (id, email, full_name, role, created_at) values (:N, 'n192@x.de', 'Neu Kunde', 'client', now()), (:O, 'o192@x.de', 'Alt Kunde', 'client', now() - interval '40 days'), (:T, 't192@x.de', 'Alt Dolm', 'translator', now() - interval '40 days');
insert into public.translator_applications (user_id, status, data, decided_at) values (:T, 'approved', '{}', now());
set session_replication_role = origin;

set role anon;
select pg_temp.t('Gast: kein Zugriff', pg_temp.err('select * from public.user_consents') like '%permission denied%' and pg_temp.err('select public.razom_activate(''{}'')') like '%permission denied%' and pg_temp.err('select public.razom_consent_state()') like '%permission denied%');
set role authenticated; set request.jwt.claim.sub = :O;
select pg_temp.t('früheres Konto wird nicht gefragt', public.razom_consent_state() ->> 'asked' = 'false');
set request.jwt.claim.sub = :T;
select pg_temp.t('neu freigegebener Dolmetscher wird gefragt', public.razom_consent_state() ->> 'asked' = 'true');
set request.jwt.claim.sub = :N;
select pg_temp.t('neues Konto wird gefragt', public.razom_consent_state() = '{"ok":true,"asked":true,"accepted":[]}');
select pg_temp.t('ohne Haken, falsche Sprache, Fassung oder Variante: nichts', public.razom_activate(pg_temp.p('{"accepted":false}')) ->> 'reason' = 'consent' and public.razom_activate(pg_temp.p('{"accepted":"true"}')) ->> 'reason' = 'consent'
  and public.razom_activate(pg_temp.p('{"language":"xx"}')) ->> 'reason' = 'input' and public.razom_activate(pg_temp.p('{"agb":"27.12.2026"}')) ->> 'reason' = 'input' and public.razom_activate(pg_temp.p('{"privacy":"2099-01-01"}')) ->> 'reason' = 'input'
  and public.razom_activate(pg_temp.p('{"variant":""}')) ->> 'reason' = 'input' and public.razom_activate(null) ->> 'reason' = 'consent' and (select count(*) = 0 from public.user_consents));
select pg_temp.t('Zustimmung: vier Einträge mit Fassung, Sprache, Rolle; fremde Angaben zählen nicht', (public.razom_activate(pg_temp.p('{"user_id":"00000000-0000-0000-0000-000000192002","accepted_at":"2020-01-01","role":"admin"}')) ->> 'ok')::boolean);
select pg_temp.t('… und stehen genau so im Protokoll', (select string_agg(consent_type || ' ' || document_version || ' ' || document_variant || ' ' || role || ' ' || language, ',' order by id) = 'online_service_activation 2026-12-31  client ru,agb 2026-12-27 direct client ru,datenschutz 2026-12-30  client ru,electronic_documents 2026-12-31  client ru' and bool_and(user_id = auth.uid() and accepted_at > now() - interval '1 minute') from public.user_consents));
select pg_temp.t('Doppeltipp schreibt nichts doppelt', jsonb_array_length(public.razom_activate(pg_temp.p()) -> 'accepted') = 4);
select pg_temp.t('neue Fassung der AGB: eine Zeile mehr, die alte bleibt', jsonb_array_length(public.razom_activate(pg_temp.p('{"agb":"2026-12-28"}')) -> 'accepted') = 5);
select pg_temp.t('direkt schreiben, ändern, löschen geht nicht', pg_temp.err('insert into public.user_consents (user_id, consent_type, document_version, role, language) values (auth.uid(), ''agb'', ''2026-12-27'', ''client'', ''ru'')') like '%permission denied%'
  and pg_temp.err('update public.user_consents set accepted_at = now()') like '%permission denied%' and pg_temp.err('delete from public.user_consents') like '%permission denied%');
select pg_temp.t('Hilfsfunktion mit fremder Kennung ist gesperrt', pg_temp.err('select public.razom_consent_list(auth.uid())') like '%permission denied%');
select pg_temp.t('Datenauskunft enthält die Zustimmungen', jsonb_array_length(public.razom_my_data_export() #> '{data,consents}') = 5);
set request.jwt.claim.sub = :O;
select pg_temp.t('andere sehen nichts davon', (select count(*) = 0 from public.user_consents) and public.razom_consent_state() -> 'accepted' = '[]');
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin sieht den Stand je Konto, wird selbst nicht gefragt', (select count(*) = 5 from public.user_consents where user_id = :N) and public.razom_consent_state() ->> 'asked' = 'false' and public.razom_activate(pg_temp.p()) ->> 'reason' = 'access');
reset role; reset request.jwt.claim.sub;
update public.platform_settings set activation_mode = 'all';
set role authenticated; set request.jwt.claim.sub = :O;
select pg_temp.t('„Alle“: auch frühere Konten', public.razom_consent_state() ->> 'asked' = 'true');
reset role; reset request.jwt.claim.sub;
update public.platform_settings set activation_mode = 'off';
set role authenticated; set request.jwt.claim.sub = :N;
select pg_temp.t('„Aus“: niemand', public.razom_consent_state() ->> 'asked' = 'false');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('unbekannter Modus wird abgelehnt', pg_temp.err('update public.platform_settings set activation_mode = ''x''') like '%platform_settings_t192_mode%');
select public.razom_merge_profile(:N, :O) -> 'moved';   -- meldet hier ok = false: Konten mit Einträgen im Sicherheitsprotokoll (Datenauskunft oben) lassen sich nicht zusammenführen (U-192-3)
select pg_temp.t('Zusammenführen nimmt die Zustimmungen mit', (select count(*) = 5 from public.user_consents where user_id = :O));
update public.profiles set erased_at = now() where id = :O;
select pg_temp.t('Löschung des Kontos löscht das Protokoll', (select count(*) = 0 from public.user_consents where user_id = :O));
update public.platform_settings set activation_mode = 'new';
