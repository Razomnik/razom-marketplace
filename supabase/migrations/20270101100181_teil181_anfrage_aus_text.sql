-- =====================================================================================
-- RAZOM · Teil 181: Anfragen aus freiem Text – feste Struktur, Sprachen aus den Einstellungen, vor der Übernahme nur der Ort
--   1. platform_settings.intake_languages: Sprachen, die Kunden wählen können (Start: Ukrainisch, Russisch; jeweils ↔ Deutsch)
--   2. order_intakes: Übersicht je Auftrag (Richtung, Kategorie, Format, Dringlichkeit, was noch fehlt). Kein Freitext, keine Anschrift:
--      die volle Adresse steht nur in orders.event_address und wird mit dem Auftrag gelöscht bzw. anonymisiert.
--   3. razom_order_intake(p_order): vereinbartes Format; private_address erst für den Dolmetscher, der übernommen hat (sonst nur Kunde und Admin)
--   4. Börse und persönliche Anfragen: vor der Übernahme nur der Ort, ohne PLZ (platform_settings.show_full_address wirkt nicht mehr)
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================

-- ---------- 1. Sprachen ----------
alter table public.platform_settings add column if not exists intake_languages text[] not null default array['Ukrainisch', 'Russisch'];
comment on column public.platform_settings.intake_languages is 'Teil 181: Sprachen für Kundenanfragen, jeweils in beide Richtungen mit Deutsch';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'platform_settings_t181_langs') then
    alter table public.platform_settings add constraint platform_settings_t181_langs check (cardinality(intake_languages) between 1 and 40);
  end if;
end $$;

-- Name (orders.language) → ISO 639-1; unbekannte Sprachen behalten ihren Namen
create or replace function public.razom_lang_code(p text) returns text language sql immutable set search_path = public as $$
  select coalesce((select c from (values ('Deutsch','de'),('Ukrainisch','uk'),('Russisch','ru'),('Englisch','en'),('Arabisch','ar'),('Türkisch','tr'),('Polnisch','pl'),('Rumänisch','ro'),('Persisch','fa'),
    ('Französisch','fr'),('Spanisch','es'),('Italienisch','it'),('Bulgarisch','bg'),('Ungarisch','hu'),('Albanisch','sq'),('Kurdisch','ku'),('Georgisch','ka')) v(n, c) where v.n = btrim(p)), nullif(btrim(p), ''))
$$;

-- ---------- 2. Ort ohne Straße, Hausnummer und PLZ ----------
create or replace function public.razom_city_public(p_address text, p_city text default '') returns text
  language plpgsql immutable set search_path = public as $$
declare a text := btrim(coalesce(p_address, '')); c text;
begin
  if a ~* '^(remote|nach absprache)' and a !~ '\d{5}' then return a; end if;
  c := coalesce((regexp_match(a, '(?:^|[^0-9])\d{5}\s+([^,]+)'))[1], (regexp_match(coalesce(p_city, ''), '(?:^|[^0-9])\d{5}\s+([^,]+)'))[1], split_part(coalesce(p_city, ''), ',', 1));
  c := regexp_replace(c, '\s+\S*(straße|strasse|str\.|str|weg|platz|allee|gasse)(\s.*)?$', '', 'i');   -- Straße im falschen Feld
  c := left(btrim(regexp_replace(c, '\s*\d.*$', ''), ' -–,.'), 60);
  return case when c ~* '^\S*(straße|strasse|str|allee|gasse|platz|weg)$' then '' else c end;
end $$;

-- ---------- 3. Struktur ----------
create table if not exists public.order_intakes (
  order_id          text primary key,
  source            text not null default 'form' check (source in ('form', 'text', 'ai')),
  source_language   text,
  target_language   text,
  category          text not null default 'sonst' check (category in ('arzt', 'behoerde', 'schule', 'gericht', 'bank', 'sonst')),
  format            text not null default 'in_person' check (format in ('in_person', 'phone', 'video', 'document')),
  urgency           text not null default 'normal' check (urgency in ('normal', 'urgent')),
  city_public       text not null default '',
  short_title       text not null default '',
  missing_fields    text[] not null default '{}',
  follow_up_question jsonb not null default '{}',
  updated_at        timestamptz not null default now()
);
alter table public.order_intakes enable row level security;
drop policy if exists order_intakes_t181_read on public.order_intakes;
create policy order_intakes_t181_read on public.order_intakes for select to authenticated using (public.razom_is_admin()
  or exists (select 1 from public.orders o where o.id::text = order_intakes.order_id and o.client_id::text = auth.uid()::text));
