-- =====================================================================================================
-- RAZOM · Teil 164: persönliche Seiten der Dolmetscher
--   translator_pages      Design, Überschrift, Art, Reihenfolge der Blöcke, Fragen und Antworten, Kurztext je Sprache
--   razom_page_get        Seite lesen: öffentlich nur, wenn sie eingeschaltet und das Konto geprüft ist
--   razom_page_save       Seite speichern: Inhaber selbst, Admin für jeden Dolmetscher
--   razom_page_summaries  Kurztexte für die Liste der Dolmetscher
-- Foto, „Über mich“, Sprachen, Bewertungen und Nachweise kommen unverändert aus dem Profil, Preise aus
-- translator_prices / translator_services (Teil 147/148). Hier wird davon nichts doppelt gespeichert.
-- Kann mehrmals ausgeführt werden.
-- =====================================================================================================

-- ---------- 1. Textprüfung ----------
-- Kontakte gehören nicht auf die Seite (gleiche Muster wie l51Mask in der App, dazu Namen von Messengern).
create or replace function public.razom_page_contact(p text) returns boolean
  language sql immutable set search_path = public as $$
  select coalesce(p, '') ~* '[a-z0-9._%+-]+\s*(@|\(at\)|\[at\]|\{at\})\s*[a-z0-9-]+\s*(\.|\(dot\)|\[dot\]|\(punkt\))\s*[a-z]{2,}'
      or coalesce(p, '') ~* '(https?://|www\.)\S'
      or coalesce(p, '') ~* '\y(t\.me|wa\.me|m\.me|signal\.me|viber\.click)\y'
      or coalesce(p, '') ~* '[a-z0-9-]{2,}\.(de|com|net|org|eu|ua|ru|info|io|me|app|biz|online|site|ly)\y'
      or coalesce(p, '') ~ '(\+|\y0)\d?([\s()/-]*\d){6,}'
      or coalesce(p, '') ~ '(^|\s)@[A-Za-z0-9_]{4,}'
      or coalesce(p, '') ~* '(whats\s?app|viber|telegram|instagram|facebook|ватсап|вотсап|вацап|вайбер|вайбэр|телеграм|инстаграм|інстаграм|фейсбук)'
$$;
-- „beeidigt“ darf nur stehen, wenn RAZOM den Nachweis bestätigt hat
create or replace function public.razom_page_sworn(p text) returns boolean
  language sql immutable set search_path = public as $$
  select coalesce(p, '') ~* '(beeidigt|vereidigt|ermächtigt|sworn|присяжн)'
$$;
revoke all on function public.razom_page_contact(text), public.razom_page_sworn(text) from public, anon, authenticated;

