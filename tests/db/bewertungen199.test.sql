-- Teil 199: Bewertungen (Antwort, Meldung, Text in Prüfung), interne Kundenbewertung, Nutzen-Index
-- zeit195.test.sql spielt Teil 195 erneut ein (alte Auskunft), deshalb hier noch einmal Teil 199:
\ir ../../supabase/migrations/20270101100199_teil199_bewertungen_nutzen.sql
create or replace function pg_temp.t(n text, ok boolean) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FAIL 199 %', n; end if; raise notice 'ok   199 %', n; end $$;
create or replace function pg_temp.denied(n text, q text) returns void language plpgsql as $$ begin execute q; raise exception 'FAIL 199 %', n; exception when insufficient_privilege then raise notice 'ok   199 %', n; end $$;
\set K '''19900000-0000-0000-0000-000000000001'''
\set T '''19900000-0000-0000-0000-000000000002'''
\set V '''19900000-0000-0000-0000-000000000003'''
\set N '''00000000-0000-0000-0000-0000000000ad'''
insert into auth.users (id, email) values (:K, 'k199@x.de'), (:T, 't199@x.de'), (:V, 'v199@x.de');
insert into public.profiles (id, email, full_name, role, is_verified) values (:K, 'k199@x.de', 'Kunde Stern', 'client', false), (:T, 't199@x.de', 'Dolm Stern', 'translator', true), (:V, 'v199@x.de', 'Dolm Zwei', 'translator', true);
alter table public.orders disable trigger user;
insert into public.orders (id, client_id, client_name, status, translator_id, service_type, language, order_date, event_time, event_address, completed_at, platform_fee, gross_amount, net_payout)
  select 'b199-' || i, :K, 'Kunde Stern', 'abgeschlossen', case when i = 5 then :V::uuid else :T::uuid end, 'oral_onsite', 'Ukrainisch', to_char(now() - interval '3 days', 'YYYY-MM-DD'), '10:00', 'Musterweg 1, 71638 Ludwigsburg', now() - interval '3 days' + case when i = 4 then interval '2 days' else interval '0' end, 25, 100, 75 from generate_series(1, 5) i;
insert into public.orders (id, client_id, client_name, status, translator_id, service_type, language, order_date, event_time) values ('b199-neu', :K, 'K', 'angenommen', :T, 'oral_onsite', 'Ukrainisch', to_char(now() + interval '9 days', 'YYYY-MM-DD'), '10:00');
insert into public.orders (id, client_id, client_name, status, service_type, language, order_date, event_time, direct_request, preferred_translator_id) values ('b199-offen', :K, 'K', 'offen', 'oral_onsite', 'Ukrainisch', to_char(now() + interval '9 days', 'YYYY-MM-DD'), '10:00', true, :T);
alter table public.orders enable trigger user;

