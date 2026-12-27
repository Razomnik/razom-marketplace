-- RAZOM · Teil 145: Vorauszahlung, Gutscheine in Teilen, Trinkgeld. Läuft nach belege.test.sql in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   145 %', label; else raise exception 'FAIL 145 %', label; end if; end $$;
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   145 % (%)', label, left(sqlerrm, 60); return; end if;
    raise exception 'FAIL 145 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 145 %: kein Fehler', label;
end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000145001', 'k145@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent) values ('00000000-0000-0000-0000-000000145001', 'k145@x.de', 'Klara Konto', 'client', true);
insert into public.clients (id, full_name, phone) values ('00000000-0000-0000-0000-0000001450c2', 'Ohne App', '+4917145014501');
select set_config('t.c', (select id::text from public.clients where profile_id = '00000000-0000-0000-0000-000000145001'), false);
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, status, client_name, order_date, estimate_breakdown, estimate_min) values
  ('g1', '00000000-0000-0000-0000-000000145001', 'angenommen', 'Klara Konto', '2027-02-01', '{"src":"l67","total":30}', 30),
  ('g2', '00000000-0000-0000-0000-000000145001', 'angenommen', 'Klara Konto', '2027-02-02', '{"src":"l67","total":40}', 40),
  ('g3', '00000000-0000-0000-0000-000000145001', 'angenommen', 'Klara Konto', '2027-02-03', null, null),
  ('g5', '00000000-0000-0000-0000-000000145001', 'angenommen', 'Klara Konto', '2027-02-05', '{"src":"l67","total":50}', 50);
insert into public.orders (id, client_id, status, client_name, order_date, contact_phone) values ('g4', null, 'angenommen', 'Ohne App', '2027-02-04', '+4917145014501');
update public.orders set status = 'angenommen', translator_id = null where id in ('g1', 'g2', 'g3', 'g4', 'g5');
select set_config('razom.trusted', '', false);
create function pg_temp.bal() returns numeric language sql as $$ select (public.razom_client_account(current_setting('t.c')::uuid) ->> 'credit_balance')::numeric $$;
create function pg_temp.cpn() returns numeric language sql as $$ select (public.razom_client_account(current_setting('t.c')::uuid) ->> 'coupon_balance')::numeric $$;
create function pg_temp.acc(p text) returns public.order_accounts language sql as $$ select * from public.order_accounts where order_id = p $$;
grant execute on all functions in schema pg_temp to authenticated;

set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
-- Vorauszahlung: Verlauf mit Stand nach jeder Buchung
select pg_temp.t('+20 € Vorauszahlung', (public.crm_prepay_add(current_setting('t.c')::uuid, 20, 'Barzahlung', 'Anzahlung für Februar') ->> 'balance')::numeric = 20);
select pg_temp.t('Rückgabe höchstens das Guthaben', public.crm_prepay_add(current_setting('t.c')::uuid, -21, 'Barzahlung', '') ->> 'reason' = 'credit_low');
select pg_temp.t('Zahlungsart Pflicht', public.crm_prepay_add(current_setting('t.c')::uuid, 5, 'Guthaben', '') ->> 'reason' = 'method');
select public.razom_ws_save('g1', '{"items":[{"title":"Termin","qty":1,"unit_price":30}],"buyer":{"name":"Klara Konto","address":""}}');
select public.razom_ws_credit_use('g1', 10);
select pg_temp.t('Guthaben als Zahlung, Stand 10', pg_temp.bal() = 10 and (pg_temp.acc('g1')).paid_sum = 10 and (pg_temp.acc('g1')).remaining_sum = 20 and (pg_temp.acc('g1')).payment_method = 'Guthaben');
select pg_temp.t('Verlauf: +20 → 20, −10 → 10', (select jsonb_agg(jsonb_build_array(x ->> 'type', (x ->> 'amount')::numeric, (x ->> 'after')::numeric)) = '[["prepayment_use",-10.00,10.00],["prepayment_in",20.00,20.00]]' from jsonb_array_elements(public.razom_client_account(current_setting('t.c')::uuid) -> 'tx') x));
select pg_temp.t('Kunde sieht den Endbetrag 20', (select (estimate_breakdown ->> 'total')::numeric = 20 and (estimate_breakdown -> 'credit' ->> 'own')::numeric = 10 and estimate_min = 20 and credit_applied_eur = 10 from public.orders where id = 'g1'));
select pg_temp.err('mehr als das Guthaben', 'RAZOM_WS:credit_low', $q$select public.razom_ws_credit_use('g1', 11)$q$);
select pg_temp.err('mehr als offen', 'RAZOM_WS:overpaid', $q$select public.razom_ws_credit_use('g1', 21)$q$);
select pg_temp.err('Guthaben nicht als freie Zahlungsart', 'RAZOM_WS:method', $q$select public.razom_ws_pay_add('g1', 5, 'Guthaben', current_date)$q$);