-- ---------- 2. Tabelle ----------
create table if not exists public.translator_pages (
  owner_id    uuid primary key references auth.users (id) on delete cascade,
  published   boolean not null default false,
  preset      text not null default 'clean_light' check (preset in ('minimal_dark', 'clean_light', 'warm_trust', 'official_pro')),
  style       text not null default 'friendly' check (style in ('friendly', 'formal', 'fast_practical')),
  -- sichtbare Blöcke in Reihenfolge; „hero“ steht immer zuerst und fehlt hier. Was fehlt, ist ausgeblendet.
  blocks      text[] not null default '{services_and_prices,reviews,credentials,faq}'
              check (blocks <@ '{services_and_prices,reviews,credentials,faq}'::text[] and cardinality(blocks) <= 4),
  -- { de | uk | ru: { headline, subheadline, summary, faq: [{ q, a }] } }
  texts       jsonb not null default '{}' check (jsonb_typeof(texts) = 'object' and length(texts::text) <= 24000),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
alter table public.translator_pages enable row level security;
drop policy if exists translator_pages_t164_read on public.translator_pages;
create policy translator_pages_t164_read on public.translator_pages for select to authenticated using (owner_id = auth.uid() or public.razom_is_admin());
revoke all on public.translator_pages from public, anon, authenticated;
grant select on public.translator_pages to authenticated;   -- geschrieben wird nur über razom_page_save

-- ---------- 3. Speichern ----------
-- p: { published, preset, style, blocks: [...], texts: { de: { headline, subheadline, summary, faq: [{ q, a }] }, uk, ru } }
-- Fehler: RAZOM_PAGE:auth | access | invalid | long:<Feld>:<Sprache> | contact:<Feld>:<Sprache> | sworn:<Feld>:<Sprache>
create or replace function public.razom_page_save(p jsonb, p_owner uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := coalesce(p_owner, auth.uid()); o public.profiles; l text; f text; v text; x jsonb; t jsonb; q jsonb; out jsonb := '{}'; fq jsonb; b text[]; sworn boolean;
begin
  if auth.uid() is null then raise exception 'RAZOM_PAGE:auth'; end if;
  if uid <> auth.uid() and not public.razom_is_admin() then raise exception 'RAZOM_PAGE:access'; end if;
  select * into o from public.profiles where id = uid;
  if o.role is distinct from 'translator' or o.erased_at is not null then raise exception 'RAZOM_PAGE:access'; end if;
  if p is null or jsonb_typeof(p) <> 'object' or length(p::text) > 40000 or jsonb_typeof(coalesce(p -> 'texts', '{}')) <> 'object' then raise exception 'RAZOM_PAGE:invalid'; end if;
  if coalesce(p ->> 'preset', '') not in ('minimal_dark', 'clean_light', 'warm_trust', 'official_pro') or coalesce(p ->> 'style', '') not in ('friendly', 'formal', 'fast_practical')
     or jsonb_typeof(p -> 'blocks') is distinct from 'array' or jsonb_typeof(p -> 'published') is distinct from 'boolean' then raise exception 'RAZOM_PAGE:invalid'; end if;
  select coalesce(array_agg(e order by n), '{}') into b from jsonb_array_elements_text(p -> 'blocks') with ordinality as z(e, n);
  if not b <@ '{services_and_prices,reviews,credentials,faq}'::text[] or cardinality(b) <> (select count(distinct e) from unnest(b) e) then raise exception 'RAZOM_PAGE:invalid'; end if;
  sworn := coalesce(o.is_sworn, false) and o.sworn_status = 'approved';

  foreach l in array '{de,uk,ru}'::text[] loop
    x := coalesce(p -> 'texts' -> l, '{}'); if jsonb_typeof(x) <> 'object' then raise exception 'RAZOM_PAGE:invalid'; end if;
    t := '{}';
    foreach f in array '{headline,subheadline,summary}'::text[] loop
      v := btrim(regexp_replace(coalesce(x ->> f, ''), '\s+', ' ', 'g')); continue when v = '';
      if char_length(v) > (case f when 'headline' then 70 when 'subheadline' then 140 else 150 end) then raise exception 'RAZOM_PAGE:long:%:%', f, l; end if;
      if public.razom_page_contact(v) then raise exception 'RAZOM_PAGE:contact:%:%', f, l; end if;
      if not sworn and public.razom_page_sworn(v) then raise exception 'RAZOM_PAGE:sworn:%:%', f, l; end if;
      t := t || jsonb_build_object(f, v);
    end loop;
    fq := '[]';
    if x ? 'faq' then
      if jsonb_typeof(x -> 'faq') <> 'array' or jsonb_array_length(x -> 'faq') > 6 then raise exception 'RAZOM_PAGE:invalid'; end if;
      for q in select value from jsonb_array_elements(x -> 'faq') loop
        if jsonb_typeof(q) <> 'object' then raise exception 'RAZOM_PAGE:invalid'; end if;
        q := jsonb_build_object('q', btrim(regexp_replace(coalesce(q ->> 'q', ''), '\s+', ' ', 'g')), 'a', btrim(coalesce(q ->> 'a', '')));
        continue when q ->> 'q' = '' and q ->> 'a' = '';
        if q ->> 'q' = '' or q ->> 'a' = '' then raise exception 'RAZOM_PAGE:invalid'; end if;
        if char_length(q ->> 'q') > 120 or char_length(q ->> 'a') > 500 then raise exception 'RAZOM_PAGE:long:faq:%', l; end if;
        if public.razom_page_contact(q ->> 'q') or public.razom_page_contact(q ->> 'a') then raise exception 'RAZOM_PAGE:contact:faq:%', l; end if;
        if not sworn and public.razom_page_sworn((q ->> 'q') || ' ' || (q ->> 'a')) then raise exception 'RAZOM_PAGE:sworn:faq:%', l; end if;
        fq := fq || q;
      end loop;
    end if;
    if fq <> '[]' then t := t || jsonb_build_object('faq', fq); end if;
    if t <> '{}' then out := out || jsonb_build_object(l, t); end if;
  end loop;

  insert into public.translator_pages as g (owner_id, published, preset, style, blocks, texts)
    values (uid, (p ->> 'published')::boolean, p ->> 'preset', p ->> 'style', b, out)
    on conflict (owner_id) do update set published = excluded.published, preset = excluded.preset, style = excluded.style, blocks = excluded.blocks, texts = excluded.texts, updated_at = now();
  return public.razom_page_get(uid);
end $$;

-- ---------- 4. Lesen ----------
-- Nur Preise, die der Dolmetscher selbst eingetragen hat. Für das Standard-Konto von RAZOM gilt die für Kunden sichtbare Preisliste.
create or replace function public.razom_page_prices(p_id uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  with d as (select exists (select 1 from public.platform_settings s where s.default_translator_id = p_id::text) as def)
  select coalesce(jsonb_agg(to_jsonb(r) - 'o' - 'k' order by r.o, r.k), '[]') from (
    select coalesce(nullif(l.title_de, ''), l.name_de) as de, l.name_uk as uk, l.name_ru as ru, coalesce(x.price, l.price) as price, l.unit, l.item_type as kind,
           (x.price is null and l.from_price) as from_price, case when d.def then l.note_de else '' end as note_de, case when d.def then l.note_uk else '' end as note_uk,
           case when d.def then l.note_ru else '' end as note_ru, l.sort as o, l.key as k
      from d cross join public.price_list l left join public.translator_prices x on x.price_key = l.key and x.owner_id = p_id
     where l.active and l.item_type in ('service', 'surcharge') and l.unit <> 'percent' and not coalesce(x.hidden, false)
       and (x.price is not null or (d.def and l.client_visible))
    union all
    select s.title, s.title, s.title, s.price, s.unit, s.item_type, false, '', '', '', 1000 + s.sort_order, s.id::text
      from public.translator_services s
     where s.owner_id = p_id and s.active and s.item_type in ('service', 'surcharge') and s.unit <> 'percent'
       and not public.razom_page_contact(s.title)
    order by o, k limit 60) r
$$;
revoke all on function public.razom_page_prices(uuid) from public, anon, authenticated;

-- Fremde bekommen null, solange die Seite aus ist. Inhaber und Admin sehen auch den Entwurf (own = true).
create or replace function public.razom_page_get(p_id uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare g public.translator_pages; o public.profiles; own boolean; tx jsonb;
begin
  if p_id is null then return null; end if;
  select * into o from public.profiles where id = p_id;
  if o.role is distinct from 'translator' or o.erased_at is not null then return null; end if;
  own := coalesce(auth.uid() = p_id, false) or public.razom_is_admin();
  select * into g from public.translator_pages where owner_id = p_id;
  if not own and (not coalesce(g.published, false) or not coalesce(o.is_verified, false) or coalesce(o.suspended, false)) then return null; end if;
  tx := coalesce(g.texts, '{}');
  -- Nachweis inzwischen entzogen: Texte mit „beeidigt“ nicht mehr öffentlich zeigen
  if not own and not (coalesce(o.is_sworn, false) and o.sworn_status = 'approved') and public.razom_page_sworn(tx::text) then tx := '{}'; end if;
  return jsonb_build_object('id', p_id, 'exists', g.owner_id is not null, 'published', coalesce(g.published, false), 'preset', coalesce(g.preset, 'clean_light'), 'style', coalesce(g.style, 'friendly'),
    'blocks', to_jsonb(coalesce(g.blocks, '{services_and_prices,reviews,credentials,faq}'::text[])), 'texts', tx,
    'prices', case when own or 'services_and_prices' = any (g.blocks) then public.razom_page_prices(p_id) else '[]'::jsonb end) || case when own then '{"own": true}'::jsonb else '{}'::jsonb end;
end $$;

-- Kurztexte für die Liste: { <id>: { de, uk, ru } }, nur eingeschaltete Seiten geprüfter und sichtbarer Dolmetscher
create or replace function public.razom_page_summaries() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(g.owner_id, jsonb_strip_nulls(jsonb_build_object('de', g.texts -> 'de' -> 'summary', 'uk', g.texts -> 'uk' -> 'summary', 'ru', g.texts -> 'ru' -> 'summary'))), '{}')
    from public.translator_pages g join public.profiles p on p.id = g.owner_id
   where g.published and p.role = 'translator' and coalesce(p.is_verified, false) and not coalesce(p.suspended, false) and p.is_visible_in_catalog and p.erased_at is null
     and jsonb_path_exists(g.texts, '$.*.summary')
     and ((coalesce(p.is_sworn, false) and p.sworn_status = 'approved') or not public.razom_page_sworn(g.texts::text))
$$;
revoke all on function public.razom_page_save(jsonb, uuid), public.razom_page_get(uuid), public.razom_page_summaries() from public, anon, authenticated;
grant execute on function public.razom_page_save(jsonb, uuid) to authenticated;
grant execute on function public.razom_page_get(uuid), public.razom_page_summaries() to anon, authenticated;

-- ---------- 5. Konto gelöscht: die Seite geht mit ----------
create or replace function public.profiles_zz164_erased() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then delete from public.translator_pages where owner_id = new.id; end if;
  return null;
end $$;
revoke all on function public.profiles_zz164_erased() from public, anon, authenticated;
drop trigger if exists profiles_zz164_erased on public.profiles;
create trigger profiles_zz164_erased after update on public.profiles for each row execute function public.profiles_zz164_erased();

-- ---------- 6. Datenkopie (Art. 15 DSGVO) mit der eigenen Seite, sonst wie Teil 148 ----------
create or replace function public.razom_settings_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; s text := auth.uid()::text; tr jsonb;
begin
  r := public.razom_my_data_export();
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  select coalesce(jsonb_agg((select jsonb_object_agg(e.key, e.value) from jsonb_each(o.v) e
           where e.key in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'agreed_price', 'payment_status',
                           'duration_minutes', 'actual_duration_minutes', 'billed_minutes', 'delivery_mode', 'billing_snapshot'))), '[]'::jsonb) into tr
    from jsonb_array_elements(public.razom_rows('orders', 'translator_id::text = $1', s)) as o(v);
  return jsonb_set(r, '{data}', (r -> 'data') || jsonb_build_object(
    'orders_as_translator', tr,
    'billing_profile', (select to_jsonb(b) from public.translator_billing_profiles b where b.user_id = auth.uid()),
    'own_page', (select to_jsonb(g) from public.translator_pages g where g.owner_id = auth.uid()),   -- Teil 164
    'own_services', public.razom_rows('translator_services', 'owner_id::text = $1', s),   -- Teil 148
    'own_prices', public.razom_rows('translator_prices', 'owner_id::text = $1', s),
    'offers', public.razom_rows('offers', 'translator_id::text = $1', s),
    'translator_documents', public.razom_rows('translator_documents', 'translator_id::text = $1', s, array['reviewed_by']),
    'invoices_issued', public.razom_rows('invoices', 'issuer_id::text = $1', s, array['render', 'app_meta', 'prev_sha256', 'chain_sha256', 'content_sha256'])));
end $$;
revoke all on function public.razom_settings_export() from public, anon;
grant execute on function public.razom_settings_export() to authenticated;

notify pgrst, 'reload schema';
