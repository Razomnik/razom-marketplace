-- =====================================================================================
-- RAZOM · Teil 182: „Meine Vorlieben“ – was Kunde und Dolmetscher sehen möchten
--   1. user_preferences: eine Zeile je Konto, zwei Bereiche (client, translator). Lesen nur das eigene Konto, schreiben nur razom_prefs_set
--      mit fester Liste erlaubter Felder. Wird mit dem Konto gelöscht und steht im Datenexport.
--   2. Freiwilliges in der Karte (Zertifikate, Dankschreiben, Ehrenamtsausweis, Preise): der Server blendet es aus, nicht nur die App.
--      Pflichtverbote (Telefon, E-Mail, Adresse, Steuernummer, Ausweise) hängen von keinem Schalter ab: diese Felder gibt der Server nie heraus.
--   3. Ruhezeit: razom_quiet_now(uid) – der Bot stellt Nachrichten in dieser Zeit ohne Ton zu.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
create table if not exists public.user_preferences (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  client     jsonb not null default '{}',
  translator jsonb not null default '{}',
  updated_at timestamptz not null default now()
);
alter table public.user_preferences enable row level security;
drop policy if exists user_preferences_t182_own on public.user_preferences;
create policy user_preferences_t182_own on public.user_preferences for select to authenticated using (user_id = auth.uid());
revoke all on public.user_preferences from public, anon, authenticated;
grant select on public.user_preferences to authenticated;
grant all on public.user_preferences to service_role;

-- ---------- Feste Liste der Felder ----------
create or replace function public.razom_pref_list(p jsonb, p_ok text[]) returns jsonb language sql immutable set search_path = public as $$
  select coalesce((select jsonb_agg(distinct x) from jsonb_array_elements_text(case when jsonb_typeof(p) = 'array' then p else '[]'::jsonb end) x where x = any (p_ok)), '[]'::jsonb) $$;
create or replace function public.razom_pref_bool(p jsonb, p_def boolean) returns boolean language sql immutable set search_path = public as $$
  select case when jsonb_typeof(p) = 'boolean' then p::text::boolean else p_def end $$;
create or replace function public.razom_pref_num(p text, p_max numeric) returns numeric language sql immutable set search_path = public as $$
  select case when p ~ '^\d{1,4}(\.\d{1,2})?$' and p::numeric > 0 then least(p::numeric, p_max) end $$;
-- Ortsname: Buchstaben, Leerzeichen, Punkt, Bindestrich, Klammern
create or replace function public.razom_pref_city(p text) returns text language sql immutable set search_path = public as $$
  select case when btrim(p) ~ '^[[:alpha:]][[:alpha:] .()/''-]{0,59}$' then btrim(p) else '' end $$;
create or replace function public.razom_pref_time(p text, p_def text) returns text language sql immutable set search_path = public as $$
  select case when p ~ '^([01]\d|2[0-3]):[0-5]\d$' then p else p_def end $$;

