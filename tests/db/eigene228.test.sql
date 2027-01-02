-- RAZOM · Teil 228: eigene Aufträge und Kunden auf allen Geräten, fester Preis, eigener Zeittakt. Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
\ir ../../supabase/migrations/20270101100228_teil228_eigene_daten_preis_takt.sql
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   228 %', label; else raise exception 'FAIL 228 %', label; end if; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select * from public.orders where id = p $$;
create function pg_temp.r(p text) returns public.translator_records language sql security definer as $$ select * from public.translator_records where id = p and owner_id = '00000000-0000-0000-0000-000000228001' $$;
create function pg_temp.ms(d interval) returns text language sql as $$ select floor(extract(epoch from now() + d) * 1000)::text $$;
create function pg_temp.put(k text, id text, d interval, x text) returns jsonb language sql as $$ select public.razom_own_sync(jsonb_build_array(jsonb_build_object('k', k, 'id', id, 't', pg_temp.ms(d)::bigint) || case when x is null then '{"del":true}' else jsonb_build_object('d', x::jsonb) end)) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set A '\'00000000-0000-0000-0000-000000228001\''
\set B '\'00000000-0000-0000-0000-000000228002\''
\set K '\'00000000-0000-0000-0000-000000228003\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
\set JA '\'{"accepted":true,"consumer":true,"early":true,"terms":"1","button":"Zahlungspflichtig bestellen"}\''
insert into auth.users (id, email) values (:A, 'a228@x.de'), (:B, 'b228@x.de'), (:K, 'k228@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent) values (:A, 'a228@x.de', 'Anna Dolm', 'translator', true), (:B, 'b228@x.de', 'Bert Dolm', 'translator', true), (:K, 'k228@x.de', 'Kim Kunde', 'client', true);

-- ---------- 1. Eigene Aufträge und Kunden ----------
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Auftrag gespeichert und zurückgelesen', pg_temp.put('order', 't1', '-1 min', '{"kunde":"Firma X","datum":"2027-03-01","snap":{"h":2,"dist":30,"total":99}}') #>> '{rows,0,d,snap,total}' = '99');
select pg_temp.t('Ältere Änderung überschreibt die neuere nicht', pg_temp.put('order', 't1', '-1 hour', '{"kunde":"Alt"}') #>> '{rows,0,d,kunde}' = 'Firma X');
select pg_temp.t('Zweites Gerät bekommt alles', jsonb_array_length(public.razom_own_sync() -> 'rows') = 1 and jsonb_array_length(public.razom_own_sync('[]', now() + interval '1 hour') -> 'rows') = 0);
select pg_temp.t('Uhr in der Zukunft wird begrenzt', (pg_temp.put('client', 'c1', '10 days', '{"name":"Frau Y","created_at":"2026-01-01","manual":true}') ->> 'ok')::boolean and (pg_temp.r('c1')).edited_at <= now());
select pg_temp.t('Ungültiges abgelehnt', pg_temp.put('x', 'c2', '0', '{}') ->> 'reason' = 'input' and pg_temp.put('client', 'c 2', '0', '{}') ->> 'reason' = 'input' and pg_temp.put('client', 'c2', '0', '[]') ->> 'reason' = 'input');
do $$ begin
  begin insert into public.translator_records (owner_id, kind, id, edited_at) values (auth.uid(), 'order', 'x', now()); raise exception 'FAIL 228 direkt schreiben'; exception when insufficient_privilege then null; end;
  begin perform public.razom_own_purge(); raise exception 'FAIL 228 Fristen'; exception when insufficient_privilege then null; end;
end $$;
select pg_temp.t('Datenkopie enthält beides', jsonb_array_length(public.razom_settings_export() #> '{data,own_records}') = 2);
set request.jwt.claim.sub = :B; select pg_temp.t('Anderer Dolmetscher sieht nichts', (select count(*) from public.translator_records) = 0 and jsonb_array_length(public.razom_own_sync() -> 'rows') = 0);
select pg_temp.t('Gleiche Kennung trifft nur die eigenen', pg_temp.put('order', 't1', '0', null) ->> 'ok' = 'true'); set request.jwt.claim.sub = :A; select pg_temp.t('… fremder Auftrag bleibt', (pg_temp.r('t1')).deleted_at is null);
set request.jwt.claim.sub = :ADM; select pg_temp.t('Auch der Admin nicht', (select count(*) from public.translator_records where owner_id = :A) = 0);
set request.jwt.claim.sub = :K; select pg_temp.t('Kunde hat keinen Zugang', public.razom_own_sync() ->> 'reason' = 'access');
set request.jwt.claim.sub = :A; select pg_temp.t('Gelöscht: Inhalt weg, andere Geräte erfahren es', pg_temp.put('order', 't1', '0', null) @> '{"rows":[{"id":"t1","del":true}]}' and (pg_temp.r('t1')).data = '{}');
select pg_temp.put('client', 'c3', '-1 min', '{"name":"Herr Z","created_at":"2026-01-01"}') is not null, pg_temp.put('client', 'c4', '-1 min', jsonb_build_object('name', 'Neu', 'last_order_at', current_date)::text) is not null,
  pg_temp.put('crm', 'settings', '-1 min', '{"auto":true,"days":30,"keep":1095}') is not null, pg_temp.put('order', 't2', '-1 min', '{"kunde":"Alt","datum":"2020-01-01"}') is not null;
reset role; reset request.jwt.claim.sub; select public.razom_own_purge();
select pg_temp.t('Fristen: inaktiv und sehr alt gelöscht, Stammkunde und aktive bleiben', (pg_temp.r('c3')).data = '{}' and (pg_temp.r('t2')).data = '{}' and (pg_temp.r('c1')).deleted_at is null and (pg_temp.r('c4')).deleted_at is null);

-- frühere Ablage: einmal übernommen (Zeit 0), der Stand vom Gerät geht vor, Gelöschtes verschwindet auch dort
insert into public.translator_clients (id, translator_id, name) values ('00000000-0000-0000-0000-00000022800a', :A, 'Alte Kartei'), ('00000000-0000-0000-0000-00000022800b', :A, ' ');
\ir ../../supabase/migrations/20270101100228_teil228_eigene_daten_preis_takt.sql
select pg_temp.t('Frühere Kartei übernommen', (pg_temp.r('00000000-0000-0000-0000-00000022800a')).data ->> 'name' = 'Alte Kartei' and (pg_temp.r('00000000-0000-0000-0000-00000022800b')).id is null);
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Gerät geht vor', (public.razom_own_sync('[{"k":"client","id":"00000000-0000-0000-0000-00000022800a","t":1,"d":{"name":"Neu","manual":true,"created_at":"2020-01-01"}}]') ->> 'ok')::boolean and (pg_temp.r('00000000-0000-0000-0000-00000022800a')).data ->> 'name' = 'Neu');
select pg_temp.put('client', '00000000-0000-0000-0000-00000022800a', '0', null);
reset role; reset request.jwt.claim.sub; select public.razom_own_purge();
select pg_temp.t('Gelöschter Kunde auch in der früheren Ablage weg', not exists (select 1 from public.translator_clients where id = '00000000-0000-0000-0000-00000022800a') and exists (select 1 from public.translator_clients where id = '00000000-0000-0000-0000-00000022800b'));
delete from public.translator_clients where translator_id = :A;

-- ---------- 2. Vereinbarter Preis ----------
update public.profiles set tax_number = '71/228/00001', has_tax_number = true, tax_verified = true where id = :A;
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, translator_id, status, agreed_price, order_date, event_time, service_type, price_confirmed_at, billing_snapshot, estimate_min)
  select 'p228' || i, :K, :A, 'angenommen', 80, (current_date + 5)::text, '10:00', 'oral_onsite', now(), '{"v":1,"total":80}', 80 from generate_series(1, 3) i;
select set_config('razom.trusted', '', false);
set role authenticated; set request.jwt.claim.sub = :A;
update public.orders set agreed_price = 500, estimate_min = 500, notes = 'kommt' where id = 'p2281';
select pg_temp.t('Preis bleibt, die übrige Änderung gilt', (select (agreed_price, gross_amount, estimate_min, notes) = (80::numeric, 80::numeric, 80::numeric, 'kommt') from pg_temp.o('p2281')));
select pg_temp.t('Vorschlag ändert noch nichts', public.razom_price_change('p2281', 120, 'longer') ->> 'state' = 'sent' and (pg_temp.o('p2281')).agreed_price = 80 and (pg_temp.o('p2281')).price_offer_id is not null);
select pg_temp.t('Gleicher Preis, falscher Grund, fremder Auftrag abgelehnt', public.razom_price_change('p2281', 80) ->> 'reason' = 'invalid' and public.razom_price_change('p2281', 90, 'frei') ->> 'reason' = 'invalid');
select pg_temp.t('Dolmetscher kann nicht selbst zustimmen', public.razom_price_answer((pg_temp.o('p2281')).price_offer_id, true, :JA) ->> 'ok' = 'false' and (pg_temp.o('p2281')).agreed_price = 80);
set request.jwt.claim.sub = :B; select pg_temp.t('Fremder Dolmetscher nicht', public.razom_price_change('p2281', 90) ->> 'reason' = 'access');
set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde sieht den Vorschlag', (select total = 120 and snapshot ->> 'from' = '80.00' from public.order_price_offers where order_id = 'p2281' and status = 'sent'));
select pg_temp.t('Ja nur mit Bestellung', public.razom_price_answer((pg_temp.o('p2281')).price_offer_id, true) ->> 'reason' = 'consent');
select pg_temp.t('Ja: neuer Preis überall', public.razom_price_answer((pg_temp.o('p2281')).price_offer_id, true, :JA) ->> 'state' = 'changed' and (select agreed_price = 120 and gross_amount = 120 and (billing_snapshot ->> 'total')::numeric = 120 and price_offer_id is null and status = 'angenommen' from pg_temp.o('p2281')));
set request.jwt.claim.sub = :A; select public.razom_price_change('p2282', 130, 'scope'); set request.jwt.claim.sub = :K;
select pg_temp.t('Nein: alter Preis, Dolmetscher bleibt', public.razom_price_answer((pg_temp.o('p2282')).price_offer_id, false) @> '{"state":"kept","total":80}' and (select agreed_price = 80 and translator_id = :A and price_offer_id is null from pg_temp.o('p2282')));
set request.jwt.claim.sub = :A; select public.razom_price_change('p2282', 130, 'scope');
select pg_temp.t('Zurückgenommen', public.razom_price_change('p2282', null) ->> 'state' = 'withdrawn' and (pg_temp.o('p2282')).price_offer_id is null);
reset role; reset request.jwt.claim.sub; select set_config('razom.trusted', '1', false); update public.orders set payment_status = 'escrow_held' where id = 'p2283'; select set_config('razom.trusted', '', false);
set role authenticated; set request.jwt.claim.sub = :A; select pg_temp.t('Schon bezahlt: kein neuer Preis', public.razom_price_change('p2283', 90) ->> 'reason' = 'paid');
reset role; reset request.jwt.claim.sub; insert into public.offers (id, order_id, translator_id, price, status) values ('f228', 'p2282', :A, 80, 'angenommen');
set role authenticated; set request.jwt.claim.sub = :A; update public.offers set price = 300 where id = 'f228'; reset role; reset request.jwt.claim.sub; select pg_temp.t('Angenommenes Angebot bleibt', (select price = 80 from public.offers where id = 'f228'));

-- ---------- 3. Zeittakt ----------
create function pg_temp.takt(own int, platform int, minutes int) returns text language plpgsql as $$
declare x public.order_times; begin
  update public.profiles set billing_takt = own where id = '00000000-0000-0000-0000-000000228001'; update public.platform_settings set time_step_min = platform;
  x.order_id := 'p2282'; x.translator_id := '00000000-0000-0000-0000-000000228001'; x.actual_started_at := now() - interval '2 hours'; x.actual_ended_at := now(); x.duration_minutes := minutes;
  perform public.razom_time_sync(x, 15); return (select timer_takt::int || '/' || billed_minutes::int from public.orders where id = 'p2282'); end $$;
select pg_temp.t('Nichts eingestellt: 15 Minuten', pg_temp.takt(null, 15, 46) = '15/60');
select pg_temp.t('Eigener kürzerer Takt gilt', pg_temp.takt(10, 15, 46) = '10/50' and pg_temp.takt(1, 15, 46) = '1/46');
select pg_temp.t('Eigener längerer und eigener freier Takt', pg_temp.takt(60, 15, 46) = '60/60' and pg_temp.takt(20, 15, 46) = '20/60');
select pg_temp.t('Höherer Standard nur ohne eigenen Takt', pg_temp.takt(null, 30, 46) = '30/60' and pg_temp.takt(15, 30, 31) = '15/45');

-- ---------- Konto gelöscht ----------
update public.profiles set erased_at = now() where id = :A;
select pg_temp.t('Mit dem Konto gelöscht', not exists (select 1 from public.translator_records where owner_id = :A));
rollback;
