-- RAZOM · Teil 216/217: Bonus des Partnerprogramms (einmal je Person, nur nach bezahltem erstem Auftrag; aufs Konto erst beim Übernehmen, mit Monatsgrenze). Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   216b %', label; else raise exception 'FAIL 216b %', label; end if; end $$;
create function pg_temp.bon(n int) returns numeric language sql security definer as $$ select coalesce(bonus_credits, 0) from public.profiles where id = ('00000000-0000-0000-0000-00000021600' || n)::uuid $$;
create function pg_temp.rdy(n int) returns numeric language sql security definer as $$ select coalesce(sum(amount_eur) filter (where claimed_at is null), 0) from public.referral_rewards where inviter_id = ('00000000-0000-0000-0000-00000021600' || n)::uuid $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) select ('00000000-0000-0000-0000-00000021600' || i)::uuid, 't216' || i || '@x.de' from generate_series(1, 5) i;
-- 1 lädt 2 und 3 ein, Kunde 4 lädt 5 ein
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified)
  select ('00000000-0000-0000-0000-00000021600' || i)::uuid, 't216' || i || '@x.de', 'Person ' || i, case when i = 4 then 'client' else 'translator' end, true, i <> 4, 'Stuttgart', '71/216/0000' || i, true, true from generate_series(1, 5) i;
update public.profiles set referred_by = '00000000-0000-0000-0000-000000216001' where id in ('00000000-0000-0000-0000-000000216002', '00000000-0000-0000-0000-000000216003');
update public.profiles set full_name = case id::text when '00000000-0000-0000-0000-000000216002' then 'Anna Maria Schmidt' else 'Person Zwei' end where id in ('00000000-0000-0000-0000-000000216002', '00000000-0000-0000-0000-000000216003');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000216006', 't2166@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, city, referred_by) values ('00000000-0000-0000-0000-000000216006', 't2166@x.de', 'Nur Kunde', 'client', true, 'Ulm', '00000000-0000-0000-0000-000000216001');
update public.profiles set referred_by = '00000000-0000-0000-0000-000000216004' where id = '00000000-0000-0000-0000-000000216005';
insert into public.orders (id, client_id, translator_id, status, agreed_price, payment_status)
  select 'o216' || k, '00000000-0000-0000-0000-000000216004', ('00000000-0000-0000-0000-00000021600' || tr)::uuid, 'angenommen', 50, null from (values ('a', 2), ('b', 2), ('c', 3), ('d', 5), ('e', 1)) v(k, tr);
select pg_temp.t('Angenommen: noch kein Bonus', pg_temp.rdy(1) = 0);
update public.orders set status = 'abgeschlossen' where id = 'o216a';
select pg_temp.t('Erledigt, nicht bezahlt: noch kein Bonus', pg_temp.rdy(1) = 0);
update public.orders set payment_status = 'invoice_open', status = 'bezahlt' where id = 'o216c';
select pg_temp.t('Offene Rechnung: noch kein Bonus', pg_temp.rdy(1) = 0);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000216002';
select pg_temp.t('Zahlung bestätigt', (public.razom_order_paid('o216a', 'bar') ->> 'ok')::boolean);
select pg_temp.t('Erster Auftrag erledigt und bezahlt: 5 € bereit, noch nicht auf dem Konto', pg_temp.rdy(1) = 5 and pg_temp.bon(1) = 0 and pg_temp.rdy(2) = 0);
select public.razom_order_paid('o216a', null) is null; select public.razom_order_paid('o216a', 'karte') is null;
reset role; reset request.jwt.claim.sub;
update public.orders set status = 'bezahlt' where id = 'o216b';
select pg_temp.t('Zweite Buchung und zweiter Auftrag: nichts mehr', pg_temp.rdy(1) = 5);
update public.orders set payment_status = 'invoice_paid' where id = 'o216c';
select pg_temp.t('Andere eingeladene Person zählt eigens', pg_temp.rdy(1) = 10);
update public.orders set status = 'bezahlt' where id in ('o216d', 'o216e');
select pg_temp.t('Kunde als Einladender und Person ohne Einladung: kein Bonus', pg_temp.rdy(4) = 0 and (select count(*) from public.referral_rewards) = 2);
select pg_temp.t('Hinterlegt, zurückgezahlt, beanstandet zählt nicht', not public.razom_order_settled('{"status":"bezahlt","agreed_price":50,"payment_status":"escrow_held"}') and not public.razom_order_settled('{"status":"bezahlt","agreed_price":50,"payment_status":"refunded"}') and not public.razom_order_settled('{"status":"bezahlt","agreed_price":50,"payment_status":"paid_out","dispute_status":"open"}') and not public.razom_order_settled('{"status":"bezahlt","agreed_price":0}'));
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000216001';
update public.profiles set bonus_credits = 999 where id = auth.uid();
select pg_temp.t('Eigener Bonus nicht änderbar', pg_temp.bon(1) = 0);
select pg_temp.t('Eigene Zahlen vor dem Übernehmen', (public.razom_my_referrals() - 'list') = '{"ok": true, "invited": 3, "rewarded": 2, "bonus": 0, "limit": 20, "share": 50, "claimed_month": 0, "ready": 10, "claimable": 10}');
select pg_temp.t('Liste: Vorname und Initiale, Kunde ohne Namen, keine Kennungen', (select jsonb_agg(x order by x ->> 'stage', x ->> 'name') from jsonb_array_elements(public.razom_my_referrals() -> 'list') x)
  = '[{"name": "Anna S.", "gone": false, "stage": "ready", "eur": 5}, {"name": "Person Z.", "gone": false, "stage": "ready", "eur": 5}, {"name": null, "gone": false, "stage": "registered", "eur": 0}]');
