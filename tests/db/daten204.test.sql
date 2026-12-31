-- RAZOM · Teil 204: eine Quelle je Angabe (erfundene Daten)
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   204 %', label; else raise exception 'FAIL 204 %', label; end if; end $$;
create function pg_temp.pr(k text) returns numeric language sql as $$ select price from public.translator_prices where owner_id = '00000000-0000-0000-0000-000000204001' and price_key = k $$;
create function pg_temp.pf() returns public.profiles language sql as $$ select p from public.profiles p where id = '00000000-0000-0000-0000-000000204001' $$;
create function pg_temp.b() returns public.translator_billing_profiles language sql as $$ select b from public.translator_billing_profiles b where user_id = '00000000-0000-0000-0000-000000204001' $$;
grant execute on all functions in schema pg_temp to authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000204001', 'd204@x.de'), ('00000000-0000-0000-0000-000000204002', 'k204@x.de');
insert into public.profiles (id, email, full_name, role, address, phone, is_verified) values
  ('00000000-0000-0000-0000-000000204001', 'd204@x.de', 'Dana Probe', 'translator', E'Musterweg 1\n70173 Stuttgart', '+490000204', true),
  ('00000000-0000-0000-0000-000000204002', 'k204@x.de', 'Kim Probe', 'client', '', '', false);
update public.profiles set role = 'translator', is_verified = true where id = '00000000-0000-0000-0000-000000204001';

set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000204001';
update public.profiles set hourly_rate = 42, km_rate = 0.4 where id = auth.uid();
select pg_temp.t('Profil → Leistungen und Preise', pg_temp.pr('begleitung') = 42 and pg_temp.pr('fahrt_km') = 0.4);
select pg_temp.t('Katalog der Leistungen zeigt denselben Satz', (select price = 42 and own_price from public.services_catalog where id = 'begleitung'));
update public.translator_prices set price = 45 where price_key = 'begleitung';
select pg_temp.t('Leistungen und Preise → Profil', (pg_temp.pf()).hourly_rate = 45 and (pg_temp.pf()).km_rate = 0.4);
update public.translator_prices set hidden = true where price_key = 'begleitung';
update public.profiles set hourly_rate = 46 where id = auth.uid();
select pg_temp.t('Ausgeschaltet bleibt ausgeschaltet', (select hidden and price = 46 from public.translator_prices where price_key = 'begleitung'));
update public.translator_prices set price = null, hidden = false where price_key = 'begleitung';
select pg_temp.t('Vorgabe nehmen gilt auch im Profil', pg_temp.pr('begleitung') = (select price from public.price_list where key = 'begleitung') and (pg_temp.pf()).hourly_rate = pg_temp.pr('begleitung'));
insert into public.translator_prices (price_key, price) values ('wba', 33);
select pg_temp.t('Andere Leistungen lassen das Profil in Ruhe', (pg_temp.pf()).km_rate = 0.4 and pg_temp.pr('wba') = 33);

insert into public.translator_billing_profiles (user_id, business_name, address, phone, email, iban, tax_office)
  values (auth.uid(), 'Dana Probe', 'Musterweg 1, 70173 Stuttgart', '+490000204', 'eigene@x.de', 'DE02120300000000202051', 'Finanzamt Musterstadt');
update public.profiles set full_name = 'Dana Neu', address = E'Musterweg 9\n70173 Stuttgart', phone = '+490000205' where id = auth.uid();
select pg_temp.t('Name, Anschrift und Telefon folgen dem Profil', (pg_temp.b()).business_name = 'Dana Neu' and (pg_temp.b()).address = 'Musterweg 9, 70173 Stuttgart' and (pg_temp.b()).phone = '+490000205');
select pg_temp.t('Eigene Rechnungs-E-Mail, IBAN und Finanzamt bleiben', (pg_temp.b()).email = 'eigene@x.de' and (pg_temp.b()).iban = 'DE02120300000000202051' and (pg_temp.b()).tax_office = 'Finanzamt Musterstadt');
update public.translator_billing_profiles set business_name = 'Büro Dana' where user_id = auth.uid();
update public.profiles set full_name = 'Dana Drei' where id = auth.uid();
select pg_temp.t('Eigener Name auf Rechnungen wird nicht überschrieben', (pg_temp.b()).business_name = 'Büro Dana');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000204002';
select pg_temp.t('Andere sehen weder Preise noch Rechnungsdaten', (select count(*) = 0 from public.translator_prices) and (select count(*) = 0 from public.translator_billing_profiles));
reset role; reset request.jwt.claim.sub;

-- Standard-Konto: die Preisliste bleibt führend
create temp table s204 as select default_translator_id as d from public.platform_settings limit 1;
update public.platform_settings set default_translator_id = '00000000-0000-0000-0000-000000204001';
update public.profiles set hourly_rate = 77 where id = '00000000-0000-0000-0000-000000204001';
select pg_temp.t('Standard-Konto ist nicht gekoppelt', pg_temp.pr('begleitung') <> 77);
update public.platform_settings set default_translator_id = (select d from s204);
select pg_temp.t('Hilfsfunktionen sind nicht aufrufbar', not has_function_privilege('authenticated', 'public.razom_t204_linked(uuid)', 'execute'));
