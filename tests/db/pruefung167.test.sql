-- RAZOM · Teil 167: Pflichtangaben (PStTG), Fristen, Aufbewahrung. Läuft nach den übrigen Tests in derselben Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   167 %', label; else raise exception 'FAIL 167 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set T '\'00000000-0000-0000-0000-000000167001\''
\set T2 '\'00000000-0000-0000-0000-000000167002\''
\set K '\'00000000-0000-0000-0000-000000167003\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:T, 't167@x.de'), (:T2, 'u167@x.de'), (:K, 'k167@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent) values (:T, 't167@x.de', 'Olena Muster', 'translator', true), (:T2, 'u167@x.de', '-', 'translator', true), (:K, 'k167@x.de', 'Kunde', 'client', true);
select pg_temp.t('Steuer-ID: Prüfziffer', public.razom_steuer_id_ok('86095742719') and not public.razom_steuer_id_ok('86095742718') and not public.razom_steuer_id_ok('06095742719'));
select pg_temp.t('Platzhalter', public.razom_blank('Gelöschter Nutzer (DSGVO)') and public.razom_blank('-') and public.razom_blank('n/a') and public.razom_blank('') and not public.razom_blank('Марія') and not public.razom_blank('Nadia'));

set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('ohne Angaben: alles fehlt, zuerst anfordern', r -> 'psttg_check' -> 'missing_fields' = '["full_name","address","date_of_birth","tax_id_or_steuernummer","ust_id_if_applicable"]' and r #>> '{psttg_check,entity_type}' = 'unknown'
  and r #>> '{psttg_check,deadline_action}' = 'request_missing_data' and r ->> 'account_state' = 'incomplete' and r ->> 'recommended_admin_action' = 'request_clarification' and r #>> '{message_to_translator,ru}' like 'Здравствуйте, Olena Muster!%дата рождения%'
  and r #>> '{message_to_translator,ru}' not like '%60 дней%') from public.razom_compliance_check(:T) r;
select pg_temp.t('Platzhalter-Name nicht in der Anrede', r #>> '{message_to_translator,de}' like 'Guten Tag!%') from public.razom_compliance_check(:T2) r;
select pg_temp.t('Kunde wird nicht geprüft', public.razom_compliance_check(:K) ->> 'reason' = 'not_translator');
select pg_temp.t('Erinnerung ohne Anforderung abgelehnt', public.razom_compliance_step(:T, 'reminder') ->> 'reason' = 'tax_state');
select pg_temp.t('Anforderung vermerkt', public.razom_compliance_step(:T, 'request') #>> '{case,step}' = 'wait' and public.razom_compliance_step(:T, 'request') ->> 'reason' = 'tax_state');
select pg_temp.t('Erinnerung am selben Tag abgelehnt', public.razom_compliance_step(:T, 'reminder') ->> 'reason' = 'tax_today');
reset role; update public.translator_tax_log set created_at = now() - interval '61 days' where translator_id = :T;
set role authenticated;
select pg_temp.t('60 Tage reichen ohne zwei Erinnerungen nicht', public.razom_compliance_step(:T, 'hold') ->> 'reason' = 'tax_early' and public.razom_compliance_check(:T) #>> '{case,step}' = 'reminder');
select public.razom_compliance_step(:T, 'reminder');
reset role; update public.translator_tax_log set created_at = now() - interval '30 days' where translator_id = :T and kind = 'reminder';
set role authenticated; select public.razom_compliance_step(:T, 'reminder');
select pg_temp.t('Maßnahme fällig, Text nennt die Folge', r #>> '{case,step}' = 'measure' and r #>> '{psttg_check,deadline_action}' = 'restrict_account_or_payouts' and r ->> 'recommended_admin_action' = 'block' and r #>> '{message_to_translator,de}' like '%§ 23 PStTG%') from public.razom_compliance_check(:T) r;
reset role; update public.translator_tax_log set created_at = now() - interval '60 days' where translator_id = :T and kind = 'request';
set role authenticated; select pg_temp.t('Tag 60: noch nicht', public.razom_compliance_step(:T, 'hold') ->> 'reason' = 'tax_early');
reset role; update public.translator_tax_log set created_at = now() - interval '182 days' where translator_id = :T and kind = 'request';
set role authenticated; select pg_temp.t('Tag 181: überfällig', public.razom_compliance_check(:T) #>> '{case,overdue}' = 'true');
select pg_temp.t('Einbehalt durch den Admin', r ->> 'compliance_status' = 'blocked_for_payouts' and r #>> '{case,step}' = 'held') from public.razom_compliance_step(:T, 'hold') r;
reset role; select pg_temp.t('Auszahlung gestoppt, nur für diese Person', public.razom_payout_held(:T) and not public.razom_payout_held(:T2));

set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('falsche Steuer-ID wird abgelehnt', r ->> 'reason' = 'tax_fields' and r -> 'fields' = '["tax_id_or_steuernummer"]') from public.razom_tax_set('{"entity_type":"individual","first_name":"Olena","last_name":"Muster","tax_id":"12345678901"}') r;
select pg_temp.t('Platzhalter wird abgelehnt', public.razom_tax_set('{"first_name":"-","last_name":"n/a"}') -> 'fields' = '["full_name"]');
select pg_temp.t('halbe Angaben bleiben gespeichert', r ->> 'ok' = 'true' and jsonb_array_length(r -> 'missing') = 4 and r ->> 'measure' = 'hold') from public.razom_tax_set('{"first_name":"Olena","last_name":"Muster"}') r;
select pg_temp.t('vollständig', r ->> 'ok' = 'true' and r -> 'missing' = '[]') from public.razom_tax_set('{"first_name":"Olena","last_name":"Muster","street":"Weg 1","postal_code":"71638","city":"Ludwigsburg","birth_date":"1990-05-01","tax_id":"86 095 742 719","no_vat_id":true}') r;
do $$ begin update public.translator_tax_data set tax_id = 'x'; raise exception 'FAIL 167 direkt geschrieben'; exception when insufficient_privilege then raise notice 'ok   167 direktes Schreiben gesperrt'; end $$;
select pg_temp.t('Dolmetscher: keine Prüfung, kein Schritt, kein Protokoll', public.razom_compliance_check(:T) ->> 'reason' = 'admin' and public.razom_compliance_step(:T, 'lift') ->> 'reason' = 'admin' and public.razom_compliance_list() ->> 'reason' = 'admin' and (select count(*) = 0 from public.translator_tax_log));
select pg_temp.t('Datenkopie', public.razom_settings_export() #>> '{data,tax_data,0,last_name}' = 'Muster');
set request.jwt.claim.sub = :T2; select pg_temp.t('Fremde sehen nichts', (select count(*) = 0 from public.translator_tax_data));

set request.jwt.claim.sub = :ADM;
select pg_temp.t('Angaben da: aufheben empfohlen, nichts geschieht von selbst', r #>> '{case,step}' = 'lift' and r ->> 'compliance_status' = 'blocked_for_payouts' and r #>> '{psttg_check,deadline_action}' = 'none') from public.razom_compliance_check(:T) r;
select pg_temp.t('aufgehoben', public.razom_compliance_step(:T, 'lift') #>> '{case,step}' = 'none');
reset role; select pg_temp.t('Auszahlung läuft wieder', not public.razom_payout_held(:T));
update public.profiles set id_checked = true, partner_terms_accepted_at = now(), has_tax_number = true, tax_number = '12/345/67890' where id = :T;
set role authenticated;
select pg_temp.t('bereit zur Freischaltung', r ->> 'account_state' = 'pending_verification' and r ->> 'recommended_admin_action' = 'approve' and r #> '{message_to_translator,ru}' = 'null') from public.razom_compliance_check(:T) r;
select public.admin_member_set(:T, 'approve');
select pg_temp.t('vollständig = compliant, ohne Aufträge keine Meldung', r ->> 'compliance_status' = 'compliant' and r #>> '{psttg_check,include_in_annual_bzst_report}' = 'false' and r #>> '{psttg_check,retention_until_year}' = '0' and r #>> '{documents_check,sworn_translator_verified}' = 'false') from public.razom_compliance_check(:T) r;
reset role; update public.profiles set is_sworn = true where id = :T;
insert into public.translator_documents (translator_id, kind, storage_path, mime, size_bytes, status) values (:T, 'sworn', '00000000-0000-0000-0000-000000167001/a.pdf', 'application/pdf', 10, 'rejected');
set role authenticated;
select pg_temp.t('abgelehnte Urkunde: ein Mensch prüft', r ->> 'needs_manual_legal_review' = 'true' and r ->> 'compliance_status' = 'manual_review' and r #>> '{documents_check,sworn_translator_verified}' = 'false') from public.razom_compliance_check(:T) r;
reset role; update public.profiles set is_sworn = false where id = :T;
-- gleiche Steuer-ID, andere Person
set role authenticated; set request.jwt.claim.sub = :T2; select public.razom_tax_set('{"first_name":"Ivan","last_name":"Zweiter","tax_id":"86095742719"}');
set request.jwt.claim.sub = :ADM; select pg_temp.t('doppelte Steuer-ID fällt auf', public.razom_compliance_check(:T2) -> 'review_reasons' @> '["duplicate_tax_id"]');
select pg_temp.t('Liste für den Admin', (select count(*) = 2 from jsonb_array_elements(public.razom_compliance_list() -> 'items') x where x ->> 'id' in (:T, :T2)));

-- Tätigkeit → Meldung und Aufbewahrung
reset role; reset request.jwt.claim.sub; select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, translator_id, status, language, service_type, order_date, event_time, agreed_price) values ('s167-1', :K, :T, 'abgeschlossen', 'Ukrainisch', 'oral_onsite', to_char(now(), 'YYYY-MM-DD'), '10:00', 50);
select set_config('razom.trusted', '', false);
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('ein Auftrag reicht für die Meldung, 10 Jahre ab Ende des Meldejahres', r #>> '{psttg_check,include_in_annual_bzst_report}' = 'true' and (r #>> '{psttg_check,retention_until_year}')::int = extract(year from now())::int + 11 and r #>> '{dsgvo_and_retention,can_hard_delete_auth_user}' = 'false') from public.razom_compliance_check(:T) r;
select pg_temp.t('Löschung', public.razom_admin_erase(:T) ->> 'ok' = 'true' and public.razom_admin_erase(:T2) ->> 'account_deleted' = 'true');
select pg_temp.t('mit Tätigkeit: Aufzeichnung bleibt, Profil anonym', r ->> 'account_state' = 'deleted_dsgvo' and r ->> 'recommended_admin_action' = 'archive_only' and r #>> '{dsgvo_and_retention,hide_contact_buttons}' = 'true' and r #> '{message_to_translator,de}' = 'null') from public.razom_compliance_check(:T) r;
select pg_temp.t('ohne Tätigkeit: alles weg', (select count(*) = 1 from public.translator_tax_data where translator_id in (:T, :T2)) and (select count(*) = 0 from public.translator_tax_log where translator_id = :T2));
reset role; reset request.jwt.claim.sub;
do $$ begin delete from public.profiles where id = '00000000-0000-0000-0000-000000167001'; raise exception 'FAIL 167 Aufzeichnung mitgelöscht'; exception when foreign_key_violation then raise notice 'ok   167 Aufzeichnung lässt sich nicht nebenbei löschen'; end $$;
update public.translator_tax_data set keep_until_year = 2020 where translator_id = :T; update public.translator_tax_log set created_at = '2015-05-01' where translator_id = :T;
select public.razom_retention_run();
select pg_temp.t('nach Ablauf der Frist gelöscht', (select count(*) = 0 from public.translator_tax_data where translator_id = :T) and (select count(*) = 0 from public.translator_tax_log where translator_id = :T));
set role anon;
do $$ begin perform public.razom_tax_get(); raise exception 'FAIL 167 anon'; exception when insufficient_privilege then raise notice 'ok   167 ohne Anmeldung gesperrt'; end $$;
reset role;
