-- =====================================================================================
-- RAZOM · Teil 46: Mobile Vitrine – Filter (Fachgebiet, Einsatzstädte, BDÜ) und Preisrechner (Supabase Frankfurt)
--   profiles: Fachgebiete und weitere Einsatzstädte (bisher nur lokal im Browser), BDÜ-Mitgliedschaft mit Prüfung durch RAZOM
--   orders:   Kategorie, Dauer und unverbindliche Kostenschätzung des 3-Schritte-Assistenten
--   UWG § 5: Das BDÜ-Abzeichen erscheint nur, wenn ein Admin die Mitgliedschaft geprüft hat (bdue_verified).
--            Nur Admins dürfen bdue_verified setzen; ändert der Dolmetscher Mitgliedschaft oder Nummer, wird die Prüfung zurückgesetzt.
--
-- Wird automatisch per GitHub Action (.github/workflows/supabase-migrate.yml) beim Push nach main ausgeführt.
-- Manuell: Supabase → SQL Editor → gesamten Inhalt einfügen → Run. Mehrfach ausführbar (idempotent).
-- Ohne diese Migration funktioniert die App weiter (fehlende Spalten werden übersprungen).
-- =====================================================================================

-- ---------- 1. Profile ----------
alter table public.profiles add column if not exists specializations text default '';     -- med,beh,law
alter table public.profiles add column if not exists service_cities text default '';      -- "Stuttgart, Esslingen"
alter table public.profiles add column if not exists bdue_member boolean not null default false;
alter table public.profiles add column if not exists bdue_number text default '';
alter table public.profiles add column if not exists bdue_verified boolean not null default false;

-- ---------- 2. Aufträge ----------
alter table public.orders add column if not exists category_key text;          -- arzt, behoerde, schule, gericht, bank, sonst
alter table public.orders add column if not exists duration_minutes integer;
alter table public.orders add column if not exists estimate_min numeric(10, 2);
alter table public.orders add column if not exists estimate_max numeric(10, 2);
alter table public.orders add column if not exists estimate_breakdown jsonb;   -- {src, lo, hi, hours, km, kmCost, kmRate, at}

-- ---------- 3. BDÜ-Prüfung nur durch Admins ----------
create or replace function public.profiles_bdue_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare adm boolean;
begin
  if auth.uid() is null then return new; end if;                -- SQL Editor / Service Role
  select exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin') into adm;
  if adm then return new; end if;
  if tg_op = 'INSERT' then new.bdue_verified := false; return new; end if;
  if new.bdue_member is distinct from old.bdue_member or coalesce(new.bdue_number, '') is distinct from coalesce(old.bdue_number, '') then
    new.bdue_verified := false;
  else
    new.bdue_verified := old.bdue_verified;
  end if;
  if not new.bdue_member then new.bdue_verified := false; end if;
  return new;
end $$;
drop trigger if exists profiles_bdue_guard on public.profiles;
create trigger profiles_bdue_guard before insert or update on public.profiles for each row execute function public.profiles_bdue_guard();

create index if not exists profiles_bdue_idx on public.profiles (bdue_verified) where bdue_verified;

-- Kontrolle: select id, full_name, bdue_member, bdue_number, bdue_verified from public.profiles where bdue_member;
