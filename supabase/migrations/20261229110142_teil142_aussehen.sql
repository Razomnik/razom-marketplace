-- =====================================================================================
-- RAZOM · Teil 142: eigenes Aussehen (Hintergrund, Schrift, Symbole, Hervorhebung) am Konto speichern
-- Kann mehrmals ausgeführt werden. Ohne diese Datei funktioniert alles, die Auswahl bleibt dann nur auf dem Gerät.
-- Schreiben darf nur der Inhaber: es gelten die vorhandenen RLS-Regeln von profiles.
-- =====================================================================================
alter table public.profiles add column if not exists appearance jsonb;
alter table public.profiles drop constraint if exists profiles_teil142_chk;
alter table public.profiles add constraint profiles_teil142_chk check (appearance is null or (jsonb_typeof(appearance) = 'object' and length(appearance::text) <= 300));
notify pgrst, 'reload schema';
