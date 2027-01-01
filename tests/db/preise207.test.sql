-- RAZOM · Teil 207: mittlerer Preis als Orientierung (razom_price_guide). Eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
alter table public.profiles add column if not exists custom_tariffs jsonb;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   207 %', label; else raise exception 'FAIL 207 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
create temp table was as select id, is_visible_in_catalog v from public.profiles where role = 'translator';
update public.profiles set is_visible_in_catalog = false where role = 'translator';   -- nur die eigenen Testprofile zählen
insert into auth.users (id, email) select ('00000000-0000-0000-0000-00000020700' || i)::uuid, 't207' || i || '@x.de' from generate_series(1, 6) i;
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified)
  select ('00000000-0000-0000-0000-00000020700' || i)::uuid, 't207' || i || '@x.de', 'Person ' || i, case when i = 6 then 'client' else 'translator' end, true, i < 6, 'Stuttgart', '71/207/0000' || i, true, true from generate_series(1, 6) i;
update public.profiles p set is_visible_in_catalog = true, hourly_rate = v.h, page_rate = v.pg, km_rate = v.km, custom_tariffs = v.t::jsonb
  from (values (1, 99, 99, 1, '[]'),
    (2, 30, 20, 0.3, '[{"id":"l43_call","name":"a","unit":"piece","price":10,"fixed":true}]'),
    (3, 41.2, 35, 0.42, '[{"id":"l43_call","name":"a","unit":"minute","price":0.5}]'),
    (4, 60, null, 0.5, '[{"id":"l43_call","name":"a","unit":"interval_n","ul":"20","price":10}]')) v(i, h, pg, km, t)
 where p.id = ('00000000-0000-0000-0000-00000020700' || v.i)::uuid;
\set A '\'00000000-0000-0000-0000-000000207001\''
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Median ohne das eigene Profil, gerundet', public.razom_price_guide() -> 'hour' = '{"n":3,"v":41.0}');
select pg_temp.t('Kilometer auf den Cent', (public.razom_price_guide() #>> '{km,v}')::numeric = 0.42);
select pg_temp.t('Anruf bis 30 Min.: 10, 15 und 20 €', (public.razom_price_guide() #>> '{call,v}')::numeric = 15);
select pg_temp.t('unter 3 Profilen kein Wert', public.razom_price_guide() -> 'page' is null);
reset role; reset request.jwt.claim.sub; update public.profiles set suspended = true where id = '00000000-0000-0000-0000-000000207004';
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('gesperrtes Profil zählt nicht', public.razom_price_guide() = '{}'::jsonb);
reset role; reset request.jwt.claim.sub; update public.profiles set suspended = false where id = '00000000-0000-0000-0000-000000207004';
insert into public.user_preferences (user_id, translator) values ('00000000-0000-0000-0000-000000207004', '{"show":{"price":false}}') on conflict (user_id) do update set translator = excluded.translator;
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('ausgeblendeter Preis zählt nicht', public.razom_price_guide() = '{}'::jsonb);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000207006';
select pg_temp.t('Kunde bekommt nichts', public.razom_price_guide() = '{}'::jsonb);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Gast darf nicht', not has_function_privilege('anon', 'public.razom_price_guide()', 'execute'));
delete from auth.users where email like 't207_@x.de'; delete from public.profiles where email like 't207_@x.de';
update public.profiles p set is_visible_in_catalog = w.v from was w where w.id = p.id;
