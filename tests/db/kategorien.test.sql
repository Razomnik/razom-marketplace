-- RAZOM · Teil 147: Kategorien, eigene Preise, Einnahmen nach Kategorien. Läuft nach belege.test.sql in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   147 %', label; else raise exception 'FAIL 147 %', label; end if; end $$;
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   147 % (%)', label, left(sqlerrm, 60); return; end if;
    raise exception 'FAIL 147 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 147 %: kein Fehler', label;
end $$;
create function pg_temp.inc(b text, d boolean default false) returns jsonb language sql as $$ select public.razom_income_cat('2024-01-01', public.invoice_berlin_today(), 'month', b, null, d) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000147001', 'c1@x.de'), ('00000000-0000-0000-0000-000000147002', 'c2@x.de');
insert into public.profiles (id, email, full_name, role, address, is_verified) values
  ('00000000-0000-0000-0000-000000147001', 'c1@x.de', 'Clara Test', 'translator', 'Musterweg 1, 71638 Ludwigsburg', true),
  ('00000000-0000-0000-0000-000000147002', 'c2@x.de', 'Cem Test', 'translator', 'Musterweg 2, 71638 Ludwigsburg', true);
update public.profiles set role = 'translator', is_verified = true, has_tax_number = true, tax_verified = true, tax_number = '71/123/45679', is_kleinunternehmer = true where id::text like '%14700_';
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, translator_id, status, client_name, order_date)
  select x, '00000000-0000-0000-0000-000000139003', '00000000-0000-0000-0000-000000147001', 'angenommen', 'Kira Kundin', '2026-12-20' from unnest(array['c1', 'c2', 'c3']) x;
update public.orders set translator_id = '00000000-0000-0000-0000-000000147001', status = 'angenommen' where id in ('c1', 'c2', 'c3');
select set_config('razom.trusted', '', false);

-- Preisliste
select pg_temp.t('alle 33 Positionen von Nik sind eingeordnet', (select count(*) = 33 from public.price_list p join (values
  ('termin_basis', 'translation'), ('termin_min', 'translation'), ('ohne_termin_basis', 'translation'), ('ohne_termin_min', 'translation'), ('alltag_basis', 'translation'), ('alltag_min', 'translation'), ('senioren', 'translation'), ('telefon', 'translation'),
  ('formular_einfach', 'forms_docs'), ('wba', 'forms_docs'), ('ha', 'forms_docs'), ('wohngeld', 'forms_docs'), ('kinderzuschlag', 'forms_docs'), ('brief', 'forms_docs'), ('brief_komplex', 'forms_docs'), ('brief_premium', 'forms_docs'), ('korrespondenz', 'forms_docs'),
  ('bescheid', 'forms_docs'), ('scannen', 'forms_docs'), ('beratung_kurz', 'forms_docs'), ('termin', 'appointments'), ('terminbestaetigung', 'appointments'),
  ('fahrt_km', 'surcharges'), ('wartezeit', 'surcharges'), ('umschlag', 'surcharges'), ('wochenende', 'surcharges'), ('ausserhalb', 'surcharges'), ('rueckantwort', 'surcharges'),
  ('mahngebuehr', 'fees'), ('ausfallgebuehr', 'fees'), ('rabatt_standard', 'discounts'), ('rabatt_freunde', 'discounts'), ('rabatt_familie', 'discounts')) v(k, c) on v.k = p.key and v.c = p.category));