-- 1. Bewertungen
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Prüfung erkennt Telefon, Adresse, Diagnose', public.razom_review_issues('Rufen Sie 0176 12345678') @> '{contact}' and public.razom_review_issues('Termin in der Solitudestraße 5') @> '{address}' and public.razom_review_issues('встреча на ул. Садовая') @> '{address}' and public.razom_review_issues('Помог с диагнозом диабет') @> '{health}');
select pg_temp.t('Normaler Text bleibt frei', public.razom_review_issues('Всё отлично, пришёл вовремя, 10 из 10. Termin am 05.01.2027 um 10:00, danke!') = '{}' and public.razom_review_issues('Schlecht: 20 Minuten zu spät und unfreundlich') = '{}');
select pg_temp.denied('Nicht abgeschlossener Auftrag', $q$insert into public.reviews (order_id, translator_id, rating) values ('b199-neu', '19900000-0000-0000-0000-000000000002', 5)$q$);
insert into public.reviews (order_id, translator_id, rating, comment) values ('b199-1', :T, 2, 'Zu spät gekommen'), ('b199-2', :T, 5, 'Помог при диагнозе диабет, тел. 0176 12345678');
select pg_temp.t('Kunde sieht: Text in Prüfung', (select count(*) = 1 from jsonb_array_elements(public.razom_my_reviews()) x where x ->> 'order_id' = 'b199-2' and (x ->> 'pending')::boolean and x ->> 'comment' like '%диабет%'));
select pg_temp.denied('Status nicht selbst setzen', $q$insert into public.reviews (order_id, translator_id, rating, status) values ('b199-3', '19900000-0000-0000-0000-000000000002', 5, 'published')$q$);
select pg_temp.denied('Antwort nicht selbst setzen', $q$update public.reviews set reply_text = 'x'$q$);
select pg_temp.t('Kunde antwortet nicht und meldet die eigene Bewertung nicht', public.razom_review_reply(id, 'x') ->> 'reason' = 'access' and public.razom_review_flag(id, 'spam') ->> 'reason' = 'access') from public.reviews where translator_id = :T and rating = 2;
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('Gast: Sterne sofort, geprüfter Text nicht', (select count(*) = 2 and bool_and(comment not like '%диабет%') from public.reviews where translator_id = :T));
select pg_temp.denied('Gast liest zurückgehaltenen Text nicht', 'select comment_pending from public.reviews');
select pg_temp.denied('Gast liest Verfasser nicht', 'select author_id from public.reviews');
select pg_temp.denied('Gast meldet nicht ohne Anmeldung', $q$select public.razom_review_flag('19900000-0000-0000-0000-000000000001', 'spam')$q$);
set role authenticated; set request.jwt.claim.sub = :V;
select pg_temp.t('Fremder Dolmetscher antwortet nicht', public.razom_review_reply(id, 'x') ->> 'reason' = 'access') from public.reviews where translator_id = :T and rating = 2;
set request.jwt.claim.sub = :T;
select pg_temp.t('Antwort mit Diagnose abgelehnt', public.razom_review_reply(id, 'Sie hatten Depression') -> 'issues' = '["health"]') from public.reviews where translator_id = :T and rating = 2;
select pg_temp.t('Antwort gespeichert', (public.razom_review_reply(id, 'Es tut mir leid, Stau.') ->> 'ok')::boolean) from public.reviews where translator_id = :T and rating = 2;
select pg_temp.t('Meldung angenommen, zweite nicht', (public.razom_review_flag(id, 'insult', 'stimmt nicht') ->> 'ok')::boolean and public.razom_review_flag(id, 'insult') ->> 'reason' = 'exists') from public.reviews where translator_id = :T and rating = 2;
select pg_temp.t('Dolmetscher sieht keine Meldungen und keine Prüfliste, entscheidet nicht', (select count(*) = 0 from public.review_flags) and public.razom_review_queue() = '[]' and public.razom_review_decide(gen_random_uuid(), 'hide', 'spam') ->> 'reason' = 'admin');
set role anon; reset request.jwt.claim.sub;
select pg_temp.t('Gemeldet bleibt sichtbar, Antwort öffentlich', (select comment = 'Zu spät gekommen' and reply_text like 'Es tut%' and replied_at is not null from public.reviews where translator_id = :T and rating = 2));
set role authenticated; set request.jwt.claim.sub = :N;
select pg_temp.t('Admin sieht beide Fälle', (select count(*) = 2 from jsonb_array_elements(public.razom_review_queue()) x where x ->> 'order_id' in ('b199-1', 'b199-2')));
select pg_temp.t('Ausblenden nur mit Grund aus der Liste', public.razom_review_decide((x ->> 'id')::uuid, 'hide', 'schlecht für uns') ->> 'reason' = 'reason' and (public.razom_review_decide((x ->> 'id')::uuid, 'keep') ->> 'ok')::boolean) from jsonb_array_elements(public.razom_review_queue()) x where x ->> 'order_id' = 'b199-1';
select pg_temp.t('Text freigeben oder verwerfen', (public.razom_review_decide((x ->> 'id')::uuid, 'drop') ->> 'ok')::boolean) from jsonb_array_elements(public.razom_review_queue()) x where x ->> 'order_id' = 'b199-2';
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Danach veröffentlicht, Felder nach Plan', (select bool_and(status = 'published' and author_id = :K and target_id = :T and author_role = 'client' and is_verified_order and comment_pending is null) from public.reviews where order_id like 'b199-%'));

