-- RAZOM · Teil 165: Plan für heute. Läuft zuletzt in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   165 %', label; else raise exception 'FAIL 165 %', label; end if; end $$;
create function pg_temp.it(p jsonb, id text) returns jsonb language sql as $$ select x from jsonb_array_elements(p -> 'items') x where x ->> 'entity_id' = id $$;
create function pg_temp.berlin(h integer, f text) returns text language sql as $$ select to_char((now() + make_interval(hours => h)) at time zone 'Europe/Berlin', f) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
reset role;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000165001', 'k165@x.de'), ('00000000-0000-0000-0000-000000165002', 'd165@x.de'), ('00000000-0000-0000-0000-000000165003', 'd165b@x.de'), ('00000000-0000-0000-0000-000000165009', 'adm165@x.de');
insert into public.profiles (id, email, full_name, role) values
  ('00000000-0000-0000-0000-000000165001', 'k165@x.de', 'Klara Test', 'client'), ('00000000-0000-0000-0000-000000165002', 'd165@x.de', 'Daria Neu', 'translator'),
  ('00000000-0000-0000-0000-000000165003', 'd165b@x.de', 'Denis Ohne', 'translator'), ('00000000-0000-0000-0000-000000165009', 'adm165@x.de', 'Ada Plan', 'admin');
select set_config('razom.trusted', '1', false);
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-000000165009';
update public.profiles set role = 'translator', is_verified = false, has_tax_number = (id = '00000000-0000-0000-0000-000000165002') where id in ('00000000-0000-0000-0000-000000165002', '00000000-0000-0000-0000-000000165003');

-- leerer Stand als Vergleich
create temp table base165 (p jsonb); grant all on base165 to authenticated;
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000165009';
insert into base165 select public.razom_day_plan();
reset role;
insert into public.orders (id, client_id, status, client_name, order_date, event_time, created_at) values
  ('p-20h',  '00000000-0000-0000-0000-000000165001', 'offen', 'Klara Test', pg_temp.berlin(20, 'YYYY-MM-DD'), pg_temp.berlin(20, 'HH24:MI'), now()),
  ('p-50h',  '00000000-0000-0000-0000-000000165001', 'offen', 'Klara Test', pg_temp.berlin(50, 'YYYY-MM-DD'), pg_temp.berlin(50, 'HH24:MI'), now()),
  ('p-neu',  '00000000-0000-0000-0000-000000165001', 'offen', 'Klara Test', pg_temp.berlin(480, 'YYYY-MM-DD'), '10:00', now()),
  ('p-alt',  '00000000-0000-0000-0000-000000165001', 'offen', 'Klara Test', pg_temp.berlin(480, 'YYYY-MM-DD'), '10:00', now() - interval '3 days'),
  ('p-weg',  '00000000-0000-0000-0000-000000165001', 'offen', 'Klara Test', pg_temp.berlin(-30, 'YYYY-MM-DD'), '10:00', now() - interval '3 days'),
  ('p-koll', '00000000-0000-0000-0000-000000165001', 'offen', 'Klara Test', pg_temp.berlin(20, 'YYYY-MM-DD'), pg_temp.berlin(20, 'HH24:MI'), now()),
  ('p-streit', '00000000-0000-0000-0000-000000165001', 'abgeschlossen', 'Klara Test', pg_temp.berlin(-72, 'YYYY-MM-DD'), '10:00', now() - interval '5 days'),
  ('p-note', '00000000-0000-0000-0000-000000165001', 'abgeschlossen', 'Klara Test', pg_temp.berlin(-72, 'YYYY-MM-DD'), '10:00', now() - interval '5 days');
-- Trigger können Status und Zeitpunkt beim Anlegen festlegen: hier den gewünschten Stand setzen
update public.orders set status = 'offen', translator_id = null where id in ('p-20h', 'p-50h', 'p-neu', 'p-alt', 'p-weg', 'p-koll');
update public.orders set created_at = now() - interval '3 days' where id in ('p-alt', 'p-weg');
insert into public.order_handovers (order_id, status, taker_name) values ('p-koll', 'freigegeben', 'Kollege');
update public.orders set status = 'abgeschlossen', created_at = now() - interval '5 days' where id in ('p-streit', 'p-note');
update public.orders set dispute_status = 'open', dispute_note = 'Zu spät gekommen', dispute_at = now() where id = 'p-streit';
insert into public.order_feedback (order_id, client_id, rating, comment, rated_at) values ('p-note', '00000000-0000-0000-0000-000000165001', 2, 'Unfreundlich', now());
insert into public.security_audit_logs (kind, severity, actor_kind, details) select 'auth_failed', 'info', 'anon', '{"fn":"telegram-auth","reason":"expired"}' from generate_series(1, 20);
insert into public.client_error_logs (kind, screen, message) values ('net', 'login', 'POST → 500'), ('js', 'gesuch', 'x');

