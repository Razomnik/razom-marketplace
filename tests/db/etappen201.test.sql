-- RAZOM · Teil 201: Etappen und Aufgaben – nur der Admin liest und schreibt. Erfundene Inhalte.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   201 %', label; else raise exception 'FAIL 201 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlstate; end $$;
create function pg_temp.st(p jsonb, i integer) returns jsonb language sql as $$ select p -> 'stages' -> (i - 1) $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000201001\''
\set T '\'00000000-0000-0000-0000-000000201002\''
\set A '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:K, 'k201@x.de'), (:T, 't201@x.de');
insert into public.profiles (id, email, full_name, role, is_verified) values (:K, 'k201@x.de', 'Karla', 'client', true), (:T, 't201@x.de', 'Toni', 'translator', true);
create temp table f201 as select '{"stages":[{"title":"Eins","description":"d","metric_label":"m","metric_value":"5","tasks":[{"title":"A","category":"product","done":true},{"title":"B","category":"legal"},{"title":"C","category":"growth","required":false}]},{"title":"Zwei","tasks":[{"title":"D","category":"tax","owner_role":"accounting"}]},{"title":"Drei"}]}'::jsonb j;
grant select on f201 to authenticated;

select pg_temp.t('nach der Migration leer', (select count(*) = 0 from public.roadmap_stages) and (select count(*) = 0 from public.roadmap_tasks));
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('falsche Kategorie: nichts eingetragen', public.razom_roadmap_fill('{"stages":[{"title":"X","tasks":[{"title":"Y","category":"zzz"}]}]}') ->> 'reason' = 'input' and jsonb_array_length(public.razom_roadmap() -> 'stages') = 0);
select pg_temp.t('Steuer als erledigt ohne Notiz: abgelehnt', public.razom_roadmap_fill('{"stages":[{"title":"X","tasks":[{"title":"Y","category":"tax","done":true}]}]}') ->> 'reason' = 'input');
select pg_temp.t('mehr als 5 Etappen oder kein Feld: abgelehnt', public.razom_roadmap_fill('{"stages":[{"title":"1"},{"title":"2"},{"title":"3"},{"title":"4"},{"title":"5"},{"title":"6"}]}') ->> 'reason' = 'input' and public.razom_roadmap_fill('{}') ->> 'reason' = 'input');
select pg_temp.t('Befüllen: erste offen, Rest gesperrt', (r ->> 'ok')::boolean and pg_temp.st(r, 1) ->> 'status' = 'active' and pg_temp.st(r, 2) ->> 'status' = 'locked' and jsonb_array_length(pg_temp.st(r, 1) -> 'tasks') = 3 and pg_temp.st(r, 1) -> 'tasks' -> 0 ->> 'completed_at' is not null) from (select public.razom_roadmap_fill((select j from f201)) r) q;
select pg_temp.t('zweites Befüllen überschreibt nichts', public.razom_roadmap_fill((select j from f201)) ->> 'reason' = 'filled');
select pg_temp.t('Admin liest die Tabellen', (select count(*) = 3 from public.roadmap_stages) and (select count(*) = 4 from public.roadmap_tasks));
select pg_temp.t('Admin schreibt nur über die Funktionen', pg_temp.err('update public.roadmap_stages set status = ''completed''') = '42501' and pg_temp.err('delete from public.roadmap_tasks') = '42501');

-- Kunde, Dolmetscher, Gast
create temp table ids201 as select (select id from public.roadmap_stages where order_index = 1) s1, (select id from public.roadmap_stages where order_index = 3) s3, (select id from public.roadmap_tasks where title = 'A') a, (select id from public.roadmap_tasks where title = 'B') b;
do $$ declare u text; r jsonb; begin
  foreach u in array array['00000000-0000-0000-0000-000000201001', '00000000-0000-0000-0000-000000201002'] loop
    perform set_config('request.jwt.claim.sub', u, false);
    perform pg_temp.t(u || ' sieht keine Etappe und keine Aufgabe', (select count(*) = 0 from public.roadmap_stages) and (select count(*) = 0 from public.roadmap_tasks));
    foreach r in array array[public.razom_roadmap(), public.razom_roadmap_metrics(), public.razom_roadmap_fill('{}'), public.razom_roadmap_task(jsonb_build_object('id', (select a from ids201), 'is_done', false)), public.razom_roadmap_task_delete((select a from ids201)), public.razom_roadmap_stage((select s3 from ids201), 'unlock')] loop
      perform pg_temp.t(u || ' wird abgewiesen, ohne Inhalt', r = '{"ok": false, "reason": "admin"}'::jsonb); end loop;
    perform pg_temp.t(u || ' schreibt nicht direkt', pg_temp.err('insert into public.roadmap_stages (order_index, title) values (4, ''x'')') = '42501' and pg_temp.err('update public.roadmap_tasks set is_done = true') = '42501');
  end loop; end $$;
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('Gast: weder Tabellen noch Funktionen', pg_temp.err('select * from public.roadmap_stages') = '42501' and pg_temp.err('select * from public.roadmap_tasks') = '42501' and pg_temp.err('select public.razom_roadmap()') = '42501' and pg_temp.err('select public.razom_roadmap_metrics()') = '42501' and pg_temp.err('select public.razom_roadmap_fill(''{}'')') = '42501');

