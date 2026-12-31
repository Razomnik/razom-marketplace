-- RAZOM · Teil 202: Einnahmen, Provision, Ausgaben, Ergebnis. Erfundene Beträge im Jahr 2019, damit andere Tests nicht hineinzählen.
\set ON_ERROR_STOP on
-- frühere Tests spielen ältere Migrationen erneut ein: hier wieder der Stand dieses Teils
\ir ../../supabase/migrations/20270101100202_teil202_einnahmen_ausgaben.sql
\ir ../../supabase/migrations/20270101100203_teil202_ohne_belege.sql
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   202 %', label; else raise exception 'FAIL 202 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlstate; end $$;
create function pg_temp.f(d boolean default false) returns jsonb language sql as $$ select public.razom_finance('2019-01-01', '2019-12-31', d) $$;
create function pg_temp.n(k text) returns numeric language sql as $$ select (pg_temp.f() -> 'totals' ->> k)::numeric $$;
create function pg_temp.save(x jsonb) returns jsonb language sql as $$ select public.razom_expense_save('{"date":"2019-03-05","amount":12.5,"category":"software","description":"Server"}'::jsonb || x) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000202001\''
\set T '\'00000000-0000-0000-0000-000000202002\''
\set V '\'00000000-0000-0000-0000-000000202003\''
\set A '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:K, 'k202@x.de'), (:T, 't202@x.de'), (:V, 'v202@x.de');
insert into public.profiles (id, email, full_name, role, is_verified) values (:K, 'k202@x.de', 'Karla Kundin', 'client', true), (:T, 't202@x.de', 'Toni', 'translator', true), (:V, 'v202@x.de', 'Vera', 'translator', true);
create temp table alt202 as select default_translator_id, marketplace_enabled from public.platform_settings limit 1;
select pg_temp.t('Inhaber ist das Admin-Konto des Tests', public.razom_owner_uid() = :A);
set session_replication_role = replica;   -- Altdaten ohne Auslöser eintragen
insert into public.orders (id, client_id, translator_id, status, client_name, order_date, payment_status, gross_amount, agreed_price, platform_fee, fee_locked_at, stripe_payment_intent_id, paid_confirmed_at, paid_method, pay_mark, estimate_min) values
  ('e1', :K, :T, 'abgeschlossen', 'Karla Kundin', '2019-02-01', null, null, 60, null, null, null, null, null, null, null),                       -- bar + Trinkgeld
  ('e2', :K, :T, 'abgeschlossen', 'Karla Kundin', '2019-02-02', 'escrow_held', 100, 100, 10, '2019-02-02 10:00+01', 'pi_e2', null, null, null, null),   -- online, davon 30 Anzahlung
  ('e3', :K, :T, 'offen', 'Karla Kundin', '2019-02-03', null, null, 40, null, null, null, null, null, null, null),                                -- Anzahlung zurück
  ('e4', :K, :T, 'abgeschlossen', 'Karla Kundin', '2019-02-04', null, null, 25, null, null, null, '2019-02-04 23:30+00', 'ueberweisung', null, null),  -- nur Vermerk, nach Mitternacht in Berlin
  ('e5', :K, null, 'abgeschlossen', 'Karla Kundin', '2019-02-05', null, null, null, null, null, null, null, null, 'bezahlt', 35),                    -- Inhaber, nur Vermerk ohne Tag
  ('e6', :K, :V, 'abgeschlossen', 'Karla Kundin', '2019-02-06', 'escrow_held', 50, 50, 5, '2019-02-06 10:00+01', 'pi_e6', null, null, null, null),
  ('e7', :K, :T, 'storniert', 'Karla Kundin', '2019-02-07', null, null, 99, null, null, null, '2019-02-07 10:00+01', 'bar', null, null);
