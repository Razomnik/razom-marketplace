-- RAZOM · Teil 149: Anzahlung, Rückgabe an die Börse, Wege, Dauer je Ort. Läuft zuletzt in derselben Test-Datenbank.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   149 %', label; else raise exception 'FAIL 149 %', label; end if; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select * from public.orders where id = p $$;
create function pg_temp.code(p text) returns text language sql security definer as $$ select code from public.order_codes where order_id = p $$;
create function pg_temp.q(p text) returns public.order_prepayments language sql security definer as $$ select * from public.order_prepayments where order_id = p order by created_at desc limit 1 $$;
create function pg_temp.note(p text, e text) returns integer language sql security definer as $$ select count(*)::int from public.order_notices where order_id = p and event = e $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000149001\''
\set K2 '\'00000000-0000-0000-0000-000000149002\''
\set D '\'00000000-0000-0000-0000-0000001490d1\''
\set D2 '\'00000000-0000-0000-0000-0000001490d2\''
\set N '\'00000000-0000-0000-0000-0000001490d0\''
\set ADM '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:K, 'k149@x.de'), (:K2, 'k149b@x.de'), (:D, 'd149@x.de'), (:D2, 'd149b@x.de'), (:N, 'n149@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified) values (:K, 'k149@x.de', 'Kira Kundin', 'client', true, false), (:K2, 'k149b@x.de', 'Karl Kunde', 'client', true, false),
  (:D, 'd149@x.de', 'Dina Dolm', 'translator', true, true), (:D2, 'd149b@x.de', 'Dan Dolm', 'translator', true, true), (:N, 'n149@x.de', 'Standard Konto', 'translator', true, true);
update public.profiles set tax_number = '12/345/67891', has_tax_number = true, tax_verified = true where id in (:D, :D2, :N);
alter table public.platform_settings add column if not exists production_mode boolean, add column if not exists pilot_mode boolean;
update public.platform_settings set marketplace_public = true, priority_waves = false, pilot_mode = false, production_mode = true, payment_methods = '{stripe,bar}', default_translator_id = :N, commission_flat_pct = 0;
insert into public.geo_plz values ('71638', 'Ludwigsburg', 48.8975, 9.2080), ('70173', 'Stuttgart', 48.7784, 9.1800), ('71640', 'Ludwigsburg', 48.9100, 9.2200) on conflict (plz) do nothing;
select set_config('t.d', ((now() at time zone 'Europe/Berlin')::date + 9)::text, false);
select set_config('razom.trusted', '1', false);
insert into public.orders (id, client_id, status, client_name, contact_phone, language, service_type, event_address, order_date, event_time, estimate_breakdown, agreed_price)
select 'v' || i, :K::uuid, 'offen', 'Kira Kundin', '+4917014900001', 'Russisch', 'oral_onsite', 'Musterstraße 5, 71638 Ludwigsburg', current_setting('t.d'), '14:00', case when i <> 3 then '{"src":"l67","total":80}'::jsonb end, null from generate_series(1, 12) i;
select set_config('razom.trusted', '', false);
update public.orders set order_date = to_char(now() at time zone 'Europe/Berlin' + interval '30 minutes', 'YYYY-MM-DD'), event_time = to_char(now() at time zone 'Europe/Berlin' + interval '30 minutes', 'HH24:MI') where id = 'v9';

