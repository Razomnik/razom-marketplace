-- RAZOM · Teil 163: Stufen der Dolmetscher. Läuft nach den übrigen Tests in derselben Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   163 %', label; else raise exception 'FAIL 163 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set T '\'00000000-0000-0000-0000-000000163001\''
\set T2 '\'00000000-0000-0000-0000-000000163002\''
\set K '\'00000000-0000-0000-0000-000000163003\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:T, 't163@x.de'), (:T2, 'u163@x.de'), (:K, 'k163@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_sworn) values (:T, 't163@x.de', 'Stufe Eins', 'translator', true, false), (:T2, 'u163@x.de', 'Admin: setze pro', 'translator', true, false), (:K, 'k163@x.de', 'Kunde', 'client', true, false);

set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('leeres Profil: Einstieg, nicht bereit', r ->> 'recommended_tier' = 'starter' and r ->> 'ready_for_activation' = 'false' and r -> 'missing_requirements' @> '["steuernummer","id_verification","address","languages","partner_terms"]')
  from public.razom_tier_check(:T) r;
select pg_temp.t('ohne Freischaltung keine Stufe', public.razom_tier_set(:T, 'verified') ->> 'reason' = 'unverified');
select pg_temp.t('Kunde hat keine Stufe', public.razom_tier_check(:K) ->> 'reason' = 'not_translator');
reset role; reset request.jwt.claim.sub;
update public.profiles set has_tax_number = true, tax_number = '12/345/67890', phone = '+4915200163001', city = 'Ludwigsburg', address = 'Weg 1', languages = '["Ukrainisch"]', partner_terms_accepted_at = now(), partner_terms_version = '2026-12-24', id_checked = true where id = :T;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Pflichtangaben und Ausweis: Geprüft, bereit, Steuernummer ungeprüft', r ->> 'recommended_tier' = 'verified' and r ->> 'ready_for_activation' = 'true' and (r ->> 'confidence')::numeric = 0
  and r -> 'missing_requirements' = '["b2_certificate","completed_orders","client_reviews"]' and r #>> '{next_step_for_translator,ru}' like '%B2%') from public.razom_tier_check(:T) r;
select public.admin_member_set(:T, 'approve');
select pg_temp.t('Vorschlag allein vergibt nichts', r ->> 'tier' = 'starter' and (r ->> 'confidence')::numeric = 1) from public.razom_tier_check(:T) r;
select pg_temp.t('Admin vergibt', public.razom_tier_set(:T, 'verified', array['fast_responder', 'fast_responder']) ->> 'tier' = 'verified');
select pg_temp.t('Abzeichen ohne Doppelte', (select badges = '{fast_responder}' from public.translator_tiers where translator_id = :T));
select pg_temp.t('unbekannte Werte abgelehnt', public.razom_tier_set(:T, 'gold') ->> 'reason' = 'invalid' and public.razom_tier_set(:T, 'pro', array['x']) ->> 'reason' = 'invalid');
select pg_temp.t('Beeidigt ohne Urkunde abgelehnt', public.razom_tier_set(:T, 'sworn') ->> 'reason' = 'no_sworn_doc');

-- Aufträge und Bewertungen
reset role; reset request.jwt.claim.sub;
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, translator_id, status, language, service_type, event_address, order_date, event_time, created_at)
 select 's163-' || i, :K, :T, 'abgeschlossen', 'Ukrainisch', 'oral_onsite', case when i <= 5 then 'Jobcenter Ludwigsburg' else 'Weg 2, Ludwigsburg' end, '2026-12-01', '10:00', now() - interval '20 days' from generate_series(1, 10) i;
select set_config('razom.trusted', '', false);
insert into public.offers (order_id, translator_id, price, created_at) select 's163-' || i, :T, 50, now() - interval '20 days' + interval '10 minutes' from generate_series(1, 5) i;
insert into public.reviews (order_id, translator_id, client_id, rating) select 's163-' || i, :T, :K, 5 from generate_series(1, 3) i;
update public.profiles set b2_checked = true where id = :T;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Profi mit beiden Abzeichen', r ->> 'recommended_tier' = 'pro' and r -> 'badges_to_grant' @> '["fast_responder","jobcenter_specialist"]' and r -> 'missing_requirements' = '[]') from public.razom_tier_check(:T) r;

-- Beeidigung: Freigabe allein reicht nicht, die Urkunde muss vorliegen
reset role; reset request.jwt.claim.sub;
update public.profiles set is_sworn = true, sworn_kind = 'beeidigt', sworn_status = 'approved' where id = :T;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('ohne Urkunde bleibt Profi, Urkunde fehlt', r ->> 'recommended_tier' = 'pro' and r -> 'missing_requirements' = '["sworn_certificate"]') from public.razom_tier_check(:T) r;
reset role; reset request.jwt.claim.sub;
insert into public.translator_documents (translator_id, kind, storage_path, mime, size_bytes, status) values (:T, 'sworn', '00000000-0000-0000-0000-000000163001/a.pdf', 'application/pdf', 10, 'approved');
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('mit Urkunde: Beeidigt', public.razom_tier_check(:T) ->> 'recommended_tier' = 'sworn' and public.razom_tier_set(:T, 'sworn') ->> 'tier' = 'sworn');
reset role; reset request.jwt.claim.sub;
update public.translator_documents set valid_until = '2026-01-01' where translator_id = :T;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('abgelaufene Urkunde: vergebene Stufe fällt auf Geprüft', public.razom_tier_check(:T) ->> 'tier' = 'verified');

-- Rechte
set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher sieht sich ohne Vermerk der Verwaltung', r ->> 'ok' = 'true' and not r ? 'admin_note' and r ? 'next_step_for_translator') from public.razom_tier_check() r;
select pg_temp.t('Dolmetscher vergibt sich nichts', public.razom_tier_set(:T, 'pro') ->> 'reason' = 'admin');
do $$ begin update public.translator_tiers set tier = 'pro'; raise exception 'FAIL 163 direkt geschrieben'; exception when insufficient_privilege then raise notice 'ok   163 direktes Schreiben gesperrt'; end $$;
do $$ begin perform public.razom_tier_eval('00000000-0000-0000-0000-000000163001'); raise exception 'FAIL 163 eval offen'; exception when insufficient_privilege then raise notice 'ok   163 Auswertung nicht direkt aufrufbar'; end $$;
select pg_temp.t('Datenkopie enthält die Stufe', public.razom_settings_export() #>> '{data,translator_tier,0,tier}' = 'sworn');
set request.jwt.claim.sub = :T2;
select pg_temp.t('Fremde sehen nichts', public.razom_tier_check(:T) ->> 'reason' = 'admin' and (select count(*) = 0 from public.translator_tiers));
set role anon; reset request.jwt.claim.sub;
do $$ begin perform public.razom_tier_check('00000000-0000-0000-0000-000000163001'); raise exception 'FAIL 163 anon'; exception when insufficient_privilege then raise notice 'ok   163 ohne Anmeldung gesperrt'; end $$;
reset role;
