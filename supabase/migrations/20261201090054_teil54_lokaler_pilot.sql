-- RAZOM · Teil 54: Lokaler Pilot Stuttgart / Landkreis Ludwigsburg
--   * Telegram-Bot: Adresse der Mini App für den Webhook-Bot (telegram_webapp_url, speichert die Administration)
--   * Anfrage aus Telegram ohne Registrierung: schlankes Gastkonto (nur Telegram-ID, Vorname, Zustimmung),
--     angelegt ausschließlich von der Edge Function telegram-auth (Service Role) nach geprüfter initData-Signatur
--   * Dolmetscher: Registrierung und eigene CRM ohne Steuernummer; kostenpflichtige Angebote weiterhin nur mit
--     bestätigter Steuernummer (Trigger offers_teil48_guard / orders_teil48_guard bleiben unverändert in Kraft)
-- Idempotent.

-- ---------- 1. Plattform-Einstellungen ----------
alter table public.platform_settings add column if not exists telegram_webapp_url text default '';
alter table public.platform_settings add column if not exists tg_guest_requests boolean not null default true;   -- Anfrage ohne Registrierung aus Telegram
alter table public.platform_settings add column if not exists tg_guest_pilot boolean not null default true;      -- Gastkonten erhalten im Pilot automatisch Zugang
do $$ begin
  alter table public.platform_settings add constraint platform_settings_webapp_url_chk
    check (coalesce(telegram_webapp_url, '') = '' or (telegram_webapp_url ~ '^https://[^[:space:]]+$' and char_length(telegram_webapp_url) <= 500));
exception when duplicate_object then null;
end $$;

-- ---------- 2. Gastkonten (Telegram) ----------
alter table public.profiles add column if not exists is_tg_guest boolean not null default false;
alter table public.profiles add column if not exists guest_consent_at timestamptz;
alter table public.profiles add column if not exists guest_consent_version text default '';

-- Nur Server (Service Role / razom.trusted) und Admins setzen die Gast-Kennzeichen
create or replace function public.profiles_teil54_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.is_tg_guest := false; new.guest_consent_at := null; new.guest_consent_version := '';
  else
    new.is_tg_guest := old.is_tg_guest; new.guest_consent_at := old.guest_consent_at; new.guest_consent_version := old.guest_consent_version;
  end if;
  return new;
end $$;
drop trigger if exists profiles_teil54_guard on public.profiles;
create trigger profiles_teil54_guard before insert or update on public.profiles for each row execute function public.profiles_teil54_guard();

-- ---------- 3. Öffentlicher Status um Gast-Anfrage erweitern ----------
create or replace function public.pilot_status() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'pilot_mode', public.razom_pilot_on(),
    'bot', coalesce((select telegram_bot_username from public.platform_settings where coalesce(telegram_bot_username, '') <> '' limit 1), ''),
    'app', coalesce((select telegram_app_name from public.platform_settings where coalesce(telegram_app_name, '') <> '' limit 1), ''),
    'guest', coalesce((select bool_and(tg_guest_requests) from public.platform_settings), true));
$$;
grant execute on function public.pilot_status() to anon, authenticated;

-- Prüfen:
--   select public.pilot_status();
--   select id, full_name, is_tg_guest, guest_consent_at from public.profiles where is_tg_guest order by guest_consent_at desc;
