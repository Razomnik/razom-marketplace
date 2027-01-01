-- RAZOM · Teil 216: Bonus des Partnerprogramms (einmal je Person, nur nach bezahltem erstem Auftrag). Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   216b %', label; else raise exception 'FAIL 216b %', label; end if; end $$;
create function pg_temp.bon(n int) returns numeric language sql security definer as $$ select coalesce(bonus_credits, 0) from public.profiles where id = ('00000000-0000-0000-0000-00000021600' || n)::uuid $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) select ('00000000-0000-0000-0000-00000021600' || i)::uuid, 't216' || i || '@x.de' from generate_series(1, 5) i;
-- 1 lädt 2 und 3 ein, Kunde 4 lädt 5 ein
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified)
  select ('00000000-0000-0000-0000-00000021600' || i)::uuid, 't216' || i || '@x.de', 'Person ' || i, case when i = 4 then 'client' else 'translator' end, true, i <> 4, 'Stuttgart', '71/216/0000' || i, true, true from generate_series(1, 5) i;
update public.profiles set referred_by = '00000000-0000-0000-0000-000000216001' where id in ('00000000-0000-0000-0000-000000216002', '00000000-0000-0000-0000-000000216003');
update public.profiles set referred_by = '00000000-0000-0000-0000-000000216004' where id = '00000000-0000-0000-0000-000000216005';
insert into public.orders (id, client_id, translator_id, status, agreed_price, payment_status)
  select 'o216' || k, '00000000-0000-0000-0000-000000216004', ('00000000-0000-0000-0000-00000021600' || tr)::uuid, 'angenommen', 50, null from (values ('a', 2), ('b', 2), ('c', 3), ('d', 5), ('e', 1)) v(k, tr);
select pg_temp.t('Angenommen: noch kein Bonus', pg_temp.bon(1) = 0);
update public.orders set status = 'abgeschlossen' where id = 'o216a';
select pg_temp.t('Erledigt, nicht bezahlt: noch kein Bonus', pg_temp.bon(1) = 0);
update public.orders set payment_status = 'invoice_open', status = 'bezahlt' where id = 'o216c';
select pg_temp.t('Offene Rechnung: noch kein Bonus', pg_temp.bon(1) = 0);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000216002';
select pg_temp.t('Zahlung bestätigt', (public.razom_order_paid('o216a', 'bar') ->> 'ok')::boolean);
select pg_temp.t('Erster Auftrag erledigt und bezahlt: 5 €', pg_temp.bon(1) = 5 and pg_temp.bon(2) = 0);
select public.razom_order_paid('o216a', null) is null; select public.razom_order_paid('o216a', 'karte') is null;
reset role; reset request.jwt.claim.sub;
update public.orders set status = 'bezahlt' where id = 'o216b';
select pg_temp.t('Zweite Buchung und zweiter Auftrag: nichts mehr', pg_temp.bon(1) = 5);
update public.orders set payment_status = 'invoice_paid' where id = 'o216c';
select pg_temp.t('Andere eingeladene Person zählt eigens', pg_temp.bon(1) = 10);
update public.orders set status = 'bezahlt' where id in ('o216d', 'o216e');
select pg_temp.t('Kunde als Einladender und Person ohne Einladung: kein Bonus', pg_temp.bon(4) = 0 and (select count(*) from public.referral_rewards) = 2);
select pg_temp.t('Hinterlegt, zurückgezahlt, beanstandet zählt nicht', not public.razom_order_settled('{"status":"bezahlt","agreed_price":50,"payment_status":"escrow_held"}') and not public.razom_order_settled('{"status":"bezahlt","agreed_price":50,"payment_status":"refunded"}') and not public.razom_order_settled('{"status":"bezahlt","agreed_price":50,"payment_status":"paid_out","dispute_status":"open"}') and not public.razom_order_settled('{"status":"bezahlt","agreed_price":0}'));
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000216001';
update public.profiles set bonus_credits = 999 where id = auth.uid();
select pg_temp.t('Eigener Bonus nicht änderbar', pg_temp.bon(1) = 10);
select pg_temp.t('Eigene Zahlen', public.razom_my_referrals() = '{"ok": true, "invited": 2, "rewarded": 2, "bonus": 10}');
select pg_temp.t('Liste der Boni nur für den Admin', (select count(*) from public.referral_rewards) = 0);
reset role; reset request.jwt.claim.sub;
rollback;
