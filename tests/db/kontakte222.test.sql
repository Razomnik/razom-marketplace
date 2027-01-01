-- Teil 222: Telefon und E-Mail erst kurz vor dem Termin, Inkognito, Vermittler sieht weiter alles
\ir ../../supabase/migrations/20270101100226_teil222_kontakte_vor_termin.sql
create or replace function pg_temp.t(n text, ok boolean) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FAIL 222 %', n; end if; raise notice 'ok   222 %', n; end $$;
-- Kontakt des Gegenübers, wie ihn der Angemeldete bekommt
create or replace function pg_temp.c(o text, k text default 'state') returns text language sql as $$ select public.razom_order_contacts() -> 'items' -> ('z222-' || o) ->> k $$;
grant execute on all functions in schema pg_temp to authenticated;
\set K '''22200000-0000-0000-0000-000000000001'''
\set U '''22200000-0000-0000-0000-000000000002'''
\set V '''22200000-0000-0000-0000-000000000003'''
\set D '''22200000-0000-0000-0000-000000000004'''
\set ADM '''00000000-0000-0000-0000-0000000000ad'''
insert into auth.users (id, email) values (:K, 'k222@x.de'), (:U, 'u222@x.de'), (:V, 'v222@x.de'), (:D, 'd222@x.de');
insert into public.profiles (id, email, full_name, role, is_verified, phone) values (:K, 'k222@x.de', 'Kunde Zwei', 'client', false, '+4915100000111'), (:U, 'u222@x.de', 'Dolm Eins', 'translator', true, '+4915100000222'),
  (:V, 'v222@x.de', 'Dolm Zwei', 'translator', true, '+4915100000333'), (:D, 'd222@x.de', 'Betreiber', 'translator', true, '+4915100000444');
select default_translator_id::text as alt, payment_methods::text as pm from public.platform_settings limit 1 \gset
update public.platform_settings set default_translator_id = :D, payment_methods = '{bar}';
create or replace function pg_temp.neu(a text, kunde uuid, dolm uuid, h numeric) returns void language sql as $$
  insert into public.orders (id, client_id, client_name, client_email, contact_phone, contact_telegram, status, translator_id, service_type, language, order_date, event_time, event_address, accepted_at)
  select 'z222-' || a, kunde, 'Kunde Zwei', 'k222@x.de', '+4915100000111', 'kunde_zwei', case when dolm is null then 'offen' else 'angenommen' end, dolm, 'oral_onsite', 'Russisch',
         to_char(x, 'YYYY-MM-DD'), to_char(x, 'HH24:MI'), 'Musterweg 1, 71638 Ludwigsburg', case when dolm is not null then now() end from (select (now() + h * interval '1 hour') at time zone 'Europe/Berlin' x) y $$;
select pg_temp.neu('bald', :K, :U, 2), pg_temp.neu('spaet', :K, :U, 4), pg_temp.neu('ohne', :K, :U, 48), pg_temp.neu('frei', :K, null, 48), pg_temp.neu('chef', :K, :D, 48), pg_temp.neu('web', null, :U, 48);

select pg_temp.t('Im Auftrag stehen die Kontakte nicht mehr', bool_and(coalesce(contact_phone, '') || coalesce(client_email, '') || coalesce(contact_telegram, '') = '')) from public.orders where id in ('z222-bald', 'z222-spaet', 'z222-ohne');
select pg_temp.t('Offen, Betreiber und Website-Anfrage ohne Konto wie bisher', bool_and(contact_phone = '+4915100000111' and client_email = 'k222@x.de')) from public.orders where id in ('z222-frei', 'z222-chef', 'z222-web');

