-- =====================================================================================
-- Teil 59: Adresse der Telegram Mini App = GitHub Pages
--   Das Frontend wird seit 01.12.2026 automatisch unter https://razomnik.github.io/razom-marketplace/ veröffentlicht
--   (.github/workflows/deploy-pages.yml). Der Bot (telegram-bot, appTarget) öffnet diese Adresse für /start und den Menü-Knopf.
--   Nur setzen, wenn noch keine Adresse gespeichert ist – eine Eingabe in der Administration hat Vorrang. Idempotent.
-- =====================================================================================
update public.platform_settings
   set telegram_webapp_url = 'https://razomnik.github.io/razom-marketplace/'
 where coalesce(telegram_webapp_url, '') = '';