-- 2. Kundenbewertung
update public.platform_settings set client_ratings_on = false;
set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Ausgeschaltet: nichts wird gespeichert', public.razom_client_rate('b199-1', 5, 5, 5) ->> 'reason' = 'off');
set request.jwt.claim.sub = :N; update public.platform_settings set client_ratings_on = true; set request.jwt.claim.sub = :T;
select pg_temp.t('Fremder und offener Auftrag abgelehnt', public.razom_client_rate('b199-5', 5, 5, 5) ->> 'reason' = 'access' and public.razom_client_rate('b199-neu', 5, 5, 5) ->> 'reason' = 'state');
select pg_temp.t('Ungültige Sterne, Diagnose in der Notiz abgelehnt', public.razom_client_rate('b199-1', 6, 5, 5) ->> 'reason' = 'input' and public.razom_client_rate('b199-1', 5, null, 5) ->> 'reason' = 'input' and public.razom_client_rate('b199-1', 5, 5, 5, 'hat Demenz') ->> 'reason' = 'issues');
select pg_temp.t('Gespeichert und in 14 Tagen änderbar', (public.razom_client_rate('b199-1', 1, 1, 1) ->> 'ok')::boolean and (public.razom_client_rate('b199-1', 2, 3, 3, 'kam 20 Minuten später') ->> 'ok')::boolean and (public.razom_client_rate('b199-2', 2, 2, 2) ->> 'ok')::boolean and (public.razom_client_rate('b199-3', 3, 3, 3) ->> 'ok')::boolean);
select pg_temp.t('Eine Person allein: kein Hinweis', public.razom_client_signals(array['b199-offen', 'b199-neu']) = '{}');
set request.jwt.claim.sub = :V; select pg_temp.t('Zweite Person bewertet', (public.razom_client_rate('b199-5', 3, 3, 3) ->> 'ok')::boolean);
select pg_temp.t('Kein Hinweis zu einer Anfrage, die jemand anderem gilt', public.razom_client_signals(array['b199-offen']) = '{}');
select pg_temp.t('Kein direktes Lesen', (select count(*) = 0 from public.client_ratings) and jsonb_array_length(public.razom_my_client_ratings()) = 1);
set request.jwt.claim.sub = :T;
select pg_temp.t('Hinweis neutral, ohne Zahl', public.razom_client_signals(array['b199-offen', 'b199-neu', 'b199-5']) = '{"b199-offen": "clarify", "b199-neu": "clarify"}');
select pg_temp.t('Dolmetscher sieht die Übersicht nicht', public.razom_client_ratings_admin(:K) ->> 'reason' = 'admin' and public.razom_client_rating_delete('b199-5') ->> 'reason' = 'admin');
set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde: in der App nichts, in der Auskunft ohne Verfasser', (select count(*) = 0 from public.client_ratings) and public.razom_client_signals(array['b199-offen']) = '{}' and (select jsonb_array_length(x) = 4 and not (x -> 0) ? 'author_id' from (select public.razom_my_data_export() #> '{data,client_ratings}' x) q));
set request.jwt.claim.sub = :N;
select pg_temp.t('Admin sieht Schnitt und Notiz, kann löschen', (r ->> 'n')::int = 4 and r -> 'items' @> '[{"note": "kam 20 Minuten später"}]' and (public.razom_client_rating_delete('b199-5') ->> 'ok')::boolean) from public.razom_client_ratings_admin(:K) r;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Niemand gesperrt oder eingeschränkt', (select not coalesce(suspended, false) and not is_temporarily_restricted from public.profiles where id = :K));

-- 3. Nutzen-Index
insert into public.translator_drops (translator_id, order_id, hours_before) values (:T, 'x1', 48), (:T, 'x2', 3), (:T, 'x3', null);
set role authenticated; set request.jwt.claim.sub = :T;
-- 4 Aufträge = 4; 100 € = 10; weniger als 3 Bewertungen = 10; 3 von 4 pünktlich = 8 (7,5) + 10 - 2 - 4 = 12
select pg_temp.t('Punkte nachrechenbar', r -> 'points' = '{"orders": 4, "commission": 10, "rating": 10, "discipline": 12}' and (r ->> 'score')::int = 36 and (r ->> 'returns')::int = 2 and (r ->> 'orders')::int = 4) from public.razom_my_value() r;
select pg_temp.t('Tabelle nur für den Admin', public.razom_value_table() ->> 'reason' = 'admin');
select pg_temp.denied('Fremden Index nicht abfragen', $q$select public.razom_value_eval('19900000-0000-0000-0000-000000000003')$q$);
set request.jwt.claim.sub = :K; select pg_temp.t('Kunde hat keinen Index', public.razom_my_value() ->> 'reason' = 'access');
set request.jwt.claim.sub = :N; select pg_temp.t('Admin: Tabelle mit Provision und Aufträgen', (select count(*) = 1 from jsonb_array_elements(public.razom_value_table() -> 'items') x where x ->> 'id' = :T and (x ->> 'commission')::numeric = 100));
select pg_temp.t('Aufbewahrung läuft', (public.razom_retention_run() ->> 'ok')::boolean);
reset role; reset request.jwt.claim.sub;
set role anon; select pg_temp.denied('Gast ohne Index', 'select public.razom_my_value()'); select pg_temp.denied('Gast ohne Hinweise', 'select public.razom_client_signals(array[''x''])'); reset role;

-- 4. Löschung
update public.profiles set erased_at = now() where id = :T; 
select pg_temp.t('Dolmetscher gelöscht: Notiz und Bezug weg', (select bool_and(author_id is null and note = '') from public.client_ratings where target_id = :K));
update public.profiles set erased_at = now() where id = :K;
select pg_temp.t('Kunde gelöscht: interne Bewertungen weg', not exists (select 1 from public.client_ratings where target_id = :K));
update public.platform_settings set client_ratings_on = false;
