-- RAZOM · Teil 230: Beleg als PDF, E-Mail, Link. Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
\ir ../../supabase/migrations/20270101100230_teil230_quittung_pdf_mail.sql
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   230 %', label; else raise exception 'FAIL 230 %', label; end if; end $$;
create function pg_temp.u(n int) returns uuid language sql as $$ select ('00000000-0000-0000-0000-00000023000' || n)::uuid $$;
create function pg_temp.r(o text) returns public.order_receipts language sql security definer as $$ select * from public.order_receipts where order_id = o limit 1 $$;
create function pg_temp.i(o text) returns uuid language sql security definer as $$ select id from public.invoices where order_id = o and kind <> 'credit_note' limit 1 $$;
create function pg_temp.issue(o text, mail text, paid text default 'offen') returns text language sql as $$
  select public.issue_invoice(jsonb_build_object('kind', 'invoice', 'client_ref', 'x' || o || coalesce(auth.uid()::text, ''), 'order_id', o, 'service_date', current_date, 'seller', jsonb_build_object('name', 'Person 1', 'address_text', 'Weg 1, 70173 Stuttgart', 'tax_number', '71/230/00001', 'kleinunternehmer', true),
    'buyer', jsonb_build_object('name', 'Kunde', 'email', mail), 'vat_category', 'E', 'vat_rate', 0, 'vat_exemption_reason', '§ 19', 'net_total', 35, 'vat_total', 0, 'gross_total', 35, 'payment_status', paid,
    'lines', jsonb_build_array(jsonb_build_object('line_no', 1, 'name', 'Dolmetschen', 'quantity', 1, 'unit_code', 'C62', 'unit_price', 35, 'line_net', 35))))::text $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
select pg_temp.t('Echte Adressen', public.razom_mail_real('anna@gmail.com') and not public.razom_mail_real('tg-123-ab@telegram.razom.invalid') and not public.razom_mail_real('tg_5551@mail.com') and not public.razom_mail_real('') and not public.razom_mail_real(null) and not public.razom_mail_real('a@b'));
insert into auth.users (id, email) select pg_temp.u(i), 't230' || i || '@x.de' from generate_series(1, 5) i;
insert into public.profiles (id, email, full_name, role, gdpr_consent, city, postal_code, street, house_number)
  select pg_temp.u(i), case i when 4 then 'tg-777-ab@telegram.razom.invalid' else 't230' || i || '@x.de' end, 'Person ' || i, case when i in (3, 4) then 'client' else 'translator' end, true, 'Stuttgart', '70173', 'Weg', i::text from generate_series(1, 5) i;
insert into public.orders (id, client_id, client_name, translator_id, status, agreed_price, order_date) values
  ('o230a', pg_temp.u(3), 'Kunde', pg_temp.u(1), 'angenommen', 35, current_date), ('o230b', pg_temp.u(4), 'Kunde', pg_temp.u(1), 'angenommen', 35, current_date), ('o230c', pg_temp.u(3), 'Kunde', pg_temp.u(2), 'angenommen', 35, current_date);
set role authenticated; select set_config('request.jwt.claim.sub', pg_temp.u(1)::text, true);
select pg_temp.issue('o230a', '') is not null, pg_temp.issue('o230b', '') is not null, pg_temp.issue('o230c', '') is not null, pg_temp.issue('o230own', 'eigen@kunde.de', 'bezahlt') is not null;
select pg_temp.t('Echte Adresse: vorgemerkt', (pg_temp.r('o230a')).mail_status = 'queued' and (pg_temp.r('o230a')).share_token is null);
select pg_temp.t('Nur technische Telegram-Adresse: keine E-Mail', (pg_temp.r('o230b')).mail_status = 'no_email');
select pg_temp.t('Eigener Kunde: Adresse aus der Rechnung', (pg_temp.r('o230own')).mail_status = 'queued');
create temp table a as select x from jsonb_array_elements(public.razom_receipts() -> 'rows') x;
select pg_temp.t('Dolmetscher sieht seine 4, Adresse des Kunden nur verdeckt', (select count(*) = 4 from a) and (select x ->> 'mail' = 't…@x.de' and x ->> 'to' = 't…@x.de' and (x ->> 'has_email')::boolean from a where x ->> 'order_id' = 'o230a') and (select x ->> 'mail' = 'eigen@kunde.de' from a where x ->> 'order_id' = 'o230own'));
select pg_temp.t('Link: 64 Zeichen, beim zweiten Mal derselbe', public.razom_receipt_link(pg_temp.i('o230a')) ->> 'token' ~ '^[0-9a-f]{64}$' and public.razom_receipt_link(pg_temp.i('o230a')) = public.razom_receipt_link(pg_temp.i('o230a')));
do $$ begin
  begin perform 1 from public.order_receipts; raise exception 'FAIL 230 Tabelle lesen'; exception when insufficient_privilege then null; end;
  begin update public.order_receipts set mail_status = 'sent'; raise exception 'FAIL 230 Tabelle ändern'; exception when insufficient_privilege then null; end;
  begin perform public.razom_receipt_open(pg_temp.i('o230a')); raise exception 'FAIL 230 open'; exception when insufficient_privilege then null; end;
  begin perform public.razom_receipt_token(pg_temp.i('o230a')); raise exception 'FAIL 230 token'; exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub', pg_temp.u(3)::text, true);