insert into public.order_accounts (order_id, owner_id, subtotal, total, paid_sum) values ('e1', :T, 60, 60, 60), ('e2', :T, 100, 100, 30);
insert into public.order_items (owner_id, order_id, title, qty, unit, unit_price, total, item_type, category) values (:T, 'e1', 'Begleitung', 1, 'fixed', 60, 60, 'service', 'translation');
insert into public.order_payments (id, owner_id, order_id, amount, tip_amount, method, paid_at, deleted_at) values
  ('00000000-0000-0000-0000-000000202a01', :T, 'e1', 45, 5, 'Barzahlung', '2019-02-01', null), ('00000000-0000-0000-0000-000000202a02', :T, 'e1', 15, 0, 'Guthaben', '2019-02-01', null),
  ('00000000-0000-0000-0000-000000202a03', :T, 'e2', 30, 0, 'Kartenzahlung', '2019-02-01', null), ('00000000-0000-0000-0000-000000202a04', :T, 'e3', 20, 0, 'Kartenzahlung', '2019-02-01', now()),
  ('00000000-0000-0000-0000-000000202a05', :T, 'e1', 500, 0, 'Barzahlung', '2019-02-01', now());                                                                                          -- Fehleingabe, gelöscht
insert into public.order_prepayments (order_id, translator_id, client_id, amount, total, status, expires_at, paid_at, refunded_at, payment_id, stripe_payment_intent_id) values
  ('e2', :T, :K, 30, 100, 'paid', '2019-02-02', '2019-02-01 10:00+01', null, '00000000-0000-0000-0000-000000202a03', 'pi_e2a'),
  ('e3', :T, :K, 20, 40, 'refunded', '2019-02-02', '2019-02-01 10:00+01', '2019-03-01 10:00+01', '00000000-0000-0000-0000-000000202a04', 'pi_e3');
insert into public.client_balance_log (profile_id, delta_balance, kind, created_at, pay_method) values (:K, 80, 'prepay', '2019-04-01 10:00+01', 'Barzahlung'), (:K, -30, 'prepay_out', '2019-05-01 10:00+01', 'Barzahlung');
set session_replication_role = origin;

-- Stripe-Gebühren: nur der Server
select pg_temp.t('offene Gebühren: jede Zahlung einmal', (select count(*) = 4 from public.razom_stripe_fee_todo(50) x where x.ref in ('pi_e2', 'pi_e2a', 'pi_e3', 'pi_e6')));
select public.razom_stripe_fee_save('pi_e2', 'e2', 130, '2019-02-02 10:00+01'), public.razom_stripe_fee_save('pi_e6', 'e6', null, null);
select pg_temp.t('gespeichert oder später noch einmal', (select fee = 1.30 from public.stripe_fees where ref = 'pi_e2') and not exists (select 1 from public.razom_stripe_fee_todo(50) x where x.ref in ('pi_e2', 'pi_e6')));

