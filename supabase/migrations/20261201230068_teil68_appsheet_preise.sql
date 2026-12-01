-- RAZOM · Teil 68: Verbindung zu AppSheet (Finanzen bleiben dort), restliche Positionen der Preisliste, Regeln präzisiert
--   * price_list: weitere Positionen von Razom Hilfe (Briefe Komplex/Premium, Zusatzseiten, Einschreiben, Rückantwort,
--     Briefumschlag, Mahngebühr, Ausfallgebühr). HA, Wohngeld, Kinderzuschlag und Bescheid-Prüfung gibt es bereits (Teil 67).
--   * platform_settings: Fahrtkosten hin und zurück (km_round_trip), Geschäftszeiten 09:00–17:00,
--     Willkommensrabatt nur für die erste Anfrage.
--   * orders.admin_notified_at: Telegram-Zusammenfassung an den Admin wurde gesendet (setzt nur telegram-bot).
-- Idempotent.

insert into public.price_list (key, grp, name_de, name_ru, name_uk, unit, price, min_eur, from_price, free_qty, note_de, note_ru, note_uk, sort) values
  ('brief_komplex',  'formular', 'Brief-Vorbereitung (Komplex)', 'Подготовка письма (сложное)', 'Підготовка листа (складний)', 'piece', 15.00, 0, false, 0, '', '', '', 122),
  ('brief_premium',  'formular', 'Brief-Vorbereitung (Premium)', 'Подготовка письма (Premium)', 'Підготовка листа (Premium)', 'piece', 35.00, 0, false, 0, 'alle Seiten und Briefumschlag inklusive', 'все страницы и конверт включены', 'усі сторінки та конверт включено', 124),
  ('textseite',      'extra',    'Zusätzliche Textseiten', 'Дополнительные страницы текста', 'Додаткові сторінки тексту', 'piece', 2.00, 0, false, 0, '', '', '', 205),
  ('einschreiben',   'extra',    'Zusatzoption: Einschreiben', 'Заказное письмо (Einschreiben)', 'Рекомендований лист (Einschreiben)', 'piece', 5.00, 0, false, 0, '', '', '', 212),
  ('rueckantwort',   'extra',    'Zusatzoption: Rückantwort', 'Ответный конверт (Rückantwort)', 'Зворотна відповідь (Rückantwort)', 'piece', 3.00, 0, false, 0, '', '', '', 214),
  ('umschlag',       'extra',    'Briefumschlag', 'Конверт', 'Конверт', 'piece', 2.00, 0, false, 0, '', '', '', 216),
  ('mahngebuehr',    'sonst',    'Mahngebühr', 'Плата за напоминание о просрочке', 'Плата за нагадування про прострочення', 'piece', 3.00, 0, false, 0, 'ab der 1. Mahnung', 'с 1-го напоминания', 'з 1-го нагадування', 300),
  ('ausfallgebuehr', 'sonst',    'Ausfallgebühr (Terminversäumnis)', 'Плата за неявку на термин', 'Плата за неявку на термін', 'piece', 10.00, 0, false, 0, 'oder 50 % des Honorars nach § 5 Abs. 2 AGB bei Nichterscheinen ohne Absage', 'или 50 % гонорара по § 5 Abs. 2 AGB при неявке без предупреждения', 'або 50 % гонорару за § 5 Abs. 2 AGB у разі неявки без попередження', 310)
on conflict (key) do nothing;
update public.price_list set unit = 'piece' where key in ('wba', 'ha', 'wohngeld', 'kinderzuschlag', 'lebenslauf', 'porto') and unit = 'fixed';
update public.price_list set name_de = 'Prüfung und Analyse von Bescheiden' where key = 'bescheid' and name_de = 'Prüfung / Analyse eines Bescheids oder Briefes';
update public.price_list set note_de = 'An- und Abfahrt zusammen, die ersten 10 km sind frei', note_ru = 'туда и обратно суммарно, первые 10 км бесплатно', note_uk = 'туди й назад разом, перші 10 км безкоштовно'
 where key = 'fahrt_km' and note_de = 'ab dem 11. km, die ersten 10 km sind frei';
update public.price_list set note_de = 'vor 9 Uhr, nach 17 Uhr und an Feiertagen', note_ru = 'до 9:00, после 17:00 и в праздники', note_uk = 'до 9:00, після 17:00 та у святкові дні'
 where key = 'ausserhalb' and note_de = '';

alter table public.platform_settings add column if not exists km_round_trip boolean not null default true;
update public.platform_settings set business_hours = '09:00-17:00' where business_hours = '08:00-18:00';
update public.platform_settings set welcome_first_only = true where welcome_first_only = false;

alter table public.orders add column if not exists admin_notified_at timestamptz;
