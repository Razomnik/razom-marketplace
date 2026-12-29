-- RAZOM · Teil 180: Rechte an Angeboten, Nachrichten, Streitfall, Abschluss, Nachweisen und Telegram-Konten. Eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   180 %', label; else raise exception 'FAIL 180 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
create function pg_temp.f(p text) returns public.offers language sql security definer as $$ select x from public.offers x where x.id::text = p $$;
create function pg_temp.d(p uuid) returns public.translator_documents language sql security definer as $$ select x from public.translator_documents x where x.id = p $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000180001\''
\set T '\'00000000-0000-0000-0000-000000180002\''
\set U '\'00000000-0000-0000-0000-000000180003\''
\set D '\'18000000-0000-4000-8000-000000000001\''
insert into auth.users (id, email) values (:K, 'k180@x.de'), (:T, 't180@x.de'), (:U, 'u180@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:K, 'k180@x.de', 'Karla Kundin', 'client', true, false, 'Ludwigsburg', null, false, false),
  (:T, 't180@x.de', 'Toni Wahl', 'translator', true, true, 'Stuttgart', '71/180/00001', true, true),
  (:U, 'u180@x.de', 'Uli Zweit', 'translator', true, true, 'Stuttgart', '71/180/00002', true, true);
set session_replication_role = replica;
insert into public.orders (id, client_id, status, agreed_price, preferred_translator_id, direct_request) values ('o180a', :K, 'offen', null, null, false), ('o180b', :K, 'offen', null, :T, true);
insert into public.orders (id, client_id, translator_id, status, agreed_price, payment_status, completion_code, dispute_status, dispute_by, dispute_note) values
  ('o180c', :K, :T, 'angenommen', 80, 'escrow_held', '4711', 'open', 'client', 'war nicht da'), ('o180d', :K, :T, 'angenommen', 80, 'escrow_held', '4711', null, null, null),
  ('o180e', :K, :T, 'angenommen', 80, 'unpaid', '4711', null, null, null);
insert into public.offers (id, order_id, translator_id, price, status, created_at) values ('f180a', 'o180a', :T, 80, 'offen', '2026-01-01'), ('f180u', 'o180a', :U, 90, 'offen', '2026-01-01');
insert into public.messages (order_id, sender_id, sender_role, content) values ('o180a', :K, 'client', 'a'), ('o180b', :K, 'client', 'b'), ('o180c', :K, 'client', 'c');
insert into public.translator_documents (id, translator_id, kind, title, storage_path, mime, size_bytes, status, visibility, review_note) values
  (:D, :T, 'diploma', 'Diplom', '00000000-0000-0000-0000-000000180002/a.pdf', 'application/pdf', 10, 'approved', 'hidden', 'intern');
set session_replication_role = origin;

set role authenticated; set request.jwt.claim.sub = :T;
-- Angebote
update public.offers set order_id = 'o180c', created_at = now() where id = 'f180a';
select pg_temp.t('Angebot bleibt bei seinem Auftrag', (pg_temp.f('f180a')).order_id = 'o180a' and (pg_temp.f('f180a')).created_at < '2026-02-01');
update public.offers set price = 85, message = 'neu' where id = 'f180a';
select pg_temp.t('eigener Preis bleibt änderbar', (pg_temp.f('f180a')).price = 85 and (pg_temp.f('f180a')).message = 'neu');
-- Nachrichten
select pg_temp.t('Bieter liest die offene Anfrage', (select count(*) = 1 from public.messages where order_id = 'o180a'));
select pg_temp.t('Angefragte lesen vor der Übernahme nichts', (select count(*) = 0 from public.messages where order_id = 'o180b'));
select pg_temp.t('… und schreiben nichts', pg_temp.err(format('insert into public.messages (order_id, sender_id, sender_role, content) values (%L, %L, %L, %L)', 'o180b', :T, 'translator', 'x')) <> '');
reset role; set session_replication_role = replica; update public.orders set translator_id = :T, status = 'angenommen' where id = 'o180b'; set session_replication_role = origin; set role authenticated;
select pg_temp.t('nach der Übernahme: ja', (select count(*) = 1 from public.messages where order_id = 'o180b'));
-- Streitfall
update public.orders set dispute_status = 'resolved', dispute_note = '' where id = 'o180c';
select pg_temp.t('Dolmetscher schließt keinen Streitfall', (pg_temp.o('o180c')).dispute_status = 'open' and (pg_temp.o('o180c')).dispute_note = 'war nicht da');
update public.orders set dispute_status = 'open', dispute_by = 'translator', dispute_note = 'x' where id = 'o180e';
select pg_temp.t('melden darf er ihn', (pg_temp.o('o180e')).dispute_status = 'open');
-- Abschluss bezahlter Aufträge
update public.orders set status = 'bezahlt', payment_status = 'paid_out', completion_confirmed_at = now(), completed_at = now(), payout_status = 'pending', online_confirmed_at = now() where id = 'o180d';
select pg_temp.t('ohne den Kunden keine Auszahlung', o.status = 'angenommen' and o.payment_status = 'escrow_held' and o.completion_confirmed_at is null and o.payout_due_at is null and coalesce(o.payout_status, '') = '' and o.online_confirmed_at is null and o.service_done_at is not null) from pg_temp.o('o180d') o;
set request.jwt.claim.sub = :K;
update public.orders set online_confirmed_at = now() where id = 'o180d';
set request.jwt.claim.sub = :T;
update public.orders set status = 'bezahlt', payment_status = 'paid_out', completion_confirmed_at = now() where id = 'o180d';
select pg_temp.t('mit Bestätigung des Kunden wie bisher', o.status = 'bezahlt' and o.completion_confirmed_at is not null and o.payout_due_at is not null) from pg_temp.o('o180d') o;
-- Kunde
set request.jwt.claim.sub = :K;
update public.offers set price = 1, translator_id = :K, message = 'x' where id = 'f180a';
select pg_temp.t('Kunde ändert den Preis nicht', f.price = 85 and f.translator_id = :T and f.message = 'neu') from pg_temp.f('f180a') f;
update public.orders set dispute_status = 'resolved' where id = 'o180c';
select pg_temp.t('auch der Kunde schließt den Streitfall nicht selbst', (pg_temp.o('o180c')).dispute_status = 'open');
update public.offers set status = 'zurueckgezogen' where id = 'f180u';
select pg_temp.t('Status darf er setzen', (pg_temp.f('f180u')).status = 'zurueckgezogen');
update public.orders set status = 'angenommen', translator_id = :T, agreed_price = 1 where id = 'o180a';
select pg_temp.t('Annahme zum angebotenen Preis', o.agreed_price = 85 and o.translator_id = :T and o.status = 'angenommen') from pg_temp.o('o180a') o;
set request.jwt.claim.sub = :U;
select pg_temp.t('nicht gewählte Bieter lesen danach nicht mit', (select count(*) = 0 from public.messages where order_id = 'o180a'));
-- Nachweise
set request.jwt.claim.sub = :T;
update public.translator_documents set visibility = 'public' where id = :D;
select pg_temp.t('sichtbarer nur nach neuer Prüfung', (pg_temp.d(:D)).status = 'pending' and (pg_temp.d(:D)).visibility = 'public');
reset role; reset request.jwt.claim.sub;
update public.translator_documents set status = 'approved' where id = :D;
set role anon;
select pg_temp.t('Gast sieht den freigegebenen Nachweis', (select count(*) = 1 from (select id, translator_id, kind, title, mime, size_bytes, status, visibility, valid_until, storage_path, created_at from public.translator_documents where id = :D) x));
select pg_temp.t('… ohne Prüfnotiz', pg_temp.err('select review_note from public.translator_documents') like '%permission denied%');
set role authenticated; set request.jwt.claim.sub = :T;
update public.translator_documents set visibility = 'hidden' where id = :D;
select pg_temp.t('verbergen geht ohne neue Prüfung', (pg_temp.d(:D)).status = 'approved');
-- Telegram-Konten
select pg_temp.t('Zuordnung nur für den Server', pg_temp.err('select public.razom_tg_account(1)') like '%permission denied%' and pg_temp.err('select 1 from public.tg_accounts') like '%permission denied%');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('nichts gefunden: null', public.razom_tg_account(180001) is null);
update public.profiles set email = 'tg-180001@telegram.razom.invalid' where id = :K;
select pg_temp.t('eine E-Mail-Adresse im Profil genügt nicht', public.razom_tg_account(180001) is null);
insert into public.tg_accounts (user_id, telegram_id) values (:K, 180001);
select pg_temp.t('vom Server angelegtes Konto wird wiedergefunden', public.razom_tg_account(180001) = :K::uuid);
insert into public.telegram_links (user_id, telegram_id) values (:K, 180009);
select pg_temp.t('… nicht, wenn es inzwischen einem anderen Telegram gehört', public.razom_tg_account(180001) is null);
-- Bestand: die Zuordnung aus der Migration, mit denselben Regeln
insert into auth.users (id, email, created_at) values ('00000000-0000-0000-0000-000000180011', 'tg-180011@telegram.razom.invalid', '2026-12-01 10:00:01+00'), ('00000000-0000-0000-0000-000000180012', 'tg-180012@telegram.razom.invalid', '2026-12-01 10:00:00+00');
set session_replication_role = replica;
insert into public.profiles (id, email, full_name, role, is_tg_guest, guest_consent_at) values ('00000000-0000-0000-0000-000000180011', 'x', 'Bot', 'client', true, '2026-12-01 10:00:00+00'), ('00000000-0000-0000-0000-000000180012', 'x', 'Fremd', 'client', true, '2026-12-02 10:00:00+00');
set session_replication_role = origin;
\ir ../../supabase/migrations/20270101100180_teil180_sicherheit.sql
\set ON_ERROR_STOP on
select pg_temp.t('Bestand: nur nachweislich vom Bot angelegte Konten', public.razom_tg_account(180011) is not null and public.razom_tg_account(180012) is null);
select pg_temp.t('Zählung nur einmal, nur Zahlen', (select count(*) = 1 from public.security_audit_logs where kind = 'konten_pruefung_180'));