select pg_temp.t('neue Positionen für Kunden unsichtbar', (select bool_and(not client_visible) from public.price_list where key in ('termin_basis', 'termin_min', 'ohne_termin_basis', 'ohne_termin_min', 'alltag_basis', 'alltag_min', 'korrespondenz', 'terminbestaetigung') or item_type = 'discount'));
select pg_temp.t('Teil 151: Terminbestätigung 5 € pauschal, an, für Kunden unsichtbar', (select price = 5 and unit = 'fixed' and active and not client_visible from public.price_list where key = 'terminbestaetigung'));
select pg_temp.t('Teil 153: Alltagshilfe mindestens 10 €, allgemeiner Mindestauftrag bleibt 20 €', (select min_eur = 10 and price = 30 from public.price_list where key = 'alltagshilfe') and (select min_total_eur = 20 from public.platform_settings limit 1));
select pg_temp.t('Teil 153: Briefe 5 / 15 / 35 € fest und für Kunden sichtbar', (select string_agg(price::int::text, ',' order by price) = '5,15,35' and bool_and(client_visible and not from_price) from public.price_list where key in ('brief', 'brief_komplex', 'brief_premium')));
select pg_temp.t('Teil 153: Ausfallgebühr fest 10 €, Verweis auf § 6', (select price = 10 and note_de like '%§ 6 Abs. 2 AGB%' and concat(note_de, note_ru, note_uk) !~ '(§ 5|50 %)' from public.price_list where key = 'ausfallgebuehr'));
select pg_temp.t('Kundenpreise und Namen unverändert', (select count(*) = 3 from public.price_list where (key, price, name_de) in (('termin', 5.00, 'Terminvereinbarung (Arzt / Behörde)'), ('scannen', 0.50, 'Scannen'), ('bescheid', 15.00, 'Prüfung und Analyse von Bescheiden')) and client_visible));
select pg_temp.t('ohne Preis: ausgeschaltet', not exists (select 1 from public.price_list where price = 0 and active));
select pg_temp.err('Rabatt nie im Kundenrechner', 'price_list_client_ck', $q$update public.price_list set client_visible = true where key = 'rabatt_freunde'$q$);
select pg_temp.err('Art und Kategorie passen zusammen', 'price_list_type_ck', $q$update public.price_list set category = 'fees' where key = 'wba'$q$);

-- eigene Preise
set role anon; reset request.jwt.claim.sub;
select pg_temp.err('Gast: kein Katalog', 'permission denied', 'select * from public.services_catalog');
select pg_temp.err('Gast: keine Einnahmen', 'permission denied', $q$select public.razom_income_cat('2026-01-01', '2026-12-31')$q$);
reset role; set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000147001';
insert into public.translator_prices (price_key, price) values ('wba', 35);
insert into public.translator_prices (price_key, hidden) values ('ha', true);
select pg_temp.t('eigener Preis im Katalog, Vorgabe bleibt sichtbar', (select price = 35 and base_price = 30 and own_price and unit = 'flat' from public.services_catalog where id = 'wba') and (select price = 40 and not own_price and not is_active from public.services_catalog where id = 'ha'));
select pg_temp.err('Dolmetscher ändert die Preisliste nicht', 'permission', $q$do $x$ begin update public.price_list set price = 1 where key = 'wba'; if not found then raise exception 'permission'; end if; end $x$$q$);
select pg_temp.err('kein Preis für andere', 'row-level security', $q$insert into public.translator_prices (owner_id, price_key, price) values ('00000000-0000-0000-0000-000000147002', 'wba', 1)$q$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000147002';
select pg_temp.t('anderer Dolmetscher sieht die Vorgabe', (select price = 30 from public.services_catalog where id = 'wba') and (select count(*) = 0 from public.translator_prices));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139003';
select pg_temp.err('Kundin legt keine Preise an', 'row-level security', $q$insert into public.translator_prices (price_key, price) values ('wba', 1)$q$);
select pg_temp.err('Kundin: keine Einnahmen', 'RAZOM_WS:access', $q$select public.razom_income_cat('2026-01-01', '2026-12-31')$q$);

-- Positionen: 20 + 17,50 + 30 + 5 + 3 − 20 = 55,50; Rabattfeld 0,50 → 55
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000147001';
select public.razom_ws_save('c1', '{"discount":0.5,"items":[{"service_id":"termin_basis","title":"Übersetzung mit Termin (Basispauschale)","qty":1,"unit_price":20},{"service_id":"termin_min","title":"ab 41. Min.","qty":35,"unit":"minute","unit_price":0.5},
  {"service_id":"wba","title":"WBA","qty":1,"unit":"piece","unit_price":30,"item_type":"fee"},{"service_id":"termin","title":"Terminvereinbarung","qty":1,"unit_price":5},{"service_id":"fahrt_km","title":"Fahrt","qty":10,"unit":"km","unit_price":0.3},{"service_id":"rabatt_familie","title":"Rabatt: Razom Familie","qty":1,"unit_price":20}]}');
