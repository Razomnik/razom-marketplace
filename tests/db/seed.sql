-- Teil 82: Testdaten – ADM (Admin), A (Kunde, Opfer), B (Kunde, Angreifer), T (Dolmetscher). Fiktiv.
-- Testdaten: ADM (Admin), A (Kunde, Opfer), B (Kunde, Angreifer), T (Dolmetscher)
insert into auth.users (id, email, phone) values
 ('00000000-0000-0000-0000-0000000000ad', 'admin@x.de', '+491700000000'),
 ('00000000-0000-0000-0000-00000000000a', 'a@x.de', '+491711111111'),
 ('00000000-0000-0000-0000-00000000000b', 'b@x.de', '+491722222222'),
 ('00000000-0000-0000-0000-00000000000c', 't@x.de', '+491733333333');
insert into public.profiles (id, email, full_name, role, phone, address, city, gdpr_consent, is_verified) values
 ('00000000-0000-0000-0000-0000000000ad', 'admin@x.de', 'Admin', 'admin', '+491700000000', 'Adminstr 1', 'LB', true, true),
 ('00000000-0000-0000-0000-00000000000a', 'a@x.de', 'Anna Opfer', 'client', '+491711111111', 'Geheimweg 7', 'Stuttgart', true, false),
 ('00000000-0000-0000-0000-00000000000b', 'b@x.de', 'Bob Angreifer', 'client', '+491722222222', 'Böseweg 1', 'Berlin', true, false),
 ('00000000-0000-0000-0000-00000000000c', 't@x.de', 'Tanja Dolm', 'translator', '+491733333333', 'Dolmweg 3', 'LB', true, true);
insert into public.telegram_links (user_id, telegram_id) values
 ('00000000-0000-0000-0000-0000000000ad', 1000), ('00000000-0000-0000-0000-00000000000a', 1001),
 ('00000000-0000-0000-0000-00000000000b', 1002), ('00000000-0000-0000-0000-00000000000c', 1003);
insert into public.admin_telegram (telegram_id, profile_id) values (1000, '00000000-0000-0000-0000-0000000000ad');
insert into public.orders (id, client_id, translator_id, status, address, city, client_name, client_phone, price, total, date)
 values ('ord-a-1', '00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000c', 'offen', 'Geheimweg 7', 'Stuttgart', 'Anna Opfer', '+491711111111', 50, 50, '2026-12-20');
insert into public.messages (order_id, sender_id, content) values ('ord-a-1', '00000000-0000-0000-0000-00000000000a', 'Meine Diagnose ist ...');
insert into public.offers (order_id, translator_id, price) values ('ord-a-1', '00000000-0000-0000-0000-00000000000c', 50);
insert into public.client_coupons (client_id, kind, code, title, amount_eur)
 select id, 'birthday', 'BDAY-A', 'Geburtstag', 20 from public.clients where profile_id = '00000000-0000-0000-0000-00000000000a';
insert into public.client_coupons (client_id, kind, code, title, amount_eur)
 select id, 'personal', 'WELC-A', 'Willkommen', 5 from public.clients where profile_id = '00000000-0000-0000-0000-00000000000a';
insert into public.client_admin_notes (profile_id, admin_note) values ('00000000-0000-0000-0000-00000000000a', 'interne Notiz') on conflict do nothing;
insert into public.withdrawals (user_id, consumer_name, email, contract_label) values ('00000000-0000-0000-0000-00000000000a', 'Anna Opfer', 'a@x.de', 'Abo');
insert into public.audit_logs (actor_id, action) values ('00000000-0000-0000-0000-00000000000a', 'login');
insert into public.telegram_bridge_logs (payload) values ('{"x":1}');
insert into public.hour_packages (owner_id, hours) values ('00000000-0000-0000-0000-00000000000a', 5);
-- Zweiter Admin (nicht Super-Admin) und Super-Admin-Festlegung (admin_bootstrap.pinned_tg_id = Telegram-ID von ADM)
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a2', 'admin2@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent) values ('00000000-0000-0000-0000-0000000000a2', 'admin2@x.de', 'Admin Zwei', 'admin', true);
update public.admin_bootstrap set pinned_tg_id = 1000, pinned_at = now();
update public.profiles set tax_number = '12/345/67890', has_tax_number = true, tax_verified = true where id = '00000000-0000-0000-0000-00000000000c';
-- Angebot von T für den Auftrag von A, Rechnung an A (Aufbewahrung § 147 AO)
insert into public.orders (id, client_id, status, address, client_name) values ('ord-a-2', '00000000-0000-0000-0000-00000000000a', 'offen', 'Geheimweg 7', 'Anna Opfer');
insert into public.offers (order_id, translator_id, price) values ('ord-a-2', '00000000-0000-0000-0000-00000000000c', 80);
