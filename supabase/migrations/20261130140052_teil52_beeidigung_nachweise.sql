-- =====================================================================================
-- RAZOM · Teil 52: Beeidigte Dolmetscher / ermächtigte Übersetzer, Nachweise mit Sichtbarkeit
--   1. profiles: Art der Beeidigung (beeidigt | ermaechtigt | both), Landgericht (sworn_court, bestehend),
--      eigener Prüfstatus der Beeidigung (none | pending | approved | rejected) mit Prüfvermerk.
--      Status „approved“ setzen nur Admins. Jede Änderung an Art, Gericht, Register-/Beschlussnummer oder
--      Urkunde setzt den Status auf „pending“ zurück – das übrige Profil bleibt freigeschaltet.
--   2. profiles.verified_docs: Anzahl der von RAZOM bestätigten Nachweise (Badge auch bei „versteckt“).
--      Wird nur per Trigger aus translator_documents gepflegt.
--   3. profiles.bio_de/bio_ua/bio_ru („Über mich“): Telefonnummern, E-Mail, Links werden serverseitig ausgeblendet
--      (gleiche Regeln wie razom_mask_contacts aus Teil 51 – kein Umgehen der Plattform über das öffentliche Profil).
--   4. translator_documents.visibility: public (alle in der Vitrine) | after_offer (nur Auftraggeber, denen der
--      Dolmetscher ein Angebot gemacht hat bzw. deren Auftrag er übernommen hat) | hidden (nur Badge).
--      Öffentlich bzw. nach Angebot sichtbar sind ausschließlich von RAZOM bestätigte Dokumente (status = approved).
--      Standard: hidden (Datenschutz durch Voreinstellung, Art. 25 Abs. 2 DSGVO).
--      Der Dolmetscher darf nur Bezeichnung und Sichtbarkeit ändern; Prüfstatus bleibt Admin-Sache.
--   5. Storage „translator-docs“: Lesen zusätzlich für freigegebene Dokumente (gleiche Regeln wie 4.).
--
-- Wird automatisch per GitHub Action beim Push nach main ausgeführt. Idempotent (mehrfach ausführbar).
-- Ohne diese Migration läuft die App weiter (Beeidigung gilt dann wie bisher mit der Profilfreigabe).
-- =====================================================================================

-- ---------- 1. Beeidigung ----------
alter table public.profiles add column if not exists sworn_kind text;
alter table public.profiles add column if not exists sworn_status text not null default 'none';
alter table public.profiles add column if not exists sworn_review_note text default '';
alter table public.profiles add column if not exists sworn_reviewed_at timestamptz;
alter table public.profiles add column if not exists sworn_reviewed_by uuid;
alter table public.profiles add column if not exists verified_docs integer not null default 0;

