-- RAZOM · Teil 193: Einladungslink des Dolmetschers – Zuordnung nach der ersten Anmeldung (Google, Telegram, E-Mail-Code). Eigene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claims; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   193 %', label; else raise exception 'FAIL 193 %', label; end if; end $$;
create function pg_temp.by(p uuid) returns text language sql security definer as $$ select coalesce(invited_by, '') from public.profiles where id = p $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000193001\''
\set T '\'00000000-0000-0000-0000-000000193002\''
\set U '\'00000000-0000-0000-0000-000000193003\''
insert into auth.users (id, email) values (:K, 'k193@x.de'), (:T, 't193@x.de'), (:U, 'u193@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified) values
  (:K, 'k193@x.de', 'Karla Kundin', 'client', true, false, 'Ludwigsburg', null, false, false), (:T, 't193@x.de', 'Toni Wahl', 'translator', true, true, 'Stuttgart', '71/193/00001', true, true),
  (:U, 'u193@x.de', 'Ute Andere', 'translator', true, true, 'Stuttgart', '71/193/00002', true, true);
set role authenticated; set request.jwt.claim.sub = :K;
update public.profiles set invited_by = '00000000-0000-0000-0000-0000001930ff' where id = :K;
select pg_temp.t('unbekannter Einladender zählt nicht', pg_temp.by(:K) = '');
update public.profiles set invited_by = :T where id = :K;
select pg_temp.t('Kundin wird nach der Anmeldung zugeordnet', pg_temp.by(:K) = :T);
update public.profiles set invited_by = :U where id = :K;
select pg_temp.t('einmal gesetzt, bleibt', pg_temp.by(:K) = :T);
set request.jwt.claim.sub = :T;
select pg_temp.t('Dolmetscher sieht nur den Vornamen', public.my_invited_clients() -> 0 ->> 'name' = 'Karla' and jsonb_array_length(public.my_invited_clients()) = 1);
set request.jwt.claim.sub = :U;
select pg_temp.t('andere sehen nichts', jsonb_array_length(public.my_invited_clients()) = 0);
reset role; reset request.jwt.claim.sub;
delete from public.profiles where id in (:K, :T, :U); delete from auth.users where id in (:K, :T, :U);
