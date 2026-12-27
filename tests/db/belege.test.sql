-- RAZOM · Teil 139: Belege, Teilzahlungen, Mahnungen. Läuft nach security.test.sql in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   139 %', label; else raise exception 'FAIL 139 %', label; end if; end $$;
-- erwartet genau diesen Fehler
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   139 % (%)', label, left(sqlerrm, 60); return; end if;
    raise exception 'FAIL 139 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 139 %: kein Fehler', label;
end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
select set_config('t.y', extract(year from public.invoice_berlin_today())::text, false);
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000139001', 't1@x.de'), ('00000000-0000-0000-0000-000000139002', 't2@x.de'), ('00000000-0000-0000-0000-000000139003', 'k@x.de');
insert into public.profiles (id, email, full_name, role, address, is_verified) values
  ('00000000-0000-0000-0000-000000139001', 't1@x.de', 'Tamara Test', 'translator', 'Musterweg 1, 71638 Ludwigsburg', true),
  ('00000000-0000-0000-0000-000000139002', 't2@x.de', 'Tilo Test', 'translator', 'Musterweg 2, 71638 Ludwigsburg', true),
  ('00000000-0000-0000-0000-000000139003', 'k@x.de', 'Kira Kundin', 'client', '', false);
update public.profiles set role = 'translator', is_verified = true, has_tax_number = true, tax_verified = true, tax_number = '71/123/45678', is_kleinunternehmer = true where id::text like '%13900_' and full_name like 'T%';
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, translator_id, status, client_name, order_date) values
  ('b1', '00000000-0000-0000-0000-000000139003', '00000000-0000-0000-0000-000000139001', 'angenommen', 'Kira Kundin', '2026-12-20'),
  ('b2', '00000000-0000-0000-0000-000000139003', '00000000-0000-0000-0000-000000139001', 'angenommen', 'Kira Kundin', '2026-12-21'),
  ('b3', '00000000-0000-0000-0000-000000139003', null, 'offen', 'Kira Kundin', '2026-12-22');
update public.orders set translator_id = '00000000-0000-0000-0000-000000139001', status = 'angenommen' where id in ('b1', 'b2');
update public.orders set translator_id = null, status = 'offen' where id = 'b3';
select set_config('razom.trusted', '', false);

