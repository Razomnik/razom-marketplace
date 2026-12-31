-- RAZOM · Teil 198: Rückgabe mit Grund, Punkte, dringender Ersatz, Auswahl des Kunden, Liste für den Admin
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
\ir ../../supabase/migrations/20270101100198_teil198_rueckgabe_ersatz.sql
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   198 %', label; else raise exception 'FAIL 198 %', label; end if; end $$;
create function pg_temp.o(p text) returns public.orders language sql security definer as $$ select x from public.orders x where x.id::text = p $$;
create function pg_temp.r(p text) returns public.order_reassignments language sql security definer as $$ select x from public.order_reassignments x where x.order_id = p order by returned_at desc limit 1 $$;
create function pg_temp.n(p text, e text, u uuid default null) returns integer language sql security definer as $$ select count(*)::int from public.order_notices where order_id = p and event = e and (u is null or user_id = u) $$;
create function pg_temp.pts(u uuid) returns integer language sql security definer as $$ select (public.razom_priority_calc(u) -> 'points' ->> 'reliability')::int $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set K '\'00000000-0000-0000-0000-000000198001\''
\set A '\'00000000-0000-0000-0000-0000001980a1\''
\set B '\'00000000-0000-0000-0000-0000001980b1\''
\set C '\'00000000-0000-0000-0000-0000001980c1\''
\set N '\'00000000-0000-0000-0000-0000000000ad\''
insert into auth.users (id, email) values (:K, 'k198@x.de'), (:A, 'a198@x.de'), (:B, 'b198@x.de'), (:C, 'c198@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, tax_number, has_tax_number, tax_verified, city, languages) values
  (:K, 'k198@x.de', 'Kira Kundin', 'client', true, false, null, false, false, 'Ludwigsburg', null),
  (:A, 'a198@x.de', 'Anna Ausfall', 'translator', true, true, '71/198/00001', true, true, 'Ludwigsburg', '["Tigrinisch"]'),
  (:B, 'b198@x.de', 'Bea Nah', 'translator', true, true, '71/198/00002', true, true, 'Ludwigsburg', '["Tigrinisch"]'),
  (:C, 'c198@x.de', 'Cem Fern', 'translator', true, true, '71/198/00003', true, true, 'Hamburg', '["Tigrinisch"]');
update public.platform_settings set marketplace_enabled = true, marketplace_public = true, priority_waves = false, rescue_notify = false;
create function pg_temp.mk(p text, h numeric, k uuid, t uuid) returns void language plpgsql security definer as $$
declare ts timestamp := now() at time zone 'Europe/Berlin' + make_interval(mins => (h * 60)::int);
begin
  perform set_config('razom.trusted', '1', true);
  insert into public.orders (id, client_id, client_name, contact_phone, status, language, order_date, event_time, service_type, event_address, translator_id, accepted_at, dispatched_to_ids)
  values (p, k, 'Kira Kundin', '+4917019800001', 'angenommen', 'Tigrinisch', to_char(ts, 'YYYY-MM-DD'), to_char(ts, 'HH24:MI'), 'oral_onsite', 'Hauptstr. 5, 71638 Ludwigsburg', t, now(), jsonb_build_array(t));
  perform set_config('razom.trusted', '', true);
end $$;
select pg_temp.mk('z1', 72, :K, :A); select pg_temp.mk('z2', 12, :K, :A); select pg_temp.mk('z3', 3, :K, :A); select pg_temp.mk('z4', 72, :K, :A); select pg_temp.mk('z5', 72, :K, :A); select pg_temp.mk('z6', 72, :K, :A); select pg_temp.mk('z7', 72, null, :A); select pg_temp.mk('z8', 72, :K, :A);
insert into public.offers (id, order_id, translator_id, status) values (gen_random_uuid()::text, 'z1', :A, 'angenommen');
insert into public.messages (id, order_id, sender_id, sender_role, content) values ('m198-1', 'z1', :K, 'client', 'Bitte am Eingang warten');

-- ---------- Rückgabe ----------
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Vorher: Auftrag und Chat lesbar', (select count(*) = 1 from public.orders where id = 'z1') and (select count(*) = 1 from public.messages where order_id = 'z1'));
select pg_temp.t('Ohne gültigen Grund keine Rückgabe', public.razom_order_giveback('z1', 'keine Lust') ->> 'reason' = 'input' and public.razom_order_giveback('z1', null) ->> 'reason' = 'input');
do $$ begin update public.orders set status = 'offen', translator_id = null where id = 'z1'; raise exception 'FAIL 198 Umweg am Verlauf vorbei'; exception when others then if sqlerrm !~ 'RAZOM_RETURN' then raise; end if; raise notice 'ok   198 Kein Umweg am Verlauf vorbei'; end $$;
set request.jwt.claim.sub = :B;
select pg_temp.t('Fremden Termin nicht', public.razom_order_giveback('z1', 'illness') ->> 'reason' = 'state');
set request.jwt.claim.sub = :A;
create temp table p0 as select pg_temp.pts(:A) v;
select pg_temp.t('Zurück in die Börse, 72 Stunden vorher', (select x @> '{"ok":true,"held":false,"client":true,"refund":false}' and (x ->> 'hours')::numeric between 71 and 73 from public.razom_order_giveback('z1', 'illness', '  Notiz  ') x));
select pg_temp.t('… Dolmetscher und Termin getrennt', (pg_temp.o('z1')).translator_id is null and (pg_temp.o('z1')).status = 'offen');
select pg_temp.t('… Adresse, Telefon, Chat sofort zu (auch über Verteiler und altes Angebot)', (select count(*) = 0 from public.orders where id = 'z1') and (select count(*) = 0 from public.messages where order_id = 'z1') and not public.razom_order_party('z1') and public.razom_order_intake('z1') is null);
select pg_temp.t('… taucht bei ihr nicht in der Börse auf', not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'z1') and public.razom_market_take('z1') ->> 'reason' is not null);
select pg_temp.t('… kein Punktabzug ab 24 Stunden', pg_temp.pts(:A) = (select v from p0));
select pg_temp.t('Verlauf nur für den Admin lesbar', (select count(*) = 0 from public.order_reassignments) and (pg_temp.r('z1')).reason = 'illness' and (pg_temp.r('z1')).comment = 'Notiz' and not (pg_temp.r('z1')).needs_check);
select pg_temp.t('Nachricht: nur die passende Dolmetscherin vor Ort', pg_temp.n('z1', 'replace_call', :B) = 1 and pg_temp.n('z1', 'replace_call') = 1);
select pg_temp.t('… Kundin gefragt, Admin nicht geweckt', pg_temp.n('z1', 'returned', :K) = 1 and pg_temp.n('z1', 'replace_admin') = 0 and (pg_temp.r('z1')).task_at is null);
select pg_temp.t('Grund steht in keiner Nachricht', not exists (select 1 from pg_temp.r('z1') r where r.reason is null) and (select count(*) = 0 from public.razom_my_replacements() x where x::text ~ 'illness'));
select pg_temp.t('12 Stunden vorher: kleiner Abzug, Aufgabe', (public.razom_order_giveback('z2', 'transport') ->> 'ok')::boolean and not (pg_temp.r('z2')).needs_check and (pg_temp.r('z2')).task_at is not null and pg_temp.n('z2', 'replace_admin') = 1);
create temp table p1 as select pg_temp.pts(:A) v;
select pg_temp.t('3 Stunden vorher: Prüfung durch den Admin', (public.razom_order_giveback('z3', 'emergency') ->> 'ok')::boolean and (pg_temp.r('z3')).needs_check);
create temp table p2 as select pg_temp.pts(:A) v;
select pg_temp.t('… unter 6 Stunden zählt mehr als 6–24', (select p0.v > p1.v and (p1.v - p2.v) >= (p0.v - p1.v) from p0, p1, p2));
reset role; select pg_temp.t('Niemand wird gesperrt oder eingeschränkt', (select not coalesce(suspended, false) and not is_temporarily_restricted from public.profiles where id = :A));
set role authenticated;
select pg_temp.t('Kunde ohne Konto: RAZOM übernimmt', public.razom_order_giveback('z7', 'other') @> '{"ok":true,"client":false}' and pg_temp.n('z7', 'replace_admin') = 1);
select pg_temp.t('Alte App-Fassung geht weiter', (public.razom_order_return('z4') ->> 'ok')::boolean and (pg_temp.r('z4')).reason = 'other');
select public.razom_order_giveback('z5', 'schedule_conflict'); select public.razom_order_giveback('z6', 'other');

