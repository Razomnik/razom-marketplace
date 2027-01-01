-- RAZOM · Teil 212: „Kunden zeigen“ je Nachweis.
--   1. razom_doc_open(): EINE Regel, wann ein fremder Nachweis sichtbar ist, für die Liste (razom_shared_docs) und für die Datei im
--      Storage (razom_doc_shared). Bisher kannte die Datei-Regel weder Ablaufdatum noch Ausweise noch „im Profil ausgeblendet“.
--   2. Urkunde und Diplom aus dem Profil (profiles.sworn_doc_base64 / diploma_doc_base64) lassen sich ebenfalls zeigen: razom_doc_show()
--      legt dafür einen Verweis in translator_documents an (profile_slot). Ohne diesen Verweis sieht die Datei nur RAZOM.
--      Wird die Datei ersetzt oder entfernt, entfällt der Verweis; die neue Datei ist wieder aus.
--   3. Der Schalter am Dokument ersetzt die Gruppenschalter aus Teil 182: was dort ausgeblendet war, wird am Dokument ausgeblendet.
-- Gelöscht wird nichts.

alter table public.profiles add column if not exists sworn_doc_base64 text, add column if not exists diploma_doc_base64 text;   -- im Betrieb schon vorhanden
alter table public.translator_documents add column if not exists profile_slot text;
do $$ begin
  alter table public.translator_documents add constraint translator_documents_slot_chk check (profile_slot is null or profile_slot in ('sworn', 'diploma'));
exception when duplicate_object then null; end $$;
create unique index if not exists translator_documents_slot_uq on public.translator_documents (translator_id, profile_slot) where profile_slot is not null;

-- ---------- 1. Eine Regel ----------
create or replace function public.razom_doc_open(p_id uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.translator_documents d
    where d.id = p_id and d.status = 'approved' and public.razom_tr_public(d.translator_id)
      and (d.valid_until is null or d.valid_until >= (now() at time zone 'Europe/Berlin')::date)
      and not public.razom_doc_personal(d.title)
      and ((d.visibility = 'public' and public.razom_pref_show(d.translator_id, public.razom_doc_group(d.kind, d.title)))
           or (d.visibility = 'after_offer' and auth.uid() is not null and public.razom_doc_client_ok(d.translator_id))))
$$;
revoke all on function public.razom_doc_open(uuid) from public, anon, authenticated;

create or replace function public.razom_shared_docs(p_id uuid)
  returns table (id uuid, translator_id uuid, kind text, title text, mime text, size_bytes int, status text, visibility text, valid_until date, storage_path text, created_at timestamptz)
  language sql stable security definer set search_path = public as $$
  select d.id, d.translator_id, d.kind, d.title, d.mime, d.size_bytes, d.status, d.visibility, d.valid_until, d.storage_path, d.created_at
    from public.translator_documents d
   where d.translator_id = p_id and d.status = 'approved'
     and (public.razom_doc_open(d.id)
          or (d.visibility in ('public', 'after_offer') and auth.uid() is not null and (p_id = auth.uid() or public.razom_is_admin())))
   order by d.created_at desc
$$;
revoke all on function public.razom_shared_docs(uuid) from public;
grant execute on function public.razom_shared_docs(uuid) to anon, authenticated;

create or replace function public.razom_doc_shared(p_path text) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.translator_documents d where d.storage_path = p_path
                   and split_part(d.storage_path, '/', 1) = d.translator_id::text and public.razom_doc_open(d.id))
$$;
grant execute on function public.razom_doc_shared(text) to anon, authenticated;

-- ---------- 2. Urkunde und Diplom aus dem Profil ----------
create or replace function public.razom_doc_show(p_slot text, p_vis text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); p public.profiles; m text[]; r public.translator_documents;
begin
  if me is null then raise exception 'RAZOM_DOC:access'; end if;
  if p_slot is null or p_slot not in ('sworn', 'diploma') or p_vis is null or p_vis not in ('hidden', 'after_offer', 'public') then raise exception 'RAZOM_DOC:value'; end if;
  select * into p from public.profiles where id = me for update;
  if p.id is null or p.role <> 'translator' then raise exception 'RAZOM_DOC:access'; end if;
  if p_vis = 'hidden' then
    delete from public.translator_documents where translator_id = me and profile_slot = p_slot;
    return jsonb_build_object('ok', true, 'doc', null);
  end if;
  m := regexp_match(coalesce(case p_slot when 'sworn' then p.sworn_doc_base64 else p.diploma_doc_base64 end, ''), '^storage:([0-9A-Za-z-]+/nw-[0-9A-Za-z-]+\.(pdf|jpg))#(\d{1,8})$');
  if m is null or split_part(m[1], '/', 1) <> me::text then return jsonb_build_object('ok', false, 'reason', 'file'); end if;
  update public.translator_documents set visibility = p_vis where translator_id = me and profile_slot = p_slot and storage_path = m[1] returning * into r;
  if r.id is null then
    delete from public.translator_documents where translator_id = me and profile_slot = p_slot;
    insert into public.translator_documents (translator_id, kind, title, storage_path, mime, size_bytes, status, visibility, profile_slot)
      values (me, p_slot, case p_slot when 'sworn' then 'Beeidigungsurkunde' else 'Diplom' end, m[1], case m[2] when 'pdf' then 'application/pdf' else 'image/jpeg' end, m[3]::int, 'pending', p_vis, p_slot)
      returning * into r;
  end if;
  return jsonb_build_object('ok', true, 'doc', jsonb_build_object('id', r.id, 'status', r.status, 'visibility', r.visibility));
end $$;
revoke all on function public.razom_doc_show(text, text) from public, anon;
grant execute on function public.razom_doc_show(text, text) to authenticated;

create or replace function public.profiles_b212_docs() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.sworn_doc_base64 is distinct from old.sworn_doc_base64 then delete from public.translator_documents where translator_id = new.id and profile_slot = 'sworn'; end if;
  if new.diploma_doc_base64 is distinct from old.diploma_doc_base64 then delete from public.translator_documents where translator_id = new.id and profile_slot = 'diploma'; end if;
  return null;
end $$;
revoke all on function public.profiles_b212_docs() from public, anon, authenticated;
drop trigger if exists profiles_b212_docs on public.profiles;
create trigger profiles_b212_docs after update on public.profiles for each row
  when (new.sworn_doc_base64 is distinct from old.sworn_doc_base64 or new.diploma_doc_base64 is distinct from old.diploma_doc_base64)
  execute function public.profiles_b212_docs();

-- ---------- 3. Gruppenschalter (Teil 182) gehen im Schalter am Dokument auf ----------
update public.translator_documents d set visibility = 'hidden'
 where d.visibility = 'public' and not public.razom_pref_show(d.translator_id, public.razom_doc_group(d.kind, d.title));
update public.user_preferences u set translator = u.translator || jsonb_build_object('show', (u.translator -> 'show') || '{"cert": true, "thanks": true, "volunteer": true}'::jsonb)
 where jsonb_typeof(u.translator -> 'show') = 'object'
   and (u.translator -> 'show' @> '{"cert": false}' or u.translator -> 'show' @> '{"thanks": false}' or u.translator -> 'show' @> '{"volunteer": false}');
