-- RAZOM · Teil 229: Kunde löschen in der Verwaltung: mit und ohne Anfragen, mit Rechnung, E-Mail wieder frei. Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   229 %', label; else raise exception 'FAIL 229 %', label; end if; end $$;
-- In welchen Tabellen steht dieser Text noch? (ganze Datenbank, ohne das Sicherheitsprotokoll mit der pseudonymen ID)
create function pg_temp.found(p text) returns text language plpgsql as $$
declare r record; n integer; o text := '';
begin
  for r in select c.oid::regclass as t from pg_class c where c.relkind = 'r' and c.relnamespace in ('public'::regnamespace, 'auth'::regnamespace) and c.relname <> 'security_audit_logs' loop
    execute format('select count(*) from %s x where x::text ilike $1', r.t) into n using '%' || p || '%'; if n > 0 then o := o || r.t || ' '; end if;
  end loop; return o; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
-- Wie in Prod: Verweise ohne Löschregel (stub.sql kennt sie nicht), Anmeldedaten in auth.identities
alter table public.orders add constraint orders_client_id_fkey foreign key (client_id) references public.profiles (id) not valid;
alter table public.orders add constraint orders_translator_id_fkey foreign key (translator_id) references public.profiles (id) not valid;
alter table public.messages add constraint messages_sender_id_fkey foreign key (sender_id) references public.profiles (id) not valid;
alter table public.messages add constraint messages_order_id_fkey foreign key (order_id) references public.orders (id) not valid;
alter table public.offers add constraint offers_order_id_fkey foreign key (order_id) references public.orders (id) not valid;
alter table public.audit_logs add constraint audit_logs_actor_id_fkey foreign key (actor_id) references public.profiles (id) not valid;
alter table public.hour_packages add constraint hour_packages_owner_id_fkey foreign key (owner_id) references public.profiles (id) not valid;
create table if not exists auth.identities (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users (id) on delete cascade, provider text, identity_data jsonb);
create table if not exists auth.sessions (id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users (id) on delete cascade);

\set A '''00000000-0000-0000-0000-000000229001'''
\set B '''00000000-0000-0000-0000-000000229002'''
\set C '''00000000-0000-0000-0000-000000229003'''
\set D '''00000000-0000-0000-0000-000000229004'''
\set F '''00000000-0000-0000-0000-000000229005'''
\set T '''00000000-0000-0000-0000-00000000000c'''
\set ADM '''00000000-0000-0000-0000-0000000000ad'''
insert into auth.users (id, email, phone) select ('00000000-0000-0000-0000-00000022900' || i)::uuid, 'k229' || i || '@x.de', '+4915229000' || i from generate_series(1, 5) i;
insert into auth.identities (user_id, provider, identity_data) select id, 'email', jsonb_build_object('email', email) from auth.users where email like 'k229%';
insert into auth.sessions (user_id) select id from auth.users where email like 'k229%';
insert into public.profiles (id, email, full_name, role, phone, gdpr_consent, city) select id, email, 'Zoryana Muster' || right(email::text, 6), 'client', phone, true, 'Ulm' from auth.users where email like 'k229%';
insert into public.clients (full_name, phone, email, gdpr_consent, profile_id) select full_name, phone, email, true, id from public.profiles p where email like 'k229%' and not exists (select 1 from public.clients c where c.profile_id = p.id);
insert into public.telegram_links (user_id, telegram_id, telegram_username) values (:A, 2290011, 'zoryana229a'), (:C, 2290033, 'zoryana229c');
insert into public.tg_accounts (user_id, telegram_id) values (:A, 2290011), (:C, 2290033);
-- A: vier Anfragen ohne Rechnung, dazu Nachrichten, Angebot, Gutschein, Guthaben-Journal, altes Protokoll
insert into public.orders (id, client_id, status, client_name, client_phone, event_address, description)
  select 'a229-' || i, :A, case when i < 3 then 'offen' else 'storniert' end, 'Zoryana Muster', '+49152290001', 'Geheimgasse 229', 'Kardiologe' from generate_series(1, 4) i;
