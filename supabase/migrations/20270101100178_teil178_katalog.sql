-- Teil 178: Dolmetscher-Katalog für Kunden, persönliche Anfrage ohne Vorab-Einblick
--   1. platform_settings.client_catalog: Schalter (Start: aus), Kunden sehen den Reiter „Dolmetscher“ erst nach dem Einschalten
--   2. razom_client_catalog(): Karten des Katalogs, feste Liste öffentlicher Felder
--   3. razom_public_translators / razom_tr_public: ohne gelöschte Konten, ohne PLZ des Wohnorts
--   4. orders: Der gewählte Dolmetscher liest den Auftrag erst nach der Übernahme; vorher razom_direct_requests() mit PLZ und Ort
--   5. orders_a178_pick: gewählt werden können nur freigegebene Dolmetscher
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
do $$ begin
  if to_regprocedure('public.razom_page_prices(uuid)') is null or to_regprocedure('public.razom_default_tr()') is null then raise exception 'Teil 178: Teil 144 und 164 fehlen'; end if;
end $$;

-- ---------- 1. Schalter ----------
alter table public.platform_settings add column if not exists client_catalog boolean not null default false;
comment on column public.platform_settings.client_catalog is 'Teil 178: Kunden sehen den Reiter „Dolmetscher“ (Katalog)';

-- ---------- 2. Katalog ----------
-- Ausweise, Aufenthaltstitel und Steuerpapiere erscheinen nie im Katalog, auch wenn sie versehentlich freigegeben wurden
create or replace function public.razom_doc_personal(p_title text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_title, '') ~* '(reisepass|personalausweis|\mpass\M|passport|паспорт|aufenthalt|посвідк|внж|вид на жительство|führerschein|fuehrerschein|водительск|посвідчення водія|meldebescheinigung|steuer|налогов|податков|ust-?id|\miban\M)'
$$;
revoke all on function public.razom_doc_personal(text) from public;
grant execute on function public.razom_doc_personal(text) to anon, authenticated, service_role;

create or replace function public.razom_client_catalog() returns setof jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
      'id', p.id, 'display_name', p.full_name, 'avatar', j.p ->> 'avatar_base64', 'languages', j.p -> 'languages', 'city', p.city, 'bundesland', j.p ->> 'bundesland',
      'service_cities', j.p ->> 'service_cities', 'services', j.p ->> 'services', 'online_only', coalesce((j.p ->> 'online_only')::boolean, false), 'remote_available', j.p -> 'remote_available',
      'checked', true, 'sworn', sw.ok, 'sworn_kind', case when sw.ok then j.p ->> 'sworn_kind' end,
      'specs', to_jsonb(array_remove(array[
          case when 'beh' = any (sp.k) or sp.bio ~* 'jobcenter|джобцентр' then 'jobcenter' end,
          case when 'beh' = any (sp.k) or sp.bio ~* 'ausländerbeh|ausländeramt|миграционн|міграційн' then 'auslaender' end,
          case when 'med' = any (sp.k) or sp.bio ~* 'arzt|ärzt|medizin|klinik|krankenhaus|врач|лікар|медиц' then 'med' end,
          case when 'law' = any (sp.k) or sw.ok then 'court' end], null)),
      'rating', s.avg_rating, 'reviews', coalesce(s.reviews_count, 0),
      'availability', j.p ->> 'availability', 'away_until', j.p ->> 'away_until',
      'price', pr.j,
      'docs', coalesce((select jsonb_agg(jsonb_build_object('title', d.title, 'kind', d.kind) order by d.created_at desc) from public.translator_documents d
                where d.translator_id = p.id and d.status = 'approved' and d.visibility = 'public' and (d.valid_until is null or d.valid_until >= current_date)
                  and not public.razom_doc_personal(d.title)), '[]'::jsonb))
    from public.profiles p
    cross join lateral (select to_jsonb(p) as p) j
    left join public.razom_translator_stats(null) s on s.translator_id = p.id
    left join public.translator_pages g on g.owner_id = p.id
    cross join lateral (select coalesce(p.is_sworn, false) and p.sworn_status = 'approved' as ok) sw
    cross join lateral (select regexp_split_to_array(lower(coalesce(j.p ->> 'specializations', '')), '\s*,\s*') as k, concat_ws(' ', j.p ->> 'bio_de', j.p ->> 'bio_ua', j.p ->> 'bio_ru') as bio) sp
    -- Preis: Stundensatz, sonst Spanne der sichtbaren Leistungen. Wer die Preise auf seiner Seite ausblendet, zeigt sie auch hier nicht.
    cross join lateral (
      select case when (j.p ->> 'hourly_rate')::numeric > 0 then jsonb_build_object('hour', (j.p ->> 'hourly_rate')::numeric)
                  when g.published and not 'services_and_prices' = any (g.blocks) then null
                  else (select case when min(x.v) filter (where x.u = 'hour') is not null then jsonb_build_object('hour', min(x.v) filter (where x.u = 'hour'), 'hour_to', max(x.v) filter (where x.u = 'hour'))
                                    when count(*) > 0 then jsonb_build_object('from', min(x.v), 'to', max(x.v)) end
                          from (select (e ->> 'price')::numeric as v, e ->> 'unit' as u from jsonb_array_elements(public.razom_page_prices(p.id)) e
                                 where e ->> 'kind' = 'service' and (e ->> 'price')::numeric > 0) x) end as j) pr
   where auth.uid() is not null
     and p.role = 'translator' and coalesce(p.is_verified, false) and not coalesce(p.suspended, false) and p.erased_at is null
     and p.is_visible_in_catalog and not public.razom_blank(p.full_name) and p.id <> auth.uid()
   order by sw.ok desc, s.avg_rating desc nulls last, p.created_at
   limit 300
