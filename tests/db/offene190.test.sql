-- RAZOM · Teil 190: offene Rechnungen, persönlicher Link, Zuordnung zum Konto, Online-Zahlung. Alle Personen sind erfunden.
\set ON_ERROR_STOP on
-- ältere Tests spielen ihre Migration erneut ein und überschreiben dabei razom_my_data_export
\ir ../../supabase/migrations/20270101100195_teil190_offene_rechnungen.sql
\ir ../../supabase/migrations/20270101100195_teil190_offene_rechnungen.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   190 %', label; else raise exception 'FAIL 190 %', label; end if; end $$;
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   190 % (%)', label, left(sqlerrm, 60); return; end if;
    raise exception 'FAIL 190 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 190 %: kein Fehler', label;
end $$;
grant execute on all functions in schema pg_temp to anon, authenticated, service_role;
create table if not exists auth.identities (user_id uuid, provider text, identity_data jsonb);
reset role; select set_config('request.jwt.claim.sub', '', false);
insert into auth.users (id, email) select ('00000000-0000-0000-0000-0000001900' || n)::uuid, 'u190' || n || '@x.de' from unnest(array['01', '02', '03', '04', '05', '09', '10']) n;
select set_config('razom.trusted', '1', false);
insert into public.profiles (id, email, full_name, role) values
  ('00000000-0000-0000-0000-000000190001', 'u19001@x.de', 'Konto Eins', 'client'), ('00000000-0000-0000-0000-000000190002', 'u19002@x.de', 'Konto Zwei', 'client'),
  ('00000000-0000-0000-0000-000000190003', 'karla@example.org', 'Falsche Karla', 'client'), ('00000000-0000-0000-0000-000000190004', 'u19004@x.de', 'Echte Karla', 'client'),
  ('00000000-0000-0000-0000-000000190005', 'u19005@x.de', 'Telefon Olha', 'client'),
  ('00000000-0000-0000-0000-000000190009', 'u19009@x.de', 'Ada Admin', 'admin'), ('00000000-0000-0000-0000-000000190010', 'u19010@x.de', 'Fremd Dolmetscher', 'translator');
update public.profiles set role = 'admin', is_verified = true where id = '00000000-0000-0000-0000-000000190009';
update public.profiles set role = 'translator', is_verified = true, has_tax_number = true, tax_verified = true, tax_number = '71/123/45681' where id = '00000000-0000-0000-0000-000000190010';
update public.platform_settings set default_translator_id = null;
insert into public.clients (id, full_name, phone, email, open_amount_eur, gdpr_consent) values
  ('00000000-0000-0000-0000-0000001900a1', 'Karla Karte', '+4915119000001', 'karla@example.org', 0, false),
  ('00000000-0000-0000-0000-0000001900a2', 'Olha Karte', '+4915119000002', '', 5, true),
  ('00000000-0000-0000-0000-0000001900a3', 'Otto Offline', '+4915119000003', '', 0, false),
  ('00000000-0000-0000-0000-0000001900a4', 'Ohne Schulden', '+4915119000004', '', 0, false);
insert into public.orders (id, status, client_name, contact_phone, order_date, agreed_price, translator_id) values
  ('d190_1', 'angenommen', 'Karla Karte', '+4915119000001', '2026-12-01', 60, '00000000-0000-0000-0000-000000190009'),
  ('d190_2', 'abgeschlossen', 'Karla Karte', '+4915119000001', '2026-12-02', 40, null),
  ('d190_3', 'abgeschlossen', 'Karla Karte', '+4915119000001', '2026-12-03', 77, '00000000-0000-0000-0000-000000190010'),
  ('d190_4', 'abgeschlossen', 'Neue Nina', '+4915119000099', '2026-12-04', 30, null),
  ('d190_5', 'abgeschlossen', 'Ohne Telefon', null, '2026-12-05', 31, null),
  ('d190_6', 'storniert', 'Karla Karte', '+4915119000001', '2026-12-06', 99, null);
