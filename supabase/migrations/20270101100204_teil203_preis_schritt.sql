-- Teil 203: Preise mit freiem Abrechnungsschritt, kein Mindestpreis mehr für Telefon / Video
--   1. platform_settings.remote_min_price: 0 = kein Mindestpreis (bisher 25). Die Verwaltung kann weiter einen eintragen, er gilt nur für die Pauschale pro Anruf.
--   2. profiles: Grenzen für den umgerechneten Stundensatz (9.999 € je Minute) und den Abrechnungstakt (1–240 Minuten)
--   3. razom_rate_step(): Preis mit Schritt aus custom_tariffs (l43_hour / l43_call); razom_client_catalog() gibt ihn mit aus
--   4. razom_offer_terms / razom_time_sync kennen den freien Schritt
-- Bestehende Preise bleiben unverändert: ohne Schritt gilt weiter 60 Minuten bzw. die Pauschale pro Anruf bis 30 Minuten.
-- Der Speicher „translator-docs“ erlaubt schon 5 MB und bleibt privat (Teil 47), hier ändert sich nichts. Es werden keine Daten gelöscht. Mehrfach ausführbar.

-- ---------- 1. Mindestpreis ----------
alter table public.platform_settings alter column remote_min_price set default 0;
update public.platform_settings set remote_min_price = 0 where remote_min_price is null or remote_min_price = 25;

-- ---------- 2. Grenzen ----------
alter table public.profiles drop constraint if exists profiles_prices_chk;
alter table public.profiles add constraint profiles_prices_chk check (
  (hourly_rate is null or hourly_rate between 0 and 599940)
  and (km_rate is null or km_rate between 0 and 5)
  and (page_rate is null or page_rate between 0 and 999)
  and (billing_takt is null or billing_takt between 1 and 240));

-- ---------- 3. Preis mit Schritt ----------
-- Ergebnis: { price, unit, ul } oder null. unit: piece (Pauschale) | minute | interval_15 | interval_30 | hour | interval_n (ul = Minuten).
-- p_rate: Stundensatz des Profils; passt er nicht mehr zum Preis je Schritt, gilt der Stundensatz (null).
create or replace function public.razom_rate_step(p_tariffs jsonb, p_id text, p_rate numeric default null) returns jsonb
  language plpgsql immutable set search_path = public as $$
declare x jsonb; u text; m integer; v numeric;
begin
  if jsonb_typeof(p_tariffs) = 'string' then begin p_tariffs := (p_tariffs #>> '{}')::jsonb; exception when others then return null; end; end if;   -- als Text gespeichert
  if jsonb_typeof(p_tariffs) is distinct from 'array' then return null; end if;
  select e into x from jsonb_array_elements(p_tariffs) e where jsonb_typeof(e) = 'object' and e ->> 'id' = p_id limit 1;
  if x is null or coalesce(x ->> 'price', '') !~ '^\d{1,6}(\.\d{1,4})?$' then return null; end if;
  v := (x ->> 'price')::numeric; u := x ->> 'unit';
  if v <= 0 or v > 9999 then return null; end if;
  if u = 'piece' then return case when p_rate is null then jsonb_build_object('price', v, 'unit', 'piece') end; end if;
  m := case u when 'minute' then 1 when 'interval_15' then 15 when 'interval_30' then 30 when 'hour' then 60
              when 'interval_n' then case when x ->> 'ul' ~ '^\d{1,3}$' and (x ->> 'ul')::integer between 1 and 240 then (x ->> 'ul')::integer end end;
  if m is null or (p_rate is not null and (m = 60 or abs(round(v * 60 / m, 2) - p_rate) > 0.01)) then return null; end if;
  return jsonb_build_object('price', v, 'unit', u) || case when u = 'interval_n' then jsonb_build_object('ul', m::text) else '{}'::jsonb end;
end $$;
revoke all on function public.razom_rate_step(jsonb, text, numeric) from public, anon, authenticated;

-- Preis für Telefon / Video: Mindestpreis (falls eingetragen) nur für die Pauschale, Obergrenze 9.999 €
do $$
declare d text := pg_get_functiondef('public.profiles_zz129_partner()'::regprocedure); a text;
begin
  if position('Teil 203' in d) = 0 then
    a := 'select coalesce(max(s.remote_min_price), 25) into mn from public.platform_settings s;';
    if position(a in d) = 0 then raise exception 'Teil 203: profiles_zz129_partner unerwartet (Mindestpreis)'; end if;
    d := replace(d, a, 'select coalesce(max(s.remote_min_price), 0) into mn from public.platform_settings s;
    if coalesce(public.razom_rate_step(to_jsonb(new) -> ''custom_tariffs'', ''l43_call'') ->> ''unit'', ''piece'') <> ''piece'' then mn := 0; end if;   -- Teil 203: Preis je Zeitschritt');
    a := 'new.remote_price <= 999)';
    if position(a in d) = 0 then raise exception 'Teil 203: profiles_zz129_partner unerwartet (Obergrenze)'; end if;
    execute replace(d, a, 'new.remote_price <= 9999)');
  end if;
end $$;

-- Katalog: Preis je Schritt und Telefonanruf. Ausgeblendete Preise (Vorlieben, eigene Seite) bleiben ausgeblendet.
do $$
declare d text := pg_get_functiondef('public.razom_client_catalog()'::regprocedure); a text;
begin
  if position('razom_rate_step' in d) = 0 then
    a := 'then pr.j end,';
    if position(a in d) = 0 then raise exception 'Teil 203: razom_client_catalog unerwartet'; end if;
    execute replace(d, a, 'then nullif(coalesce(pr.j, ''{}''::jsonb) || jsonb_strip_nulls(jsonb_build_object(
          ''step'', case when (j.p ->> ''hourly_rate'')::numeric > 0 then public.razom_rate_step(j.p -> ''custom_tariffs'', ''l43_hour'', (j.p ->> ''hourly_rate'')::numeric) end,
          ''call'', case when coalesce((j.p ->> ''remote_available'')::boolean, false) and not coalesce(g.published and not ''services_and_prices'' = any (g.blocks), false) then public.razom_rate_step(j.p -> ''custom_tariffs'', ''l43_call'') end)), ''{}''::jsonb) end,');
  end if;
end $$;

-- ---------- 4. Angebot und Zeiterfassung ----------
do $$
declare d text := pg_get_functiondef('public.razom_offer_terms(jsonb)'::regprocedure); a text := 'when ''hour'' then 60 else 0 end else 0 end;';
begin
  if position('interval_n' in d) = 0 then
    if position(a in d) = 0 then raise exception 'Teil 203: razom_offer_terms unerwartet'; end if;
    execute replace(d, a, 'when ''hour'' then 60 when ''interval_n'' then case when m ->> ''ul'' ~ ''^\d{1,3}$'' then (m ->> ''ul'')::numeric else 0 end else 0 end else 0 end;');
  end if;
  d := pg_get_functiondef('public.razom_time_sync(public.order_times, integer)'::regprocedure); a := 'p_takt in (1, 15, 30, 60)';
  if position('p_takt between 1 and 240' in d) = 0 then
    if position(a in d) = 0 then raise exception 'Teil 203: razom_time_sync unerwartet'; end if;
    execute replace(d, a, 'p_takt between 1 and 240');
  end if;
end $$;

notify pgrst, 'reload schema';
