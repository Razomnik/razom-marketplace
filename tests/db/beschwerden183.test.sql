-- RAZOM · Teil 183: Beschwerden, Nachweise, vorübergehende Einschränkung. Läuft nach den übrigen Tests.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
\ir ../../supabase/migrations/20270101100188_teil183_beschwerden.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   183 %', label; else raise exception 'FAIL 183 %', label; end if; end $$;
create function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return ''; exception when others then return sqlerrm; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
create function pg_temp.p(p uuid) returns public.profiles language sql security definer as $$ select x from public.profiles x where x.id = p $$;
create function pg_temp.d() returns uuid language sql security definer as $$ select id from public.disputes where order_id = 'k183-1' $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000183001\''
\set T '\'00000000-0000-0000-0000-000000183002\''
\set X '\'00000000-0000-0000-0000-000000183003\''
\set N '\'00000000-0000-0000-0000-000000183009\''
set session_replication_role = replica;
insert into auth.users (id, email) values (:K, 'k183@x.de'), (:T, 't183@x.de'), (:X, 'x183@x.de'), (:N, 'n183@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, is_visible_in_catalog, city, phone, tax_number, has_tax_number, tax_verified) values
  (:K, 'k183@x.de', 'Karla Kundin', 'client', true, false, false, 'Ludwigsburg', '+4915100000183', null, false, false), (:T, 't183@x.de', 'Toni Wahl', 'translator', true, true, true, 'Stuttgart', '+4915100000184', '71/183/00001', true, true),
  (:X, 'x183@x.de', 'Xenia Fremd', 'client', true, false, false, 'Stuttgart', null, null, false, false), (:N, 'n183@x.de', 'Admin', 'admin', true, true, false, null, null, null, false, false);
insert into public.orders (id, client_id, translator_id, status, client_name, language, description, event_address, service_type, order_date, event_time) values
  ('k183-1', :K, :T, 'angenommen', 'Karla Kundin', 'Russisch', 'x', '71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '3 days', 'YYYY-MM-DD'), '10:00'),
  ('k183-2', :K, null, 'offen', 'Karla Kundin', 'Russisch', 'x', '71638 Ludwigsburg', 'oral_onsite', to_char(now() + interval '4 days', 'YYYY-MM-DD'), '10:00');
update public.orders set preferred_translator_id = :T, direct_request = true where id = 'k183-2';
set session_replication_role = origin;

update public.platform_settings set disputes_on = false;   -- Teil 188 schaltet den Bereich ein; hier zuerst der ausgeschaltete Zustand
select pg_temp.t('Start: ausgeschaltet', (select not bool_or(disputes_on) from public.platform_settings));
set role anon;
select pg_temp.t('Gast: kein Zugriff', pg_temp.err('select * from public.disputes') like '%permission denied%' and pg_temp.err('select public.razom_my_disputes()') like '%permission denied%');
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('ausgeschaltet: keine neuen Fälle', public.razom_dispute_open('k183-1', null, 'late', 'Kam 30 Minuten zu spät') ->> 'reason' = 'off');
reset role; reset request.jwt.claim.sub; update public.platform_settings set disputes_on = true; set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('zu kurz oder falsche Art', public.razom_dispute_open('k183-1', null, 'late', 'zu spät') ->> 'reason' = 'input' and public.razom_dispute_open('k183-1', null, 'x', 'Kam 30 Minuten zu spät') ->> 'reason' = 'input');
select pg_temp.t('ohne Dolmetscher kein Fall', public.razom_dispute_open('k183-2', null, 'late', 'Kam 30 Minuten zu spät') ->> 'reason' = 'nobody');
select pg_temp.t('Kunde meldet: Aktenzeichen', (select (r ->> 'ok')::boolean and r ->> 'case_code' ~ '^F-\d{4}-[A-Z2-9]{6}$' from public.razom_dispute_open('k183-1', null, 'late', 'Kam 30 Minuten zu spät') r));
select pg_temp.t('zweiter Fall zum selben Auftrag: Hinweis auf den ersten', (select r ->> 'reason' = 'exists' and r ->> 'case_code' like 'F-%' from public.razom_dispute_open('k183-1', null, 'quality', 'Noch einmal dasselbe') r));
select pg_temp.t('Auftrag: offen, ohne Text der Beschwerde', (pg_temp.o('k183-1')).dispute_status = 'open' and (pg_temp.o('k183-1')).dispute_note like 'F-%' and (pg_temp.o('k183-1')).status = 'angenommen');
select pg_temp.t('niemand wird automatisch eingeschränkt', not (pg_temp.p(:T)).is_temporarily_restricted and not (pg_temp.p(:T)).suspended);
select pg_temp.t('Tabellen nicht lesbar', (select count(*) = 0 from public.disputes) and (select count(*) = 0 from public.dispute_entries) and pg_temp.err('update public.disputes set status = ''closed''') like '%permission denied%');
insert into storage.objects (bucket_id, name) select 'dispute-files', auth.uid() || '/' || pg_temp.d() || '/beleg.png';
select pg_temp.t('Nachweis hinzufügen', (public.razom_dispute_add(pg_temp.d(), 'Foto', auth.uid() || '/' || pg_temp.d() || '/beleg.png', 'beleg.png') ->> 'ok')::boolean);
select pg_temp.t('fremder Pfad abgelehnt', public.razom_dispute_add(pg_temp.d(), 'x', '00000000-0000-0000-0000-000000183002/' || pg_temp.d() || '/a.png', 'a') ->> 'reason' = 'input');

set request.jwt.claim.sub = :T;
select pg_temp.t('Gegenseite: Art und Auftrag, aber weder Text noch Nachweise', (select jsonb_array_length(j) = 1 and j -> 0 ->> 'category' = 'late' and j -> 0 -> 'description' = 'null' and j -> 0 -> 'entries' = '[]' and not (j -> 0 ->> 'mine')::boolean and j::text !~ 'Minuten|beleg' from public.razom_my_disputes() j));
select pg_temp.t('Speicher der anderen Seite nicht lesbar', (select count(*) = 0 from storage.objects where bucket_id = 'dispute-files'));
select pg_temp.t('Gegenseite nimmt Stellung', (public.razom_dispute_add(pg_temp.d(), 'Stau auf der B27') ->> 'ok')::boolean);
select pg_temp.t('Dolmetscher meldet Kunden ohne gemeinsamen Auftrag: nein', public.razom_dispute_open(null, :X, 'conduct', 'Hat mich beleidigt') ->> 'reason' = 'access');
select pg_temp.t('Dolmetscher meldet Kunden mit gemeinsamem Auftrag', (public.razom_dispute_open(null, :K, 'conduct', 'Hat mich beleidigt') ->> 'ok')::boolean);
select pg_temp.t('Admin-Funktionen gesperrt', public.razom_dispute_list() ->> 'reason' = 'admin' and public.razom_dispute_get(pg_temp.d()) ->> 'reason' = 'admin' and public.razom_dispute_decide(pg_temp.d(), 'lift') ->> 'reason' = 'admin');
set request.jwt.claim.sub = :X;
select pg_temp.t('Dritte sehen nichts und schreiben nichts', public.razom_my_disputes() = '[]' and public.razom_dispute_add(pg_temp.d(), 'x') ->> 'reason' = 'access' and pg_temp.err('insert into storage.objects (bucket_id, name) select ''dispute-files'', auth.uid() || ''/'' || pg_temp.d() || ''/a.png''') like '%row-level security%');
select pg_temp.t('Kunde meldet Dolmetscher aus dem Profil', (public.razom_dispute_open(null, :T, 'data', 'Angaben im Profil stimmen nicht') ->> 'ok')::boolean);

set request.jwt.claim.sub = :N;
select pg_temp.t('Liste und Akte mit Vorgeschichte beider Seiten', (select (l ->> 'open')::int = 3 and jsonb_array_length(l -> 'items') = 3 from public.razom_dispute_list() l)
  and (select g -> 'people' -> 'against' ->> 'name' = 'Toni Wahl' and (g -> 'case' -> 'snapshot' -> 'against' ->> 'orders')::int = 1 and (g -> 'case' -> 'snapshot' -> 'opened_by' ->> 'orders')::int = 2 and jsonb_array_length(g -> 'entries') = 2 and jsonb_array_length(g -> 'earlier') = 2 from public.razom_dispute_get(pg_temp.d()) g));
select pg_temp.t('Maßnahme nur mit Begründung', public.razom_dispute_decide(pg_temp.d(), 'restrict') ->> 'reason' = 'note');
select pg_temp.t('Nachweise anfordern', (public.razom_dispute_decide(pg_temp.d(), 'evidence', 'Bitte schicken Sie ein Foto.') ->> 'ok')::boolean);
select pg_temp.t('vorübergehend einschränken', (public.razom_dispute_decide(pg_temp.d(), 'restrict', 'Klärung läuft') ->> 'ok')::boolean and (pg_temp.p(:T)).is_temporarily_restricted and (pg_temp.p(:T)).restriction_until > current_date + 12 and not (pg_temp.p(:T)).suspended);
set request.jwt.claim.sub = :T;
select pg_temp.t('sieht Frage und Entscheidung mit Grund', (select j::text ~ 'ein Foto' and j::text ~ 'Klärung läuft' from public.razom_my_disputes() j));
select pg_temp.t('kann sich nicht selbst freischalten', pg_temp.err('update public.profiles set is_temporarily_restricted = false, restriction_reason = null where id = auth.uid()') = '' and (pg_temp.p(:T)).is_temporarily_restricted);
select pg_temp.t('keine neue Übernahme', public.razom_request_accept('k183-2') ->> 'reason' = 'restricted' and not public.razom_wave_ok('k183-2', :T));
select pg_temp.t('laufender Auftrag bleibt lesbar und änderbar', (select count(*) = 1 from public.orders where id = 'k183-1') and pg_temp.err('update public.orders set status = ''abgeschlossen'' where id = ''k183-1''') = '');
set request.jwt.claim.sub = :X;
select pg_temp.t('nicht im Katalog', (select count(*) = 0 from public.razom_client_catalog() x where x ->> 'id' = :T));
set request.jwt.claim.sub = :N;
select pg_temp.t('Kunden einschränken', (public.razom_dispute_decide(pg_temp.d(), 'restrict', 'Klärung läuft', :K) ->> 'ok')::boolean);
set request.jwt.claim.sub = :K;
select pg_temp.t('keine neue Anfrage', pg_temp.err('insert into public.orders (id, client_id, status, client_name, language) values (''k183-3'', auth.uid(), ''offen'', ''K'', ''Russisch'')') like '%RAZOM_RESTRICTED%');
reset role; reset request.jwt.claim.sub; update public.profiles set restriction_until = current_date - 1 where id = :K; set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('nach Ablauf wieder möglich', pg_temp.err('insert into public.orders (id, client_id, status, client_name, language) values (''k183-3'', auth.uid(), ''offen'', ''K'', ''Russisch'')') = '');
set request.jwt.claim.sub = :N;
select pg_temp.t('Einschränkung aufheben', (public.razom_dispute_decide(pg_temp.d(), 'lift') ->> 'ok')::boolean and not (pg_temp.p(:T)).is_temporarily_restricted and (pg_temp.p(:T)).restriction_reason is null);
select pg_temp.t('Verwarnung zählt', (public.razom_dispute_decide(pg_temp.d(), 'warn', 'Bitte pünktlich sein') ->> 'ok')::boolean);
select pg_temp.t('… steht in der Vorgeschichte', (public.razom_dispute_get(pg_temp.d()) -> 'people' -> 'against' -> 'now' ->> 'warnings')::int = 1);
select pg_temp.t('Sperre nur von Hand', (public.razom_dispute_decide(pg_temp.d(), 'block', 'Wiederholt und belegt') ->> 'ok')::boolean and (pg_temp.p(:T)).suspended);
select pg_temp.t('Fall schließen: Auftrag wieder frei', (public.razom_dispute_decide(pg_temp.d(), 'close', 'Geklärt') ->> 'ok')::boolean and (pg_temp.o('k183-1')).dispute_status = 'resolved' and public.razom_dispute_decide(pg_temp.d(), 'warn', 'Bitte pünktlich') ->> 'reason' = 'closed');
set request.jwt.claim.sub = :K;
select pg_temp.t('geschlossener Fall: nichts mehr hinzufügen', public.razom_dispute_add(pg_temp.d(), 'x') ->> 'reason' = 'closed' and (select j::text ~ 'Geklärt' and j::text !~ 'pünktlich sein|Stau' from public.razom_my_disputes() j));
select pg_temp.t('steht im Datenexport', (select jsonb_array_length(public.razom_my_data_export() -> 'data' -> 'disputes') = 2));
reset role; reset request.jwt.claim.sub;
update public.profiles set erased_at = now() where id = :K;
select pg_temp.t('gelöschtes Konto: Texte weg, Entscheidung bleibt', (select description = '' and decision = 'block' from public.disputes where order_id = 'k183-1') and (select not bool_or(body = 'Foto' or file_name is not null) from public.dispute_entries where dispute_id = pg_temp.d()));
select pg_temp.t('Dateien des gelöschten Kontos stehen auf der Löschliste', (select count(*) = 1 from public.razom_dispute_orphans() x where x like :K || '/%'));
update public.platform_settings set disputes_on = false;