revoke all on public.order_intakes from public, anon, authenticated;
grant select on public.order_intakes to authenticated;

-- Titel für Dolmetscher: nur aus dieser Liste, nie aus dem Text des Kunden. Arzttermine bekommen den neutralen Titel.
create or replace function public.razom_intake_title(p_format text, p_category text) returns text language sql immutable set search_path = public as $$
  select case p_format
    when 'document' then 'Unterlagen übersetzen'
    when 'phone' then case p_category when 'behoerde' then 'Telefonat mit einer Behörde' when 'schule' then 'Telefonat mit Schule oder Kita' when 'bank' then 'Telefonat mit Bank oder Versicherung' else 'Telefonat dolmetschen' end
    else case p_category when 'behoerde' then 'Termin bei einer Behörde' when 'schule' then 'Gespräch in Schule oder Kita' when 'gericht' then 'Termin bei Gericht oder Notar'
              when 'bank' then 'Termin bei Bank oder Versicherung' else 'Begleitung zu einem Termin' end end
$$;
create or replace function public.razom_intake_question(p_field text) returns jsonb language sql immutable set search_path = public as $$
  select case p_field
    when 'date' then '{"de":"An welchem Tag brauchen Sie Hilfe?","uk":"На який день потрібна допомога?","ru":"На какой день нужна помощь?"}'::jsonb
    when 'time' then '{"de":"Um wie viel Uhr ist der Termin?","uk":"О котрій годині зустріч?","ru":"Во сколько встреча?"}'::jsonb
    when 'city' then '{"de":"In welcher Stadt findet der Termin statt?","uk":"У якому місті буде зустріч?","ru":"В каком городе будет встреча?"}'::jsonb
    when 'language' then '{"de":"Welche Sprache brauchen Sie neben Deutsch?","uk":"Яка мова потрібна, крім німецької?","ru":"Какой язык нужен, кроме немецкого?"}'::jsonb
    else '{}'::jsonb end
$$;

create or replace function public.razom_intake_build(j jsonb) returns void language plpgsql security definer set search_path = public as $$
declare f text; city text; m text[]; code text := public.razom_lang_code(j ->> 'language'); d date := public.razom_date(j ->> 'order_date'); cat text;
begin
  f := case coalesce(j ->> 'service_type', '') when 'oral_phone' then 'phone' when 'oral_video' then 'video' when 'written_doc' then 'document' else 'in_person' end;
  cat := case when j ->> 'category_key' in ('arzt', 'behoerde', 'schule', 'gericht', 'bank') then j ->> 'category_key' else 'sonst' end;
  city := case when f = 'in_person' then public.razom_city_public(j ->> 'event_address', j -> 'estimate_breakdown' ->> 'city') else '' end;
  if city ~* '^(remote|nach absprache)' then city := ''; end if;
  m := array_remove(array[case when code is null then 'language' end, case when d is null then 'date' end,
         case when f <> 'document' and coalesce(j ->> 'event_time', '') = '' then 'time' end, case when f = 'in_person' and city = '' then 'city' end], null);
  insert into public.order_intakes as i (order_id, source_language, target_language, category, format, urgency, city_public, short_title, missing_fields, follow_up_question)
  values (j ->> 'id', code, 'de', cat, f, case when coalesce((j ->> 'is_urgent')::boolean, false) or d <= (now() at time zone 'Europe/Berlin')::date + 1 then 'urgent' else 'normal' end,
          city, public.razom_intake_title(f, cat), m, public.razom_intake_question(m[1]))
  on conflict (order_id) do update set category = excluded.category, format = excluded.format, urgency = excluded.urgency, city_public = excluded.city_public, short_title = excluded.short_title,
    missing_fields = excluded.missing_fields, follow_up_question = excluded.follow_up_question, updated_at = now(),
    -- geänderte Sprache: Richtung behalten, nur die andere Sprache tauschen
    source_language = case when i.source_language = 'de' then 'de' else excluded.source_language end,
    target_language = case when i.source_language = 'de' then excluded.source_language else 'de' end;
end $$;
revoke all on function public.razom_intake_build(jsonb) from public, anon, authenticated;