-- Dolmetscher
set role authenticated; set request.jwt.claim.sub = :T;
-- 45 bar + 5 Trinkgeld + 30 Anzahlung + 70 online + 25 Vermerk + 20 − 20 zurück = 175; Provision 10
select pg_temp.t('Einnahmen, Provision, Ergebnis', pg_temp.n('income') = 175 and pg_temp.n('fee') = 10 and pg_temp.n('expense') = 0 and pg_temp.n('net') = 165);
select pg_temp.t('Rückzahlung, Trinkgeld, Guthaben getrennt', pg_temp.n('refunds') = -20 and pg_temp.n('tips') = 5 and pg_temp.n('used') = 15 and pg_temp.n('stripe') = 0);
select pg_temp.t('kein Umsatz der Plattform für Dolmetscher', pg_temp.f() -> 'gmv' = 'null' and pg_temp.f() ->> 'market' = 'false');
select pg_temp.t('Zeitraum: Februar ohne die Rückzahlung im März', (select (x -> 'totals' ->> 'income')::numeric = 195 from public.razom_finance('2019-02-01', '2019-02-28') x));
select pg_temp.t('Tag nach Berliner Zeit', (select (x -> 'totals' ->> 'income')::numeric = 25 from public.razom_finance('2019-02-05', '2019-02-05') x));
select pg_temp.t('Einzelposten ergeben die Summe', (select sum((x ->> 'income')::numeric) = 175 and sum((x ->> 'fee')::numeric) = 10 and count(*) = pg_temp.n('n') from jsonb_array_elements(pg_temp.f(true) -> 'rows') x));
select pg_temp.t('Leistung und Kunde stehen dabei', exists (select 1 from jsonb_array_elements(pg_temp.f(true) -> 'rows') x where x ->> 'title' = 'Begleitung' and x ->> 'who' = 'Karla Kundin' and x ->> 'method' = 'Barzahlung'));
select pg_temp.t('ohne Einzelposten nichts Persönliches', pg_temp.f() -> 'rows' = 'null');
select pg_temp.t('Dolmetscher trägt vorerst nichts selbst ein', pg_temp.f() ->> 'edit' = 'false' and pg_temp.save('{}') ->> 'reason' = 'access');
reset role; reset request.jwt.claim.sub; update public.platform_settings set translator_expenses_on = true;
set role authenticated; set request.jwt.claim.sub = :T;
select set_config('t.x', pg_temp.save('{}') ->> 'id', false);
select pg_temp.t('Ausgabe zählt', pg_temp.n('expense') = 12.5 and pg_temp.n('net') = 152.5 and pg_temp.n('no_receipt') = 1 and (select scope = 'translator' and user_id = auth.uid() from public.expenses where id = current_setting('t.x')::uuid));
select pg_temp.t('falsche Angaben abgelehnt', pg_temp.save('{"amount":0}') ->> 'reason' = 'amount' and pg_temp.save('{"amount":"abc"}') ->> 'reason' = 'input' and pg_temp.save('{"date":"2999-01-01"}') ->> 'reason' = 'date' and pg_temp.save('{"category":"x"}') ->> 'reason' = 'input' and pg_temp.save('{"payment_method":"x"}') ->> 'reason' = 'input' and pg_temp.save('{"id":"zz"}') ->> 'reason' = 'input');
select set_config('t.z', pg_temp.save('{"scope":"platform","user_id":"00000000-0000-0000-0000-0000000000ad"}') ->> 'id', false);
select pg_temp.t('fremdes Konto und Bereich nicht wählbar', (select scope = 'translator' and user_id = auth.uid() from public.expenses where id = current_setting('t.z')::uuid));
select pg_temp.t('nur über die Funktionen', pg_temp.err('insert into public.expenses (user_id, scope, date, amount, category) values (auth.uid(), ''translator'', ''2019-01-01'', 1, ''other'')') = '42501' and pg_temp.err('update public.expenses set amount = 1') = '42501' and pg_temp.err('delete from public.expenses') = '42501');
select pg_temp.t('Belege für Dolmetscher aus', pg_temp.f() ->> 'files' = 'false' and pg_temp.err('insert into storage.objects (bucket_id, name) values (''expense-receipts'', auth.uid() || ''/a.pdf'')') = '42501' and pg_temp.save('{"receipt":"00000000-0000-0000-0000-000000202002/a.pdf"}') ->> 'reason' = 'files_off');
select pg_temp.t('interne Funktionen gesperrt', pg_temp.err('select * from public.razom_fin_rows(''2019-01-01'', ''2019-12-31'', null)') = '42501' and pg_temp.err('select * from public.stripe_fees') = '42501' and pg_temp.err('select * from public.razom_stripe_fee_todo()') = '42501' and pg_temp.err('select public.razom_expense_orphans()') = '42501');
reset role; reset request.jwt.claim.sub; update public.platform_settings set expense_receipts_on = true;
set role authenticated; set request.jwt.claim.sub = :T; insert into storage.objects (bucket_id, name) values ('expense-receipts', '00000000-0000-0000-0000-000000202002/a.pdf');
select pg_temp.t('fremder Ordner gesperrt', pg_temp.err('insert into storage.objects (bucket_id, name) values (''expense-receipts'', ''00000000-0000-0000-0000-000000202003/a.pdf'')') = '42501');
select pg_temp.t('Beleg am Eintrag', (pg_temp.save(jsonb_build_object('id', current_setting('t.x'), 'amount', 20, 'receipt', '00000000-0000-0000-0000-000000202002/a.pdf')) ->> 'ok')::boolean);
select pg_temp.t('frische Fassung ersetzt', not exists (select 1 from public.expenses where id = current_setting('t.x')::uuid));
select set_config('t.x', (select id::text from public.expenses where receipt_url is not null), false);
select pg_temp.t('Datei, die es nicht gibt', pg_temp.save('{"receipt":"00000000-0000-0000-0000-000000202002/b.pdf"}') ->> 'reason' = 'file');
reset role; update public.expenses set created_at = now() - interval '2 days' where id = current_setting('t.x')::uuid; set role authenticated;
select set_config('t.y', pg_temp.save(jsonb_build_object('id', current_setting('t.x'), 'amount', 21)) ->> 'id', false);
select pg_temp.t('nach 24 Stunden: alte Fassung bleibt, Beleg wandert mit', (select deleted_at is not null and amount = 20 from public.expenses where id = current_setting('t.x')::uuid) and (select replaces_id = current_setting('t.x')::uuid and receipt_url is not null and amount = 21 from public.expenses where id = current_setting('t.y')::uuid));
select pg_temp.t('alte Fassung nicht noch einmal änderbar', pg_temp.save(jsonb_build_object('id', current_setting('t.x'))) ->> 'reason' = 'missing');