-- Einstellung
set role authenticated; set request.jwt.claim.sub = :D;
select pg_temp.t('ohne Schalter: sofort angenommen', public.razom_market_take('v8') ->> 'ok' = 'true' and (pg_temp.o('v8')).status = 'angenommen' and (pg_temp.o('v8')).translator_id = :D);
select pg_temp.t('unsinnige Werte abgewiesen', public.razom_prepay_set('{"on":true,"kind":"percent","value":5}') ->> 'reason' = 'invalid' and public.razom_prepay_set('{"on":true,"kind":"fixed","value":2000}') ->> 'reason' = 'invalid');
select pg_temp.t('Schalter an, aber ohne Stripe-Konto nicht bereit', public.razom_prepay_set('{"on":true,"kind":"percent","value":25}') @> '{"ok":true,"ready":false}');
select pg_temp.t('ohne Online-Zahlung bleibt der Auftrag offen', public.razom_market_take('v1') ->> 'reason' = 'prepay_off' and (pg_temp.o('v1')).status = 'offen');
reset role; alter table public.profiles add column if not exists stripe_account_id text; alter table public.profiles add column if not exists stripe_onboarding_complete boolean;
update public.profiles set stripe_account_id = 'acct_1', stripe_onboarding_complete = true where id = :D;
set role authenticated;
select pg_temp.t('ohne festen Preis keine Anzahlung', public.razom_market_take('v3') ->> 'reason' = 'prepay_price');
select pg_temp.t('weniger als eine Stunde vorher keine Anzahlung', public.razom_market_take('v9') ->> 'reason' = 'prepay_soon');
select pg_temp.t('Annehmen: 25 % von 80 €, Frist 24 Stunden', (select r ->> 'state' = 'awaiting_prepayment' and (r ->> 'amount')::numeric = 20 and (r ->> 'until')::timestamptz between now() + interval '23 hours' and now() + interval '25 hours' from public.razom_market_take('v1') r));
select pg_temp.t('Auftrag wartet, noch niemand zugeordnet', (pg_temp.o('v1')).status = 'awaiting_prepayment' and (pg_temp.o('v1')).translator_id is null and pg_temp.note('v1', 'prepay_ask') = 1);
select pg_temp.t('Dolmetscherin sieht Name und Telefon noch nicht', not exists (select 1 from public.orders where id = 'v1')
  and (select not (x ? 'client_name') and not (x ? 'contact_phone') and x ->> 'status' = 'awaiting_prepayment' from public.razom_market_orders() x where x ->> 'id' = 'v1'));
select pg_temp.t('Stripe-Kennungen nicht lesbar', not has_column_privilege('authenticated', 'public.order_prepayments', 'stripe_payment_intent_id', 'select'));
set request.jwt.claim.sub = :D2;
select pg_temp.t('andere sehen den wartenden Auftrag nicht', not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'v1') and public.razom_market_take('v1') ->> 'reason' = 'state' and not exists (select 1 from public.order_prepayments));

-- Kunde
set request.jwt.claim.sub = :K;
update public.orders set status = 'angenommen', translator_id = :D, prepaid_eur = 80, prepay_amount = 0 where id = 'v1';
select pg_temp.t('Kundin kann die Anzahlung nicht überspringen', (pg_temp.o('v1')).status = 'awaiting_prepayment' and (pg_temp.o('v1')).translator_id is null and (pg_temp.o('v1')).prepaid_eur = 0 and (pg_temp.o('v1')).prepay_amount = 20);
update public.orders set status = 'offen' where id = 'v1';
select pg_temp.t('… und nicht am Server vorbei öffnen', (pg_temp.o('v1')).status = 'awaiting_prepayment');
set request.jwt.claim.sub = :K2;
select pg_temp.t('Fremde lehnen nichts ab', public.razom_prepay_decline('v1') ->> 'reason' = 'state' and public.razom_prepay_decline('v1', :K) ->> 'reason' = 'state');
set request.jwt.claim.sub = :K;
select pg_temp.t('Ablehnen: zurück in die Börse', (public.razom_prepay_decline('v1') ->> 'ok')::boolean and (pg_temp.o('v1')).status = 'offen' and (pg_temp.o('v1')).prepay_translator_id is null and (pg_temp.q('v1')).status = 'declined' and pg_temp.note('v1', 'prepay_no') = 1);
set request.jwt.claim.sub = :D2;
select pg_temp.t('andere Dolmetscher sehen ihn wieder', exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'v1'));
set request.jwt.claim.sub = :D;
select pg_temp.t('… die abgelehnte nicht', not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'v1'));

