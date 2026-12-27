-- RAZOM · Teil 150: Erinnerungen und Mahnungen zustellen, Briefaufträge. Läuft nach kategorien.test.sql in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   150 %', label; else raise exception 'FAIL 150 %', label; end if; end $$;
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   150 % (%)', label, left(sqlerrm, 60); return; end if;
    raise exception 'FAIL 150 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 150 %: kein Fehler', label;
end $$;
create function pg_temp.late(d text) returns void language sql security definer as $$ update public.tasks set due_date = public.invoice_berlin_today() - 3 where document_id = d::uuid $$;
create function pg_temp.send(d text, lvl text, fee numeric, ch text, p text default '{}') returns text language sql as $$
  select format('select public.razom_ws_remind_send(%L, %L, %s, public.invoice_berlin_today() + 7, %L, %L)', d, lvl, fee, ch, p) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000150001', 'd1@x.de'), ('00000000-0000-0000-0000-000000150002', 'd2@x.de'), ('00000000-0000-0000-0000-000000150009', 'adm150@x.de');
insert into public.profiles (id, email, full_name, role, address, is_verified) values
  ('00000000-0000-0000-0000-000000150001', 'd1@x.de', 'Dora Test', 'translator', 'Musterweg 1, 71638 Ludwigsburg', true),
  ('00000000-0000-0000-0000-000000150002', 'd2@x.de', 'Dino Test', 'translator', 'Musterweg 2, 71638 Ludwigsburg', true),
  ('00000000-0000-0000-0000-000000150009', 'adm150@x.de', 'Ada Admin', 'admin', '', true);
update public.profiles set role = 'translator', is_verified = true, has_tax_number = true, tax_verified = true, tax_number = '71/123/45680', is_kleinunternehmer = true where id in ('00000000-0000-0000-0000-000000150001', '00000000-0000-0000-0000-000000150002');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-000000150009';
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, translator_id, status, client_name, order_date) values
  ('d1', '00000000-0000-0000-0000-000000139003', '00000000-0000-0000-0000-000000150001', 'angenommen', 'Kira Kundin', '2026-12-20'),
  ('d2', null, '00000000-0000-0000-0000-000000150001', 'angenommen', 'Ohne App', '2026-12-20');
update public.orders set translator_id = '00000000-0000-0000-0000-000000150001', status = 'angenommen' where id in ('d1', 'd2');
select set_config('razom.trusted', '', false);

set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150001';
select public.razom_ws_save(x, '{"items":[{"title":"Begleitung","qty":2,"unit":"hour","unit_price":30}]}') from unnest(array['d1', 'd2']) x;
select set_config('t.d1', public.razom_ws_issue('d1', 'RE', '{}', public.invoice_berlin_today()) ->> 'id', false), set_config('t.d2', public.razom_ws_issue('d2', 'RE', '{}', public.invoice_berlin_today()) ->> 'id', false);

-- vor Ablauf
select pg_temp.err('vor Ablauf keine Erinnerung', 'RAZOM_WS:not_overdue', pg_temp.send(current_setting('t.d1'), 'reminder', 0, 'app'));
select pg_temp.late(current_setting('t.d1')), pg_temp.late(current_setting('t.d2'));
select pg_temp.t('Wege: App ja, Briefpreis noch leer', (select (x ->> 'app')::boolean and (x ->> 'overdue')::boolean and x -> 'letter_price' = 'null' and x -> 'letters' = '[]' from public.razom_ws_reminders(current_setting('t.d1')::uuid) x));

