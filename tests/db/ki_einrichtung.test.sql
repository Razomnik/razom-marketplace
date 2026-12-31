-- RAZOM · Teil 148: Einrichtung per KI – eigene Leistungen, Übernahme, Grenzen. Läuft in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   148 %', label; else raise exception 'FAIL 148 %', label; end if; end $$;
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   148 % (%)', label, left(sqlerrm, 60); return; end if;
    raise exception 'FAIL 148 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 148 %: kein Fehler', label;
end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000148001', 'a148@x.de'), ('00000000-0000-0000-0000-000000148002', 'b148@x.de'), ('00000000-0000-0000-0000-000000148003', 'k148@x.de');
insert into public.profiles (id, email, full_name, role, address) values ('00000000-0000-0000-0000-000000148001', 'a148@x.de', 'Anna Eins', 'translator', 'Weg 1, 71638 Ludwigsburg'),
  ('00000000-0000-0000-0000-000000148002', 'b148@x.de', 'Boris Zwei', 'translator', ''), ('00000000-0000-0000-0000-000000148003', 'k148@x.de', 'Klient', 'client', '');
update public.profiles set role = 'translator', is_kleinunternehmer = true, tax_number = '71/123/45678' where id::text like '%148001';
update public.profiles set role = 'translator' where id::text like '%148002';
create temp table pl0 as select key, price, unit, active from public.price_list; grant select on pl0 to authenticated;

set role anon; reset request.jwt.claim.sub;
select pg_temp.err('anon übernimmt nichts', 'permission denied', $q$select public.razom_setup_apply('{}')$q$);
select pg_temp.err('anon liest keine eigenen Leistungen', 'permission denied', 'select * from public.translator_services');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000148003';
select pg_temp.err('Kunde: kein Zugriff', 'RAZOM_SETUP:access', $q$select public.razom_setup_apply('{"defaults":{"takt":15}}')$q$);
select pg_temp.err('Kunde legt keine Leistung an', 'row-level security', $q$insert into public.translator_services (title, price) values ('x', 1)$q$);
select pg_temp.err('Zähler nur für den Server', 'permission denied', $q$select public.razom_ai_setup_take(auth.uid(), -1)$q$);

-- Übernahme: Beispiel von Nik
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000148001';
select set_config('t.y', extract(year from public.invoice_berlin_today())::text, false);
select public.razom_setup_apply(('{"services":[{"title":"Dolmetschen vor Ort","item_type":"service","category":"translation","unit":"hour","price":35},{"title":"Fahrtkosten","item_type":"surcharge","category":"surcharges","unit":"trip","price":10},
  {"id":"telefon","title":"Telefon","item_type":"service","category":"translation","unit":"' || (select unit from public.price_list where key = 'telefon') || '","price":0.7}],
  "defaults":{"hourly_rate":35,"takt":15,"min_amount":30},"numbering":[{"type":"RE","prefix":"T","sep":"-","with_year":true,"digits":3,"last_no":14}],
  "billing":{"iban":"DE89 3704 0044 0532 0130 00","payment_due_days":14},"schedule":{"days":[1,3],"hours":true,"from":"10:00","to":"16:00"}}')::jsonb);
