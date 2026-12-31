-- RAZOM · Teil 197: ein Konto = eine Rolle. Eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   197 %', label; else raise exception 'FAIL 197 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
create function pg_temp.r(p uuid) returns text language sql security definer as $$ select x.role from public.profiles x where x.id = p $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000197001\''
\set T '\'00000000-0000-0000-0000-000000197002\''
\set A '\'00000000-0000-0000-0000-000000197003\''
insert into auth.users (id, email) values (:K, 'k197@x.de'), (:T, 't197@x.de'), (:A, 'a197@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:K, 'k197@x.de', 'Karla Kundin', 'client', true, true, 'Ludwigsburg', null, false, false),
  (:T, 't197@x.de', 'Toni Wahl', 'translator', true, true, 'Stuttgart', '71/197/00001', true, true),
  (:A, 'a197@x.de', 'Admin', 'admin', true, true, 'Stuttgart', null, false, false);
set session_replication_role = replica;
insert into public.orders (id, client_id, status, order_date) values ('o197alt', :T, 'offen', current_date + 5), ('o197k', :K, 'offen', current_date + 5);
set session_replication_role = origin;

set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher stellt keine Anfrage als Kunde', pg_temp.err(format('insert into public.orders (id, client_id, status, order_date, description) values (%L, %L, %L, current_date + 3, %L)', 'o197n', :T, 'offen', 'Termin beim Amt')) like '%RAZOM_ROLE:client%');
select pg_temp.t('frühere Anfrage bleibt lesbar', (select count(*) = 1 from public.orders where id = 'o197alt'));
update public.orders set status = 'storniert' where id = 'o197alt';
select pg_temp.t('… und stornierbar', (pg_temp.o('o197alt')).status = 'storniert');
select pg_temp.t('fremde Anfrage bleibt unsichtbar', (select count(*) = 0 from public.orders where id = 'o197k'));
update public.profiles set role = 'client' where id = :T;
select pg_temp.t('Dolmetscher ändert seine Rolle nicht', pg_temp.r(:T) = 'translator');

set request.jwt.claim.sub = :K;
insert into public.orders (id, client_id, status, order_date, description) values ('o197neu', :K, 'offen', current_date + 3, 'Termin beim Amt');
select pg_temp.t('Kunde stellt Anfragen wie bisher', (pg_temp.o('o197neu')).client_id = :K);
select pg_temp.t('Kunde trägt sich nicht als Dolmetscher ein', pg_temp.err(format('insert into public.orders (id, client_id, translator_id, status, order_date, description) values (%L, %L, %L, %L, current_date + 3, %L)', 'o197x', :K, :K, 'angenommen', 'Test Termin')) like '%RAZOM_ROLE:translator%');
select pg_temp.t('… auch nicht nachträglich', pg_temp.err(format('update public.orders set translator_id = %L where id = %L', :K, 'o197k')) <> '' or (pg_temp.o('o197k')).translator_id is null);
update public.profiles set role = 'translator', translator_status = 'approved' where id = :K;
select pg_temp.t('Kunde gibt sich nicht frei', pg_temp.r(:K) = 'client');
select pg_temp.t('Kunde liest weder Börse noch persönliche Anfragen', (select count(*) = 0 from public.razom_market_orders()) and (select count(*) = 0 from public.razom_direct_requests()));
select pg_temp.t('Kunde gibt kein Angebot ab', pg_temp.err(format('insert into public.offers (id, order_id, translator_id, price, status) values (%L, %L, %L, 10, %L)', 'f197', 'o197alt', :K, 'offen')) <> '');

set request.jwt.claim.sub = :A;
insert into public.orders (id, client_id, status, order_date, description) values ('o197adm', :A, 'offen', current_date + 3, 'Eigener Termin');
select pg_temp.t('Admin wie bisher', (pg_temp.o('o197adm')).client_id = :A);
reset role; reset request.jwt.claim.sub;
insert into public.orders (id, client_id, status, order_date, description) values ('o197srv', :T, 'offen', current_date + 3, 'Vom Server');
select pg_temp.t('Server wie bisher', (pg_temp.o('o197srv')).client_id = :T);
select pg_temp.t('Zählung steht einmal im Protokoll', (select count(*) = 1 from public.security_audit_logs where kind = 'konten_pruefung_197'));
