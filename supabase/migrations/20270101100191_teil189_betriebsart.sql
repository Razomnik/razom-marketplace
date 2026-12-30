-- Teil 189: Betriebsart „Solo / Marktplatz“ – ein Schalter statt mehrerer
--   1. platform_settings.marketplace_enabled (Start: aus = „Ich arbeite allein“, Vorgabe des Inhabers vom 30.12.2026)
--   2. client_catalog (Teil 178) führt der Trigger nach, damit ältere App-Fassungen im Zwischenspeicher dasselbe zeigen.
--      marketplace_public (Börse und Registrierung für alle) bleibt ein eigener Schritt: Einschalten schaltet die Betriebsart mit ein,
--      „Solo“ schaltet es aus. Widersprüche zwischen den Schaltern sind damit nicht mehr möglich.
--   3. profiles.favorite_translators: Spalte sicherstellen (die App nutzt sie seit Teil 18)
-- Keine Daten werden gelöscht. Mehrfach ausführbar: die Wahl des Admins bleibt beim zweiten Lauf erhalten.
create or replace function public.razom_t189_mode() returns trigger
  language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.marketplace_enabled is not distinct from old.marketplace_enabled then
    if new.client_catalog is distinct from old.client_catalog then new.marketplace_enabled := coalesce(new.client_catalog, false); end if;
    if new.marketplace_public and not coalesce(old.marketplace_public, false) then new.marketplace_enabled := true; end if;
  end if;
  new.client_catalog := new.marketplace_enabled;
  if not new.marketplace_enabled then new.marketplace_public := false; end if;
  return new;
end $$;
revoke all on function public.razom_t189_mode() from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'platform_settings' and column_name = 'marketplace_enabled') then
    alter table public.platform_settings add column marketplace_enabled boolean not null default false;
    update public.platform_settings set client_catalog = false where client_catalog;
  end if;
end $$;
comment on column public.platform_settings.marketplace_enabled is 'Teil 189: false = Solo (nur der Inhaber), true = Marktplatz (Katalog für Kunden, Weitergabe an Kollegen)';
drop trigger if exists platform_settings_t189_mode on public.platform_settings;
create trigger platform_settings_t189_mode before insert or update on public.platform_settings for each row execute function public.razom_t189_mode();

alter table public.profiles add column if not exists favorite_translators text default '';
