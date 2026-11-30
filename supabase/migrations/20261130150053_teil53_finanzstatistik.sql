-- =====================================================================================
-- RAZOM · Teil 53: Finanzstatistik und Export für den Steuerberater
--   Eine Serverfunktion fin_stats() fasst nach Monat, Quartal oder Jahr zusammen:
--   1. Ausgangsrechnungen (Teil 44, unveränderbar): Netto, USt, Brutto, getrennt nach 19 % / 7 % /
--      steuerfrei nach § 19 UStG (Kategorie E) / sonstige (Z, AE, O). Stornorechnungen (Typ 381) tragen
--      negative Beträge und mindern den Zeitraum ihres Ausstellungsdatums (§ 17 UStG).
--      Soll-Versteuerung (Rechnungsdatum) oder Ist-Versteuerung (Zahlungseingang, § 20 UStG).
--   2. Zahlungen über RAZOM (orders, Teil 49/50): Brutto, einbehaltene Provision, Nettoauszahlung.
--   3. Provisionsrechnungen von RAZOM (RZP-…): Netto, USt (für den Dolmetscher Vorsteuer), Brutto.
--   Rechte: Dolmetscher sehen nur die eigenen Zahlen; Admins sehen die Plattform (p_scope = 'platform')
--   oder einen einzelnen Dolmetscher (p_translator). Die Funktion liest nur, schreibt nichts.
--   p_detail = true liefert zusätzlich die Einzelbelege für den CSV-/PDF-Export (max. 5000 je Liste).
--
-- Wird automatisch per GitHub Action beim Push nach main ausgeführt. Idempotent (mehrfach ausführbar).
-- Ohne diese Migration rechnet die App die Statistik aus den lokal vorhandenen Daten.
-- =====================================================================================

-- Tolerantes Datum aus Text (Spalten sind je nach Schema date, timestamptz oder text)
create or replace function public.razom_date(p text) returns date
  language plpgsql stable as $$
begin
  if p is null or p !~ '^\d{4}-\d{2}-\d{2}' then return null; end if;
  if length(p) > 10 then
    begin return (p::timestamptz at time zone 'Europe/Berlin')::date; exception when others then null; end;
  end if;
  return left(p, 10)::date;
exception when others then return null;
end $$;

create or replace function public.razom_period(d date, g text) returns text
  language sql immutable as $$
  select case g when 'year' then to_char(d, 'YYYY') when 'quarter' then to_char(d, 'YYYY') || '-Q' || to_char(d, 'Q') else to_char(d, 'YYYY-MM') end;
$$;

-- Zahlung über RAZOM erfolgt (ab hier sind gross_amount / platform_fee / net_payout festgeschrieben, Teil 49)
create or replace function public.razom_order_paid(j jsonb) returns boolean
  language sql immutable as $$
  select coalesce(j->>'status', '') not in ('storniert', 'abgesagt', 'storno', 'abgelehnt')
     and (coalesce(j->>'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid') or coalesce(j->>'status', '') = 'bezahlt');
$$;

create or replace function public.fin_stats(
  p_from date default null, p_to date default null, p_group text default 'month',
  p_scope text default 'self', p_translator uuid default null, p_basis text default 'soll', p_detail boolean default false
) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  adm boolean := public.razom_is_admin();
  plat boolean := p_scope = 'platform';
  tid uuid;
  g text := case when p_group in ('month', 'quarter', 'year') then p_group else 'month' end;
  ist boolean := p_basis = 'ist';
  d_to date := coalesce(p_to, (now() at time zone 'Europe/Berlin')::date);
  d_from date := coalesce(p_from, date_trunc('year', coalesce(p_to, (now() at time zone 'Europe/Berlin')::date))::date);
  who jsonb; periods jsonb; totals jsonb; by_tr jsonb := '[]'::jsonb; det jsonb := null; kl_year jsonb;