set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000165009';
create temp table plan165 as select public.razom_day_plan() p;
select pg_temp.t('Termin in 20 Stunden: Stufe 3', (select pg_temp.it(p, 'p-20h') ->> 'level' = '3' and pg_temp.it(p, 'p-20h') ->> 'category' = 'unmatched_order' from plan165));
select pg_temp.t('Termin in 50 Stunden: Stufe 2, seit 3 Tagen offen: Stufe 1', (select pg_temp.it(p, 'p-50h') ->> 'level' = '2' and pg_temp.it(p, 'p-alt') ->> 'level' = '1' from plan165));
select pg_temp.t('neu und weit weg, abgelaufen, an Kollegen übergeben: nicht dabei', (select pg_temp.it(p, 'p-neu') is null and pg_temp.it(p, 'p-weg') is null and pg_temp.it(p, 'p-koll') is null from plan165));
select pg_temp.t('Streitfall und schlechte Bewertung', (select pg_temp.it(p, 'p-streit') ->> 'code' = 'dispute' and pg_temp.it(p, 'p-streit') ->> 'level' = '3' and pg_temp.it(p, 'p-note') ->> 'rating' = '2' from plan165));
select pg_temp.t('Prüfung: mit Steuernummer Stufe 2, ohne Stufe 1', (select pg_temp.it(p, '00000000-0000-0000-0000-000000165002') ->> 'code' = 'account' and pg_temp.it(p, '00000000-0000-0000-0000-000000165003') ->> 'code' = 'no_tax' from plan165));
select pg_temp.t('abgelaufene Telegram-Daten sind kein Fehler, App-Fehler der Anmeldung schon', (select pg_temp.it(a.p, 'telegram-auth') is not distinct from pg_temp.it(b.p, 'telegram-auth') from plan165 a, base165 b)
  and (select (pg_temp.it(p, 'app-login') ->> 'count')::int = coalesce((select (pg_temp.it(b.p, 'app-login') ->> 'count')::int from base165 b), 0) + 1 from plan165));
select pg_temp.t('vier neue Aufträge gezählt', (select (plan165.p #>> '{quick_stats,new_orders}')::int - (b.p #>> '{quick_stats,new_orders}')::int = 4 from plan165, base165 b));
select pg_temp.t('sortiert: Stufen fallen', (select bool_and(l <= pl) from (select (x ->> 'level')::int l, lag((x ->> 'level')::int, 1, 3) over (order by n) pl from plan165, jsonb_array_elements(p -> 'items') with ordinality y(x, n)) z));
select pg_temp.t('fremde Rechnungen zählen nicht', (select (p #>> '{quick_stats,open_invoices_count}')::int = 0 and not exists (select 1 from jsonb_array_elements(p -> 'items') x where x ->> 'category' = 'unpaid_invoice') from plan165));

-- eigene überfällige Rechnung
reset role; select set_config('razom.trusted', '1', false);
update public.orders set translator_id = '00000000-0000-0000-0000-000000165009' where id = 'p-note';
update public.profiles set tax_number = '71/123/45681', has_tax_number = true, tax_verified = true, is_kleinunternehmer = true, address = 'Musterweg 5, 71638 Ludwigsburg' where id = '00000000-0000-0000-0000-000000165009';
select set_config('razom.trusted', '', false);
set role authenticated;
select public.razom_ws_save('p-note', '{"items":[{"title":"Begleitung","qty":2,"unit":"hour","unit_price":30}]}');
select set_config('t.re165', public.razom_ws_issue('p-note', 'RE', '{}', public.invoice_berlin_today()) ->> 'id', false);
select pg_temp.t('heute fällig: offen, aber nicht überfällig', (select (p #>> '{quick_stats,open_invoices_count}')::int = 1 and pg_temp.it(p, current_setting('t.re165')) is null from (select public.razom_day_plan() p) z));
reset role; update public.tasks set due_date = public.invoice_berlin_today() - 15 where document_id = current_setting('t.re165')::uuid; set role authenticated;
select pg_temp.t('15 Tage überfällig: Stufe 3 mit Rest 60 €', (select x ->> 'level' = '3' and (x ->> 'amount')::numeric = 60 and x ->> 'days' = '15' and x ->> 'order_id' = 'p-note' from (select pg_temp.it(public.razom_day_plan(), current_setting('t.re165')) x) z));

-- Zugriff
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000165001';
select pg_temp.t('Kundin bekommt nichts', public.razom_day_plan() = '{"ok": false, "reason": "admin"}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000165002';
select pg_temp.t('Dolmetscherin bekommt nichts', public.razom_day_plan() = '{"ok": false, "reason": "admin"}');
reset role;
select pg_temp.t('ohne Anmeldung nicht aufrufbar', not has_function_privilege('anon', 'public.razom_day_plan()', 'execute'));
