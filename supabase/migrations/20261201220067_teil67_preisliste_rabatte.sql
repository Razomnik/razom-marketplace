-- RAZOM · Teil 67: Saubere Kunden-App (Concierge), Preisliste in der Datenbank, Rabattregeln mit Mindestbetrag
--   * price_list: Preisliste von Razom Hilfe (Begleitung, Telefon, Termin, Formulare, Beratung, Zuschläge, Extras).
--     Lesbar für alle (Preisangaben sind öffentlich, § 3 PAngV), änderbar nur durch Admins (CRM → Preise).
--     Formular und KI-Assistent der Mini App rechnen damit; neue Positionen einer Gruppe erscheinen automatisch im Formular.
--   * client_tariffs: feste Euro-Rabatte mit Stufen (tiers) statt Prozent: Razom Familie, Freunde, Standart, Immer 20 €.
--   * platform_settings: Willkommens-/Empfehlungsrabatt (−5 € ab 25 €), Mindestbetrag 20 €, Geschäftszeiten,
--     Kontakt in der Dolmetscher-Gruppe (@razom_hilfe).
--   * apply_client_coupon: Gutschein mindert höchstens bis auf den Mindestbetrag (20 €) und nur ab 25 €.
-- Idempotent.

-- ---------- 1. Preisliste ----------
create table if not exists public.price_list (
  key        text primary key check (key ~ '^[a-z0-9_]{2,40}$'),
  grp        text not null default 'sonst' check (grp in ('begleitung', 'telefon', 'termin', 'formular', 'beratung', 'zuschlag', 'extra', 'sonst')),
  name_de    text not null check (char_length(name_de) between 2 and 120),
  name_ru    text not null default '' check (char_length(name_ru) <= 120),
  name_uk    text not null default '' check (char_length(name_uk) <= 120),
  unit       text not null default 'fixed' check (unit in ('hour', 'minute', 'page', 'piece', 'km', 'fixed')),
  price      numeric(8, 2) not null check (price between 0 and 10000),
  min_eur    numeric(8, 2) not null default 0 check (min_eur between 0 and 10000),
  from_price boolean not null default false,                 -- „ab …“ (Preis je nach Aufwand)
  free_qty   numeric(8, 2) not null default 0 check (free_qty between 0 and 10000),   -- z. B. erste 10 km frei
  note_de    text not null default '' check (char_length(note_de) <= 300),
  note_ru    text not null default '' check (char_length(note_ru) <= 300),
  note_uk    text not null default '' check (char_length(note_uk) <= 300),
  sort       integer not null default 0,
  active     boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.price_list enable row level security;
drop policy if exists price_list_read on public.price_list;
create policy price_list_read on public.price_list for select to anon, authenticated using (active or public.razom_is_admin());
drop policy if exists price_list_admin on public.price_list;
create policy price_list_admin on public.price_list for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
grant select on public.price_list to anon;
grant select, insert, update, delete on public.price_list to authenticated;

insert into public.price_list (key, grp, name_de, name_ru, name_uk, unit, price, min_eur, from_price, free_qty, note_de, note_ru, note_uk, sort) values
  ('begleitung',       'begleitung', 'Persönliche Begleitung / Dolmetschen vor Ort', 'Личный перевод (на месте / с термином)', 'Особистий переклад (на місці / з терміном)', 'hour', 30.00, 20.00, false, 0, '', '', '', 10),
  ('alltagshilfe',     'begleitung', 'Alltagshilfe', 'Помощь в быту (Alltagshilfe)', 'Допомога в побуті (Alltagshilfe)', 'hour', 30.00, 0, false, 0, '', '', '', 20),
  ('senioren',         'begleitung', 'Seniorentarif', 'Тариф для пожилых (Seniorentarif)', 'Тариф для літніх (Seniorentarif)', 'hour', 20.00, 0, false, 0, 'nach Bestätigung durch RAZOM', 'после подтверждения RAZOM', 'після підтвердження RAZOM', 30),
  ('fahrt_km',         'zuschlag',   'Fahrtkosten', 'Проезд', 'Проїзд', 'km', 0.30, 0, false, 10, 'ab dem 11. km, die ersten 10 km sind frei', 'с 11-го км, первые 10 км бесплатно', 'з 11-го км, перші 10 км безкоштовно', 40),
  ('telefon',          'telefon',    'Telefonat (Hilfe per Telefon)', 'Телефонный звонок (помощь по телефону)', 'Телефонний дзвінок (допомога телефоном)', 'minute', 0.50, 5.00, false, 0, '', '', '', 50),
  ('termin',           'termin',     'Terminvereinbarung (Arzt / Behörde)', 'Запись на термин (врач / ведомство)', 'Запис на термін (лікар / установа)', 'fixed', 10.00, 0, false, 0, 'für eine erfolgreiche Terminvereinbarung', 'за успешную запись', 'за успішний запис', 60),
  ('formular_einfach', 'formular',   'Einfaches Formular', 'Простой бланк', 'Простий бланк', 'page', 1.00, 5.00, false, 0, '', '', '', 70),
  ('wba',              'formular',   'WBA (Weiterbewilligungsantrag)', 'WBA (заявление на продление)', 'WBA (заява на продовження)', 'fixed', 30.00, 0, false, 0, '', '', '', 80),
  ('ha',               'formular',   'HA (Hauptantrag)', 'HA (основное заявление)', 'HA (основна заява)', 'fixed', 40.00, 0, false, 0, '', '', '', 90),
  ('wohngeld',         'formular',   'Wohngeld-Antrag', 'Заявление на Wohngeld', 'Заява на Wohngeld', 'fixed', 40.00, 0, false, 0, '', '', '', 100),
  ('kinderzuschlag',   'formular',   'Kinderzuschlag-Antrag', 'Заявление на Kinderzuschlag', 'Заява на Kinderzuschlag', 'fixed', 30.00, 0, false, 0, '', '', '', 110),
  ('brief',            'formular',   'Brief / Schreiben vorbereiten', 'Подготовка письма', 'Підготовка листа', 'fixed', 5.00, 0, true, 0, 'Preis je nach Umfang', 'цена зависит от объёма', 'ціна залежить від обсягу', 120),
  ('lebenslauf',       'formular',   'Lebenslauf', 'Резюме (Lebenslauf)', 'Резюме (Lebenslauf)', 'fixed', 30.00, 0, false, 0, '', '', '', 130),
  ('beratung_kurz',    'beratung',   'Kurzberatung (bis 20 Min.)', 'Краткая консультация (до 20 мин)', 'Коротка консультація (до 20 хв)', 'fixed', 10.00, 0, false, 0, '', '', '', 140),
  ('bescheid',         'beratung',   'Prüfung / Analyse eines Bescheids oder Briefes', 'Анализ решения (Bescheid) / письма', 'Аналіз рішення (Bescheid) / листа', 'fixed', 15.00, 0, false, 0, '', '', '', 150),
  ('wartezeit',        'zuschlag',   'Wartezeit', 'Время ожидания', 'Час очікування', 'hour', 20.00, 0, false, 0, 'wird nach tatsächlicher Dauer berechnet', 'считается по факту', 'рахується за фактом', 160),
  ('wochenende',       'zuschlag',   'Wochenendzuschlag', 'Надбавка за выходные', 'Надбавка за вихідні', 'fixed', 20.00, 0, false, 0, 'Samstag und Sonntag', 'суббота и воскресенье', 'субота та неділя', 170),
  ('ausserhalb',       'zuschlag',   'Einsatz außerhalb der Geschäftszeiten', 'Вне рабочего времени', 'Поза робочим часом', 'fixed', 10.00, 0, false, 0, '', '', '', 180),
  ('scannen',          'extra',      'Scannen', 'Сканирование', 'Сканування', 'page', 0.50, 5.00, false, 0, '', '', '', 190),
  ('ausdrucke',        'extra',      'Ausdrucke', 'Распечатка', 'Друк', 'page', 0.25, 0, false, 0, '', '', '', 200),
  ('porto',            'extra',      'Porto / Versand', 'Почтовая отправка (Porto)', 'Поштове відправлення (Porto)', 'fixed', 5.00, 0, false, 0, '', '', '', 210)
on conflict (key) do nothing;

-- ---------- 2. Tarife: feste Euro-Rabatte mit Stufen ----------
alter table public.client_tariffs add column if not exists tiers jsonb not null default '[]'::jsonb;   -- [{"from":40,"off":20},…]
alter table public.client_tariffs add column if not exists flat_eur numeric(8, 2) not null default 0;  -- Pauschale (Immer 20 €)
alter table public.client_tariffs add column if not exists flat_max_min integer not null default 0;   -- … bis zu dieser Dauer (Minuten)
update public.client_tariffs set tiers = '[{"from":40,"off":20},{"from":30,"off":10},{"from":25,"off":5}]'::jsonb where key = 'familie'  and tiers = '[]'::jsonb;
update public.client_tariffs set tiers = '[{"from":30,"off":10},{"from":25,"off":5}]'::jsonb                    where key = 'freunde'  and tiers = '[]'::jsonb;
update public.client_tariffs set tiers = '[{"from":25,"off":5}]'::jsonb                                         where key = 'standart' and tiers = '[]'::jsonb;
update public.client_tariffs set flat_eur = 20, flat_max_min = 90 where key = 'flat20' and flat_eur = 0;

-- ---------- 3. Einstellungen ----------
alter table public.platform_settings add column if not exists welcome_discount_eur numeric(8, 2) not null default 5;
alter table public.platform_settings add column if not exists welcome_from_eur numeric(8, 2) not null default 25;
alter table public.platform_settings add column if not exists welcome_first_only boolean not null default false;
alter table public.platform_settings add column if not exists min_total_eur numeric(8, 2) not null default 20;
alter table public.platform_settings add column if not exists business_hours text not null default '08:00-18:00';
alter table public.platform_settings add column if not exists group_contact text not null default '@razom_hilfe';

-- ---------- 4. Gutschein: höchstens bis auf den Mindestbetrag, nur ab dem Schwellenwert ----------
create or replace function public.apply_client_coupon(p_order text, p_coupon uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; k public.client_coupons; c public.clients; eur numeric := 0; mn numeric := 20; th numeric := 25;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select id, client_id, status, coupon_id, estimate_max into o from public.orders where id::text = p_order for update;
  if not found or o.client_id::text <> auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if coalesce(o.status, '') <> 'offen' or o.coupon_id is not null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  select * into k from public.client_coupons where id = p_coupon and client_id = c.id for update;
  if not found or k.is_used then return jsonb_build_object('ok', false, 'reason', 'coupon'); end if;
  if k.expires_at is not null and k.expires_at < (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'expired'); end if;
  begin select coalesce(min_total_eur, 20), coalesce(welcome_from_eur, 25) into mn, th from public.platform_settings limit 1; exception when others then null; end;
  if coalesce(o.estimate_max, 0) > 0 and o.estimate_max < th then return jsonb_build_object('ok', false, 'reason', 'threshold'); end if;
  if k.amount_eur > 0 then eur := case when coalesce(o.estimate_max, 0) > 0 then least(k.amount_eur, greatest(0, o.estimate_max - mn)) else k.amount_eur end;
  elsif k.discount_percent > 0 and coalesce(o.estimate_max, 0) > 0 then eur := least(round(o.estimate_max * k.discount_percent / 100, 2), greatest(0, o.estimate_max - mn)); end if;
  update public.client_coupons set is_used = true, used_order_id = p_order, used_at = now(), activated_at = coalesce(activated_at, now()) where id = k.id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set coupon_id = k.id, coupon_title = k.title, coupon_eur = eur, coupon_percent = case when k.amount_eur > 0 then 0 else k.discount_percent end where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'title', k.title, 'eur', eur, 'percent', k.discount_percent);
end $$;
revoke all on function public.apply_client_coupon(text, uuid) from public, anon;
grant execute on function public.apply_client_coupon(text, uuid) to authenticated;
