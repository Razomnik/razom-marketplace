-- RAZOM · Teil 170: nächster Schritt je Dolmetscher. Läuft nach den übrigen Tests in derselben Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   170 %', label; else raise exception 'FAIL 170 %', label; end if; end $$;
-- Phase | Schwerpunkt | Notizen, in einem Vergleich
create function pg_temp.h(r jsonb) returns text language sql as $$ select concat_ws('|', r ->> 'partner_stage', coalesce(r ->> 'recommended_focus', '-'), coalesce((select string_agg(x, ',') from jsonb_array_elements_text(r -> 'alert_codes') x), '')) $$;
-- dazu bei jedem Stand: Entwurf in allen drei Sprachen oder in keiner, höchstens 4 Sätze mit Anrede (Datum und „USt-IdNr.“ zählen nicht als Satzende)
create function pg_temp.eq(label text, r jsonb, want text) returns void language plpgsql as $$
begin
  if exists (select 1 from jsonb_each_text(r -> 'messages') m where regexp_count(regexp_replace(m.value, '(\d\d\.\d\d\.|IdNr\.)', '', 'g'), '[.!?](\s|$)') > 4) or (select count(distinct m.value is null) from jsonb_each_text(r -> 'messages') m) <> 1 then raise exception 'FAIL 170 %: Entwurf %', label, r -> 'messages'; end if;
  if pg_temp.h(r) = want then raise notice 'ok   170 %', label; else raise exception 'FAIL 170 %: % statt % (%)', label, pg_temp.h(r), want, r; end if; end $$;
-- Vor dem Test einen Stand setzen, ohne dass Schutz-Trigger dazwischenreden
create function pg_temp.put(p_id uuid, p_sql text) returns void language plpgsql security definer as $$
begin perform set_config('session_replication_role', 'replica', true); execute 'update public.profiles set ' || p_sql || ' where id = $1' using p_id; perform set_config('session_replication_role', 'origin', true); end $$;
create function pg_temp.ord(p_id text, p_tr uuid, p_status text, p_start timestamptz, p_created timestamptz, p_direct boolean default false) returns void language plpgsql security definer as $$
begin perform set_config('session_replication_role', 'replica', true);
  insert into public.orders (id, client_id, translator_id, preferred_translator_id, direct_request, status, client_name, event_address, order_date, event_time, created_at, accepted_at)
    values (p_id, '00000000-0000-0000-0000-000000170009', case when p_direct then null else p_tr end, case when p_direct then p_tr end, p_direct, p_status, 'Geheimer Kunde', 'Geheimweg 5', to_char(p_start at time zone 'Europe/Berlin', 'YYYY-MM-DD'), to_char(p_start at time zone 'Europe/Berlin', 'HH24:MI'), p_created, case when p_direct then null else p_created end);
  perform set_config('session_replication_role', 'origin', true); end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set T '\'00000000-0000-0000-0000-000000170001\''
\set K '\'00000000-0000-0000-0000-000000170009\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:T, 't170@x.de'), (:K, 'k170@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent) values (:T, 't170@x.de', 'Марія Коваль', 'translator', true), (:K, 'k170@x.de', 'Kunde', 'client', true);
select pg_temp.put(:T, $$role = 'translator', phone = null, city = null, languages = '[]'$$);
update public.platform_settings set marketplace_public = false;

-- Zugriff
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('nur der Admin', public.razom_translator_hint(:T) ->> 'reason' = 'admin');
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Kunde ist kein Dolmetscher', public.razom_translator_hint(:K) ->> 'reason' = 'not_translator');

-- Einstieg
select pg_temp.eq('neu: Profil ausfüllen', public.razom_translator_hint(:T), 'onboarding|finish_profile|');
select pg_temp.t('Sprache aus dem Namen, Entwurf dazu', r ->> 'detected_language' = 'uk' and (r ->> 'language_known')::boolean and r ->> 'message_to_translator' like 'Добрий день, Марія Коваль! %вибрати мови%' and r ->> 'message_to_translator' = r #>> '{messages,uk}'
  and r -> 'missing_items' @> '["steuernummer","phone","languages","partner_terms","id_verification","tax:date_of_birth"]' and r -> 'admin_alert' = 'null' and jsonb_array_length(r -> 'missing') = jsonb_array_length(r -> 'missing_items')) from public.razom_translator_hint(:T) r;