insert into public.messages (order_id, sender_id, content) values ('a229-1', :A, 'Hallo'), ('a229-1', :ADM, 'Guten Tag');
insert into public.offers (order_id, translator_id, price) values ('a229-1', :T, 40);
insert into public.client_coupons (client_id, kind, code, title, amount_eur) select id, 'personal', 'K229', 'Test', 5 from public.clients where profile_id = :A;
insert into public.audit_logs (actor_id, action) values (:A, 'login');
insert into public.hour_packages (owner_id, hours) values (:A, 1);
update public.profiles set balance_eur = 7 where id = :A;
-- C: erledigter Auftrag mit Rechnung; D: bezahltes Guthaben, kein Auftrag; F: Geld reserviert
insert into public.orders (id, client_id, translator_id, status, agreed_price, client_name, client_phone, event_address, description) values ('c229-1', :C, :T, 'abgeschlossen', 50, 'Zoryana Muster', '+49152290003', 'Geheimgasse 229', 'Kardiologe'),
  ('c229-2', :C, null, 'offen', null, 'Zoryana Muster', '+49152290003', 'Geheimgasse 229', 'Kardiologe');
insert into public.client_balance_log (profile_id, client_id, delta_balance, kind) select :D, id, 20, 'prepay' from public.clients where profile_id = :D;
insert into public.orders (id, client_id, status) values ('f229-1', :F, 'angenommen'); update public.orders set payment_status = 'escrow_held' where id = 'f229-1';
select id as ca from public.clients where profile_id = :A \gset
select id as cb from public.clients where profile_id = :B \gset
select id as cc from public.clients where profile_id = :C \gset
select id as cd from public.clients where profile_id = :D \gset
select id as cf from public.clients where profile_id = :F \gset
insert into public.client_doc_requests (client_id, profile_id, kind, order_id, status) values (:'cc', :C, 'rechnung', 'c229-1', 'erledigt');

-- Nur der Admin
set role authenticated; set request.jwt.claim.sub = :B;
select pg_temp.t('Kunde darf nicht löschen', public.crm_client_delete(:'ca') ->> 'reason' = 'admin' and public.admin_delete_profile(:A) ->> 'reason' = 'admin');
do $$ begin perform public.razom_client_remove('00000000-0000-0000-0000-000000229001', null); raise exception 'FAIL 229 direkt'; exception when insufficient_privilege then raise notice 'ok   229 Innere Funktion nicht aufrufbar'; end $$;
do $$ begin perform public.razom_auth_release('00000000-0000-0000-0000-000000229001'); raise exception 'FAIL 229 auth'; exception when insufficient_privilege then raise notice 'ok   229 Anmeldung auflösen nicht aufrufbar'; end $$;

set request.jwt.claim.sub = :ADM;
create temp table res as select 'a' as k, public.crm_client_delete(:'ca') as j union all select 'b', public.admin_delete_profile(:B) union all select 'c', public.crm_client_delete(:'cc') union all select 'd', public.crm_client_delete(:'cd') union all select 'f', public.crm_client_delete(:'cf');
select pg_temp.t('Ohne Rechnung: ganz gelöscht, 4 Anfragen', j ->> 'mode' = 'deleted' and j ->> 'orders' = '4' and j ->> 'uid' is not null) from res where k = 'a';
select pg_temp.t('Ohne Anfragen: ganz gelöscht', j ->> 'mode' = 'deleted' and j ->> 'orders' = '0') from res where k = 'b';
select pg_temp.t('Mit Rechnung: anonymisiert statt Fehler', j ->> 'mode' = 'anonymised' and j -> 'kept' @> '["invoices", "orders"]' and (j ->> 'login_removed')::boolean) from res where k = 'c';
select pg_temp.t('Bezahltes Guthaben: anonymisiert', j ->> 'mode' = 'anonymised' and j -> 'kept' = '["payments"]') from res where k = 'd';
select pg_temp.t('Reserviertes Geld: erst klären', j ->> 'ok' = 'false' and j ->> 'reason' = 'open_money') from res where k = 'f';
select pg_temp.t('Zweiter Versuch: nicht gefunden', public.crm_client_delete(:'ca') ->> 'reason' = 'missing' and public.admin_delete_profile(:A) ->> 'reason' = 'missing');
select pg_temp.t('Eigenes Konto und Admin geschützt', public.admin_delete_profile(:ADM) ->> 'reason' = 'self' and public.admin_delete_profile('00000000-0000-0000-0000-0000000000a2') ->> 'reason' = 'admin_profile');
reset role; reset request.jwt.claim.sub;
do $$ declare x text; w text; begin
  foreach x in array array['k2291@x.de', '49152290001', 'zoryana229a', '000000229001', 'a229-', 'k2292@x.de', 'k2293@x.de', '49152290003', 'zoryana229c', '2290033', 'k2294@x.de', 'Geheimgasse 229'] loop
    w := pg_temp.found(x); if w <> '' then raise exception 'FAIL 229 „%“ steht noch in: %', x, w; end if;
  end loop; raise notice 'ok   229 Keine Reste: Name, E-Mail, Telefon, Telegram, Anfragen'; end $$;
