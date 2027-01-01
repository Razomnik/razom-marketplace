-- RAZOM · Teil 207: mittlerer Preis je Leistung als unverbindliche Orientierung im Bereich „Preise“ der Dolmetscher
--   razom_price_guide() → { hour, page, call, km }, je { v: Median, n: Anzahl } oder null.
--   - Nur Gesamtwerte: erst ab 3 anderen Profilen, gerundet, ohne Namen. Das eigene Profil zählt nicht mit.
--   - Es zählen nur freigegebene, sichtbare Profile, die ihre Preise zeigen (Vorlieben, eigene Seite).
--   - Der Wert wird nur angezeigt. Er begrenzt, ändert und sortiert nichts. Nichts wird gespeichert.
-- Mehrfach ausführbar.
create or replace function public.razom_price_guide() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if auth.uid() is null or not exists (select 1 from public.profiles where id = auth.uid() and role in ('translator', 'admin')) then return '{}'::jsonb; end if;
  with x as (
    select to_jsonb(p) as j, public.razom_rate_step(to_jsonb(p) -> 'custom_tariffs', 'l43_call') as c
      from public.profiles p left join public.translator_pages g on g.owner_id = p.id
     where p.role = 'translator' and coalesce(p.is_verified, false) and not coalesce(p.suspended, false) and p.erased_at is null and p.is_visible_in_catalog
       and p.id <> auth.uid() and public.razom_pref_show(p.id, 'price') and not coalesce(g.published and not 'services_and_prices' = any (g.blocks), false)
  ), v as (
    select 'hour' as k, (j ->> 'hourly_rate')::numeric as p from x
    union all select 'page', (j ->> 'page_rate')::numeric from x
    union all select 'km', (j ->> 'km_rate')::numeric from x
    -- Anruf bis 30 Min.: Pauschale oder die nötigen Zeitschritte
    union all select 'call', (c ->> 'price')::numeric * case c ->> 'unit' when 'piece' then 1 when 'minute' then 30 when 'interval_15' then 2 when 'interval_30' then 1 when 'hour' then 1
                                                        when 'interval_n' then ceil(30.0 / (c ->> 'ul')::numeric) end from x
  ), m as (
    select k, count(*) as n, (percentile_cont(0.5) within group (order by p))::numeric as md from v where p > 0 group by k having count(*) >= 3
  )
  select jsonb_object_agg(k, jsonb_build_object('v', case when k = 'km' then round(md, 2) else greatest(round(md * 2) / 2, 0.5) end, 'n', n)) into r from m;
  return coalesce(r, '{}'::jsonb);
end $$;
revoke all on function public.razom_price_guide() from public, anon;
grant execute on function public.razom_price_guide() to authenticated;

notify pgrst, 'reload schema';
