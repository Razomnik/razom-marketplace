-- Teil 189: Betriebsart „Solo / Marktplatz“
\set ON_ERROR_STOP on
create or replace function pg_temp.t(n text, ok boolean) returns void language plpgsql as $$ begin if ok is true then raise notice 'ok   189 %', n; else raise exception 'FAIL 189 %', n; end if; end $$;
create temp table s189 as select marketplace_enabled, marketplace_public from public.platform_settings limit 1;
create function pg_temp.m() returns text language sql as $$ select concat_ws(',', marketplace_enabled, client_catalog, marketplace_public) from public.platform_settings limit 1 $$;
select pg_temp.t('Spalte ist Pflicht und startet mit Solo', (select column_default = 'false' and is_nullable = 'NO' from information_schema.columns where table_name = 'platform_settings' and column_name = 'marketplace_enabled'));
update public.platform_settings set marketplace_enabled = true, marketplace_public = false; update public.platform_settings set marketplace_enabled = false;
select pg_temp.t('Solo: alles aus', pg_temp.m() = 'f,f,f');
update public.platform_settings set marketplace_enabled = true;
select pg_temp.t('Marktplatz: Katalog an, Börse bleibt zu', pg_temp.m() = 't,t,f');
update public.platform_settings set quick_rate_min = quick_rate_min;
select pg_temp.t('Andere Einstellungen ändern den Modus nicht', pg_temp.m() = 't,t,f');
update public.platform_settings set client_catalog = false;
select pg_temp.t('Alte App-Fassung schaltet den Katalog aus = Solo', pg_temp.m() = 'f,f,f');
update public.platform_settings set marketplace_public = true;
select pg_temp.t('Börse öffnen schaltet den Marktplatz mit ein', pg_temp.m() = 't,t,t');
update public.platform_settings set marketplace_enabled = false;
select pg_temp.t('Solo schließt auch die Börse', pg_temp.m() = 'f,f,f');
set role anon;
select pg_temp.t('Besucher lesen den Modus (Text der Einwilligung)', (select marketplace_enabled is false from public.platform_settings limit 1));
do $$ begin update public.platform_settings set marketplace_enabled = true; exception when insufficient_privilege then null; end $$;
reset role;
select pg_temp.t('Besucher ändern ihn nicht', pg_temp.m() = 'f,f,f');
set role authenticated; select set_config('request.jwt.claims', json_build_object('sub', gen_random_uuid(), 'role', 'authenticated')::text, false);
do $$ begin update public.platform_settings set marketplace_enabled = true; exception when insufficient_privilege then null; end $$;
reset role;
select pg_temp.t('Konten ohne Admin-Rolle ändern ihn nicht', pg_temp.m() = 'f,f,f');
update public.platform_settings set marketplace_enabled = (select marketplace_enabled from s189); update public.platform_settings set marketplace_public = (select marketplace_public from s189);
