-- RAZOM · Teil 171: Eingang des Admins. Läuft nach tagesplan.test.sql (nutzt dessen Konten und Rechnung).
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   171 %', label; else raise exception 'FAIL 171 %', label; end if; end $$;
create function pg_temp.it(p jsonb, id text) returns jsonb language sql as $$ select x from jsonb_array_elements(p -> 'items') x where x ->> 'entity_id' = id $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
reset role;
insert into public.client_chat_threads (client_id, lang) values ('00000000-0000-0000-0000-000000165001', 'uk') on conflict (client_id) do update set lang = 'uk', last_owner_at = null;
delete from public.client_chat where client_id = '00000000-0000-0000-0000-000000165001';
insert into public.client_chat (client_id, role, body, for_owner, created_at) values
  ('00000000-0000-0000-0000-000000165001', 'client', 'uralt', true, now() - interval '5 days'), ('00000000-0000-0000-0000-000000165001', 'client', 'erste', true, now() - interval '2 hours'),
  ('00000000-0000-0000-0000-000000165001', 'ai', 'Assistent', false, now() - interval '90 minutes'), ('00000000-0000-0000-0000-000000165001', 'client', 'zweite', true, now() - interval '1 hour');
insert into public.clients (full_name, phone) select 'Belegkundin', '+4915155501710' where not exists (select 1 from public.clients where full_name = 'Belegkundin');
insert into public.client_doc_requests (client_id, kind, period, note) select id, 'rechnung', 'Dezember', 'bitte' from public.clients where full_name = 'Belegkundin';
create temp table q171 as select id::text id from public.client_doc_requests where period = 'Dezember' and note = 'bitte'; grant all on q171 to authenticated;

set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000165009';
select pg_temp.t('zwei unbeantwortete Nachrichten, alte und Assistent nicht', (select x ->> 'text' = E'erste\nzweite' and x ->> 'n' = '2' and x ->> 'lang' = 'uk' and x ->> 'name' = 'Klara Test' from (select pg_temp.it(public.razom_admin_inbox(), '00000000-0000-0000-0000-000000165001') x) z));
select pg_temp.t('offener Belegwunsch', (select x ->> 'kind' = 'document' and x ->> 'doc' = 'rechnung' and x ->> 'period' = 'Dezember' from (select pg_temp.it(public.razom_admin_inbox(), (select id from q171)) x) z));
select pg_temp.t('überfällige Rechnung: genau eine, Stufe leer', (select count(*) = 1 and bool_and(f.value ->> 'level' is null) from jsonb_each(public.razom_admin_inbox() -> 'facts') f));
reset role; create temp table n171 as select full_name from public.profiles where id = '00000000-0000-0000-0000-000000165001';
set session_replication_role = replica; update public.profiles set full_name = 'Gelöschter Nutzer (DSGVO)' where id = '00000000-0000-0000-0000-000000165001'; update public.clients set full_name = 'Gelöschter Nutzer (DSGVO)' where full_name = 'Belegkundin'; set session_replication_role = origin;
set role authenticated;
select pg_temp.t('gelöschte Konten erscheinen nicht', (select pg_temp.it(p, '00000000-0000-0000-0000-000000165001') is null and pg_temp.it(p, (select id from q171)) is null from (select public.razom_admin_inbox() p) z));
reset role; set session_replication_role = replica; update public.profiles set full_name = (select full_name from n171) where id = '00000000-0000-0000-0000-000000165001'; update public.clients set full_name = 'Belegkundin' where id = (select client_id from public.client_doc_requests where id::text = (select id from q171)); set session_replication_role = origin;
reset role; update public.client_chat_threads set last_owner_at = now() where client_id = '00000000-0000-0000-0000-000000165001'; update public.client_doc_requests set status = 'erledigt' where id::text = (select id from q171);
set role authenticated;
select pg_temp.t('nach Antwort und Erledigung weg', (select pg_temp.it(p, '00000000-0000-0000-0000-000000165001') is null and pg_temp.it(p, (select id from q171)) is null from (select public.razom_admin_inbox() p) z));
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000165001';
select pg_temp.t('Kundin bekommt nichts', public.razom_admin_inbox() = '{"ok": false, "reason": "admin"}');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000165002';
select pg_temp.t('Dolmetscherin bekommt nichts', public.razom_admin_inbox() = '{"ok": false, "reason": "admin"}');
reset role;
select pg_temp.t('ohne Anmeldung nicht aufrufbar', not has_function_privilege('anon', 'public.razom_admin_inbox()', 'execute'));