-- Überzahlung: 25 € auf 20 € Rest
select pg_temp.err('Überschuss braucht eine Entscheidung', 'RAZOM_WS:overpaid', $q$select public.razom_ws_pay_add('g1', 25, 'Barzahlung', public.invoice_berlin_today())$q$);
select public.razom_ws_pay_add('g1', 25, 'Barzahlung', public.invoice_berlin_today(), '', 'tip');
select pg_temp.t('Trinkgeld 5: bezahlt, Guthaben unverändert', (pg_temp.acc('g1')).payment_status = 'paid' and (pg_temp.acc('g1')).paid_sum = 30 and (pg_temp.acc('g1')).tip_sum = 5 and (pg_temp.acc('g1')).remaining_sum = 0 and pg_temp.bal() = 10);
select pg_temp.t('im Voraus bezahlt: Auftrag bleibt geplant', (select status = 'angenommen' and pay_mark = 'bezahlt' and paid_method = 'gemischt' from public.orders where id = 'g1'));
select pg_temp.t('Quittung ohne Trinkgeld', (select (x ->> 'total')::numeric = 30 and (x -> 'snapshot_json' ->> 'paid')::numeric = 30 and (select sum((p ->> 'amount')::numeric) = 30 and not bool_or(p ? 'tip') from jsonb_array_elements(x -> 'snapshot_json' -> 'payments') p) from public.razom_ws_issue('g1', 'QU', '{"business_name":"R","address":"Weg 1","vat_id":"DE455689406"}') x));

-- Gutschein in Teilen
select set_config('t.k', public.crm_coupon_grant(current_setting('t.c')::uuid, 'День рождения', 20, 25, public.invoice_berlin_today() + 90) ->> 'id', false);
select pg_temp.t('Gutschein 20, Mindestauftrag 25', (select initial_amount = 20 and remaining_amount = 20 and min_order_amount = 25 and status = 'active' from public.client_coupons where id = current_setting('t.k')::uuid) and pg_temp.cpn() = 20);
select public.razom_ws_save('g2', '{"items":[{"title":"Termin","qty":1,"unit_price":40}]}');
select public.razom_ws_coupon('g2', current_setting('t.k')::uuid, 10);
select pg_temp.t('10 von 20: Rest 10, weiter aktiv', (select remaining_amount = 10 and status = 'active' from public.client_coupons where id = current_setting('t.k')::uuid) and (pg_temp.acc('g2')).total = 30 and (pg_temp.acc('g2')).coupon_sum = 10 and pg_temp.cpn() = 10);
select public.razom_ws_coupon('g2', current_setting('t.k')::uuid, 15);
select pg_temp.t('auf 15 geändert, nicht addiert', (select remaining_amount = 5 from public.client_coupons where id = current_setting('t.k')::uuid) and (pg_temp.acc('g2')).total = 25);
select pg_temp.t('Verlauf Gutschein: Stand 20, 10, 5', (select array_agg((x ->> 'after')::numeric order by (x ->> 'id')::bigint) = array[20, 10, 5]::numeric[] from jsonb_array_elements(public.razom_client_account(current_setting('t.c')::uuid) -> 'tx') x where x ->> 'account' = 'coupon'));
select pg_temp.err('mehr als der Rest', 'RAZOM_WS:coupon_limit', format('select public.razom_ws_coupon(''g2'', %L, 21)', current_setting('t.k')));
select pg_temp.err('Summe unter Mindestauftrag', 'RAZOM_WS:coupon_min', $q$select public.razom_ws_save('g2', '{"items":[{"title":"Termin","qty":1,"unit_price":24}]}')$q$);
select public.razom_ws_save('g3', '{"items":[{"title":"Anruf","qty":1,"unit_price":20}]}');
select pg_temp.err('Auftrag 20 unter Mindestauftrag 25', 'RAZOM_WS:coupon_min', format('select public.razom_ws_coupon(''g3'', %L, 5)', current_setting('t.k')));
select pg_temp.t('Ablehnung hat nichts gebucht', (select remaining_amount = 5 from public.client_coupons where id = current_setting('t.k')::uuid) and (pg_temp.acc('g3')).coupon_sum = 0);
select set_config('t.re', public.razom_ws_issue('g2', 'RE', '{"business_name":"R","address":"Weg 1","vat_id":"DE455689406"}') ->> 'id', false);
select pg_temp.t('Beleg: Rabatt / Gutschein 15, Summe 25', (select total = 25 and discount = 15 and (snapshot_json ->> 'coupon')::numeric = 15 and snapshot_json ->> 'coupon_title' = 'День рождения' from public.documents where id = current_setting('t.re')::uuid)
  and (select sum(l.line_net) = max(i.net_total) and bool_or(l.name = 'Rabatt / Gutschein') from public.documents d join public.invoices i on i.id = d.invoice_id join public.invoice_lines l on l.invoice_id = i.id where d.id = current_setting('t.re')::uuid));