set role authenticated; set request.jwt.claim.sub = :U;
select pg_temp.t('Dolmetscher: 2 Stunden vorher offen', pg_temp.c('bald') = 'open' and pg_temp.c('bald', 'phone') = '+4915100000111' and pg_temp.c('bald', 'email') = 'k222@x.de');
select pg_temp.t('Dolmetscher: 4 Stunden vorher nur der Zeitpunkt', pg_temp.c('spaet') = 'wait' and pg_temp.c('spaet', 'phone') is null and pg_temp.c('spaet', 'from') is not null);
select pg_temp.t('Keine Spur der Nummer in der Antwort', (public.razom_order_contacts() -> 'items' -> 'z222-spaet')::text !~ '15100000|x\.de|kunde_zwei|own');
select pg_temp.t('Betreiber-Auftrag und offene Anfrage kommen nicht vor', not (public.razom_order_contacts() -> 'items' ?| array['z222-frei', 'z222-chef', 'z222-web']));
do $$ begin perform 1 from public.order_contacts; raise exception 'FAIL 222 Tabelle lesbar'; exception when insufficient_privilege then raise notice 'ok   222 Tabelle nicht direkt lesbar'; end $$;
update public.orders set contact_phone = '+4999999999' where id = 'z222-spaet';
set request.jwt.claim.sub = :V; select pg_temp.t('Fremde sehen nichts', public.razom_order_contacts() -> 'items' = '{}');
set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde: eigene Angaben immer, Nummer des Dolmetschers erst jetzt', pg_temp.c('spaet', 'own')::jsonb ->> 'phone' = '+4915100000111' and pg_temp.c('spaet', 'phone') is null and pg_temp.c('bald', 'phone') = '+4915100000222' and pg_temp.c('bald', 'email') = 'u222@x.de');
update public.profiles set contact_incognito = true where id = :K;
select pg_temp.t('Inkognito des Kunden sperrt beide Seiten', pg_temp.c('bald') = 'chat' and pg_temp.c('bald', 'phone') is null);
set request.jwt.claim.sub = :U; select pg_temp.t('… auch für den Dolmetscher', pg_temp.c('bald') = 'chat' and pg_temp.c('bald', 'phone') is null);
update public.profiles set contact_incognito = false where id = :K; select pg_temp.t('Fremdes Inkognito schaltet niemand aus', pg_temp.c('bald') = 'chat');
set request.jwt.claim.sub = :K; update public.profiles set contact_incognito = false where id = :K;
set request.jwt.claim.sub = :U; update public.profiles set contact_incognito = true where id = :U; select pg_temp.t('Inkognito des Dolmetschers', pg_temp.c('bald') = 'chat'); update public.profiles set contact_incognito = false where id = :U;
set request.jwt.claim.sub = :ADM; select pg_temp.t('Admin sieht die Kontakte immer', pg_temp.c('spaet', 'own')::jsonb ->> 'phone' = '+4915100000111' and pg_temp.c('spaet', 'own')::jsonb ->> 'telegram' = 'kunde_zwei');
reset role; reset request.jwt.claim.sub;

-- Die Stunden sind eine Einstellung
update public.platform_settings set contact_reveal_hours = 24;
set role authenticated; set request.jwt.claim.sub = :U; select pg_temp.t('24 statt 3 Stunden', pg_temp.c('spaet') = 'open' and pg_temp.c('ohne') = 'wait' and (public.razom_order_contacts() ->> 'hours') = '24'); reset role; reset request.jwt.claim.sub;
update public.platform_settings set contact_reveal_hours = 3, payment_methods = '{stripe}'; update public.orders set agreed_price = 50 where id = 'z222-bald';
set role authenticated; set request.jwt.claim.sub = :U; select pg_temp.t('Online-Zahlung offen: erst nach der Zahlung', pg_temp.c('bald') = 'pay' and pg_temp.c('bald', 'phone') is null); reset role; reset request.jwt.claim.sub;
update public.platform_settings set payment_methods = '{bar}';
update public.orders set event_time = null, order_date = to_char((now() + interval '3 days') at time zone 'Europe/Berlin', 'YYYY-MM-DD') where id = 'z222-bald';
select pg_temp.t('Ohne Uhrzeit zählt der Tagesbeginn', public.razom_contact_from(to_jsonb(o)) = ((o.order_date::text || ' 00:00')::timestamp at time zone 'Europe/Berlin') - interval '3 hours') from public.orders o where id = 'z222-bald';
update public.orders set order_date = null where id = 'z222-bald'; select pg_temp.t('Ohne Datum nur Chat', public.razom_contact_state(to_jsonb(o)) = 'chat') from public.orders o where id = 'z222-bald';
update public.orders set status = 'storniert' where id = 'z222-bald'; select pg_temp.t('Storniert: zu', public.razom_contact_state(to_jsonb(o)) = 'none') from public.orders o where id = 'z222-bald';

