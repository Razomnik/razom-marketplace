-- RAZOM · Teil 219: Support-Anfragen kommen beim Admin an, die Antwort zurück; Fremde sehen nichts. Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
-- alte Tabelle aus der Anfangszeit (so wie live, ohne opener_id)
create table if not exists public.support_tickets (id uuid primary key, ticket_number text, order_id uuid, category text, status text, subject text, messages jsonb, created_at timestamptz default now(), ticket_type text, resolved_at timestamptz, creator_id uuid);
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   219 %', label; else raise exception 'FAIL 219 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set T '''00000000-0000-0000-0000-000000219101'''
\set K '''00000000-0000-0000-0000-000000219102'''
\set A '''00000000-0000-0000-0000-000000219103'''
\set R '''00000000-0000-0000-0000-000000219201'''
\set O '''00000000-0000-0000-0000-000000219202'''
insert into auth.users (id, email) values (:T, 't219@x.de'), (:K, 'k219@x.de'), (:A, 'a219@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified) values (:T, 't219@x.de', 'Darina Muster', 'translator', true, true), (:K, 'k219@x.de', 'Kunde Muster', 'client', true, false), (:A, 'a219@x.de', 'Admin Muster', 'admin', true, true);
insert into public.support_tickets (id, category, status, subject, messages, creator_id) values (:O, 'app_open', 'open', 'Alt', '[{"role":"translator","text":"Alte Frage"}]', :T);
\ir ../../supabase/migrations/20270101100219_teil219_support_anfragen.sql
select pg_temp.t('alte Anfrage übernommen, Original bleibt', (select user_id = :T and messages -> -1 ->> 'text' = 'Alte Frage' and told_admin_at is not null from public.support_requests where id = :O) and (select count(*) from public.support_tickets where id = :O) = 1);
\ir ../../supabase/migrations/20270101100219_teil219_support_anfragen.sql
select pg_temp.t('zweiter Lauf: keine Dublette', (select count(*) from public.support_requests where id = :O) = 1);
delete from public.support_requests where id = :O;

set role authenticated; set request.jwt.claim.sub = :T;
select public.razom_support_send(jsonb_build_object('id', :R, 'ticket_type', 'app', 'category', 'app_open', 'order_id', 'fremd', 'created_at', '2026-12-20T10:00:00Z', 'messages', '[{"id":"m-000001","text":"Knopf geht nicht","ts":"2026-12-20T10:00:00Z","role":"admin"}]'::jsonb)) as j \gset
select pg_temp.t('gesendet: Nummer vom Server, altes Datum, fremder Auftrag fällt weg, Rolle nicht fälschbar', (:'j'::jsonb ->> 'ok')::boolean and :'j'::jsonb #>> '{item,ticket_number}' ~ '^TKT-\d{4}-\d{4,}$' and (:'j'::jsonb #>> '{item,created_at}')::date = '2026-12-20' and :'j'::jsonb #>> '{item,order_id}' = '' and :'j'::jsonb #>> '{item,messages,0,role}' = 'translator');
select pg_temp.t('Wiederholung ändert nichts', jsonb_array_length(public.razom_support_send(jsonb_build_object('id', :R, 'ticket_type', 'app', 'category', 'app_open', 'messages', '[{"id":"m-000001","text":"Knopf geht nicht"}]'::jsonb)) #> '{item,messages}') = 1);
select pg_temp.t('leer und ungültig abgelehnt', public.razom_support_send('{"id":"x"}') ->> 'reason' = 'invalid' and public.razom_support_send(jsonb_build_object('id', gen_random_uuid(), 'ticket_type', 'app', 'category', 'app_open', 'messages', '[]'::jsonb)) ->> 'reason' = 'empty');
select pg_temp.t('nur der Admin sieht die Liste und antwortet', public.razom_support_list() ->> 'reason' = 'admin' and public.razom_support_answer(:R, 'x') ->> 'reason' = 'admin');
do $$ begin insert into public.support_requests (id, number) values (gen_random_uuid(), 'x'); raise exception 'FAIL 219 direkt schreiben'; exception when insufficient_privilege then raise notice 'ok   219 direkt schreiben geht nicht'; end $$;
do $$ begin perform public.razom_support_due(); raise exception 'FAIL 219 due'; exception when insufficient_privilege then raise notice 'ok   219 Hinweise liest nur der Bot'; end $$;

set request.jwt.claim.sub = :K;
select pg_temp.t('andere Person: nichts zu sehen, nichts zu ändern', (select count(*) from public.support_requests) = 0 and public.razom_support_mine() -> 'items' = '[]' and public.razom_support_send(jsonb_build_object('id', :R, 'ticket_type', 'app', 'category', 'app_open', 'messages', '[{"id":"m-000009","text":"fremd"}]'::jsonb)) ->> 'reason' = 'access');

reset role; select public.razom_support_due() as d \gset
select pg_temp.t('Bot: eine neue Anfrage, nur einmal', (:'d'::jsonb ->> 'fresh')::int >= 1 and :'d'::jsonb -> 'answers' = '[]' and (public.razom_support_due() ->> 'fresh')::int = 0);
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Admin: wartet auf Antwort, mit Namen', (select x ->> 'name' = 'Darina Muster' and (x ->> 'waiting')::boolean from jsonb_array_elements(public.razom_support_list() -> 'items') x where x ->> 'id' = :R) and (public.razom_support_list() ->> 'waiting')::int >= 1);
select pg_temp.t('Antwort: in Arbeit, wartet nicht mehr', (select (r ->> 'ok')::boolean and r #>> '{item,status}' = 'in_progress' and not (r #>> '{item,waiting}')::boolean from public.razom_support_answer(:R, 'Bitte neu laden') r));
reset role; update public.support_requests set updated_at = now() + interval '1 second' where id = :R; select public.razom_support_due() as d \gset
select pg_temp.t('Bot: Hinweis an die Person, ohne Text', :'d'::jsonb -> 'answers' @> jsonb_build_array(jsonb_build_object('user_id', :T)) and :'d' !~ 'neu laden' and public.razom_support_due() -> 'answers' = '[]');
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Person sieht die Antwort als ungelesen', (public.razom_support_mine() #>> '{items,0,unread}')::boolean and public.razom_support_mine() #>> '{items,0,messages,1,text}' = 'Bitte neu laden');
set request.jwt.claim.sub = :A; select pg_temp.t('gelöst', public.razom_support_answer(:R, '', 'resolved') #>> '{item,status}' = 'resolved');
select pg_temp.t('gelöst steht bei den Erledigten', not exists (select 1 from jsonb_array_elements(public.razom_support_list() -> 'items') x where x ->> 'id' = :R) and exists (select 1 from jsonb_array_elements(public.razom_support_list(true) -> 'items') x where x ->> 'id' = :R));
set request.jwt.claim.sub = :T;
select pg_temp.t('neue Nachricht öffnet wieder', public.razom_support_send(jsonb_build_object('id', :R, 'ticket_type', 'app', 'category', 'app_open', 'messages', '[{"id":"m-000002","text":"Geht noch nicht"}]'::jsonb)) #>> '{item,status}' = 'open');
select pg_temp.t('Datenkopie enthält die Anfragen', jsonb_array_length(public.razom_settings_export() #> '{data,support_requests}') = 1);
create temp table res as select public.razom_account_delete('LÖSCHEN') as j;
select pg_temp.t('Konto gelöscht: Bestätigung nennt sie', j -> 'receipt' -> 'deleted' @> '[{"k": "support", "n": 1}]') from res;
reset role; select pg_temp.t('und sie sind weg', not exists (select 1 from public.support_requests where id = :R));
rollback;
drop table public.support_tickets;
