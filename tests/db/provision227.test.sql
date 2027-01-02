-- RAZOM · Teil 227: Provisionsabrechnung je erledigtem Auftrag. Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
\ir ../../supabase/migrations/20270101100227_teil227_provisionsabrechnung.sql
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   227 %', label; else raise exception 'FAIL 227 %', label; end if; end $$;
create function pg_temp.st(o text) returns public.fee_statements language sql security definer as $$ select * from public.fee_statements where order_id = o order by rev desc limit 1 $$;
create function pg_temp.u(n int) returns uuid language sql as $$ select ('00000000-0000-0000-0000-00000022700' || n)::uuid $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) select pg_temp.u(i), 't227' || i || '@x.de' from generate_series(1, 4) i;
insert into public.profiles (id, email, full_name, role, gdpr_consent, city, postal_code, street, house_number)
  select pg_temp.u(i), 't227' || i || '@x.de', 'Person ' || i, case when i = 3 then 'client' else 'translator' end, true, 'Stuttgart', '70173', 'Weg', i::text from generate_series(1, 4) i;
update public.platform_settings set fee_statements_from = now() - interval '1 hour', launch_promo_zero_fee = true, commission_flat_pct = 0, default_translator_id = pg_temp.u(4);
insert into public.orders (id, client_id, translator_id, status, agreed_price, order_date) select 'o227' || k, pg_temp.u(3), pg_temp.u(tr), 'angenommen', pr, current_date
  from (values ('a', 1, 50), ('b', 1, 80), ('c', 1, null), ('d', 4, 60), ('e', 2, 40), ('f', 1, 30)) v(k, tr, pr);
select pg_temp.t('Angenommen: noch keine Abrechnung', (select count(*) from public.fee_statements where order_id like 'o227%') = 0);
update public.orders set status = 'abgeschlossen' where id in ('o227a', 'o227d');
select pg_temp.t('Erledigt: Abrechnung über 0,00 € mit Startaktion', (select (fee_eur, gross_eur, promo, rev, translator_id) = (0::numeric, 50::numeric, true, 1, pg_temp.u(1)) from pg_temp.st('o227a')) and (pg_temp.st('o227a')).number ~ '^PA-\d{4}-\d{4}$' and (pg_temp.st('o227a')).recipient ->> 'name' = 'Person 1' and (pg_temp.st('o227a')).seller ->> 'name' <> '');
select pg_temp.t('Eigene Aufträge von RAZOM: keine', (pg_temp.st('o227d')).id is null);
update public.orders set status = 'bezahlt' where id = 'o227a'; update public.orders set status = 'bezahlt' where id = 'o227a';
select pg_temp.t('Bezahlt danach: keine zweite', (select count(*) from public.fee_statements where order_id = 'o227a') = 1);
update public.orders set status = 'abgeschlossen' where id = 'o227b';
select pg_temp.t('Nummern lückenlos', right((pg_temp.st('o227b')).number, 4)::int = right((pg_temp.st('o227a')).number, 4)::int + 1);
update public.orders set agreed_price = 90 where id = 'o227b';
select pg_temp.t('Preis geändert: neue Abrechnung ersetzt die alte', (pg_temp.st('o227b')).rev = 2 and (pg_temp.st('o227b')).gross_eur = 90 and (pg_temp.st('o227b')).replaces = (select number from public.fee_statements where order_id = 'o227b' and rev = 1));
update public.orders set status = 'abgeschlossen', completed_at = now() where id = 'o227c';
select pg_temp.t('Preis offen: wartet', (pg_temp.st('o227c')).id is null);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000227001';
select public.issue_invoice(jsonb_build_object('kind', 'invoice', 'client_ref', 'x227', 'order_id', 'o227c', 'service_date', current_date, 'seller', jsonb_build_object('name', 'Person 1', 'address_text', 'Weg 1, 70173 Stuttgart', 'tax_number', '71/227/00001', 'kleinunternehmer', true),
  'buyer', jsonb_build_object('name', 'Kunde'), 'vat_category', 'E', 'vat_rate', 0, 'vat_exemption_reason', '§ 19', 'net_total', 35, 'vat_total', 0, 'gross_total', 35, 'payment_status', 'offen',
  'lines', jsonb_build_array(jsonb_build_object('line_no', 1, 'name', 'Dolmetschen', 'quantity', 1, 'unit_code', 'C62', 'unit_price', 35, 'line_net', 35)))) is not null;