-- andere Rollen
set request.jwt.claim.sub = :V;
select pg_temp.t('fremde Ausgaben und Belege unsichtbar', (select count(*) = 0 from public.expenses) and (select count(*) = 0 from storage.objects where bucket_id = 'expense-receipts') and pg_temp.n('expense') = 0 and public.razom_expense_delete(current_setting('t.y')::uuid) ->> 'reason' = 'missing' and pg_temp.save(jsonb_build_object('id', current_setting('t.y'))) ->> 'reason' = 'missing');
select pg_temp.t('Vera: nur ihr Auftrag', pg_temp.n('income') = 50 and pg_temp.n('fee') = 5);
set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde: kein Zugang', pg_temp.err('select pg_temp.f()') = 'P0001' and pg_temp.save('{}') ->> 'reason' = 'access');
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('Gast: kein Zugang', pg_temp.err('select public.razom_finance(''2019-01-01'', ''2019-12-31'')') = '42501' and pg_temp.err('select * from public.expenses') = '42501' and pg_temp.err('select public.razom_expense_save(''{}'')') = '42501');

-- Admin: 35 Vermerk + 80 − 30 Vorauszahlung + 15 Provision anderer = 100; Stripe 1,30
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Admin sieht keine Ausgaben und Belege der Dolmetscher', (select count(*) = 0 from public.expenses) and (select count(*) = 0 from storage.objects where bucket_id = 'expense-receipts') and pg_temp.save(jsonb_build_object('id', current_setting('t.y'))) ->> 'reason' = 'missing');
select pg_temp.t('Einnahmen, Provision anderer, Stripe-Gebühr', pg_temp.n('income') = 100 and pg_temp.n('commission') = 15 and pg_temp.n('fee') = 1.30 and pg_temp.n('stripe') = 1.30 and pg_temp.n('undated') = 1);
-- alle Aufträge: 60 (e1 mit Guthaben) + 100 + 25 + 35 + 50
select pg_temp.t('Umsatz aller bezahlten Aufträge', (pg_temp.f() ->> 'gmv')::numeric = 270);
select pg_temp.t('Kunden anderer Dolmetscher stehen nicht in der Liste', not exists (select 1 from jsonb_array_elements(pg_temp.f(true) -> 'rows') x where x ->> 'src' = 'commission' and x ->> 'who' = 'Karla Kundin'));
insert into storage.objects (bucket_id, name) values ('expense-receipts', '00000000-0000-0000-0000-0000000000ad/r.jpg');
select pg_temp.save('{"amount":40,"category":"accounting","receipt":"00000000-0000-0000-0000-0000000000ad/r.jpg"}');
select pg_temp.t('Ausgabe der Plattform', pg_temp.n('expense') = 40 and pg_temp.n('net') = 58.70 and pg_temp.n('no_receipt') = 0 and (select scope = 'platform' from public.expenses));
select pg_temp.t('Weg zum Ziel: Umsatz und Ergebnis', (select x ? 'gmv' and x ? 'net' and x ? 'revenue' and (x ->> 'net')::numeric = (x ->> 'income')::numeric - (x ->> 'fee')::numeric - (x ->> 'expense')::numeric from public.razom_roadmap_metrics() x));
set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher sieht Ausgaben der Plattform nicht', (select count(*) = 0 from public.expenses where scope = 'platform'));
select pg_temp.t('Auskunft enthält die eigenen Ausgaben', (select jsonb_array_length(x -> 'data' -> 'expenses') >= 2 from public.razom_my_data_export() x));
select pg_temp.t('frisch gelöscht: ganz weg', (public.razom_expense_delete(current_setting('t.y')::uuid) ->> 'ok')::boolean);
select pg_temp.t('und kommt nicht wieder', not exists (select 1 from public.expenses where id = current_setting('t.y')::uuid));

