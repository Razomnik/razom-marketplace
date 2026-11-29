-- =====================================================================================
-- RAZOM · Teil 47: Kabinett für Dolmetscher (Supabase Frankfurt)
--   1. profiles: Preise öffentlich (Stundensatz, Preis pro km, Seite, Takt) – bisher nur lokal im Browser
--   2. profiles: Verfügbarkeit (verfügbar / ausgebucht / abwesend bis …)
--   3. translator_documents + privater Storage-Bucket „translator-docs“ für Nachweise und Zertifikate
--      DSGVO: Art. 5 Abs. 1 lit. c/f, Art. 25, Art. 32 – Bucket nicht öffentlich, Zugriff nur für den
--      Dolmetscher selbst (eigener Ordner <uid>/…) und Admins; Löschung jederzeit durch den Dolmetscher (Art. 17).
--      Daten liegen in der Supabase-Region Frankfurt am Main (eu-central-1).
--   4. Admin-Prüfung: nur Admins dürfen den Prüfstatus eines Dokuments setzen.
--
-- Wird automatisch per GitHub Action (.github/workflows/supabase-migrate.yml) beim Push nach main ausgeführt.
-- Manuell: Supabase → SQL Editor → gesamten Inhalt einfügen → Run. Mehrfach ausführbar (idempotent).
-- Ohne diese Migration funktioniert die App weiter (fehlende Spalten werden übersprungen, Upload zeigt einen Hinweis).
-- =====================================================================================

-- ---------- 0. Hilfsfunktion: ist der angemeldete Nutzer Admin? ----------
create or replace function public.razom_is_admin() returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin');
$$;
grant execute on function public.razom_is_admin() to authenticated;

-- ---------- 1. Preise (öffentlich im Katalog, Grundlage für den Preisrechner) ----------
alter table public.profiles add column if not exists hourly_rate numeric(10, 2);   -- € pro Stunde (Endpreis)
alter table public.profiles add column if not exists km_rate numeric(10, 2);       -- € pro gefahrenem km (Anfahrt)
alter table public.profiles add column if not exists page_rate numeric(10, 2);     -- € pro Normseite (Übersetzung)
alter table public.profiles add column if not exists billing_takt integer;         -- Abrechnungstakt in Minuten (15/30/60)

do $$ begin
  alter table public.profiles add constraint profiles_prices_chk check (
    (hourly_rate is null or hourly_rate between 0 and 999)
    and (km_rate is null or km_rate between 0 and 5)
    and (page_rate is null or page_rate between 0 and 999)
    and (billing_takt is null or billing_takt in (1, 5, 10, 15, 30, 60)));
exception when duplicate_object then null; end $$;

-- ---------- 2. Verfügbarkeit ----------
alter table public.profiles add column if not exists availability text not null default 'available';
alter table public.profiles add column if not exists away_until date;
alter table public.profiles add column if not exists availability_note text default '';
alter table public.profiles add column if not exists availability_at timestamptz;

do $$ begin
  alter table public.profiles add constraint profiles_availability_chk check (availability in ('available', 'busy', 'away'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.profiles add constraint profiles_availability_note_chk check (char_length(coalesce(availability_note, '')) <= 140);
exception when duplicate_object then null; end $$;

-- Abwesende Dolmetscher bekommen keine dringenden Radar-Anfragen
create or replace function public.profiles_availability_guard() returns trigger
  language plpgsql set search_path = public as $$
begin
  if new.availability is distinct from 'available' then new.is_online_radar := false; end if;
  if new.availability is distinct from 'away' then new.away_until := null; end if;
  if tg_op = 'INSERT' or new.availability is distinct from old.availability then new.availability_at := now(); end if;
  return new;
end $$;
do $$ begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'is_online_radar') then
    execute 'drop trigger if exists profiles_availability_guard on public.profiles';
    execute 'create trigger profiles_availability_guard before insert or update of availability, away_until, is_online_radar on public.profiles for each row execute function public.profiles_availability_guard()';
  end if;
end $$;

create index if not exists profiles_availability_idx on public.profiles (availability) where role = 'translator';

-- ---------- 3. Nachweise und Zertifikate ----------
create table if not exists public.translator_documents (
  id            uuid primary key default gen_random_uuid(),
  translator_id uuid not null references auth.users (id) on delete cascade,
  kind          text not null default 'certificate' check (kind in ('sworn', 'diploma', 'certificate', 'bdue', 'other')),
  title         text not null default '' check (char_length(title) <= 120),
  storage_path  text not null unique,                     -- <uid>/<uuid>.<ext> im Bucket translator-docs
  mime          text not null check (mime in ('application/pdf', 'image/jpeg', 'image/png')),
  size_bytes    integer not null check (size_bytes > 0 and size_bytes <= 5242880),
  status        text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  review_note   text default '' check (char_length(coalesce(review_note, '')) <= 300),
  reviewed_by   uuid,
  reviewed_at   timestamptz,
  valid_until   date,
  created_at    timestamptz not null default now()
);
create index if not exists translator_documents_tr_idx on public.translator_documents (translator_id, created_at desc);
create index if not exists translator_documents_pending_idx on public.translator_documents (status) where status = 'pending';

alter table public.translator_documents enable row level security;

drop policy if exists "td own read" on public.translator_documents;
create policy "td own read" on public.translator_documents for select to authenticated
  using (translator_id = auth.uid() or public.razom_is_admin());

drop policy if exists "td own insert" on public.translator_documents;
create policy "td own insert" on public.translator_documents for insert to authenticated
  with check (translator_id = auth.uid() and status = 'pending' and storage_path like auth.uid()::text || '/%');

drop policy if exists "td admin update" on public.translator_documents;
create policy "td admin update" on public.translator_documents for update to authenticated
  using (public.razom_is_admin()) with check (public.razom_is_admin());

drop policy if exists "td own delete" on public.translator_documents;
create policy "td own delete" on public.translator_documents for delete to authenticated
  using (translator_id = auth.uid() or public.razom_is_admin());

-- Prüfvermerk wird serverseitig gesetzt
create or replace function public.translator_documents_review() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    new.reviewed_by := auth.uid(); new.reviewed_at := now();
  end if;
  new.translator_id := old.translator_id; new.storage_path := old.storage_path;
  new.mime := old.mime; new.size_bytes := old.size_bytes; new.created_at := old.created_at;
  return new;
end $$;
drop trigger if exists translator_documents_review on public.translator_documents;
create trigger translator_documents_review before update on public.translator_documents
  for each row execute function public.translator_documents_review();

-- ---------- 4. Privater Storage-Bucket ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('translator-docs', 'translator-docs', false, 5242880, array['application/pdf', 'image/jpeg', 'image/png'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "translator-docs own read" on storage.objects;
create policy "translator-docs own read" on storage.objects for select to authenticated
  using (bucket_id = 'translator-docs' and ((storage.foldername(name))[1] = auth.uid()::text or public.razom_is_admin()));

drop policy if exists "translator-docs own insert" on storage.objects;
create policy "translator-docs own insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'translator-docs' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "translator-docs own delete" on storage.objects;
create policy "translator-docs own delete" on storage.objects for delete to authenticated
  using (bucket_id = 'translator-docs' and ((storage.foldername(name))[1] = auth.uid()::text or public.razom_is_admin()));

-- Kein UPDATE-Recht: eine Datei wird nie überschrieben, sondern neu hochgeladen (Nachvollziehbarkeit).

-- Kontrolle:
--   select id, full_name, hourly_rate, km_rate, availability, away_until from public.profiles where role = 'translator';
--   select translator_id, kind, title, status, created_at from public.translator_documents order by created_at desc;
