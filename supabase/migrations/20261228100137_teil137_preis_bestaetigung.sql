-- =====================================================================================
-- RAZOM · Teil 137: Preis und AGB vom Kunden bestätigt, Tarif im Auftrag festgehalten
--   orders.price_confirmed_at  – Zeitpunkt der Preisbestätigung (Uhrzeit des Servers)
--   orders.agb_accepted_at     – Zeitpunkt der Zustimmung zu Zahlungsbedingungen und AGB (Uhrzeit des Servers)
--   orders.billing_snapshot    – Tarif, Mindestzeit, Zuschläge, Gesamtpreis und Zahlungsart laut Angebot
-- Der Server baut den Schnappschuss selbst aus dem Angebot; Angaben der App werden nicht übernommen.
-- Enthält bewusst keine Namen, Adressen oder Telefonnummern.
-- Mehrfach ausführbar. Ältere App-Versionen (ohne diese Felder) funktionieren unverändert weiter.
-- =====================================================================================

alter table public.orders add column if not exists price_confirmed_at timestamptz;
alter table public.orders add column if not exists agb_accepted_at timestamptz;
alter table public.orders add column if not exists billing_snapshot jsonb;

-- Eine Position des Angebots, nur die Tarif-Felder
create or replace function public.razom_offer_line(l jsonb) returns jsonb
  language sql immutable set search_path = public as $$
  select jsonb_build_object('ref', left(coalesce(l ->> 'ref', ''), 40), 'name', left(coalesce(l ->> 'name', ''), 80), 'unit', l ->> 'unit', 'ul', left(coalesce(l ->> 'ul', ''), 30),
    'price', public.razom_num(l ->> 'price'), 'qty', public.razom_num(l ->> 'qty'), 'billed', public.razom_num(l ->> 'billed'),
    'min', public.razom_num(l ->> 'min'), 'amount', public.razom_num(l ->> 'amount'));
$$;
revoke all on function public.razom_offer_line(jsonb) from public, anon, authenticated;

-- Schnappschuss aus dem Angebot; gleiche Regeln wie l137Snap im Browser. Gleiches Angebot wie razom_offer_price (Teil 82).
create or replace function public.razom_offer_terms(o jsonb) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  f jsonb; b jsonb := '{}'; l jsonb; m jsonb; main jsonb := '[]'; extra jsonb := '[]'; one boolean; um numeric; u text; pay text; meth jsonb;
begin
  if coalesce(o ->> 'translator_id', '') = '' or to_regclass('public.offers') is null then return null; end if;
  select to_jsonb(x) into f from public.offers x
   where x.order_id::text in (coalesce(o ->> 'id', ''), coalesce(o ->> 'team_parent_id', '')) and x.translator_id::text = o ->> 'translator_id'
   order by x.order_id::text = o ->> 'id' desc, to_jsonb(x) ->> 'created_at' desc nulls last limit 1;
  if f is null then return null; end if;
  begin
    b := coalesce((case when jsonb_typeof(f -> 'translator_data') = 'object' then f -> 'translator_data' else nullif(f ->> 'translator_data', '')::jsonb end) -> 'bd', '{}');
  exception when others then b := '{}'; end;

  if jsonb_typeof(b -> 'lines') = 'array' then
    for l in select value from jsonb_array_elements(b -> 'lines') limit 12 loop
      if coalesce(l ->> 'unit', '') !~ '^[a-z0-9_]{2,20}$' then continue; end if;
      if l ->> 'unit' = 'km' or l ->> 'ref' = 'wait' then extra := extra || jsonb_build_array(l); else main := main || jsonb_build_array(l); end if;
    end loop;
  end if;
  if jsonb_array_length(main) = 0 then main := extra; extra := '[]'; end if;
  m := main -> 0; one := jsonb_array_length(main) = 1; u := m ->> 'unit';
  um := case when one then case u when 'minute' then 1 when 'interval_15' then 15 when 'interval_30' then 30 when 'hour' then 60 else 0 end else 0 end;

  select to_jsonb(s) -> 'payment_methods' into meth from public.platform_settings s limit 1;   -- Spalte ab Teil 136
  if jsonb_typeof(meth) is distinct from 'array' then meth := '["bar","ueberweisung","karte","stripe"]'; end if;
  pay := case when o ->> 'b2b_payment_method' = 'invoice' then 'invoice' when o ->> 'is_pilot' = 'true' or not meth ? 'stripe' then 'direct' else 'stripe' end;

  return jsonb_build_object('v', 1, 'offer_id', f ->> 'id', 'translator_id', o ->> 'translator_id',
    'mode', case when m is null then 'fixed' when not one then 'combined' when m ->> 'fixed' = 'true' or u = 'package' then 'fixed'
      when u = 'hour' then 'hourly' when u = 'interval_15' then 'quarter_hour' when u = 'interval_30' then 'half_hour' when u = 'minute' then 'per_minute' else 'per_' || u end,
    'unit', case when one then u else '' end, 'rate', case when one then public.razom_num(m ->> 'price') else 0 end,
    'min_minutes', case when one then round(um * public.razom_num(m ->> 'min')) else 0 end,
    'min_amount', case when one then public.razom_num(m ->> 'minAmt') else 0 end,
    'step_minutes', case when not one then 0 when public.razom_num(m ->> 'takt') > 0 then public.razom_num(m ->> 'takt') when u = 'hour' then 0 else um end,
    'lines', (select coalesce(jsonb_agg(public.razom_offer_line(value) order by ordinality), '[]') from jsonb_array_elements(main) with ordinality),
    'surcharges', (select coalesce(jsonb_agg(public.razom_offer_line(value) order by ordinality), '[]') from jsonb_array_elements(extra) with ordinality),
    'total', public.razom_num(o ->> 'agreed_price'), 'currency', 'EUR', 'payment', pay,
    'payment_methods', case when pay = 'direct' then (select coalesce(jsonb_agg(k order by i), '[]') from unnest(array['bar', 'ueberweisung', 'karte']) with ordinality as x(k, i) where meth ? k) else '[]'::jsonb end);