create or replace function public.orders_zz181_intake() returns trigger language plpgsql security definer set search_path = public as $$
declare k text[] := array['language', 'service_type', 'event_address', 'order_date', 'event_time', 'category_key', 'is_urgent', 'estimate_breakdown'];
begin
  begin   -- die Übersicht darf nie einen Auftrag verhindern
    if tg_op = 'DELETE' then delete from public.order_intakes where order_id = old.id::text; return null; end if;
    if tg_op = 'INSERT' or exists (select 1 from unnest(k) x where to_jsonb(new) ->> x is distinct from to_jsonb(old) ->> x) then perform public.razom_intake_build(to_jsonb(new)); end if;
  exception when others then raise warning 'Teil 181: %', sqlerrm; end;
  return null;
end $$;
revoke all on function public.orders_zz181_intake() from public, anon, authenticated;
drop trigger if exists orders_zz181_intake on public.orders;
create trigger orders_zz181_intake after insert or update or delete on public.orders for each row execute function public.orders_zz181_intake();

-- Richtung und Herkunft kommen aus dem Text des Kunden; alles andere rechnet der Server
create or replace function public.razom_intake_set(p_order text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.orders; code text; s text := lower(coalesce(p ->> 'source_language', '')); g text := lower(coalesce(p ->> 'target_language', ''));
begin
  select * into o from public.orders where id::text = p_order and (client_id::text = auth.uid()::text or public.razom_is_admin());
  if auth.uid() is null or o.id is null then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  code := lower(public.razom_lang_code(o.language));
  if not ((s = 'de' and g = code) or (s = code and g = 'de')) then return jsonb_build_object('ok', false, 'reason', 'language'); end if;
  update public.order_intakes set source_language = s, target_language = g, source = case when p ->> 'source' in ('text', 'ai') then p ->> 'source' else 'form' end, updated_at = now() where order_id = o.id::text;
  return jsonb_build_object('ok', found);
end $$;

-- Vereinbartes Format. Straße, Hausnummer und PLZ nur für Kunde, Admin und den Dolmetscher, der übernommen hat.
create or replace function public.razom_order_intake(p_order text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare o public.orders; i public.order_intakes; full_view boolean; m text[]; r jsonb;
begin
  if auth.uid() is null then return null; end if;
  select * into o from public.orders where id::text = p_order; select * into i from public.order_intakes where order_id = p_order;
  if o.id is null or i.order_id is null then return null; end if;
  full_view := public.razom_is_admin() or o.client_id::text = auth.uid()::text or (o.translator_id::text = auth.uid()::text and o.status not in ('offen', 'awaiting_prepayment', 'storniert'));
  if not full_view and not (exists (select 1 from public.razom_direct_requests() x where x ->> 'id' = p_order) or exists (select 1 from public.razom_market_orders() x where x ->> 'id' = p_order)) then return null; end if;
  r := jsonb_build_object('order_id', o.id, 'source_language', i.source_language, 'target_language', i.target_language, 'category', case when full_view or i.category <> 'arzt' then i.category else 'sonst' end,
    'format', i.format, 'date', nullif(o.order_date, ''), 'time', nullif(left(o.event_time, 5), ''), 'urgency', i.urgency, 'city_public', i.city_public, 'short_title_for_translator', i.short_title,
    'missing_fields', to_jsonb(i.missing_fields), 'follow_up_question', i.follow_up_question, 'private_address', null);
  if full_view and i.format = 'in_person' then
    m := regexp_match(coalesce(o.event_address, ''), '^(?:(.*?)\s+(\d+\s?[a-zA-Z]?(?:[-/]\d+[a-zA-Z]?)?),\s*)?(\d{5})\s+([^,]+)');
    r := r || jsonb_build_object('private_address', jsonb_build_object('street', m[1], 'house_number', m[2], 'postal_code', m[3], 'city', coalesce(btrim(m[4]), i.city_public), 'full', nullif(o.event_address, '')));
  end if;
  return r;
end $$;
revoke all on function public.razom_lang_code(text), public.razom_city_public(text, text), public.razom_intake_title(text, text), public.razom_intake_question(text) from public, anon;
grant execute on function public.razom_lang_code(text), public.razom_city_public(text, text) to authenticated, service_role;
revoke all on function public.razom_intake_set(text, jsonb), public.razom_order_intake(text) from public, anon;
grant execute on function public.razom_intake_set(text, jsonb), public.razom_order_intake(text) to authenticated;

-- ---------- 4. Vor der Übernahme nur der Ort ----------
create or replace function public.razom_public_view(p_order jsonb) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare addr text := public.razom_city_public(p_order ->> 'event_address', p_order -> 'estimate_breakdown' ->> 'city'); w text; i public.order_intakes;
begin
  foreach w in array regexp_split_to_array(coalesce(p_order ->> 'client_name', ''), '[^[:alpha:]]+') loop
    if length(w) >= 3 then addr := regexp_replace(addr, w, '…', 'gi'); end if;
  end loop;
  select * into i from public.order_intakes where order_id = p_order ->> 'id';
  return jsonb_build_object('event_address', addr, 'description', '') || case when i.order_id is null then '{}'::jsonb else
    jsonb_build_object('short_title', i.short_title, 'source_language', i.source_language, 'target_language', i.target_language, 'format', i.format, 'urgency', i.urgency) end;
end $$;
revoke all on function public.razom_public_view(jsonb) from public, anon, authenticated;

create or replace function public.razom_market_orders() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; o jsonb;
begin
  if not public.razom_market_access() then return; end if;
  for r in select to_jsonb(x) j from public.orders x where (x.status = 'offen' or (x.status = 'awaiting_prepayment' and x.prepay_translator_id = auth.uid())) and x.translator_id is null
            and x.client_id is distinct from auth.uid() order by x.created_at desc nulls last limit 300 loop
    -- Teil 149: eigene Aufträge, die auf die Anzahlung warten, bleiben sichtbar (weiter ohne Kontakte)
    if r.j ->> 'status' = 'offen' and (not public.razom_market_listed(r.j) or not public.razom_wave_ok(r.j ->> 'id', auth.uid())) then continue; end if;
    select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) into o from jsonb_each(r.j) e(k, v)
     where e.k in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'pages_count', 'count_unit', 'requires_sworn',
                   'is_urgent', 'agreed_price', 'duration_minutes', 'estimate_min', 'estimate_max', 'required_translators_count', 'target_languages',
                   'team_parent_id', 'delivery_mode', 'category_key', 'is_pilot', 'is_b2b', 'estimated_chars_count', 'estimated_normzeilen',
                   'prepay_until', 'prepay_amount');
    if r.j ->> 'health_consent_at' is not null or r.j ->> 'category_key' = 'arzt' then o := o - 'category_key'; end if;   -- Teil 172
    return next o || public.razom_public_view(r.j) || jsonb_build_object('market_view', true);
  end loop;
