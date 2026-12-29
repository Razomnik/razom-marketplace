-- RAZOM · Teil 169: Nächster Schritt je Kunde. Läuft zuletzt in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   169 %', label; else raise exception 'FAIL 169 %', label; end if; end $$;
create function pg_temp.berlin(h integer, f text) returns text language sql as $$ select to_char((now() + make_interval(hours => h)) at time zone 'Europe/Berlin', f) $$;
create function pg_temp.cid() returns uuid language sql as $$ select '00000000-0000-0000-0000-0000001690c1'::uuid $$;
create function pg_temp.st() returns jsonb language sql as $$ select public.razom_client_step(pg_temp.cid()) $$;
create function pg_temp.is(label text, c text, s text, g text, b text) returns void language plpgsql as $$
declare r jsonb := pg_temp.st(); begin perform pg_temp.t(label || case when r ->> 'code' = c then '' else ' → ' || r::text end, r ->> 'code' = c and r ->> 'stage' = s and r ->> 'goal' = g and r ->> 'button' = b); end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
create function pg_temp.adm() returns void language sql as $$ select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000169009', false) $$;
reset role;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000169001', 'k169@x.de'), ('00000000-0000-0000-0000-000000169009', 'adm169@x.de'), ('00000000-0000-0000-0000-000000169002', 'd169@x.de');
insert into public.profiles (id, email, full_name, role) values ('00000000-0000-0000-0000-000000169001', 'k169@x.de', 'Klara Schritt', 'client'),
  ('00000000-0000-0000-0000-000000169009', 'adm169@x.de', 'Ada Schritt', 'admin'), ('00000000-0000-0000-0000-000000169002', 'd169@x.de', 'Dora Geheim', 'translator');
select set_config('razom.trusted', '1', false);
update public.profiles set role = 'admin', tax_number = '71/123/45682', has_tax_number = true, tax_verified = true, is_kleinunternehmer = true, address = 'Musterweg 5, 71638 Ludwigsburg' where id = '00000000-0000-0000-0000-000000169009';
delete from public.clients where profile_id = '00000000-0000-0000-0000-000000169001';
insert into public.clients (id, full_name, profile_id, phone, email) values (pg_temp.cid(), 'Klara Schritt', '00000000-0000-0000-0000-000000169001', '+4915112316900', 'k169@x.de');
delete from public.client_coupons where client_id = pg_temp.cid();
select pg_temp.adm();