begin
  if uid is null then raise exception 'not_authenticated' using errcode = '42501'; end if;
  if plat and not adm then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_translator is not null and p_translator <> uid and not adm then raise exception 'not_allowed' using errcode = '42501'; end if;
  if d_from > d_to then raise exception 'invalid_range'; end if;
  if d_to - d_from > 3700 then raise exception 'range_too_long'; end if;
  tid := case when plat then null else coalesce(p_translator, uid) end;

  if not plat then
    select jsonb_build_object('id', p.id, 'name', coalesce(nullif(to_jsonb(p)->>'company_name', ''), p.full_name, ''),
                              'kleinunternehmer', coalesce((to_jsonb(p)->>'is_kleinunternehmer')::boolean, (to_jsonb(p)->>'kleinunternehmer')::boolean, false),
                              'plan', coalesce(to_jsonb(p)->>'subscription_plan', 'start'))
      into who from public.profiles p where p.id = tid;
  end if;

  with
  per as (
    select public.razom_period(s::date, g) as p, min(s::date) as d0
      from generate_series(date_trunc(g, d_from::timestamp), d_to::timestamp, (case g when 'year' then interval '1 year' when 'quarter' then interval '3 months' else interval '1 month' end)) s group by 1
  ),
  -- 1. Ausgangsrechnungen (Dolmetscher) bzw. Provisionsrechnungen von RAZOM (Plattform)
  inv as (
    select i.*, case when ist and i.kind <> 'credit_note' then i.paid_on else i.issue_date end as d
      from public.invoices i
     where (case when plat
              then coalesce(i.app_meta->>'kind', '') = 'platform_fee'
                   or exists (select 1 from public.invoices o where o.id = i.cancels_invoice_id and coalesce(o.app_meta->>'kind', '') = 'platform_fee')
              else i.issuer_id = tid and coalesce(i.app_meta->>'kind', '') <> 'platform_fee' end)
  ),
  inv_p as (
    select public.razom_period(d, g) as p,
           count(*) filter (where kind <> 'credit_note') as n, count(*) filter (where kind = 'credit_note') as n_storno,
           sum(net_total) as net, sum(vat_total) as vat, sum(gross_total) as gross,
           sum(net_total) filter (where vat_category = 'S' and vat_rate = 19) as net19, sum(vat_total) filter (where vat_category = 'S' and vat_rate = 19) as vat19,
           sum(net_total) filter (where vat_category = 'S' and vat_rate = 7) as net7, sum(vat_total) filter (where vat_category = 'S' and vat_rate = 7) as vat7,
           sum(net_total) filter (where vat_category = 'S' and vat_rate not in (7, 19)) as net_s_other, sum(vat_total) filter (where vat_category = 'S' and vat_rate not in (7, 19)) as vat_s_other,
           sum(net_total) filter (where vat_category = 'E') as net_e,
           sum(net_total) filter (where vat_category in ('Z', 'AE', 'O')) as net_other,
           sum(gross_total) filter (where kind = 'credit_note') as storno,
           sum(gross_total) filter (where kind <> 'credit_note' and payment_status = 'offen'
                                     and not exists (select 1 from public.invoices c where c.cancels_invoice_id = inv.id)) as open_sum,   -- stornierte zählen nicht als offen
           sum(coalesce(platform_fee, 0)) as fee, sum(coalesce(net_payout, gross_total)) as payout
      from inv where d between d_from and d_to group by 1
  ),
  -- 2. Zahlungen über RAZOM
  ord as (
    select j, public.razom_uuid(j->>'translator_id') as tr,
           coalesce(public.razom_date(j->>'paid_at'), public.razom_date(j->>'completed_at'), public.razom_date(j->>'order_date'), public.razom_date(j->>'created_at')) as d,
           round(coalesce(nullif(public.razom_num(j->>'gross_amount'), 0), public.razom_num(j->>'agreed_price')), 2) as gross,
           round(coalesce(nullif(public.razom_num(j->>'platform_fee'), 0), public.razom_num(j->>'platform_fee_amount')), 2) as fee,
           public.razom_num(j->>'net_payout') as net0, public.razom_num(j->>'translator_payout_amount') as net1
      from (select to_jsonb(o) as j from public.orders o) x
     where public.razom_order_paid(j) and (plat or public.razom_uuid(j->>'translator_id') = tid)
  ),
  ord2 as (select *, round(case when net0 <> 0 then net0 when net1 <> 0 then net1 else gross - fee end, 2) as net from ord where d between d_from and d_to),
  ord_p as (
    select public.razom_period(d, g) as p, count(*) as n, count(*) filter (where fee = 0) as n_free,
           sum(gross) as gross, sum(fee) as fee, sum(net) as net,
           count(*) filter (where coalesce(j->>'payout_status', '') in ('released', 'simulated') or coalesce(j->>'payment_status', '') = 'paid_out') as n_paid_out,
           sum(net) filter (where coalesce(j->>'payout_status', '') in ('pending', 'failed', 'manual', 'held') or coalesce(j->>'payment_status', '') = 'escrow_held') as net_open
      from ord2 group by 1
  ),
  -- 3. Provisionsrechnungen von RAZOM an den Dolmetscher (Vorsteuer); Plattform: entfällt (steht in 1.)
  fee_i as (
    select i.*, case when ist and i.kind <> 'credit_note' then i.paid_on else i.issue_date end as d
      from public.invoices i
     where not plat and (
           (i.buyer_id = tid and coalesce(i.app_meta->>'kind', '') = 'platform_fee')
        or exists (select 1 from public.invoices o where o.id = i.cancels_invoice_id and o.buyer_id = tid and coalesce(o.app_meta->>'kind', '') = 'platform_fee'))
  ),
  fee_p as (
    select public.razom_period(d, g) as p, count(*) as n, sum(net_total) as net, sum(vat_total) as vat, sum(gross_total) as gross
      from fee_i where d between d_from and d_to group by 1
  ),
  agg as (
    select per.p, per.d0,
      jsonb_build_object('n', coalesce(i.n, 0), 'n_storno', coalesce(i.n_storno, 0), 'net', coalesce(i.net, 0), 'vat', coalesce(i.vat, 0), 'gross', coalesce(i.gross, 0),
        'net19', coalesce(i.net19, 0), 'vat19', coalesce(i.vat19, 0), 'net7', coalesce(i.net7, 0), 'vat7', coalesce(i.vat7, 0),
        'net_s_other', coalesce(i.net_s_other, 0), 'vat_s_other', coalesce(i.vat_s_other, 0), 'net_e', coalesce(i.net_e, 0), 'net_other', coalesce(i.net_other, 0),
        'storno', coalesce(i.storno, 0), 'open', coalesce(i.open_sum, 0), 'fee', coalesce(i.fee, 0), 'payout', coalesce(i.payout, 0)) as inv,
      jsonb_build_object('n', coalesce(o.n, 0), 'n_free', coalesce(o.n_free, 0), 'gross', coalesce(o.gross, 0), 'fee', coalesce(o.fee, 0), 'net', coalesce(o.net, 0),
        'n_paid_out', coalesce(o.n_paid_out, 0), 'net_open', coalesce(o.net_open, 0)) as ord,
      jsonb_build_object('n', coalesce(f.n, 0), 'net', coalesce(f.net, 0), 'vat', coalesce(f.vat, 0), 'gross', coalesce(f.gross, 0)) as fee
    from per left join inv_p i on i.p = per.p left join ord_p o on o.p = per.p left join fee_p f on f.p = per.p
  )
  select coalesce(jsonb_agg(jsonb_build_object('p', p, 'from', greatest(d0, d_from), 'inv', inv, 'ord', ord, 'fee', fee) order by p), '[]'::jsonb)
    into periods from agg;

  -- Summen über alle Zeiträume
  select jsonb_build_object(
      'inv', (select jsonb_object_agg(k, s) from (select k, round(sum((r->'inv'->>k)::numeric), 2) s from jsonb_array_elements(periods) r, jsonb_object_keys(r->'inv') k group by k) a),
      'ord', (select jsonb_object_agg(k, s) from (select k, round(sum((r->'ord'->>k)::numeric), 2) s from jsonb_array_elements(periods) r, jsonb_object_keys(r->'ord') k group by k) b),
      'fee', (select jsonb_object_agg(k, s) from (select k, round(sum((r->'fee'->>k)::numeric), 2) s from jsonb_array_elements(periods) r, jsonb_object_keys(r->'fee') k group by k) c))
    into totals;

  -- Kleinunternehmergrenze (§ 19 Abs. 1 UStG ab 2025: Vorjahr ≤ 25.000 €, laufendes Jahr ≤ 100.000 €), Netto nach Rechnungsdatum
  if not plat then
    select jsonb_build_object(
        'prev', coalesce(sum(net_total) filter (where extract(year from issue_date) = extract(year from d_to) - 1), 0),
        'cur', coalesce(sum(net_total) filter (where extract(year from issue_date) = extract(year from d_to)), 0))
      into kl_year from public.invoices
     where issuer_id = tid and coalesce(app_meta->>'kind', '') <> 'platform_fee' and extract(year from issue_date) >= extract(year from d_to) - 1;
  end if;

  -- Plattform: Aufteilung je Dolmetscher
  if plat then
    select coalesce(jsonb_agg(x order by (x->>'gross')::numeric desc), '[]'::jsonb) into by_tr from (
      select jsonb_build_object('id', o.tr, 'name', coalesce(nullif(max(to_jsonb(p)->>'company_name'), ''), max(p.full_name), max(o.j->>'translator_name'), '–'),
                                'plan', coalesce(max(to_jsonb(p)->>'subscription_plan'), 'start'),
                                'n', count(*), 'gross', sum(o.gross), 'fee', sum(o.fee), 'net', sum(o.net)) as x
        from (select *, round(case when net0 <> 0 then net0 when net1 <> 0 then net1 else gross - fee end, 2) as net from (
                select j, public.razom_uuid(j->>'translator_id') as tr,
                       coalesce(public.razom_date(j->>'paid_at'), public.razom_date(j->>'completed_at'), public.razom_date(j->>'order_date'), public.razom_date(j->>'created_at')) as d,
                       round(coalesce(nullif(public.razom_num(j->>'gross_amount'), 0), public.razom_num(j->>'agreed_price')), 2) as gross,
                       round(coalesce(nullif(public.razom_num(j->>'platform_fee'), 0), public.razom_num(j->>'platform_fee_amount')), 2) as fee,
                       public.razom_num(j->>'net_payout') as net0, public.razom_num(j->>'translator_payout_amount') as net1
                  from (select to_jsonb(o) as j from public.orders o) z where public.razom_order_paid(j)) y
              where d between d_from and d_to) o
        left join public.profiles p on p.id = o.tr
       group by o.tr limit 500) t;
  end if;

  -- Einzelbelege für den Export
  if p_detail then
    det := jsonb_build_object(
      'invoices', (select coalesce(jsonb_agg(jsonb_build_object(
            'number', i.number, 'kind', i.kind, 'type_code', i.type_code, 'issue_date', i.issue_date, 'service_date', i.service_date, 'paid_on', i.paid_on,
            'buyer', coalesce(i.buyer->>'name', ''), 'buyer_vat_id', coalesce(i.buyer->>'vat_id', ''), 'vat_category', i.vat_category, 'vat_rate', i.vat_rate,
            'net', i.net_total, 'vat', i.vat_total, 'gross', i.gross_total, 'fee', i.platform_fee, 'payout', i.net_payout, 'payment_status', i.payment_status,
            'storno_of', (select o.number from public.invoices o where o.id = i.cancels_invoice_id), 'order_id', i.order_id,
            'issuer', case when plat then coalesce(i.seller->>'name', '') else null end) order by i.issue_date, i.number), '[]'::jsonb)
          from (select * from (
                  select i.*, case when ist and i.kind <> 'credit_note' then i.paid_on else i.issue_date end as d
                    from public.invoices i
                   where (case when plat
                            then coalesce(i.app_meta->>'kind', '') = 'platform_fee'
                                 or exists (select 1 from public.invoices o where o.id = i.cancels_invoice_id and coalesce(o.app_meta->>'kind', '') = 'platform_fee')
                            else i.issuer_id = tid and coalesce(i.app_meta->>'kind', '') <> 'platform_fee' end)) q
                 where q.d between d_from and d_to order by q.issue_date, q.number limit 5000) i),
      'orders', (select coalesce(jsonb_agg(x order by x->>'date', x->>'id'), '[]'::jsonb) from (
            select jsonb_build_object('id', j->>'id', 'date', d, 'translator', case when plat then coalesce(j->>'translator_name', '') else null end,
                     'client', case when plat then null else coalesce(j->>'client_name', '') end, 'case_number', coalesce(j->>'case_number', ''),
                     'gross', gross, 'fee', fee, 'net', round(case when net0 <> 0 then net0 when net1 <> 0 then net1 else gross - fee end, 2),
                     'fee_percent', nullif(public.razom_num(j->>'fee_percent'), 0), 'payment_status', coalesce(j->>'payment_status', ''),
                     'payout_status', coalesce(j->>'payout_status', ''), 'fee_invoice', coalesce(j->>'fee_invoice_number', ''), 'invoice', coalesce(j->>'invoice_number', '')) as x
              from (select j, coalesce(public.razom_date(j->>'paid_at'), public.razom_date(j->>'completed_at'), public.razom_date(j->>'order_date'), public.razom_date(j->>'created_at')) as d,
                           round(coalesce(nullif(public.razom_num(j->>'gross_amount'), 0), public.razom_num(j->>'agreed_price')), 2) as gross,
                           round(coalesce(nullif(public.razom_num(j->>'platform_fee'), 0), public.razom_num(j->>'platform_fee_amount')), 2) as fee,
                           public.razom_num(j->>'net_payout') as net0, public.razom_num(j->>'translator_payout_amount') as net1
                      from (select to_jsonb(o) as j from public.orders o) z
                     where public.razom_order_paid(j) and (plat or public.razom_uuid(j->>'translator_id') = tid)) y
             where d between d_from and d_to order by d limit 5000) w),
      'fee_invoices', (select coalesce(jsonb_agg(jsonb_build_object(
            'number', i.number, 'kind', i.kind, 'issue_date', i.issue_date, 'net', i.net_total, 'vat', i.vat_total, 'gross', i.gross_total,
            'vat_rate', i.vat_rate, 'vat_category', i.vat_category, 'order_id', i.order_id,
            'storno_of', (select o.number from public.invoices o where o.id = i.cancels_invoice_id)) order by i.issue_date, i.number), '[]'::jsonb)
          from (select * from public.invoices i
                 where not plat and ((i.buyer_id = tid and coalesce(i.app_meta->>'kind', '') = 'platform_fee')
                    or exists (select 1 from public.invoices o where o.id = i.cancels_invoice_id and o.buyer_id = tid and coalesce(o.app_meta->>'kind', '') = 'platform_fee'))
                   and (case when ist and i.kind <> 'credit_note' then i.paid_on else i.issue_date end) between d_from and d_to
                 order by i.issue_date, i.number limit 5000) i));
  end if;

  return jsonb_build_object('version', 53, 'scope', case when plat then 'platform' else 'translator' end, 'from', d_from, 'to', d_to,
                            'group', g, 'basis', case when ist then 'ist' else 'soll' end, 'translator', who, 'kleinunternehmer_check', kl_year,
                            'periods', periods, 'totals', totals, 'by_translator', by_tr, 'detail', det, 'generated_at', now());
end $$;
revoke all on function public.fin_stats(date, date, text, text, uuid, text, boolean) from public, anon;
grant execute on function public.fin_stats(date, date, text, text, uuid, text, boolean) to authenticated;