-- Aufgaben und Etappen
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Abschluss erst mit allen Pflichtaufgaben', public.razom_roadmap_stage((select s1 from ids201), 'complete') ->> 'reason' = 'open_tasks');
select pg_temp.t('Recht: erledigt nur mit Notiz oder Link', public.razom_roadmap_task(jsonb_build_object('id', (select b from ids201), 'is_done', true)) ->> 'reason' = 'proof');
select pg_temp.t('Link nur https', public.razom_roadmap_task(jsonb_build_object('id', (select b from ids201), 'evidence_url', 'javascript:alert(1)')) ->> 'reason' = 'url');
select pg_temp.t('mit Notiz erledigt', pg_temp.st(r, 1) -> 'tasks' -> 1 ->> 'is_done' = 'true' and pg_temp.st(r, 1) -> 'tasks' -> 1 ->> 'completed_at' is not null and pg_temp.st(r, 1) -> 'tasks' -> 1 ->> 'title' = 'B') from (select public.razom_roadmap_task(jsonb_build_object('id', (select b from ids201), 'is_done', true, 'notes', 'bestätigt am 1.1.')) r) q;
select pg_temp.t('Notiz einer erledigten Aufgabe nicht löschbar', public.razom_roadmap_task(jsonb_build_object('id', (select b from ids201), 'notes', '')) ->> 'reason' = 'proof');
select pg_temp.t('eigene Aufgabe steht am Ende', pg_temp.st(r, 1) -> 'tasks' -> 3 ->> 'title' = 'Eigene' and (pg_temp.st(r, 1) -> 'tasks' -> 3 ->> 'is_custom')::boolean and pg_temp.st(r, 1) -> 'tasks' -> 3 ->> 'due_date' = '2027-02-28') from (select public.razom_roadmap_task(jsonb_build_object('stage_id', (select s1 from ids201), 'title', ' Eigene ', 'category', 'team', 'due_date', '2027-02-28', 'is_required', true)) r) q;
select pg_temp.t('leerer Titel, falsches Datum, falsche Kategorie', public.razom_roadmap_task(jsonb_build_object('stage_id', (select s1 from ids201), 'title', ' ')) ->> 'reason' = 'title' and public.razom_roadmap_task(jsonb_build_object('stage_id', (select s1 from ids201), 'title', 'x', 'due_date', '31.31.')) ->> 'reason' = 'input' and public.razom_roadmap_task(jsonb_build_object('stage_id', (select s1 from ids201), 'title', 'x', 'category', 'q')) ->> 'reason' = 'input');
select pg_temp.t('neue Pflichtaufgabe hält den Abschluss auf', public.razom_roadmap_stage((select s1 from ids201), 'complete') ->> 'reason' = 'open_tasks');
select pg_temp.t('vorgegebene Aufgabe nicht löschbar, eigene schon', public.razom_roadmap_task_delete((select a from ids201)) ->> 'reason' = 'fixed' and jsonb_array_length(pg_temp.st(public.razom_roadmap_task_delete((select id from public.roadmap_tasks where title = 'Eigene')), 1) -> 'tasks') = 3);
select pg_temp.t('Abschluss öffnet die nächste', pg_temp.st(r, 1) ->> 'status' = 'completed' and pg_temp.st(r, 2) ->> 'status' = 'active' and pg_temp.st(r, 3) ->> 'status' = 'locked') from (select public.razom_roadmap_stage((select s1 from ids201), 'complete') r) q;
select pg_temp.t('von Hand öffnen und wieder aufnehmen', pg_temp.st(public.razom_roadmap_stage((select s3 from ids201), 'unlock'), 3) ->> 'status' = 'active' and pg_temp.st(public.razom_roadmap_stage((select s1 from ids201), 'reopen'), 1) ->> 'status' = 'active' and public.razom_roadmap_stage((select s1 from ids201), 'reopen') ->> 'reason' = 'state');
select pg_temp.t('leere Etappe nicht abschließbar', public.razom_roadmap_stage((select s3 from ids201), 'complete') ->> 'reason' = 'open_tasks');

-- Zahlen: gleich wie in der Analytik und in „Zahlungen“
reset role; reset request.jwt.claim.sub;
create temp table m201 as select null::jsonb v, null::jsonb n; grant all on m201 to authenticated;
set role authenticated; set request.jwt.claim.sub = :A; update m201 set v = public.razom_roadmap_metrics(); reset role; reset request.jwt.claim.sub;
set session_replication_role = replica;
insert into public.orders (id, client_id, status, estimate_min, created_at) values ('o201a', :K, 'angenommen', 80, now()), ('o201b', :K, 'storniert', 50, now()), ('o201c', :K, 'angenommen', 40, now() - interval '40 days');
set session_replication_role = origin;
set role authenticated; set request.jwt.claim.sub = :A; update m201 set n = public.razom_roadmap_metrics(); 
select pg_temp.t('Monat: ein Auftrag mehr, 80 € mehr, ohne Storno und Vormonat', (n ->> 'orders')::int - (v ->> 'orders')::int = 1 and (n ->> 'revenue')::numeric - (v ->> 'revenue')::numeric = 80) from m201;
select pg_temp.t('offene Beträge wie in „Zahlungen“', (n ->> 'open_eur')::numeric = (select coalesce(sum((x ->> 'remaining')::numeric + (x ->> 'fees')::numeric), 0) from jsonb_array_elements(public.razom_ws_overview() -> 'tasks') x where not (x ->> 'cancelled')::boolean and (x ->> 'remaining')::numeric > 0)) from m201;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('geprüfte Dolmetscher ohne gesperrte', (n ->> 'translators')::int = (select count(*) from public.profiles where role = 'translator' and is_verified and not coalesce(suspended, false) and erased_at is null)) from m201;