select pg_temp.t('Mit Rechnung: Auftrag und Betrag bleiben, ohne Person', (select agreed_price = 50 and status = 'abgeschlossen' and coalesce(client_name, '') = '' and coalesce(description, '') = '' from public.orders where id = 'c229-1') and (select status from public.orders where id = 'c229-2') = 'storniert');
select pg_temp.t('Profil und Karte nur als „Gelöscht“', (select full_name = 'Gelöscht' and erased_at is not null from public.profiles where id = :C) and (select full_name = 'Gelöscht' and erased_at is not null from public.clients where id = :'cc'));
select pg_temp.t('Anmeldung weg, Hülle gesperrt', (select email is null and phone is null and isfinite(banned_until) and banned_until > now() from auth.users where id = :C) and not exists (select 1 from auth.identities where user_id = :C) and not exists (select 1 from auth.sessions where user_id = :C));
select pg_temp.t('Journal des bezahlten Guthabens bleibt', exists (select 1 from public.client_balance_log where client_id = :'cd' and kind = 'prepay'));
select pg_temp.t('Reserviert: nichts verändert', (select email from public.profiles where id = :F) = 'k2295@x.de' and (select status from public.orders where id = 'f229-1') = 'angenommen');
-- Gleiche E-Mail und Nummer noch einmal registrieren
insert into auth.users (id, email, phone) values ('00000000-0000-0000-0000-000000229011', 'k2291@x.de', '+49152290001'), ('00000000-0000-0000-0000-000000229013', 'k2293@x.de', '+49152290003');
insert into public.profiles (id, email, full_name, role, phone) select id, email, 'Neu', 'client', phone from auth.users where id in ('00000000-0000-0000-0000-000000229011', '00000000-0000-0000-0000-000000229013');
select pg_temp.t('E-Mail und Nummer wieder frei', (select count(*) from public.profiles where email in ('k2291@x.de', 'k2293@x.de')) = 2);
-- Karte ohne Konto; unbekannter Verweis führt zur Anonymisierung statt zum Fehler
insert into public.clients (full_name, phone, gdpr_consent) values ('Zoryana Ohnekonto', '+49152290009', false) returning id as cx \gset
create table public.zz229 (who uuid not null references public.profiles (id)); create function pg_temp.keep() returns trigger language plpgsql as $$ begin raise exception 'bleibt'; end $$;
create trigger zz229_keep before delete on public.zz229 for each row execute function pg_temp.keep();
insert into public.zz229 values ('00000000-0000-0000-0000-000000229011'); insert into public.orders (id, client_id, status) values ('g229', '00000000-0000-0000-0000-000000229011', 'offen');
set role authenticated; set request.jwt.claim.sub = :ADM;
select pg_temp.t('Karte ohne Konto gelöscht', public.crm_client_delete(:'cx') ->> 'mode' = 'deleted');
select pg_temp.t('Unbekannter Verweis: anonymisiert', public.admin_delete_profile('00000000-0000-0000-0000-000000229011') @> '{"ok": true, "mode": "anonymised", "kept": ["linked"]}');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Dabei nichts halb gelöscht', exists (select 1 from public.orders where id = 'g229') and pg_temp.found('k2291@x.de') = '');
rollback;