end $$;
revoke all on function public.razom_market_orders() from public, anon;
grant execute on function public.razom_market_orders() to authenticated;

create or replace function public.razom_direct_requests() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; o jsonb;
begin
  if auth.uid() is null or not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'translator' and p.erased_at is null and not coalesce(p.suspended, false)) then return; end if;
  for r in select to_jsonb(x) j from public.orders x
            where x.translator_id is null and x.client_id is distinct from auth.uid()
              and ((x.status = 'offen' and x.direct_request and x.preferred_translator_id::text = auth.uid()::text)
                or (x.status = 'awaiting_prepayment' and x.prepay_translator_id = auth.uid()))
            order by x.created_at desc nulls last limit 100 loop
    select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) into o from jsonb_each(r.j) e(k, v)
     where e.k in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'pages_count', 'count_unit', 'requires_sworn',
                   'is_urgent', 'agreed_price', 'duration_minutes', 'required_translators_count', 'team_parent_id', 'is_b2b', 'preferred_translator_id', 'direct_request',
                   'prepay_until', 'prepay_amount');
    return next o || public.razom_public_view(r.j) || jsonb_build_object('direct_view', true);
  end loop;
end $$;
revoke all on function public.razom_direct_requests() from public, anon;
grant execute on function public.razom_direct_requests() to authenticated;
comment on column public.platform_settings.show_full_address is 'Seit Teil 181 ohne Wirkung: vor der Übernahme sieht niemand die volle Adresse';

-- offene Anfragen nachtragen
select count(public.razom_intake_build(to_jsonb(o))) from public.orders o where o.status in ('offen', 'awaiting_prepayment') and not exists (select 1 from public.order_intakes i where i.order_id = o.id::text);

notify pgrst, 'reload schema';