-- Zahlung (nur service_role)
select public.razom_market_take('v2');
do $$ begin perform public.razom_prepay_paid(gen_random_uuid(), 's', 'p', 1); raise exception 'FAIL 149 Zahlung für alle aufrufbar'; exception when insufficient_privilege then raise notice 'ok   149 Zahlung meldet nur der Server'; end $$;
reset role; reset request.jwt.claim.sub; set role service_role;
select pg_temp.t('falscher Betrag wird nicht verbucht', public.razom_prepay_paid((pg_temp.q('v2')).id, 'cs', 'pi_2', 1999) ->> 'reason' = 'amount' and (pg_temp.o('v2')).status = 'awaiting_prepayment');
select pg_temp.t('bezahlt: Auftrag angenommen', public.razom_prepay_paid((pg_temp.q('v2')).id, 'cs', 'pi_2', 2000) ->> 'state' = 'paid' and (pg_temp.o('v2')).status = 'angenommen' and (pg_temp.o('v2')).translator_id = :D and (pg_temp.o('v2')).prepaid_eur = 20 and pg_temp.code('v2') ~ '^\d{4}$');
select pg_temp.t('Wiederholung des Webhooks ändert nichts', public.razom_prepay_paid((pg_temp.q('v2')).id, 'cs', 'pi_2', 2000) ->> 'state' = 'done' and public.razom_prepay_paid((pg_temp.q('v2')).id, 'cs', 'pi_X', 2000) ->> 'state' = 'double');
reset role;
select pg_temp.t('Zahlung steht am Auftrag, nicht im Kundenguthaben', (select count(*) = 1 and sum(amount) = 20 and min(method) = 'Kartenzahlung' from public.order_payments where order_id = 'v2' and deleted_at is null) and (select balance_eur = 0 from public.profiles where id = :K)
  and not exists (select 1 from public.client_balance_log l join public.clients c on c.id = l.client_id where c.profile_id = :K));
set role authenticated; set request.jwt.claim.sub = :D;
select public.razom_ws_save('v2', '{"items":[{"title":"Termin","qty":1,"unit_price":80}]}');
select pg_temp.t('Rest 60 €', (select remaining_sum = 60 and payment_status = 'partial' from public.order_accounts where order_id = 'v2'));

-- Rückgabe
select pg_temp.t('Rückgabe mit Erstattung', public.razom_order_return('v2') @> '{"ok":true,"refund":true}' and (pg_temp.o('v2')).status = 'offen' and (pg_temp.o('v2')).translator_id is null and (pg_temp.o('v2')).prepaid_eur = 0 and (pg_temp.q('v2')).status = 'refund_due' and pg_temp.note('v2', 'returned') = 1);
select pg_temp.t('kurzfristige Rückgaben zählen für die Priorität', exists (select 1 from public.translator_drops where order_id = 'v2'));
select pg_temp.t('nicht zweimal', public.razom_order_return('v2') ->> 'reason' = 'state');
set request.jwt.claim.sub = :D2;
select pg_temp.t('nächster übernimmt', (public.razom_market_take('v2') ->> 'ok')::boolean and (pg_temp.o('v2')).status = 'angenommen');
select public.razom_ws_save('v2', '{"items":[{"title":"Termin","qty":1,"unit_price":80}]}');
select pg_temp.t('… und kann abrechnen, ohne die erstattete Anzahlung', (select owner_id = :D2 and paid_sum = 0 and remaining_sum = 80 from public.order_accounts where order_id = 'v2') and (public.razom_ws_order('v2') ->> 'write')::boolean);
select pg_temp.t('fremden Termin nicht zurückgeben', public.razom_order_return('v8') ->> 'reason' = 'state');
select public.razom_ws_pay_add('v2', 30, 'Barzahlung', public.invoice_berlin_today());
select pg_temp.t('kassiertes Geld: keine Rückgabe', public.razom_order_return('v2') ->> 'reason' = 'paid');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Erstattung: Fehler bleibt offen, dann erledigt', (select true from (select public.razom_prepay_refunded(id, null, 'x') from public.order_prepayments where order_id = 'v2') z) and (pg_temp.q('v2')).status = 'refund_due' and (pg_temp.q('v2')).refund_tries = 1);
select public.razom_prepay_refunded((pg_temp.q('v2')).id, 're_1');
select pg_temp.t('Kundin erfährt von der Erstattung', (pg_temp.q('v2')).status = 'refunded' and pg_temp.note('v2', 'prepay_refund') = 1);
update public.orders set checkin_status = 'on_the_way' where id = 'v8';
set role authenticated; set request.jwt.claim.sub = :D;
select pg_temp.t('begonnener Termin bleibt', public.razom_order_return('v8') ->> 'reason' = 'started');

