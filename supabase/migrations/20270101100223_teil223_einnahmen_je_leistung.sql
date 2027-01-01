-- RAZOM · Teil 223: Einnahmen je Leistung (Rechnungen → Einnahmen → „Einnahmen nach Leistungen“).
-- razom_income_cat (Teil 147) bekommt zusätzlich „services“: eine Zeile je Leistung. Alles andere bleibt gleich, keine Daten werden geändert.
-- Welche Zeile zu welchem Tarif gehört, ordnet die App zu (l223Rows); nicht mehr angebotene Leistungen behalten ihre eigene Zeile.

create or replace function public.razom_income_cat(p_from date, p_to date, p_group text default 'month', p_basis text default 'ist', p_owner uuid default null, p_detail boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); tid uuid; g text := case when p_group in ('month', 'quarter', 'year') then p_group else 'month' end; soll boolean := coalesce(p_basis, '') = 'soll'; r jsonb;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  if p_owner is not null and p_owner <> uid and not public.razom_is_admin() then raise exception 'RAZOM_WS:access'; end if;
  if p_from is null or p_to is null or p_from > p_to or p_to - p_from > 3700 then raise exception 'RAZOM_WS:date'; end if;
  tid := coalesce(p_owner, uid);
  with
  acc as (select a.*, greatest(a.total, 0) as t from public.order_accounts a where a.owner_id = tid),
  -- Bestandteile eines Auftrags; ihre Summe ist der Rechnungsbetrag
  part as (
    select i.order_id, i.item_type, i.category, i.title, i.total as amt, i.service_id as sid from public.order_items i join acc on acc.order_id = i.order_id where i.total <> 0
    union all select order_id, 'discount', 'discounts', 'Rabatt', -discount, null from acc where discount > 0
    union all select order_id, 'discount', 'discounts', coalesce(nullif(coupon_title, ''), 'Gutschein'), -coupon_sum, null from acc where coupon_sum > 0
  ),
  parts as (select p.*, row_number() over (partition by order_id order by amt desc, title, category) as rn from part p),
  pay as (
    select y.id, y.order_id, y.paid_at, y.method, y.amount, acc.t,
           coalesce(sum(y.amount) over (partition by y.order_id order by y.paid_at, y.created_at, y.id rows between unbounded preceding and 1 preceding), 0) as c0
      from public.order_payments y join acc on acc.order_id = y.order_id where y.deleted_at is null and y.amount > 0
  ),
  pay2 as (select pay.*, least(c0, t) as a0, least(c0 + amount, t) as a1 from pay),
  shares as (
    select q.id, q.order_id, q.paid_at, q.method, p.item_type, p.category, p.title, p.sid, p.rn, q.a1 - q.a0 as due,
           round(q.a1 * p.amt / q.t, 2) - round(q.a0 * p.amt / q.t, 2) as s
      from pay2 q join parts p on p.order_id = q.order_id where q.t > 0 and q.a1 > q.a0
  ),
  ist as (   -- der Rundungsrest geht in die größte Position, damit die Summe genau der Zahlung entspricht
    select paid_at as d, order_id, item_type, category, title, method, s + case when rn = 1 then due - sum(s) over (partition by id) else 0 end as amt, sid from shares
  ),
  extra as (   -- was über den Rechnungsbetrag hinaus gezahlt wurde, ist Mahngebühr; Zahlungen ohne Positionen bleiben offen ausgewiesen
    select paid_at as d, order_id, case when t > 0 then 'fee' else 'other' end as item_type, case when t > 0 then 'fees' else 'other' end as category,
           case when t > 0 then 'Mahngebühr' else 'Zahlung ohne Positionen' end as title, method, amount - (a1 - a0) as amt, null::text as sid
      from pay2 where amount > a1 - a0
  ),
  doc as (   -- Belege: Positionen aus dem unveränderbaren Snapshot
    select (d.snapshot_json ->> 'date')::date as d, d.order_id, d.number, case when d.type = 'ST' then -1 else 1 end as sg, d.snapshot_json as j
      from public.documents d where d.owner_id = tid and d.type in ('RE', 'QU', 'ST')
  ),
  docl as (
    select doc.d, doc.order_id, coalesce(x ->> 'item_type', i.item_type, 'service') as item_type, coalesce(x ->> 'category', i.category, 'translation') as category, x ->> 'title' as title, doc.number as method, doc.sg * (x ->> 'total')::numeric as amt, i.service_id as sid
      from doc cross join lateral jsonb_array_elements(doc.j -> 'items') x
      left join lateral (select o.item_type, o.category, o.service_id from public.order_items o where o.order_id = doc.order_id and o.title = x ->> 'title' and o.item_type <> 'discount' limit 1) i on true
    union all
    select d, order_id, 'discount', 'discounts', coalesce(nullif(j ->> 'coupon_title', ''), 'Rabatt'), number, -sg * (j ->> 'discount')::numeric, null from doc where (j ->> 'discount')::numeric > 0
  ),
  tip as (select y.paid_at as d, y.order_id, y.method, y.tip_amount as amt from public.order_payments y where y.owner_id = tid and y.deleted_at is null and y.tip_amount > 0),
  l as (
    select * from (
      select d, order_id, item_type, category, title, method, amt, sid from ist where not soll
      union all select d, order_id, item_type, category, title, method, amt, sid from extra where not soll or item_type = 'fee'
      union all select d, order_id, item_type, category, title, method, amt, sid from docl where soll
      union all select d, order_id, 'tip', 'tips', 'Trinkgeld', method, amt, null from tip) u
     where amt <> 0 and d between p_from and p_to
  ),
  per as (select distinct public.razom_period(s::date, g) as p from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') s),
  agg as (
    select public.razom_period(l.d, g) as p, l.* from l
  ),
  sums as (
    select per.p, grouping(per.p) as tot,
      coalesce(sum(amt) filter (where category = 'translation'), 0) as translation, coalesce(sum(amt) filter (where category = 'forms_docs'), 0) as forms_docs,
      coalesce(sum(amt) filter (where category = 'appointments'), 0) as appointments, coalesce(sum(amt) filter (where item_type = 'service'), 0) as service,
      coalesce(sum(amt) filter (where item_type = 'surcharge'), 0) as surcharge, coalesce(sum(amt) filter (where item_type = 'fee'), 0) as fee,
      coalesce(sum(amt) filter (where item_type = 'discount'), 0) as discount, coalesce(sum(amt) filter (where item_type = 'other'), 0) as other,
      coalesce(sum(amt) filter (where item_type <> 'tip'), 0) as revenue, coalesce(sum(amt) filter (where item_type = 'tip'), 0) as tips, coalesce(sum(amt), 0) as total,
      coalesce(sum(amt) filter (where method = 'Guthaben'), 0) as from_credit
      from per left join agg on agg.p = per.p group by grouping sets ((per.p), ())
  )
  select jsonb_build_object('ok', true, 'from', p_from, 'to', p_to, 'group', g, 'basis', case when soll then 'soll' else 'ist' end, 'owner', tid,
    'periods', coalesce((select jsonb_agg(to_jsonb(s) - 'tot' order by s.p) from sums s where s.tot = 0), '[]'::jsonb),
    'totals', (select to_jsonb(s) - 'tot' - 'p' from sums s where s.tot = 1),
    -- Teil 223: dieselben Beträge je Leistung. Katalogposition über ihren Schlüssel, freie Position über den Namen; die Summe aller Zeilen ist totals.total
    'services', coalesce((select jsonb_agg(jsonb_build_object('sid', v.sid, 'title', v.title, 'item_type', v.item_type, 'amount', v.amt) order by v.amt desc, v.title)
        from (select l.item_type, nullif(l.sid, '') as sid, (array_agg(l.title order by l.d desc, l.order_id))[1] as title, sum(l.amt) as amt
                from l group by l.item_type, nullif(l.sid, ''), case when nullif(l.sid, '') is null then lower(regexp_replace(btrim(coalesce(l.title, '')), '\s+', ' ', 'g')) end) v), '[]'::jsonb),
    -- bezahlt, aber ohne Rechnung oder Quittung: fehlt in der Sicht nach Belegdatum
    'undocumented', case when soll then coalesce((select sum(q.a1 - q.a0) from pay2 q join acc on acc.order_id = q.order_id where acc.document_id is null and q.paid_at between p_from and p_to), 0) else 0 end,
    'detail', case when p_detail then coalesce((select jsonb_agg(jsonb_build_object('d', z.d, 'order_id', z.order_id, 'number', z.number, 'item_type', z.item_type, 'category', z.category, 'title', z.title, 'method', z.method, 'amount', z.amt) order by z.d, z.order_id, z.number, z.amt desc)
        from (select l.d, l.order_id, l.item_type, l.category, l.title, l.amt, case when soll and l.item_type not in ('tip') and l.title <> 'Mahngebühr' then null else l.method end as method,
                     case when soll and l.item_type <> 'tip' and l.title <> 'Mahngebühr' then l.method else (select d.number from public.order_accounts a join public.documents d on d.id = a.document_id where a.order_id = l.order_id) end as number
                from l order by l.d limit 10000) z), '[]'::jsonb) end) into r;
  return r;
end $$;

-- ---------- 7. Rechte ----------
revoke all on function public.razom_income_cat(date, date, text, text, uuid, boolean) from public, anon, authenticated;
grant execute on function public.razom_income_cat(date, date, text, text, uuid, boolean) to authenticated;

notify pgrst, 'reload schema';

-- Prüfen (SQL Editor): select public.razom_income_cat('2026-01-01', '2026-12-31') -> 'services';