create or replace function public.razom_prefs_clean(p_side text, p jsonb) returns jsonb language sql stable set search_path = public as $$
  select case p_side when 'client' then jsonb_build_object(
      'preset', case when p ->> 'preset' in ('compact', 'standard', 'max') then p ->> 'preset' else 'own' end,
      'lang', case when length(public.razom_lang_code(p ->> 'lang')) = 2 then p ->> 'lang' else '' end,
      'fmt', case when p ->> 'fmt' in ('onsite', 'remote') then p ->> 'fmt' else '' end,
      'city', coalesce(public.razom_pref_city(p ->> 'city'), ''),
      'sworn', public.razom_pref_bool(p -> 'sworn', false),
      'sort', case when p ->> 'sort' in ('rating', 'price') then p ->> 'sort' else 'rec' end,
      'detail', case when p ->> 'detail' in ('compact', 'max') then p ->> 'detail' else 'standard' end,
      'hints', public.razom_pref_bool(p -> 'hints', true), 'bonus', public.razom_pref_bool(p -> 'bonus', true))
  when 'translator' then jsonb_build_object(
      'preset', case when p ->> 'preset' in ('compact', 'standard', 'max') then p ->> 'preset' else 'own' end,
      'langs', (select coalesce(jsonb_agg(distinct x), '[]'::jsonb) from jsonb_array_elements_text(case when jsonb_typeof(p -> 'langs') = 'array' then p -> 'langs' else '[]'::jsonb end) x where length(public.razom_lang_code(x)) = 2),
      'fmt', public.razom_pref_list(p -> 'fmt', array['onsite', 'remote', 'document']),
      'cats', public.razom_pref_list(p -> 'cats', array['behoerde', 'schule', 'gericht', 'bank', 'sonst']),
      'cities', (select coalesce(jsonb_agg(c), '[]'::jsonb) from (select distinct public.razom_pref_city(x) c from jsonb_array_elements_text(case when jsonb_typeof(p -> 'cities') = 'array' then p -> 'cities' else '[]'::jsonb end) x order by 1 limit 20) z where c <> ''),
      'radius', public.razom_pref_num(p ->> 'radius', 500), 'min_rate', public.razom_pref_num(p ->> 'min_rate', 500),
      'blocks', (select jsonb_object_agg(k, public.razom_pref_bool(p -> 'blocks' -> k, true)) from unnest(array['kpi', 'income', 'plan', 'news', 'steps']) k),
      'show', (select jsonb_object_agg(k, public.razom_pref_bool(p -> 'show' -> k, true)) from unnest(array['cert', 'thanks', 'volunteer', 'price']) k),
      'quiet', jsonb_build_object('on', public.razom_pref_bool(p -> 'quiet' -> 'on', false), 'from', public.razom_pref_time(p -> 'quiet' ->> 'from', '22:00'), 'to', public.razom_pref_time(p -> 'quiet' ->> 'to', '08:00')))
  end $$;
revoke all on function public.razom_pref_list(jsonb, text[]), public.razom_pref_bool(jsonb, boolean), public.razom_pref_num(text, numeric), public.razom_pref_city(text), public.razom_pref_time(text, text),
  public.razom_prefs_clean(text, jsonb) from public, anon, authenticated;