select pg_temp.is('neu', 'welcome', 'new', 'complete_booking', 'create_order');
select pg_temp.t('ohne Hinweis auf die Sprache: Deutsch, als Vermutung markiert', pg_temp.st() ->> 'lang' = 'de' and pg_temp.st() ->> 'lang_src' = 'guess');
insert into public.client_coupons (client_id, kind, title, amount_eur, expires_at) values (pg_temp.cid(), 'personal', 'Willkommen', 5, current_date + 30);
select pg_temp.is('vorhandener Gutschein', 'coupon', 'new', 'offer_referral_or_coupon', 'create_order');
select pg_temp.t('Betrag und Grenze aus den Regeln', (pg_temp.st() #>> '{x,amount}')::numeric = 5 and (pg_temp.st() #>> '{x,from}')::numeric >= 25);

update public.profiles set translator_status = 'pending' where id = '00000000-0000-0000-0000-000000169001';
select pg_temp.is('Bewerbung als Dolmetscher: keine Werbung', 'applicant', 'new', 'complete_booking', 'none');
update public.profiles set translator_status = 'none' where id = '00000000-0000-0000-0000-000000169001';

-- Anfrage ohne App-Konto, nur über die Telefonnummer
insert into public.orders (id, status, client_name, contact_phone, order_date, event_time, language, created_at) values ('s-web', 'offen', 'Klara', '+49 151 12316900', pg_temp.berlin(240, 'YYYY-MM-DD'), '10:00', 'Ukrainisch', now() - interval '1 day');
update public.orders set status = 'offen', translator_id = null where id = 's-web';
select pg_temp.is('offene Anfrage, über Telefon gefunden', 'open', 'waiting_match', 'complete_booking', 'open_order');
select pg_temp.t('Sprache aus dem Auftrag nur vermutet', pg_temp.st() ->> 'lang' = 'uk' and pg_temp.st() ->> 'lang_src' = 'guess');
update public.profiles set locale = 'ru' where id = '00000000-0000-0000-0000-000000169001';
select pg_temp.t('Einstellung der App geht vor', pg_temp.st() ->> 'lang' = 'ru' and pg_temp.st() ->> 'lang_src' = 'app');
update public.orders set order_date = null, event_time = null where id = 's-web';
select pg_temp.is('Datum fehlt', 'details', 'waiting_match', 'confirm_time', 'open_order');

insert into public.orders (id, client_id, status, client_name, order_date, event_time, created_at, price) values
  ('s-1', '00000000-0000-0000-0000-000000169001', 'offen', 'Klara', pg_temp.berlin(200, 'YYYY-MM-DD'), '11:00', now(), 60);
update public.orders set status = 'angenommen', translator_id = '00000000-0000-0000-0000-000000169002' where id = 's-1';
delete from public.orders where id = 's-web';
select pg_temp.is('bestätigter Termin', 'meet', 'scheduled', 'confirm_time', 'open_order');
select pg_temp.t('keine Daten der Dolmetscherin', pg_temp.st()::text !~ '(Dora|169002|d169)');
insert into public.order_price_offers (order_id, translator_id, client_id, total, snapshot, status) values ('s-1', '00000000-0000-0000-0000-000000169002', '00000000-0000-0000-0000-000000169001', 60, '{}', 'sent');
select pg_temp.is('Preisfrage offen', 'price', 'waiting_match', 'complete_booking', 'open_order');
delete from public.order_price_offers where order_id = 's-1';
update public.orders set order_date = pg_temp.berlin(20, 'YYYY-MM-DD'), event_time = pg_temp.berlin(20, 'HH24:MI') where id = 's-1';
select pg_temp.t('Termin in 20 Stunden: bald', (pg_temp.st() #>> '{x,soon}')::boolean and pg_temp.st() ->> 'code' = 'meet');
update public.orders set order_date = pg_temp.berlin(-48, 'YYYY-MM-DD'), event_time = '09:00' where id = 's-1';
delete from public.order_feedback where order_id = 's-1';
select pg_temp.is('nach dem Termin', 'feedback', 'post_service', 'ask_feedback', 'leave_review');
insert into public.order_feedback (order_id, client_id, asked_at) values ('s-1', '00000000-0000-0000-0000-000000169001', now());
select pg_temp.is('schon gefragt: nicht noch einmal, frischer Auftrag: kein Gutschein', 'idle', 'post_service', 'complete_booking', 'none');

-- eigene Rechnung des Admins
update public.orders set translator_id = '00000000-0000-0000-0000-000000169009' where id = 's-1';
select set_config('razom.trusted', '', false);
set role authenticated;
select public.razom_ws_save('s-1', '{"items":[{"title":"Begleitung","qty":2,"unit":"hour","unit_price":30}]}');
select set_config('t.re169', public.razom_ws_issue('s-1', 'RE', '{}', public.invoice_berlin_today() + 7) ->> 'id', false);
select pg_temp.is('Rechnung noch nicht fällig', 'bill', 'unpaid_invoice', 'collect_payment', 'pay_invoice');
reset role; update public.tasks set due_date = public.invoice_berlin_today() - 3 where document_id = current_setting('t.re169')::uuid; set role authenticated;
select pg_temp.is('Rechnung überfällig', 'overdue', 'unpaid_invoice', 'collect_payment', 'pay_invoice');
select pg_temp.t('Rest und Tage', (pg_temp.st() #>> '{x,amount}')::numeric = 60 and pg_temp.st() #>> '{x,days}' = '3');
reset role; update public.order_accounts set owner_id = '00000000-0000-0000-0000-000000169002' where order_id = 's-1';
select pg_temp.t('Rechnung einer anderen Person zählt nicht', pg_temp.st() ->> 'code' = 'idle');
update public.order_accounts set owner_id = '00000000-0000-0000-0000-000000169009' where order_id = 's-1';

-- Chat: unbeantwortet, heikle Themen
insert into public.client_chat_threads (client_id, lang) values ('00000000-0000-0000-0000-000000169001', 'uk') on conflict (client_id) do update set lang = 'uk', last_owner_at = null;
select pg_temp.t('Vorgabewert des Chats zählt nicht als Sprache', pg_temp.st() ->> 'lang' = 'ru');
insert into public.client_chat (id, client_id, role, body, for_owner) values (gen_random_uuid(), '00000000-0000-0000-0000-000000169001', 'client', 'Дякую, а який поверх?', true);
select pg_temp.t('Nachricht wartet, Schritt bleibt, Sprache aus dem Chat', pg_temp.st() ->> 'waiting_since' is not null and pg_temp.st() ->> 'code' = 'overdue' and not (pg_temp.st() ->> 'escalate')::boolean and pg_temp.st() ->> 'lang' = 'uk');
insert into public.client_chat (id, client_id, role, body, for_owner) values (gen_random_uuid(), '00000000-0000-0000-0000-000000169001', 'client', 'Видаліть, будь ласка, всі мої дані', true);
select pg_temp.t('Stichwortprüfung bis zur Freigabe von 10aa aus', pg_temp.st() ->> 'code' = 'overdue' and pg_temp.st() ->> 'waiting_since' is not null);
create or replace function public.razom_client_flag_on() returns boolean language sql immutable set search_path = public as $$ select true $$;
select pg_temp.is('Daten löschen: Admin', 'dsgvo', 'at_risk', 'escalate', 'contact_support');
select pg_temp.t('escalate gesetzt', (pg_temp.st() ->> 'escalate')::boolean);
update public.client_chat_threads set last_owner_at = now() + interval '1 second' where client_id = '00000000-0000-0000-0000-000000169001';
select pg_temp.t('nach der Antwort wieder normal', pg_temp.st() ->> 'code' = 'overdue' and pg_temp.st() ->> 'waiting_since' is null);
select set_config('razom.trusted', '1', false);
update public.orders set dispute_status = 'open' where id = 's-1';
select pg_temp.is('Streitfall geht vor Rechnung', 'dispute', 'at_risk', 'escalate', 'contact_support');
update public.orders set dispute_status = null where id = 's-1';
update public.clients set is_blocked = true where id = pg_temp.cid();
select pg_temp.t('gesperrt: nichts vorschlagen', pg_temp.st() ->> 'code' = 'blocked' and pg_temp.st() ->> 'button' = 'none');
update public.clients set is_blocked = false where id = pg_temp.cid();

-- Wortregeln
select pg_temp.t('heikel: ' || b, public.razom_client_flag(b) is not distinct from f) from (values
  ('Bitte löschen Sie mein Konto', 'dsgvo'), ('Удалите мои данные пожалуйста', 'dsgvo'), ('Хочу удалить аккаунт', 'dsgvo'), ('Видаліть мій профіль', 'dsgvo'),
  ('Верните мне деньги', 'payment'), ('Я уже оплатила этот счёт', 'payment'), ('Поверніть кошти', 'payment'), ('Ich habe schon bezahlt', 'payment'), ('Die Rechnung ist falsch', 'payment'),
  ('Хочу оставить жалобу', 'complaint'), ('Ich möchte mich beschweren', 'complaint'), ('Це скарга', 'complaint'),
  ('Bitte löschen Sie den Termin am Montag', null), ('Удалите заявку, пожалуйста', null), ('Данные паспорта пришлю завтра', null), ('Как оплатить счёт?', null), ('Danke, bis morgen!', null), ('Спасибо, всё отлично', null)) v(b, f);

-- Zugriff
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000169001';
select pg_temp.t('Kundin bekommt nichts', pg_temp.st() = '{"ok": false, "reason": "admin"}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000169002';
select pg_temp.t('Dolmetscherin bekommt nichts', pg_temp.st() = '{"ok": false, "reason": "admin"}');
reset role;
select pg_temp.t('ohne Anmeldung nicht aufrufbar, Wortregel nur intern', not has_function_privilege('anon', 'public.razom_client_step(uuid)', 'execute') and not has_function_privilege('authenticated', 'public.razom_client_flag(text)', 'execute'));
create or replace function public.razom_client_flag_on() returns boolean language sql immutable set search_path = public as $$ select false $$;
