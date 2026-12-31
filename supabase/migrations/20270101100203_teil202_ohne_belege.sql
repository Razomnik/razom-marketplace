-- =====================================================================================
-- RAZOM · Teil 202, Nachtrag (Nik, 31.12.2026): vorerst keine Belege; beim Dolmetscher zählt als Ausgabe nur, was über RAZOM läuft.
--   expense_receipts_on       gilt jetzt für alle, auch für den Admin (Standard: aus). Vorhandene Dateien bleiben.
--   translator_expenses_on    eigene Ausgaben der Dolmetscher (Standard: aus). Vorhandene Einträge bleiben, zählen aber nicht mit.
--   expenses.origin           'addon' = Platz für spätere kostenpflichtige Zusatzfunktionen; schreibt nur der Server, in der App nicht änderbar.
--                             Provision und Stripe-Gebühr stehen weiter nur in fee, nie in expense.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
alter table public.platform_settings add column if not exists translator_expenses_on boolean not null default false;
alter table public.expenses add column if not exists origin text not null default 'manual' check (origin in ('manual', 'addon'));

create or replace function public.razom_expense_files_ok() returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select expense_receipts_on from public.platform_settings order by id::text limit 1), false)
     and exists (select 1 from public.profiles where id = auth.uid() and role in ('translator', 'admin') and erased_at is null) $$;
create or replace function public.razom_expense_edit_ok() returns boolean language sql stable security definer set search_path = public as $$
  select public.razom_is_admin() or coalesce((select translator_expenses_on from public.platform_settings order by id::text limit 1), false) $$;
revoke all on function public.razom_expense_edit_ok() from public, anon, authenticated;

create or replace function public.razom_expense_mine(p_id uuid) returns public.expenses language sql volatile security definer set search_path = public as $$
  select * from public.expenses e where e.id = p_id and e.deleted_at is null and e.origin = 'manual' and public.razom_expense_edit_ok()
     and ((e.scope = 'translator' and e.user_id = auth.uid()) or (e.scope = 'platform' and public.razom_is_admin())) for update $$;

