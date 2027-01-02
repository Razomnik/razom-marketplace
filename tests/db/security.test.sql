-- RAZOM · Teil 82: Sicherheits- und Funktionstests der Datenbank (Pentest-Simulation über die Rollen der REST-API).
-- Ausführen: npm run test:db. Jeder Test meldet „ok …“; ein Fehler bricht mit „FAIL …“ ab.
\set ON_ERROR_STOP on
\set A  '''00000000-0000-0000-0000-00000000000a'''
\set B  '''00000000-0000-0000-0000-00000000000b'''
\set T  '''00000000-0000-0000-0000-00000000000c'''
\set ADM '''00000000-0000-0000-0000-0000000000ad'''
\set ADM2 '''00000000-0000-0000-0000-0000000000a2'''
\set N  '''00000000-0000-0000-0000-0000000000ee'''

create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin
  if cond is true then raise notice 'ok   %', label; else raise exception 'FAIL %', label; end if;
end $$;
-- erwartet, dass die Anweisung abgewiesen wird ODER keine Zeile ändert
create function pg_temp.denied(label text, q text) returns void language plpgsql as $$
declare n bigint;
begin
  begin execute q; get diagnostics n = row_count;
  exception when others then raise notice 'ok   % (abgewiesen: %)', label, left(sqlerrm, 70); return; end;
  if n = 0 then raise notice 'ok   % (0 Zeilen)', label; else raise exception 'FAIL % (% Zeilen geändert)', label, n; end if;
end $$;
create function pg_temp.cnt(q text) returns bigint language plpgsql as $$
declare n bigint; begin execute 'select count(*) from (' || q || ') x' into n; return n; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;

-- ========== 1. Ohne Anmeldung (anon, öffentlicher Schlüssel) ==========
set role anon; reset request.jwt.claim.sub;
select pg_temp.denied('anon liest Profile', 'select * from public.profiles');
select pg_temp.denied('anon liest Aufträge', 'select * from public.orders');
select pg_temp.denied('anon liest Kundenkarten', 'select * from public.clients');
select pg_temp.denied('anon liest Gutscheine', 'select * from public.client_coupons');
select pg_temp.denied('anon liest Sicherheitsprotokoll', 'select * from public.security_audit_logs');
select pg_temp.denied('anon ändert Einstellungen', 'update public.platform_settings set min_total_eur = 0');
select pg_temp.denied('anon ändert Preise', 'update public.price_list set price = 0');
select pg_temp.denied('anon legt Auftrag an', $q$insert into public.orders (id, status) values ('x-anon', 'offen')$q$);
select pg_temp.denied('anon ruft DSGVO-Export', 'select public.razom_my_data_export()');
select pg_temp.denied('anon ruft Admin-Backup', 'select public.razom_admin_backup()');
select pg_temp.denied('anon ruft Löschung', $q$select public.razom_my_account_erase('LÖSCHEN')$q$);
select pg_temp.t('anon darf öffentliche Preisliste lesen', pg_temp.cnt('select * from public.price_list') > 0);
reset role;

-- ========== 2. Registrierung neuer Kunde, DSGVO-Einwilligung, Schutz fremder Daten ==========
insert into auth.users (id, email) values (:N, 'neu@x.de');
set role authenticated; set request.jwt.claim.sub = :N;
insert into public.profiles (id, email, full_name, role) values (:N, 'neu@x.de', 'Neu Kunde', 'admin');
select pg_temp.t('Selbst-Registrierung als admin wird zu client', (select role from public.profiles where id = :N) = 'client');
select pg_temp.t('Kundenkarte wird automatisch angelegt', (public.my_client() ->> 'ok')::boolean is not false);
select pg_temp.t('Onboarding ohne Einwilligung abgelehnt', public.my_client_onboard('Neu Kunde', false) ->> 'reason' = 'consent');
select pg_temp.t('Onboarding mit Einwilligung', (public.my_client_onboard('Neu Kunde', true) ->> 'ok')::boolean);
select pg_temp.t('neuer Kunde sieht nur sein Profil', pg_temp.cnt('select * from public.profiles') = 1);
select pg_temp.t('neuer Kunde sieht keine fremden Aufträge', pg_temp.cnt('select * from public.orders') = 0);
select pg_temp.denied('neuer Kunde liest fremde Kundenkarten', 'select * from public.clients');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Rechteausweitung protokolliert', exists (select 1 from public.security_audit_logs where kind = 'privilege_escalation_attempt'));

-- ========== 3. Fremder Kunde B greift Kunde A an ==========
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.denied('B liest Profil von A', $q$select * from public.profiles where id = '00000000-0000-0000-0000-00000000000a'$q$);
select pg_temp.denied('B liest Auftrag von A', $q$select * from public.orders where id = 'ord-a-1'$q$);
select pg_temp.denied('B liest Nachrichten von A', $q$select * from public.messages where order_id = 'ord-a-1'$q$);
select pg_temp.denied('B ändert Profil von A', $q$update public.profiles set phone = '0' where id = '00000000-0000-0000-0000-00000000000a'$q$);
select pg_temp.denied('B storniert Auftrag von A', $q$update public.orders set status = 'storniert' where id = 'ord-a-1'$q$);
select pg_temp.denied('B löscht Auftrag von A', $q$delete from public.orders where id = 'ord-a-1'$q$);
select pg_temp.denied('B schreibt in Chat von A', $q$insert into public.messages (order_id, sender_id, content) values ('ord-a-1', '00000000-0000-0000-0000-00000000000b', 'spam')$q$);
select pg_temp.denied('B setzt Gutscheine zurück', 'update public.client_coupons set is_used = false');
select pg_temp.denied('B legt Gutschein an', $q$insert into public.client_coupons (client_id, kind, title, amount_eur) select id, 'gift', 'x', 500 from public.clients$q$);
select pg_temp.denied('B ändert Plattform-Einstellungen', 'update public.platform_settings set min_total_eur = 0');
select pg_temp.denied('B ordnet sich Admin-Telegram zu', $q$insert into public.admin_telegram (telegram_id, profile_id) values (1002, '00000000-0000-0000-0000-00000000000b')$q$);
select pg_temp.denied('B löst Telegram-Verknüpfung von A', $q$delete from public.telegram_links where user_id = '00000000-0000-0000-0000-00000000000a'$q$);
select pg_temp.t('B kann Gutschein von A nicht einlösen', public.apply_client_coupon('ord-a-1', (select null::uuid)) ->> 'ok' = 'false');
select pg_temp.t('B: CRM-Funktionen nur für Admin', public.crm_usage_add((select null::uuid), 'call') ->> 'reason' = 'admin');
select pg_temp.t('B: Admin-Löschung verweigert', public.razom_admin_erase(:A) ->> 'reason' = 'admin');
select pg_temp.t('B: Backup verweigert', public.razom_admin_backup() ->> 'reason' = 'admin');
select pg_temp.t('B: Sicherheitsprotokoll verweigert', public.razom_security_log_list() ->> 'reason' = 'superadmin');
select pg_temp.denied('B: Auftrag im Namen von A anlegen', $q$insert into public.orders (id, client_id, status) values ('evil-1', '00000000-0000-0000-0000-00000000000a', 'offen')$q$);
-- DSGVO-Export enthält nur eigene Daten
select pg_temp.t('B: Export ohne Daten von A', position('Anna' in public.razom_my_data_export()::text) = 0 and position('ord-a-1' in public.razom_my_data_export()::text) = 0);
reset role; reset request.jwt.claim.sub;

-- ========== 4. Manipulation von Beträgen und Zahlungsstatus am eigenen Auftrag ==========
set role authenticated; set request.jwt.claim.sub = :A;
update public.orders set agreed_price = 1 where id = 'ord-a-1';          -- angenommen? (seed: offen) → offen darf Budget ändern
reset role; reset request.jwt.claim.sub;
update public.orders set status = 'angenommen', agreed_price = 80 where id = 'ord-a-1';
set role authenticated; set request.jwt.claim.sub = :A;
update public.orders set agreed_price = 1, payment_status = 'escrow_held', package_minutes_used = 999, status = 'bezahlt',
       client_id = '00000000-0000-0000-0000-00000000000b' where id = 'ord-a-1';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Kunde kann vereinbarten Betrag nicht senken', (select agreed_price from public.orders where id = 'ord-a-1') = 80);
select pg_temp.t('Stripe-Betrag (gross_amount) bleibt 80', (select gross_amount from public.orders where id = 'ord-a-1') = 80);
select pg_temp.t('Kunde kann nicht „bezahlt“ (escrow_held) setzen', coalesce((select payment_status from public.orders where id = 'ord-a-1'), '') not in ('escrow_held'));
select pg_temp.t('Kunde kann Paketminuten nicht setzen', (select package_minutes_used from public.orders where id = 'ord-a-1') is null);
select pg_temp.t('Status „bezahlt“ ohne Zahlung verweigert', (select status from public.orders where id = 'ord-a-1') = 'angenommen');
select pg_temp.t('Auftrag bleibt beim Kunden', (select client_id::text from public.orders where id = 'ord-a-1') = '00000000-0000-0000-0000-00000000000a');
select pg_temp.t('Manipulation protokolliert', exists (select 1 from public.security_audit_logs where kind = 'tamper_blocked' and target_id = 'ord-a-1'));
-- Angebot annehmen: Preis muss dem Angebot entsprechen
set role authenticated; set request.jwt.claim.sub = :A;
update public.orders set status = 'angenommen', translator_id = '00000000-0000-0000-0000-00000000000c', agreed_price = 5 where id = 'ord-a-2';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Angebot annehmen: 5 € aus der App → Angebotspreis 80 € vom Server', (select status || '/' || agreed_price::int from public.orders where id = 'ord-a-2') = 'angenommen/80');
-- Stornieren bleibt möglich; Erinnerungen (Teil 63) bleiben änderbar
set role authenticated; set request.jwt.claim.sub = :A;
update public.orders set reminder_offsets = array['1w', '2h'] where id = 'ord-a-2';
update public.orders set status = 'storniert' where id = 'ord-a-2';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Erinnerungen am eigenen Auftrag änderbar', (select reminder_offsets from public.orders where id = 'ord-a-2') = array['1w', '2h']);
select pg_temp.t('Kunde kann stornieren', (select status from public.orders where id = 'ord-a-2') = 'storniert');
-- Dolmetscher: nicht einem anderen Dolmetscher zuweisen, nicht „reserviert“ setzen
set role authenticated; set request.jwt.claim.sub = :T;
update public.orders set payment_status = 'escrow_held', translator_id = '00000000-0000-0000-0000-00000000000b' where id = 'ord-a-1';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Dolmetscher kann Zahlung nicht als reserviert markieren', coalesce((select payment_status from public.orders where id = 'ord-a-1'), '') <> 'escrow_held');
select pg_temp.t('Dolmetscher kann Auftrag nicht weitergeben', (select translator_id::text from public.orders where id = 'ord-a-1') = '00000000-0000-0000-0000-00000000000c');
-- Server (Stripe-Webhook, service_role) darf
update public.orders set payment_status = 'escrow_held' where id = 'ord-a-1';
select pg_temp.t('Webhook (Server) setzt escrow_held', (select payment_status from public.orders where id = 'ord-a-1') = 'escrow_held');

-- ========== 5. Neue Anfrage, Adresse in der Statistik, Rate Limit ==========
set role authenticated; set request.jwt.claim.sub = :B;
insert into public.orders (id, client_id, status, translator_id, payment_status) values ('ord-b-1', '00000000-0000-0000-0000-00000000000b', 'angenommen', '00000000-0000-0000-0000-00000000000c', 'paid_out');
select pg_temp.t('Neue Anfrage sichtbar für Kunden', pg_temp.cnt($q$select * from public.orders where id = 'ord-b-1'$q$) = 1);
select pg_temp.t('Adresse gespeichert', (public.razom_address_save('{"street":"Solitudestraße","house_number":"59","postal_code":"71638","city":"Ludwigsburg"}') ->> 'count')::int = 1);
select pg_temp.t('Adresse zählt Wiederverwendung', (public.razom_address_save('{"street":"Solitudestraße","house_number":"59","postal_code":"71638","city":"Ludwigsburg"}') ->> 'count')::int = 2);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Neue Anfrage: offen, ohne Dolmetscher, unbezahlt',
  (select status = 'offen' and translator_id is null and payment_status is null from public.orders where id = 'ord-b-1'));
set role authenticated; set request.jwt.claim.sub = :B;
do $$ begin
  for i in 2..5 loop insert into public.orders (id, client_id, status) values ('ord-b-' || i, '00000000-0000-0000-0000-00000000000b', 'offen'); end loop;
end $$;
select pg_temp.denied('Teil 111: 6. Anfrage in einer Stunde wird blockiert', $q$insert into public.orders (id, client_id, status) values ('ord-b-11', '00000000-0000-0000-0000-00000000000b', 'offen')$q$);
reset role; reset request.jwt.claim.sub;

-- ========== 6. Gutscheine: Geburtstag 10 € (Teil 121), Willkommen 5 €, keine Doppelnutzung ==========
-- Geburtstag heute, vom Admin/Import eingetragen → Gutschein; vom Kunden gestern eingetragen → kein Gutschein
update public.clients set birth_date = (now() at time zone 'Europe/Berlin')::date - interval '30 years', birthday_coupon_year = null
 where profile_id = '00000000-0000-0000-0000-00000000000a';
update public.client_coupons set created_at = now() - interval '400 days' where kind = 'birthday' and expires_at is null;   -- Gutschein aus dem Vorjahr (seed.sql)
set role authenticated; set request.jwt.claim.sub = :B;
select public.my_client_save(jsonb_build_object('birth_date', ((now() at time zone 'Europe/Berlin')::date - interval '25 years')::date));
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Geburtsdatum vom Kunden: Zeitstempel gesetzt', (select birth_date_set_at is not null from public.clients where profile_id = '00000000-0000-0000-0000-00000000000b'));
select public.razom_birthday_run();
select pg_temp.t('Teil 121: früher ausgegebener Gutschein behält 20 €', (select amount_eur from public.client_coupons where code = 'BDAY-A') = 20);
select pg_temp.t('Geburtstagsgutschein 10 € für A', exists (select 1 from public.client_coupons k join public.clients c on c.id = k.client_id
  where c.profile_id = '00000000-0000-0000-0000-00000000000a' and k.kind = 'birthday' and k.amount_eur = 10 and k.expires_at is not null));
select pg_temp.t('kein Gutschein für frisch eingetragenes Geburtsdatum (B)', not exists (select 1 from public.client_coupons k join public.clients c on c.id = k.client_id
  where c.profile_id = '00000000-0000-0000-0000-00000000000b' and k.kind = 'birthday'));
select public.razom_birthday_run();
select pg_temp.t('Geburtstagsgutschein nur einmal im Jahr', (select count(*) from public.client_coupons k join public.clients c on c.id = k.client_id
  where c.profile_id = '00000000-0000-0000-0000-00000000000a' and k.kind = 'birthday' and k.expires_at is not null) = 1);
-- Teil 117: Jahreswechsel + verschobenes Datum → trotzdem erst nach 335 Tagen
update public.clients set birthday_coupon_year = 2000, birthday_coupon_at = null where profile_id = '00000000-0000-0000-0000-00000000000a';
select public.razom_birthday_run();
select pg_temp.t('Teil 117: kein zweiter Gutschein binnen 335 Tagen', (select count(*) from public.client_coupons k join public.clients c on c.id = k.client_id
  where c.profile_id = '00000000-0000-0000-0000-00000000000a' and k.kind = 'birthday' and k.expires_at is not null) = 1);
insert into public.orders (id, client_id, status, estimate_max) values ('ord-a-3', '00000000-0000-0000-0000-00000000000a', 'offen', 20),
  ('ord-a-4', '00000000-0000-0000-0000-00000000000a', 'offen', 45), ('ord-a-5', '00000000-0000-0000-0000-00000000000a', 'offen', 22);
select k.id as bday from public.client_coupons k join public.clients c on c.id = k.client_id
 where c.profile_id = '00000000-0000-0000-0000-00000000000a' and k.kind = 'birthday' and k.expires_at is not null \gset
select k.id as welc from public.client_coupons k join public.clients c on c.id = k.client_id
 where c.profile_id = '00000000-0000-0000-0000-00000000000a' and k.code = 'WELC-A' \gset
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Geburtstagsgutschein 10 € wird vom Mindestauftrag (20 €) abgezogen', (public.apply_client_coupon('ord-a-3',
  :'bday') ->> 'eur')::numeric = 10);
select pg_temp.t('derselbe Gutschein kein zweites Mal', (public.apply_client_coupon('ord-a-4',
  :'bday') ->> 'ok')::boolean = false);
select pg_temp.t('zweiter Gutschein auf denselben Auftrag verweigert', (public.apply_client_coupon('ord-a-3',
  :'welc') ->> 'reason') = 'state');
select pg_temp.t('Willkommensrabatt 5 € unter Schwelle (22 € < 25 €) verweigert', (public.apply_client_coupon('ord-a-5',
  :'welc') ->> 'reason') = 'threshold');
select pg_temp.t('Willkommensrabatt 5 € auf 45 €', (public.apply_client_coupon('ord-a-4',
  :'welc') ->> 'eur')::numeric = 5);
update public.orders set coupon_eur = 0, coupon_id = null where id = 'ord-a-4';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Kunde kann Gutscheinbetrag am Auftrag nicht löschen', (select coupon_eur from public.orders where id = 'ord-a-4') = 5);
set role authenticated; set request.jwt.claim.sub = :B;
do $$ declare r jsonb; begin for i in 1..10 loop r := public.redeem_promo_code('RATEN' || i); end loop;
  if public.redeem_promo_code('RATEN11') ->> 'reason' <> 'rate' then raise exception 'FAIL Promo-Code-Rate-Limit'; end if;
  raise notice 'ok   Promo-Codes durchprobieren: nach 10 Versuchen/Std. gesperrt'; end $$;
reset role; reset request.jwt.claim.sub;

-- ========== 7. Admin: Anrufe/Minuten in 1 Tipp, Backup, Protokoll ==========
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin erfasst Anruf', (public.crm_usage_add((select id from public.clients where profile_id = '00000000-0000-0000-0000-00000000000a'), 'call') ->> 'ok')::boolean);
select pg_temp.t('Admin bucht 30 Minuten zu', (public.crm_usage_add((select id from public.clients where profile_id = '00000000-0000-0000-0000-00000000000a'), 'minutes_added', 30) ->> 'ok')::boolean);
select pg_temp.t('Minutenstand +30', (select remaining_minutes from public.clients where profile_id = '00000000-0000-0000-0000-00000000000a') >= 30);
-- Teil 105: Stundenpakete (Karte A hat hier 30 eigene Minuten)
create temp table t105 as select id cid, remaining_minutes r0 from public.clients where profile_id = '00000000-0000-0000-0000-00000000000a';
select pg_temp.t('Pakete: 30 €/Std., Preis berechnet die Datenbank', (select price_eur from public.hour_plans where key = 'start') = 142.50 and (select price_eur from public.hour_plans where key = 'standard') = 270);
select pg_temp.t('Paket ändern: Preis folgt dem Satz', public.crm_hour_plans_save('{"key":"gross","name_de":"Groß","hours":"2","rate_eur":"40","discount_pct":"25","months":"3","active":false}') ->> 'price_eur' = '60.00');
select pg_temp.t('Paket mit 0 Stunden abgelehnt', public.crm_hour_plans_save('{"key":"gross","name_de":"Groß","hours":"0","rate_eur":"40","months":"3"}') ->> 'reason' = 'invalid');
select pg_temp.denied('Paketpreis nicht direkt änderbar', 'update public.hour_plans set rate_eur = 1');
select pg_temp.t('Paket gutgeschrieben', (public.crm_hour_package_add((select cid from t105), 'gross') ->> 'package_minutes')::int = 120);
select pg_temp.t('Abbuchen: erst eigene Minuten, dann Paket', (select (r ->> 'remaining_minutes')::int = 0 and (r ->> 'package_minutes')::int = 110 from (select public.crm_usage_add((select cid from t105), 'minutes_used', (select r0 from t105) + 10) r) x));
select pg_temp.t('Rückgängig: beide Stände wie vorher', (select (r ->> 'remaining_minutes')::int = (select r0 from t105) and (r ->> 'package_minutes')::int = 120
  from (select public.crm_usage_undo((select id from public.client_usage_logs where package_use is not null)) r) x));
select pg_temp.t('Mehr als vorhanden: Rest geht ins Minus', (select (r ->> 'remaining_minutes')::int = -5 and (r ->> 'package_minutes')::int = 0 from (select public.crm_usage_add((select cid from t105), 'minutes_used', (select r0 from t105) + 125) r) x));
do $$ begin perform public.crm_usage_undo((select id from public.client_usage_logs where package_use is not null)); end $$;
select pg_temp.t('Paket storniert', (public.crm_hour_package_cancel((select cid from t105), (select id from public.client_hour_packages)) ->> 'package_minutes')::int = 0);
reset role; reset request.jwt.claim.sub;
set role service_role;
select pg_temp.t('Stripe-Zahlung schreibt Paket gut', (public.razom_hour_package_paid('cs_1', '00000000-0000-0000-0000-00000000000a', 'start', 'Start', 300, 6, 142.5) ->> 'id') is not null);
select pg_temp.t('Stripe-Wiederholung bucht nicht doppelt', (public.razom_hour_package_paid('cs_1', '00000000-0000-0000-0000-00000000000a', 'start', 'Start', 300, 6, 142.5) ->> 'duplicate')::boolean);
reset role;
select pg_temp.t('Bezahltes Paket: genau ein Rechnungswunsch', (select count(*) from public.client_doc_requests where note like 'Stundenpaket%') = 1);
delete from public.client_doc_requests where note like 'Stundenpaket%';
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Kunde sieht sein Paket und nur aktive Angebote', (select (r ->> 'minutes_left')::int = 300 and jsonb_array_length(r -> 'plans') = 2 from (select public.my_hour_packages() r) x));
select pg_temp.denied('Kunde schreibt sich kein Paket gut', $q$insert into public.client_hour_packages (profile_id, name, minutes_total, minutes_left, expires_at) values (auth.uid(), 'x', 60, 60, '2099-01-01')$q$);
select pg_temp.denied('Kunde ruft Stripe-Gutschrift nicht auf', $q$select public.razom_hour_package_paid('cs_2', auth.uid(), 'start', 'x', 300, 6, 1)$q$);
select pg_temp.t('Kunde ändert keine Pakete', public.crm_hour_plans_save('{"key":"start","name_de":"xx","hours":"1","rate_eur":"1","months":"1"}') ->> 'reason' = 'admin' and public.crm_hour_package_add((select id from public.clients limit 1), 'start') ->> 'reason' = 'admin');
set request.jwt.claim.sub = :B;
select pg_temp.t('Fremde Pakete unsichtbar', pg_temp.cnt('select * from public.client_hour_packages') = 0);
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin-Backup enthält Kunden, Aufträge, Adressen', (select (r ->> 'ok')::boolean and (r -> 'counts' ->> 'clients')::int >= 2 and (r -> 'counts' ->> 'orders')::int >= 3
  and (r -> 'counts' ->> 'saved_addresses')::int = 1 and position('pay_token' in (r -> 'data' -> 'orders')::text) = 0 from (select public.razom_admin_backup() r) x));