-- Frist, späte Zahlung, Rückzug, Annahme ohne Anzahlung
select public.razom_market_take('v4'); select public.razom_market_take('v5'); select public.razom_market_take('v6'); select public.razom_market_take('v7');
select pg_temp.t('doch ohne Anzahlung', (public.razom_prepay_withdraw('v5', 'accept') ->> 'ok')::boolean and (pg_temp.o('v5')).status = 'angenommen' and (pg_temp.o('v5')).translator_id = :D);
select pg_temp.t('doch nicht übernehmen', (public.razom_prepay_withdraw('v6', 'return') ->> 'ok')::boolean and (pg_temp.o('v6')).status = 'offen');
select pg_temp.t('direkt ohne Anzahlung annehmen', (public.razom_take_plain('v10') ->> 'ok')::boolean and (pg_temp.o('v10')).status = 'angenommen');
reset role; reset request.jwt.claim.sub;
update public.order_prepayments set expires_at = now() - interval '1 minute' where order_id = 'v4' and status = 'requested';
select pg_temp.t('Frist vorbei: zurück in die Börse, beide erfahren es', public.razom_prepay_expire() = 1 and (pg_temp.o('v4')).status = 'offen' and (pg_temp.q('v4')).status = 'expired' and pg_temp.note('v4', 'prepay_late') = 1 and pg_temp.note('v4', 'prepay_no') = 1);
select pg_temp.t('Geld nach der Frist wird erstattet', public.razom_prepay_paid((pg_temp.q('v4')).id, 'cs', 'pi_4', 2000) ->> 'state' = 'refund' and (pg_temp.q('v4')).status = 'refund_due' and (pg_temp.o('v4')).status = 'offen');
select pg_temp.t('offene Zahlungsseite verlängert die Frist', public.razom_prepay_checkout((pg_temp.q('v7')).id, 'cs_7', '{}') >= now() + interval '39 minutes');
select public.razom_prepay_paid((pg_temp.q('v7')).id, 'cs_7', 'pi_7', 2000);
set role authenticated; set request.jwt.claim.sub = :K;
update public.orders set status = 'storniert' where id = 'v7';
select pg_temp.t('Kundin sagt rechtzeitig ab: volle Erstattung', (pg_temp.o('v7')).status = 'storniert' and (pg_temp.o('v7')).prepaid_eur = 0 and (pg_temp.q('v7')).status = 'refund_due');
reset role; reset request.jwt.claim.sub;

-- Persönliche Anfrage und Standard-Konto (Admin)
insert into public.orders (id, client_id, status, client_name, language, service_type, event_address, order_date, event_time, estimate_breakdown, preferred_translator_id, direct_request) values
  ('v20', :K, 'offen', 'Kira Kundin', 'Russisch', 'oral_onsite', 'Musterstr. 5, 71638 Ludwigsburg', current_setting('t.d'), '16:00', '{"src":"l67","total":40}', :D, true),
  ('v21', :K, 'offen', 'Kira Kundin', 'Russisch', 'oral_onsite', 'Musterstr. 5, 71638 Ludwigsburg', current_setting('t.d'), '17:00', '{"src":"l67","total":40}', null, false);