update public.orders set status = case id when 'd190_1' then 'angenommen' when 'd190_6' then 'storniert' else 'abgeschlossen' end, translator_id = case id when 'd190_1' then '00000000-0000-0000-0000-000000190009'::uuid when 'd190_3' then '00000000-0000-0000-0000-000000190010'::uuid end,
       pay_mark = 'offen', contact_phone = case when id = 'd190_5' then null when id = 'd190_4' then '+4915119000099' else '+4915119000001' end, order_date = '2026-12-01' where id in ('d190_1', 'd190_2', 'd190_3', 'd190_4', 'd190_5', 'd190_6');
select set_config('razom.trusted', '', false);

-- ---------- Admin: Liste und Link ----------
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190009';
select public.razom_ws_save('d190_1', '{"items":[{"title":"Begleitung","qty":2,"unit":"hour","unit_price":30}]}');
select public.razom_ws_issue('d190_1', 'RE', '{"name":"Ada Admin","address":"Musterweg 1, 71638 Ludwigsburg","tax_number":"71/123/45689"}', public.invoice_berlin_today());
select pg_temp.t('Rechnung aus der Tabelle eintragen', (select (x ->> 'ok')::boolean from public.razom_debt_item_add('00000000-0000-0000-0000-0000001900a3', 'RE-2026-12-007', '2026-12-01', '2026-12-15', 45.5) x));
select pg_temp.t('dieselbe Nummer nicht zweimal', (select x ->> 'reason' = 'number' from public.razom_debt_item_add('00000000-0000-0000-0000-0000001900a3', 're-2026-12-007', '2026-12-01', '', 45.5) x));
select pg_temp.t('Nummer eines App-Belegs nicht doppelt', (select x ->> 'reason' = 'number' from public.razom_debt_item_add('00000000-0000-0000-0000-0000001900a3', (select number from public.documents where order_id = 'd190_1'), '2026-12-01', '', 1) x));
select pg_temp.t('falscher Betrag und falsches Datum', (public.razom_debt_item_add('00000000-0000-0000-0000-0000001900a3', '', '2026-12-01', '', 0) ->> 'reason') = 'amount' and (public.razom_debt_item_add('00000000-0000-0000-0000-0000001900a3', '', '2099-12-01', '', 5) ->> 'reason') = 'date');
select set_config('t.adm', public.razom_debts_admin()::text, false);
select pg_temp.t('Liste: Karla 60 + 40, fremde Dolmetscher und Stornos zählen nicht', (select (x ->> 'total')::numeric = 100 and jsonb_array_length(x -> 'items') = 2 and not (x ->> 'app')::boolean from jsonb_array_elements(current_setting('t.adm')::jsonb -> 'clients') x where x ->> 'name' = 'Karla Karte'));
select pg_temp.t('Liste: Kunde ohne Konto mit überfälliger Rechnung', (select (x ->> 'total')::numeric = 45.5 and (x ->> 'late')::integer > 0 from jsonb_array_elements(current_setting('t.adm')::jsonb -> 'clients') x where x ->> 'name' = 'Otto Offline'));
select pg_temp.t('Liste: wer nichts schuldet, fehlt', not exists (select 1 from jsonb_array_elements(current_setting('t.adm')::jsonb -> 'clients') x where x ->> 'name' = 'Ohne Schulden'));
select pg_temp.t('Aufträge ohne Karte mit Grund', (select string_agg(x ->> 'why', ',' order by x ->> 'order_id') = 'new,phone' from jsonb_array_elements(current_setting('t.adm')::jsonb -> 'loose') x where x ->> 'order_id' in ('d190_4', 'd190_5')));
select pg_temp.t('Karte aus dem Auftrag anlegen', (public.razom_debt_card('d190_4') ->> 'ok')::boolean and (public.razom_debt_card('d190_5') ->> 'reason') = 'phone');
select pg_temp.t('… und sie steht in der Liste', exists (select 1 from jsonb_array_elements(public.razom_debts_admin() -> 'clients') x where x ->> 'name' = 'Neue Nina'));
select set_config('t.k', public.razom_debt_link('00000000-0000-0000-0000-0000001900a1') ->> 'token', false), set_config('t.o', public.razom_debt_link('00000000-0000-0000-0000-0000001900a3') ->> 'token', false), set_config('t.p', public.razom_debt_link('00000000-0000-0000-0000-0000001900a2') ->> 'token', false);
select pg_temp.t('Link bleibt gleich, ist lang und je Kunde anders', (public.razom_debt_link('00000000-0000-0000-0000-0000001900a1') ->> 'token') = current_setting('t.k') and length(current_setting('t.k')) = 64 and current_setting('t.k') <> current_setting('t.o'));

