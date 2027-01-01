-- Teil 221: Stand der eigenen Angebote, ohne Angaben zum Kunden oder zum gewählten Dolmetscher
\ir ../../supabase/migrations/20270101100221_teil221_angebote_stand.sql
create or replace function pg_temp.t(n text, ok boolean) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FAIL 221 %', n; end if; raise notice 'ok   221 %', n; end $$;
\set K '''22100000-0000-0000-0000-000000000001'''
\set U '''22100000-0000-0000-0000-000000000002'''
\set V '''22100000-0000-0000-0000-000000000003'''
insert into auth.users (id, email) values (:K, 'k221@x.de'), (:U, 'u221@x.de'), (:V, 'v221@x.de');
insert into public.profiles (id, email, full_name, role, is_verified) values (:K, 'k221@x.de', 'Kundin Geheim', 'client', false), (:U, 'u221@x.de', 'Dolm Eins', 'translator', true), (:V, 'v221@x.de', 'Dolm Zwei', 'translator', true);
insert into public.orders (id, client_id, client_name, status, translator_id, service_type, language, order_date, event_time, event_address, contact_phone, description, accepted_at, cancelled_at)
  select 'z221-' || a, :K, 'Kundin Geheim', s, tr::uuid, 'oral_onsite', 'Russisch', to_char(now() + d * interval '1 day', 'YYYY-MM-DD'), '12:00', 'Musterweg 1, 71638 Ludwigsburg', '+4915100000221', 'Frage geheim', case when tr is not null then now() end, case when s = 'storniert' then now() end
  from (values ('wait', 'offen', null, 5), ('yes', 'angenommen', '22100000-0000-0000-0000-000000000002', 5), ('other', 'angenommen', '22100000-0000-0000-0000-000000000003', 5), ('off', 'storniert', null, 5), ('past', 'offen', null, -3)) v(a, s, tr, d);
insert into public.offers (id, order_id, translator_id, price, status) select 'f221-' || a, 'z221-' || a, :U, 50, 'offen' from unnest(array['wait', 'yes', 'other', 'off', 'past', 'weg']) a;
insert into public.offers (id, order_id, translator_id, price, status) values ('f221-zur', 'z221-wait', :U, 50, 'zurueckgezogen'), ('f221-v', 'z221-wait', :V, 40, 'offen');
set role authenticated; set request.jwt.claim.sub = :U;
select pg_temp.t('Stand je Angebot', string_agg(replace(x ->> 'id', 'f221-', '') || '=' || (x ->> 'state') || '/' || (x ->> 'reason'), ' ' order by x ->> 'id') = 'off=no/cancelled other=no/other past=no/past wait=wait/ weg=no/closed yes=yes/') from public.razom_my_offers() x;
select pg_temp.t('Nur Ort, keine Angaben zu Personen', bool_and(x::text !~ 'Geheim|geheim|Musterweg|71638|15100000221|22100000|Dolm') and bool_or(x -> 'order' ->> 'city' = 'Ludwigsburg')) from public.razom_my_offers() x;
select pg_temp.t('Zeitpunkt der Entscheidung für die Glocke', count(*) = 3) from public.razom_my_offers() x where x ->> 'decided_at' is not null;
set request.jwt.claim.sub = :V; select pg_temp.t('Andere sehen nur das eigene Angebot', count(*) = 1 and min(x ->> 'id') = 'f221-v') from public.razom_my_offers() x;
reset role; reset request.jwt.claim.sub;
set role anon; do $$ begin perform public.razom_my_offers(); raise exception 'FAIL Gast'; exception when insufficient_privilege then null; end $$; reset role;
