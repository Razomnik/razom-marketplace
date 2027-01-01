-- RAZOM · Teil 217: Kontolöschung mit Bestätigung (pseudonym, Kopie nur für den Admin), keine Reste beim Dolmetscher. Erfundene Daten.
\set ON_ERROR_STOP on
reset role; reset request.jwt.claim.sub;
begin;
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   217 %', label; else raise exception 'FAIL 217 %', label; end if; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
\set T '''00000000-0000-0000-0000-000000217101'''
\set K '''00000000-0000-0000-0000-000000217102'''
select public.razom_account_code(:T) as ct, public.razom_account_code(:K) as ck \gset
insert into auth.users (id, email) values (:T, 'dt217@x.de'), (:K, 'dk217@x.de');
insert into public.profiles (id, email, full_name, role, gdpr_consent, is_verified, city, tax_number, has_tax_number, tax_verified)
  values (:T, 'dt217@x.de', 'Darina Pryklad', 'translator', true, true, 'Stuttgart', '71/216/00001', true, true), (:K, 'dk217@x.de', 'Kunde Muster', 'client', true, false, 'Ulm', '', false, false);
update public.profiles set phone = '+4915100000', address = 'Weg 1', iban = 'DE89370400440532013000', avatar_base64 = 'x', bundesland = 'BW', bio_de = 'Text', languages = '["Ukrainisch"]', specializations = '["med"]',
  hourly_rate = 40, sworn_review_note = 'Notiz', restriction_reason = 'Grund', service_cities = 'Esslingen' where id = :T;
insert into public.orders (id, client_id, translator_id, status, agreed_price) values ('o217', :K, :T, 'abgeschlossen', 50);
insert into public.translator_glossary (translator_id, term) values (:T, 'Wort');
insert into public.translator_clients (translator_id) values (:T);
insert into public.messages (order_id, sender_id, content) values ('o217', :T, 'Hallo');
insert into public.translator_documents (translator_id, kind, title, storage_path, mime, size_bytes) values (:T, 'diploma', 'Diplom', '217/x.pdf', 'application/pdf', 9);

set role authenticated; set request.jwt.claim.sub = :T;
select pg_temp.t('Falsches Wort: nichts gelöscht, keine Bestätigung', public.razom_account_delete('ja') ->> 'reason' = 'confirm');
create temp table res as select public.razom_account_delete('LÖSCHEN') as j;
select pg_temp.t('Löschung liefert die Bestätigung', (j ->> 'ok')::boolean and j -> 'receipt' ->> 'account_code' ~ '^K-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$' and j -> 'receipt' ->> 'role' = 'translator' and j -> 'receipt' ->> 'source' = 'self') from res;
select pg_temp.t('Gelöscht: Profil, Bank, Arbeit, ein Nachweis', j -> 'receipt' -> 'deleted' @> '[{"k": "profile"}, {"k": "settings"}, {"k": "bank"}, {"k": "work"}, {"k": "docs", "n": 1}, {"k": "messages", "n": 1}]') from res;
select pg_temp.t('Aufbewahrt: ein Auftrag und das Protokoll', j -> 'receipt' -> 'kept' @> '[{"k": "orders", "n": 1}, {"k": "log"}]') from res;
select pg_temp.t('Kein Name, keine E-Mail, keine Konto-ID', (j -> 'receipt')::text !~* 'darina|pryklad|dt217|000000217101') from res;
select pg_temp.t('Archiv für die Person selbst unsichtbar', (select count(*) from public.erasure_receipts) = 0);
do $$ begin perform files_due from public.erasure_receipts; raise exception 'FAIL 217 Dateiliste'; exception when insufficient_privilege then raise notice 'ok   217 Dateiliste liest nur der Server'; end $$;
do $$ begin insert into public.erasure_receipts (account_code, role, source, deleted, kept) values ('x', 'client', 'self', '[]', '[]'); raise exception 'FAIL 217 schreiben'; exception when insufficient_privilege then raise notice 'ok   217 Archiv nicht beschreibbar'; end $$;
do $$ begin perform public.razom_erase_with_receipt(auth.uid(), 'self'); raise exception 'FAIL 217 direkt'; exception when insufficient_privilege then raise notice 'ok   217 Innere Funktion nicht aufrufbar'; end $$;
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Keine Reste im Profil', full_name = 'Gelöscht' and erased_at is not null and not (to_jsonb(p)::text ~* 'pryklad|dt217|4915100000|Weg 1|DE893|Esslingen|Notiz|Grund|Ukrainisch|"med"') and hourly_rate is null and bundesland is null) from public.profiles p where id = :T;
select pg_temp.t('Glossar, Kundenkartei und Nachweise leer', not exists (select 1 from public.translator_glossary where translator_id = :T) and not exists (select 1 from public.translator_clients where translator_id = :T) and not exists (select 1 from public.translator_documents where translator_id = :T));
select pg_temp.t('Auftrag und Betrag bleiben', (select agreed_price from public.orders where id = 'o217') = 50);
update public.erasure_receipts set files_due = '["x/1.pdf"]' where account_code = public.razom_account_code(:T); select public.razom_erased_files();
-- zweite Löschung: keine zweite Bestätigung
select public.razom_erase_with_receipt(:T, 'admin'); select pg_temp.t('Je Löschung eine Bestätigung', (select count(*) from public.erasure_receipts where account_code = public.razom_account_code(:T)) = 1);
set role authenticated; set request.jwt.claim.sub = :K;
select pg_temp.t('Kunde: eigene Bestätigung mit Aufträgen', public.razom_account_delete('DELETE') -> 'receipt' -> 'deleted' @> '[{"k": "profile"}, {"k": "requests", "n": 1}]');
reset role; set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ad'; set role authenticated;
select pg_temp.t('Admin liest beide', (select count(*) from public.erasure_receipts where account_code in (:'ct', :'ck')) = 2);
reset role; reset request.jwt.claim.sub;
rollback;
