-- RAZOM · Teil 90: Sicherheit der Anmeldung per Telefonnummer (vor dem Start für alle Kunden)
--
-- Befunde aus dem Audit (2026-12-20):
--  1. profiles.phone_verified / email_verified konnte ein Nutzer selbst setzen (beim Anlegen des eigenen Profils immer,
--     beim Ändern, solange noch keine Kundenkarte verknüpft war; der alte Knopf „Telefon bestätigen“ in den
--     Einstellungen tat genau das ohne SMS). Seit Teil 87 zählt eine „bestätigte“ Nummer für die automatische
--     Verknüpfung mit Bestandskarten → ein Fremder hätte per E-Mail-Konto + fremder Nummer die Kundenkarte
--     (Guthaben, Adresse, Geburtsdatum) eines anderen Kunden übernehmen können.
--     → Bestätigt-Kennzeichen setzt nur noch der Server/Admin (Trigger profiles_zz90_verified_guard).
--     → razom_verified_phone() zählt NUR die von Telegram signierte eigene Nummer (telegram_phone_verifications).
--  2. Anmeldung in der Web-App über den Bot: ein Angreifer konnte einem Opfer seinen Link t.me/…?start=wl_<id> schicken;
--     tippt das Opfer „Ja“, ist der Angreifer im Konto des Opfers angemeldet (Consent-Phishing).
--     → Zahlenabgleich: die App zeigt eine zweistellige Zahl, im Bot muss genau diese Zahl gewählt werden
--       (tg_web_logins.code, Prüfung in telegram-bot). Falsche Zahl = Anfrage abgelehnt + Sicherheitsprotokoll.
--  3. Gemeinsame Nummer (Familie, Modus „choose“): Auswahl wird protokolliert (telegram-auth, kind 'phone_choose'),
--     der Admin sieht sie im Sicherheitsprotokoll.

-- ---------- 1. Bestätigt-Kennzeichen nur durch Server oder Admin ----------
alter table public.profiles add column if not exists phone_verified boolean default false;
alter table public.profiles add column if not exists email_verified boolean default false;
create or replace function public.profiles_zz90_verified_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.phone_verified := false;
    new.email_verified := false;
  else
    new.phone_verified := old.phone_verified;
    new.email_verified := old.email_verified;
    -- geänderte Nummer ist nicht mehr bestätigt (auch wenn das Kennzeichen vorher stimmte)
    if new.phone is distinct from old.phone then new.phone_verified := false; end if;
  end if;
  return new;
end $$;
revoke all on function public.profiles_zz90_verified_guard() from public, anon, authenticated;
drop trigger if exists profiles_zz90_verified_guard on public.profiles;
-- Name „zz…“: läuft nach allen anderen BEFORE-Triggern (Reihenfolge nach Name)
create trigger profiles_zz90_verified_guard before insert or update on public.profiles
  for each row execute function public.profiles_zz90_verified_guard();

-- ---------- 2. Als bestätigt gilt nur die von Telegram signierte eigene Nummer ----------
create or replace function public.razom_verified_phone(p_profile uuid) returns text
  language sql stable security definer set search_path = public as $$
  select coalesce(
    (select public.razom_phone_norm(v.phone) from public.telegram_phone_verifications v
       join public.telegram_links l on l.telegram_id = v.telegram_id where l.user_id = p_profile limit 1),
    '');
$$;
revoke all on function public.razom_verified_phone(uuid) from public, anon, authenticated;
grant execute on function public.razom_verified_phone(uuid) to service_role;

-- ---------- 3. Zahlenabgleich bei der Anmeldung in der Web-App ----------
alter table public.tg_web_logins add column if not exists code smallint;
alter table public.tg_web_logins add column if not exists tries smallint not null default 0;

-- Prüfen:
--   select kind, details, created_at from public.security_audit_logs where kind in ('web_login_code_wrong', 'phone_choose') order by created_at desc limit 20;
--   select count(*) from public.profiles where phone_verified and id not in (select user_id from public.telegram_links);