select pg_temp.t('Super-Admin liest Sicherheitsprotokoll', (public.razom_security_log_list(50) ->> 'ok')::boolean and pg_temp.cnt('select * from public.security_audit_logs') > 0);
select pg_temp.denied('Protokoll ist unveränderbar (UPDATE)', $q$update public.security_audit_logs set kind = 'x'$q$);
reset role;
select pg_temp.denied('Protokoll ist unveränderbar (DELETE, auch Server)', 'delete from public.security_audit_logs');
set role authenticated; set request.jwt.claim.sub = :ADM2;
select pg_temp.t('normaler Admin (nicht Super-Admin) liest Protokoll nicht', pg_temp.cnt('select * from public.security_audit_logs') = 0
  and public.razom_security_log_list() ->> 'reason' = 'superadmin');
reset role; reset request.jwt.claim.sub;
update public.platform_settings set min_total_eur = 20.5;
select pg_temp.t('Einstellungsänderung im Protokoll (alt → neu)', exists (select 1 from public.security_audit_logs where kind = 'settings_change' and details -> 'changes' ? 'min_total_eur'));
select pg_temp.t('Backup im Protokoll', exists (select 1 from public.security_audit_logs where kind = 'backup_export'));

-- ========== 7b. Teil 86: Rechnungsanschrift ==========
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Rechnung nötig ohne Anschrift erlaubt (Teil 103)', (public.my_client_save('{"needs_invoice": true, "billing_street": "", "billing_house_number": "", "billing_zip": "", "billing_city": ""}') ->> 'ok')::boolean);
select pg_temp.t('Rechnung nötig: PLZ muss 5-stellig sein', public.my_client_save('{"needs_invoice": true, "billing_street": "Musterstraße", "billing_house_number": "12a", "billing_zip": "7163", "billing_city": "Ludwigsburg"}') ->> 'reason' = 'billing_zip');
select pg_temp.t('Rechnungsanschrift gespeichert', (public.my_client_save('{"needs_invoice": true, "billing_street": "Musterstraße <b>", "billing_house_number": "12a", "billing_zip": "71638", "billing_city": "Ludwigsburg"}') ->> 'ok')::boolean);
select pg_temp.t('my_client liefert Rechnungsanschrift (ohne HTML)', (select (c ->> 'needs_invoice')::boolean and c ->> 'billing_street' = 'Musterstraße b' and c ->> 'billing_zip' = '71638'
  and c ->> 'billing_city' = 'Ludwigsburg' from (select public.my_client() c) x));
select pg_temp.t('Teil-Speichern lässt Rechnungsanschrift unverändert', (public.my_client_save('{"email": "a@x.de"}') ->> 'ok')::boolean
  and (select public.my_client() ->> 'billing_house_number') = '12a');
select pg_temp.denied('Kunde ändert Rechnungsfeld fremder Karte direkt', $q$update public.clients set billing_city = 'X'$q$);
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('CRM-Liste enthält Rechnungsanschrift', exists (select 1 from jsonb_array_elements(public.crm_clients()) e where (e ->> 'needs_invoice')::boolean and e ->> 'billing_city' = 'Ludwigsburg'));
select pg_temp.t('Admin: Rechnungsanschrift unvollständig abgelehnt', public.crm_client_billing((select id from public.clients where profile_id = '00000000-0000-0000-0000-00000000000a'), '{"needs_invoice": true, "billing_street": "Weg"}') ->> 'reason' = 'billing_house_number');
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('Kunde darf crm_client_billing nicht', public.crm_client_billing((select null::uuid), '{}') ->> 'reason' = 'admin');
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('AppSheet-Warteschlange enthält Rechnungsanschrift', exists (select 1 from jsonb_array_elements(public.crm_appsheet_queue(false) -> 'clients') e
  where (e ->> 'needs_invoice')::boolean and e ->> 'billing_zip' = '71638'));
reset role; reset request.jwt.claim.sub;

-- ========== 7c. Teil 87: Belege anfordern, automatische Verknüpfung ==========
update public.clients set needs_invoice = false where profile_id = :A;
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Beleg ohne Anfrage/Zeitraum abgelehnt', public.my_doc_request('quittung', null, '', '') ->> 'reason' = 'what');
select pg_temp.t('Beleg anlegen nur als Admin', public.crm_doc_add(gen_random_uuid(), 'steuer') ->> 'reason' = 'admin');
select pg_temp.t('Beleg zu fremder Anfrage abgelehnt', public.my_doc_request('quittung', 'ord-b-1', '', '') ->> 'reason' = 'order');
select pg_temp.t('Quittung zur eigenen Anfrage angefordert', (public.my_doc_request('quittung', 'ord-a-1', '', 'bitte per Telegram') ->> 'ok')::boolean);
select pg_temp.t('gleiche offene Anforderung nicht doppelt', (public.my_doc_request('quittung', 'ord-a-1', '', '') ->> 'dup')::boolean);
select pg_temp.t('Teil 106: kein Beleg ohne Anfrage', public.my_doc_request('zahlung', null, 'November 2026', '') ->> 'reason' = 'what');
select pg_temp.t('Kunde sieht eigene Anforderungen', jsonb_array_length(public.my_doc_requests()) = 1);
select pg_temp.denied('Kunde legt Anforderung direkt an', $q$insert into public.client_doc_requests (client_id, kind) select id, 'rechnung' from public.clients limit 1$q$);
select pg_temp.denied('Kunde setzt eigene Anforderung auf erledigt', $q$update public.client_doc_requests set status = 'erledigt'$q$);
select pg_temp.t('Kunde darf crm_doc_request_set nicht', public.crm_doc_request_set(gen_random_uuid(), '{"status":"erledigt"}') ->> 'reason' = 'admin');
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('B sieht keine Anforderungen von A', jsonb_array_length(public.my_doc_requests()) = 0 and pg_temp.cnt('select * from public.client_doc_requests') = 0);
select pg_temp.denied('B ruft Admin-Liste der Belege', 'select public.crm_doc_requests()');
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin sieht offene Anforderungen mit Anfrage-Betrag', (select count(*) = 1 and bool_or((e -> 'order' ->> 'amount')::numeric > 0) from jsonb_array_elements(public.crm_doc_requests('offen')) e));
select pg_temp.t('Admin: fremder Dateipfad abgelehnt', public.crm_doc_request_set((select id from public.client_doc_requests where kind = 'quittung'), '{"file_path":"x/y/z.pdf"}') ->> 'reason' = 'invalid');
select pg_temp.t('Admin: erledigt mit PDF', (public.crm_doc_request_set((select id from public.client_doc_requests where kind = 'quittung'),
  jsonb_build_object('status', 'erledigt', 'file_path', (select client_id::text || '/' || id::text || '/Quittung.pdf' from public.client_doc_requests where kind = 'quittung'), 'file_name', 'Quittung.pdf', 'appsheet', true)) ->> 'ok')::boolean);
select pg_temp.t('erledigt: Zeitpunkt, AppSheet-Vermerk, PDF-Pfad gespeichert', (select done_at is not null and appsheet_at is not null and file_path like '%/Quittung.pdf' from public.client_doc_requests where kind = 'quittung'));
reset role; reset request.jwt.claim.sub;
update public.clients set needs_invoice = true where profile_id = :A;
-- ========== 7c-2. Teil 103: Weitergabe an Kollegen, Anschrift freiwillig, Belege durch den Admin ==========
insert into public.order_handovers (order_id, taker_name) values ('ord-a-1', 'Test');
select pg_temp.denied('Zweite offene Weitergabe derselben Anfrage', $q$insert into public.order_handovers (order_id) values ('ord-a-1')$q$);
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Kunde sieht keine Weitergaben', pg_temp.cnt('select * from public.order_handovers') = 0);
select pg_temp.denied('Kunde legt Weitergabe an', $q$insert into public.order_handovers (order_id) values ('ord-a-1')$q$);
select pg_temp.t('Rechnung ohne Anschrift speicherbar', (public.my_client_save('{"needs_invoice":true,"billing_street":"","billing_house_number":"","billing_zip":"","billing_city":""}') ->> 'ok')::boolean);
select pg_temp.t('Halbe Anschrift abgelehnt', public.my_client_save('{"needs_invoice":true,"billing_street":"Musterstraße","billing_zip":"71638","billing_city":"Ludwigsburg"}') ->> 'reason' = 'billing_house_number');
select pg_temp.t('Kunde darf crm_doc_add nicht', public.crm_doc_add((select id from public.clients where profile_id = :A), 'rechnung', 'ord-a-1', '') ->> 'reason' = 'admin');
reset role; reset request.jwt.claim.sub;
set role anon;
select pg_temp.denied('Ohne Anmeldung keine Weitergaben', 'select * from public.order_handovers');
reset role;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin legt Beleg zur Anfrage an', (public.crm_doc_add((select id from public.clients where profile_id = :A), 'rechnung', 'ord-a-1', '') ->> 'ok')::boolean);
select pg_temp.t('Zweiter Aufruf nutzt dieselbe offene Zeile', (select count(*) = 1 from (select public.crm_doc_add((select id from public.clients where profile_id = :A), 'rechnung', 'ord-a-1', '') ->> 'id' union select id::text from public.client_doc_requests where kind = 'rechnung' and status = 'offen' and order_id = 'ord-a-1') x));
select pg_temp.t('Beleg zu fremder Anfrage abgelehnt (Admin)', public.crm_doc_add((select id from public.clients where profile_id = :A), 'rechnung', 'ord-b-1', '') ->> 'reason' = 'order');
reset role; reset request.jwt.claim.sub;
update public.client_doc_requests set created_at = now() - interval '3 years' where kind = 'rechnung' and order_id = 'ord-a-1';
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Kunde sieht auch drei Jahre alte Belege', exists (select 1 from jsonb_array_elements(public.my_doc_requests()) e where e ->> 'kind' = 'rechnung'));
reset role; reset request.jwt.claim.sub;
-- Automatische Verknüpfung: App-Konto C (ohne Karte aus der CRM) + Bestandskarte mit Einwilligung und gleicher Nummer
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'c@x.de');
insert into public.profiles (id, email, full_name, role, phone) values ('00000000-0000-0000-0000-0000000000c1', 'c@x.de', 'Telegram', 'client', '+491744444444');
select pg_temp.t('neues App-Konto bekommt automatische Karte', exists (select 1 from public.clients where profile_id = '00000000-0000-0000-0000-0000000000c1' and gdpr_consent_source = 'app'));
insert into public.telegram_links (user_id, telegram_id) values ('00000000-0000-0000-0000-0000000000c1', 1004);
insert into public.clients (full_name, phone, gdpr_consent, gdpr_consent_source, balance_eur, legacy_crm_id) values ('Carla Bestand', '0174 4444444', true, 'paper', 15, 'crm-carla');
insert into public.clients (full_name, phone, gdpr_consent, gdpr_consent_source) values ('Dora ohne Einwilligung', '+49 175 5555555', false, '');
select pg_temp.t('ohne bestätigte Nummer keine Verknüpfung', (select profile_id is null from public.clients where legacy_crm_id = 'crm-carla'));
insert into public.telegram_phone_verifications (telegram_id, phone) values (1004, '+491744444444');
select pg_temp.t('Telegram-Nummer bestätigt → Bestandskarte mit Einwilligung verknüpft', (select profile_id = '00000000-0000-0000-0000-0000000000c1' from public.clients where legacy_crm_id = 'crm-carla'));
select pg_temp.t('automatische Karte aufgelöst', (select count(*) = 1 from public.clients where profile_id = '00000000-0000-0000-0000-0000000000c1'));
select pg_temp.t('Guthaben der Karte im Konto', (select balance_eur = 15 and full_name = 'Carla Bestand' from public.profiles where id = '00000000-0000-0000-0000-0000000000c1'));
-- umgekehrt: Konto D mit bestätigter Nummer existiert, Admin trägt später die Einwilligung nach
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000d1', 'd@x.de');
insert into public.profiles (id, email, full_name, role, phone) values ('00000000-0000-0000-0000-0000000000d1', 'd@x.de', 'Dora TG', 'client', '+491755555555');
insert into public.telegram_links (user_id, telegram_id) values ('00000000-0000-0000-0000-0000000000d1', 1005);
insert into public.telegram_phone_verifications (telegram_id, phone) values (1005, '+491755555555');
select pg_temp.t('Karte ohne Einwilligung wird nicht verknüpft', (select profile_id is null from public.clients where full_name = 'Dora ohne Einwilligung'));
update public.clients set gdpr_consent = true, gdpr_consent_source = 'oral' where full_name = 'Dora ohne Einwilligung';
select pg_temp.t('Einwilligung nachgetragen → Konto verknüpft', (select profile_id = '00000000-0000-0000-0000-0000000000d1' from public.clients where full_name = 'Dora ohne Einwilligung'));
-- zwei offene Karten mit derselben Nummer: keine automatische Entscheidung
insert into public.clients (full_name, phone, gdpr_consent, gdpr_consent_source) values ('Ehepaar 1', '+49 176 6666666', true, 'paper'), ('Ehepaar 2', '+49 176 6666666', true, 'paper');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000e1', 'e@x.de');
insert into public.profiles (id, email, full_name, role) values ('00000000-0000-0000-0000-0000000000e1', 'e@x.de', 'E TG', 'client');
insert into public.telegram_links (user_id, telegram_id) values ('00000000-0000-0000-0000-0000000000e1', 1006);
insert into public.telegram_phone_verifications (telegram_id, phone) values (1006, '+491766666666');
select pg_temp.t('mehrdeutige Nummer bleibt beim Admin', not exists (select 1 from public.clients where full_name like 'Ehepaar%' and profile_id is not null));
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.denied('Kunde ruft Autolink direkt', $q$select public.razom_client_autolink('00000000-0000-0000-0000-0000000000e1')$q$);
reset role; reset request.jwt.claim.sub;

-- ========== 7d. Teil 90: Fremde Nummer darf keine Kundenkarte übernehmen ==========
-- Angreifer M: eigenes Konto (E-Mail), trägt die Nummer einer Bestandskundin ein und setzt phone_verified selbst
insert into public.clients (full_name, phone, gdpr_consent, gdpr_consent_source, balance_eur, legacy_crm_id) values ('Opfer Bestand', '+49 177 7777777', true, 'paper', 50, 'crm-opfer');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000f1', 'm@x.de');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f1';
insert into public.profiles (id, email, full_name, role, phone, phone_verified, email_verified) values ('00000000-0000-0000-0000-0000000000f1', 'm@x.de', 'Mallory', 'client', '+491777777777', true, true);
select pg_temp.t('Selbst angelegtes Profil: phone/email_verified zurückgesetzt', (select not phone_verified and not email_verified from public.profiles where id = '00000000-0000-0000-0000-0000000000f1'));
update public.profiles set phone_verified = true, email_verified = true where id = '00000000-0000-0000-0000-0000000000f1';
select pg_temp.t('Selbst gesetztes phone_verified wird verworfen', (select not phone_verified and not email_verified from public.profiles where id = '00000000-0000-0000-0000-0000000000f1'));
reset role; reset request.jwt.claim.sub;
-- auch wenn das Kennzeichen (z. B. aus alter Zeit) gesetzt ist: ohne Telegram-Bestätigung keine Verknüpfung
update public.profiles set phone_verified = true where id = '00000000-0000-0000-0000-0000000000f1';
select pg_temp.t('razom_verified_phone ignoriert profiles.phone_verified', public.razom_verified_phone('00000000-0000-0000-0000-0000000000f1') = '');
select pg_temp.t('Autolink ohne Telegram-Nummer verweigert', public.razom_client_autolink('00000000-0000-0000-0000-0000000000f1') ->> 'reason' = 'no_phone');
update public.clients set gdpr_consent_source = 'oral' where legacy_crm_id = 'crm-opfer';
update public.clients set phone = '+49 177 7777777 ' where legacy_crm_id = 'crm-opfer';
select pg_temp.t('Karte der Kundin bleibt unverknüpft, Guthaben bleibt', (select profile_id is null and balance_eur = 50 from public.clients where legacy_crm_id = 'crm-opfer'));
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f1';
update public.profiles set phone = '+491777777778' where id = '00000000-0000-0000-0000-0000000000f1';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Kunde mit Karte ändert Nummer nicht direkt (nur per Antrag)', (select phone = '+491777777777' from public.profiles where id = '00000000-0000-0000-0000-0000000000f1'));
-- Server (Edge Function, ohne auth.uid) darf weiterhin bestätigen
update public.profiles set phone_verified = true where id = '00000000-0000-0000-0000-0000000000f1';
select pg_temp.t('Server darf phone_verified setzen', (select phone_verified from public.profiles where id = '00000000-0000-0000-0000-0000000000f1'));
select pg_temp.t('tg_web_logins: Code-Spalte vorhanden, kein Zugriff für Kunden', exists (select 1 from information_schema.columns where table_name = 'tg_web_logins' and column_name = 'code')
  and not has_table_privilege('authenticated', 'public.tg_web_logins', 'select'));

-- ========== 7e. Teil 91: Kunde löscht freiwillige Angaben selbst ==========
update public.clients set birth_date = '1980-05-05', street = 'Hauptstr.', house_number = '1', postal_code = '71638', city = 'Ludwigsburg',
  email = 'carla@x.de', extra_contacts = 'WhatsApp', needs_invoice = true, billing_street = 'Hauptstr.', billing_house_number = '1', billing_zip = '71638', billing_city = 'Ludwigsburg'
  where legacy_crm_id = 'crm-carla';
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
-- my_client() ist STABLE und sieht Änderungen erst im nächsten Statement
select pg_temp.t('Teil 116: Zusatzangaben angenommen', (public.my_client_save('{"extras": {"salutation": "frau", "phone2": "0151 7654321", "via": "whatsapp", "time": "x", "langs": ["ru", "uk", "uk", "zz"], "boese": 1}}') ->> 'ok')::boolean);
select pg_temp.t('Teil 116: Unbekanntes fällt weg', public.my_client() -> 'extras' = '{"salutation": "frau", "phone2": "+491517654321", "via": "whatsapp", "langs": ["uk", "ru"]}'::jsonb);
select public.my_client_save('{"extras": {"via": ""}}'); select public.my_client_save('{"email": "a@x.de"}');
select pg_temp.t('Teil 116: Teil-Speichern ändert nur mitgeschickte Angaben, leer = gelöscht', public.my_client() -> 'extras' = '{"salutation": "frau", "phone2": "+491517654321", "langs": ["uk", "ru"]}'::jsonb);
select pg_temp.t('Teil 116: ungültige zweite Nummer abgelehnt', public.my_client_save('{"extras": {"phone2": "abc"}}') ->> 'reason' = 'phone');
select public.my_client_forget('extras');
select pg_temp.t('Teil 116: Zusatzangaben gelöscht', public.my_client() -> 'extras' = '{}'::jsonb);
select pg_temp.t('unbekanntes Feld abgelehnt', public.my_client_forget('full_name') ->> 'reason' = 'field');
select pg_temp.t('Löschen: Geburtsdatum, Adresse, Rechnung, E-Mail, Notiz', (public.my_client_forget('birth_date') ->> 'ok')::boolean and (public.my_client_forget('address') ->> 'ok')::boolean
  and (public.my_client_forget('billing') ->> 'ok')::boolean and (public.my_client_forget('email') ->> 'ok')::boolean and (public.my_client_forget('extra_contacts') ->> 'ok')::boolean);
select pg_temp.t('Geburtsdatum gelöscht', (public.my_client() ->> 'birth_date') is null);
select pg_temp.t('Wohnadresse gelöscht', public.my_client() ->> 'street' = '' and public.my_client() ->> 'city' = '');
select pg_temp.t('Rechnungsanschrift gelöscht', not (public.my_client() ->> 'needs_invoice')::boolean and public.my_client() ->> 'billing_zip' = '');
select pg_temp.t('E-Mail und Notiz gelöscht', public.my_client() ->> 'email' = '' and public.my_client() ->> 'extra_contacts' = '');
select pg_temp.t('Name und Telefon bleiben', public.my_client() ->> 'full_name' = 'Carla Bestand' and public.my_client() ->> 'phone' <> '');
select pg_temp.t('Teil 117: nach dem Löschen kein neues Datum ohne Antrag', public.my_client_save('{"birth_date":"1980-05-06"}') ->> 'reason' = 'birth_locked' and (public.my_client() ->> 'birth_locked')::boolean);
update public.profiles set birth_date = '1980-05-06' where id = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.t('Teil 117: auch nicht direkt über das Profil', (public.my_client() ->> 'birth_date') is null);
select public.request_profile_change('birth_date', '1980-05-06') ->> 'id' as rq \gset
reset role; reset request.jwt.claim.sub;
select public.razom_pcr_decide(:'rq', true, null, 'telegram');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
update public.profiles set birth_date = '1980-01-01' where id = '00000000-0000-0000-0000-0000000000c1';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Teil 117: bestätigtes Datum gilt sofort, direktes Ändern wirkungslos', (select p.birth_date = '1980-05-06' and c.birth_date = '1980-05-06' and coalesce(p.postal_code, '') = '' and c.birth_date_set_at is null
  from public.profiles p join public.clients c on c.profile_id = p.id where p.id = '00000000-0000-0000-0000-0000000000c1'));