select pg_temp.t('eigene Leistungen im Katalog', (select count(*) = 2 and bool_and(own_price and is_active and id like 'own:%' and length(id) = 40) from public.services_catalog where name_de in ('Dolmetschen vor Ort', 'Fahrtkosten')));
select pg_temp.t('bekannte Position: eigener Preis', (select price = 0.70 and own_price from public.services_catalog where id = 'telefon'));
select pg_temp.t('nächste Nummer T-Jahr-015', (select v ->> 'next' = 'T-' || current_setting('t.y') || '-015' from jsonb_array_elements(public.razom_ws_numbering()) v where v ->> 'type' = 'RE'));
select pg_temp.t('Datenkopie enthält eigene Leistungen und Preise', (select jsonb_array_length(e -> 'data' -> 'own_services') = 2 and jsonb_array_length(e -> 'data' -> 'own_prices') = 2 /* seit Teil 204 auch der Stundensatz */ from (select public.razom_settings_export() e) x));
select pg_temp.t('Schritt gilt als erledigt', (select ai_setup_seen_at is not null from public.profiles where id = auth.uid()));
select pg_temp.t('andere Belegarten unverändert', (select v ->> 'prefix' = 'QU' and (v ->> 'last_no')::int = 0 from jsonb_array_elements(public.razom_ws_numbering()) v where v ->> 'type' = 'QU'));
select pg_temp.t('IBAN gespeichert, § 19 und Steuernummer aus dem Profil', (select iban = 'DE89370400440532013000' and is_small_business_19_ustg and tax_number = '71/123/45678' and business_name = 'Anna Eins' from public.translator_billing_profiles where user_id = auth.uid()));
select pg_temp.t('Grundtarif und Zeitplan', (select hourly_rate = 35 and billing_takt = 15 and billing_min_amount = 30 and schedule_prefs ->> 'from' = '10:00' and schedule_prefs -> 'days' = '[1, 3]' and schedule_prefs ->> 'buffer' = '60' from public.profiles where id = auth.uid()));

-- direkt aus der App: Mindestbetrag und „Später“
update public.profiles set billing_min_amount = 25, ai_setup_seen_at = now() where id = auth.uid();
select pg_temp.t('Mindestbetrag im eigenen Profil änderbar', (select billing_min_amount = 25 from public.profiles where id = auth.uid()));
update public.profiles set billing_min_amount = 30 where id = auth.uid();

-- Monat in der Nummer (Teil 146)
select public.razom_setup_apply('{"numbering":[{"type":"QU","prefix":"QT","sep":"/","with_year":true,"with_month":true,"digits":3,"yearly_reset":true,"monthly_reset":true,"last_no":7}]}');
select pg_temp.t('Nummer mit Monat', (select v ->> 'next' ~ '^QT/20\d\d/\d\d/008$' from jsonb_array_elements(public.razom_ws_numbering()) v where v ->> 'type' = 'QU'));
select pg_temp.t('Frage nach den Nummern ist beantwortet', (public.razom_ws_numbering_state() ->> 'answered')::boolean);
select public.razom_setup_apply('{"numbering":[{"type":"RE","prefix":"QT"},{"type":"QU","prefix":"T"}]}');
select pg_temp.t('Kürzel tauschen geht in einem Schritt', (select v ->> 'prefix' = 'QT' from jsonb_array_elements(public.razom_ws_numbering()) v where v ->> 'type' = 'RE'));
select public.razom_setup_apply('{"numbering":[{"type":"RE","prefix":"T"},{"type":"QU","prefix":"QU","sep":"-","with_month":false,"monthly_reset":false,"last_no":0}]}');

-- nur der gewählte Bereich
select public.razom_setup_apply('{"schedule":{"buffer":30}}');
select pg_temp.t('nur Zeitplan geändert, Rest bleibt', (select schedule_prefs ->> 'buffer' = '30' and schedule_prefs ->> 'from' = '10:00' and hourly_rate = 35 from public.profiles where id = auth.uid()) and (select count(*) = 2 from public.translator_services));
select public.razom_setup_apply(jsonb_build_object('services', jsonb_build_array(jsonb_build_object('id', (select id from public.services_catalog where name_de = 'Fahrtkosten'), 'title', 'Fahrtkosten', 'item_type', 'surcharge', 'category', 'surcharges', 'unit', 'trip', 'price', 12))));
select pg_temp.t('eigene Leistung geändert, nicht verdoppelt', (select count(*) = 2 and max(price) filter (where title = 'Fahrtkosten') = 12 from public.translator_services));

