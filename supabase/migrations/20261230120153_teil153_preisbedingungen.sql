-- =====================================================================================================
-- RAZOM · Teil 153: Preisbedingungen nach Entscheidung von Nik (27.12.2026)
--   1. Alltagshilfe: Mindestbetrag 10 € (inkl. erste 20 Min.); der Mindestauftrag von 20 € gilt weiter für alles andere
--   2. Briefe in drei klaren Stufen: Standard 5 € (fertige Vorlage, ohne Aufschlag je Seite), Komplex 15 €, Premium 35 €
--   3. Ausfallgebühr: fest 10 € (halbe Basispauschale), Verweis auf § 6 Abs. 2 AGB statt § 5
-- Der AGB-Text bleibt unverändert. Kann mehrmals ausgeführt werden.
-- =====================================================================================================
update public.price_list set min_eur = 10.00, updated_at = now(),
  note_de = 'inkl. erste 20 Min.', note_ru = 'включая первые 20 минут', note_uk = 'включно з першими 20 хвилинами'
where key = 'alltagshilfe';

update public.price_list p set name_de = v.de, title_de = v.de, name_ru = v.ru, name_uk = v.uk, note_de = v.nde, note_ru = v.nru, note_uk = v.nuk,
  from_price = false, client_visible = true, updated_at = now()
from (values
  ('brief', 'Brief-Vorbereitung (Standard)', 'Письмо Standard (простое, по шаблону)', 'Лист Standard (простий, за шаблоном)',
   'fertige Vorlage für E-Mail oder Druck, ohne größere Bearbeitung', 'готовый шаблон для e-mail или печати, без сложной переработки', 'готовий шаблон для e-mail або друку, без складної переробки'),
  ('brief_komplex', 'Brief-Vorbereitung (Komplex)', 'Письмо Komplex (средняя сложность)', 'Лист Komplex (середня складність)',
   'wichtige Punkte werden ausgearbeitet, ohne tiefe Analyse', 'важные моменты обозначены, без глубокого разбора', 'важливі моменти позначені, без глибокого розбору'),
  ('brief_premium', 'Brief-Vorbereitung (Premium)', 'Письмо Premium (сложное)', 'Лист Premium (складний)',
   'schwieriges Schreiben mit vielen Einzelheiten, z. B. Begleitschreiben ans Jobcenter, ca. 2 Seiten; Umschlag inklusive', 'сложное письмо с множеством деталей, например сопроводительное в Jobcenter, около 2 страниц; конверт включён', 'складний лист із багатьма деталями, наприклад супровідний у Jobcenter, близько 2 сторінок; конверт включено')
) v(k, de, ru, uk, nde, nru, nuk) where p.key = v.k;

update public.price_list set price = 10.00, updated_at = now(),
  note_de = 'fest 10 € (halbe Basispauschale) bei Nichterscheinen oder später Absage, § 6 Abs. 2 AGB', note_ru = 'фиксированно 10 € (половина базовой ставки) при неявке или поздней отмене, § 6 (2) AGB', note_uk = 'фіксовано 10 € (половина базової ставки) у разі неявки або пізнього скасування, § 6 (2) AGB'
where key = 'ausfallgebuehr';

-- Prüfen: select key, name_de, price, min_eur, from_price, client_visible, note_de from public.price_list where key in ('alltagshilfe', 'brief', 'brief_komplex', 'brief_premium', 'ausfallgebuehr');