-- ---------- Rechte ----------
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190001';
select pg_temp.t('Kunde liest keine der Tabellen', not exists (select 1 from public.pay_links) and not exists (select 1 from public.client_open_items) and not exists (select 1 from public.pay_link_plans) and not exists (select 1 from public.pay_link_claims) and not exists (select 1 from public.debt_payments));
select pg_temp.t('Kunde: Admin-Funktionen gesperrt', (public.razom_debts_admin() ->> 'reason') = 'admin' and (public.razom_debt_link('00000000-0000-0000-0000-0000001900a1', true) ->> 'reason') = 'admin' and (public.razom_debt_unclaim('00000000-0000-0000-0000-0000001900a1', '00000000-0000-0000-0000-000000190001') ->> 'reason') = 'admin');
select pg_temp.err('Kunde: Zahlseite nur über die Edge Function', 'permission denied', format('select public.razom_pay_info(%L)', current_setting('t.k')));
select pg_temp.err('Kunde: Zahlung nicht selbst verbuchen', 'permission denied', 'select public.razom_debt_paid(gen_random_uuid(), '''', '''', 1)');
select pg_temp.err('Kunde: kein Eintrag in die Zuordnung', 'permission denied', $q$insert into public.pay_link_claims (client_id, profile_id, verified) values ('00000000-0000-0000-0000-0000001900a1', '00000000-0000-0000-0000-000000190001', true)$q$);
select pg_temp.err('Kunde: Rechenfunktion gesperrt', 'permission denied', 'select * from public.razom_debt_all()');
set role anon; set request.jwt.claim.sub = '';
select pg_temp.err('Gast: keine Tabelle', 'permission denied', 'select * from public.pay_links');
select pg_temp.err('Gast: keine Zuordnung', 'permission denied', 'select public.razom_pay_claim(''x'')');
select pg_temp.err('Gast: keine Zahlseite an der Begrenzung vorbei', 'permission denied', 'select public.razom_pay_info(''x'')');

-- ---------- Zahlseite ohne Konto ----------
set role service_role;
select set_config('t.i', public.razom_pay_info(current_setting('t.k'))::text, false);
select pg_temp.t('Seite: Summe und zwei Rechnungen', (current_setting('t.i')::jsonb ->> 'total')::numeric = 100 and jsonb_array_length(current_setting('t.i')::jsonb -> 'items') = 2);
select pg_temp.t('Seite: Übergabeort aus den Einstellungen', current_setting('t.i')::jsonb ->> 'cash_place' = 'Ludwigsburg Bahnhof');
select pg_temp.t('Seite: kein Name, kein Telefon, keine fremde Rechnung', current_setting('t.i') !~* 'karla|151190|45\.5|"77');
select pg_temp.t('Falscher Link', (public.razom_pay_info('falsch') ->> 'reason') = 'link' and (public.razom_pay_info(null) ->> 'reason') = 'link');
select pg_temp.t('Bar: leerer Ort = Vorgabe', (select x -> 'plan' ->> 'place' = 'Ludwigsburg Bahnhof' and x -> 'plan' ->> 'time' = '14:30' from public.razom_pay_plan(current_setting('t.k'), 'cash', (public.razom_berlin_today() + 2)::text, '14:30', ' ', 'Bin am <b>Gleis</b> 1') x));
select pg_temp.t('Bar: anderer Ort ersetzt den alten Plan, ohne Tags', (select x -> 'plan' ->> 'place' = 'Marktplatz' from public.razom_pay_plan(current_setting('t.k'), 'cash', (public.razom_berlin_today() + 3)::text, '', 'Marktplatz', '') x)
  and (select count(*) filter (where status = 'open') = 1 and bool_and(note !~ '[<>]') from public.pay_link_plans where client_id = '00000000-0000-0000-0000-0000001900a1'));