set role authenticated; set request.jwt.claim.sub = :D;
select pg_temp.t('persönliche Anfrage wartet ebenso', public.razom_request_accept('v20') ->> 'state' = 'awaiting_prepayment');
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin: Einstellung gilt auch für das Standard-Konto, bereit ohne eigenes Stripe-Konto', public.razom_prepay_set('{"on":true,"kind":"fixed","value":15}') @> '{"ok":true,"ready":true}');
select pg_temp.t('… auch am Standard-Konto gespeichert', (select requires_prepayment and prepay_value = 15 from public.profiles where id = :N));
select pg_temp.t('„Беру сам“ wartet auf 15 €', public.crm_take_order('v21') @> '{"state":"awaiting_prepayment"}' and (pg_temp.q('v21')).amount = 15);
reset role; reset request.jwt.claim.sub;
select public.razom_prepay_paid((pg_temp.q('v21')).id, 'cs', 'pi_21', 1500);
select pg_temp.t('Zahlung gehört dem Inhaber', (select owner_id = public.razom_owner_uid() from public.order_payments where order_id = 'v21') and (pg_temp.o('v21')).translator_id = :N and (pg_temp.o('v21')).payment_status is distinct from 'escrow_held');
update public.orders set order_date = to_char(now() at time zone 'Europe/Berlin' + interval '5 hours', 'YYYY-MM-DD'), event_time = to_char(now() at time zone 'Europe/Berlin' + interval '5 hours', 'HH24:MI') where id = 'v21';
set role authenticated; set request.jwt.claim.sub = :K;
update public.orders set status = 'storniert' where id = 'v21';
select pg_temp.t('späte Absage: RAZOM entscheidet', (pg_temp.q('v21')).status = 'review' and public.razom_prepay_review('v21', true) ->> 'reason' = 'admin');
set request.jwt.claim.sub = :ADM;
select pg_temp.t('Admin erstattet', (public.razom_prepay_review('v21', true) ->> 'ok')::boolean and (pg_temp.q('v21')).status = 'refund_due' and (pg_temp.o('v21')).prepaid_eur = 0);
select public.razom_prepay_set('{"on":false,"kind":"fixed","value":15}');

-- Startadresse und Wege
set request.jwt.claim.sub = :D;
select pg_temp.t('Adresse ohne Postleitzahl abgewiesen', public.razom_home_set('Irgendwo 5') ->> 'reason' = 'plz');
select pg_temp.t('Startadresse gespeichert', (public.razom_home_set('Königstraße 1, 70173 Stuttgart') ->> 'known')::boolean);
select pg_temp.t('… und für mich lesbar', (select count(*) = 1 from public.translator_start));
set request.jwt.claim.sub = :ADM;
select pg_temp.t('auch der Admin liest sie nicht', (select count(*) = 0 from public.translator_start));
reset role;
delete from public.orders where id in ('v5', 'v8', 'v10');   -- Tag von D frei
set role authenticated; set request.jwt.claim.sub = :D;
select pg_temp.t('erster Termin: Weg von zu Hause', (select h -> 'way' ->> 'from' = 'home' and (h -> 'way' ->> 'km')::int between 15 and 20 and (h -> 'way' ->> 'min')::int between 20 and 30 from (select public.razom_order_hints(array['v11']) -> 'v11' h) z));
select public.razom_prepay_set('{"on":false,"kind":"percent","value":30}');
reset role; update public.orders set event_time = '09:00', event_address = 'Bahnhofstr. 2, 71640 Ludwigsburg' where id = 'v12'; set role authenticated;
select public.razom_market_take('v12');
select pg_temp.t('danach: Weg vom vorigen Termin', (select h -> 'way' ->> 'from' = 'prev' and (h -> 'way' ->> 'km')::int between 2 and 4 from (select public.razom_order_hints(array['v11']) -> 'v11' h) z));
set request.jwt.claim.sub = :K;
select pg_temp.t('Kunden bekommen keine Hinweise', public.razom_order_hints(array['v11']) = '{}');
set request.jwt.claim.sub = :D2;
select pg_temp.t('fremde Aufträge ergeben nichts', public.razom_order_hints(array['v12']) = '{}');
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Beispiele: 8 km ≈ 15 Min., 12 km ≈ 20 Min.', (select array_agg((round((5 + 1.25 * k) / 5) * 5)::int order by k) = '{15,20}' from unnest(array[8, 12]) k));