create or replace function public.razom_prefs_set(p_side text, p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb; me uuid := auth.uid();
begin
  if me is null or not exists (select 1 from public.profiles x where x.id = me and x.erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if p_side is null or p_side not in ('client', 'translator') or jsonb_typeof(p) is distinct from 'object' or length(p::text) > 6000 then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if p_side = 'translator' and not exists (select 1 from public.profiles x where x.id = me and x.role = 'translator') then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  v := public.razom_prefs_clean(p_side, p);
  if p_side = 'client' then
    insert into public.user_preferences (user_id, client) values (me, v) on conflict (user_id) do update set client = excluded.client, updated_at = now();
  else
    insert into public.user_preferences (user_id, translator) values (me, v) on conflict (user_id) do update set translator = excluded.translator, updated_at = now();
  end if;
  return jsonb_build_object('ok', true, 'value', v);
end $$;
revoke all on function public.razom_prefs_set(text, jsonb) from public, anon;
grant execute on function public.razom_prefs_set(text, jsonb) to authenticated;

-- ---------- 2. Freiwilliges in der Karte ----------
create or replace function public.razom_doc_group(p_kind text, p_title text) returns text language sql immutable set search_path = public as $$
  select case when p_title ~* '(ehrenamt|volunteer|freiwillig|волонт)' then 'volunteer'
              when p_title ~* '(dankschreiben|dankes|dankurkunde|ehrenurkunde|empfehlung|грамот|подяк|благодарн|рекоменд)' then 'thanks'
              when p_kind = 'sworn' then 'sworn' else 'cert' end $$;
create or replace function public.razom_pref_show(p_uid uuid, p_key text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select (u.translator -> 'show' ->> p_key)::boolean from public.user_preferences u where u.user_id = p_uid), true) $$;
revoke all on function public.razom_doc_group(text, text), public.razom_pref_show(uuid, text) from public;
grant execute on function public.razom_doc_group(text, text), public.razom_pref_show(uuid, text) to anon, authenticated, service_role;

drop policy if exists "td public read" on public.translator_documents;
create policy "td public read" on public.translator_documents for select to anon, authenticated
  using (status = 'approved' and visibility = 'public' and public.razom_tr_public(translator_id) and not public.razom_doc_personal(title) and public.razom_pref_show(translator_id, public.razom_doc_group(kind, title)));

do $$
declare d text; a text;
begin
  -- Katalog (Teil 178): Nachweise und Preis
  d := pg_get_functiondef('public.razom_client_catalog()'::regprocedure);
  if position('razom_pref_show' in d) = 0 then
    a := 'and not public.razom_doc_personal(d.title)';
    if position(a in d) = 0 then raise exception 'Teil 182: razom_client_catalog unerwartet (Nachweise)'; end if;
    d := replace(d, a, a || ' and public.razom_pref_show(p.id, public.razom_doc_group(d.kind, d.title))');
    a := '''price'', pr.j,';
    if position(a in d) = 0 then raise exception 'Teil 182: razom_client_catalog unerwartet (Preis)'; end if;
    execute replace(d, a, '''price'', case when public.razom_pref_show(p.id, ''price'') then pr.j end,');
  end if;
  -- öffentliche Liste: Preisfelder; der Admin sieht sie weiter
  d := pg_get_functiondef('public.razom_public_translators(uuid)'::regprocedure);
  if position('razom_pref_show' in d) = 0 then
    a := '|| jsonb_build_object(''avg_rating''';
    if position(a in d) = 0 then raise exception 'Teil 182: razom_public_translators unerwartet'; end if;
    execute replace(d, a, '- (case when public.razom_is_admin() or p.id = auth.uid() or public.razom_pref_show(p.id, ''price'') then array[]::text[] else array[''hourly_rate'', ''km_rate'', ''page_rate'', ''remote_price'', ''custom_tariffs''] end) ' || a);
  end if;
end $$;

create or replace function public.razom_client_prices(p_id uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  select case when (g.published and not 'services_and_prices' = any (g.blocks)) or not public.razom_pref_show(p.id, 'price') then '[]'::jsonb else public.razom_page_prices(p.id) end
    from public.profiles p left join public.translator_pages g on g.owner_id = p.id
   where p.id = p_id and auth.uid() is not null and public.razom_tr_public(p.id) and (p.is_visible_in_catalog or public.razom_is_admin())
$$;

-- ---------- 3. Ruhezeit ----------
create or replace function public.razom_quiet_at(p_quiet jsonb, p_time time) returns boolean language sql immutable set search_path = public as $$
  select coalesce((p_quiet ->> 'on')::boolean, false) and p_quiet ->> 'from' <> p_quiet ->> 'to'
     and case when (p_quiet ->> 'from')::time < (p_quiet ->> 'to')::time then p_time >= (p_quiet ->> 'from')::time and p_time < (p_quiet ->> 'to')::time
              else p_time >= (p_quiet ->> 'from')::time or p_time < (p_quiet ->> 'to')::time end $$;
create or replace function public.razom_quiet_now(p_uid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select public.razom_quiet_at(u.translator -> 'quiet', (now() at time zone 'Europe/Berlin')::time) from public.user_preferences u where u.user_id = p_uid), false) $$;
revoke all on function public.razom_quiet_at(jsonb, time), public.razom_quiet_now(uuid) from public, anon, authenticated;
grant execute on function public.razom_quiet_now(uuid) to service_role;

-- ---------- 4. Löschung und Datenexport ----------
create or replace function public.profiles_zz182_prefs() returns trigger language plpgsql security definer set search_path = public as $$
begin delete from public.user_preferences where user_id = new.id; return null; end $$;
revoke all on function public.profiles_zz182_prefs() from public, anon, authenticated;
drop trigger if exists profiles_zz182_prefs on public.profiles;
create trigger profiles_zz182_prefs after update of erased_at on public.profiles for each row when (new.erased_at is not null) execute function public.profiles_zz182_prefs();

create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t138();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  r := jsonb_set(r, '{data,translator_application}', public.razom_rows('translator_applications', 'user_id::text = $1', auth.uid()::text, array['decided_by']));
  return jsonb_set(r, '{data,preferences}', public.razom_rows('user_preferences', 'user_id::text = $1', auth.uid()::text));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;

notify pgrst, 'reload schema';