select pg_temp.put(:T, $$created_at = now() - interval '20 days', locale = 'ru'$$);
select pg_temp.eq('seit 20 Tagen unfertig', public.razom_translator_hint(:T), 'onboarding|finish_profile|stuck');
select pg_temp.t('Sprache aus der Einstellung', r ->> 'detected_language' = 'ru' and r #>> '{admin_alert,ru}' like '%дней: 20%') from public.razom_translator_hint(:T) r;
select pg_temp.put(:T, $$locale = null, full_name = 'Maria Koval'$$);
select pg_temp.t('Sprache unbekannt: Deutsch, aber als unbekannt markiert', r ->> 'detected_language' = 'de' and r ->> 'language_known' = 'false') from public.razom_translator_hint(:T) r;

-- Nachweise und Prüfung
select pg_temp.put(:T, $$created_at = now(), phone = '+4915100000170', city = 'Stuttgart', address = 'Weg 1', languages = '["Ukrainisch"]', has_tax_number = true, tax_number = '12/345/67890', partner_terms_accepted_at = now(), is_sworn = true$$);
select pg_temp.eq('Ausweis und Urkunde fehlen', public.razom_translator_hint(:T), 'pending_docs|upload_documents|');
select pg_temp.t('beide Nachweise im Text', r #>> '{messages,ru}' like '%удостоверение%присяге%') from public.razom_translator_hint(:T) r;
reset role;
insert into public.translator_documents (translator_id, kind, storage_path, mime, size_bytes, status) values (:T, 'sworn', '00000000-0000-0000-0000-000000170001/a.pdf', 'application/pdf', 10, 'pending');
set role authenticated;
select pg_temp.eq('hochgeladene Urkunde: Admin prüft', public.razom_translator_hint(:T), 'pending_docs|upload_documents|documents');
select pg_temp.t('Urkunde nicht noch einmal verlangen', not (r -> 'missing_items' ? 'sworn_certificate') and r #>> '{messages,de}' not like '%Urkunde%') from public.razom_translator_hint(:T) r;
select pg_temp.put(:T, $$id_checked = true$$);
select pg_temp.eq('dann die Steuerangaben', public.razom_translator_hint(:T), 'pending_docs|complete_psttg_data|documents');
reset role; insert into public.translator_tax_data (translator_id, entity_type, first_name, last_name, street, postal_code, city, birth_date, tax_id, no_vat_id) values (:T, 'individual', 'Maria', 'Koval', 'Weg 1', '71638', 'Ludwigsburg', '1990-05-01', '65929970489', true);
select pg_temp.t('Testdaten: Steuer-ID gültig', public.razom_steuer_id_ok('65929970489'));
delete from public.translator_documents where translator_id = :T; select pg_temp.put(:T, $$is_sworn = false$$);
set role authenticated;
select pg_temp.eq('alles da: Admin entscheidet', public.razom_translator_hint(:T), 'pending_docs|-|decide');
select pg_temp.t('keine Zusage zur Freischaltung', r #>> '{messages,de}' like '%melden uns bei Ihnen%' and r #>> '{messages,de}' !~* '(freigeschaltet|bestätigt|genehmigt)' and r -> 'missing_items' = '[]') from public.razom_translator_hint(:T) r;

-- Aktiv
select pg_temp.put(:T, $$is_verified = true$$);
select pg_temp.eq('aktiv, noch kein Auftrag, Börse zu', public.razom_translator_hint(:T), 'active_no_orders|update_availability|closed');
select pg_temp.put(:T, $$created_at = now() - interval '90 days', availability_at = null$$);
reset role; delete from public.translator_tax_log where translator_id = :T; set role authenticated;
select pg_temp.eq('lange keine Aktivität', public.razom_translator_hint(:T), 'inactive|update_availability|inactive');
select pg_temp.put(:T, $$availability = 'away', away_until = current_date + 5$$);
select pg_temp.eq('Urlaub: nicht anschreiben', public.razom_translator_hint(:T), 'inactive|-|vacation');
select pg_temp.t('Urlaub: kein Entwurf', r -> 'message_to_translator' = 'null') from public.razom_translator_hint(:T) r;
select pg_temp.put(:T, $$availability = 'available', away_until = null$$);
reset role; update auth.users set last_sign_in_at = now() - interval '2 days' where id = :T; set role authenticated;
select pg_temp.eq('Anmeldung zählt als Aktivität', public.razom_translator_hint(:T), 'active_no_orders|update_availability|closed');
select pg_temp.ord('h170-1', :T, 'abgeschlossen', now() - interval '10 days', now() - interval '11 days');
select pg_temp.eq('erledigter Auftrag, Zeitplan fehlt', public.razom_translator_hint(:T), 'active_regular|update_availability|');
select pg_temp.put(:T, $$schedule_prefs = '{"link":true}'$$);
select pg_temp.eq('alles in Ordnung: keine Nachricht', public.razom_translator_hint(:T), 'active_regular|-|');
select pg_temp.t('ohne Anlass leer', r -> 'message_to_translator' = 'null' and r -> 'admin_alert' = 'null' and r #>> '{facts,orders}' = '1') from public.razom_translator_hint(:T) r;
select pg_temp.ord('h170-w', :T, 'storniert', now() + interval '20 hours', now());
select pg_temp.eq('stornierter Termin zählt nicht', public.razom_translator_hint(:T), 'active_regular|-|');
select pg_temp.ord('h170-p' || n, :T, 'abgeschlossen', now() - interval '9 days', now() - interval '10 days') from generate_series(1, 5) n;
reset role; set session_replication_role = replica; update public.orders set direct_request = true, accepted_at = created_at + interval '5 hours' where id like 'h170-p%'; set session_replication_role = origin; set role authenticated;
select pg_temp.eq('langsame Antworten', public.razom_translator_hint(:T), 'active_regular|improve_response_time|slow');
select pg_temp.ord('h170-a', :T, 'offen', now() + interval '9 days', now() - interval '30 hours', true);
select pg_temp.eq('unbeantwortete persönliche Anfrage', public.razom_translator_hint(:T), 'active_regular|improve_response_time|waiting');
select pg_temp.ord('h170-n', :T, 'angenommen', now() + interval '20 hours', now());
select pg_temp.eq('Termin in 48 Stunden geht vor', public.razom_translator_hint(:T), 'active_regular|confirm_upcoming_job|waiting');
select pg_temp.t('Termin mit Datum und Uhrzeit, ohne Kundendaten', r #>> '{messages,ru}' like '%' || to_char((now() + interval '20 hours') at time zone 'Europe/Berlin', 'DD.MM." в "HH24:MI') || '%' and r::text !~ 'Geheim') from public.razom_translator_hint(:T) r;
reset role; set session_replication_role = replica; update public.orders set checkin_status = 'on_the_way' where id = 'h170-n'; set session_replication_role = origin; set role authenticated;
select pg_temp.eq('schon unterwegs: nicht mehr fragen', public.razom_translator_hint(:T), 'active_regular|improve_response_time|waiting');

-- Einschränkungen
reset role; insert into public.translator_tax_log (translator_id, kind) values (:T, 'hold'); set role authenticated;
select pg_temp.eq('Angaben da, Einbehalt läuft: Admin hebt auf', public.razom_translator_hint(:T), 'restricted_psttg|-|lift,waiting');
reset role; update public.translator_tax_data set tax_id = '' where translator_id = :T; set role authenticated;
select pg_temp.eq('Einbehalt wegen fehlender Angaben', public.razom_translator_hint(:T), 'restricted_psttg|complete_psttg_data|waiting');
reset role; insert into public.translator_tax_log (translator_id, kind) values (:T, 'lift'); set role authenticated;
select pg_temp.put(:T, $$suspended = true$$);
select pg_temp.t('gesperrt aus anderem Grund: kein Entwurf', pg_temp.h(r) like 'inactive|-|suspended%' and r -> 'message_to_translator' = 'null') from public.razom_translator_hint(:T) r;
select pg_temp.put(:T, $$suspended = false$$);

reset role; create temp table alt170 as select default_translator_id v from public.platform_settings limit 1; update public.platform_settings set default_translator_id = :T; set role authenticated;
select pg_temp.t('eigenes Konto des Betreibers: kein Hinweis', public.razom_translator_hint(:T) ->> 'reason' = 'operator');
reset role; update public.platform_settings set default_translator_id = (select v from alt170);
select pg_temp.put(:T, $$erased_at = now()$$); set role authenticated;
select pg_temp.t('gelöschtes Konto', public.razom_translator_hint(:T) ->> 'reason' = 'erased');
-- Bewerber (Teil 168)
reset role;
\set B '\'00000000-0000-0000-0000-000000170002\''
insert into auth.users (id, email) values (:B, 'b170@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent) values (:B, 'b170@x.de', 'b170', 'client', true);
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('Bewerbung ohne Steuernummer', public.razom_application_save('{"full_name":"Оксана Їжак","city":"Stuttgart","languages":"Ukrainisch","phone":"+4915100000171","is_sworn":"true","partner_terms_version":"1"}') ->> 'ok' = 'true');
set request.jwt.claim.sub = :ADM;
select pg_temp.eq('Bewerber: Angaben fehlen', public.razom_translator_hint(:B), 'onboarding|finish_profile|');
select pg_temp.t('Bewerber: Name und Telefon aus der Bewerbung, kein Ausweis, keine Steuermeldung', r #>> '{messages,uk}' like 'Добрий день, Оксана Їжак! У вашій заявці%Steuernummer%присягу%' and r -> 'missing_items' = '["steuernummer","sworn_certificate"]' and r ->> 'applicant' = 'true' and r ->> 'phone' = '+4915100000171' and r ->> 'detected_language' = 'uk') from public.razom_translator_hint(:B) r;
reset role; update public.translator_applications set submitted_at = now() - interval '15 days' where user_id = :B; set role authenticated;
select pg_temp.eq('Bewerbung hängt', public.razom_translator_hint(:B), 'onboarding|finish_profile|stuck');
reset role; update public.translator_applications set data = data || '{"tax_number":"12/345/67890","is_sworn":false}' where user_id = :B; set role authenticated;
select pg_temp.eq('Bewerbung vollständig: Admin entscheidet', public.razom_translator_hint(:B), 'pending_docs|-|decide');
select public.razom_application_decide(:B, 'reject', 'x');
select pg_temp.t('abgelehnt: kein Hinweis', public.razom_translator_hint(:B) ->> 'reason' = 'not_translator');
reset role; set role anon;
do $$ begin perform public.razom_translator_hint(null); raise exception 'FAIL 170 anon'; exception when insufficient_privilege then raise notice 'ok   170 ohne Anmeldung gesperrt'; end $$;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('nichts gespeichert', (select provolatile = 's' from pg_proc where proname = 'razom_translator_hint'));