-- Teil 118: neuer Antrag ersetzt den alten, Entscheidung nur für den angezeigten Stand, Bot nur in engen Grenzen
create function pg_temp.ver(p uuid) returns bigint language sql as $$ select floor(extract(epoch from created_at) * 1000)::bigint from public.profile_change_requests where id = p $$;
create function pg_temp.auto(p uuid) returns text language sql as $$ select coalesce(public.razom_pcr_decide_v(p, pg_temp.ver(p), true, null, 'auto') ->> 'reason', 'ok') $$;
delete from public.rate_limits;   -- mehr Anträge als das Stundenlimit
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000c1', false);
select public.request_profile_change('full_name', 'Carla Bestandd') ->> 'id' as n1 \gset
select pg_temp.ver(:'n1') as v1 \gset
select pg_sleep(0.01);
select pg_temp.t('Teil 118: derselbe Wunsch noch einmal → derselbe Antrag', public.request_profile_change('full_name', 'Carla Bestandd') ->> 'id' = :'n1' and pg_temp.ver(:'n1') = :v1);
select pg_temp.t('Teil 118: neuer Wert ersetzt den offenen Antrag', public.request_profile_change('full_name', 'Carla Bestandt') ->> 'id' = :'n1');
select pg_temp.t('Teil 118: alter Knopf bestätigt nichts', public.razom_pcr_decide_v(:'n1', :v1, true, null, 'telegram') ->> 'reason' = 'stale');
select pg_temp.t('Teil 118: Name danach unverändert', (select full_name = 'Carla Bestand' from public.clients where legacy_crm_id = 'crm-carla'));
select pg_temp.t('Teil 118: Bot bestätigt den aktuellen Stand', pg_temp.auto(:'n1') = 'ok');
select pg_temp.t('Teil 118: Name übernommen, zweiter Tipp wirkungslos', (select full_name = 'Carla Bestandt' from public.clients where legacy_crm_id = 'crm-carla') and pg_temp.auto(:'n1') = 'decided');
select public.request_profile_change('full_name', 'Carla Bestandx') ->> 'id' as n2 \gset
select pg_temp.t('Teil 118: zweite automatische Änderung', pg_temp.auto(:'n2') = 'ok');
select public.request_profile_change('full_name', 'Carla Bestand') ->> 'id' as n3 \gset
select pg_temp.t('Teil 118: dritte in 30 Tagen nur durch den Admin', pg_temp.auto(:'n3') = 'limit');
select pg_temp.t('Teil 118: Admin bestätigt sie', (public.razom_pcr_decide_v(:'n3', pg_temp.ver(:'n3'), true, null, 'telegram') ->> 'ok')::boolean);
delete from public.rate_limits;
select public.request_profile_change('birth_date', '1981-01-01') ->> 'id' as b1 \gset
select pg_temp.t('Teil 118: Geburtsdatum nie automatisch', pg_temp.auto(:'b1') = 'field');
delete from public.profile_change_requests where id = :'b1';
select phone as cph from public.clients where legacy_crm_id = 'crm-carla' \gset
select public.request_profile_change('phone', '+4915199900118') ->> 'id' as p1 \gset
select pg_temp.t('Teil 118: Nummer ohne Telegram-Bestätigung nicht automatisch', pg_temp.auto(:'p1') = 'unverified');
begin;
insert into public.telegram_links (telegram_id, user_id) values (990118, '00000000-0000-0000-0000-0000000000c1') on conflict do nothing;
insert into public.telegram_phone_verifications (telegram_id, phone, verified_at) select telegram_id, '+4915199900118', now() from public.telegram_links where user_id = '00000000-0000-0000-0000-0000000000c1'
  on conflict (telegram_id) do update set phone = excluded.phone, verified_at = excluded.verified_at;
insert into public.clients (full_name, phone) values ('Anderer Kunde', '+4915199900118');
select pg_temp.t('Teil 118: Nummer eines anderen Kunden nie automatisch', pg_temp.auto(:'p1') = 'phone_taken');
delete from public.clients where full_name = 'Anderer Kunde';
select pg_temp.t('Teil 118: über Telegram bestätigte Nummer automatisch', pg_temp.auto(:'p1') = 'ok');
rollback;
delete from public.profile_change_requests where id = :'p1';
set role authenticated;
select pg_temp.denied('Teil 118: Kundin ruft razom_pcr_decide_v', $q$select public.razom_pcr_decide_v(gen_random_uuid(), 1, true, null, 'auto')$q$);
select pg_temp.t('Teil 118: Kundin kann nicht über pcr_decide bestätigen', coalesce((public.pcr_decide(:'n3', true, null) ->> 'ok')::boolean, false) = false);
reset role; reset request.jwt.claim.sub;
set role anon;
select pg_temp.denied('anon ruft my_client_forget', $q$select public.my_client_forget('email')$q$);
reset role;

-- ========== 7f. Teil 95: Einladen in die App, Bewertung nach dem Termin ==========
insert into public.orders (id, client_id, status, client_name, order_date) values ('ord-a-95', '00000000-0000-0000-0000-00000000000a', 'abgeschlossen', 'Anna Opfer', '2026-12-01'),
  ('ord-a-96', '00000000-0000-0000-0000-00000000000a', 'offen', 'Anna Opfer', '2027-01-01');
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('fremder Kunde kann nicht bewerten', public.my_order_feedback('ord-a-95', 1, 'schlecht') ->> 'reason' = 'not_found');
select pg_temp.t('Kunde kann keine Einladung vermerken', public.crm_client_invited((select id from public.clients limit 1)) ->> 'reason' = 'admin');
select pg_temp.t('Kunde sieht keine Einladungsliste / Bewertungen anderer', public.crm_invite_marks() = '[]'::jsonb and public.crm_feedback_list(10) = '[]'::jsonb);
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('offene Anfrage nicht bewertbar', public.my_order_feedback('ord-a-96', 5, '') ->> 'reason' = 'state');
select pg_temp.t('Sterne außerhalb 1–5 abgelehnt', public.my_order_feedback('ord-a-95', 6, '') ->> 'reason' = 'rating');
select pg_temp.t('eigener erledigter Termin: Bewertung gespeichert', (public.my_order_feedback('ord-a-95', 4, 'Sehr freundlich') ->> 'ok')::boolean);
select pg_temp.t('eigene Bewertung lesbar', public.my_feedbacks() -> 0 ->> 'rating' = '4');
select pg_temp.denied('Kunde schreibt Bewertung direkt in die Tabelle', $q$update public.order_feedback set rating = 5$q$);
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('fremde Bewertung unsichtbar', pg_temp.cnt('select 1 from public.order_feedback') = 0 and public.my_feedbacks() = '[]'::jsonb);
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin sieht Bewertung mit Kundenname', public.crm_feedback_list(10) -> 0 ->> 'client_name' = 'Anna Opfer');
select pg_temp.t('Admin vermerkt Einladung', (public.crm_client_invited((select id from public.clients where erased_at is null limit 1)) ->> 'count')::int = 1);
select pg_temp.t('Einladung in der Liste', jsonb_array_length(public.crm_invite_marks()) = 1);
reset role; reset request.jwt.claim.sub;
set role anon;
select pg_temp.denied('anon liest Bewertungen', $q$select * from public.order_feedback$q$);
reset role;

-- ========== 7g. Teil 96: Telegram-Business-Entwürfe nur für den Server ==========
select pg_temp.t('Business-Tabellen: kein Zugriff für anon/authenticated', not has_table_privilege('authenticated', 'public.biz_drafts', 'select')
  and not has_table_privilege('authenticated', 'public.biz_chats', 'select') and not has_table_privilege('anon', 'public.biz_connections', 'select'));
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.denied('auch Admin liest Entwürfe nicht direkt (nur Bot)', $q$select * from public.biz_drafts$q$);
reset role; reset request.jwt.claim.sub;

-- ========== 7h. Teil 98: Razom Hilfe – kostenlose ehrenamtliche Hilfe ==========
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000000f', 'v@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent) values ('00000000-0000-0000-0000-00000000000f', 'v@x.de', 'Vera Ehrenamt', 'client', true);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000f';
select pg_temp.t('Hilfe aus: Mitmachen nicht möglich', public.hilfe_join(true) ->> 'reason' = 'off');
select pg_temp.denied('Ehrenamtliche setzt Zähler selbst', $q$update public.profiles set hilfe_helps = 99, hilfe_volunteer = true where id = '00000000-0000-0000-0000-00000000000f' and hilfe_helps = 99$q$);
select pg_temp.t('Zähler/Kennzeichen nicht selbst änderbar', (select hilfe_helps = 0 and not hilfe_volunteer from public.profiles where id = '00000000-0000-0000-0000-00000000000f'));
reset role; reset request.jwt.claim.sub;
update public.platform_settings set hilfe_public = true, hilfe_fallback_hours = 24;
delete from public.rate_limits;   -- Testkunde B hat sein Stundenlimit für Anfragen schon erreicht
set role authenticated; set request.jwt.claim.sub = :B;
insert into public.orders (id, client_id, status, is_volunteer, client_name, contact_phone, event_address, description, order_date)
  values ('ord-h-1', '00000000-0000-0000-0000-00000000000b', 'offen', true, 'Bob Angreifer', '+491722222222', 'Böseweg 1, 71638 Ludwigsburg', 'Brief vom Jobcenter verstehen', '2027-01-10');
select pg_temp.denied('Hilfe-Anfrage mit Preis', $q$insert into public.orders (id, client_id, status, is_volunteer, agreed_price) values ('ord-h-x', '00000000-0000-0000-0000-00000000000b', 'offen', true, 30)$q$);
select pg_temp.denied('Kunde setzt später Preis auf Hilfe-Anfrage', $q$update public.orders set agreed_price = 25 where id = 'ord-h-1'$q$);
update public.orders set is_volunteer = false where id = 'ord-h-1';
select pg_temp.t('Kunde kann Kennzeichen nicht direkt umstellen', (select is_volunteer from public.orders where id = 'ord-h-1'));
select pg_temp.t('Kunde sieht die Tafel ohne Ehrenamt nicht', pg_temp.cnt('select * from public.hilfe_board()') = 0);
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000f';
select pg_temp.t('Mitmachen ohne Regeln abgelehnt', public.hilfe_join(false) ->> 'reason' = 'terms');
select pg_temp.t('Mitmachen mit Regeln', (public.hilfe_join(true) ->> 'ok')::boolean);
select pg_temp.t('Tafel zeigt Anfrage ohne Telefon und Straße', (select count(*) = 1 and bool_and(not (b ? 'phone') and b ->> 'place' = '71638 Ludwigsburg')
  from public.hilfe_board() b where b ->> 'id' = 'ord-h-1'));
select pg_temp.denied('Ehrenamtliche liest Auftrag vor Übernahme', $q$select * from public.orders where id = 'ord-h-1'$q$);
select pg_temp.t('Übernehmen', (public.hilfe_take('ord-h-1') ->> 'ok')::boolean);
select pg_temp.t('Zweites Übernehmen abgelehnt', public.hilfe_take('ord-h-1') ->> 'reason' = 'taken');
select pg_temp.t('Eigene Hilfe mit Telefon des Kunden', (select b ->> 'phone' = '+491722222222' from public.hilfe_my() b where b ->> 'id' = 'ord-h-1'));
select pg_temp.denied('Ehrenamtliche setzt Preis', $q$update public.orders set agreed_price = 40 where id = 'ord-h-1'$q$);
select pg_temp.t('Erledigt + Zähler', (public.hilfe_done('ord-h-1') ->> 'helps')::int = 1);
select pg_temp.t('Wunsch „bezahlt arbeiten“ gesendet', (public.hilfe_pro_request() ->> 'ok')::boolean);
select pg_temp.t('Wunsch „bezahlt arbeiten“ vermerkt', (public.hilfe_status() ->> 'pro_requested_at') is not null and (public.hilfe_status() ->> 'helps')::int = 1);
select pg_temp.denied('Ehrenamtliche ruft Admin-Liste', 'select public.hilfe_admin_list()');
reset role; reset request.jwt.claim.sub;
-- Niemand übernimmt → Kunde wechselt zu RAZOM (bezahlt)
set role authenticated; set request.jwt.claim.sub = :B;
insert into public.orders (id, client_id, status, is_volunteer, description) values ('ord-h-2', '00000000-0000-0000-0000-00000000000b', 'offen', true, 'Formular');
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000f';
select pg_temp.t('Fremde Anfrage: Umstellen abgelehnt', not (public.hilfe_to_razom('ord-h-2') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('Über RAZOM beauftragen', (public.hilfe_to_razom('ord-h-2') ->> 'ok')::boolean);
select pg_temp.t('Anfrage ist jetzt normale RAZOM-Anfrage', (select not is_volunteer and hilfe_converted_at is not null from public.orders where id = 'ord-h-2'));
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin-Liste: 1 Ehrenamtliche, 1 erledigt, 1 umgestellt', (select (r -> 'volunteers' -> 0 ->> 'helps')::int = 1 and (r ->> 'done')::int = 1 and (r ->> 'converted')::int = 1
  from (select public.hilfe_admin_list() r) x));
select pg_temp.denied('Admin setzt Preis auf Hilfe-Anfrage', $q$update public.orders set agreed_price = 10 where id = 'ord-h-1'$q$);
reset role; reset request.jwt.claim.sub;
update public.platform_settings set hilfe_public = false;

-- ========== 7i. Teil 101: Ein Chat – Inhaber / KI ==========
select pg_temp.t('Feiertage BW (Karfreitag, Fronleichnam, 25.12.; 24.12. nicht)', public.razom_bw_holiday('2027-03-26') and public.razom_bw_holiday('2026-06-04')
  and public.razom_bw_holiday('2026-12-25') and not public.razom_bw_holiday('2026-12-24'));
select pg_temp.t('Zeitplan: Mo 10:00 und 16:59 offen, 08:59 und 17:00 zu (Teil 120)', public.razom_dm_open('2026-12-21 16:59+01') and not public.razom_dm_open('2026-12-21 08:59+01') and not public.razom_dm_open('2026-12-21 17:00+01'));
select pg_temp.t('Zeitplan: Mo 10:00 offen, 18:00 zu, Sa zu, Feiertag zu (Berliner Zeit)', public.razom_dm_open('2026-12-21 10:00+01') and not public.razom_dm_open('2026-12-21 18:00+01')
  and not public.razom_dm_open('2026-12-19 10:00+01') and not public.razom_dm_open('2026-12-25 10:00+01') and public.razom_dm_open('2027-07-05 09:00+02'));
