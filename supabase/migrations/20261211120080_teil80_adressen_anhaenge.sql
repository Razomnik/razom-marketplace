-- RAZOM · Teil 80: Formular „Neue Anfrage“ – gespeicherte Termin-Adressen (Statistik für den Admin) und
--                  Foto des Briefs als Anhang der Anfrage (privater Storage-Bucket order-files).
--
-- 1) saved_addresses: jede in einer Anfrage verwendete Termin-Adresse einmal, mit Zähler der Nutzung.
--    Lesen nur Admin (RLS), Schreiben nur über RPC razom_address_save (security definer, angemeldet).
--    Keine Kundendaten in der Tabelle (kein Name, keine Kunden-ID) – nur Ort/Adresse des Termins und Zähler.
-- 2) order-files: Foto des Briefs zur Anfrage, Pfad <kunden-uid>/<auftrags-id>/<datei>.
--    Lesen: der Kunde selbst, der zugewiesene Dolmetscher des Auftrags und der Admin. Hochladen/Löschen: nur der Kunde.

-- ---------- 1. Gespeicherte Adressen ----------
create table if not exists public.saved_addresses (
  id bigint generated always as identity primary key,
  addr_key text not null unique,                 -- normalisiert: straße|hausnr|plz|ort (klein, ohne Mehrfach-Leerzeichen)
  place text not null default '',                -- „Wohin?“ (Behörde, Praxis …), zuletzt verwendet
  street text not null default '',
  house_number text not null default '',
  postal_code text not null default '',
  city text not null default '',
  from_suggest boolean not null default false,   -- mindestens einmal aus den Adressvorschlägen gewählt
  use_count integer not null default 0,
  first_used_at timestamptz not null default now(),
  last_used_at timestamptz not null default now()
);
alter table public.saved_addresses enable row level security;
revoke all on public.saved_addresses from anon, authenticated;
grant select on public.saved_addresses to authenticated;
drop policy if exists "saved_addresses admin read" on public.saved_addresses;
create policy "saved_addresses admin read" on public.saved_addresses for select to authenticated
  using (public.razom_is_admin());
drop policy if exists "saved_addresses admin delete" on public.saved_addresses;
create policy "saved_addresses admin delete" on public.saved_addresses for delete to authenticated
  using (public.razom_is_admin());
grant delete on public.saved_addresses to authenticated;

create or replace function public.razom_address_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  st text := left(btrim(coalesce(p ->> 'street', '')), 120);
  hn text := left(btrim(coalesce(p ->> 'house_number', '')), 12);
  pz text := left(regexp_replace(coalesce(p ->> 'postal_code', ''), '\D', '', 'g'), 5);
  ct text := left(btrim(coalesce(p ->> 'city', '')), 80);
  pl text := left(btrim(coalesce(p ->> 'place', '')), 100);
  k text;
  n integer;
begin
  if auth.uid() is null then raise exception 'Nicht angemeldet'; end if;
  if length(st) < 3 and length(pz) < 5 and length(ct) < 2 then return jsonb_build_object('ok', false, 'reason', 'empty'); end if;
  k := lower(regexp_replace(st || '|' || hn || '|' || pz || '|' || ct, '\s+', ' ', 'g'));
  insert into public.saved_addresses as a (addr_key, place, street, house_number, postal_code, city, from_suggest, use_count)
  values (k, pl, st, hn, pz, ct, coalesce((p ->> 'from_suggest')::boolean, false), 1)
  on conflict (addr_key) do update set
    use_count = a.use_count + 1,
    last_used_at = now(),
    place = case when excluded.place <> '' then excluded.place else a.place end,
    from_suggest = a.from_suggest or excluded.from_suggest
  returning use_count into n;
  return jsonb_build_object('ok', true, 'count', n);
end $$;
revoke all on function public.razom_address_save(jsonb) from public, anon;
grant execute on function public.razom_address_save(jsonb) to authenticated, service_role;

-- ---------- 2. Foto des Briefs zur Anfrage ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('order-files', 'order-files', false, 4194304, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "order-files read" on storage.objects;
create policy "order-files read" on storage.objects for select to authenticated
  using (bucket_id = 'order-files' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or public.razom_is_admin()
    or exists (select 1 from public.orders o
               where o.id::text = (storage.foldername(name))[2] and o.translator_id::text = auth.uid()::text)));

drop policy if exists "order-files own insert" on storage.objects;
create policy "order-files own insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'order-files' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "order-files own delete" on storage.objects;
create policy "order-files own delete" on storage.objects for delete to authenticated
  using (bucket_id = 'order-files' and ((storage.foldername(name))[1] = auth.uid()::text or public.razom_is_admin()));
