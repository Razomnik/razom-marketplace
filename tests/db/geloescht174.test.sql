-- RAZOM · Teil 174: gelöschte Konten bleiben gesperrt und ohne Freigabe. Läuft nach den übrigen Tests.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   174 %', label; else raise exception 'FAIL 174 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to authenticated;
\set G '\'00000000-0000-0000-0000-000000174001\''
\set L '\'00000000-0000-0000-0000-000000174002\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:G, 'g174@x.de'), (:L, 'l174@x.de');
insert into public.profiles (id, email, full_name, role) values (:G, 'g174@x.de', 'G', 'client'), (:L, 'l174@x.de', 'L', 'client');
update public.profiles set suspended = true, erased_at = now(), full_name = 'Gelöscht' where id = :G;
update public.profiles set suspended = true where id = :L;
set role authenticated; set request.jwt.claim.sub = :ADM;
select public.admin_member_set(:G, 'unblock'), public.admin_member_set(:G, 'role_translator'), public.admin_member_set(:L, 'unblock');
update public.profiles set is_verified = true, erased_at = null where id = :G;
reset role;
select pg_temp.t('gelöscht: weder entsperrt noch freigegeben', suspended and role = 'client' and not coalesce(is_verified, false) and erased_at is not null) from public.profiles where id = :G;
select pg_temp.t('lebendes Konto lässt sich entsperren', not suspended) from public.profiles where id = :L;