-- ---------- Börse ----------
set request.jwt.claim.sub = :B;
select pg_temp.t('Börse: Kennzeichen, weiter nur der Ort', (select x ->> 'replacement' = 'true' and x ->> 'event_address' !~ 'Hauptstr' and not x ? 'client_name' from public.razom_market_orders() x where x ->> 'id' = 'z1'));
select pg_temp.t('Ersatz übernimmt', (public.razom_market_take('z1') ->> 'ok')::boolean and (pg_temp.r('z1')).outcome = 'replaced' and (pg_temp.r('z1')).replaced_by = :B and pg_temp.n('z1', 'replaced', :K) = 1);

-- ---------- Kundin ----------
select pg_temp.t('Fremde wählen nichts', public.razom_replace_choose('z4', 'cancel') ->> 'reason' = 'state');
set request.jwt.claim.sub = :K;
select pg_temp.t('Offene Fälle ohne Grund und ohne Namen', (select jsonb_array_length(j) = 5 and j::text !~ 'reason|other|Anna' from public.razom_my_replacements() j));
select pg_temp.t('Warten', (public.razom_replace_choose('z4', 'wait') ->> 'ok')::boolean and (pg_temp.r('z4')).choice = 'wait' and (pg_temp.o('z4')).status = 'offen');
select pg_temp.t('Telefon: ohne Adresse, Preis neu', (public.razom_replace_choose('z4', 'phone') ->> 'ok')::boolean and (pg_temp.o('z4')).service_type = 'oral_phone' and (pg_temp.o('z4')).event_address = 'Remote / Telefon' and (pg_temp.o('z4')).agreed_price is null);
select pg_temp.t('… jetzt passt auch, wer weiter weg wohnt', pg_temp.n('z4', 'replace_call', :C) = 1 and pg_temp.n('z4', 'replace_call', :A) = 0);
select pg_temp.t('Verschieben: ungültige Zeit', public.razom_replace_choose('z5', 'reschedule', '2020-01-01', '10:00') ->> 'reason' = 'invalid' and public.razom_replace_choose('z5', 'reschedule', '2027-02-31', '10:00') ->> 'reason' = 'invalid' and public.razom_replace_choose('z5', 'reschedule', to_char(now(), 'YYYY-MM-DD'), '25:00') ->> 'reason' = 'invalid');
select pg_temp.t('Verschieben: neue Zeit, neue Runde', (public.razom_replace_choose('z5', 'reschedule', (current_date + 20)::text, '09:30') ->> 'ok')::boolean and (pg_temp.o('z5')).order_date::text = (current_date + 20)::text and pg_temp.n('z5', 'replace_call', :B) = 2 and pg_temp.n('z5', 'replace_call', :A) = 1);
reset role;
insert into public.clients (id, profile_id, full_name) values ('00000000-0000-0000-0000-0000001980ff', :K, 'Kira Kundin') on conflict do nothing;
insert into public.client_coupons (id, client_id, title, amount_eur, spent_eur, is_used, used_order_id, expires_at) select '00000000-0000-0000-0000-0000001980cc', id, 'Test', 10, 10, true, 'z6', current_date - 1 from public.clients where profile_id = :K limit 1;
select set_config('razom.trusted', '1', false); update public.orders set coupon_id = '00000000-0000-0000-0000-0000001980cc', coupon_title = 'Test', coupon_eur = 10 where id = 'z6'; select set_config('razom.trusted', '', false);
set role authenticated;
select pg_temp.t('Kostenlos stornieren', (public.razom_replace_choose('z6', 'cancel') ->> 'ok')::boolean and (pg_temp.o('z6')).status = 'storniert' and (pg_temp.r('z6')).outcome = 'cancelled');
reset role; select pg_temp.t('… Gutschein wieder da, auch wenn er inzwischen ablief', (select not is_used and spent_eur = 0 and expires_at > current_date from public.client_coupons where id = '00000000-0000-0000-0000-0000001980cc'));