create function pg_temp.dm(n int, p_client text default '00000000-0000-0000-0000-00000000000a') returns jsonb language sql as $$
  select public.razom_dm_client_msg(p_client::uuid, ('10100000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'Hallo ' || n, null, 'uk') $$;
create function pg_temp.mode(m text) returns void language sql as $$ update public.platform_settings set chat_mode = m $$;
insert into public.platform_settings (id) select 1 where not exists (select 1 from public.platform_settings);
select pg_temp.mode('online');
select pg_temp.t('Online: Inhaber ist dran, KI schweigt', (pg_temp.dm(1) ->> 'ai') = 'false');
select pg_temp.t('Gleiche ID nicht doppelt', (pg_temp.dm(1) ->> 'duplicate') = 'true' and (select count(*) = 1 from public.client_chat where client_id = :A));
select pg_temp.t('Fremde ID abgewiesen', pg_temp.dm(1, '00000000-0000-0000-0000-00000000000b') ->> 'reason' = 'id');
select pg_temp.t('Vor Ablauf der Wartezeit keine KI', not exists (select 1 from public.razom_dm_due()));
update public.client_chat_threads set waiting_since = now() - interval '16 minutes' where client_id = :A;
select pg_temp.t('Wartezeit vorbei: KI übernimmt genau einmal', (select count(*) = 1 and max(kind) = 'late' and max(lang) = 'uk' from public.razom_dm_due()) );
select pg_temp.t('… kein zweites Mal', not exists (select 1 from public.razom_dm_due()));
select pg_temp.t('KI bleibt dran, ohne neuen Hinweis', (select (r ->> 'ai')::boolean and r ->> 'notice' is null from (select pg_temp.dm(2) r) x));
select pg_temp.t('Antwort des Inhabers schaltet die KI ab', (public.razom_dm_owner_msg(:A, 'Guten Tag', null) ->> 'ok')::boolean);
select pg_temp.t('… Zustand zurückgesetzt', (select ai_kind is null and waiting_since is null from public.client_chat_threads where client_id = :A));
select pg_temp.mode('offline');
select pg_temp.t('Offline, aber Inhaber hat gerade geschrieben: KI schweigt', (pg_temp.dm(3) ->> 'ai') = 'false');
update public.client_chat_threads set last_owner_at = now() - interval '2 hours' where client_id = :A;
select pg_temp.t('Offline: Hinweis + KI sofort', (select (r ->> 'ai')::boolean and r ->> 'notice' = 'off' from (select pg_temp.dm(4) r) x));
select pg_temp.t('Offline: Hinweis nur einmal', (select (r ->> 'ai')::boolean and r ->> 'notice' is null from (select pg_temp.dm(5) r) x));
select pg_temp.mode('online');
select pg_temp.t('Nächster Arbeitstag: wieder der Inhaber', (pg_temp.dm(6) ->> 'ai') = 'false');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select pg_temp.t('Ungelesene Antwort gezählt, nach dem Öffnen 0', public.razom_dm_unread() = 1 and jsonb_array_length(public.razom_dm_poll() -> 'msgs') = 7);
select pg_temp.t('… 0 nach dem Öffnen', public.razom_dm_unread() = 0);
select pg_temp.denied('Kunde schreibt direkt in die Tabelle', $q$insert into public.client_chat (client_id, role, body) values (auth.uid(), 'owner', 'x')$q$);
select pg_temp.denied('Kunde ruft razom_dm_owner_msg auf', $q$select public.razom_dm_owner_msg(auth.uid(), 'x', null)$q$);
select pg_temp.denied('Kunde ruft razom_dm_client_msg auf', $q$select public.razom_dm_client_msg(auth.uid(), gen_random_uuid(), 'x', null, 'de')$q$);
select pg_temp.denied('Kunde liest Telegram-Zuordnung', 'select * from public.client_chat_refs');
select pg_temp.denied('Kunde ruft alte Datenkopie auf', 'select public.razom_my_data_export_t82()');
select pg_temp.t('Datenkopie enthält den Chat', jsonb_array_length(public.razom_my_data_export() #> '{data,direct_chat}') = 7);
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.t('Anderer Kunde sieht den Chat nicht', pg_temp.cnt('select * from public.client_chat') = 0 and public.razom_dm_poll() -> 'msgs' = '[]'::jsonb);
reset role; reset request.jwt.claim.sub;
set role anon;
select pg_temp.denied('anon liest den Chat', 'select * from public.client_chat');
select pg_temp.denied('anon ruft razom_dm_poll auf', 'select public.razom_dm_poll()');
reset role;
update public.client_chat set created_at = now() - interval '181 days' where id = '10100000-0000-4000-8000-000000000001';
select pg_temp.t('Chat nach 180 Tagen gelöscht', public.razom_dm_cleanup() = 1);
select pg_temp.mode('auto');

-- ========== 7j. Teil 120: Chats in der Administration, dringende Frage ==========
select pg_temp.mode('offline');
update public.client_chat_threads set last_owner_at = now() - interval '2 hours', ai_kind = null, waiting_since = null where client_id = :A;
select pg_temp.t('Dringend: Assistent bleibt still, keine Übernahme nach Wartezeit', (pg_temp.dm(30) ->> 'ai') = 'true' and public.razom_dm_urgent(:A, '10100000-0000-4000-8000-000000000030')
  and (select ai_kind is null and waiting_since is null from public.client_chat_threads where client_id = :A));
select pg_temp.t('Dringend: fremde Nachricht nicht markierbar', not public.razom_dm_urgent('00000000-0000-0000-0000-00000000000b', '10100000-0000-4000-8000-000000000030'));
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Kunde sieht Arbeitszeit und eigene dringende Nachricht', (select (s ->> 'ok')::boolean and not (s ->> 'open')::boolean and s ->> 'hours' = '09:00-17:00' from public.razom_dm_state() s)
  and public.razom_dm_poll() -> 'msgs' @> '[{"id":"10100000-0000-4000-8000-000000000030","urgent":true}]');
select pg_temp.t('Kunde: Chat-Liste der Administration verboten', public.razom_dm_admin_list() ->> 'reason' = 'forbidden' and public.razom_dm_admin_unread() ->> 'reason' = 'forbidden');
select pg_temp.t('Kunde: Chat eines anderen über die Administration verboten', public.razom_dm_admin_thread('00000000-0000-0000-0000-00000000000b') = '{"ok": false, "reason": "forbidden"}');
select pg_temp.denied('Kunde ruft razom_dm_urgent auf', $q$select public.razom_dm_urgent(auth.uid(), gen_random_uuid())$q$);
select pg_temp.denied('Kunde ruft razom_dm_owner_msg (Teil 120) auf', $q$select public.razom_dm_owner_msg(auth.uid(), 'x', null, gen_random_uuid())$q$);
select pg_temp.denied('Kunde ruft razom_dm_owner_open auf', 'select * from public.razom_dm_owner_open(auth.uid())');
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin: eine dringende Nachricht offen', public.razom_dm_admin_unread() @> '{"n":1,"urgent":true}' and public.razom_dm_admin_list() -> 'rows' -> 0 @> '{"client_id":"00000000-0000-0000-0000-00000000000a","unread":1,"urgent":true,"role":"client"}');
select pg_temp.t('Admin öffnet den Chat: Verlauf da', public.razom_dm_admin_thread(:A) -> 'msgs' @> '[{"urgent":true}]');
select pg_temp.t('… danach nichts mehr offen', (public.razom_dm_admin_unread() ->> 'n')::int = 0);
select pg_temp.t('Admin schreibt zuerst: leerer Chat, unbekannter Kunde', public.razom_dm_admin_thread('00000000-0000-0000-0000-00000000000b') @> '{"ok":true,"msgs":[]}' and public.razom_dm_admin_thread(gen_random_uuid()) ->> 'reason' = 'not_found');
reset role; reset request.jwt.claim.sub;
set role anon;
select pg_temp.denied('anon ruft razom_dm_state auf', 'select public.razom_dm_state()');
select pg_temp.denied('anon ruft razom_dm_admin_list auf', 'select public.razom_dm_admin_list()');
reset role;
select pg_temp.t('Antwort des Inhabers: nicht doppelt, meldet Feierabend', (public.razom_dm_owner_msg(:A, 'Bin da', null, '10100000-0000-4000-8000-000000000031') ->> 'open') = 'false'
  and (public.razom_dm_owner_msg(:A, 'Bin da', null, '10100000-0000-4000-8000-000000000031') ->> 'duplicate') = 'true');
select pg_temp.t('… genau einmal gespeichert', (select count(*) = 1 from public.client_chat where body = 'Bin da'));
delete from public.client_chat where id in ('10100000-0000-4000-8000-000000000030', '10100000-0000-4000-8000-000000000031');
select pg_temp.mode('auto');

-- ========== 7k. Teil 106: Neue Anfrage im Chat, Archiv je Anfrage, Beleg passend zur Anfrage ==========
select pg_temp.mode('online');
update public.client_chat_threads set last_owner_at = now() - interval '2 hours', ai_kind = null where client_id = :A;
select pg_temp.t('„Neue Anfrage“: KI übernimmt sofort, auch in der Arbeitszeit', (pg_temp.dm(20) ->> 'ai') = 'false' and public.razom_dm_intake(:A));
select pg_temp.t('… ohne offene Wartezeit', (select ai_kind = 'intake' and waiting_since is null from public.client_chat_threads where client_id = :A));
insert into public.client_chat (client_id, role, body) values (:A, 'ai', 'Wohin und wann?'), (:A, 'notice', 'Hinweis');
set role authenticated; set request.jwt.claim.sub = :A;
insert into public.orders (id, client_id, status, estimate_breakdown, doc_kind) values ('ord-a-106', auth.uid(), 'offen', '{"src":"l67","pending":true,"via":"app_ai","comment":"Türcode 12"}', 'rechnung');
select pg_temp.t('Archiv: Kommentar und Chat ohne Hinweise gesichert', (select comment = 'Türcode 12' and source = 'app_ai' and chat @> '[{"role":"ai","body":"Wohin und wann?"}]' and not chat @> '[{"role":"notice"}]' from public.order_requests where order_id = 'ord-a-106'));
select pg_temp.t('Kunde legt die Belegart nicht selbst fest', (select doc_kind is null from public.orders where id = 'ord-a-106'));
select pg_temp.denied('Kunde ändert das Archiv', $q$update public.order_requests set comment = 'x'$q$);
select pg_temp.denied('Kunde löscht das Archiv', $q$delete from public.order_requests$q$);
select pg_temp.denied('Kunde ruft razom_dm_intake auf', 'select public.razom_dm_intake(auth.uid())');
select pg_temp.t('Kunde darf crm_order_doc_kind nicht', public.crm_order_doc_kind('ord-a-106', 'rechnung') ->> 'reason' = 'admin');
select pg_temp.t('Datenkopie enthält das Archiv', public.razom_my_data_export() #> '{data,order_requests}' @> '[{"order_id":"ord-a-106"}]');
set request.jwt.claim.sub = :B;
select pg_temp.t('Anderer Kunde sieht das Archiv nicht', pg_temp.cnt('select * from public.order_requests where order_id like ''ord-a-%''') = 0);
set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher sieht das Archiv nicht', pg_temp.cnt('select * from public.order_requests') = 0);
reset role; reset request.jwt.claim.sub;
set role anon; select pg_temp.denied('anon liest das Archiv', 'select * from public.order_requests'); reset role;
insert into public.orders (id, client_id, status, estimate_breakdown) values ('ord-a-107', :A, 'offen', '{"via":"app_ai"}');
select pg_temp.t('… ohne den Chat der ersten', (select chat = '[]'::jsonb from public.order_requests where order_id = 'ord-a-107'));
select pg_temp.t('Normale Nachricht geht wieder an den Inhaber', (pg_temp.dm(21) ->> 'ai') = 'false');
select pg_temp.t('… KI ist wieder still', (select ai_kind is null from public.client_chat_threads where client_id = :A));
select public.razom_dm_owner_msg(:A, 'Ich bin da', null) is not null as owner;
select pg_temp.t('Inhaber schreibt gerade: KI mischt sich nicht ein', (pg_temp.dm(22) ->> 'ai') = 'false' and not public.razom_dm_intake(:A));
-- Belegart: Admin → Haken „Rechnung nötig“ → Quittung
update public.clients set needs_invoice = false where profile_id = :A;
select pg_temp.t('Ohne Angaben: Quittung', public.razom_order_doc_kind('ord-a-106') = 'quittung');
update public.clients set needs_invoice = true where profile_id = :A;
select pg_temp.t('Haken „Rechnung nötig“: Rechnung', public.razom_order_doc_kind('ord-a-106') = 'rechnung');
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin legt Quittung fest', public.crm_order_doc_kind('ord-a-106', 'quittung') ->> 'kind' = 'quittung');
select pg_temp.t('Admin: unbekannte Art abgelehnt', public.crm_order_doc_kind('ord-a-106', 'x') ->> 'reason' = 'invalid');
-- Teil 114: Zahlungsvermerk nur durch den Admin
select pg_temp.t('Teil 114: Admin vermerkt „nicht bezahlt“', public.crm_order_pay_mark('ord-a-106', 'offen') ->> 'mark' = 'offen');
select pg_temp.t('Teil 114: unbekannter Vermerk abgelehnt', public.crm_order_pay_mark('ord-a-106', 'x') ->> 'reason' = 'invalid');
set request.jwt.claim.sub = :A;
select pg_temp.t('Kunde bekommt die Art der Anfrage, nicht die gewünschte', public.my_doc_request('rechnung', 'ord-a-106', '', '') ->> 'kind' = 'quittung');
select pg_temp.t('Teil 114: Kunde darf crm_order_pay_mark nicht', public.crm_order_pay_mark('ord-a-106', 'bezahlt') ->> 'reason' = 'admin');
update public.orders set pay_mark = 'bezahlt' where id = 'ord-a-106';
select pg_temp.t('Teil 114: Kunde ändert den Vermerk nicht selbst', (select pay_mark = 'offen' from public.orders where id = 'ord-a-106'));
reset role; reset request.jwt.claim.sub;
update public.order_requests set created_at = (date_trunc('year', now()) - interval '3 years' + interval '2 days') where order_id = 'ord-a-106';
select pg_temp.t('Archiv bis Ende des dritten Folgejahres vorhanden', public.razom_t106_cleanup() = 0);
update public.order_requests set created_at = (date_trunc('year', now()) - interval '3 years' - interval '2 days') where order_id = 'ord-a-106';
select pg_temp.t('… danach gelöscht, die Anfrage bleibt', public.razom_t106_cleanup() = 1 and exists (select 1 from public.orders where id = 'ord-a-106'));
select pg_temp.mode('auto');

-- ========== 8. DSGVO: Export und Löschung ==========
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Export: eigene Aufträge und Nachrichten', (select (r ->> 'ok')::boolean and (r -> 'summary' -> 'counts' ->> 'orders')::int >= 3
  and (r -> 'summary' -> 'counts' ->> 'messages')::int >= 1 and r -> 'data' -> 'client_card' ? 'full_name' and not (r -> 'data' -> 'client_card' ? 'admin_note')
  from (select public.razom_my_data_export() r) x));
select pg_temp.t('Löschung ohne Bestätigung verweigert', public.razom_my_account_erase('ja') ->> 'reason' = 'confirm');
reset role; reset request.jwt.claim.sub;
-- Rechnung an A (muss nach § 147 AO unverändert erhalten bleiben)
insert into public.invoices (issuer_id, client_ref, kind, type_code, number, issue_date, seller, buyer, buyer_id, vat_category, vat_rate,
  net_total, vat_total, gross_total, content_sha256, chain_sha256, chain_pos, retain_until, created_by, source)
values ('00000000-0000-0000-0000-0000000000ad', 'A', 'invoice', '380', 'RZ-TEST-1', current_date, '{}', '{"name":"Anna Opfer"}',
  '00000000-0000-0000-0000-00000000000a', 'E', 0, 80, 0, 80, 'x', 'x', 1, current_date + 3650, '00000000-0000-0000-0000-0000000000ad', 'legacy_import');
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Löschung mit „LÖSCHEN“', (public.razom_my_account_erase('LÖSCHEN') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Kundenkarte anonymisiert', (select count(*) = 1 and bool_and(full_name = 'Gelöscht' and coalesce(phone, '') = '' and coalesce(street, '') = ''
  and birth_date is null and not gdpr_consent and is_blocked and not needs_invoice and billing_street = '' and billing_zip = '') from public.clients where erased_at is not null));
select pg_temp.t('Aufträge ohne Name/Adresse, Beträge bleiben', (select bool_and(client_name is null and address is null and event_address is null) and max(gross_amount) = 80
  from public.orders where client_id = '00000000-0000-0000-0000-00000000000a'));
select pg_temp.t('offene Aufträge storniert, bezahlte bleiben', (select status from public.orders where id = 'ord-a-5') = 'storniert'
  and (select payment_status from public.orders where id = 'ord-a-1') = 'escrow_held');
select pg_temp.t('Bewertung: Kommentar bei Kontolöschung geleert, Sterne bleiben', (select comment = '' and rating = 4 from public.order_feedback where order_id = 'ord-a-95'));
select pg_temp.t('Nachrichten geleert', not exists (select 1 from public.messages where content like '%Diagnose%'));
select pg_temp.t('Telegram-Verknüpfung entfernt', not exists (select 1 from public.telegram_links where user_id = '00000000-0000-0000-0000-00000000000a'));
select pg_temp.t('Rechnung bleibt unverändert (§ 147 AO)', (select buyer ->> 'name' from public.invoices where number = 'RZ-TEST-1') = 'Anna Opfer');
select pg_temp.t('Konto gesperrt, Profil anonymisiert bleibt als Bezug der Aufträge', not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-00000000000a' and (full_name <> 'Gelöscht' or email is not null)));
select pg_temp.t('Anmeldung unmöglich (keine Telegram-Verknüpfung, E-Mail entfernt, gesperrt)', (select email is null and banned_until > now() + interval '100 years' and isfinite(banned_until) from auth.users where id = '00000000-0000-0000-0000-00000000000a'));
set role authenticated; set request.jwt.claim.sub = :N;
select pg_temp.t('Kunde ohne Aufträge: Löschung', (public.razom_my_account_erase('УДАЛИТЬ') ->> 'account_deleted')::boolean);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Kunde ohne Aufträge: Konto und Profil vollständig gelöscht', not exists (select 1 from auth.users where id = :N) and not exists (select 1 from public.profiles where id = :N));
select pg_temp.t('Löschung protokolliert (nur pseudonyme ID)', exists (select 1 from public.security_audit_logs where kind = 'gdpr_erase'
  and target_id = '00000000-0000-0000-0000-00000000000a' and position('Anna' in details::text) = 0));
select pg_temp.t('Konto-Löschung entfernt den Chat', not exists (select 1 from public.client_chat where client_id = :A) and not exists (select 1 from public.client_chat_threads where client_id = :A));
select pg_temp.t('Admin-Konto kann nicht selbst gelöscht werden', public.razom_erase_profile('00000000-0000-0000-0000-0000000000ad', 'x') ->> 'reason' = 'admin_profile');

-- ========== 8b. Teil 99: Anfrage auf der Website ohne Registrierung ==========
set role anon;
select pg_temp.denied('anon ruft razom_web_request direkt auf', $q$select public.razom_web_request('{}'::jsonb, '')$q$);
reset role;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.denied('Kunde ruft razom_web_request direkt auf', $q$select public.razom_web_request('{}'::jsonb, '')$q$);
reset role; reset request.jwt.claim.sub;
create function pg_temp.web(p_id text, p_phone text, p_ip text, p_more jsonb default '{}') returns jsonb language sql as $$
  select public.razom_web_request(jsonb_build_object('id', p_id, 'name', 'Web Test', 'phone', p_phone, 'language', 'Ukrainisch',
    'description', 'Begleitung zum Amt ' || p_id, 'consent', true, 'consent_version', 't') || p_more, p_ip) $$;
set role service_role;
select pg_temp.t('Web-Anfrage gespeichert', (pg_temp.web('99000000-0000-4000-8000-000000000001', '+491510000001', 'ip1') ->> 'ok')::boolean);
select pg_temp.t('Web-Anfrage: offen, ohne Konto, ohne Preis, Einwilligung mit Zeitpunkt', (select status = 'offen' and client_id is null and agreed_price is null
  and web_request and web_consent_at is not null and contact_phone = '+491510000001' from public.orders where id::text = '99000000-0000-4000-8000-000000000001'));
select pg_temp.t('Web-Anfrage: gleiche ID = kein zweiter Auftrag', (pg_temp.web('99000000-0000-4000-8000-000000000001', '+491510000001', 'ip1') ->> 'duplicate')::boolean);
select pg_temp.t('Web-Anfrage ohne Einwilligung abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000000002', '+491510000002', 'ip2', '{"consent": false}') ->> 'reason' = 'consent');
select pg_temp.t('Web-Anfrage mit falscher Telefonnummer abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000000002', '0151', 'ip2') ->> 'reason' = 'phone');
select pg_temp.t('Web-Anfrage mit altem Datum abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000000002', '+491510000002', 'ip2', '{"date": "2020-01-01"}') ->> 'reason' = 'date');
-- Teil 130: Formular der Website (E-Mail statt Nummer, Format, Ort, Stelle)
select pg_temp.t('Website: Anfrage mit E-Mail, Video und Stelle gespeichert', (pg_temp.web('99000000-0000-4000-8000-000000000131', '', 'ip130a',
  '{"email": "Olena@Example.org", "format": "video", "place": "Jobcenter", "language": "Andere Sprache"}') ->> 'ok')::boolean);
select pg_temp.t('Website: E-Mail, Video und Stelle in den richtigen Spalten', (select client_email = 'olena@example.org' and contact_phone is null and event_address = 'Remote / Video' and service_type = 'oral_video'
       and estimate_breakdown ->> 'place' = 'Jobcenter' from public.orders where id::text = '99000000-0000-4000-8000-000000000131'));
select pg_temp.t('Website: persönlich mit Ort', (pg_temp.web('99000000-0000-4000-8000-000000000132', '+491510000132', 'ip130b', '{"city": "Stuttgart"}') ->> 'ok')::boolean);
select pg_temp.t('Website: Ort in der Anschrift', (select event_address = 'Nach Absprache (persönlich), Stuttgart' from public.orders where id::text = '99000000-0000-4000-8000-000000000132'));
select pg_temp.t('Website: ungültige E-Mail abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000000133', '', 'ip130c', '{"email": "olena@"}') ->> 'reason' = 'email');
select pg_temp.t('Website: ohne Nummer und E-Mail abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000000133', '', 'ip130c') ->> 'reason' = 'phone');
select pg_temp.t('Website: unbekanntes Format und Link als Stelle abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000000133', '+491510000133', 'ip130c', '{"format": "x"}') ->> 'reason' = 'format'
  and pg_temp.web('99000000-0000-4000-8000-000000000133', '+491510000133', 'ip130c', '{"place": "https://spam.example"}') ->> 'reason' = 'junk');
do $$ begin for i in 1..2 loop perform pg_temp.web('99000000-0000-4000-8000-00000000014' || i, '', 'ip130d' || i, '{"email": "olena@example.org"}'); end loop; end $$;
select pg_temp.t('Website: 4. Anfrage derselben E-Mail am Tag blockiert', pg_temp.web('99000000-0000-4000-8000-000000000149', '', 'ip130e', '{"email": "OLENA@example.org"}') ->> 'scope' = 'phone');
-- Teil 131: andere Sprache im Klartext, „noch kein Termin“
select pg_temp.t('Web-Anfrage: andere Sprache mit Ziffern/Link abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000131131', '+491510000131', 'ip131', '{"language": "Andere Sprache", "language_other": "t.me/x1"}') ->> 'reason' = 'language_other');
select pg_temp.t('Web-Anfrage: andere Sprache gespeichert', (pg_temp.web('99000000-0000-4000-8000-000000131131', '+491510000131', 'ip131', '{"language": "Andere Sprache", "language_other": " Польский ", "no_appointment": true}') ->> 'ok')::boolean);
select pg_temp.t('… Sprache im Klartext, Kennzeichen „noch kein Termin“', (select language = 'Польский' and (estimate_breakdown ->> 'no_termin')::boolean and order_date is null from public.orders where id::text = '99000000-0000-4000-8000-000000131131'));
-- Teil 133: Anschrift, Uhrzeit, Rückweg; „Принять“ und Aushang
select pg_temp.t('Teil 133: Anfrage mit Anschrift, Uhrzeit und Telegram gespeichert', (pg_temp.web('99000000-0000-4000-8000-000000133001', '+491510001331', 'ip133a',
  jsonb_build_object('street', 'Musterweg 5', 'zip', '71638', 'city', 'Ludwigsburg', 'date', current_date + 5, 'time', '10:30', 'contact_via', 'telegram', 'contact_telegram', '@olena_test')) ->> 'ok')::boolean);
select pg_temp.t('Teil 133: Werte in den richtigen Spalten', (select event_address = 'Musterweg 5, 71638 Ludwigsburg' and event_time::text like '10:30%' and contact_via = 'telegram' and contact_telegram = 'olena_test'
  from public.orders where id::text = '99000000-0000-4000-8000-000000133001'));
select pg_temp.t('Teil 133: Telefon oder Video', (pg_temp.web('99000000-0000-4000-8000-000000133002', '+491510001332', 'ip133a', '{"format": "remote", "street": "Musterweg 5", "city": "Ulm"}') ->> 'ok')::boolean);
select pg_temp.t('Teil 133: Telefon oder Video ohne Anschrift', (select event_address = 'Remote / Telefon oder Video' and service_type = 'oral_phone' from public.orders where id::text = '99000000-0000-4000-8000-000000133002'));
select pg_temp.t('Teil 133: falsche Uhrzeit, Rückweg, Telegram-Name und Link als Straße abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000133003', '+491510001333', 'ip133b', '{"time": "25:00"}') ->> 'reason' = 'time'
  and pg_temp.web('99000000-0000-4000-8000-000000133003', '+491510001333', 'ip133b', '{"contact_via": "x"}') ->> 'reason' = 'contact_via'
  and pg_temp.web('99000000-0000-4000-8000-000000133003', '+491510001333', 'ip133b', '{"contact_via": "telegram", "contact_telegram": "a b<c"}') ->> 'reason' = 'telegram'
  and pg_temp.web('99000000-0000-4000-8000-000000133003', '+491510001333', 'ip133b', '{"street": "https://spam.example 1", "city": "Ulm"}') ->> 'reason' = 'street');
insert into public.order_handovers (order_id, auto, group_chat, group_msg_id) values ('99000000-0000-4000-8000-000000133001', true, '-1', 7);
select pg_temp.t('Teil 133: Annehmen nur mit Admin-Profil', public.razom_web_take('99000000-0000-4000-8000-000000133001', '00000000-0000-0000-0000-00000000000b') ->> 'reason' = 'admin');
select pg_temp.t('Teil 133: Annehmen bestätigt und zieht den Aushang zurück', (select (r ->> 'ok')::boolean and r -> 'group' ->> 'msg' = '7' from public.razom_web_take('99000000-0000-4000-8000-000000133001', '00000000-0000-0000-0000-0000000000ad') r)
  );
select pg_temp.t('Teil 133: Auftrag bestätigt, kein offener Aushang', (select status = 'angenommen' and translator_id is not null from public.orders where id::text = '99000000-0000-4000-8000-000000133001')
  and not exists (select 1 from public.order_handovers where order_id = '99000000-0000-4000-8000-000000133001'));
insert into public.order_handovers (order_id, status, taker_name) values ('99000000-0000-4000-8000-000000133002', 'freigegeben', 'Iryna');
-- Teil 135: Annahme zieht offene Links zurück; danach kann der Auftrag neu weitergegeben werden
insert into public.order_handovers (order_id) values ('99000000-0000-4000-8000-000000133002');
update public.orders set status = 'angenommen' where id::text = '99000000-0000-4000-8000-000000133002';
select pg_temp.t('Teil 135: Annahme löscht offenen Link, übernommene Weitergabe bleibt', (select array_agg(status) = array['freigegeben'] from public.order_handovers where order_id = '99000000-0000-4000-8000-000000133002'));
insert into public.order_handovers (order_id) values ('99000000-0000-4000-8000-000000133002');
update public.orders set status = 'angenommen' where id::text = '99000000-0000-4000-8000-000000133002';
select pg_temp.t('Teil 135: Weitergabe nach der Annahme bleibt gültig', (select count(*) = 2 from public.order_handovers where order_id = '99000000-0000-4000-8000-000000133002'));
delete from public.order_handovers where order_id = '99000000-0000-4000-8000-000000133002' and status = 'offen';
update public.orders set status = 'offen' where id::text = '99000000-0000-4000-8000-000000133002';
select pg_temp.t('Teil 133: vom Kollegen übernommen → nicht mehr annehmbar', public.razom_web_take('99000000-0000-4000-8000-000000133002', '00000000-0000-0000-0000-0000000000ad') ->> 'name' = 'Iryna');
reset role;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.denied('Kunde ruft razom_web_take direkt auf', $q$select public.razom_web_take('x', '00000000-0000-0000-0000-0000000000ad')$q$);
reset role; reset request.jwt.claim.sub;
set role service_role;
do $$ begin for i in 1..3 loop perform pg_temp.web('99000000-0000-4000-8000-0000000001' || lpad(i::text, 2, '0'), '+491510000003', 'ip-t' || i); end loop; end $$;
select pg_temp.t('4. Web-Anfrage derselben Telefonnummer am Tag blockiert', pg_temp.web('99000000-0000-4000-8000-000000000104', '+491510000003', 'ip-t4') ->> 'scope' = 'phone');
do $$ begin for i in 1..5 loop perform pg_temp.web('99000000-0000-4000-8000-0000000002' || lpad(i::text, 2, '0'), '+49151000001' || i, 'ip-x'); end loop; end $$;
select pg_temp.t('6. Web-Anfrage derselben IP pro Stunde blockiert', pg_temp.web('99000000-0000-4000-8000-000000000206', '+491510000019', 'ip-x') ->> 'scope' = 'ip');
reset role;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.t('Andere Kunden sehen Web-Anfragen nicht', pg_temp.cnt('select * from public.orders where web_request') = 0);
reset role; reset request.jwt.claim.sub;
update public.orders set created_at = now() - interval '181 days' where id::text = '99000000-0000-4000-8000-000000000001';
select pg_temp.t('Web-Anfrage ohne Auftrag nach 180 Tagen gelöscht', public.razom_web_request_cleanup() = 1);

select pg_temp.t('Konto-Löschung: Archiv und Kommentar entfernt', not exists (select 1 from public.order_requests where client_id = :A) and not exists (select 1 from public.orders where id like 'ord-a-%' and estimate_breakdown ? 'comment'));

-- ========== 9. Aufbewahrung und Selbsttest ==========
insert into public.rate_limits (k, win, n) values ('alt', now() - interval '3 days', 1);
select pg_temp.t('Aufbewahrung löscht alte Zähler', (public.razom_retention_run() -> 'deleted' ->> 'rate_limits')::int >= 1);
select pg_temp.t('Selbsttest: keine Tabelle ohne RLS, kein anon-Schreibrecht, keine offenen Politiken',
  (select (r ->> 'ok')::boolean from (select public.razom_security_selfcheck() r) x));
select pg_temp.t('Teil 110: Firmenname „Razom“ in Einstellungen und Datenkopie',
  not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and prosrc like '%Razom Hilfe, Inh.%')
  and exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and prosrc like '%Razom, Inh. Mykola%')
  and (select legal_name from public.platform_settings limit 1) = 'Razom, Inh. Mykola Fedorinskyi');
-- ========== 10. Teil 111: Spamschutz ==========
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000111', 's@x.de');
insert into public.profiles (id, email, full_name, phone, role, gdpr_consent) values ('00000000-0000-0000-0000-000000000111', 's@x.de', 'Spam Tester', '+491701110111', 'client', true);
\set S '''00000000-0000-0000-0000-000000000111'''
select pg_temp.t('Ehrenamt pausiert', not (select hilfe_public from public.platform_settings limit 1));
select pg_temp.t('Müll erkannt', public.razom_junk('аааааааааааааааа') and public.razom_junk('хахахахахахахахаха') and public.razom_junk('http://a.b http://c.d www.e.f')
  and public.razom_junk('kaufen Sie jetzt https://x.y', true) and public.razom_junk('1234567890', true) and public.razom_junk('ааааааааа ааа', true));
