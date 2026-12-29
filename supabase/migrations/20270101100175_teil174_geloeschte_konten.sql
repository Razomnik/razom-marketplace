-- =====================================================================================
-- RAZOM · Teil 174: Nach DSGVO gelöschte Konten lassen sich nicht wieder freigeben oder entsperren
-- (auch nicht über alte App-Fassungen oder direkte Änderungen des Admins). Löscht keine Daten. Mehrfach ausführbar.
-- =====================================================================================
create or replace function public.profiles_t174_erased() returns trigger language plpgsql set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- Server-Wartung ohne angemeldeten Nutzer
  new.erased_at := old.erased_at; new.is_verified := false; new.role := old.role;
  if coalesce(old.suspended, false) then new.suspended := true; end if;
  return new;
end $$;
drop trigger if exists profiles_zzz174_erased on public.profiles;
create trigger profiles_zzz174_erased before update on public.profiles
  for each row when (old.erased_at is not null) execute function public.profiles_t174_erased();