-- Rechte
set role anon; reset request.jwt.claim.sub;
select pg_temp.err('anon liest keine Belege', 'permission denied', 'select * from public.documents');
select pg_temp.err('anon ruft nichts auf', 'permission denied', $q$select public.razom_ws_order('b1')$q$);
reset role;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139003';
select pg_temp.err('Kundin: kein Zugriff', 'RAZOM_WS:access', $q$select public.razom_ws_order('b1')$q$);
select pg_temp.err('Kundin trägt keine Zahlung ein', 'RAZOM_WS:access', $q$select public.razom_ws_pay_add('b1', 10, 'PayPal', current_date)$q$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139002';
select pg_temp.err('fremder Dolmetscher: kein Zugriff', 'RAZOM_WS:access', $q$select public.razom_ws_save('b1', '{"items":[{"title":"x","qty":1,"unit_price":1}]}')$q$);

-- Positionen
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139001';
select public.razom_ws_save('b1', '{"items":[{"title":"Begleitung","qty":"2,5","unit":"hour","unit_price":"30"},{"title":"Fahrt","qty":20,"unit":"km","unit_price":0.3}],"discount":5}');
select pg_temp.t('Summe 81 − 5 = 76', (select subtotal = 81 and total = 76 and remaining_sum = 76 and payment_status = 'unpaid' from public.order_accounts where order_id = 'b1'));
select pg_temp.err('Rabatt größer als Summe', 'RAZOM_WS:discount', $q$select public.razom_ws_save('b1', '{"discount":100}')$q$);
select pg_temp.err('Menge 0', 'RAZOM_WS:items', $q$select public.razom_ws_save('b1', '{"items":[{"title":"x","qty":0,"unit_price":1}]}')$q$);
select pg_temp.err('direktes Schreiben gesperrt', 'permission denied', $q$update public.order_accounts set paid_sum = 1000$q$);
select pg_temp.err('direkte Zahlung gesperrt', 'permission denied', $q$insert into public.order_payments (owner_id, order_id, amount, method, paid_at) values (auth.uid(), 'b1', 1, 'PayPal', current_date)$q$);

-- Startnummer: Anschluss an AppSheet, auch nach Tippfehler korrigierbar
select public.razom_ws_series('RE', current_setting('t.y')::int, 500);
select public.razom_ws_series('RE', current_setting('t.y')::int, 188);
select pg_temp.err('Quittung erst nach voller Zahlung', 'RAZOM_WS:not_paid', $q$select public.razom_ws_issue('b1', 'QU')$q$);

-- Rechnung ausstellen
select set_config('t.re', public.razom_ws_issue('b1', 'RE', '{}', public.invoice_berlin_today()) ->> 'id', false);
select pg_temp.t('Nummer RE-Jahr-188', (select number = 'RE-' || current_setting('t.y') || '-188' and is_locked from public.documents where id = current_setting('t.re')::uuid));
select pg_temp.t('Ablage Teil 44: gleiche Nummer, § 19, Zeilen = Summe', (select i.number = d.number and i.vat_category = 'E' and i.gross_total = 76 and i.series_no = 188 and i.due_date = d.due_date
   and (select sum(l.line_net) from public.invoice_lines l where l.invoice_id = i.id) = i.net_total from public.documents d join public.invoices i on i.id = d.invoice_id where d.id = current_setting('t.re')::uuid));
select pg_temp.t('Aufgabe im Plan mit Zahlungsziel', (select status = 'plan' and title like 'Prüfen: RE-%' and due_date = public.invoice_berlin_today() from public.tasks where document_id = current_setting('t.re')::uuid));
select pg_temp.err('Positionen gesperrt', 'RAZOM_WS:locked', $q$select public.razom_ws_save('b1', '{"discount":0}')$q$);
select pg_temp.err('zweite Rechnung gesperrt', 'RAZOM_WS:locked', $q$select public.razom_ws_issue('b1', 'RE')$q$);
select pg_temp.err('Startnummer jetzt gesperrt', 'RAZOM_WS:series_locked', $q$select public.razom_ws_series('RE', current_setting('t.y')::int, 5)$q$);
select pg_temp.err('alter Rechnungsweg: Zahlung gesperrt', 'im Auftrag', format('select public.set_invoice_payment(%L, ''bezahlt'')', (select invoice_id from public.documents where id = current_setting('t.re')::uuid)));
select pg_temp.t('alte Vorschau zählt weiter', public.invoice_peek_next('') like 'RE-%-0189');

-- gemischte Teilzahlungen
select pg_temp.err('noch nichts bezahlt: keine Bestätigung', 'RAZOM_WS:not_paid', $q$select public.razom_ws_confirm('b1')$q$);
select public.razom_ws_pay_add('b1', 40, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('teilweise, Barzahlung', (select payment_status = 'partial' and payment_method = 'Barzahlung' and remaining_sum = 36 from public.order_accounts where order_id = 'b1'));
select pg_temp.t('Kunde sieht „nicht bezahlt“', (select pay_mark = 'offen' and paid_confirmed_at is null and paid_method is null from public.orders where id = 'b1'));
select set_config('t.req', public.razom_ws_confirm('b1') ->> 'number', false);
select pg_temp.t('unveränderte Zahlungen: derselbe Beleg', public.razom_ws_confirm('b1') ->> 'number' = current_setting('t.req') and current_setting('t.req') = 'REQ-RE-' || current_setting('t.y') || '-188');
select pg_temp.err('Überzahlung abgelehnt', 'RAZOM_WS:overpaid', $q$select public.razom_ws_pay_add('b1', 36.01, 'PayPal', current_date)$q$);
select pg_temp.err('Zahlung in der Zukunft', 'RAZOM_WS:date', $q$select public.razom_ws_pay_add('b1', 1, 'PayPal', current_date + 3)$q$);
select public.razom_ws_pay_add('b1', 36, 'Kartenzahlung', public.invoice_berlin_today());
select pg_temp.t('bezahlt, Gemischt, Rest 0', (select payment_status = 'paid' and payment_method = 'Gemischt' and remaining_sum = 0 from public.order_accounts where order_id = 'b1'));
select pg_temp.t('Aufgabe automatisch fertig', (select status = 'done' and completed_at is not null from public.tasks where document_id = current_setting('t.re')::uuid));
select pg_temp.t('Ablage: bezahlt', (select i.payment_status = 'bezahlt' and i.payment_method = 'gemischt' from public.invoices i join public.documents d on d.invoice_id = i.id where d.id = current_setting('t.re')::uuid));
select pg_temp.t('Kunde sieht „bezahlt“', (select pay_mark = 'bezahlt' and paid_confirmed_at is not null and paid_method = 'gemischt' from public.orders where id = 'b1'));
select pg_temp.t('zweite Bestätigung zeigt beide Zahlungen', (select x ->> 'number' = current_setting('t.req') || '-2' and jsonb_array_length(x -> 'snapshot_json' -> 'payments') = 2 from public.razom_ws_confirm('b1') x));
select pg_temp.err('bezahlt: keine Mahnung', 'RAZOM_WS:paid', format('select public.razom_ws_remind(%L, ''reminder'', 0, current_date + 7)', current_setting('t.re')));
select public.razom_ws_pay_del((select id from public.order_payments where order_id = 'b1' and method = 'Kartenzahlung'));
select pg_temp.t('Zahlung gelöscht: Aufgabe wieder offen, Zeile bleibt', (select status = 'plan' from public.tasks where document_id = current_setting('t.re')::uuid) and (select count(*) = 2 from public.order_payments where order_id = 'b1'));

-- Mahnung
select pg_temp.err('vor Ablauf keine Mahnung', 'RAZOM_WS:not_overdue', format('select public.razom_ws_remind(%L, ''reminder'', 0, current_date + 7)', current_setting('t.re')));
reset role; update public.tasks set due_date = public.invoice_berlin_today() - 5 where document_id = current_setting('t.re')::uuid; set role authenticated;
select pg_temp.err('Erinnerung bleibt kostenlos', 'RAZOM_WS:fee', format('select public.razom_ws_remind(%L, ''reminder'', 2, current_date + 7)', current_setting('t.re')));
select public.razom_ws_remind(current_setting('t.re')::uuid, 'reminder', 0, public.invoice_berlin_today() + 7);
select pg_temp.t('neue Frist in der Aufgabe, Rechnung unverändert', (select k.due_date = public.invoice_berlin_today() + 7 and d.due_date = public.invoice_berlin_today() and d.total = 76 from public.tasks k join public.documents d on d.id = k.document_id where d.id = current_setting('t.re')::uuid));
reset role; update public.tasks set due_date = public.invoice_berlin_today() - 1 where document_id = current_setting('t.re')::uuid; set role authenticated;
select pg_temp.err('Stufe nicht doppelt', 'RAZOM_WS:level', format('select public.razom_ws_remind(%L, ''reminder'', 0, current_date + 7)', current_setting('t.re')));
select pg_temp.t('Mahnung: 36 + 2,50', (select (x ->> 'total')::numeric = 38.5 and x ->> 'number' like 'MA-RE-%-188-2' from public.razom_ws_remind(current_setting('t.re')::uuid, 'mahnung_1', 2.5, public.invoice_berlin_today() + 7) x));
select public.razom_ws_pay_add('b1', 38.5, 'Banküberweisung', public.invoice_berlin_today());
select pg_temp.t('mit Mahngebühr bezahlt', (select payment_status = 'paid' and remaining_sum = -2.5 from public.order_accounts where order_id = 'b1'));

-- Storno
select pg_temp.err('Storno am Auftrag vorbei gesperrt', 'gehört zu einem Auftrag', format('select public.issue_invoice(jsonb_build_object(''kind'', ''credit_note'', ''client_ref'', ''x1'', ''cancels_invoice_id'', %L, ''net_total'', -76, ''vat_total'', 0, ''gross_total'', -76, ''seller'', ''{"name":"T","address_text":"W","tax_number":"1","kleinunternehmer":true}''::jsonb, ''buyer'', ''{"name":"K"}''::jsonb))', (select invoice_id from public.documents where id = current_setting('t.re')::uuid)));
select pg_temp.t('Storno ST-RE, −76, verknüpft', (select x ->> 'number' = 'ST-RE-' || current_setting('t.y') || '-188' and (x ->> 'total')::numeric = -76 and x ->> 'related_document_id' = current_setting('t.re') from public.razom_ws_storno(current_setting('t.re')::uuid, 'Falscher Preis') x));
select pg_temp.err('kein zweites Storno', 'RAZOM_WS:cancelled', format('select public.razom_ws_storno(%L)', current_setting('t.re')));
select pg_temp.t('Storno in der Ablage', (select kind = 'credit_note' and gross_total = -76 and series_no is null from public.invoices where number = 'ST-RE-' || current_setting('t.y') || '-188'));
select public.razom_ws_save('b1', '{"items":[{"title":"Begleitung","qty":3,"unit":"hour","unit_price":119}],"discount":0,"small_business":false,"service_date":"2026-12-20"}');
select pg_temp.err('ab 250 € Anschrift Pflicht', 'RAZOM_WS:buyer_address', $q$select public.razom_ws_issue('b1', 'RE')$q$);
select public.razom_ws_save('b1', '{"buyer":{"name":"Kira Kundin","address":"Kundenweg 3, 70173 Stuttgart"}}');
select pg_temp.t('neue Rechnung: nächste Nummer, 19 % enthalten', (select x ->> 'number' = 'RE-' || current_setting('t.y') || '-189' and (x -> 'snapshot_json' ->> 'net')::numeric = 300 and (x -> 'snapshot_json' ->> 'vat')::numeric = 57 from public.razom_ws_issue('b1', 'RE') x));
select pg_temp.t('offene Rechnungen zählbar', public.razom_open_documents('00000000-0000-0000-0000-000000139001') = 1);

-- Quittung ohne Rechnung
select public.razom_ws_save('b2', '{"items":[{"title":"Anruf","qty":1,"unit_price":20}]}');
select public.razom_ws_pay_add('b2', 20, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('Quittung QU-…-001, eigener Kreis', (select x ->> 'number' = 'QU-' || current_setting('t.y') || '-001' from public.razom_ws_issue('b2', 'QU') x));
select pg_temp.err('quittierte Zahlung bleibt', 'RAZOM_WS:receipt_issued', format('select public.razom_ws_pay_del(%L)', (select id from public.order_payments where order_id = 'b2')));
select pg_temp.t('Übersicht', (select jsonb_array_length(x -> 'tasks') = 2 and x -> 'accounts' -> 'b2' ->> 'st' = 'paid' from public.razom_ws_overview() x));
select pg_temp.t('nur eine gültige Folge ohne Lücke', (select array_agg(series_no order by series_no) = array[188, 189] from public.invoices where issuer_id = '00000000-0000-0000-0000-000000139001' and series_no is not null));

-- anderer Dolmetscher und Kundin sehen nichts, Admin liest nur
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139002';
select pg_temp.t('fremder Dolmetscher sieht nichts', (select count(*) = 0 from public.documents) and (select count(*) = 0 from public.order_payments) and (select count(*) = 0 from public.tasks));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139003';
select pg_temp.t('Kundin sieht nichts', (select count(*) = 0 from public.documents) and (select count(*) = 0 from public.order_accounts));
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.t('Admin liest fremde Belege, ohne Schreibrecht', (public.razom_ws_order('b1') ->> 'write')::boolean = false and jsonb_array_length(public.razom_ws_order('b1') -> 'documents') >= 5);
select pg_temp.err('Admin bucht nicht im fremden Auftrag', 'RAZOM_WS:access', $q$select public.razom_ws_pay_add('b1', 1, 'PayPal', current_date)$q$);
select pg_temp.t('Admin: eigener, freier Auftrag', (public.razom_ws_order('b3') ->> 'write')::boolean);
select pg_temp.t('Leistungen aus der Preisliste', (select count(*) > 5 from public.services_catalog where base_price > 0));
reset role; reset request.jwt.claim.sub;

-- Unveränderbar auch für den Tabellen-Eigentümer
select pg_temp.err('Beleg nicht änderbar', 'unveränderbar', $q$update public.documents set total = 1 where type = 'RE'$q$);
select pg_temp.err('Beleg nicht löschbar', 'unveränderbar', $q$delete from public.documents where type = 'MA'$q$);
select pg_temp.err('Zahlung nicht änderbar', 'GoBD', $q$update public.order_payments set amount = 1$q$);
-- DSGVO: nicht abgerechnete Empfängerdaten verschwinden mit dem Kunden
insert into public.order_accounts (order_id, owner_id, buyer) values ('b3', '00000000-0000-0000-0000-0000000000ad', '{"name":"Kira"}') on conflict (order_id) do update set buyer = excluded.buyer;
update public.orders set client_name = null where id = 'b3';
select pg_temp.t('Löschung leert den Empfänger', (select buyer = '{}' from public.order_accounts where order_id = 'b3'));