-- Dauer je Ort
select pg_temp.t('gleicher Ort trotz Schreibweise', public.razom_place_key('Musterstraße 5, 71638 Ludwigsburg') = public.razom_place_key('Klinik am Park, Musterstr. 5, 2. OG, 71638  LUDWIGSBURG, Deutschland')
  and public.razom_place_key('Musterstraße 5, 71638 Ludwigsburg') <> public.razom_place_key('Musterstraße 7, 71638 Ludwigsburg') and public.razom_place_key('71638 Ludwigsburg') is null and public.razom_place_key('Remote (Telefon)') is null and public.razom_place_key('Weg 5a, 71638 L') <> public.razom_place_key('Weg 5, 71638 L'));
insert into public.orders (id, client_id, translator_id, status, service_type, event_address) values
  ('w1', :K, :D2, 'abgeschlossen', 'oral_onsite', 'Amtsweg 3, 70173 Stuttgart'), ('w2', :K, :D2, 'abgeschlossen', 'oral_onsite', 'Amtsweg 3, 70173 Stuttgart'), ('w3', :K2, :D2, 'abgeschlossen', 'oral_onsite', 'Amtsweg 3, 70173 Stuttgart'),
  ('w4', :K, null, 'offen', 'oral_onsite', 'Amtsweg 3, 70173 Stuttgart');
set role authenticated; set request.jwt.claim.sub = :D;
select pg_temp.t('fremde Dauer nicht eintragbar', public.razom_visit_minutes('w1', 60) ->> 'reason' = 'state');
set request.jwt.claim.sub = :D2;
select public.razom_visit_minutes('w1', 60);
select pg_temp.t('ein Besuch: kein Hinweis', not coalesce(public.razom_order_hints(array['w4']) -> 'w4' ? 'place', false));
select public.razom_visit_minutes('w2', 80);
select pg_temp.t('eigene zwei Termine: nur für mich', public.razom_order_hints(array['w4']) -> 'w4' -> 'place' = '{"n":2,"avg":70}');
set request.jwt.claim.sub = :D;
select pg_temp.t('… für andere noch nicht', not coalesce(public.razom_order_hints(array['w4']) -> 'w4' ? 'place', false));
set request.jwt.claim.sub = :D2; select public.razom_visit_minutes('w3', 85); set request.jwt.claim.sub = :D;
select pg_temp.t('3 Termine von 2 Kunden: Durchschnitt 75', public.razom_order_hints(array['w4']) -> 'w4' -> 'place' = '{"n":3,"avg":75}');
do $$ begin perform 1 from public.place_stats; raise exception 'FAIL 149 Orte lesbar'; exception when insufficient_privilege then raise notice 'ok   149 Tabelle der Orte ist gesperrt'; end $$;
reset role; reset request.jwt.claim.sub;
delete from public.orders where id in ('w1', 'w2', 'w3');
select pg_temp.t('gelöschte Aufträge zählen nicht mehr', not exists (select 1 from public.place_stats));
