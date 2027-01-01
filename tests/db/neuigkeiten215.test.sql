-- RAZOM · Teil 215: Neuigkeiten in drei Sprachen. Eigene Daten, am Ende zurückgerollt.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   215 %', label; else raise exception 'FAIL 215 %', label; end if; end $$;
create function pg_temp.denied(q text) returns boolean language plpgsql as $$ begin execute q; return false; exception when others then return true; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
select id as a from public.profiles where role = 'admin' limit 1 \gset
select id as d from public.profiles where role = 'translator' limit 1 \gset
begin;
select pg_temp.t('sechs Neuigkeiten, alle in drei Sprachen', count(*) = 6 and bool_and(is_published and public.razom_news_text_ok(title, 160, true) and public.razom_news_text_ok(body, 2000, true))) from public.platform_news;
select pg_temp.t('kein Russisch im ukrainischen, kein Kyrillisch im deutschen Text', not exists (select 1 from public.platform_news where (title ->> 'uk') || (body ->> 'uk') ~* '[ыэъё]' or (title ->> 'de') || (body ->> 'de') ~* '[а-яіїєґ]'));
set role anon;
select pg_temp.t('Gast: kein Zugriff', pg_temp.denied('select * from public.platform_news') and pg_temp.denied('select public.razom_news_list()') and pg_temp.denied('select public.razom_news_save(''{}'')'));
reset role; set role authenticated; set request.jwt.claim.sub = :'d';
select pg_temp.t('Dolmetscher liest, schreibt nicht', jsonb_array_length(public.razom_news_list() -> 'items') = 6 and public.razom_news_save('{"title":{"de":"x"}}') ->> 'reason' = 'admin'
  and public.razom_news_delete('00000000-0000-4000-8000-000000215001') ->> 'reason' = 'admin' and pg_temp.denied('insert into public.platform_news (title, body) values (''{"de":"","uk":"","ru":""}'', ''{"de":"","uk":"","ru":""}'')') and pg_temp.denied('delete from public.platform_news'));
set request.jwt.claim.sub = :'a';
select pg_temp.t('Veröffentlichen nur mit allen drei Sprachen', public.razom_news_save('{"published":true,"title":{"de":"A","uk":"Б","ru":" "},"body":{"de":"A","uk":"Б","ru":"В"}}') ->> 'reason' = 'lang');
select public.razom_news_save('{"date":"2027-01-02","title":{"de":"A"},"body":{"de":"A"}}') ->> 'id' as n \gset
select pg_temp.t('Entwurf gespeichert, nur Admin sieht ihn', public.razom_news_list(true) #>> '{items,0,id}' = :'n' and jsonb_array_length(public.razom_news_list() -> 'items') = 6);
set request.jwt.claim.sub = :'d';
select pg_temp.t('Entwurf für andere unsichtbar', jsonb_array_length(public.razom_news_list(true) -> 'items') = 6 and (select count(*) from public.platform_news) = 6);
set request.jwt.claim.sub = :'a';
select pg_temp.t('Entwurf fertig übersetzt und veröffentlicht', (public.razom_news_save(jsonb_build_object('id', :'n', 'date', '2027-01-02', 'published', true, 'tag', 'dev', 'title', '{"de":"A","uk":"Б","ru":"В"}'::jsonb, 'body', '{"de":"A","uk":"Б","ru":"В"}'::jsonb)) ->> 'ok')::boolean);
select pg_temp.t('… und für alle sichtbar', jsonb_array_length(public.razom_news_list() -> 'items') = 7);
select pg_temp.t('falsches Datum und zu langer Text', public.razom_news_save('{"date":"x"}') ->> 'reason' = 'date' and public.razom_news_save(jsonb_build_object('title', jsonb_build_object('de', repeat('x', 161)))) ->> 'reason' = 'long');
select pg_temp.t('Löschen', (public.razom_news_delete(:'n') ->> 'ok')::boolean);
select pg_temp.t('danach wieder sechs', jsonb_array_length(public.razom_news_list() -> 'items') = 6);
rollback;
reset role; reset request.jwt.claim.sub;