-- Zurück in die Börse und neu vergeben: nichts geht verloren
select set_config('razom.trusted', '1', false); update public.orders set status = 'offen', translator_id = null where id = 'z222-ohne';
select pg_temp.t('Zurückgegeben: Kontakte wieder im Auftrag', contact_phone = '+4915100000111' and contact_telegram = 'kunde_zwei' and not exists (select 1 from public.order_contacts where order_id = 'z222-ohne')) from public.orders where id = 'z222-ohne';
update public.orders set status = 'angenommen', translator_id = :V where id = 'z222-ohne'; select pg_temp.t('Neu vergeben: wieder getrennt', o.contact_phone is null and c.phone = '+4915100000111') from public.orders o join public.order_contacts c on c.order_id = o.id where o.id = 'z222-ohne';
select pg_temp.t('Fälschung des Dolmetschers wirkungslos', phone = '+4915100000111') from public.order_contacts where order_id = 'z222-spaet';

-- Momentaufnahme des Dolmetschers ohne Telefon, Preisangaben bleiben
update public.orders set translator_data = '{"name":"Dolm","phone":"+4915100000222","email":"u222@x.de","bd":{"lines":[1]}}' where id in ('z222-spaet', 'z222-chef');
select pg_temp.t('Telefon nicht im Auftrag', (select translator_data::jsonb = '{"name":"Dolm","bd":{"lines":[1]}}' from public.orders where id = 'z222-spaet') and (select translator_data like '%0444%' or translator_data like '%0222%' from public.orders where id = 'z222-chef'));
alter table public.offers add column if not exists translator_data text;
insert into public.offers (id, order_id, translator_id, price, translator_data) values ('f222', 'z222-frei', :U, 40, '{"name":"Dolm","phone":"+4915100000222","bd":{"total":40}}');
select pg_temp.t('Telefon nicht im Angebot', translator_data::text !~ '0222' and translator_data::text ~ 'total') from public.offers where id = 'f222';

select pg_temp.t('Verwaltung findet die Nummer weiter', public.razom_order_phone('z222-spaet', null) = '+4915100000111' and pg_get_functiondef('public.razom_day_plan()'::regprocedure) !~ 'coalesce\(o\.contact_phone');
select set_config('razom.trusted', '', false); set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Datenkopie des Kunden enthält seine Nummer', public.razom_my_data_export()::text ~ 'z222-spaet' and (select bool_or(x ->> 'id' = 'z222-spaet' and x ->> 'contact_phone' = '+4915100000111') from jsonb_path_query(public.razom_my_data_export(), 'strict $.**') x where jsonb_typeof(x) = 'object'));
reset role; reset request.jwt.claim.sub; select set_config('razom.trusted', '1', false);
update public.orders set client_name = null, client_email = null, contact_phone = null where id = 'z222-spaet'; select pg_temp.t('Konto gelöscht: auch die Kopie', not exists (select 1 from public.order_contacts where order_id = 'z222-spaet'));
delete from public.orders where id like 'z222-%'; select pg_temp.t('Auftrag gelöscht: nichts bleibt', not exists (select 1 from public.order_contacts where order_id like 'z222-%')); delete from public.offers where id = 'f222';
select set_config('razom.trusted', '', false); update public.platform_settings set default_translator_id = nullif(:'alt', '')::uuid, payment_methods = nullif(:'pm', '')::text[];
set role anon; do $$ begin perform public.razom_order_contacts(); raise exception 'FAIL 222 Gast'; exception when insufficient_privilege then raise notice 'ok   222 Gäste ohne Zugriff'; end $$; reset role;