-- ---------- Online voll bezahlt ----------
select set_config('razom.trusted', '1', false);
update public.orders set payment_status = 'escrow_held', stripe_payment_intent_id = 'pi_198', agreed_price = 80 where id = 'z8'; select set_config('razom.trusted', '', false);
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Bezahlter Auftrag: volle Erstattung vorgemerkt', public.razom_order_giveback('z8', 'other') @> '{"ok":true,"refund":true}' and (pg_temp.r('z8')).refund_state = 'due' and (pg_temp.r('z8')).refund_eur = 80 and (pg_temp.o('z8')).payment_status is null and pg_temp.n('z8', 'replace_admin') = 1);
select pg_temp.t('Liste und Knöpfe nur für den Admin', public.razom_replace_list() ->> 'reason' = 'admin' and public.razom_replace_admin((pg_temp.r('z8')).id, 'refund') ->> 'reason' = 'admin');
set request.jwt.claim.sub = :N;
create temp table l198 as select public.razom_replace_list() j;
select pg_temp.t('Admin sieht Grund, Stand und Aufgabe', (select x ->> 'reason' = 'emergency' and (x ->> 'check')::boolean and (x ->> 'task')::boolean and x ->> 'state' = 'search' and x ->> 'who' = 'Anna Ausfall' from l198, jsonb_array_elements(j -> 'items') x where x ->> 'order_id' = 'z3'));
select pg_temp.t('Erstattung löst erst der Admin aus, einmal', (public.razom_replace_admin((pg_temp.r('z8')).id, 'refund') ->> 'ok')::boolean and public.razom_replace_admin((pg_temp.r('z8')).id, 'refund') ->> 'reason' = 'state');
select pg_temp.t('Abzug gestrichen', (public.razom_replace_admin((pg_temp.r('z3')).id, 'excuse') ->> 'ok')::boolean and pg_temp.pts(:A) = (select v from p1) and (pg_temp.r('z3')).excused);
reset role; select pg_temp.t('… über den vorhandenen Weg von Teil 149', (select count(*) = 1 and min(amount) = 80 from public.order_prepayments where order_id = 'z8' and status = 'refund_due' and stripe_payment_intent_id = 'pi_198'));