select pg_temp.t('Echte Texte bleiben', not public.razom_junk('Кардиолог, Aspergerstraße 48, 71634 Ludwigsburg · 27.12. 10:00', true) and not public.razom_junk('Да') and not public.razom_junk('')
  and not public.razom_junk('----------------------') and not public.razom_junk('https://maps.app.goo.gl/abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz') and not public.razom_junk('Jobcenter', true));
set role authenticated; set request.jwt.claim.sub = :S;
insert into public.orders (id, client_id, status, description, order_date) values ('ord-s-1', auth.uid(), 'offen', 'Jobcenter Termin', '2027-03-01');
select pg_temp.denied('Doppelte Anfrage', $q$insert into public.orders (id, client_id, status, description, order_date) values ('ord-s-2', auth.uid(), 'offen', ' jobcenter termin', '2027-03-01')$q$);
insert into public.orders (id, client_id, status, description, order_date) values ('ord-s-3', auth.uid(), 'offen', 'Jobcenter Termin', '2027-03-02');
select pg_temp.denied('Müll-Anfrage', $q$insert into public.orders (id, client_id, status, description) values ('ord-s-4', auth.uid(), 'offen', 'ффффффффффффффффф')$q$);
select pg_temp.denied('Kunde ruft razom_dm_guard auf', $q$select public.razom_dm_guard(auth.uid(), 'x')$q$);
select pg_temp.t('Kunde kann niemanden sperren', public.razom_spam_block(null, '00000000-0000-0000-0000-00000000000a', null, true) ->> 'reason' = 'admin');
select pg_temp.t('Kunde sieht Sperrliste nicht', pg_temp.cnt('select * from public.spam_blocks') = 0);
reset role; reset request.jwt.claim.sub;
insert into public.orders (id, client_id, status, description, order_date) select 'ord-s-o' || i, :S, 'offen', 'Termin ' || i, '2027-04-01' from generate_series(1, 6) i;
delete from public.rate_limits;
set role authenticated; set request.jwt.claim.sub = :S;
select pg_temp.denied('9. offene Anfrage', $q$insert into public.orders (id, client_id, status, description) values ('ord-s-5', auth.uid(), 'offen', 'Noch ein Termin')$q$);
reset role; reset request.jwt.claim.sub;
insert into public.client_chat (client_id, role, body) select :S, 'client', 'Wann kommen Sie endlich?' from generate_series(1, 2);
set role service_role;
select pg_temp.t('Chat: Wiederholung, Müll, normal', public.razom_dm_guard(:S, 'wann kommen Sie endlich? ') = 'repeat' and public.razom_dm_guard(:S, 'ыыыыыыыыыыыыыыыы') = 'junk' and public.razom_dm_guard(:S, 'Danke') is null);
select pg_temp.t('Nachsehen ändert nichts', (select (r ->> 'ok')::boolean and not (r ->> 'blocked')::boolean from (select public.razom_spam_block('ord-s-1') r) x));
select pg_temp.t('Sperren per Anfrage storniert offene Anfragen', (select (r ->> 'blocked')::boolean and (r ->> 'cancelled')::int = 8 from (select public.razom_spam_block('ord-s-1', null, null, true) r) x));
select pg_temp.t('Chat gesperrt', public.razom_dm_guard(:S, 'Danke') = 'blocked');
select pg_temp.t('Gesperrte Nummer auch auf der Website', pg_temp.web('99000000-0000-4000-8000-000000000301', '+491701110111', 'ip-s') ->> 'scope' = 'blocked');
reset role;
set role authenticated; set request.jwt.claim.sub = :S;
select pg_temp.denied('Gesperrter Kunde sendet Anfrage', $q$insert into public.orders (id, client_id, status, description) values ('ord-s-6', auth.uid(), 'offen', 'Hallo')$q$);
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin gibt frei', not (public.razom_spam_block(null, :S, null, false) ->> 'blocked')::boolean);
select pg_temp.t('Admin-Konto nicht sperrbar', public.razom_spam_block(null, :ADM, null, true) ->> 'reason' = 'admin_profile');
reset role; reset request.jwt.claim.sub;
set role service_role;
select pg_temp.t('Website: Müll und Link abgelehnt', pg_temp.web('99000000-0000-4000-8000-000000000302', '+491701110112', 'ip-s', '{"description": "Casino https://x.example"}') ->> 'reason' = 'junk');
select pg_temp.t('Website: Anfrage ohne Kundenkarte', (pg_temp.web('99000000-0000-4000-8000-000000000303', '+491701110113', 'ip-s', '{"description": "Begleitung zur Schule"}') ->> 'ok')::boolean);
select pg_temp.t('Website: gleicher Text = kein zweiter Auftrag', (pg_temp.web('99000000-0000-4000-8000-000000000304', '+491701110113', 'ip-s', '{"description": "Begleitung zur Schule"}') ->> 'duplicate')::boolean);
select pg_temp.t('Nummer sperren', (public.razom_spam_block('99000000-0000-4000-8000-000000000303', null, null, true) ->> 'cancelled')::int = 1
  and pg_temp.web('99000000-0000-4000-8000-000000000305', '+491701110113', 'ip-s') ->> 'scope' = 'blocked');
reset role;
insert into public.clients (full_name, phone) values ('Neu mit alter Nummer', '0170 1110113');
select pg_temp.t('Neue Kundenkarte mit gesperrter Nummer ist gesperrt', (select is_blocked from public.clients where phone_norm = '+491701110113'));
select pg_temp.t('Freigabe per Nummer', not (public.razom_spam_block(null, null, '+491701110113', false) ->> 'blocked')::boolean);
select pg_temp.t('… hebt Nummer und Kundenkarte auf', not exists (select 1 from public.spam_blocks) and not (select is_blocked from public.clients where phone_norm = '+491701110113'));

-- ========== 11. Teil 112: abgelaufene Anfragen ==========
insert into public.orders (id, client_id, status, order_date, description, service_type, payment_status) select x.id, :S, x.st, ((now() at time zone 'Europe/Berlin')::date - x.d), x.t, x.sv, x.pay from (values
  ('ord-x-1', 'offen', 1, 'Termin', 'oral_onsite', null), ('ord-x-2', 'offen', 0, 'Heute', 'oral_onsite', null), ('ord-x-3', 'offen', 1, 'Amt · so bald wie möglich', 'oral_onsite', null),
  ('ord-x-4', 'offen', 8, 'Amt · как можно скорее', 'oral_onsite', null), ('ord-x-5', 'angenommen', 9, 'Bestätigt', 'oral_onsite', null), ('ord-x-6', 'offen', 9, 'Bezahlt', 'oral_onsite', 'invoice_paid'),
  ('ord-x-7', 'offen', 2, 'Urkunde', 'written_doc', null)) x(id, st, d, t, sv, pay);
insert into public.orders (id, client_id, status, order_date, cancel_reason) values ('ord-x-8', :S, 'storniert', '2026-01-01', 'Termin entfällt');
select public.razom_orders_expire();
select pg_temp.t('Abgelaufen: nur nicht übernommene; asap und schriftlich mit Frist; bestätigt, bezahlt, abgesagt bleiben',
  (select string_agg(id::text, ',' order by id::text) = 'ord-x-1,ord-x-4' from public.orders where id::text like 'ord-x-%' and cancel_reason = 'Termin verstrichen, nicht übernommen' and status = 'storniert'));
set role authenticated; set request.jwt.claim.sub = :S;
select pg_temp.denied('Kunde ruft razom_orders_expire auf', 'select public.razom_orders_expire()');
reset role; reset request.jwt.claim.sub;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin: doch stattgefunden → abgeschlossen; vom Kunden abgesagt nicht', (public.crm_order_done('ord-x-1') ->> 'ok')::boolean and public.crm_order_done('ord-x-8') ->> 'reason' = 'state');
reset role; reset request.jwt.claim.sub;