create or replace function public.razom_expense_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); rl text; o public.expenses; n public.expenses; f text; ok boolean;
begin
  select role into rl from public.profiles where id = uid and erased_at is null;
  if rl is null or rl not in ('translator', 'admin') then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if rl = 'translator' and not public.razom_expense_edit_ok() then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if nullif(p ->> 'id', '') is not null then
    o := public.razom_expense_mine((p ->> 'id')::uuid);
    if o.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  end if;
  if not public.razom_rate_hit('db:expense:' || uid::text, 300, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  n.id := gen_random_uuid(); n.user_id := coalesce(o.user_id, uid); n.scope := coalesce(o.scope, case when rl = 'admin' then 'platform' else 'translator' end);
  n.date := (p ->> 'date')::date; n.amount := round((p ->> 'amount')::numeric, 2); n.currency := 'EUR'; n.category := p ->> 'category';
  n.description := left(btrim(regexp_replace(coalesce(p ->> 'description', ''), '[[:cntrl:]]+', ' ', 'g')), 200);
  n.payment_method := coalesce(nullif(p ->> 'payment_method', ''), 'other'); n.receipt_url := o.receipt_url; n.created_at := now(); n.origin := 'manual';
  if n.date is null or n.date > public.razom_berlin_today() or n.date < date '2015-01-01' then return jsonb_build_object('ok', false, 'reason', 'date'); end if;
  if n.amount is null or n.amount <= 0 or n.amount > 1000000 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  if p ? 'receipt' then
    f := nullif(p ->> 'receipt', '');
    if f is not null and f is distinct from o.receipt_url then
      if not public.razom_expense_files_ok() then return jsonb_build_object('ok', false, 'reason', 'files_off'); end if;
      execute 'select exists (select 1 from storage.objects where bucket_id = ''expense-receipts'' and name = $1)' into ok using f;
      if split_part(f, '/', 1) <> uid::text or not ok then return jsonb_build_object('ok', false, 'reason', 'file'); end if;
    end if;
    n.receipt_url := f;
  end if;
  if o.id is not null then
    perform public.razom_expense_retire(o);
    n.replaces_id := (select id from public.expenses where id = o.id);
  end if;
  insert into public.expenses select n.*;
  return jsonb_build_object('ok', true, 'id', n.id);
exception when check_violation or not_null_violation or invalid_text_representation or datetime_field_overflow or invalid_datetime_format or numeric_value_out_of_range then
  return jsonb_build_object('ok', false, 'reason', 'input');
end $$;

create or replace function public.razom_finance(p_from date, p_to date, p_detail boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); rl text; adm boolean; me uuid; edit boolean := public.razom_expense_edit_ok(); r jsonb;
begin
  select role into rl from public.profiles where id = uid;
  if rl is null or rl not in ('translator', 'admin') then raise exception 'RAZOM_WS:access'; end if;
  if p_from is null or p_to is null or p_from > p_to or p_to - p_from > 3700 then raise exception 'RAZOM_WS:date'; end if;
  adm := public.razom_is_admin(); me := case when adm then public.razom_owner_uid() else uid end;
  with
  a as materialized (select * from public.razom_fin_rows(p_from, p_to, case when adm then null else uid end)),
  x as (
    select a.d, a.kind, a.src, a.order_id, a.number, a.title, a.who, a.method, a.status, a.income, a.fee, 0::numeric as expense, a.used, false as receipt, null::text as category from a where a.own in (me, uid)
    -- Provision aus Aufträgen anderer Dolmetscher ist beim Inhaber Einnahme
    union all select a.d, case when a.fee < 0 then 'refund' else 'income' end, 'commission', a.order_id, a.number, null, coalesce(p.full_name, ''), a.method, a.status, a.fee, 0, 0, 0, false, null
      from a left join public.profiles p on p.id = a.own where adm and a.src = 'commission' and a.own not in (me, uid)
    union all select e.date, 'expense', 'expense', null, null, e.description, '', e.payment_method, 'paid', 0, 0, e.amount, 0, e.receipt_url is not null, e.category
      from public.expenses e where e.deleted_at is null and e.date between p_from and p_to and ((e.scope = 'platform' and adm) or (e.scope = 'translator' and e.user_id = uid and (e.origin = 'addon' or edit)))
  ),
  t as (
    select coalesce(sum(income), 0) as income, coalesce(sum(fee), 0) as fee, coalesce(sum(expense), 0) as expense, coalesce(sum(income - fee - expense), 0) as net, coalesce(sum(used), 0) as used,
           coalesce(sum(income) filter (where kind = 'refund'), 0) as refunds, coalesce(sum(income) filter (where src = 'tip'), 0) as tips, coalesce(sum(income) filter (where src = 'commission'), 0) as commission,
           coalesce(sum(fee) filter (where src = 'stripe'), 0) as stripe, count(*) as n, count(*) filter (where kind = 'expense' and not receipt) as no_receipt, count(*) filter (where status = 'undated') as undated from x
  )
  select jsonb_build_object('ok', true, 'from', p_from, 'to', p_to, 'admin', adm, 'files', public.razom_expense_files_ok(), 'edit', edit,
    'market', adm and coalesce((select marketplace_enabled from public.platform_settings order by id::text limit 1), false),
    'gmv', case when adm then (select coalesce(sum(a.income + a.used), 0) from a where a.src = 'order') end,
    'totals', (select to_jsonb(t) from t),
    'expenses', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'date', e.date, 'amount', e.amount, 'category', e.category, 'description', e.description, 'payment_method', e.payment_method, 'receipt', e.receipt_url, 'addon', e.origin = 'addon') order by e.date desc, e.created_at desc)
        from (select * from public.expenses e where e.deleted_at is null and e.date between p_from and p_to and ((e.scope = 'platform' and adm) or (e.scope = 'translator' and e.user_id = uid and (e.origin = 'addon' or edit))) order by e.date desc, e.created_at desc limit 500) e), '[]'::jsonb),
    'rows', case when p_detail then coalesce((select jsonb_agg(to_jsonb(y) order by y.d, y.order_id nulls last, y.kind desc, y.src) from (select * from x order by x.d limit 20000) y), '[]'::jsonb) end) into r;
  return r;
end $$;