-- ---------- Solo ----------
update public.platform_settings set marketplace_enabled = false;
select pg_temp.mk('z9', 72, :K, :A);
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Solo: RAZOM sucht, sofort Aufgabe', public.razom_order_giveback('z9', 'illness') @> '{"ok":true,"held":true}' and (pg_temp.r('z9')).task_at is not null and pg_temp.n('z9', 'replace_call') = 0 and pg_temp.n('z9', 'replace_admin') = 1);
set request.jwt.claim.sub = :B;
select pg_temp.t('… Kolleginnen sehen nichts', not public.razom_wave_ok('z9', :B) and not exists (select 1 from public.razom_market_orders() x where x ->> 'id' = 'z9') and coalesce((public.razom_market_take('z9') ->> 'ok')::boolean, false) = false);
set request.jwt.claim.sub = :N;
select pg_temp.t('… Admin weist zu', (public.admin_order_set('z9', 'assign', :B) ->> 'ok')::boolean and (pg_temp.r('z9')).outcome = 'replaced');
reset role; reset request.jwt.claim.sub;
update public.platform_settings set marketplace_enabled = true, marketplace_public = true;
select pg_temp.mk('w1', 72, :K, :A); update public.orders set web_request = true, web_consent_version = '2026-12-30-solo' where id = 'w1';
set role authenticated; set request.jwt.claim.sub = :A;
select pg_temp.t('Ohne Einwilligung in die Weitergabe auch im Marktplatz nur RAZOM', public.razom_order_giveback('w1', 'other') @> '{"held":true}');

-- ---------- Frist, Auskunft, Löschung ----------
reset role; reset request.jwt.claim.sub;
update public.order_reassignments set term_at = now() + interval '20 hours', task_at = null where order_id = 'z5'; select public.razom_replace_sweep();
select pg_temp.t('Noch 24 Stunden und niemand da: Aufgabe', (pg_temp.r('z5')).task_at is not null);
update public.order_reassignments set term_at = now() - interval '1 minute' where order_id = 'z5'; select public.razom_replace_sweep();
select pg_temp.t('Termin vorbei: geschlossen', (pg_temp.r('z5')).outcome = 'expired');
select pg_temp.t('Schalter rescue_notify unberührt', not (select bool_or(rescue_notify) from public.platform_settings) and (select count(*) = 0 from public.order_notices where event = 'rescue_ask' and order_id like 'z%'));
set role authenticated; set request.jwt.claim.sub = :K;
create temp table x198 as select public.razom_my_data_export() j;
select pg_temp.t('Auskunft der Kundin ohne Grund und Dolmetscher', (select jsonb_array_length(j -> 'data' -> 'order_replacements') >= 5 and not (j -> 'data' -> 'order_replacements' -> 0) ?| array['reason', 'comment', 'translator_id'] from x198));
reset role; reset request.jwt.claim.sub;
update public.profiles set erased_at = now() where id = :A;
select pg_temp.t('Löschung: Grund und Notiz weg', not exists (select 1 from public.order_reassignments where translator_id = :A) and (pg_temp.r('z1')).reason = 'other' and (pg_temp.r('z1')).comment = '');
