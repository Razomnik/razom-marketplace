-- RAZOM · Teil 166: Prüfung von Gutscheinen und Einladungen. Läuft zuletzt in derselben Test-Datenbank. Alle Daten fiktiv.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   166 %', label; else raise exception 'FAIL 166 %', label; end if; end $$;
create function pg_temp.u(n int) returns uuid language sql as $$ select ('00000000-0000-0000-0000-000000166' || lpad(n::text, 3, '0'))::uuid $$;
create function pg_temp.act(n int) returns void language sql as $$ select set_config('request.jwt.claim.sub', pg_temp.u(n)::text, false) $$;
create function pg_temp.ref(n int) returns text language sql security definer as $$ select referral_code from public.profiles where id = pg_temp.u(n) $$;
create function pg_temp.by(n int) returns text language sql security definer as $$ select coalesce(referred_by, '') from public.profiles where id = pg_temp.u(n) $$;
create function pg_temp.cid(n int) returns uuid language sql security definer as $$ select id from public.clients where profile_id = pg_temp.u(n) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;

-- 1 Einladende, 2 echte Freundin, 3 gleiche Nummer, 4 gleiche Gmail-Adresse mit Zusatz, 5 Bestandskunde, 6 Registrierungscode (eigen), 7 Registrierungscode (echt)
insert into auth.users (id, email) select pg_temp.u(n), m from (values (1, 'ira.test@gmail.com'), (2, 'f166@x.de'), (3, 'z166@x.de'), (4, 'iratest+2@googlemail.com'), (5, 'alt166@x.de'), (6, 'r166@x.de'), (7, 'n166@x.de')) v(n, m);
insert into public.profiles (id, email, full_name, role, phone, gdpr_consent)
  select u.id, u.email, 'Test ' || right(u.id::text, 1), 'client', case right(u.id::text, 1) when '1' then '+4915166000001' when '3' then '0151 66000001' else '+491516600001' || right(u.id::text, 1) end, true
  from auth.users u where u.id in (select pg_temp.u(n) from generate_series(1, 5) n);
insert into public.clients (full_name, phone, orders_count, created_at) values ('Bestand', '+4915166000015', 3, now() - interval '90 days');

set role authenticated;
select pg_temp.act(3); select pg_temp.t('gleiche Telefonnummer: keine Einladung', public.claim_referral(pg_temp.ref(1)) ->> 'reason' = 'self' and pg_temp.by(3) = '');
select pg_temp.act(4); select pg_temp.t('gleiche E-Mail in anderer Schreibweise', public.claim_referral(pg_temp.ref(1)) ->> 'reason' = 'self');
select pg_temp.act(5); select pg_temp.t('Bestandskunde mit neuem Konto zählt nicht', public.claim_referral(pg_temp.ref(1)) ->> 'reason' = 'too_late');
select pg_temp.act(2); select pg_temp.t('echte Einladung klappt', (public.claim_referral(pg_temp.ref(1)) ->> 'ok')::boolean and pg_temp.by(2) = pg_temp.u(1)::text);
select pg_temp.t('zweite Einladung verweigert', public.claim_referral(pg_temp.ref(1)) ->> 'reason' = 'already');
select pg_temp.act(1); select pg_temp.t('gegenseitige Einladung verweigert', public.claim_referral(pg_temp.ref(2)) ->> 'reason' = 'circle');
select pg_temp.act(6); insert into public.profiles (id, email, full_name, role, phone, gdpr_consent, referred_by_code) values (pg_temp.u(6), 'r166@x.de', 'Test 6', 'client', '+4915166000001', true, pg_temp.ref(1));
select pg_temp.t('Registrierungscode: eigenes Zweitkonto zählt nicht', pg_temp.by(6) = '');
select pg_temp.act(7); insert into public.profiles (id, email, full_name, role, phone, gdpr_consent, referred_by_code) values (pg_temp.u(7), 'n166@x.de', 'Test 7', 'client', '+4915166000017', true, pg_temp.ref(1));
select pg_temp.t('Registrierungscode: echter Freund zählt', pg_temp.by(7) = pg_temp.u(1)::text);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Missbrauch steht im Protokoll', (select count(*) >= 4 from public.security_audit_logs where kind = 'referral_blocked'));
select pg_temp.t('Zähler der Einladenden = 2', (select referrals_count = 2 from public.profiles where id = pg_temp.u(1)));