select pg_temp.t('… bis zur Rechnung, mit deren Nummer', (pg_temp.st('o227c')).gross_eur = 35 and (pg_temp.st('o227c')).invoice_number = (select number from public.invoices where order_id = 'o227c'));
select public.issue_invoice(jsonb_build_object('kind', 'invoice', 'client_ref', 'x227b', 'order_id', 'o227a', 'service_date', current_date, 'seller', jsonb_build_object('name', 'Person 1', 'address_text', 'Weg 1, 70173 Stuttgart', 'tax_number', '71/227/00001', 'kleinunternehmer', true),
  'buyer', jsonb_build_object('name', 'Kunde'), 'vat_category', 'E', 'vat_rate', 0, 'vat_exemption_reason', '§ 19', 'net_total', 50, 'vat_total', 0, 'gross_total', 50, 'payment_status', 'offen',
  'lines', jsonb_build_array(jsonb_build_object('line_no', 1, 'name', 'Dolmetschen', 'quantity', 1, 'unit_code', 'C62', 'unit_price', 50, 'line_net', 50)))) is not null;
select pg_temp.t('Rechnung erst nach dem Abschluss: nur der Verweis kommt dazu', (select count(*) from public.fee_statements where order_id = 'o227a') = 1 and (pg_temp.st('o227a')).invoice_number = (select number from public.invoices where order_id = 'o227a'));
select pg_temp.t('Dolmetscher sieht nur eigene', (select count(*) from public.fee_statements) = 4 and not exists (select 1 from public.fee_statements where translator_id <> auth.uid()));
do $$ begin
  begin insert into public.fee_statements (translator_id, order_id, number, issued_on, gross_eur, fee_percent, fee_eur, seller, recipient) values (auth.uid(), 'x', 'PA-1', current_date, 1, 0, 0, '{}', '{}'); raise exception 'FAIL 227 schreiben'; exception when insufficient_privilege then null; end;
  begin update public.fee_statements set gross_eur = 1; raise exception 'FAIL 227 ändern'; exception when insufficient_privilege then null; end;
  begin perform public.razom_fee_statement('o227a', true); raise exception 'FAIL 227 Funktion'; exception when insufficient_privilege then null; end;
end $$;
select pg_temp.t('Datenkopie enthält die Abrechnungen', jsonb_array_length(public.razom_settings_export() #> '{data,fee_statements}') = 4);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000227003';
select pg_temp.t('Kunde sieht keine', (select count(*) from public.fee_statements) = 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000227002';
select pg_temp.t('Anderer Dolmetscher sieht keine', (select count(*) from public.fee_statements) = 0);
reset role; reset request.jwt.claim.sub;
set role anon;
do $$ begin perform 1 from public.fee_statements; raise exception 'FAIL 227 Gast'; exception when insufficient_privilege then null; end $$;
reset role;
update public.platform_settings set launch_promo_zero_fee = false, commission_flat_pct = 10;
update public.orders set status = 'abgeschlossen' where id = 'o227e';
select pg_temp.t('Später mit 10 %: 4 €, keine Startaktion', (select (fee_eur, fee_percent, promo) = (4::numeric, 10::numeric, false) from pg_temp.st('o227e')));
update public.platform_settings set fee_statements_from = null;
update public.orders set status = 'abgeschlossen' where id = 'o227f';
update public.platform_settings set fee_statements_from = now();
update public.orders set agreed_price = 31 where id = 'o227f';
select pg_temp.t('Ausgeschaltet oder vor dem Start erledigt: keine', (pg_temp.st('o227f')).id is null);
select pg_temp.t('Kontolöschung: Abrechnungen bleiben und stehen in der Bestätigung', (select (x ->> 'n')::int = 1 from jsonb_array_elements(public.razom_erase_with_receipt(pg_temp.u(2), 'self') #> '{receipt,kept}') x where x ->> 'k' = 'invoices') and (pg_temp.st('o227e')).id is not null);
rollback;