select pg_temp.t('Rabatt-Position zählt mit Minus', (select total = -20 and item_type = 'discount' and unit_price = 20 from public.order_items where order_id = 'c1' and service_id = 'rabatt_familie') and (select total = 55 from public.order_accounts where order_id = 'c1'));
select pg_temp.t('Kategorie kommt aus der Preisliste, nicht vom Browser', (select item_type = 'service' and category = 'forms_docs' from public.order_items where order_id = 'c1' and service_id = 'wba'));
select pg_temp.err('Rabatt größer als die Leistung', 'RAZOM_WS:discount', $q$select public.razom_ws_save('c2', '{"items":[{"title":"x","qty":1,"unit_price":10},{"service_id":"rabatt_familie","title":"R","qty":1,"unit_price":20}]}')$q$);
select public.razom_ws_save('c2', '{"items":[{"title":"Frei","qty":2,"unit_price":50,"category":"forms_docs"},{"title":"Aktion","qty":3,"unit":"percent","unit_price":10,"item_type":"discount"}]}');
select pg_temp.t('10 Prozent Rabatt auf 100 €', (select total = 90 from public.order_accounts where order_id = 'c2') and (select qty = 1 and total = -10 from public.order_items where order_id = 'c2' and unit = 'percent'));

-- nach Zahlungseingang: 20 € vor 40 Tagen, 35 € und 5 € Trinkgeld heute
select public.razom_ws_pay_add('c1', 20, 'Barzahlung', public.invoice_berlin_today() - 40);
select pg_temp.t('Teilzahlung wird auf den Cent aufgeteilt', (select (x ->> 'revenue')::numeric = 20 and (x ->> 'service')::numeric + (x ->> 'surcharge')::numeric + (x ->> 'discount')::numeric = 20 and (x ->> 'discount')::numeric < 0 from (select pg_temp.inc('ist') -> 'totals' x) q));
select public.razom_ws_pay_add('c1', 40, 'Kartenzahlung', public.invoice_berlin_today(), '', 'tip');
select pg_temp.t('voll bezahlt: jede Kategorie genau', (select (x ->> 'translation')::numeric = 37.5 and (x ->> 'forms_docs')::numeric = 30 and (x ->> 'appointments')::numeric = 5 and (x ->> 'service')::numeric = 72.5 and (x ->> 'surcharge')::numeric = 3
   and (x ->> 'discount')::numeric = -20.5 and (x ->> 'revenue')::numeric = 55 from (select pg_temp.inc('ist') -> 'totals' x) q));
select pg_temp.t('Trinkgeld getrennt', (select (x ->> 'tips')::numeric = 5 and (x ->> 'total')::numeric = 60 from (select pg_temp.inc('ist') -> 'totals' x) q));
select pg_temp.t('Monate ergeben zusammen das Ganze, Zahlung im richtigen Monat', (select sum((p ->> 'revenue')::numeric) = 55 and max((p ->> 'revenue')::numeric) filter (where p ->> 'p' = to_char(public.invoice_berlin_today() - 40, 'YYYY-MM')) = 20 from jsonb_array_elements(pg_temp.inc('ist') -> 'periods') p));
select pg_temp.t('Quartal und Jahr: gleiche Summe', (select bool_and((public.razom_income_cat('2024-01-01', public.invoice_berlin_today(), g) -> 'totals' ->> 'total')::numeric = 60) from unnest(array['quarter', 'year']) g));
select pg_temp.t('Einzelposten ergeben die Summe', (select sum((d ->> 'amount')::numeric) = 60 from jsonb_array_elements(pg_temp.inc('ist', true) -> 'detail') d));
select pg_temp.t('nach Belegdatum: noch kein Beleg', (select (x -> 'totals' ->> 'revenue')::numeric = 0 and (x ->> 'undocumented')::numeric = 55 from (select pg_temp.inc('soll') x) q));