end $$;
revoke all on function public.razom_offer_terms(jsonb) from public, anon, authenticated;

-- Läuft nach orders_a82_money_guard (Status und Betrag sind dann geprüft) und vor den übrigen Wächtern
create or replace function public.orders_b137_terms() returns trigger
  language plpgsql security definer set search_path = public as $$
declare n jsonb := to_jsonb(new); o jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) else '{}'::jsonb end; me text := auth.uid()::text; snap jsonb;
begin
  -- Angebot angenommen (bzw. Teammitglied bestätigt): nur durch den Kunden selbst
  if me is not null and n ->> 'client_id' = me and n ->> 'status' = 'angenommen' and coalesce(n ->> 'translator_id', '') not in ('', me)
     and public.razom_num(n ->> 'agreed_price') > 0
     and ((tg_op = 'UPDATE' and o ->> 'status' = 'offen') or (tg_op = 'INSERT' and coalesce(n ->> 'team_parent_id', '') <> '')) then
    snap := public.razom_offer_terms(n);
    new.billing_snapshot := snap;
    new.price_confirmed_at := case when snap is not null and new.price_confirmed_at is not null then now() end;
    new.agb_accepted_at := case when snap is not null and new.agb_accepted_at is not null then now() end;
    return new;
  end if;
  -- Auftrag wieder offen: die alte Bestätigung gilt nicht mehr
  if n ->> 'status' = 'offen' and (tg_op = 'INSERT' or o ->> 'status' <> 'offen') then
    new.price_confirmed_at := null; new.agb_accepted_at := null; new.billing_snapshot := null;
    return new;
  end if;
  -- Danach unveränderlich, für beide Seiten (Server und Verwaltung ausgenommen)
  if me is not null and not public.razom_trusted() and not public.razom_is_admin() then
    if tg_op = 'INSERT' then new.price_confirmed_at := null; new.agb_accepted_at := null; new.billing_snapshot := null;
    else new.price_confirmed_at := old.price_confirmed_at; new.agb_accepted_at := old.agb_accepted_at; new.billing_snapshot := old.billing_snapshot; end if;
  end if;
  return new;
end $$;
revoke all on function public.orders_b137_terms() from public, anon, authenticated;
drop trigger if exists orders_b137_terms on public.orders;
create trigger orders_b137_terms before insert or update on public.orders for each row execute function public.orders_b137_terms();

notify pgrst, 'reload schema';