select pg_temp.t('Datum in der Vergangenheit, Uhrzeit, Art', (public.razom_pay_plan(current_setting('t.k'), 'cash', '2020-01-01', '', '', '') ->> 'reason') = 'date' and (public.razom_pay_plan(current_setting('t.k'), 'cash', public.razom_berlin_today()::text, '25:00', '', '') ->> 'reason') = 'time' and (public.razom_pay_plan(current_setting('t.k'), 'x', public.razom_berlin_today()::text, '', '', '') ->> 'reason') = 'invalid');

-- ---------- Zuordnung ----------
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190003';
select pg_temp.t('Gleiche, aber unbestätigte E-Mail im Konto beweist nichts', (public.razom_my_debts() ->> 'total')::numeric = 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190001';
select pg_temp.t('Ohne Link sieht ein Konto nichts', (public.razom_my_debts() ->> 'total')::numeric = 0);
select pg_temp.t('Nur mit Link: Rechnungen im Konto', (public.razom_pay_claim(current_setting('t.k')) ->> 'how') = 'link' and (public.razom_my_debts() ->> 'total')::numeric = 100);
select pg_temp.t('Nur mit Link: Kundenkarte bleibt zu', (select c.profile_id is null from public.clients c where c.id = '00000000-0000-0000-0000-0000001900a1') is not false and not exists (select 1 from public.orders where id = 'd190_2'));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190002';
select pg_temp.t('Zweites Konto mit weitergeleitetem Link: abgelehnt', (public.razom_pay_claim(current_setting('t.k')) ->> 'reason') = 'taken' and (public.razom_my_debts() ->> 'total')::numeric = 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190010';
select pg_temp.t('Nur Kundenkonten', (public.razom_pay_claim(current_setting('t.k')) ->> 'reason') = 'role');
reset role; insert into auth.identities values ('00000000-0000-0000-0000-000000190004', 'google', '{"email":"Karla@Example.org","email_verified":true}'), ('00000000-0000-0000-0000-000000190002', 'google', '{"email":"karla@example.org","email_verified":false}');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190002';
select pg_temp.t('Von Google nicht bestätigte E-Mail zählt nicht', (public.razom_my_debts() ->> 'total')::numeric = 0);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190004';
select pg_temp.t('Google-E-Mail passt: Rechnungen auch ohne Link', (public.razom_my_debts() ->> 'total')::numeric = 100);
select pg_temp.t('Echte Person verdrängt das Konto, das nur den Link hatte', (public.razom_pay_claim(current_setting('t.k')) ->> 'how') = 'verified');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190001';
select pg_temp.t('… und das sieht danach nichts mehr', (public.razom_my_debts() ->> 'total')::numeric = 0 and (public.razom_pay_claim(current_setting('t.k')) ->> 'reason') = 'taken');
reset role; insert into public.telegram_links (user_id, telegram_id) values ('00000000-0000-0000-0000-000000190005', 190005);
insert into public.telegram_phone_verifications (telegram_id, phone) values (190005, '+4915119000002');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190005';
select pg_temp.t('Bestätigtes Telefon: ganze Karte verknüpft, Anrufe offen', (public.razom_pay_claim(current_setting('t.p')) ->> 'ok')::boolean and (public.razom_my_debts() ->> 'total')::numeric = 5);
reset role; select pg_temp.t('… Karte gehört zum Konto', (select profile_id = '00000000-0000-0000-0000-000000190005' from public.clients where id = '00000000-0000-0000-0000-0000001900a2'));

-- ---------- Online-Zahlung ----------
set role service_role; select set_config('request.jwt.claim.sub', '', false);
select set_config('t.c', public.razom_debt_checkout(current_setting('t.k'))::text, false);
select pg_temp.t('Betrag kommt aus der Datenbank', (current_setting('t.c')::jsonb ->> 'cents')::integer = 10000);
select pg_temp.t('Unveränderter Stand: dieselbe Zahlung', (public.razom_debt_checkout(current_setting('t.k')) ->> 'id') = current_setting('t.c')::jsonb ->> 'id');
select pg_temp.t('Falscher Betrag wird nicht verbucht', (public.razom_debt_paid((current_setting('t.c')::jsonb ->> 'id')::uuid, 's', 'pi_1', 9999) ->> 'reason') = 'amount');
reset role; update public.orders set pay_mark = 'bezahlt' where id = 'd190_2'; set role service_role;   -- inzwischen bar bezahlt
select pg_temp.t('Verbucht; schon Bezahltes steht als Überzahlung', (select (x ->> 'ok')::boolean and (x ->> 'extra')::numeric = 40 from public.razom_debt_paid((current_setting('t.c')::jsonb ->> 'id')::uuid, 's', 'pi_1', 10000) x));
select pg_temp.t('Webhook zweimal: nichts doppelt', (public.razom_debt_paid((current_setting('t.c')::jsonb ->> 'id')::uuid, 's', 'pi_1', 10000) ->> 'ok')::boolean and not (public.razom_debt_paid((current_setting('t.c')::jsonb ->> 'id')::uuid, 's2', 'pi_2', 10000) ->> 'ok')::boolean);
reset role;
select pg_temp.t('Rechnung im Arbeitsbereich ist bezahlt', (select a.payment_status = 'paid' and a.remaining_sum = 0 from public.order_accounts a where a.order_id = 'd190_1') and (select count(*) = 1 from public.order_payments where order_id = 'd190_1'));
select pg_temp.t('Plan erledigt, Seite leer', (public.razom_pay_info(current_setting('t.k')) ->> 'total')::numeric = 0 and not exists (select 1 from public.pay_link_plans where client_id = '00000000-0000-0000-0000-0000001900a1' and status = 'open') and (public.razom_debt_checkout(current_setting('t.k')) ->> 'reason') = 'paid');
select public.razom_debt_paid((c ->> 'id')::uuid, 's3', 'pi_3', 500) from public.razom_debt_checkout(current_setting('t.p')) c;
select public.razom_debt_paid((c ->> 'id')::uuid, 's4', 'pi_4', 4550) from public.razom_debt_checkout(current_setting('t.o')) c;
select pg_temp.t('Anrufe und Rechnung aus der Tabelle bezahlt', (select open_amount_eur = 0 from public.clients where id = '00000000-0000-0000-0000-0000001900a2') and (select status = 'paid' from public.client_open_items where number = 'RE-2026-12-007') and exists (select 1 from public.client_usage_logs where client_id = '00000000-0000-0000-0000-0000001900a2' and type = 'payment' and amount_eur = -5));

-- ---------- Neuer Link, Löschung ----------
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190009';
select pg_temp.t('Neuer Link: der alte gilt nicht mehr', (public.razom_debt_link('00000000-0000-0000-0000-0000001900a1', true) ->> 'token') <> current_setting('t.k'));
reset role; select pg_temp.t('… Seite zu', (public.razom_pay_info(current_setting('t.k')) ->> 'reason') = 'link');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000190005';
select pg_temp.t('Auskunft enthält Zahlungen und Pläne, die Zustimmungen aus Teil 192 bleiben drin', (select (x ->> 'ok')::boolean and (x -> 'data') ? 'consents' and jsonb_array_length(x #> '{data,online_payments}') = 1 and x #> '{data,payment_plans}' = '[]' from public.razom_my_data_export() x));
reset role; update public.clients set erased_at = now() where id = '00000000-0000-0000-0000-0000001900a3';
select pg_temp.t('Gelöschte Karte: Link und Pläne weg', not exists (select 1 from public.pay_links where client_id = '00000000-0000-0000-0000-0000001900a3') and (public.razom_pay_info(current_setting('t.o')) ->> 'reason') = 'link');
delete from auth.identities;