-- alles oder nichts
select pg_temp.err('Zähler zurück wird abgelehnt oder Kürzel doppelt', 'RAZOM_WS:prefix_taken', $q$select public.razom_setup_apply('{"services":[{"title":"Rest","item_type":"service","category":"translation","unit":"hour","price":1}],"numbering":[{"type":"RE","prefix":"QU"}]}')$q$);
select pg_temp.t('Fehler: auch die Leistung ist nicht angelegt', not exists (select 1 from public.translator_services where title = 'Rest'));
select pg_temp.err('Preis fehlt', 'RAZOM_SETUP:price', $q$select public.razom_setup_apply('{"services":[{"title":"x","item_type":"service","category":"translation","unit":"hour","price":""}]}')$q$);
select pg_temp.err('Rabatt über 100 %', 'percent_ck', $q$select public.razom_setup_apply('{"services":[{"title":"x","item_type":"discount","category":"discounts","unit":"percent","price":120}]}')$q$);
select pg_temp.err('unbekannte Einheit', 'unit_check', $q$select public.razom_setup_apply('{"services":[{"title":"x","item_type":"service","category":"translation","unit":"hourly","price":1}]}')$q$);

-- andere Dolmetscher
select set_config('t.own', (select id from public.services_catalog where name_de = 'Fahrtkosten'), false);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000148002';
select pg_temp.t('zweiter Dolmetscher sieht nichts davon', (select count(*) = 0 from public.translator_services) and not exists (select 1 from public.services_catalog where id like 'own:%') and (select not own_price from public.services_catalog where id = 'telefon'));
select pg_temp.err('fremde Leistung ändern', 'RAZOM_SETUP:services', format($q$select public.razom_setup_apply('{"services":[{"id":"%s","title":"x","item_type":"service","category":"translation","unit":"hour","price":1}]}')$q$, current_setting('t.own')));
update public.translator_services set price = 1; delete from public.translator_services;
select pg_temp.err('Leistung für andere anlegen', 'row-level security', $q$insert into public.translator_services (owner_id, title, price) values ('00000000-0000-0000-0000-000000148001', 'x', 1)$q$);
reset role;
select pg_temp.t('Leistungen des ersten sind unberührt', (select count(*) = 2 and min(price) = 12 from public.translator_services));
select pg_temp.t('gemeinsame Preisliste unverändert', not exists (select key, price, unit, active from public.price_list except select * from pl0));

-- Grenzen
reset request.jwt.claim.sub; select set_config('razom.trusted', '1', false);
update public.platform_settings set ai_setup_day_limit = 2, ai_setup_month_limit = 3;
select pg_temp.t('Tag: 2 je Dolmetscher', (public.razom_ai_setup_take('00000000-0000-0000-0000-000000148001', 1) ->> 'left') = '1' and (public.razom_ai_setup_take('00000000-0000-0000-0000-000000148001', 1) ->> 'ok')::boolean
  and not (public.razom_ai_setup_take('00000000-0000-0000-0000-000000148001', 1) ->> 'ok')::boolean);
select pg_temp.t('zurückgebucht: wieder einer frei', (public.razom_ai_setup_take('00000000-0000-0000-0000-000000148001', -1) ->> 'left') = '1');
select public.razom_ai_setup_take('00000000-0000-0000-0000-000000148001', 1);
select pg_temp.t('Monat: 3 für alle', (public.razom_ai_setup_take('00000000-0000-0000-0000-000000148002', 1) ->> 'ok')::boolean and not (public.razom_ai_setup_take('00000000-0000-0000-0000-000000148002', 1) ->> 'ok')::boolean);
update public.platform_settings set ai_setup_day_limit = 10, ai_setup_month_limit = 300;
update public.profiles set erased_at = now() where id = '00000000-0000-0000-0000-000000148001';
select pg_temp.t('Konto gelöscht: Leistungen, Preise und Zähler weg', not exists (select 1 from public.translator_services) and not exists (select 1 from public.translator_prices where owner_id::text like '%148001') and not exists (select 1 from public.ai_setup_usage where user_id::text like '%148001'));