do $$ begin
  alter table public.profiles add constraint profiles_sworn_kind_chk check (sworn_kind is null or sworn_kind in ('beeidigt', 'ermaechtigt', 'both'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.profiles add constraint profiles_sworn_status_chk check (sworn_status in ('none', 'pending', 'approved', 'rejected'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.profiles add constraint profiles_sworn_note_chk check (char_length(coalesce(sworn_review_note, '')) <= 300);
exception when duplicate_object then null; end $$;

-- Bestand: bisher galt die Beeidigung mit der Profilfreigabe als geprüft
update public.profiles
   set sworn_status = case when coalesce(is_verified, false) then 'approved' else 'pending' end,
       sworn_reviewed_at = case when coalesce(is_verified, false) then now() else null end
 where coalesce(is_sworn, false) and sworn_status = 'none';

create index if not exists profiles_sworn_pending_idx on public.profiles (sworn_status) where sworn_status = 'pending';

-- ---------- 2./3. Schutz der Prüffelder, Maskierung „Über mich“ ----------
create or replace function public.profiles_teil52_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare
  priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin();
  keys text[] := array['is_sworn', 'sworn_kind', 'sworn_court', 'sworn_reg_number', 'sworn_doc_base64'];
  jn jsonb := to_jsonb(new); jo jsonb; k text; changed boolean := false; m jsonb := '{}'::jsonb; v text;
begin
  if not coalesce(new.is_sworn, false) then
    new.sworn_status := 'none'; new.sworn_kind := null;
  end if;

  if priv then
    if coalesce(new.is_sworn, false) and (tg_op = 'INSERT' or new.sworn_status is distinct from old.sworn_status) and new.sworn_status in ('approved', 'rejected') then
      new.sworn_reviewed_at := now(); new.sworn_reviewed_by := auth.uid();
    end if;
    return new;
  end if;

  -- Zähler der bestätigten Nachweise setzt nur der Trigger auf translator_documents
  if coalesce(current_setting('razom.l52_docs', true), '') <> '1' then
    new.verified_docs := case when tg_op = 'INSERT' then 0 else old.verified_docs end;
  end if;

  if coalesce(new.is_sworn, false) then
    if tg_op = 'INSERT' then
      changed := true;
    else
      jo := to_jsonb(old);
      foreach k in array keys loop
        if coalesce(jn->>k, '') is distinct from coalesce(jo->>k, '') then changed := true; end if;
      end loop;
    end if;
    if changed then
      new.sworn_status := 'pending'; new.sworn_review_note := ''; new.sworn_reviewed_at := null; new.sworn_reviewed_by := null;
    else
      new.sworn_status := old.sworn_status; new.sworn_review_note := old.sworn_review_note;
      new.sworn_reviewed_at := old.sworn_reviewed_at; new.sworn_reviewed_by := old.sworn_reviewed_by;
    end if;
  end if;

  -- „Über mich“ und Werbezeile: keine Kontaktdaten im öffentlichen Profil
  if to_regprocedure('public.razom_mask_contacts(text)') is not null then
    foreach k in array array['bio_de', 'bio_ua', 'bio_ru', 'promo_tagline'] loop
      v := jn->>k;
      if v is not null and v <> '' and public.razom_mask_contacts(v) is distinct from v then
        m := m || jsonb_build_object(k, public.razom_mask_contacts(v));
      end if;
    end loop;
    if m <> '{}'::jsonb then new := jsonb_populate_record(new, m); end if;
  end if;
  return new;
end $$;
drop trigger if exists profiles_teil52_guard on public.profiles;
create trigger profiles_teil52_guard before insert or update on public.profiles
  for each row execute function public.profiles_teil52_guard();

-- ---------- 4. Sichtbarkeit der Nachweise ----------
alter table public.translator_documents add column if not exists visibility text not null default 'hidden';
do $$ begin
  alter table public.translator_documents add constraint translator_documents_visibility_chk check (visibility in ('public', 'after_offer', 'hidden'));
exception when duplicate_object then null; end $$;

-- Dolmetscher ist öffentlich sichtbar (freigeschaltet, nicht gesperrt)
create or replace function public.razom_tr_public(p_tid uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = p_tid and p.role = 'translator'
                   and coalesce(p.is_verified, false) and not coalesce((to_jsonb(p)->>'suspended')::boolean, false));
$$;
grant execute on function public.razom_tr_public(uuid) to anon, authenticated;

-- Der angemeldete Auftraggeber hat von diesem Dolmetscher ein Angebot erhalten oder einen Auftrag mit ihm
create or replace function public.razom_doc_client_ok(p_tid uuid) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare ok boolean := false; me uuid := auth.uid();
begin
  if me is null or p_tid is null then return false; end if;
  if me = p_tid or public.razom_is_admin() then return true; end if;
  if to_regclass('public.offers') is not null then
    execute 'select exists (select 1 from public.offers f join public.orders o on o.id::text = f.order_id::text
               where f.translator_id::text = $1 and o.client_id::text = $2)' into ok using p_tid::text, me::text;
    if ok then return true; end if;
  end if;
  if to_regclass('public.orders') is not null then
    execute 'select exists (select 1 from public.orders o where o.translator_id::text = $1 and o.client_id::text = $2)'
      into ok using p_tid::text, me::text;
  end if;
  return coalesce(ok, false);
end $$;
grant execute on function public.razom_doc_client_ok(uuid) to authenticated;

drop policy if exists "td public read" on public.translator_documents;
create policy "td public read" on public.translator_documents for select to anon, authenticated
  using (status = 'approved' and visibility = 'public' and public.razom_tr_public(translator_id));

drop policy if exists "td client read" on public.translator_documents;
create policy "td client read" on public.translator_documents for select to authenticated
  using (status = 'approved' and visibility = 'after_offer' and public.razom_tr_public(translator_id) and public.razom_doc_client_ok(translator_id));

-- Dolmetscher darf eigene Dokumente ändern (der Trigger lässt nur Bezeichnung und Sichtbarkeit durch)
drop policy if exists "td own update" on public.translator_documents;
create policy "td own update" on public.translator_documents for update to authenticated
  using (translator_id = auth.uid()) with check (translator_id = auth.uid());

create or replace function public.translator_documents_review() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.razom_is_admin() then
    new.status := old.status; new.review_note := old.review_note; new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at; new.kind := old.kind; new.valid_until := old.valid_until;
    if to_regprocedure('public.razom_mask_contacts(text)') is not null then new.title := public.razom_mask_contacts(new.title); end if;
  elsif new.status is distinct from old.status then
    new.reviewed_by := auth.uid(); new.reviewed_at := now();
  end if;
  new.translator_id := old.translator_id; new.storage_path := old.storage_path;
  new.mime := old.mime; new.size_bytes := old.size_bytes; new.created_at := old.created_at;
  return new;
end $$;
drop trigger if exists translator_documents_review on public.translator_documents;
create trigger translator_documents_review before update on public.translator_documents
  for each row execute function public.translator_documents_review();

-- Bezeichnung beim Hochladen ebenfalls ohne Kontaktdaten
create or replace function public.translator_documents_teil52_ins() returns trigger
  language plpgsql set search_path = public as $$
begin
  if to_regprocedure('public.razom_mask_contacts(text)') is not null then new.title := public.razom_mask_contacts(new.title); end if;
  return new;
end $$;
drop trigger if exists translator_documents_teil52_ins on public.translator_documents;
create trigger translator_documents_teil52_ins before insert on public.translator_documents
  for each row execute function public.translator_documents_teil52_ins();

-- Zähler profiles.verified_docs
create or replace function public.translator_documents_teil52_count() returns trigger
  language plpgsql security definer set search_path = public as $$
declare tid uuid := coalesce(new.translator_id, old.translator_id);
begin
  perform set_config('razom.l52_docs', '1', true);
  update public.profiles p set verified_docs = (select count(*) from public.translator_documents d where d.translator_id = tid and d.status = 'approved')
   where p.id = tid;
  perform set_config('razom.l52_docs', '', true);
  return null;
end $$;
drop trigger if exists translator_documents_teil52_count on public.translator_documents;
create trigger translator_documents_teil52_count after insert or delete or update of status on public.translator_documents
  for each row execute function public.translator_documents_teil52_count();

update public.profiles p set verified_docs = c.n
  from (select translator_id, count(*)::int n from public.translator_documents where status = 'approved' group by translator_id) c
 where p.id = c.translator_id and p.verified_docs is distinct from c.n;

-- ---------- 5. Storage: freigegebene Dokumente lesen ----------
create or replace function public.razom_doc_shared(p_path text) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.translator_documents d
                  where d.storage_path = p_path and d.status = 'approved' and public.razom_tr_public(d.translator_id)
                    and (d.visibility = 'public' or (d.visibility = 'after_offer' and public.razom_doc_client_ok(d.translator_id))));
$$;
grant execute on function public.razom_doc_shared(text) to anon, authenticated;

drop policy if exists "translator-docs shared read" on storage.objects;
create policy "translator-docs shared read" on storage.objects for select to anon, authenticated
  using (bucket_id = 'translator-docs' and public.razom_doc_shared(name));

-- Kontrolle:
--   select id, full_name, is_sworn, sworn_kind, sworn_court, sworn_status, verified_docs from public.profiles where role = 'translator';
--   select translator_id, kind, title, status, visibility from public.translator_documents order by created_at desc;
