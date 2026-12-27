-- =====================================================================================================
-- RAZOM · Teil 151: Terminbestätigung bekommt ihren Preis (5,00 € pauschal) und wird eingeschaltet
-- Preis laut Preistabelle von Nik (27.12.2026). Für Kunden bleibt die Position unsichtbar.
-- Ein inzwischen von Hand eingetragener Preis bleibt stehen. Kann mehrmals ausgeführt werden.
-- =====================================================================================================
update public.price_list set price = 5.00, unit = 'fixed', active = true, updated_at = now(),
  note_de = 'online oder telefonisch, je bestätigter Termin', note_ru = 'онлайн или по телефону, за каждый подтверждённый термин', note_uk = 'онлайн або телефоном, за кожен підтверджений термін'
where key = 'terminbestaetigung' and price = 0;

-- Prüfen: select key, unit, price, active, client_visible from public.price_list where key = 'terminbestaetigung';