select pg_temp.err('nach der Rechnung gesperrt', 'RAZOM_WS:locked', format('select public.razom_ws_coupon(''g2'', %L, 0)', current_setting('t.k')));
select pg_temp.t('auch das Preisfenster ist gesperrt', public.crm_order_credit('g2', 40, 0) ->> 'reason' = 'doc_locked');
select public.razom_ws_credit_use('g2', 10);
select pg_temp.t('Guthaben auf offene Rechnung', (pg_temp.acc('g2')).remaining_sum = 15 and pg_temp.bal() = 0);
select public.razom_ws_pay_del((select id from public.order_payments where order_id = 'g2' and method = 'Guthaben' and deleted_at is null));
select pg_temp.t('Zahlung gelöscht: Guthaben zurück', pg_temp.bal() = 10 and (pg_temp.acc('g2')).paid_sum = 0 and (select credit_applied_eur = 15 from public.orders where id = 'g2'));
select pg_temp.err('nicht zweimal zurück', 'RAZOM_WS:not_found', format('select public.razom_ws_pay_del(%L)', (select id from public.order_payments where order_id = 'g2' and method = 'Guthaben' limit 1)));
select public.razom_ws_storno(current_setting('t.re')::uuid, '');
select public.razom_ws_coupon('g2', current_setting('t.k')::uuid, 20);
select pg_temp.t('nach Storno wieder änderbar, Rest 0 = verbraucht', (select remaining_amount = 0 and status = 'used' from public.client_coupons where id = current_setting('t.k')::uuid) and (pg_temp.acc('g2')).total = 20);
select public.razom_ws_credit_use('g2', 5);
update public.orders set status = 'storniert' where id = 'g2';
select pg_temp.t('Auftrag storniert: Gutschein und Guthaben zurück', (select remaining_amount = 20 and status = 'active' from public.client_coupons where id = current_setting('t.k')::uuid) and pg_temp.bal() = 10 and (pg_temp.acc('g2')).paid_sum = 0 and (pg_temp.acc('g2')).coupon_sum = 0
  and (select credit_applied_eur = 0 from public.orders where id = 'g2'));
select pg_temp.err('storniert: nichts mehr einlösen', 'RAZOM_WS:order_cancelled', $q$select public.razom_ws_credit_use('g2', 1)$q$);