$$;
revoke all on function public.razom_client_catalog() from public, anon;
grant execute on function public.razom_client_catalog() to authenticated;

-- ---------- 3. Bestehende öffentliche Liste: ohne gelöschte Konten, PLZ des Wohnorts nur für den Admin ----------
do $$
declare d text := pg_get_functiondef('public.razom_public_translators(uuid)'::regprocedure); a text;
begin
  if position('Teil 178' in d) = 0 then
    a := 'where p.role = ''translator'' and coalesce(p.is_verified, false)';
    if position(a in d) = 0 then raise exception 'Teil 178: razom_public_translators unerwartet (Filter)'; end if;
    d := replace(d, a, a || ' and p.erased_at is null /* Teil 178 */');
    a := '|| jsonb_build_object(''avg_rating''';
    if position(a in d) = 0 then raise exception 'Teil 178: razom_public_translators unerwartet (Spalten)'; end if;
    d := replace(d, a, '- (case when public.razom_is_admin() then '''' else ''postal_code'' end) ' || a);
    execute d;
  end if;
end $$;

create or replace function public.razom_tr_public(p_tid uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = p_tid and p.role = 'translator' and p.erased_at is null
                   and coalesce(p.is_verified, false) and not coalesce(p.suspended, false));
$$;
grant execute on function public.razom_tr_public(uuid) to anon, authenticated;

-- ---------- 4. Persönliche Anfrage: Beschreibung, Straße, Name und Telefon erst nach der Übernahme ----------
-- Das Standard-Konto gehört zum Betreiber (Vertragspartner des Kunden) und liest seine Anfragen wie bisher.
create or replace function public.razom_is_operator() returns boolean
  language sql stable security definer set search_path = public as $$ select auth.uid() is not null and auth.uid()::text = public.razom_default_tr() $$;
revoke all on function public.razom_is_operator() from public, anon;
grant execute on function public.razom_is_operator() to authenticated, service_role;

drop policy if exists orders_party_select on public.orders;
drop policy if exists orders_party_update on public.orders;
do $$
declare me text := 'auth.uid()::text'; party text; chk text; c text;
begin
  chk := format('public.razom_is_admin() or client_id::text = %s or translator_id::text = %s', me, me);
  party := chk || format(' or (preferred_translator_id::text = %s and public.razom_is_operator())', me);
  foreach c in array array['dispatched_to_ids', 'assigned_translators'] loop
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'orders' and column_name = c) then
      party := party || format(' or position(%s in coalesce(%I::text, '''')) > 0', me, c);
    end if;
  end loop;
  execute format('create policy orders_party_select on public.orders for select to authenticated using (%s)', party);
  execute format('create policy orders_party_update on public.orders for update to authenticated using (%s) with check (%s or translator_id is null)', party, chk);
end $$;

-- Offene Anfragen an den Angemeldeten: Termin, Sprache, PLZ und Ort – sonst nichts (wie Teil 172). Unabhängig davon, ob die Börse offen ist.
create or replace function public.razom_direct_requests() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; o jsonb; addr text; w text;
begin
  if auth.uid() is null or not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'translator' and p.erased_at is null and not coalesce(p.suspended, false)) then return; end if;
  for r in select to_jsonb(x) j from public.orders x
            where x.translator_id is null and x.client_id is distinct from auth.uid()
              and ((x.status = 'offen' and x.direct_request and x.preferred_translator_id::text = auth.uid()::text)
                or (x.status = 'awaiting_prepayment' and x.prepay_translator_id = auth.uid()))
            order by x.created_at desc nulls last limit 100 loop
    addr := btrim(coalesce(r.j ->> 'event_address', ''));
    if addr <> '' and addr !~* '^(remote|nach absprache)' then
      addr := coalesce(substring(addr from '\m\d{5}\s+[^,]+$'), nullif(btrim(coalesce(r.j -> 'estimate_breakdown' ->> 'city', '')), ''), '');
    end if;
    foreach w in array regexp_split_to_array(coalesce(r.j ->> 'client_name', ''), '[^[:alpha:]]+') loop
      if length(w) >= 3 then addr := regexp_replace(addr, w, '…', 'gi'); end if;
    end loop;
    select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) into o from jsonb_each(r.j) e(k, v)
     where e.k in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'pages_count', 'count_unit', 'requires_sworn',
                   'is_urgent', 'agreed_price', 'duration_minutes', 'required_translators_count', 'team_parent_id', 'is_b2b', 'preferred_translator_id', 'direct_request',
                   'prepay_until', 'prepay_amount');
    return next o || jsonb_build_object('event_address', addr, 'description', '', 'direct_view', true);
  end loop;
end $$;
revoke all on function public.razom_direct_requests() from public, anon;
grant execute on function public.razom_direct_requests() to authenticated;

-- ---------- 5. Auswahl prüfen (Name vor orders_b144_direct): sonst geht die Anfrage wie eine allgemeine an RAZOM ----------
create or replace function public.orders_a178_pick() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() or new.preferred_translator_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.preferred_translator_id is not distinct from old.preferred_translator_id then return new; end if;
  if new.preferred_translator_id::text is distinct from public.razom_default_tr() and not public.razom_tr_public(new.preferred_translator_id::text::uuid) then
    new.preferred_translator_id := null; new.direct_request := false;
  end if;
  return new;
end $$;
revoke all on function public.orders_a178_pick() from public, anon, authenticated;
drop trigger if exists orders_a178_pick on public.orders;
create trigger orders_a178_pick before insert or update on public.orders for each row execute function public.orders_a178_pick();

notify pgrst, 'reload schema';