-- Erinnerung: kostenlos, kein Beleg bei falschem Weg
select pg_temp.err('Erinnerung bleibt kostenlos', 'RAZOM_WS:fee', pg_temp.send(current_setting('t.d1'), 'reminder', 1, 'app'));
select pg_temp.err('E-Mail-Adresse geprüft', 'RAZOM_WS:email', pg_temp.send(current_setting('t.d1'), 'reminder', 0, 'email', '{"email":"a@b.de, c@d.de"}'));
select pg_temp.err('Erinnerung nicht per Brief', 'RAZOM_WS:level', pg_temp.send(current_setting('t.d1'), 'reminder', 0, 'post', '{"ack":true}'));
select pg_temp.err('Kunde ohne App', 'RAZOM_WS:no_app', pg_temp.send(current_setting('t.d2'), 'reminder', 0, 'app'));
select pg_temp.t('danach kein Beleg MA', not exists (select 1 from public.documents where order_id in ('d1', 'd2') and type = 'MA'));
select set_config('t.m1', public.razom_ws_remind_send(current_setting('t.d1')::uuid, 'reminder', 0, public.invoice_berlin_today() + 7, 'app') #>> '{document,id}', false);
select pg_temp.t('Rechnung unverändert, Beleg MA und Zustellung da', (select d.total = 60 and d.due_date = public.invoice_berlin_today() from public.documents d where d.id = current_setting('t.d1')::uuid)
  and (select status = 'sent' and channel = 'app' and price_eur = 0 from public.reminder_deliveries where document_id = current_setting('t.m1')::uuid));
select pg_temp.t('zusätzlich per E-Mail: wartet auf den Versand', (select x ->> 'status' = 'pending' and x ->> 'to' = 'kira@example.org' from public.razom_ws_deliver(current_setting('t.m1')::uuid, 'email', '{"email":" Kira@Example.org "}') x));
select pg_temp.err('Ergebnis nicht selbst setzbar', 'permission denied', $q$update public.reminder_deliveries set status = 'sent'$q$);

-- Kundin sieht genau das eigene Schreiben
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139003';
select pg_temp.t('Kundin sieht die Erinnerung', (select jsonb_array_length(x) = 1 and x -> 0 -> 'snapshot' ->> 'level' = 'reminder' and (x -> 0 ->> 'remaining')::numeric = 60 from public.razom_my_reminders() x));
select pg_temp.t('Kundin liest keine Zustellungen', not exists (select 1 from public.reminder_deliveries));
select pg_temp.err('Kundin: keine Briefliste', 'RAZOM_WS:access', 'select public.razom_letters_admin()');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150002';
select pg_temp.t('fremder Dolmetscher sieht nichts', not exists (select 1 from public.reminder_deliveries) and public.razom_my_reminders() = '[]');
select pg_temp.err('fremdes Schreiben nicht zustellbar', 'RAZOM_WS:not_found', format('select public.razom_ws_deliver(%L, ''app'')', current_setting('t.m1')));
select pg_temp.err('fremde Rechnung nicht lesbar', 'RAZOM_WS:not_found', format('select public.razom_ws_reminders(%L)', current_setting('t.d1')));

-- Brief
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150001';
select pg_temp.late(current_setting('t.d1'));
select pg_temp.err('Brief ohne Preis: aus', 'RAZOM_WS:letter_off', pg_temp.send(current_setting('t.d1'), 'mahnung_1', 1.5, 'post', '{"ack":true}'));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150009';
update public.platform_settings set postal_letter_price = 3.5;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150001';
select pg_temp.err('Brief nur mit Auftrag', 'RAZOM_WS:letter_ack', pg_temp.send(current_setting('t.d1'), 'mahnung_1', 1.5, 'post'));
select pg_temp.err('Preis hat sich geändert', 'RAZOM_WS:letter_price', pg_temp.send(current_setting('t.d1'), 'mahnung_1', 1.5, 'post', '{"ack":true,"price":2,"address":"Kundenweg 3, 70173 Stuttgart"}'));
select pg_temp.err('Brief nur mit Anschrift', 'RAZOM_WS:letter_address', pg_temp.send(current_setting('t.d1'), 'mahnung_1', 1.5, 'post', '{"ack":true,"price":3.5,"address":"Stuttgart"}'));
select set_config('t.r', public.razom_ws_remind_send(current_setting('t.d1')::uuid, 'mahnung_1', 1.5, public.invoice_berlin_today() + 7, 'post', '{"ack":true,"price":3.5,"address":"Kundenweg 3, 70173 Stuttgart"}')::text, false);
select pg_temp.t('Porto steht nicht auf dem Beleg: 60 + 1,50', (select (x #>> '{document,total}')::numeric = 61.5 and (x #>> '{delivery,price}')::numeric = 3.5 and x #>> '{delivery,status}' = 'open' from (select current_setting('t.r')::jsonb x) z));
select pg_temp.err('kein zweiter Brief', 'RAZOM_WS:letter_twice', format('select public.razom_ws_deliver(%L, ''post'', ''{"ack":true,"price":3.5,"address":"Kundenweg 3, 70173 Stuttgart"}'')', current_setting('t.r')::jsonb #>> '{document,id}'));
select pg_temp.err('Dolmetscher setzt keinen Stand', 'RAZOM_WS:access', format('select public.razom_letter_set(%L, ''sent'')', current_setting('t.r')::jsonb #>> '{delivery,id}'));
select pg_temp.t('zurückgezogen', public.razom_ws_letter_cancel((current_setting('t.r')::jsonb #>> '{delivery,id}')::uuid) ->> 'status' = 'cancelled');
select set_config('t.l', public.razom_ws_deliver((current_setting('t.r')::jsonb #>> '{document,id}')::uuid, 'post', '{"ack":true,"price":3.5,"address":"Kundenweg 3, 70173 Stuttgart"}') ->> 'id', false);

set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150009';
select pg_temp.t('Admin: ein offener Brief mit Anschrift und Beleg', (select jsonb_array_length(x) = 1 and x -> 0 -> 'recipient' ->> 'address' like 'Kundenweg%' and x -> 0 -> 'snapshot' ->> 'type' = 'MA' and x -> 0 ->> 'owner' = 'Dora Test' from public.razom_letters_admin() x));
select pg_temp.t('gedruckt, dann aufgegeben', public.razom_letter_set(current_setting('t.l')::uuid, 'printed') ->> 'status' = 'printed' and public.razom_letter_set(current_setting('t.l')::uuid, 'sent') ->> 'status' = 'sent');
select pg_temp.t('danach in der Ablage, bezahlt vermerkbar', jsonb_array_length(public.razom_letters_admin()) = 0 and (public.razom_letter_set(current_setting('t.l')::uuid, 'paid') ->> 'paid')::boolean and exists (select 1 from jsonb_array_elements(public.razom_letters_admin(true)) e where e ->> 'id' = current_setting('t.l')));
select pg_temp.err('unbekannter Schritt', 'RAZOM_WS:letter_state', format('select public.razom_letter_set(%L, ''x'')', current_setting('t.l')));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150001';
select pg_temp.err('verschickter Brief nicht zurückziehbar', 'RAZOM_WS:letter_state', format('select public.razom_ws_letter_cancel(%L)', current_setting('t.l')));
select pg_temp.t('Verlauf an der Rechnung', (select jsonb_array_length(x -> 'letters') = 2 and jsonb_array_length(x -> 'letters' -> 1 -> 'sent') = 2 from public.razom_ws_reminders(current_setting('t.d1')::uuid) x));

-- bezahlt: Schreiben verschwinden bei der Kundin, nichts mehr zustellbar
select public.razom_ws_pay_add('d1', 61.5, 'Banküberweisung', public.invoice_berlin_today());
select pg_temp.err('bezahlt: keine Zustellung', 'RAZOM_WS:paid', format('select public.razom_ws_deliver(%L, ''app'')', current_setting('t.m1')));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000139003';
select pg_temp.t('bezahlt: Kundin sieht nichts mehr', public.razom_my_reminders() = '[]');

-- Löschung und Aufräumen
reset role; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000150009';
update public.reminder_deliveries set updated_at = now() - interval '91 days' where id = current_setting('t.l')::uuid;
select pg_temp.t('Aufräumen trifft nur den alten Brief', public.razom_deliveries_cleanup() = 1);
select pg_temp.t('Anschrift nach 90 Tagen weg', (select recipient = '{}' from public.reminder_deliveries where id = current_setting('t.l')::uuid));
select set_config('razom.trusted', '1', false);
update public.orders set client_name = '' where id = 'd1';
select pg_temp.t('Name gelöscht: alle Empfänger leer', not exists (select 1 from public.reminder_deliveries where order_id = 'd1' and recipient <> '{}'));
select set_config('razom.trusted', '', false);
update public.platform_settings set postal_letter_price = null;
set role anon; reset request.jwt.claim.sub;
select pg_temp.err('anon ruft nichts auf', 'permission denied', 'select public.razom_my_reminders()');
reset role;