-- Gutschein deckt alles
select set_config('t.k2', public.crm_coupon_grant(current_setting('t.c')::uuid, 'Geschenk', 50) ->> 'id', false);
select public.razom_ws_coupon('g3', current_setting('t.k2')::uuid, 20);
select pg_temp.t('0 € offen = bezahlt', (pg_temp.acc('g3')).payment_status = 'paid' and (select pay_mark = 'bezahlt' and paid_method is null from public.orders where id = 'g3'));
select pg_temp.err('kein Beleg über 0 €', 'RAZOM_WS:zero', $q$select public.razom_ws_issue('g3', 'RE')$q$);
select public.razom_ws_coupon('g3', current_setting('t.k2')::uuid, 0);
select pg_temp.t('entfernt: wieder offen', (pg_temp.acc('g3')).payment_status = 'unpaid' and (select remaining_amount = 50 from public.client_coupons where id = current_setting('t.k2')::uuid) and (select pay_mark = 'offen' from public.orders where id = 'g3'));

-- Überschuss als Guthaben, auch ohne App-Konto
select public.razom_ws_save('g4', '{"items":[{"title":"Termin","qty":1,"unit_price":30}]}');
select public.razom_ws_pay_add('g4', 35, 'Banküberweisung', public.invoice_berlin_today(), '', 'credit');
select pg_temp.t('5 € Guthaben auf der Kundenkarte', (public.razom_client_account('00000000-0000-0000-0000-0000001450c2') ->> 'credit_balance')::numeric = 5 and (pg_temp.acc('g4')).paid_sum = 30 and (pg_temp.acc('g4')).tip_sum = 0
  and (select x ->> 'type' = 'prepayment_in' and x ->> 'order_id' = 'g4' and (x ->> 'after')::numeric = 5 from jsonb_array_elements(public.razom_client_account('00000000-0000-0000-0000-0000001450c2') -> 'tx') x));
select public.crm_prepay_add('00000000-0000-0000-0000-0000001450c2', -5, 'Barzahlung', 'zurück');
select pg_temp.err('Überschuss schon ausgegeben', 'RAZOM_WS:credit_spent', format('select public.razom_ws_pay_del(%L)', (select id from public.order_payments where order_id = 'g4')));
select public.crm_prepay_add('00000000-0000-0000-0000-0000001450c2', 5, 'Barzahlung', '');
select public.razom_ws_pay_del((select id from public.order_payments where order_id = 'g4'));
select pg_temp.t('Zahlung gelöscht: Überschuss vom Guthaben weg', (public.razom_client_account('00000000-0000-0000-0000-0000001450c2') ->> 'credit_balance')::numeric = 0);

