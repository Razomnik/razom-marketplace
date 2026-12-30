-- RAZOM · Teil 160: Nutzertexte nach festen Regeln prüfen. Läuft in derselben Test-Datenbank.
\set ON_ERROR_STOP on
create function pg_temp.t(label text, cond boolean) returns void language plpgsql as $$
begin if cond is true then raise notice 'ok   160 %', label; else raise exception 'FAIL 160 %', label; end if; end $$;
create function pg_temp.err(label text, want text, q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if position(want in sqlerrm) > 0 then raise notice 'ok   160 % (%)', label, left(sqlerrm, 60); return; end if;
    raise exception 'FAIL 160 %: % statt %', label, sqlerrm, want; end;
  raise exception 'FAIL 160 %: kein Fehler', label;
end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
reset role; reset request.jwt.claim.sub;
update public.platform_settings set leak_flags_on = false;   -- Teil 188 schaltet die Markierung ein; hier die Regeln aus Teil 160

-- Regeln
do $$ declare s text; begin
  foreach s in array array['пиши в личку', 'Напишите мне в личку', 'позвони напрямую', 'Schreib mir privat', 'Schreiben Sie mir bitte per WhatsApp', 'НАПИШИ мне в телеграм', 'Напишіть мені у вайбер',
    'ноль один семь шесть два три четыре пять', 'null eins sieben sechs, zwei drei vier', 'оплатите мимо платформы', 'an RAZOM vorbei zahlen'] loop
    perform pg_temp.t('eindeutig: ' || s, public.razom_text_clean(s) like '%ausgeblendet]%');
  end loop;
  foreach s in array array['есть WhatsApp?', 'мой телефон дам позже', 'можно наличными?', 'PayPal geht auch', 'ohne Rechnung günstiger', 'давайте без комиссии', 'DE89 3704 0044 0532 0130 00', 'быстрый заработок дома'] loop
    perform pg_temp.t('zweifelhaft: ' || s, public.razom_text_clean(s) = s and public.razom_text_hits(s) <> '[]' and public.razom_text_clean(s, true) <> s);
  end loop;
  foreach s in array array['Termin am 01.12.2026 um 09:30 Uhr', 'Solitudestraße 59, 71638 Ludwigsburg', 'BG-Nummer 71402//0012345', 'Мой номер клиента 617D123456', 'Preis 20,00 €, 3 Seiten',
    'позвоните в клинику в 10:00', 'Два раза, три страницы', 'Инструкция и сигнализация', 'Beglaubigte Übersetzung für Barbara', 'Schwarzwald, zahlreiche Termine', 'Встреча мимо платформы вокзала'] loop
    perform pg_temp.t('unberührt: ' || s, public.razom_text_clean(s) = s and (public.razom_text_hits(s) = '[]' or s like 'Встреча%'));
  end loop;
end $$;

-- Spalten, die es im echten Schema gibt, im Test-Gerüst (stub.sql) aber nicht
alter table public.profiles add column if not exists bio_ru text;
alter table public.offers add column if not exists note text;
-- Aufbau: Admin, Dolmetscher, Kunde; ein Auftrag vor und einer nach der Freigabe
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000160001', 't160@x.de'), ('00000000-0000-0000-0000-000000160002', 'k160@x.de'), ('00000000-0000-0000-0000-000000160003', 'a160@x.de');
insert into public.profiles (id, email, full_name, role) values ('00000000-0000-0000-0000-000000160001', 't160@x.de', 'Tina Text', 'translator'), ('00000000-0000-0000-0000-000000160002', 'k160@x.de', 'Karl Kunde', 'client'),
  ('00000000-0000-0000-0000-000000160003', 'a160@x.de', 'Admin', 'client');
update public.profiles set role = 'translator' where id::text like '%160001'; update public.profiles set role = 'admin' where id::text like '%160003';
insert into public.orders (id, client_id, status) values ('o160a', '00000000-0000-0000-0000-000000160002', 'offen'), ('o160b', '00000000-0000-0000-0000-000000160002', 'offen');
select set_config('razom.trusted', '1', false);
update public.orders set status = 'bezahlt', translator_id = '00000000-0000-0000-0000-000000160001' where id = 'o160b';
select set_config('razom.trusted', '', false);
select pg_temp.t('Aufbau: nur o160b freigegeben', public.razom_order_unlocked('o160b') and not public.razom_order_unlocked('o160a'));

insert into public.messages (id, order_id, sender_id, content) values ('m1', 'o160a', '00000000-0000-0000-0000-000000160002', 'Напишите мне в личку'), ('m2', 'o160a', '00000000-0000-0000-0000-000000160002', 'есть WhatsApp? можно наличными?'),
  ('m3', 'o160b', '00000000-0000-0000-0000-000000160002', 'Напишите мне в WhatsApp'), ('m4', 'o160a', '00000000-0000-0000-0000-000000160002', 'Добрый день');
select pg_temp.t('Chat: eindeutig ausgeblendet', (select content = '[Kontakt ausgeblendet]' and contact_masked from public.messages where id = 'm1'));
select pg_temp.t('Chat: zweifelhaft bleibt stehen', (select content = 'есть WhatsApp? можно наличными?' from public.messages where id = 'm2'));
select pg_temp.t('Chat nach Freigabe unberührt', (select content = 'Напишите мне в WhatsApp' from public.messages where id = 'm3'));
select pg_temp.t('nur m2 auf der Liste', (select array_agg(ref_id) = array['m2'] from public.text_reviews));
update public.profiles set bio_ru = 'Работаю с 2015 года, есть Telegram' where id::text like '%160001';
update public.profiles set bio_ru = 'Работаю с 2016 года, есть Telegram' where id::text like '%160001';
select pg_temp.t('Profil: ein offener Eintrag', (select count(*) = 1 from public.text_reviews where source = 'profile'));

insert into public.offers (id, order_id, translator_id, note) values ('of160', 'o160a', '00000000-0000-0000-0000-000000160001', 'Schreib mir privat, PayPal geht auch');
select pg_temp.t('Angebot: beides zugleich', (select note = '[Kontakt ausgeblendet], PayPal geht auch' from public.offers where id = 'of160') and (select count(*) = 1 from public.text_reviews where source = 'offer'));

set role anon;
select pg_temp.err('anon: keine Liste', 'permission denied', 'select public.razom_text_reviews()');
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000160002';
select pg_temp.err('Kunde: keine Liste', 'RAZOM_TEXT:access', 'select public.razom_text_reviews()');
select pg_temp.err('Kunde: keine Entscheidung', 'RAZOM_TEXT:access', $q$select public.razom_text_review_set(gen_random_uuid(), 'ok')$q$);
select pg_temp.t('Kunde sieht keine Einträge', (select count(*) = 0 from public.text_reviews));
select pg_temp.err('Kunde schreibt keine Einträge', 'permission denied', $q$insert into public.text_reviews (source, ref_id) values ('message', 'x')$q$);

set request.jwt.claim.sub = '00000000-0000-0000-0000-000000160003';
select pg_temp.t('Admin sieht Text, Name und Fundstellen', (select x ->> 'author' = 'Karl Kunde' and jsonb_array_length(x -> 'hits') = 2 and x ->> 'text' like 'есть WhatsApp%' from jsonb_array_elements(public.razom_text_reviews()) x where x ->> 'source' = 'message'));
select public.razom_text_review_set((select id from public.text_reviews where ref_id = 'm2'), 'hide');
select pg_temp.t('doppelt entscheiden geht nicht', (public.razom_text_review_set((select id from public.text_reviews where ref_id = 'm2'), 'ok') ->> 'ok') = 'false');
select public.razom_text_review_set((select id from public.text_reviews where source = 'profile'), 'ok');
select pg_temp.t('nur das Angebot offen, zwei erledigt', jsonb_array_length(public.razom_text_reviews()) = 1 and jsonb_array_length(public.razom_text_reviews(true)) = 2);
reset role; reset request.jwt.claim.sub;
select pg_temp.t('Ausgeblendet', (select content = 'есть [Kontakt ausgeblendet]? можно [Text ausgeblendet]?' from public.messages where id = 'm2'));
select pg_temp.t('OK lässt den Text stehen', (select bio_ru like '%Telegram' from public.profiles where id::text like '%160001'));
insert into public.messages (id, order_id, sender_id, content) values ('m5', 'o160a', '00000000-0000-0000-0000-000000160002', 'PayPal?');
update public.messages set content = 'Danke' where id = 'm5';
set role authenticated; set request.jwt.claim.sub = '00000000-0000-0000-0000-000000160003';
select pg_temp.t('geänderter Text verschwindet von der Liste', jsonb_array_length(public.razom_text_reviews()) = 1);
reset role; reset request.jwt.claim.sub;
update public.profiles set erased_at = now() where id::text like '%160002';
select pg_temp.t('Konto gelöscht: Einträge weg', (select count(*) = 0 from public.text_reviews where author_id::text like '%160002'));