select pg_temp.t('Übernehmen bucht genau einmal', (public.razom_referral_claim() ->> 'claimed')::numeric = 10 and pg_temp.bon(1) = 10 and pg_temp.rdy(1) = 0);
select pg_temp.t('Zweiter Tipp bucht nichts', public.razom_referral_claim() ->> 'reason' = 'none' and pg_temp.bon(1) = 10);
select pg_temp.t('Liste danach: gutgeschrieben', (select count(*) from jsonb_array_elements(public.razom_my_referrals() -> 'list') x where x ->> 'stage' = 'credited') = 2);
select pg_temp.t('Liste der Boni nur für den Admin', (select count(*) from public.referral_rewards) = 0);
-- Monatsgrenze: 20 € = 4 Boni; der Rest wartet auf den nächsten Monat
reset role; reset request.jwt.claim.sub;
insert into auth.users (id, email) select ('00000000-0000-0000-0000-00000021701' || i)::uuid, 't217' || i || '@x.de' from generate_series(1, 4) i;
insert into public.profiles (id, email, full_name, role, gdpr_consent, city, referred_by) select ('00000000-0000-0000-0000-00000021701' || i)::uuid, 't217' || i || '@x.de', 'Gast ' || i, 'translator', true, 'Ulm', '00000000-0000-0000-0000-000000216001' from generate_series(1, 4) i;
insert into public.referral_rewards (invitee_id, inviter_id, amount_eur, created_at) select ('00000000-0000-0000-0000-00000021701' || i)::uuid, '00000000-0000-0000-0000-000000216001', 5, now() + i * interval '1 second' from generate_series(1, 4) i;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000216001';
select pg_temp.t('Unter der Grenze: nur noch 10 € von 20 €', public.razom_my_referrals() ->> 'claimable' = '10' and (public.razom_referral_claim() ->> 'claimed')::numeric = 10 and pg_temp.bon(1) = 20 and pg_temp.rdy(1) = 10);
select pg_temp.t('Grenze erreicht: nichts gebucht', public.razom_referral_claim() ->> 'reason' = 'limit' and pg_temp.bon(1) = 20);
reset role; reset request.jwt.claim.sub;
update public.referral_rewards set claimed_at = claimed_at - interval '32 days' where claimed_at is not null and inviter_id = '00000000-0000-0000-0000-000000216001';
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000216001';
select pg_temp.t('Neuer Monat: der Rest geht', (public.razom_referral_claim() ->> 'claimed')::numeric = 10 and pg_temp.bon(1) = 30);
reset role; reset request.jwt.claim.sub;
update public.referral_rewards set claimed_at = null where invitee_id = '00000000-0000-0000-0000-000000217011'; update public.platform_settings set referral_claim_month_limit_eur = 15;
select pg_temp.t('Grenze steht an einer Stelle', public.razom_referral_state('00000000-0000-0000-0000-000000216001') ->> 'limit' = '15' and public.razom_referral_state('00000000-0000-0000-0000-000000216001') ->> 'claimable' = '5');
select pg_temp.t('Höchstens die Hälfte der Provision', public.razom_referral_offset(6, 20) = 3 and public.razom_referral_offset(6, 2) = 2 and public.razom_referral_offset(0, 20) = 0 and public.razom_referral_offset(5.01, 20) = 2.50);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000216004';
select pg_temp.t('Kunde übernimmt nichts', public.razom_referral_claim() ->> 'reason' = 'role');
set role anon; reset request.jwt.claim.sub;
do $$ begin perform public.razom_referral_claim(); raise exception 'FAIL 216b anon'; exception when insufficient_privilege then raise notice 'ok   216b Gast ruft nichts auf'; end $$;
reset role; reset request.jwt.claim.sub;
rollback;