-- ========== 12. Teil 115: Kundenkonto ==========
\set K '\'00000000-0000-0000-0000-0000000000e5\''
insert into auth.users (id, email, phone) values (:K, 'k115@x.de', '+491700000115');
insert into public.profiles (id, email, full_name, role, phone, gdpr_consent) values (:K, 'k115@x.de', 'Konto Kunde', 'client', '+491700000115', true);
select id as kc from public.clients where profile_id = :K \gset
create function pg_temp.saldo() returns text language sql as $$ select round(sum(delta_balance), 2) || '/' || round(sum(delta_coupon), 2) from public.client_balance_log where profile_id = '00000000-0000-0000-0000-0000000000e5' $$;
create function pg_temp.wert() returns numeric language sql as $$ select coalesce(sum(public.razom_coupon_value(k)), 0) from public.client_coupons k join public.clients c on c.id = k.client_id where c.profile_id = '00000000-0000-0000-0000-0000000000e5' $$;
insert into public.orders (id, client_id, status, description, order_date) values ('ord-k-1', :K, 'angenommen', 'Konto eins', '2027-05-01'), ('ord-k-2', :K, 'offen', 'Konto zwei', '2027-05-02');
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Geschenk 20 € und Überzahlung 10 €', (public.crm_gift_coupon(:'kc', 20) ->> 'ok')::boolean and (public.crm_adjust_balance(:'kc', 10, 'x') ->> 'ok')::boolean);
select pg_temp.t('Höchstbetrag ansehen bucht nichts', (select (r ->> 'max')::numeric = 25 and (r ->> 'gift_max')::numeric = 20 from (select public.crm_order_credit('ord-k-1', 25, 0, true) r) x));
select pg_temp.t('Teilbetrag 15 € vom Geschenk', (select (r ->> 'gift')::numeric = 15 and (r ->> 'own')::numeric = 0 from (select public.crm_order_credit('ord-k-1', 25, 15) r) x));
reset role;
select pg_temp.t('Rest 5 €, Verlauf stimmt', pg_temp.wert() = 5 and pg_temp.saldo() = '10.00/5.00');
set role authenticated;
select pg_temp.t('Gleicher Betrag noch einmal: keine neue Buchung; mehr: nur der Unterschied', (public.crm_order_credit('ord-k-1', 25, 15) ->> 'ok')::boolean and (select (r ->> 'gift')::numeric = 20 and (r ->> 'own')::numeric = 5 from (select public.crm_order_credit('ord-k-1', 25, 25) r) x));
select pg_temp.t('Mehr als der Preis wird abgelehnt', public.crm_order_credit('ord-k-1', 25, 26) ->> 'reason' = 'limit');
reset role;
select pg_temp.t('Konto 5/0, fünf Buchungen', pg_temp.wert() = 0 and pg_temp.saldo() = '5.00/0.00' and (select count(*) from public.client_balance_log where profile_id = :K) = 5);
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde kann nicht selbst abbuchen', public.crm_order_credit('ord-k-2', 25, 5) ->> 'reason' = 'admin');
update public.orders set credit_parts = '[{"c": "00000000-0000-0000-0000-000000000000", "eur": 500}]', credit_applied_eur = 500 where id = 'ord-k-2';
select pg_temp.t('Kunde sieht eigenen Verlauf und Restwert', pg_temp.cnt('select * from public.client_balance_log') = 5 and public.my_client() -> 'coupons' -> 0 ? 'rest_eur');
select pg_temp.denied('Kunde schreibt keine Buchung', $q$insert into public.client_balance_log (profile_id, delta_balance, kind) values (auth.uid(), 100, 'admin')$q$);
select pg_temp.denied('Kunde ruft Verfall nicht auf', 'select public.razom_coupons_expire()');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Kunde kann Abzug am Auftrag nicht setzen', (select credit_applied_eur = 0 and credit_parts = '[]' from public.orders where id = 'ord-k-2'));
update public.orders set status = 'storniert' where id = 'ord-k-1';
select pg_temp.t('Storno: alles zurück', pg_temp.wert() = 20 and pg_temp.saldo() = '10.00/20.00' and (select credit_applied_eur = 0 and credit_parts = '[]' from public.orders where id = 'ord-k-1'));
update public.platform_settings set credit_max_percent = 50, min_total_eur = 20;
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Grenze 50 %: Geschenk 15 von 30 €, eigenes Geld unbegrenzt', (select (r ->> 'gift_max')::numeric = 15 and (r ->> 'own_max')::numeric = 10 from (select public.crm_order_credit('ord-k-2', 30, 0, true) r) x));
select pg_temp.t('Anderer Gutschein unter 25 € und Mindestbetrag', (public.crm_issue_coupon(:'kc', 'Aktion', 10, 0, null, null, null) ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
update public.platform_settings set credit_max_percent = 100;
update public.client_coupons set expires_at = (now() at time zone 'Europe/Berlin')::date - 1 where client_id = :'kc' and kind = 'gift';
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Nur „Aktion“: 24 € → 0, 28 € → 8 €', (public.crm_order_credit('ord-k-2', 24, 0, true) ->> 'gift_max')::numeric = 0 and (public.crm_order_credit('ord-k-2', 28, 0, true) ->> 'gift_max')::numeric = 8);
reset role; reset request.jwt.claim.sub;
select public.razom_coupons_expire(); select public.razom_coupons_expire();
select pg_temp.t('Verfall einmal gebucht', pg_temp.wert() = 10 and pg_temp.saldo() = '10.00/10.00' and (select count(*) from public.client_balance_log where profile_id = :K and kind = 'coupon_expired') = 1);

-- ========== 13. Teil 119: Anschrift ab 250 € Pflicht ==========
\set N '\'00000000-0000-0000-0000-0000000000e9\''
insert into auth.users (id, email, phone) values (:N, 'n119@x.de', '+491700000119');
insert into public.profiles (id, email, full_name, role, phone, gdpr_consent) values (:N, 'n119@x.de', 'Nora Neu', 'client', '+491700000119', true);
select id as nc from public.clients where profile_id = :N \gset
insert into public.orders (id, client_id, status, description, order_date, estimate_breakdown) values
  ('ord-n-1', :N, 'angenommen', 'Groß', '2027-05-01', '{"src":"l67","total":250}'), ('ord-n-2', :N, 'angenommen', 'Klein', '2027-05-02', '{"src":"l67","total":249.99}'),
  ('ord-n-3', :N, 'offen', 'Ohne Preis', '2027-05-03', '{"src":"l67","total":900,"pending":true}');
select pg_temp.t('Betrag: Endbetrag des Admins zählt, ohne Preis nicht, eigenes Guthaben gehört dazu', public.razom_t87_amount('{"estimate_breakdown":{"src":"l67","total":240,"credit":{"own":10,"gift":50}}}') = 250
  and public.razom_t87_amount('{"estimate_breakdown":{"src":"l67","total":900,"pending":true}}') is null and public.razom_t87_amount('{"price":80,"estimate_breakdown":{"src":"l67","total":900}}') = 80);
select pg_temp.t('Bot fragt genau einmal je Kunde, für die große Anfrage', (select count(*) = 1 and min(order_id) = 'ord-n-1' from public.razom_addr_due() where client_id = :'nc'));
select public.razom_addr_mark(:'nc', 'ord-n-1', true);
select pg_temp.t('direkt danach keine zweite Nachfrage', not exists (select 1 from public.razom_addr_due() where client_id = :'nc'));
update public.client_address_requests set last_at = now() - interval '4 days' where client_id = :'nc';
select pg_temp.t('nach 3 Tagen wieder fällig', exists (select 1 from public.razom_addr_due() where client_id = :'nc'));
select public.razom_addr_mark(:'nc', 'ord-n-1', true); select public.razom_addr_mark(:'nc', 'ord-n-1', true);
update public.client_address_requests set last_at = now() - interval '60 days' where client_id = :'nc';
select pg_temp.t('höchstens 3 automatische Nachfragen', not exists (select 1 from public.razom_addr_due() where client_id = :'nc'));
set role authenticated; set request.jwt.claim.sub = :N;
select pg_temp.t('ab 250 € ohne Anschrift kein Beleg, darunter schon', public.my_doc_request('quittung', 'ord-n-1') ->> 'reason' = 'billing' and (public.my_doc_request('quittung', 'ord-n-2') ->> 'ok')::boolean);
select pg_temp.denied('Kunde ruft razom_addr_from_link auf', $q$select public.razom_addr_from_link(gen_random_uuid(), '{}')$q$);
select pg_temp.denied('Kunde ruft razom_addr_due auf', 'select * from public.razom_addr_due()');
select pg_temp.denied('Kunde umgeht die Prüfung über die alte Fassung', $q$select public.my_client_forget_t118('address')$q$);
select pg_temp.t('Kunde sieht keine Nachfrage-Liste', pg_temp.cnt('select * from public.client_address_requests') = 0);
reset role; reset request.jwt.claim.sub;
set role anon;
select pg_temp.denied('Ohne Anmeldung kein razom_addr_from_link', $q$select public.razom_addr_from_link(gen_random_uuid(), '{}')$q$);
reset role;
insert into public.client_doc_requests (client_id, kind, order_id) values (:'nc', 'rechnung', 'ord-n-1') returning id as nr \gset
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin: ohne Anschrift weder anlegen noch erledigen, Ablehnen geht', public.crm_doc_add(:'nc', 'rechnung', 'ord-n-1') ->> 'reason' = 'addr_missing' and public.crm_doc_request_set(:'nr', '{"status":"erledigt"}') ->> 'reason' = 'addr_missing'
  and (public.crm_doc_request_set(:'nr', '{"status":"abgelehnt"}') ->> 'ok')::boolean and (public.crm_doc_request_set(:'nr', '{"status":"offen"}') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Link: unvollständig abgelehnt, unbekannte Karte ungültig', public.razom_addr_from_link(:'nc', '{"street":"Weg","house_number":"x","postal_code":"71638","city":"Ludwigsburg"}') ->> 'reason' = 'house_number'
  and public.razom_addr_from_link(gen_random_uuid(), null) ->> 'reason' = 'link' and not (public.razom_addr_from_link(:'nc') ->> 'have')::boolean);
select pg_temp.t('Link: Anschrift gespeichert', (public.razom_addr_from_link(:'nc', '{"street":"Weg <b>","house_number":"5a","postal_code":"71638","city":"Ludwigsburg"}') ->> 'saved')::boolean);
select pg_temp.t('… Karte, Profil und Vermerk stimmen', (select c.street = 'Weg b' and c.house_number = '5a' and p.postal_code = '71638' and q.done_at is not null and q.told_at is null
  from public.clients c join public.profiles p on p.id = c.profile_id join public.client_address_requests q on q.client_id = c.id where c.id = :'nc'));
select pg_temp.t('Link überschreibt nichts', (public.razom_addr_from_link(:'nc', '{"street":"Falsch","house_number":"1","postal_code":"10115","city":"Berlin"}') -> 'saved') is null and (select street = 'Weg b' from public.clients where id = :'nc'));
set role authenticated; set request.jwt.claim.sub = :N;
select pg_temp.t('Beleg jetzt möglich', (public.my_doc_request('quittung', 'ord-n-1') ->> 'ok')::boolean);
select pg_temp.t('Anschrift nicht löschbar, solange die Rechnung offen ist', public.my_client_forget('address') ->> 'reason' = 'addr_needed' and public.my_client_save('{"street":"","house_number":"","postal_code":"","city":""}') ->> 'reason' = 'addr_needed');
select pg_temp.t('… aber änderbar', (public.my_client_save('{"street":"Neuer Weg","house_number":"6","postal_code":"70173","city":"Stuttgart"}') ->> 'ok')::boolean);
select pg_temp.t('… und unverändert vollständig', public.my_client() ->> 'street' = 'Neuer Weg' and public.my_client() ->> 'city' = 'Stuttgart');
reset role; reset request.jwt.claim.sub;
update public.client_doc_requests set status = 'erledigt' where order_id = 'ord-n-1';
set role authenticated; set request.jwt.claim.sub = :N;
select pg_temp.t('Rechnung ausgestellt → Anschrift wieder löschbar', (public.my_client_forget('address') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('… und danach fragt der Bot nicht erneut', not exists (select 1 from public.razom_addr_due() where client_id = :'nc'));
-- ========== 14. Teil 122: Geschenk-Link zum Geburtstag, Meinung ==========
\set G '\'00000000-0000-0000-0000-0000000000f2\''
\set H '\'00000000-0000-0000-0000-0000000000f3\''
insert into auth.users (id, email, phone) values (:G, 'g122@x.de', '+491700000122'), (:H, 'h122@x.de', '+491700000123');
insert into public.profiles (id, email, full_name, role, phone, gdpr_consent) values (:G, 'g122@x.de', 'Gast Neu', 'client', '+491700000122', true), (:H, 'h122@x.de', 'Hans Zwei', 'client', '+491700000123', true);
select id as gc from public.clients where profile_id = :G \gset
select id as hc from public.clients where profile_id = :H \gset
set role authenticated; set request.jwt.claim.sub = :G;
select pg_temp.t('Kunde erzeugt keinen Geschenk-Link', public.crm_gift_invite_new() ->> 'reason' = 'admin' and public.crm_gift_invite_list() = '[]'::jsonb and public.crm_birthday_gift(:'gc') ->> 'reason' = 'admin');
reset role; set role authenticated; set request.jwt.claim.sub = :ADM;
select r ->> 'token' as tok, r ->> 'id' as gid, (r ->> 'amount')::numeric as amt from (select public.crm_gift_invite_new() r) x \gset
select r ->> 'token' as tok2, r ->> 'id' as gid2 from (select public.crm_gift_invite_new() r) x \gset
select pg_temp.t('Link: 10 €, ohne Personendaten, Admin löst nicht selbst ein', :amt = 10 and public.my_gift_redeem(:'tok') ->> 'reason' = 'not_client');
reset role; reset request.jwt.claim.sub;
set role anon;
select pg_temp.denied('Ohne Anmeldung kein Einlösen', $q$select public.my_gift_redeem('x')$q$);
select pg_temp.denied('Ohne Anmeldung keine Links', 'select * from public.gift_invites');
reset role;
set role authenticated; set request.jwt.claim.sub = :G;
select pg_temp.t('Kunde liest keine Links', pg_temp.cnt('select * from public.gift_invites') = 0);
select pg_temp.denied('Kunde prüft keine fremden Links', $q$select public.razom_gift_peek('x')$q$);
select pg_temp.denied('Kunde vergibt sich nichts direkt', $q$select public.razom_birthday_grant(gen_random_uuid(), 100, null)$q$);
select pg_temp.t('Falscher Link', public.my_gift_redeem('abc') ->> 'reason' = 'gift_link');
select pg_temp.t('Einlösen: 10 € als Geburtstagsgutschein', (select (r ->> 'ok')::boolean and (r ->> 'amount')::numeric = 10 from (select public.my_gift_redeem(:'tok') r) x));
select pg_temp.t('… steht in der eigenen Karte', public.my_client() -> 'coupons' -> 0 ->> 'kind' = 'birthday');
select pg_temp.t('Zweiter Klick und zweiter Link geben nichts dazu', public.my_gift_redeem(:'tok') ->> 'reason' = 'gift_mine' and public.my_gift_redeem(:'tok2') ->> 'reason' = 'gift_gap');
reset role; set role authenticated; set request.jwt.claim.sub = :H;
select pg_temp.t('Anderer Mensch: Link verbraucht', public.my_gift_redeem(:'tok') ->> 'reason' = 'gift_used');
reset role; reset request.jwt.claim.sub;
update public.clients set birth_date = ((now() at time zone 'Europe/Berlin')::date - interval '30 years')::date where id = :'gc';
select public.razom_birthday_run();
select pg_temp.t('Automatik am Geburtstag schenkt nicht doppelt', (select count(*) from public.client_coupons where client_id = :'gc' and kind = 'birthday') = 1);
update public.gift_invites set expires_at = (now() at time zone 'Europe/Berlin')::date - 1 where id = :'gid2';
set role authenticated; set request.jwt.claim.sub = :H;
select pg_temp.t('Abgelaufener Link', public.my_gift_redeem(:'tok2') ->> 'reason' = 'gift_expired');
reset role; set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin: Liste, Rückzug nur ohne Einlösung', jsonb_array_length(public.crm_gift_invite_list()) = 2 and public.crm_gift_invite_revoke(:'gid') ->> 'reason' = 'gift_used' and (public.crm_gift_invite_revoke(:'gid2') ->> 'ok')::boolean);
select pg_temp.t('Admin schenkt aus der Karte, aber nur einmal', (public.crm_birthday_gift(:'hc') ->> 'ok')::boolean and public.crm_birthday_gift(:'hc') ->> 'reason' = 'gift_gap');
reset role; reset request.jwt.claim.sub;
begin;
update public.client_coupons set client_id = :'gc' where client_id = :'hc';
select pg_temp.t('Zusammengeführte Karten: nur ein Gutschein bleibt', (select count(*) filter (where expired_at is null) = 1 and count(*) = 2 from public.client_coupons where client_id = :'gc' and kind = 'birthday'));
rollback;
set role authenticated; set request.jwt.claim.sub = :G;
select pg_temp.t('Meinung: leer und Diagnose abgelehnt', public.my_opinion_save(' ', '', true) ->> 'reason' = 'opinion_empty' and public.my_opinion_save('Diagnose F32.1', 'yes', true) ->> 'reason' = 'opinion_health');
select pg_temp.t('Meinung gespeichert, ohne Häkchen nicht öffentlich', (public.my_opinion_save('Alles klar <b>', 'yes', false) ->> 'ok')::boolean);
select pg_temp.t('… und lesbar', public.my_opinion() ->> 'body' = 'Alles klar b' and not (public.my_opinion() ->> 'publish_ok')::boolean);
select pg_temp.denied('Meinung nicht direkt schreibbar', $q$update public.client_opinions set body = 'x'$q$);
select pg_temp.t('Datenkopie enthält die Meinung', jsonb_array_length(public.razom_my_data_export() -> 'data' -> 'client_opinions') = 1);
reset role; set role authenticated; set request.jwt.claim.sub = :H;
select pg_temp.t('Fremde Meinung unsichtbar', pg_temp.cnt('select * from public.client_opinions') = 0 and public.crm_opinions() = '[]'::jsonb and public.my_opinion() is null);
reset role; set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin sieht Meinung mit Hinweisen', (select o ->> 'gift' = 'true' and o ->> 'customer' = 'false' from (select public.crm_opinions() -> 0 o) x));
reset role; reset request.jwt.claim.sub;
update public.profiles set erased_at = now() where id = :G;
select pg_temp.t('Kontolöschung entfernt die Meinung', not exists (select 1 from public.client_opinions where profile_id = :G));
-- ========== 15. Teil 125: Kundenkarte durch den Admin ==========
\set K '\'00000000-0000-0000-0000-0000000000f5\''
insert into auth.users (id, email, phone) values (:K, 'k125@x.de', '+491700000125');
insert into public.profiles (id, email, full_name, role, phone, gdpr_consent) values (:K, 'k125@x.de', 'Klara Eins', 'client', '+491700000125', true);
select id as kc from public.clients where profile_id = :K \gset
insert into public.clients (full_name, phone, email) values ('Ohne App', '+491700000126', 'alt@x.de') returning id as oc \gset
insert into public.orders (id, client_id, status) values ('ord-k125-1', :K, 'offen');
insert into public.orders (id, client_id, status, estimate_breakdown) values ('ord-k125-2', :K, 'abgeschlossen', '{"src":"l67","total":60}');
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde: kein Zugriff auf die Admin-Funktionen', public.crm_client_set(:'kc', '{"full_name":"Hacker"}') ->> 'reason' = 'admin' and public.crm_client_block(:'kc', false) ->> 'reason' = 'admin'
  and public.crm_client_more(:'kc') ->> 'reason' = 'admin' and public.crm_doc_correct(gen_random_uuid()) ->> 'reason' = 'admin');
select pg_temp.t('Kunde ändert selbst', (public.my_client_save('{"email":"klara@x.de","street":"Weg","house_number":"1","postal_code":"71638","city":"Ludwigsburg"}') ->> 'ok')::boolean and (public.request_profile_change('full_name', 'Klara Zwei') ->> 'ok')::boolean);
select pg_temp.denied('Kunde ändert das Protokoll nicht', $q$update public.client_change_log set old_value = 'x'$q$);
select pg_temp.t('… und liest es nicht', pg_temp.cnt('select * from public.client_change_log') = 0);
reset role; set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Änderung des Kunden: Feld und Zeit, keine Werte', (select count(*) = 2 and bool_and(old_value = '' and new_value = '' and source = 'client') from public.client_change_log where client_id = :'kc'));
select pg_temp.t('Admin ändert nur das Telefon', (public.crm_client_set(:'kc', '{"phone":"0170 0000 126"}') -> 'shared') = '["Ohne App"]'::jsonb);
select pg_temp.t('… Rest der Karte unberührt, Profil folgt', (select c.email = 'klara@x.de' and c.street = 'Weg' and c.phone = '+491700000126' and p.phone = '+491700000126' from public.clients c join public.profiles p on p.id = c.profile_id where c.id = :'kc'));
select pg_temp.t('… alter und neuer Wert im Protokoll', exists (select 1 from public.client_change_log where client_id = :'kc' and field = 'phone' and old_value = '+491700000125' and new_value = '+491700000126' and source = 'admin'));
select pg_temp.t('Telefon eines App-Kunden nicht leer, Unsinn abgelehnt', public.crm_client_set(:'kc', '{"phone":""}') ->> 'reason' = 'phone_needed' and public.crm_client_set(:'kc', '{"phone":"12"}') ->> 'reason' = 'phone'
  and public.crm_client_set(:'kc', '{"email":"x"}') ->> 'reason' = 'email' and public.crm_client_set(:'kc', '{"birth_date":"2999-01-01"}') ->> 'reason' = 'birth_date' and public.crm_client_set(:'kc', '{"balance_eur":"5"}') ->> 'reason' = 'field' and public.crm_client_set(:'kc', '{"orders_count":"-1"}') ->> 'reason' = 'invalid');
select pg_temp.t('Name von Hand gesetzt → gleicher Antrag erledigt', (public.crm_client_set(:'kc', '{"full_name":"Klara  Zwei"}') ->> 'ok')::boolean);
select pg_temp.t('… Antrag weg', not exists (select 1 from public.profile_change_requests where client_id = :'kc' and status = 'pending'));
select pg_temp.t('Extras: nur das eine Feld', (public.crm_client_set(:'kc', '{"extras":{"via":"call","salutation":"frau"}}') ->> 'ok')::boolean and (public.crm_client_set(:'kc', '{"extras":{"via":""}}') ->> 'ok')::boolean);
select pg_temp.t('… gespeichert', (select extras = '{"salutation":"frau"}'::jsonb from public.clients where id = :'kc'));
select pg_temp.t('Empfehlung setzen und entfernen', (public.crm_client_set(:'kc', jsonb_build_object('referred_by', :'hc')) ->> 'ok')::boolean and (public.crm_client_set(:'kc', '{"referred_by":""}') ->> 'ok')::boolean);
select pg_temp.t('Adresse leeren', (public.crm_client_set(:'kc', '{"street":"","house_number":"","postal_code":"","city":""}') ->> 'ok')::boolean);
reset role; set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde trägt die Adresse neu ein', (public.my_client_save('{"city":"Stuttgart"}') ->> 'ok')::boolean);
reset role; set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('… entfernte Empfehlung kommt nicht zurück, alte Adresse weg', (select c.referred_by is null and p.referred_by is null and coalesce(p.address, '') !~ 'Weg' from public.clients c join public.profiles p on p.id = c.profile_id where c.id = :'kc'));
select pg_temp.t('Name des Empfehlenden steht nicht im Protokoll', not exists (select 1 from public.client_change_log where client_id = :'kc' and field = 'referred_by' and (old_value || new_value) <> ''));
-- Geburtstag: Datum zweimal von Hand auf heute gesetzt → trotzdem nur ein Gutschein
select public.crm_client_set(:'kc', jsonb_build_object('birth_date', to_char((now() at time zone 'Europe/Berlin')::date - interval '30 years', 'YYYY-MM-DD')));
reset role; reset request.jwt.claim.sub;
select public.razom_birthday_run();
set role authenticated; set request.jwt.claim.sub = :ADM;
select public.crm_client_set(:'kc', '{"birth_date":""}');
select pg_temp.t('Datum neu gesetzt: Hinweis auf den Abstand', public.crm_client_set(:'kc', jsonb_build_object('birth_date', to_char((now() at time zone 'Europe/Berlin')::date - interval '31 years', 'YYYY-MM-DD'))) ->> 'coupon_from' is not null);
reset role; reset request.jwt.claim.sub;
update public.clients set birthday_coupon_year = null where id = :'kc';
select public.razom_birthday_run();
select pg_temp.t('… nur ein Geburtstagsgutschein', (select count(*) = 1 from public.client_coupons where client_id = :'kc' and kind = 'birthday'));
-- Sperre
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Sperren: offene Anfrage storniert, Grund und Zeit gespeichert', (public.crm_client_block(:'kc', true, 'zahlt nicht <b>') ->> 'cancelled')::int = 1);
select pg_temp.t('… nur diese Karte trotz gleicher Nummer', (select is_blocked and block_reason = 'zahlt nicht b' and blocked_at is not null from public.clients where id = :'kc') and not (select is_blocked from public.clients where id = :'oc')
  and (select status = 'abgeschlossen' from public.orders where id = 'ord-k125-2'));
reset role; set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.denied('Gesperrter Kunde stellt keine Anfrage', $q$insert into public.orders (id, client_id, status) values ('ord-k125-3', auth.uid(), 'offen')$q$);
select pg_temp.t('Datenkopie: Protokoll ja, Sperrgrund und Notiz nein', (select jsonb_array_length(d -> 'change_log') > 0 and not (d -> 'client_card') ? 'block_reason' and d::text !~ 'zahlt nicht' from (select public.razom_my_data_export() -> 'data' d) x));
reset role; set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Freigeben: Grund weg', (public.crm_client_block(:'kc', false) ->> 'ok')::boolean and (public.crm_client_block(:'oc', true, 'x') ->> 'ok')::boolean and (public.crm_client_block(:'oc', false) ->> 'ok')::boolean);
select pg_temp.t('… in der Karte', (select not is_blocked and block_reason = '' and blocked_at is null from public.clients where id = :'kc'));
-- Belege
select public.crm_doc_add(:'kc', 'rechnung', 'ord-k125-2') ->> 'id' as d1 \gset
select pg_temp.t('Nicht ausgegebener Beleg: keine Korrektur', public.crm_doc_correct(:'d1') ->> 'reason' = 'not_issued');
select public.crm_doc_request_set(:'d1', jsonb_build_object('status', 'erledigt', 'file_path', :'kc' || '/' || :'d1' || '/a.pdf', 'file_name', 'a.pdf'));
select pg_temp.denied('Ausgegebener Beleg: Datei nicht austauschbar', format($q$select public.crm_doc_request_set(%L, '{"file_path":"%s/%s/b.pdf"}')$q$, :'d1', :'kc', :'d1'));
select pg_temp.denied('… und nicht wieder zu öffnen', format($q$select public.crm_doc_request_set(%L, '{"status":"offen"}')$q$, :'d1'));
select public.crm_doc_correct(:'d1') ->> 'id' as d2 \gset
select pg_temp.t('Korrektur: ein neuer Beleg mit Bezug, Wiederholung legt keinen zweiten an', :'d2' <> :'d1' and public.crm_doc_correct(:'d1') ->> 'id' = :'d2');
select pg_temp.t('… mit Bezug zum alten', (select corrects_id = :'d1' and order_id = 'ord-k125-2' from public.client_doc_requests where id = :'d2'));
select public.crm_doc_request_set(:'d2', jsonb_build_object('status', 'erledigt', 'file_path', :'kc' || '/' || :'d2' || '/b.pdf', 'file_name', 'b.pdf'));
select pg_temp.t('Schon korrigiert → nur die neueste Fassung korrigierbar', public.crm_doc_correct(:'d1') ->> 'reason' = 'corrected' and (public.crm_doc_correct(:'d2') ->> 'ok')::boolean);
select pg_temp.t('Karte lädt alles', (select jsonb_array_length(m -> 'docs') = 3 and jsonb_array_length(m -> 'log') > 5 and (m -> 'gifts' ->> 'given')::numeric = 10 from (select public.crm_client_more(:'kc') m) x)
  and (select x ->> 'grp' = 'client' and x ? 'block_reason' from jsonb_array_elements(public.crm_clients()) x where x ->> 'id' = :'kc'));
select pg_temp.t('Gruppe Dolmetscher ändert die Rolle nicht', (public.crm_client_set(:'kc', '{"grp":"translator"}') ->> 'ok')::boolean);
select pg_temp.t('… Rolle bleibt Kunde', (select role = 'client' from public.profiles where id = :K));
update public.profiles set suspended = true where id = :T;
reset role; set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde sieht beide Fassungen', (select count(*) = 1 from jsonb_array_elements(public.my_doc_requests()) x where x ->> 'corrects_id' = :'d1'));
select public.my_client_save('{"email":""}');
reset role; set role authenticated; set request.jwt.claim.sub = :T;
update public.profiles set suspended = false where id = :T;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Gesperrter Dolmetscher hebt die Sperre nicht selbst auf', (select suspended from public.profiles where id = :T));
update public.profiles set suspended = false where id = :T;
update public.clients set erased_at = now() where id = :'kc';
select pg_temp.t('Kontolöschung leert das Protokoll', not exists (select 1 from public.client_change_log where client_id = :'kc'));
-- ===== Teil 129: Bedingungen für Dolmetscher, Eilaufträge, Telefon / Video =====
update public.platform_settings set remote_min_price = 30;
set role authenticated; set request.jwt.claim.sub = :T;
update public.profiles set accepts_urgent = true, remote_available = true, remote_price = 35, partner_terms_version = '2026-12-24', partner_terms_accepted_at = '2020-01-01' where id = :T;
select pg_temp.t('Zustimmung: Zeitpunkt vom Server, Angaben gespeichert', (select accepts_urgent and remote_price = 35 and partner_terms_version = '2026-12-24' and partner_terms_accepted_at > now() - interval '1 minute' from public.profiles where id = :T));
select pg_temp.denied('Festpreis unter dem Mindestpreis', 'update public.profiles set remote_price = 29.99 where id = auth.uid()');
select pg_temp.denied('Festpreis NaN', $q$update public.profiles set remote_price = 'NaN' where id = auth.uid()$q$);
update public.profiles set partner_terms_version = null, partner_terms_accepted_at = null where id = :T;
select pg_temp.t('Zustimmung nicht löschbar', (select partner_terms_version = '2026-12-24' and partner_terms_accepted_at is not null from public.profiles where id = :T));
reset role; reset request.jwt.claim.sub;
update public.platform_settings set remote_min_price = 50;
set role authenticated; set request.jwt.claim.sub = :T;
update public.profiles set accepts_urgent = false where id = :T;
select pg_temp.t('Mindestpreis steigt: alter Preis bleibt', (select remote_price = 35 and not accepts_urgent from public.profiles where id = :T));
select pg_temp.denied('Dolmetscher ändert den Mindestpreis nicht', 'do $x$ declare n int; begin update public.platform_settings set remote_min_price = 1; get diagnostics n = row_count; if n = 0 then raise exception $e$verweigert$e$; end if; end $x$');
update public.profiles set remote_available = false where id = :T;
select pg_temp.t('Telefon / Video aus: kein Preis', (select remote_price is null from public.profiles where id = :T));
reset role; set role authenticated; set request.jwt.claim.sub = :K;
update public.profiles set accepts_urgent = true, remote_available = true, remote_price = 90, partner_terms_version = 'x' where id = :K;
select pg_temp.t('Kunden haben keine Dolmetscher-Angaben', (select not accepts_urgent and not remote_available and remote_price is null and partner_terms_version is null from public.profiles where id = :K));
reset role; reset request.jwt.claim.sub;
update public.platform_settings set remote_min_price = 25;
update public.profiles set is_verified = true, tax_verified = true, accepts_urgent = true where id = :T;
set role anon;
select pg_temp.t('Katalog zeigt Eilaufträge, aber keine Zustimmungsdaten', (select x ? 'accepts_urgent' and not x ? 'partner_terms_version' and not x ? 'tax_number' from public.razom_public_translators(:T) x));
reset role;
-- ===== Teil 137: Preis und AGB bestätigt, Tarif festgehalten =====
alter table public.offers add column if not exists translator_data text;
insert into public.orders (id, client_id, status, address, client_name) values ('ord-137', :A, 'offen', 'Geheimweg 7', 'Anna Opfer'), ('ord-137b', :A, 'offen', 'Geheimweg 7', 'Anna Opfer');
insert into public.offers (order_id, translator_id, price, translator_data) values
 ('ord-137', :T, 96.8, '{"name":"Tanja Dolm","tax":"12/345/67890","bd":{"mode":"list","total":96.8,"lines":[{"ref":"rate","name":"Pro 15-Minuten-Intervall","unit":"interval_15","price":11,"qty":4,"billed":8,"min":8,"takt":0,"amount":88},{"ref":"km","name":"Anfahrt","unit":"km","price":0.44,"qty":20,"billed":20,"min":0,"takt":0,"amount":8.8}]}}'),
 ('ord-137b', :T, 50, 'kein json');
set role authenticated; set request.jwt.claim.sub = :A;
update public.orders set price_confirmed_at = '2020-01-01', agb_accepted_at = '2020-01-01', billing_snapshot = '{"total":1}' where id = 'ord-137';
select pg_temp.t('Ohne Angebot keine Bestätigung', (select price_confirmed_at is null and agb_accepted_at is null and billing_snapshot is null from public.orders where id = 'ord-137'));
update public.orders set status = 'angenommen', translator_id = :T, agreed_price = 1, price_confirmed_at = '2020-01-01', agb_accepted_at = '2020-01-01', billing_snapshot = '{"total":1}' where id = 'ord-137';
select pg_temp.t('Bestätigung: Uhrzeit vom Server', (select price_confirmed_at > now() - interval '1 minute' and agb_accepted_at > now() - interval '1 minute' from public.orders where id = 'ord-137'));
select pg_temp.t('Tarif aus dem Angebot, nicht aus der App', (select (b ->> 'total')::numeric = 96.8 and b ->> 'mode' = 'quarter_hour' and (b ->> 'rate')::numeric = 11 and (b ->> 'min_minutes')::int = 120 and (b ->> 'step_minutes')::int = 15
  and jsonb_array_length(b -> 'surcharges') = 1 and b ->> 'payment' = 'stripe' from (select billing_snapshot b from public.orders where id = 'ord-137') x));
select pg_temp.t('Keine Namen oder Steuernummern im Tarif', (select billing_snapshot::text !~ 'Tanja|12/345|Geheimweg' from public.orders where id = 'ord-137'));
update public.orders set billing_snapshot = '{"total":1}', price_confirmed_at = null, agb_accepted_at = null where id = 'ord-137';
select pg_temp.t('Kunde ändert die Bestätigung nicht mehr', (select (billing_snapshot ->> 'total')::numeric = 96.8 and price_confirmed_at is not null and agb_accepted_at is not null from public.orders where id = 'ord-137'));
update public.orders set status = 'angenommen', translator_id = :T where id = 'ord-137b';
select pg_temp.t('Ältere App ohne neue Felder: Annahme klappt, kein erfundener Haken', (select status = 'angenommen' and agreed_price = 50 and agb_accepted_at is null and price_confirmed_at is null and billing_snapshot ->> 'mode' = 'fixed' from public.orders where id = 'ord-137b'));
reset role; set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher sieht dieselben Bedingungen', (select (billing_snapshot ->> 'total')::numeric = 96.8 from public.orders where id = 'ord-137'));
update public.orders set billing_snapshot = '{"total":500}' where id = 'ord-137';
select pg_temp.t('… und ändert sie nicht', (select (billing_snapshot ->> 'total')::numeric = 96.8 from public.orders where id = 'ord-137'));
reset role; set role authenticated; set request.jwt.claim.sub = :A;
update public.orders set status = 'offen', translator_id = null, agreed_price = null where id = 'ord-137';
select pg_temp.t('Wieder offen: alte Bestätigung gilt nicht mehr', (select status = 'offen' and billing_snapshot is null and price_confirmed_at is null and agb_accepted_at is null from public.orders where id = 'ord-137'));
select pg_temp.denied('Hilfsfunktion nicht aufrufbar', $q$select public.razom_offer_terms('{}')$q$);
reset role; reset request.jwt.claim.sub;
-- ===== Teil 136: zwei Bereiche – Einstellungen, Börse ohne Kontaktdaten, Teilnehmer, Eingreifen =====
reset role; reset request.jwt.claim.sub;
\set T2 '''00000000-0000-0000-0000-0000000001c2'''
insert into auth.users (id, email) values (:T2, 't136@x.de');
insert into public.profiles (id, email, full_name, role, is_verified, has_tax_number, tax_number) values (:T2, 't136@x.de', 'Tom Neu', 'translator', false, true, '1/2/3')
  on conflict (id) do update set full_name = excluded.full_name, role = 'translator', is_verified = false, has_tax_number = true, tax_number = '1/2/3';
update public.profiles set suspended = false, is_verified = true where id = :T;
insert into public.orders (id, client_id, status, client_name, contact_phone, event_address, description, language) values
 ('ord-136', :A, 'offen', 'Anna Opfer', '+491711111111', 'Geheimweg 7, 70173 Stuttgart', 'Bitte Anna anrufen 0171 1111111, a@x.de, Geheimweg 7', 'Russisch');
select pg_temp.t('Standard: 0 % Provision, Adresse sichtbar, Börse nur für Geprüfte', (select commission_flat_pct = 0 and show_full_address and not unverified_link_take and not unverified_market_access and time_step_min = 15 from public.platform_settings));
update public.platform_settings set marketplace_public = true;
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher liest offenen Auftrag nicht direkt', not exists (select 1 from public.orders where id = 'ord-136'));
select pg_temp.t('Börse: Auftrag nur mit Ort (Teil 181), ohne Name, Telefon, E-Mail, Kunden-ID', (select x ->> 'event_address' = 'Stuttgart' and x::text !~* 'anna|opfer|0171|1711|a@x|client_id' from public.razom_market_orders() x where x ->> 'id' = 'ord-136'));
select pg_temp.t('Dolmetscher: keine Admin-Aktionen', public.admin_member_set(:T2, 'approve') ->> 'reason' = 'admin' and public.admin_order_set('ord-136', 'cancel') ->> 'reason' = 'admin');
update public.platform_settings set commission_flat_pct = 1;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Dolmetscher ändert keine Einstellungen', (select commission_flat_pct = 0 from public.platform_settings));
update public.platform_settings set show_full_address = false;
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Schalter Adresse aus: nur PLZ und Ort, auch nicht im Text', (select x ->> 'event_address' = 'Stuttgart' and x::text !~ 'Geheimweg' from public.razom_market_orders() x where x ->> 'id' = 'ord-136'));
set request.jwt.claim.sub = :T2;
select pg_temp.t('Ungeprüft: keine Börse', not exists (select 1 from public.razom_market_orders()) and public.razom_market_take('ord-136') ->> 'reason' = 'access');
update public.orders set translator_id = auth.uid(), status = 'angenommen' where id = 'ord-136';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Ungeprüft: übernimmt nicht an der Funktion vorbei', (select translator_id is null and status = 'offen' from public.orders where id = 'ord-136'));
update public.platform_settings set unverified_market_access = true;
set role authenticated; set request.jwt.claim.sub = :T2;
select pg_temp.t('Schalter an: ungeprüft sieht die Börse', exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-136'));
set request.jwt.claim.sub = :A;
select pg_temp.t('Kunde: keine Börse, keine fremden Teilnehmer', not exists (select 1 from public.razom_market_orders()) and (select count(*) from public.profiles) = 1);
set request.jwt.claim.sub = :T;
reset role; reset request.jwt.claim.sub;
alter table public.orders add column if not exists requires_sworn boolean default false; update public.orders set requires_sworn = true where id = 'ord-136'; update public.profiles set is_sworn = true, sworn_status = 'pending' where id = :T;
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Beeidigung noch nicht bestätigt: keine Übernahme', public.razom_market_take('ord-136') ->> 'reason' = 'sworn');
reset role; reset request.jwt.claim.sub; update public.orders set requires_sworn = false where id = 'ord-136';
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Übernehmen: der Erste', (public.razom_market_take('ord-136') ->> 'ok')::boolean);
select pg_temp.t('… Auftrag gehört jetzt ihm, Telefon erst kurz vor dem Termin (Teil 222)', (select contact_phone is null and status = 'angenommen' from public.orders where id = 'ord-136'));
set request.jwt.claim.sub = :T2;
select pg_temp.t('… der Zweite nicht mehr', public.razom_market_take('ord-136') ->> 'reason' = 'state');
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin: sieht alle Teilnehmer', (select count(*) from public.profiles) > 3);
select pg_temp.t('Zuweisen an Ungeprüfte abgelehnt', public.admin_order_set('ord-136', 'assign', :T2) ->> 'reason' = 'unverified');
select pg_temp.t('Freischalten', (public.admin_member_set(:T2, 'approve') ->> 'is_verified')::boolean);
select pg_temp.t('Neu zuweisen', public.admin_order_set('ord-136', 'assign', :T2) ->> 'translator_id' = :T2);
select pg_temp.t('Rolle nicht änderbar, solange Termine offen sind', public.admin_member_set(:T2, 'role_client') ->> 'reason' = 'active_orders');
select pg_temp.t('Streitfall öffnen', public.admin_order_set('ord-136', 'dispute_open', null, 'zu spät') ->> 'dispute_status' = 'open');
select pg_temp.t('Streitfall lösen', public.admin_order_set('ord-136', 'dispute_resolve', null, 'geklärt') ->> 'dispute_status' = 'resolved');
select pg_temp.t('Zurück auf offen', public.admin_order_set('ord-136', 'reopen') ->> 'status' = 'offen');
select pg_temp.t('Stornieren', public.admin_order_set('ord-136', 'cancel') ->> 'status' = 'storniert');
select pg_temp.t('… danach nicht mehr zuweisbar', public.admin_order_set('ord-136', 'assign', :T) ->> 'reason' = 'state');
select pg_temp.t('Rolle: Dolmetscher → Kunde', public.admin_member_set(:T2, 'role_client') ->> 'role' = 'client');
select pg_temp.t('… Kunde → Dolmetscher (wieder ungeprüft)', public.admin_member_set(:T2, 'role_translator') ->> 'is_verified' = 'false');
select pg_temp.t('Admin-Konten sind geschützt', public.admin_member_set(:ADM, 'block') ->> 'reason' = 'is_admin');
select pg_temp.t('Rolle admin lässt sich nicht vergeben', public.admin_member_set(:T2, 'role_admin') ->> 'reason' = 'invalid');
select pg_temp.t('Kunde sperren', (public.admin_member_set(:A, 'block', 'Test') ->> 'suspended')::boolean);
set request.jwt.claim.sub = :A;
select pg_temp.denied('Gesperrter Kunde stellt keine Anfrage', $q$insert into public.orders (id, client_id, status) values ('ord-136-b', auth.uid(), 'offen')$q$);
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Teil 174: gelöschtes Konto bleibt gesperrt', (public.admin_member_set(:A, 'unblock') ->> 'suspended')::boolean);
-- die folgenden Tests nutzen A weiter als freien Kunden
reset role; reset request.jwt.claim.sub; update public.profiles set suspended = false where id = :A; set role authenticated; set request.jwt.claim.sub = :ADM;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Provision 0 % für alle', public.razom_fee_pct_order(:T, false, null) = 0);
update public.platform_settings set commission_flat_pct = 7;
select pg_temp.t('… eigener Satz', public.razom_fee_pct_order(:T, false, null) = 7);
update public.platform_settings set commission_flat_pct = null, start_free_orders = 0;
select pg_temp.t('… leer = nach Tarif', public.razom_fee_pct_order(:T, false, null) > 0);
-- ===== Teil 138: Bewertungen, Ankunftsstatus, Zahlung bestätigt, Prioritätswellen =====
reset role; reset request.jwt.claim.sub;
\set T3 '''00000000-0000-0000-0000-0000000001c3'''
insert into auth.users (id, email) values (:T3, 't138@x.de');
insert into public.profiles (id, email, full_name, role, city, languages) values (:T3, 't138@x.de', 'Nora Neu', 'translator', 'Stuttgart', '["Russisch"]')
  on conflict (id) do update set full_name = excluded.full_name, role = 'translator', city = 'Stuttgart', languages = '["Russisch"]';
update public.profiles set is_verified = true, suspended = false, has_tax_number = true, tax_number = '3/2/1', tax_verified = true where id = :T3;
update public.profiles set is_verified = true, suspended = false, city = 'Stuttgart', languages = '["Russisch"]' where id = :T;
insert into public.orders (id, client_id, translator_id, status, order_date, event_time, language, event_address, agreed_price) values
 ('ord-138', :A, :T, 'angenommen', (now() - interval '1 day')::date, '10:00', 'Russisch', 'Weg 1, 70173 Stuttgart', 60),
 ('ord-138-z', :A, :T, 'abgeschlossen', (now() + interval '9 days')::date, '10:00', 'Russisch', 'Weg 1, 70173 Stuttgart', 60);
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.denied('Bewertung vor dem Abschluss', $q$insert into public.reviews (order_id, translator_id, rating) values ('ord-138', '00000000-0000-0000-0000-00000000000c', 5)$q$);
select pg_temp.denied('Bewertung vor dem Termin', $q$insert into public.reviews (order_id, translator_id, rating) values ('ord-138-z', '00000000-0000-0000-0000-00000000000c', 5)$q$);
update public.orders set checkin_status = 'arrived' where id = 'ord-138';
select pg_temp.t('Kunde setzt keinen Ankunftsstatus', (select checkin_status is null from public.orders where id = 'ord-138'));
set request.jwt.claim.sub = :T;
update public.orders set checkin_status = 'on_the_way', checkin_updated_at = '2020-01-01' where id = 'ord-138';
select pg_temp.t('Dolmetscher setzt Ankunftsstatus, Uhrzeit vom Server', (select checkin_status = 'on_the_way' and checkin_updated_at > now() - interval '1 minute' and checkin_first_at is not null from public.orders where id = 'ord-138'));
select pg_temp.denied('Unbekannter Ankunftsstatus', $q$update public.orders set checkin_status = 'x' where id = 'ord-138'$q$);
select pg_temp.t('Geld erhalten: erst nach dem Abschluss', public.razom_order_paid('ord-138', 'bar') ->> 'reason' = 'state');
reset role; reset request.jwt.claim.sub;
update public.orders set status = 'abgeschlossen', completed_at = now() where id = 'ord-138';
set role authenticated; set request.jwt.claim.sub = :T;
update public.orders set paid_confirmed_at = now(), paid_method = 'bar' where id = 'ord-138';
select pg_temp.t('Zahlung nicht direkt schreibbar', (select paid_confirmed_at is null and paid_method is null from public.orders where id = 'ord-138'));
select pg_temp.t('Geld erhalten: Dolmetscher über die Funktion', (public.razom_order_paid('ord-138', 'bar') ->> 'ok')::boolean);
select pg_temp.t('… Zeitpunkt und Art gespeichert', (select paid_method = 'bar' and paid_confirmed_at is not null from public.orders where id = 'ord-138'));
select pg_temp.denied('Dolmetscher bewertet sich nicht selbst', $q$insert into public.reviews (order_id, translator_id, rating) values ('ord-138', auth.uid(), 5)$q$);
set request.jwt.claim.sub = :B;
select pg_temp.t('Fremder bestätigt keine Zahlung', public.razom_order_paid('ord-138', 'bar') ->> 'reason' = 'order');
select pg_temp.denied('Fremder bewertet nicht', $q$insert into public.reviews (order_id, translator_id, rating) values ('ord-138', '00000000-0000-0000-0000-00000000000c', 1)$q$);
set request.jwt.claim.sub = :A;
select pg_temp.denied('Bewertung für einen anderen Dolmetscher', $q$insert into public.reviews (order_id, translator_id, rating) values ('ord-138', '00000000-0000-0000-0000-0000000001c3', 1)$q$);
select pg_temp.denied('Sechs Sterne', $q$insert into public.reviews (order_id, translator_id, rating) values ('ord-138', '00000000-0000-0000-0000-00000000000c', 6)$q$);
insert into public.reviews (order_id, translator_id, rating, comment) values ('ord-138', :T, 4, 'Alles gut');
select pg_temp.t('Kunde bewertet nach dem Abschluss', (select count(*) = 1 from public.reviews where translator_id = :T) and public.razom_my_reviews() -> 0 ->> 'order_id' = 'ord-138');
select pg_temp.denied('Zweite Bewertung für denselben Auftrag', $q$insert into public.reviews (order_id, translator_id, rating) values ('ord-138', '00000000-0000-0000-0000-00000000000c', 5)$q$);
select pg_temp.denied('Bewertung ändern', $q$update public.reviews set rating = 1$q$);
select pg_temp.t('Datenkopie enthält die Bewertung', public.razom_my_data_export()::text like '%Alles gut%');
reset role; set role anon; reset request.jwt.claim.sub;
select pg_temp.t('Gast liest Sterne und Text', (select rating = 4 and comment = 'Alles gut' from public.reviews where translator_id = :T));
select pg_temp.denied('Gast sieht nicht, wer bewertet hat', 'select client_id from public.reviews');
select pg_temp.denied('Gast sieht keine Auftragsnummer', 'select order_id from public.reviews');
select pg_temp.denied('Gast schreibt keine Bewertung', $q$insert into public.reviews (order_id, translator_id, rating) values ('x', '00000000-0000-0000-0000-00000000000c', 5)$q$);
select pg_temp.denied('Gast sieht keine Priorität', 'select * from public.translator_priority');
select pg_temp.t('Katalog mit Kennzahlen', (select (x ->> 'avg_rating')::numeric = 4 and (x ->> 'reviews_count')::int = 1 and (x ->> 'completed_orders_count')::int >= 1 and x ? 'id_checked' and not x ? 'phone' from public.razom_public_translators(:T) x));
reset role; set role authenticated; set request.jwt.claim.sub = :T;
update public.profiles set id_checked = true, b2_checked = true where id = :T;
select pg_temp.t('Prüfzeichen setzt nur die Verwaltung', (select not id_checked and not b2_checked from public.profiles where id = :T));
select pg_temp.t('Dolmetscher blendet keine Bewertung aus', public.razom_review_hide((select id from public.reviews where translator_id = :T), true) ->> 'reason' = 'admin');
select pg_temp.t('Eigene Priorität lesbar, fremde nicht', (public.razom_my_priority() ->> 'ok')::boolean and not exists (select 1 from public.translator_priority where translator_id <> :T));
set request.jwt.claim.sub = :ADM;
update public.profiles set id_checked = true where id = :T;
select pg_temp.t('… die Verwaltung schon', (select id_checked from public.profiles where id = :T));
select pg_temp.t('Verwaltung blendet aus', (public.razom_review_hide((select id from public.reviews where translator_id = :T), true, 'Test') ->> 'ok')::boolean);
reset role; set role anon; reset request.jwt.claim.sub;
select pg_temp.t('Ausgeblendet: nicht sichtbar, zählt nicht', not exists (select 1 from public.reviews) and (select (x ->> 'reviews_count')::int = 0 from public.razom_public_translators(:T) x));
-- Wellen
reset role;
select pg_temp.t('Wellen sind anfangs aus, 15 Minuten', (select not priority_waves and priority_window_min = 15 from public.platform_settings));
update public.platform_settings set marketplace_public = true, commission_flat_pct = 0;
select public.razom_priority_refresh();
select pg_temp.t('Neue Dolmetscher: mittlere Priorität', (select priority_score between 50 and 69 from public.translator_priority where translator_id = :T3));
update public.translator_priority set priority_score = 80 where translator_id = :T;
insert into public.orders (id, client_id, status, language, event_address, service_type, order_date, event_time) values
 ('ord-138-w', :A, 'offen', 'Russisch', 'Weg 1, 70173 Stuttgart', 'oral_onsite', (now() + interval '9 days')::date, '10:00'),
 ('ord-138-b', :A, 'offen', 'Russisch', 'Weg 1, 10115 Berlin', 'oral_onsite', (now() + interval '9 days')::date, '10:00');
set role authenticated; set request.jwt.claim.sub = :T3;
select pg_temp.t('Wellen aus: alle sehen die Anfrage', exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-138-w'));
reset role; reset request.jwt.claim.sub; update public.platform_settings set priority_waves = true;
set role authenticated; set request.jwt.claim.sub = :T3;
select pg_temp.t('Wellen an: normale Priorität wartet', not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-138-w') and public.razom_market_take('ord-138-w') ->> 'reason' = 'wave');
select pg_temp.denied('… und bietet nicht an', $q$insert into public.offers (order_id, translator_id, price) values ('ord-138-w', auth.uid(), 50)$q$);
select pg_temp.t('Niemand mit hoher Priorität passt: sofort für alle', exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-138-b'));
select pg_temp.denied('Dolmetscher liest keine Telegram-Liste', $q$select public.razom_wave_targets('ord-138-w')$q$);
set request.jwt.claim.sub = :T;
select pg_temp.t('Hohe Priorität sieht sie sofort', exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-138-w'));
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Bot: Telegram-ID der ersten Welle', (select (w ->> 'active')::boolean and w -> 'telegram_ids' = '[1003]'::jsonb from public.razom_wave_targets('ord-138-w') w));
update public.orders set created_at = now() - interval '16 minutes' where id = 'ord-138-w';
set role authenticated; set request.jwt.claim.sub = :T3;
select pg_temp.t('Nach dem Zeitfenster sehen sie alle', exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-138-w'));
select pg_temp.t('… und können übernehmen', public.razom_market_take('ord-138-w') ->> 'reason' is distinct from 'wave');
reset role; reset request.jwt.claim.sub;
update public.orders set translator_id = :T3, status = 'angenommen', order_date = (now() + interval '1 hour')::date, event_time = to_char((now() + interval '1 hour') at time zone 'Europe/Berlin', 'HH24:MI') where id = 'ord-138-w';
set role authenticated; set request.jwt.claim.sub = :T3;
update public.orders set status = 'storniert' where id = 'ord-138-w';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Kurzfristige Rückgabe zählt', (select status = 'storniert' from public.orders where id = 'ord-138-w') and exists (select 1 from public.translator_drops where translator_id = :T3 and hours_before < 24) and (select priority_score < 57 from public.translator_priority where translator_id = :T3));
update public.profiles set erased_at = null where id = :A;
update public.profiles set erased_at = now() where id = :A;
select pg_temp.t('Kontolöschung: Text und Bezug weg, Sterne bleiben', (select comment = '' and client_id is null and rating = 4 from public.reviews where order_id = 'ord-138'));
update public.platform_settings set priority_waves = false;
-- ===== Teil 140: Einstellungen, Zahlungsdaten, Urlaub, Datenkopie, Konto löschen =====
reset role; reset request.jwt.claim.sub;
\set S1 '''00000000-0000-0000-0000-0000000014a1'''
\set S2 '''00000000-0000-0000-0000-0000000014a2'''
insert into auth.users (id, email) values (:S1, 's1@x.de'), (:S2, 's2@x.de');
insert into public.profiles (id, email, full_name, role, is_verified, has_tax_number, tax_number) values
 (:S1, 's1@x.de', 'Sina Eins', 'translator', true, true, '1/2/3'), (:S2, 's2@x.de', 'Sven Zwei', 'translator', true, true, '4/5/6')
 on conflict (id) do update set full_name = excluded.full_name, role = 'translator', is_verified = true, has_tax_number = true, tax_number = excluded.tax_number;
update public.profiles set is_verified = true where id in (:S1, :S2);
set role authenticated; set request.jwt.claim.sub = :S1;
insert into public.translator_billing_profiles (user_id, business_name, iban, vat_id) values (:S1, 'Sina', 'de89 3704 0044 0532 0130 00', 'DE123456789');
select pg_temp.t('Zahlungsdaten: IBAN bereinigt, Vorgaben 14 Tage, § 19, RE-', (select iban = 'DE89370400440532013000' and payment_due_days = 14 and is_small_business_19_ustg and invoice_prefix = 'RE-' from public.translator_billing_profiles));
select pg_temp.denied('Zahlungsdaten für andere anlegen', $q$insert into public.translator_billing_profiles (user_id) values ('00000000-0000-0000-0000-0000000014a2')$q$);
select pg_temp.denied('Falsche IBAN abgelehnt', $q$update public.translator_billing_profiles set iban = 'abc'$q$);
update public.profiles set translator_type = 'sworn' where id = :S1;
select pg_temp.t('Beeidigt nicht ohne Nachweis', (select translator_type = 'standard' from public.profiles where id = :S1));
update public.profiles set translator_type = 'volunteer', theme = 'light', locale = 'ua' where id = :S1;
select pg_temp.t('Eigene Einstellungen speichern', (select translator_type = 'volunteer' and theme = 'light' and locale = 'ua' from public.profiles where id = :S1));
set request.jwt.claim.sub = :S2;
select pg_temp.t('Fremde Zahlungsdaten unsichtbar', not exists (select 1 from public.translator_billing_profiles));
update public.translator_billing_profiles set iban = '' where user_id = :S1;
set request.jwt.claim.sub = :A;
select pg_temp.denied('Kunden legen keine Zahlungsdaten an', $q$insert into public.translator_billing_profiles (user_id) values (auth.uid())$q$);
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin sieht Zahlungsdaten, Fremdzugriff blieb wirkungslos', (select iban <> '' from public.translator_billing_profiles where user_id = :S1));
reset role; reset request.jwt.claim.sub; set role anon;
select pg_temp.denied('Gast: keine Zahlungsdaten', 'select * from public.translator_billing_profiles');
reset role;
select pg_temp.t('USt-IdNr. steht auch im Profil', (select tax_number = 'DE123456789' and is_kleinunternehmer and not tax_verified from public.profiles where id = :S1));
update public.profiles set tax_number = '99/88/77', is_kleinunternehmer = false where id = :S1;
select pg_temp.t('Altes Formular: Zahlungsdaten ziehen nach', (select tax_number = '99/88/77' and vat_id = '' and not is_small_business_19_ustg from public.translator_billing_profiles where user_id = :S1));
update public.profiles set is_sworn = true, sworn_status = 'approved', translator_type = 'standard' where id = :S1;
select pg_temp.t('Nachweis bestätigt: Typ wird beeidigt', (select translator_type = 'sworn' from public.profiles where id = :S1));
update public.profiles set is_sworn = false where id = :S1;
select pg_temp.t('Nachweis weg: Typ fällt zurück', (select translator_type = 'standard' from public.profiles where id = :S1));
update public.profiles set availability = 'away', away_until = (now() at time zone 'Europe/Berlin')::date where id = :S1;
select pg_temp.t('Urlaub gilt bis einschließlich', public.razom_on_vacation(:S1) and not public.razom_on_vacation(:S2));
insert into public.orders (id, client_id, status, language, event_address, service_type, order_date, event_time, preferred_translator_id) values
 ('ord-140-u', :A, 'offen', 'Russisch', 'Weg 1, 70173 Stuttgart', 'oral_onsite', (now() + interval '9 days')::date, '10:00', null),
 ('ord-140-p', :A, 'offen', 'Russisch', 'Weg 1, 70173 Stuttgart', 'oral_onsite', (now() + interval '9 days')::date, '10:00', :S1);
select pg_temp.t('Urlaub: keine neuen Anfragen, direkte schon', not public.razom_wave_ok('ord-140-u', :S1) and public.razom_wave_ok('ord-140-p', :S1) and public.razom_wave_ok('ord-140-u', :S2));
set role authenticated; set request.jwt.claim.sub = :S1;
select pg_temp.t('Urlaub: Börse leer, Übernehmen gesperrt', not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-140-u') and public.razom_market_take('ord-140-u') ->> 'reason' = 'wave');
select pg_temp.denied('Urlaub: kein Angebot', $q$insert into public.offers (order_id, translator_id, price) values ('ord-140-u', auth.uid(), 50)$q$);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Urlaub: nicht in der ersten Welle', not public.razom_wave_fit((select to_jsonb(o) from public.orders o where id = 'ord-140-u'), (select to_jsonb(p) from public.profiles p where id = :S1)));
update public.profiles set away_until = (now() at time zone 'Europe/Berlin')::date - 1 where id = :S1;
set role authenticated; set request.jwt.claim.sub = :S1;
select pg_temp.t('Nach dem Urlaub wieder sichtbar', exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-140-u'));
reset role; reset request.jwt.claim.sub; update public.orders set status = 'storniert' where id in ('ord-140-u', 'ord-140-p');
-- Betreiber: § 19 bleibt an, auch wenn das Feld im Profil nie gesetzt wurde
insert into public.translator_billing_profiles (user_id) values (:ADM) on conflict (user_id) do nothing;
update public.translator_billing_profiles set is_small_business_19_ustg = true where user_id = :ADM;
update public.profiles set is_kleinunternehmer = false, tax_number = '71/1/2' where id = :ADM;
select pg_temp.t('Betreiber: § 19 nicht aus dem Profil überschrieben', (select is_small_business_19_ustg and tax_number = '71/1/2' from public.translator_billing_profiles where user_id = :ADM));
select pg_temp.t('Urlaub vorbei', not public.razom_on_vacation(:S1));
set role anon;
select pg_temp.t('Katalog: Typ sichtbar', (select x ->> 'translator_type' = 'standard' from public.razom_public_translators() x where x ->> 'id' = :S1));
reset role; update public.profiles set is_visible_in_catalog = false where id = :S1; set role anon;
select pg_temp.t('Verborgen: nicht im Katalog, eigener Link geht', not exists (select 1 from public.razom_public_translators() x where x ->> 'id' = :S1) and exists (select 1 from public.razom_public_translators(:S1) x));
reset role;
insert into public.orders (id, client_id, status, client_name, contact_phone) values ('ord-140', :A, 'offen', 'Anna Opfer', '+491711111111');
update public.orders set status = 'angenommen', translator_id = :S1 where id = 'ord-140';
set role authenticated; set request.jwt.claim.sub = :S1;
select pg_temp.t('Datenkopie: Aufträge ohne Kontaktdaten der Kunden, mit Zahlungsdaten', (select x #>> '{data,orders_as_translator,0,id}' = 'ord-140' and (x #> '{data,orders_as_translator}')::text !~ 'Anna|0171|1711' and x #>> '{data,billing_profile,iban}' <> '' from public.razom_settings_export() x));
select pg_temp.t('Löschen gesperrt bei offenem Auftrag', public.razom_account_delete('LÖSCHEN') ->> 'reason' = 'active' and public.razom_account_check() ->> 'active_orders' = '1');
reset role; reset request.jwt.claim.sub; update public.orders set status = 'abgeschlossen' where id = 'ord-140';
set role authenticated; set request.jwt.claim.sub = :S1;
select pg_temp.t('Ohne Bestätigungswort kein Löschen', public.razom_account_delete('') ->> 'reason' = 'confirm');
select pg_temp.t('Löschen', (public.razom_account_delete('LÖSCHEN') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Profil anonym und nicht im Katalog, Zahlungsdaten weg, Auftrag bleibt', (select full_name = 'Gelöscht' and not is_verified and not is_visible_in_catalog and tax_number is null from public.profiles where id = :S1)
  and not exists (select 1 from public.translator_billing_profiles where user_id = :S1) and exists (select 1 from public.orders where id = 'ord-140') and not exists (select 1 from public.razom_public_translators(:S1)));
-- ===== Teil 142: eigenes Aussehen =====
set role authenticated; set request.jwt.claim.sub = :S2;
update public.profiles set appearance = '{"bg":"blue"}' where id = :S2;
update public.profiles set appearance = '{"bg":"warm"}' where id = :A;
select pg_temp.t('Aussehen: eigenes speichern', (select appearance ->> 'bg' = 'blue' from public.profiles where id = :S2));
select pg_temp.denied('Aussehen: nur Objekte', $q$update public.profiles set appearance = '[1]' where id = auth.uid()$q$);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Aussehen: fremdes bleibt', (select appearance is null from public.profiles where id = :A));
-- ===== Teil 144: persönliche Anfragen, Börse, Zeitplan =====
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000001441', 't1441@x.de'), ('00000000-0000-0000-0000-000000001442', 't1442@x.de'), ('00000000-0000-0000-0000-000000001443', 'c1443@x.de');
insert into public.profiles (id, email, full_name, role, is_verified) values
 ('00000000-0000-0000-0000-000000001441', 't1441@x.de', 'Tara Wahl', 'translator', true), ('00000000-0000-0000-0000-000000001442', 't1442@x.de', 'Uwe Boerse', 'translator', true), ('00000000-0000-0000-0000-000000001443', 'c1443@x.de', 'Carla Kundin', 'client', false)
 on conflict (id) do update set full_name = excluded.full_name, role = excluded.role, is_verified = excluded.is_verified;
\set T1 '''00000000-0000-0000-0000-000000001441'''
\set T2 '''00000000-0000-0000-0000-000000001442'''
\set K1 '''00000000-0000-0000-0000-000000001443'''
update public.profiles set tax_number = '1/2/3', has_tax_number = true, tax_verified = true where id in (:T1, :T2);
create temp table s144 as select marketplace_public, default_translator_id from public.platform_settings;
update public.platform_settings set marketplace_public = true, default_translator_id = '00000000-0000-0000-0000-00000000000c';
set role authenticated; set request.jwt.claim.sub = :K1;
insert into public.orders (id, client_id, status, client_name, language, description, event_address, service_type, order_date, event_time, preferred_translator_id, health_consent_at) values
 ('ord-144-p', auth.uid(), 'offen', 'Carla Kundin', 'Russisch', 'Termin geheim', 'Klinikweg 5, 70173 Stuttgart', 'oral_onsite', (now() + interval '20 days')::date, '10:00', :T1, now()),
 ('ord-144-q', auth.uid(), 'offen', 'Carla Kundin', 'Russisch', 'zweite Anfrage', 'Weg 1, 70173 Stuttgart', 'oral_onsite', (now() + interval '21 days')::date, '10:00', :T1, null),
 ('ord-144-r', auth.uid(), 'offen', 'Carla Kundin', 'Russisch', 'dritte Anfrage', 'Weg 1, 70173 Stuttgart', 'oral_onsite', (now() + interval '22 days')::date, '10:00', :T1, null);
insert into public.orders (id, client_id, status, client_name, language, description, event_address, service_type, order_date, event_time) values
 ('ord-144-g', auth.uid(), 'offen', 'Carla Kundin', 'Russisch', 'offen fuer alle', 'Weg 1, 70173 Stuttgart', 'oral_onsite', (now() + interval '23 days')::date, '10:00');
reset role;
select pg_temp.t('Gewählter Dolmetscher = persönlich, ohne Wahl = allgemein', (select bool_and(direct_request = (id <> 'ord-144-g')) from public.orders where id like 'ord-144-%') and (select preferred_translator_id::text = '00000000-0000-0000-0000-00000000000c' from public.orders where id = 'ord-144-g'));
set role authenticated; set request.jwt.claim.sub = :T2;
select pg_temp.t('Fremder sieht nur die allgemeine Anfrage', (select array_agg(x ->> 'id') from public.razom_market_orders() x where x ->> 'id' like 'ord-144-%') = array['ord-144-g'] and not exists (select 1 from public.orders where id like 'ord-144-%'));
select pg_temp.t('Fremder: persönliche Anfrage nicht übernehmbar', public.razom_market_take('ord-144-p') ->> 'ok' = 'false' and public.razom_request_accept('ord-144-p') ->> 'reason' = 'state' and public.razom_request_decline('ord-144-p', 'cancel', 'x') ->> 'reason' = 'state');
select pg_temp.denied('Fremder: kein Angebot auf persönliche Anfrage', $q$insert into public.offers (order_id, translator_id, price) values ('ord-144-p', auth.uid(), 50)$q$);
set request.jwt.claim.sub = :T1;
select pg_temp.t('Empfänger sieht sie als persönlich, nicht in der Börse', (select count(*) = 3 from public.razom_direct_requests() x where x ->> 'id' like 'ord-144-%') and not exists (select 1 from public.orders where id like 'ord-144-%') /* Teil 178 */ and not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-144-p'));
set request.jwt.claim.sub = :K1;   -- Teil 178: der Empfänger kann die Zeile vor der Übernahme gar nicht ändern
update public.orders set direct_request = false, passed_on_at = now(), declined_by = '["x"]' where id = 'ord-144-p';
select pg_temp.t('Markierungen setzt nur der Server', (select direct_request and passed_on_at is null and declined_by is null from public.orders where id = 'ord-144-p'));
set request.jwt.claim.sub = :T1;
select pg_temp.t('Weitergeben mit Nachricht', (public.razom_request_decline('ord-144-p', 'market', 'Leider kann ich nicht.') ->> 'ok')::boolean);
select pg_temp.t('Weitergegeben: für den Absender weg, nicht in seiner Börse', not exists (select 1 from public.orders where id = 'ord-144-p') and not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'ord-144-p'));
select pg_temp.t('Annehmen', (public.razom_request_accept('ord-144-q') ->> 'ok')::boolean);
select pg_temp.t('Angenommen, nur einmal', (select status = 'angenommen' and translator_id = auth.uid() from public.orders where id = 'ord-144-q') and public.razom_request_accept('ord-144-q') ->> 'reason' = 'state');
set request.jwt.claim.sub = :T2;
reset role; reset request.jwt.claim.sub; create temp table s172 as select show_full_address, unverified_market_access from public.platform_settings; update public.platform_settings set show_full_address = true;
set role authenticated; set request.jwt.claim.sub = :T2;
select pg_temp.t('Teil 172: Börse nie mit Beschreibung, auch Geprüfte sehen nur den Ort (Teil 181)', (select x ->> 'description' = '' and x ->> 'event_address' = 'Stuttgart' and x::text !~ 'offen fuer alle' from public.razom_market_orders() x where x ->> 'id' = 'ord-144-g'));
reset role; reset request.jwt.claim.sub;
update public.orders set health_consent_at = now(), category_key = 'arzt' where id = 'ord-144-g';
set role authenticated; set request.jwt.claim.sub = :T2;
select pg_temp.t('Teil 172: mit Gesundheitsangaben ohne Straße und Kategorie', (select x ->> 'event_address' = 'Stuttgart' and not x ? 'category_key' from public.razom_market_orders() x where x ->> 'id' = 'ord-144-g'));
reset role; reset request.jwt.claim.sub;
update public.orders set health_consent_at = null, category_key = null where id = 'ord-144-g';
update public.profiles set is_verified = false where id = :T2; update public.platform_settings set unverified_market_access = true;
set role authenticated; set request.jwt.claim.sub = :T2;
select pg_temp.t('Teil 172: Ungeprüfte sehen nur PLZ und Ort', (select x ->> 'event_address' = 'Stuttgart' from public.razom_market_orders() x where x ->> 'id' = 'ord-144-g'));
reset role; reset request.jwt.claim.sub;
update public.profiles set is_verified = true where id = :T2; update public.platform_settings p set show_full_address = s.show_full_address, unverified_market_access = s.unverified_market_access from s172 s;
insert into public.withdrawals (consumer_name, email, contract_label, receipt_sent_at, receipt_tries, admin_notified_at) values ('Test Person', 'wd172@x.de', 'Vertrag', now(), 5, now());
select pg_temp.t('Teil 172: Versandstand setzt nur der Server', (select receipt_sent_at is null and receipt_tries = 0 and admin_notified_at is null from public.withdrawals where email = 'wd172@x.de'));
update public.withdrawals set receipt_sent_at = now(), receipt_tries = 1 where email = 'wd172@x.de';
select pg_temp.t('Teil 172: Versand lässt sich eintragen', (select receipt_sent_at is not null from public.withdrawals where email = 'wd172@x.de'));
set role authenticated; set request.jwt.claim.sub = :T2;
select pg_temp.t('Teil 184: nach der Absage entscheidet erst der Kunde', (select count(*) = 0 from public.razom_market_orders() x where x ->> 'id' = 'ord-144-p'));
set request.jwt.claim.sub = :K1;
select pg_temp.t('Teil 184: Kunde öffnet für alle', (public.razom_rescue_choose('ord-144-p', 'all') ->> 'ok')::boolean);
set request.jwt.claim.sub = :T2;
select pg_temp.t('Weitergegeben: in der Börse ohne Gesundheitsangaben, Straße und Namen', (select x ->> 'description' = '' and x ->> 'event_address' = 'Stuttgart' and not x ? 'category_key' and x::text !~ 'Carla|geheim|Klinikweg' from public.razom_market_orders() x where x ->> 'id' = 'ord-144-p'));
set request.jwt.claim.sub = :K1;
select pg_temp.t('Kunde sieht die Nachricht', exists (select 1 from public.messages where order_id = 'ord-144-p' and content = 'Leider kann ich nicht.'));
select pg_temp.t('Kunde gibt selbst frei, nur einmal', (public.razom_request_release('ord-144-r') ->> 'ok')::boolean and public.razom_request_release('ord-144-r') ->> 'reason' = 'state' and public.razom_request_release('ord-144-q') ->> 'reason' = 'state');
create or replace function pg_temp.b(d int, z text, m int default null) returns text language sql as $f$ select public.razom_busy_check('00000000-0000-0000-0000-000000001441', ((now() + make_interval(days => d))::date)::text, z, m) ->> 'state' $f$;
select pg_temp.t('Belegt mit 60 Min. Puffer auf beiden Seiten', pg_temp.b(21, '10:30') = 'busy' and pg_temp.b(21, '11:59') = 'busy' and pg_temp.b(21, '12:00') = 'free' and pg_temp.b(21, '08:00') = 'free' and pg_temp.b(21, '08:01') = 'busy' and pg_temp.b(21, '07:00', 180) = 'busy' and pg_temp.b(20, '10:00') = 'free');
select pg_temp.t('Antwort ohne Einzelheiten', public.razom_busy_check(:T1, ((now() + interval '21 days')::date)::text, '10:00') = '{"ok": true, "state": "busy"}'::jsonb and public.razom_busy_check('00000000-0000-0000-0000-00000000000b', ((now() + interval '21 days')::date)::text, '10:00') ->> 'reason' = 'translator' and public.razom_busy_check(:T1, '2027-02-31', '10:00') ->> 'reason' = 'invalid');
select pg_temp.t('Kunde hat keinen Zeitplan', public.razom_schedule_set('{"duration":60,"buffer":60,"days":[1],"from":"09:00","to":"17:00"}') ->> 'reason' = 'auth');
set request.jwt.claim.sub = :T1;
select pg_temp.t('Zeitplan prüfen', public.razom_schedule_set('{"duration":5,"buffer":60,"days":[1],"from":"09:00","to":"17:00"}') ->> 'reason' = 'invalid' and public.razom_schedule_set('{"duration":60,"buffer":60,"hours":true,"days":[],"from":"09:00","to":"17:00"}') ->> 'reason' = 'days' and public.razom_schedule_set('{"duration":60,"buffer":60,"hours":true,"days":[1],"from":"17:00","to":"09:00"}') ->> 'reason' = 'hours');
select pg_temp.t('Zeitplan speichern', (public.razom_schedule_set('{"link":true,"duration":90,"buffer":0,"hours":true,"days":[1,2,3,4,5,6,7],"from":"09:00","to":"17:00"}') ->> 'ok')::boolean);
update public.profiles set schedule_prefs = '{"duration":"x"}' where id = auth.uid();
select pg_temp.t('Zeitplan: ungültige Werte prallen ab', (select schedule_prefs ->> 'duration' = '90' from public.profiles where id = auth.uid()));
set request.jwt.claim.sub = :K1;
select pg_temp.t('Arbeitszeit und Standarddauer zählen', pg_temp.b(24, '08:30') = 'off' and pg_temp.b(24, '15:30') = 'free' and pg_temp.b(24, '15:31') = 'off' and pg_temp.b(21, '11:30') = 'free' and pg_temp.b(21, '11:29') = 'busy');
set request.jwt.claim.sub = :T1;
-- Teil 216: eigene Zeit je Wochentag
select pg_temp.t('216 Ohne week gilt von/bis an jedem Tag', (select schedule_prefs -> 'week' -> '7' = '["09:00", "17:00"]' from public.profiles where id = auth.uid()));
create or replace function pg_temp.dow(n int) returns int language sql as $f$ select i from generate_series(30, 36) i where extract(isodow from (now() + make_interval(days => i))::date) = n $f$;
select pg_temp.t('216 Woche speichern', (public.razom_schedule_set('{"link":true,"duration":60,"buffer":0,"hours":true,"days":[1,2],"from":"08:00","to":"20:00","week":{"1":["08:00","12:00"],"2":["14:00","20:00"],"5":["09:00","10:00"]}}') -> 'prefs' -> 'week') = '{"1":["08:00","12:00"],"2":["14:00","20:00"]}');
set request.jwt.claim.sub = :K1;
select pg_temp.t('216 Jeder Tag zählt mit eigener Zeit', pg_temp.b(pg_temp.dow(1), '08:00') = 'free' and pg_temp.b(pg_temp.dow(1), '11:30') = 'off' and pg_temp.b(pg_temp.dow(2), '08:00') = 'off' and pg_temp.b(pg_temp.dow(2), '19:00') = 'free' and pg_temp.b(pg_temp.dow(5), '09:00') = 'off');
set request.jwt.claim.sub = :T1;
select pg_temp.t('216 Ende vor Beginn wird abgelehnt', public.razom_schedule_set('{"duration":60,"buffer":0,"hours":true,"days":[1,2],"from":"08:00","to":"12:00","week":{"1":["08:00","12:00"],"2":["11:00","10:00"]}}') ->> 'reason' = 'hours');
update public.profiles set schedule_prefs = schedule_prefs || '{"week":{"1":"x"}}' where id = auth.uid();
select pg_temp.t('216 Kaputte Woche prallt ab', (select schedule_prefs -> 'week' -> '1' = '["08:00","12:00"]' from public.profiles where id = auth.uid()));
select pg_temp.t('216 Neue Zeit für alle (KI-Einrichtung) ersetzt die Woche', (select public.razom_schedule_set(schedule_prefs || '{"from":"10:00","to":"16:00"}') -> 'prefs' -> 'week' = '{"1":["10:00","16:00"],"2":["10:00","16:00"]}' from public.profiles where id = auth.uid()));
update public.profiles set schedule_prefs = '{"link":true,"duration":60,"buffer":0,"hours":true,"days":[1],"from":"09:00","to":"17:00"}' where id = auth.uid();
set request.jwt.claim.sub = :K1;
select pg_temp.t('216 Alter Zeitplan ohne week wie bisher', pg_temp.b(pg_temp.dow(1), '16:00') = 'free' and pg_temp.b(pg_temp.dow(1), '16:01') = 'off' and pg_temp.b(pg_temp.dow(2), '10:00') = 'off');
set request.jwt.claim.sub = :T1;
select public.razom_schedule_set('{"link":false,"duration":60,"buffer":60,"hours":false,"days":[1],"from":"09:00","to":"17:00"}') is null;
set request.jwt.claim.sub = :K1;
select pg_temp.t('Ohne Verknüpfung kein „belegt“', pg_temp.b(21, '10:00') = 'free');
reset role; reset request.jwt.claim.sub; set role anon;
select pg_temp.denied('Gast: keine Abfrage', $q$select public.razom_busy_check('x', '2027-01-10', '10:00')$q$);
reset role;
-- Admin arbeitet über das Standard-Konto
insert into public.orders (id, client_id, status, order_date, event_time, preferred_translator_id, direct_request) values
 ('ord-144-n', :K1, 'offen', (now() + interval '25 days')::date, '10:00', '00000000-0000-0000-0000-00000000000c', true),
 ('ord-144-m', :K1, 'offen', (now() + interval '26 days')::date, '10:00', '00000000-0000-0000-0000-00000000000c', true);
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin nimmt eigene persönliche Anfrage an, fremde nicht', (public.razom_request_accept('ord-144-n') ->> 'ok')::boolean and public.razom_request_accept('ord-144-r') ->> 'reason' = 'state');
select pg_temp.t('Admin lehnt ab: Anfrage endet mit Nachricht', (public.razom_request_decline('ord-144-m', 'cancel', 'Tut mir leid') ->> 'ok')::boolean);
select pg_temp.t('Abgelehnt: storniert mit Nachricht', (select status = 'storniert' and cancel_note = 'Tut mir leid' and cancelled_at is not null from public.orders where id = 'ord-144-m'));
select public.razom_schedule_set('{"link":true,"duration":60,"buffer":90,"hours":false,"days":[1],"from":"09:00","to":"17:00"}') is null;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Zeitplan des Admins gilt auch für das Standard-Konto', (select schedule_prefs ->> 'buffer' = '90' from public.profiles where id = '00000000-0000-0000-0000-00000000000c'));
update public.orders set status = 'offen', translator_id = null where id = 'ord-144-q';
select pg_temp.t('Zurückgegeben: wieder allgemein', (select not direct_request from public.orders where id = 'ord-144-q'));
update public.platform_settings set (marketplace_public, default_translator_id) = (select * from s144 limit 1);

-- ========== Teil 158: Rolle bei der ersten Anmeldung ==========
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000158', 'rolle@x.de');
create temp table s158 as select marketplace_public from public.platform_settings limit 1; update public.platform_settings set marketplace_public = false;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000158';
insert into public.profiles (id, email, full_name, role, is_verified) values (auth.uid(), 'rolle@x.de', 'Rolle Test', 'translator', true);
select pg_temp.t('Teil 168: neues Konto ist immer Kunde, auch mit Wunsch translator', (select role = 'client' and translator_status = 'none' from public.profiles where id = auth.uid()));
select pg_temp.t('Neuer Dolmetscher: keine Börse, keine Aufträge, keine Kundenkarten', not public.razom_market_access() and pg_temp.cnt('select * from public.razom_market_orders()') = 0 and pg_temp.cnt('select * from public.orders') = 0 and pg_temp.cnt('select * from public.profiles') = 1);
update public.profiles set role = 'translator', translator_status = 'approved' where id = auth.uid();
select pg_temp.t('Rolle später nicht änderbar (translator)', (select role = 'client' and translator_status = 'none' from public.profiles where id = auth.uid()));
update public.profiles set role = 'admin' where id = auth.uid();
select pg_temp.t('Rolle später nicht änderbar (admin)', (select role = 'client' from public.profiles where id = auth.uid()));
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Teil 168: neues Konto bekommt eine Kundenkarte', exists (select 1 from public.clients where profile_id = '00000000-0000-0000-0000-000000000158'));
insert into public.tg_web_logins (secret_hash) values ('t158');
select pg_temp.t('Web-Anmeldung: Vorgabe Kunde', (select role = 'client' from public.tg_web_logins where secret_hash = 't158'));
select pg_temp.denied('Web-Anmeldung: admin nicht möglich', $q$update public.tg_web_logins set role = 'admin' where secret_hash = 't158'$q$);
delete from public.tg_web_logins where secret_hash = 't158';
update public.platform_settings set marketplace_public = (select marketplace_public from s158);
\echo ok   ALLE TESTS BESTANDEN
