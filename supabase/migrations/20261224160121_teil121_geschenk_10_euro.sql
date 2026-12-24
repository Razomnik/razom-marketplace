-- RAZOM · Teil 121: Geburtstagsgeschenk 10 € statt 20 €
--   Nur der Betrag für künftige Geschenke. Bereits ausgegebene Gutscheine (client_coupons) bleiben unverändert.
--   Keine neue Tabelle → keine neuen RLS-Politiken nötig. Mehrfach ausführbar (nur der alte Standardwert wird ersetzt).
alter table public.platform_settings alter column birthday_coupon_amount set default 10;
update public.platform_settings set birthday_coupon_amount = 10 where birthday_coupon_amount = 20;
