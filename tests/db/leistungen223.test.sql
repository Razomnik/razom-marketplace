-- RAZOM · Teil 223: Einnahmen je Leistung. Erfundene Daten.
\set ON_ERROR_STOP on
\ir ../../supabase/migrations/20270101100223_teil223_einnahmen_je_leistung.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   223 %', label; else raise exception 'FAIL 223 %', label; end if; end $$;
create function pg_temp.inc(b text, f date default '2024-01-01') returns jsonb language sql as $$ select public.razom_income_cat(f, public.invoice_berlin_today(), 'month', b) $$;
create function pg_temp.amt(j jsonb, s text, ti text) returns numeric language sql as $$ select sum((x ->> 'amount')::numeric) from jsonb_array_elements(j -> 'services') x where x ->> 'sid' is not distinct from s and (ti is null or x ->> 'title' = ti) $$;
create function pg_temp.same(j jsonb) returns boolean language sql as $$ select coalesce(sum((x ->> 'amount')::numeric), 0) = (j -> 'totals' ->> 'total')::numeric from jsonb_array_elements(j -> 'services') x $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000223001', 's1@x.de'), ('00000000-0000-0000-0000-000000223002', 's2@x.de');
insert into public.profiles (id, email, full_name, role, address, is_verified) values
  ('00000000-0000-0000-0000-000000223001', 's1@x.de', 'Sina Test', 'translator', 'Musterweg 1, 71638 Ludwigsburg', true), ('00000000-0000-0000-0000-000000223002', 's2@x.de', 'Sven Test', 'translator', 'Musterweg 2, 71638 Ludwigsburg', true);
update public.profiles set role = 'translator', is_verified = true, has_tax_number = true, tax_verified = true, tax_number = '71/123/45670', is_kleinunternehmer = true where id::text like '%22300_';
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, translator_id, status, client_name, order_date) select x, '00000000-0000-0000-0000-000000139003', '00000000-0000-0000-0000-000000223001', 'angenommen', 'Kira Kundin', '2026-12-20' from unnest(array['s1', 's2', 's3']) x;
update public.orders set translator_id = '00000000-0000-0000-0000-000000223001', status = 'angenommen' where id in ('s1', 's2', 's3');
select set_config('razom.trusted', '', false);
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000223001';
select pg_temp.t('ohne Zahlungen: leere Liste', pg_temp.inc('ist') -> 'services' = '[]'::jsonb);

-- s1: 30 + 20 + 3 − 10 = 43, in zwei krummen Raten; s2: gleicher Name anders geschrieben, umbenannte Katalogzeile
select public.razom_ws_save('s1', '{"items":[{"title":"Urkunde prüfen","qty":1,"unit_price":30},{"service_id":"wba","title":"WBA","qty":1,"unit_price":20},{"service_id":"fahrt_km","title":"Fahrt","qty":10,"unit":"km","unit_price":0.3},{"title":"Treue","qty":1,"unit_price":10,"item_type":"discount"}]}');
select public.razom_ws_save('s2', '{"items":[{"title":"urkunde  Prüfen","qty":1,"unit_price":12},{"service_id":"wba","title":"Weiterbewilligung","qty":1,"unit_price":25}]}');
select public.razom_ws_pay_add('s1', 13.37, 'Barzahlung', public.invoice_berlin_today() - 40);
select pg_temp.t('Teilzahlung: Zeilen ergeben genau die Zahlung', pg_temp.same(pg_temp.inc('ist')) and (pg_temp.inc('ist') -> 'totals' ->> 'total')::numeric = 13.37);
select public.razom_ws_pay_add('s1', 33.63, 'Barzahlung', public.invoice_berlin_today(), '', 'tip');
select public.razom_ws_pay_add('s2', 37, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('gleicher Name = eine Zeile, Groß- und Leerzeichen egal', pg_temp.amt(pg_temp.inc('ist'), null, null) is not null and (select count(*) = 1 and sum((x ->> 'amount')::numeric) = 42 from jsonb_array_elements(pg_temp.inc('ist') -> 'services') x where lower(x ->> 'title') like 'urkunde%'));
select pg_temp.t('Katalogposition zählt über ihren Schlüssel, auch nach Umbenennen', pg_temp.amt(pg_temp.inc('ist'), 'wba', null) = 45 and (select count(*) = 1 from jsonb_array_elements(pg_temp.inc('ist') -> 'services') x where x ->> 'sid' = 'wba'));
select pg_temp.t('Zuschlag, Rabatt und Trinkgeld getrennt', (select string_agg(x ->> 'item_type' || '=' || (x ->> 'amount')::numeric::float, ',' order by x ->> 'item_type') = 'discount=-10,surcharge=3,tip=4' from jsonb_array_elements(pg_temp.inc('ist') -> 'services') x where x ->> 'item_type' <> 'service'));
select pg_temp.t('Zeilen ergeben zusammen die Gesamtsumme', pg_temp.same(pg_temp.inc('ist')) and (pg_temp.inc('ist') -> 'totals' ->> 'total')::numeric = 84);
select pg_temp.t('nur der gewählte Zeitraum', pg_temp.same(pg_temp.inc('ist', public.invoice_berlin_today())) and (pg_temp.inc('ist', public.invoice_berlin_today()) -> 'totals' ->> 'total')::numeric = 70.63);

-- nach Rechnungsdatum
select public.razom_ws_issue('s2', 'RE', '{}', public.invoice_berlin_today()) ->> 'id' as doc \gset
select pg_temp.t('nach Rechnungsdatum: gleiche Zeilen, Summe stimmt', pg_temp.same(pg_temp.inc('soll')) and pg_temp.amt(pg_temp.inc('soll'), 'wba', null) = 25);
select public.razom_ws_storno(:'doc'::uuid, 'Test');
select pg_temp.t('Storno hebt die Zeilen auf', pg_temp.same(pg_temp.inc('soll')) and pg_temp.amt(pg_temp.inc('soll'), 'wba', null) = 0);
select public.razom_ws_pay_add('s3', 12, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('Zahlung ohne Positionen bleibt sichtbar', (select sum((x ->> 'amount')::numeric) = 12 from jsonb_array_elements(pg_temp.inc('ist') -> 'services') x where x ->> 'item_type' = 'other') and pg_temp.same(pg_temp.inc('ist')));

-- fremde Zahlen und Rechte
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000223002';
select pg_temp.t('anderer Dolmetscher sieht nichts davon', pg_temp.inc('ist') -> 'services' = '[]'::jsonb);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Gast darf die Funktion nicht aufrufen', not has_function_privilege('anon', 'public.razom_income_cat(date, date, text, text, uuid, boolean)', 'execute'));