-- nach Belegdatum
select set_config('t.c1', public.razom_ws_issue('c1', 'RE', '{}', public.invoice_berlin_today()) ->> 'id', false);
select pg_temp.t('Rechnung: gleiche Kategorien wie im Auftrag', (select (x ->> 'service')::numeric = 72.5 and (x ->> 'surcharge')::numeric = 3 and (x ->> 'discount')::numeric = -20.5 and (x ->> 'revenue')::numeric = 55 from (select pg_temp.inc('soll') -> 'totals' x) q));
select pg_temp.t('E-Rechnung: Rabattzeile mit negativer Menge, Preis positiv, Summe stimmt', (select sum(l.line_net) = 55 and bool_and(l.unit_price >= 0) and min(l.quantity) < 0 from public.invoice_lines l join public.documents d on d.invoice_id = l.invoice_id where d.id = current_setting('t.c1')::uuid));
select public.razom_ws_storno(current_setting('t.c1')::uuid, 'Test');
select pg_temp.t('Storno hebt alles auf, Zahlung bleibt', (select (x ->> 'service')::numeric = 0 and (x ->> 'discount')::numeric = 0 and (x ->> 'revenue')::numeric = 0 from (select pg_temp.inc('soll') -> 'totals' x) q) and (pg_temp.inc('ist') -> 'totals' ->> 'revenue')::numeric = 55);

-- Mahngebühr zählt erst mit der Zahlung und getrennt; Ausfallgebühr als Position
select public.razom_ws_save('c3', '{"items":[{"service_id":"ausfallgebuehr","title":"Ausfallgebühr","qty":1,"unit_price":10}]}');
select set_config('t.c3', public.razom_ws_issue('c3', 'RE', '{}', public.invoice_berlin_today()) ->> 'id', false);
reset role; update public.tasks set due_date = public.invoice_berlin_today() - 1 where document_id = current_setting('t.c3')::uuid; set role authenticated;
select public.razom_ws_remind(current_setting('t.c3')::uuid, 'mahnung_1', 3, public.invoice_berlin_today() + 7);
select pg_temp.t('Mahnung allein ist keine Einnahme', (select (x ->> 'fee')::numeric = 10 from (select pg_temp.inc('soll') -> 'totals' x) q));
select public.razom_ws_pay_add('c3', 13, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('bezahlt: 10 € Ausfall + 3 € Mahngebühr', (select bool_and((pg_temp.inc(b) -> 'totals' ->> 'fee')::numeric = 13) from unnest(array['ist', 'soll']) b));

-- Zahlung, bevor es Positionen gibt: ausgewiesen, aber keiner Kategorie zugeschlagen
select public.razom_ws_save('c2', '{"items":[]}');
select public.razom_ws_pay_add('c2', 12, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('Zahlung ohne Positionen steht extra', (select (x ->> 'other')::numeric = 12 and (x ->> 'service')::numeric = 72.5 from (select pg_temp.inc('ist') -> 'totals' x) q));

-- fremde Zahlen
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000147002';
select pg_temp.t('anderer Dolmetscher: 0 €', (pg_temp.inc('ist') -> 'totals' ->> 'total')::numeric = 0);
select pg_temp.err('fremde Einnahmen gesperrt', 'RAZOM_WS:access', $q$select public.razom_income_cat('2026-01-01', '2026-12-31', 'month', 'ist', '00000000-0000-0000-0000-000000147001')$q$);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad';
select pg_temp.t('Admin liest die Zahlen eines Dolmetschers', (public.razom_income_cat('2024-01-01', public.invoice_berlin_today(), 'year', 'ist', '00000000-0000-0000-0000-000000147001') -> 'totals' ->> 'tips')::numeric = 5);
reset role; reset request.jwt.claim.sub;