-- Schalter wieder aus: eigene Einträge bleiben, zählen nicht; Zusatzfunktion zählt einmal als Ausgabe, nicht als Provision
reset role; reset request.jwt.claim.sub; update public.platform_settings set expense_receipts_on = false, translator_expenses_on = false;
select set_config('t.a', gen_random_uuid()::text, false), set_config('t.n', (select count(*) from public.expenses where user_id = :T)::text, false);
insert into public.expenses (id, user_id, scope, date, amount, category, description, origin) values (current_setting('t.a')::uuid, :T, 'translator', '2019-04-01', 7, 'software', 'Zusatz', 'addon');
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('nur Zusatzfunktionen zählen', current_setting('t.n')::int > 0 and pg_temp.n('expense') = 7 and pg_temp.n('fee') = 10 and pg_temp.n('net') = pg_temp.n('income') - 17 and pg_temp.f() #>> '{expenses,0,addon}' = 'true' and jsonb_array_length(pg_temp.f() -> 'expenses') = 1);
select pg_temp.t('Zusatzfunktion nicht änderbar und nicht selbst setzbar', public.razom_expense_delete(current_setting('t.a')::uuid) ->> 'reason' = 'missing' and pg_temp.save(jsonb_build_object('id', current_setting('t.a'))) ->> 'reason' = 'access');
set request.jwt.claim.sub = :A;
select pg_temp.t('Admin: Ausgaben ja, Belege aus', pg_temp.f() ->> 'edit' = 'true' and pg_temp.f() ->> 'files' = 'false' and pg_temp.save('{"receipt":"00000000-0000-0000-0000-0000000000ad/x.jpg"}') ->> 'reason' = 'files_off' and (select count(*) = 1 from storage.objects where bucket_id = 'expense-receipts'));

-- Kundin gelöscht: kein Name; Konto des Dolmetschers gelöscht: seine Ausgaben weg, Dateien zur Löschung gemeldet
reset role; reset request.jwt.claim.sub;
select public.razom_erase_profile(:K, 'test');
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('gelöschte Kundin ohne Namen, Beträge bleiben', pg_temp.n('income') = 175 and not exists (select 1 from jsonb_array_elements(pg_temp.f(true) -> 'rows') x where x ->> 'who' ~ 'Karla'));
reset role; reset request.jwt.claim.sub;
select public.razom_erase_profile(:T, 'test');
update storage.objects set created_at = now() - interval '2 days' where bucket_id = 'expense-receipts';
select pg_temp.t('Ausgaben des Dolmetschers gelöscht, Ausgabe der Plattform bleibt', not exists (select 1 from public.expenses where user_id = :T) and exists (select 1 from public.expenses where user_id = :A) and (select array_agg(x) = array['00000000-0000-0000-0000-000000202002/a.pdf'] from public.razom_expense_orphans() x));
delete from public.expenses where user_id = :A; delete from storage.objects where bucket_id = 'expense-receipts'; delete from public.stripe_fees;
update public.platform_settings set expense_receipts_on = false, translator_expenses_on = false;