select pg_temp.t('Kunde sieht nur den Beleg seines Dolmetschers, nicht die fremde Rechnung mit seiner Auftragsnummer', (select count(*) = 1 and bool_and(x ->> 'order_id' = 'o230a' and x ->> 'role' = 'client' and x ->> 'mail' = 't2303@x.de') from jsonb_array_elements(public.razom_receipts() -> 'rows') x));
select pg_temp.t('Kunde: Link zum eigenen, nicht zum fremden', (public.razom_receipt_link(pg_temp.i('o230a')) ->> 'ok')::boolean and not (public.razom_receipt_link(pg_temp.i('o230c')) ->> 'ok')::boolean);
select pg_temp.t('Datenkopie', jsonb_array_length(public.razom_settings_export() #> '{data,receipts}') = 1);
select set_config('request.jwt.claim.sub', pg_temp.u(5)::text, true);
select pg_temp.t('Fremder sieht nichts', jsonb_array_length(public.razom_receipts() -> 'rows') = 0 and not (public.razom_receipt_link(pg_temp.i('o230a')) ->> 'ok')::boolean);
reset role; set role anon;
do $$ begin
  begin perform public.razom_receipts(); raise exception 'FAIL 230 Gast'; exception when insufficient_privilege then null; end;
  begin perform public.razom_receipt_link(gen_random_uuid()); raise exception 'FAIL 230 Gast Link'; exception when insufficient_privilege then null; end;
end $$;
reset role; select set_config('request.jwt.claim.sub', '', true);
select pg_temp.t('Bot: Zugriff je Person', (public.razom_receipt_open(pg_temp.i('o230a'), pg_temp.u(3)) ->> 'ok')::boolean and not (public.razom_receipt_open(pg_temp.i('o230a'), pg_temp.u(5)) ->> 'ok')::boolean and not (public.razom_receipt_open(pg_temp.i('o230c'), pg_temp.u(3)) ->> 'ok')::boolean);
select pg_temp.t('Bot: Adresse bei fremder Auftragsnummer leer', public.razom_receipt_open(pg_temp.i('o230c')) ->> 'to' is null and public.razom_receipt_open(pg_temp.i('o230a')) ->> 'to' = 't2303@x.de');
select pg_temp.t('Link öffnet genau einen Beleg', public.razom_receipt_open(null, null, (pg_temp.r('o230a')).share_token) #>> '{inv,order_id}' = 'o230a' and public.razom_receipt_open(null, null, repeat('0', 64)) ->> 'reason' = 'link');
update public.order_receipts set link_until = now() - interval '1 day', mail_to = 'x@y.de', mail_at = now() - interval '91 days' where order_id = 'o230a';
select pg_temp.t('Abgelaufener Link gilt nicht', public.razom_receipt_open(null, null, (pg_temp.r('o230a')).share_token) ->> 'reason' = 'link');
select pg_temp.t('Aufräumen: Adresse und Link weg', public.razom_receipt_purge() >= 1 and (pg_temp.r('o230a')).mail_to is null and (pg_temp.r('o230a')).share_token is null);
select public.razom_receipt_token(pg_temp.i('o230a'));
update public.order_receipts set mail_to = 't2303@x.de' where order_id = 'o230a';
update public.orders set client_name = '' where id = 'o230a';
select pg_temp.t('Kunde gelöscht: Link und Adresse weg, E-Mail nicht mehr vorgemerkt, Beleg bleibt', (select (mail_to, share_token) is null and mail_status = 'none' from pg_temp.r('o230a')) and pg_temp.i('o230a') is not null);
select pg_temp.t('Bucket geschlossen', (select not public from storage.buckets where id = 'order-receipts'));
rollback;