-- Preisfenster (Teil 115) und Zahlungsfenster zeigen dasselbe
select pg_temp.t('Preisfenster: 50 €, 20 vom Konto', (select (x ->> 'ok')::boolean and (x ->> 'gift')::numeric = 20 and (x ->> 'own')::numeric = 0 from public.crm_order_credit('g5', 50, 20) x));
select public.razom_ws_save('g5', '{"items":[{"title":"Termin","qty":1,"unit_price":50}]}');
select pg_temp.t('Zahlungsfenster kennt den Gutschein sofort', (pg_temp.acc('g5')).coupon_sum = 20 and (pg_temp.acc('g5')).total = 30);
select public.razom_ws_pay_add('g5', 25, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('schon bar Bezahltes wird nicht noch einmal abgebucht', (public.crm_order_credit('g5', 50, 0, true) ->> 'own_max')::numeric = 0);

-- Einnahmen: Guthaben zählt beim Einzahlen, nicht beim Einlösen
select pg_temp.t('Einnahmen: 45 + Trinkgeld 5 + Vorauszahlung 20 = 70', (select (x ->> 'received')::numeric = 45 and (x ->> 'tips')::numeric = 5 and (x ->> 'prepay')::numeric = 20 and (x ->> 'total')::numeric = 70 and (x ->> 'used')::numeric = 10 from public.razom_income(public.invoice_berlin_today(), public.invoice_berlin_today()) x));
select pg_temp.t('Super-Analytik kennt Trinkgeld', (public.razom_analytics(now() - interval '7 days', now()) ->> 'tips')::numeric = 5);
select pg_temp.t('Übersicht mit Trinkgeld', (public.razom_ws_overview() -> 'accounts' -> 'g1' ->> 'tip')::numeric = 5);

-- Rechte
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000145001';
select pg_temp.t('Kundin sieht ihr Konto, fremde Karte wird ignoriert', (public.razom_client_account('00000000-0000-0000-0000-0000001450c2') ->> 'client_id') = current_setting('t.c'));
select pg_temp.t('Kundin sieht nur eigene Buchungen', (select count(*) > 5 and bool_and(client_id = current_setting('t.c')::uuid) from public.client_balance_transactions));
select pg_temp.t('Kundin sieht nur eigene Gutscheine', (select count(*) = 2 from public.client_coupons));
select pg_temp.t('Kundin bucht nichts', public.crm_prepay_add(current_setting('t.c')::uuid, 5, 'Barzahlung', '') ->> 'reason' = 'admin' and public.crm_coupon_grant(current_setting('t.c')::uuid, 'xx', 5) ->> 'reason' = 'admin');
select pg_temp.err('Kundin löst nichts im Auftrag ein', 'RAZOM_WS:credit_admin', $q$select public.razom_ws_credit_use('g3', 1)$q$);
select pg_temp.err('Verlauf nicht beschreibbar', '', $q$insert into public.client_balance_transactions (amount) values (1)$q$);
update public.client_coupons set spent_eur = 0, amount_eur = 999;
update public.profiles set balance_eur = 999 where id = auth.uid();
select pg_temp.t('Beträge nicht änderbar', (select max(amount_eur) = 50 from public.client_coupons) and (select balance_eur = 10 from public.profiles where id = auth.uid()));
select pg_temp.err('Geldfunktion nicht aufrufbar', 'permission denied', $q$select public.razom_client_money(current_setting('t.c')::uuid, 5, 'prepay')$q$);
select pg_temp.err('Einnahmen nur für Dolmetscher und Admin', 'RAZOM_WS:access', 'select public.razom_income(current_date, current_date)');
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.t('fremder Kunde sieht nichts davon', (select count(*) = 0 from public.client_balance_transactions where client_id = current_setting('t.c')::uuid) and (select count(*) = 0 from public.client_coupons where client_id = current_setting('t.c')::uuid));
-- Dolmetscher: Trinkgeld ja, Guthaben von RAZOM nein
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139001';
select public.razom_ws_pay_add('b2', 3, 'Barzahlung', public.invoice_berlin_today(), '', 'tip');
select pg_temp.t('Dolmetscher: Trinkgeld nach der Quittung', (select tip_sum = 3 and paid_sum = 20 from public.order_accounts where order_id = 'b2') and (public.razom_income(public.invoice_berlin_today(), public.invoice_berlin_today()) ->> 'tips')::numeric = 3);
select pg_temp.err('Dolmetscher: kein Guthaben', 'RAZOM_WS:credit_admin', $q$select public.razom_ws_pay_add('b2', 3, 'Barzahlung', public.invoice_berlin_today(), '', 'credit')$q$);
set role anon; reset request.jwt.claim.sub;
select pg_temp.err('anon: kein Konto', 'permission denied', 'select public.razom_client_account()');
select pg_temp.err('anon: kein Verlauf', 'permission denied', 'select * from public.client_balance_transactions');
reset role;
-- Kontostand und Verlauf stimmen überall überein
select pg_temp.t('letzter Stand im Verlauf = Guthaben', (select x.balance_after = public.razom_client_credit(current_setting('t.c')::uuid) from public.client_balance_transactions x where client_id = current_setting('t.c')::uuid and account = 'prepayment' order by id desc limit 1));
select pg_temp.t('letzter Stand im Verlauf = Restwert der Gutscheine', (select x.balance_after = (select sum(remaining_amount) from public.client_coupons where client_id = current_setting('t.c')::uuid) from public.client_balance_transactions x where client_id = current_setting('t.c')::uuid and account = 'coupon' order by id desc limit 1));
