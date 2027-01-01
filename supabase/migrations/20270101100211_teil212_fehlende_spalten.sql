-- RAZOM · Teil 212 (1/2): fehlende Spalten. Die App schrieb Felder, die es in der Datenbank nie gab; sie wurden
-- beim Speichern still weggelassen („Über mich“ in drei Sprachen, nur online, Chattext …).
-- Nur Ergänzungen: nichts wird gelöscht oder überschrieben, mehrfach ausführbar.

-- ---------- 1. Profil ----------
-- bio_* bleibt NULL, solange nie gespeichert wurde: daran erkennt die App, dass sie die Kopie vom Gerät nachreichen darf.
alter table public.profiles
  add column if not exists bio_de text,
  add column if not exists bio_ua text,
  add column if not exists bio_ru text,
  add column if not exists online_only boolean,
  add column if not exists onboarding_hidden boolean,
  add column if not exists radar_since timestamptz,
  add column if not exists client_type text,
  add column if not exists ai_doc_checked_at timestamptz,
  add column if not exists ai_doc_check_engine text,
  add column if not exists verification_status text,
  add column if not exists admin_note text,
  add column if not exists b2b_verified boolean;

-- Diese drei setzt nur RAZOM. Leeren des Hinweises bleibt erlaubt (Löschung nach Art. 17 DSGVO).
create or replace function public.profiles_a212_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.verification_status := null; new.admin_note := null; new.b2b_verified := null;
  else
    new.verification_status := old.verification_status; new.b2b_verified := old.b2b_verified;
    if coalesce(new.admin_note, '') <> '' then new.admin_note := old.admin_note; end if;
  end if;
  return new;
end $$;
drop trigger if exists profiles_a212_guard on public.profiles;
create trigger profiles_a212_guard before insert or update on public.profiles
  for each row execute function public.profiles_a212_guard();

-- ---------- 2. Chat zum Auftrag ----------
-- App, Kontaktschutz und RPCs arbeiten mit messages.content, angelegt war nur messages.text.
do $$ begin
  if to_regclass('public.messages') is null then return; end if;
  alter table public.messages add column if not exists content text;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'messages' and column_name = 'text') then
    alter table public.messages alter column "text" drop not null;
    update public.messages set content = "text" where content is null and "text" is not null;
  end if;
end $$;

notify pgrst, 'reload schema';