-- Promo-Code
insert into public.client_coupons (kind, code, title, amount_eur, min_order_amount) values ('promo', 'P166', 'Winter', 5, 40);
update public.clients set gdpr_consent_source = 'paper' where profile_id in (pg_temp.u(1), pg_temp.u(3));   -- Nummer von RAZOM bestätigt
set role authenticated;
select pg_temp.act(1); select pg_temp.t('Promo-Code einlösen', (public.redeem_promo_code('p166') ->> 'ok')::boolean);
select pg_temp.t('Promo-Code kein zweites Mal', public.redeem_promo_code('P166') ->> 'reason' = 'already');
select pg_temp.act(3); select pg_temp.t('Zweitkonto mit bestätigter gleicher Nummer verweigert', public.redeem_promo_code('P166') ->> 'reason' = 'already');
select pg_temp.act(6); select pg_temp.t('nur unbestätigte Übereinstimmung: erlaubt', (public.redeem_promo_code('P166') ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('… aber im Protokoll', exists (select 1 from public.security_audit_logs where kind = 'promo_suspicious') and exists (select 1 from public.security_audit_logs where kind = 'promo_blocked'));
select pg_temp.t('Mindestbetrag des Codes übernommen', (select min_order_amount = 40 from public.client_coupons where client_id = pg_temp.cid(1) and code = 'P166'));

-- Einlösen im Auftrag
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, status, estimate_max, estimate_breakdown) select 'p166-' || n, pg_temp.u(1), 'offen', e, b::jsonb
  from (values ('klein', 30, null), ('bezahlt', 60, null), ('vermerk', 60, null), ('anzahlung', 60, null), ('rabatt', 60, '{"discount":{"kind":"tariff","eur":5}}'), ('gut', 60, null), ('offen', null, null)) v(n, e, b);
update public.orders set paid_at = now() where id = 'p166-bezahlt';
update public.orders set pay_mark = 'bezahlt' where id = 'p166-vermerk';
insert into public.order_prepayments (order_id, translator_id, client_id, amount, total, expires_at) values ('p166-anzahlung', '00000000-0000-0000-0000-00000000000c', pg_temp.u(1), 20, 60, now() + interval '1 day');
select set_config('razom.trusted', '', false);
select id as k from public.client_coupons where client_id = pg_temp.cid(1) and code = 'P166' \gset
insert into public.client_coupons (client_id, kind, title, amount_eur, expires_at) values (pg_temp.cid(1), 'personal', 'Alt', 5, current_date - 5) returning id as alt \gset
insert into public.client_coupons (client_id, kind, title, discount_percent) values (pg_temp.cid(1), 'personal', 'Zehn', 10) returning id as pro \gset
set role authenticated; select pg_temp.act(1);
select pg_temp.t('unter dem Mindestbetrag', public.apply_client_coupon('p166-klein', :'k') ->> 'reason' = 'threshold');
select pg_temp.t('bezahlter Auftrag', public.apply_client_coupon('p166-bezahlt', :'k') ->> 'reason' = 'paid');
select pg_temp.t('Zahlungsvermerk', public.apply_client_coupon('p166-vermerk', :'k') ->> 'reason' = 'paid');
select pg_temp.t('laufende Vorauszahlung', public.apply_client_coupon('p166-anzahlung', :'k') ->> 'reason' = 'paid');
select pg_temp.t('kein zweiter Rabatt', public.apply_client_coupon('p166-rabatt', :'k') ->> 'reason' = 'stack');
select pg_temp.t('abgelaufen', public.apply_client_coupon('p166-gut', :'alt') ->> 'reason' = 'expired');
select set_config('t.r', public.razom_coupon_check('p166-gut', :'k')::text, false);
select pg_temp.t('Prüfung: Betrag und Endpreis', current_setting('t.r')::jsonb @> '{"allowed":true,"discount_type":"fixed_eur","discount_value":5,"final_price_eur":55,"referrer_reward_eur":0,"rejection_reason":null}');
select pg_temp.t('Prüfung: Text der Karte', current_setting('t.r')::jsonb #>> '{card_copy,title}' = 'Winter' and current_setting('t.r')::jsonb #>> '{card_copy,subtitle}' = 'ab 40,00 €');
select pg_temp.t('Kunde sieht keine Risikostufe', not (current_setting('t.r')::jsonb ? 'fraud_risk'));
select pg_temp.t('Prüfung: Prozent', public.razom_coupon_check('p166-gut', :'pro') @> '{"allowed":true,"discount_type":"percent","discount_value":10,"final_price_eur":54}');
select pg_temp.t('Prüfung: Preis offen', public.razom_coupon_check('p166-offen', :'k') @> '{"allowed":true,"final_price_eur":null}');
select pg_temp.t('Prüfung: Ablehnung', public.razom_coupon_check('p166-rabatt', :'k') @> '{"allowed":false,"discount_type":"none","discount_value":0,"rejection_reason":"stack"}');
select pg_temp.t('Prüfung bucht nichts', (select not is_used and spent_eur = 0 from public.client_coupons where id = :'k'));
select pg_temp.t('Einlösen', (public.apply_client_coupon('p166-gut', :'k') ->> 'eur')::numeric = 5);
select pg_temp.t('danach verbraucht', public.razom_coupon_check('p166-offen', :'k') ->> 'rejection_reason' = 'coupon');
select pg_temp.act(2); select pg_temp.t('fremder Auftrag: nichts zu sehen', public.razom_coupon_check('p166-offen', :'pro') @> '{"allowed":false,"rejection_reason":"order","card_copy":null}');
do $$ begin perform public.razom_coupon_eval('p166-offen', null); raise exception 'FAIL 166 interne Funktion aufrufbar'; exception when insufficient_privilege then raise notice 'ok   166 interne Funktion gesperrt'; end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.t('Admin sieht die Risikostufe', public.razom_coupon_check('p166-offen', :'pro') ->> 'fraud_risk' = 'low');
select pg_temp.t('Admin: Übersicht aller offenen Gutscheine', (select jsonb_array_length(r) = 2 and r @> '[{"rejection_reason":"expired","fraud_risk":"low"},{"allowed":true,"percent":10}]' from public.razom_coupon_checks('p166-offen') r));
select pg_temp.act(1); select pg_temp.t('Übersicht nur für den Admin', public.razom_coupon_checks('p166-offen') = '[]');
set role anon; reset request.jwt.claim.sub;
do $$ begin perform public.razom_coupon_check('p166-offen', null); raise exception 'FAIL 166 anon darf prüfen'; exception when insufficient_privilege then raise notice 'ok   166 anon gesperrt'; end $$;
reset role;
