-- =====================================================================================
-- RAZOM · Teil 202: Einnahmen, Provision, Ausgaben und Ergebnis (Überschussrechnung, vor Steuern)
--   expenses            Betriebsausgaben. Dolmetscher: nur die eigenen (scope translator), Admin: nur die der Plattform (scope platform).
--                       Lesen per RLS, Schreiben nur über razom_expense_save / razom_expense_delete. Nach 24 Stunden wird nichts mehr
--                       überschrieben: eine Änderung legt eine neue Fassung an, die alte bleibt mit deleted_at stehen.
--   expense-receipts    privater Speicher für Belege, Pfad <konto>/<datei>; lesen darf nur, wer hochgeladen hat.
--                       Für Dolmetscher erst mit platform_settings.expense_receipts_on (Standard: aus).
--   stripe_fees         tatsächliche Stripe-Gebühr je Zahlung; der Bot-Cron holt sie bei Stripe ab (feeSweep).
--   razom_fin_rows      alle Geldbewegungen an einer Stelle (intern), gezählt am Tag des Geldeingangs wie in razom_income (Teil 145).
--   razom_finance       Karten, Ausgaben und Einzelposten eines Zeitraums für App, Export und „Weg zum Ziel“.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
alter table public.platform_settings add column if not exists expense_receipts_on boolean not null default false;

create table if not exists public.expenses (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  scope          text not null check (scope in ('platform', 'translator')),
  date           date not null,
  amount         numeric(12, 2) not null check (amount > 0 and amount <= 1000000),
  currency       text not null default 'EUR' check (currency = 'EUR'),
  category       text not null check (category in ('software', 'advertising', 'travel', 'office', 'accounting', 'fees', 'other')),
  description    text not null default '' check (char_length(description) <= 200),
  receipt_url    text check (receipt_url is null or char_length(receipt_url) <= 300),
  payment_method text not null default 'other' check (payment_method in ('cash', 'bank_transfer', 'card', 'paypal', 'stripe', 'other')),
  created_at     timestamptz not null default now(),
  deleted_at     timestamptz,
  replaces_id    uuid references public.expenses (id) on delete set null
);
comment on column public.expenses.receipt_url is 'Pfad im privaten Speicher expense-receipts, kein öffentlicher Link';
create index if not exists expenses_t202_user on public.expenses (user_id, date) where deleted_at is null;
alter table public.expenses enable row level security;
revoke all on public.expenses from public, anon, authenticated;
grant select on public.expenses to authenticated;
grant all on public.expenses to service_role;
drop policy if exists expenses_read on public.expenses;
create policy expenses_read on public.expenses for select to authenticated
  using ((scope = 'translator' and user_id = auth.uid()) or (scope = 'platform' and public.razom_is_admin()));

create table if not exists public.stripe_fees (
  ref        text primary key check (ref ~ '^(pi|cs|in)_'),
  order_id   text,
  fee        numeric(12, 2) check (fee >= 0),      -- leer = bei Stripe noch nicht abrufbar
  paid_on    date,
  tries      integer not null default 0,
  checked_at timestamptz not null default now()
);
alter table public.stripe_fees enable row level security;
revoke all on public.stripe_fees from public, anon, authenticated;
grant all on public.stripe_fees to service_role;

-- ---------- Belege ----------
create or replace function public.razom_expense_files_ok() returns boolean language sql stable security definer set search_path = public as $$
  select public.razom_is_admin() or (exists (select 1 from public.profiles where id = auth.uid() and role = 'translator' and erased_at is null)
     and coalesce((select expense_receipts_on from public.platform_settings order by id::text limit 1), false)) $$;
revoke all on function public.razom_expense_files_ok() from public, anon;
grant execute on function public.razom_expense_files_ok() to authenticated;
do $$ begin
  if to_regclass('storage.buckets') is null then return; end if;
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('expense-receipts', 'expense-receipts', false, 4194304, array['image/jpeg', 'application/pdf'])
    on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
  execute 'drop policy if exists "expense-receipts read" on storage.objects';
  execute 'create policy "expense-receipts read" on storage.objects for select to authenticated using (bucket_id = ''expense-receipts'' and (storage.foldername(name))[1] = auth.uid()::text)';
  execute 'drop policy if exists "expense-receipts insert" on storage.objects';
  execute 'create policy "expense-receipts insert" on storage.objects for insert to authenticated with check (bucket_id = ''expense-receipts'' and (storage.foldername(name))[1] = auth.uid()::text and public.razom_expense_files_ok())';
end $$;
-- kein Überschreiben und kein Löschen aus der App: verwaiste Dateien räumt telegram-bot (retentionSweep, täglich) über die Storage-API weg
create or replace function public.razom_expense_orphans() returns setof text language plpgsql stable security definer set search_path = public as $$
begin
  if to_regclass('storage.objects') is null then return; end if;
  return query execute $q$ select o.name::text from storage.objects o where o.bucket_id = 'expense-receipts' and o.created_at < now() - interval '1 day'
      and not exists (select 1 from public.expenses e where e.receipt_url = o.name) limit 1000 $q$;
end $$;
revoke all on function public.razom_expense_orphans() from public, anon, authenticated;
grant execute on function public.razom_expense_orphans() to service_role;

-- ---------- Ausgabe speichern: {id?, date, amount, category, description, payment_method, receipt?}; receipt fehlt = Beleg bleibt, leer = Beleg entfernen ----------
create or replace function public.razom_expense_retire(e public.expenses) returns void language plpgsql security definer set search_path = public as $$
begin
  if e.created_at > now() - interval '24 hours' then delete from public.expenses where id = e.id;
  else update public.expenses set deleted_at = now() where id = e.id; end if;
end $$;
revoke all on function public.razom_expense_retire(public.expenses) from public, anon, authenticated;

create or replace function public.razom_expense_mine(p_id uuid) returns public.expenses language sql volatile security definer set search_path = public as $$
  select * from public.expenses e where e.id = p_id and e.deleted_at is null and ((e.scope = 'translator' and e.user_id = auth.uid()) or (e.scope = 'platform' and public.razom_is_admin())) for update $$;
revoke all on function public.razom_expense_mine(uuid) from public, anon, authenticated;

create or replace function public.razom_expense_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); rl text; o public.expenses; n public.expenses; f text; ok boolean;
begin
  select role into rl from public.profiles where id = uid and erased_at is null;
  if rl is null or rl not in ('translator', 'admin') then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if nullif(p ->> 'id', '') is not null then
    o := public.razom_expense_mine((p ->> 'id')::uuid);
    if o.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  end if;
  if not public.razom_rate_hit('db:expense:' || uid::text, 300, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  n.id := gen_random_uuid(); n.user_id := coalesce(o.user_id, uid); n.scope := coalesce(o.scope, case when rl = 'admin' then 'platform' else 'translator' end);
  n.date := (p ->> 'date')::date; n.amount := round((p ->> 'amount')::numeric, 2); n.currency := 'EUR'; n.category := p ->> 'category';
  n.description := left(btrim(regexp_replace(coalesce(p ->> 'description', ''), '[[:cntrl:]]+', ' ', 'g')), 200);
  n.payment_method := coalesce(nullif(p ->> 'payment_method', ''), 'other'); n.receipt_url := o.receipt_url; n.created_at := now();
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

create or replace function public.razom_expense_delete(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o public.expenses := public.razom_expense_mine(p_id);
begin
  if o.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  perform public.razom_expense_retire(o);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_expense_save(jsonb), public.razom_expense_delete(uuid) from public, anon;
grant execute on function public.razom_expense_save(jsonb), public.razom_expense_delete(uuid) to authenticated;

-- ---------- Stripe-Gebühren: was fehlt noch, was kam zurück (nur service_role) ----------
create or replace function public.razom_stripe_fee_todo(p_limit integer default 10) returns table (ref text, order_id text)
  language sql stable security definer set search_path = public as $$
  select x.ref, min(x.oid) from (
      select o.stripe_payment_intent_id as ref, o.id::text as oid from public.orders o where o.payment_status in ('escrow_held', 'paid_out', 'refunded')
      union all select q.stripe_payment_intent_id, q.order_id from public.order_prepayments q
      union all select h.stripe_session_id, null from public.client_hour_packages h where h.source = 'stripe'
      union all select u.stripe_invoice_id, null from public.client_usage_logs u) x
    left join public.stripe_fees f on f.ref = x.ref
   where x.ref ~ '^(pi|cs|in)_' and f.fee is null and (f.ref is null or (f.tries < 60 and f.checked_at < now() - f.tries * interval '10 minutes'))
   group by x.ref limit least(greatest(coalesce(p_limit, 10), 1), 50) $$;
create or replace function public.razom_stripe_fee_save(p_ref text, p_order text, p_fee_cents bigint, p_paid_at timestamptz) returns void
  language sql security definer set search_path = public as $$
  insert into public.stripe_fees as f (ref, order_id, fee, paid_on, tries) values (p_ref, p_order, p_fee_cents / 100.0, (p_paid_at at time zone 'Europe/Berlin')::date, 1)
  on conflict (ref) do update set fee = coalesce(excluded.fee, f.fee), paid_on = coalesce(excluded.paid_on, f.paid_on), tries = f.tries + 1, checked_at = now() $$;
revoke all on function public.razom_stripe_fee_todo(integer), public.razom_stripe_fee_save(text, text, bigint, timestamptz) from public, anon, authenticated;
grant execute on function public.razom_stripe_fee_todo(integer), public.razom_stripe_fee_save(text, text, bigint, timestamptz) to service_role;

-- ---------- Alle Geldbewegungen ----------
-- own = wem das Geld gehört (Aufträge des Standard-Dolmetschers gehören dem Inhaber, wie razom_tr_inbox). Ein Auftrag zählt nur einmal:
-- eingetragene Zahlungen > Online-Zahlung (nur der Rest) > alte Rechnung > bloßer Zahlungsvermerk.
create or replace function public.razom_fin_rows(p_from date, p_to date, p_who uuid) returns table (d date, kind text, src text, own uuid, order_id text, number text, title text, who text, method text, status text, income numeric, fee numeric, used numeric)
  language sql stable security definer set search_path = public as $$
  with o as (
    select x.j ->> 'id' as id, coalesce(public.razom_tr_inbox(public.razom_uuid(x.j ->> 'translator_id')), public.razom_owner_uid()) as own, coalesce(x.j ->> 'payment_status', '') as ps, x.j ->> 'stripe_payment_intent_id' as pi,
           (nullif(x.j ->> 'fee_locked_at', '')::timestamptz at time zone 'Europe/Berlin')::date as locked, coalesce(nullif(public.razom_num(x.j ->> 'gross_amount'), 0), public.razom_num(x.j ->> 'agreed_price')) as gross,
           public.razom_num(x.j ->> 'platform_fee') as pfee, coalesce(x.j ->> 'client_name', '') as cname, x.j
      from (select to_jsonb(z) as j from public.orders z) x
  ),
  acc as (
    select a.order_id, a.subtotal, a.total, dd.number, coalesce(nullif(dd.snapshot_json -> 'buyer' ->> 'name', ''), a.buyer ->> 'name') as buyer,
           (select string_agg(t.title, ', ') from (select i.title from public.order_items i where i.order_id = a.order_id and i.item_type <> 'discount' group by i.title order by max(i.total) desc limit 3) t) as title
      from public.order_accounts a left join public.documents dd on dd.id = a.document_id
  ),
  pay as (select y.*, q.id is not null as online from public.order_payments y left join public.order_prepayments q on q.payment_id = y.id where y.deleted_at is null),
  onl as (   -- Restbetrag, der online kam und nicht schon als Zahlung eingetragen ist
    select o.*, round(o.gross - coalesce((select sum(p.amount) from pay p where p.order_id = o.id and p.method <> 'Guthaben'), 0), 2) as rest,
           o.ps = 'refunded' and not exists (select 1 from public.order_prepayments q where q.stripe_payment_intent_id = o.pi) as back
      from o where o.locked is not null and (o.ps in ('escrow_held', 'paid_out') or (o.ps = 'refunded' and o.pi is not null))
  ),
  inv as (   -- Rechnungen vor Teil 139 ohne Zahlungseintrag
    select i.* from public.invoices i
     where i.kind <> 'credit_note' and coalesce(i.app_meta ->> 'kind', '') <> 'platform_fee' and (i.payment_status = 'bezahlt' or (i.kind = 'receipt' and i.payment_status <> 'offen'))
       and not exists (select 1 from public.documents dd where dd.invoice_id = i.id) and not exists (select 1 from pay p where p.order_id = i.order_id) and not exists (select 1 from onl where onl.id = i.order_id)
  ),
  mark as (
    select o.*, a.total as atotal, a.subtotal, public.razom_date(o.j ->> 'order_date') as od, public.razom_date(o.j ->> 'created_at') as cd, coalesce(public.razom_date(o.j ->> 'paid_confirmed_at'), public.razom_date(o.j ->> 'paid_at')) as pd
      from o left join public.order_accounts a on a.order_id = o.id
     where (o.j ->> 'paid_confirmed_at' is not null or o.j ->> 'pay_mark' = 'bezahlt' or o.j ->> 'status' = 'bezahlt') and coalesce(o.j ->> 'status', '') <> 'storniert' and coalesce((o.j ->> 'is_volunteer')::boolean, false) is not true
       and not exists (select 1 from pay p where p.order_id = o.id) and not exists (select 1 from onl where onl.id = o.id) and not exists (select 1 from public.invoices i where i.order_id = o.id and i.kind <> 'credit_note')
  ),
  rz as (   -- Provisionsrechnungen von RAZOM zu Aufträgen, die nicht online bezahlt wurden: zählen erst, wenn sie bezahlt sind
    select i.*, c.issue_date as storno_on, c.number as storno_no from public.invoices i left join public.invoices c on c.cancels_invoice_id = i.id
     where i.kind <> 'credit_note' and i.app_meta ->> 'kind' = 'platform_fee' and i.paid_on is not null and i.buyer_id is not null and not exists (select 1 from onl where onl.id = i.order_id)
  ),
  adm as (select id from public.profiles where role = 'admin'),
  u (d, kind, src, own, order_id, number, title, who, method, status, income, fee, used) as (
    select p.paid_at, 'income', 'order', p.owner_id, p.order_id, a.number, a.title, coalesce(a.buyer, o.cname), case when p.online then 'stripe' else p.method end, case when p.method = 'Guthaben' then 'credit' else 'paid' end,
           case when p.method = 'Guthaben' then 0 else p.amount end, 0, case when p.method = 'Guthaben' then p.amount else 0 end
      from pay p left join acc a on a.order_id = p.order_id left join o on o.id = p.order_id where p.amount > 0
    union all select p.paid_at, 'income', 'tip', p.owner_id, p.order_id, a.number, null, coalesce(a.buyer, o.cname), p.method, 'paid', p.tip_amount, 0, 0 from pay p left join acc a on a.order_id = p.order_id left join o on o.id = p.order_id where p.tip_amount > 0
    union all select p.paid_at, 'income', 'topup', p.owner_id, p.order_id, a.number, null, coalesce(a.buyer, o.cname), p.method, 'paid', p.credit_amount, 0, 0 from pay p left join acc a on a.order_id = p.order_id left join o on o.id = p.order_id where p.credit_amount > 0
    union all select x.locked, 'income', 'order', x.own, x.id, a.number, a.title, coalesce(a.buyer, x.cname), 'stripe', case when x.back then 'refunded' else 'paid' end, x.rest, 0, 0 from onl x left join acc a on a.order_id = x.id where x.rest > 0 and (x.ps <> 'refunded' or x.back)
    union all select coalesce(public.razom_date(x.j ->> 'cancelled_at'), public.razom_date(x.j ->> 'withdrawn_at'), x.locked), 'refund', 'order', x.own, x.id, a.number, a.title, coalesce(a.buyer, x.cname), 'stripe', 'refunded', -x.rest, 0, 0 from onl x left join acc a on a.order_id = x.id where x.rest > 0 and x.back
    -- Anzahlungen, die zurückgingen: Eingang und Rückzahlung stehen beide in der Liste
    union all select (q.paid_at at time zone 'Europe/Berlin')::date, 'income', 'order', coalesce(p.owner_id, public.razom_tr_inbox(q.translator_id)), q.order_id, null, null, coalesce(o.cname, ''), 'stripe', q.status, q.amount, 0, 0
      from public.order_prepayments q left join public.order_payments p on p.id = q.payment_id left join o on o.id = q.order_id where q.paid_at is not null and q.status in ('refund_due', 'refunded')
    union all select (q.refunded_at at time zone 'Europe/Berlin')::date, 'refund', 'order', coalesce(p.owner_id, public.razom_tr_inbox(q.translator_id)), q.order_id, null, null, coalesce(o.cname, ''), 'stripe', 'refunded', -q.amount, 0, 0
      from public.order_prepayments q left join public.order_payments p on p.id = q.payment_id left join o on o.id = q.order_id where q.paid_at is not null and q.status = 'refunded'
    union all select coalesce(i.paid_on, i.issue_date), 'income', 'order', i.issuer_id, i.order_id, i.number, null, coalesce(i.buyer ->> 'name', ''), coalesce(i.payment_method, ''), 'paid', i.gross_total, 0, 0 from inv i
    union all select c.issue_date, 'refund', 'order', i.issuer_id, i.order_id, c.number, null, coalesce(i.buyer ->> 'name', ''), coalesce(i.payment_method, ''), 'storno', -i.gross_total, 0, 0 from inv i join public.invoices c on c.cancels_invoice_id = i.id
    union all select coalesce(m.pd, case when m.od <= public.razom_berlin_today() then m.od end, m.cd), 'income', 'order', m.own, m.id, a.number, a.title, coalesce(a.buyer, m.cname), coalesce(m.j ->> 'paid_method', ''), case when m.pd is null then 'undated' else 'paid' end, x.amt, 0, 0
      from mark m left join acc a on a.order_id = m.id cross join lateral (select round(case when m.subtotal > 0 then m.atotal else coalesce(nullif(m.gross, 0), public.razom_num(m.j ->> 'estimate_min')) end, 2) as amt) x where x.amt > 0
    -- nur Inhaber: Vorauszahlungen, Stundenpakete, Abos, gesammelte Kleinbeträge
    union all select (l.created_at at time zone 'Europe/Berlin')::date, case when l.delta_balance < 0 then 'refund' else 'income' end, 'topup', public.razom_owner_uid(), null, null, null, coalesce(c.full_name, ''), coalesce(l.pay_method, ''), case when l.delta_balance < 0 then 'refunded' else 'paid' end, l.delta_balance, 0, 0
      from public.client_balance_log l left join public.profiles c on c.id = l.profile_id where l.kind in ('prepay', 'prepay_out') and coalesce(l.order_id, '') = '' and l.delta_balance <> 0
    union all select (h.created_at at time zone 'Europe/Berlin')::date, 'income', 'package', public.razom_owner_uid(), null, null, h.name, coalesce(c.full_name, ''), 'stripe', 'paid', h.price_eur, 0, 0 from public.client_hour_packages h left join public.clients c on c.id = h.client_id where h.source = 'stripe' and h.price_eur > 0
    union all select (g.created_at at time zone 'Europe/Berlin')::date, 'income', case when g.type = 'payment' then 'usage' else 'sub' end, public.razom_owner_uid(), null, null, null, coalesce(c.full_name, ''), case when g.type = 'payment' then '' else 'stripe' end, 'paid', x.amt, 0, 0
      from public.client_usage_logs g left join public.clients c on c.id = g.client_id cross join lateral (select case when g.type = 'payment' then abs(g.amount_eur) else substring(g.note from '(\d+\.\d\d) €')::numeric end as amt) x
     where (g.type = 'payment' or (g.type = 'renewal' and g.stripe_invoice_id is not null)) and x.amt > 0
    -- Provision von RAZOM (nicht für eigene Aufträge des Inhabers)
    union all select x.locked, 'fee', 'commission', x.own, x.id, x.j ->> 'fee_invoice_number', null, '', 'stripe', 'withheld', 0, x.pfee, 0 from onl x where x.ps <> 'refunded' and x.pfee > 0 and x.own not in (select id from adm)
    union all select r.paid_on, 'fee', 'commission', r.buyer_id, r.order_id, r.number, null, '', coalesce(r.payment_method, ''), 'paid', 0, r.gross_total, 0 from rz r where r.buyer_id not in (select id from adm)
    union all select r.storno_on, 'fee', 'commission', r.buyer_id, r.order_id, r.storno_no, null, '', coalesce(r.payment_method, ''), 'storno', 0, -r.gross_total, 0 from rz r where r.storno_on is not null and r.buyer_id not in (select id from adm)
    -- Stripe zieht seine Gebühr RAZOM ab
    union all select f.paid_on, 'fee', 'stripe', public.razom_owner_uid(), f.order_id, null, null, 'Stripe', 'stripe', 'withheld', 0, f.fee, 0 from public.stripe_fees f where f.fee > 0
  )
  select u.d, u.kind, u.src, u.own, u.order_id, u.number, u.title, case when p.erased_at is not null then '' else u.who end, u.method, u.status, u.income, u.fee, u.used
    from u left join o on o.id = u.order_id left join public.profiles p on p.id = public.razom_uuid(o.j ->> 'client_id')
   where u.d between p_from and p_to and (p_who is null or u.own = p_who) $$;
revoke all on function public.razom_fin_rows(date, date, uuid) from public, anon, authenticated;

create or replace function public.razom_finance(p_from date, p_to date, p_detail boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); rl text; adm boolean; me uuid; r jsonb;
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
      from public.expenses e where e.deleted_at is null and e.date between p_from and p_to and ((e.scope = 'platform' and adm) or (e.scope = 'translator' and e.user_id = uid))
  ),
  t as (
    select coalesce(sum(income), 0) as income, coalesce(sum(fee), 0) as fee, coalesce(sum(expense), 0) as expense, coalesce(sum(income - fee - expense), 0) as net, coalesce(sum(used), 0) as used,
           coalesce(sum(income) filter (where kind = 'refund'), 0) as refunds, coalesce(sum(income) filter (where src = 'tip'), 0) as tips, coalesce(sum(income) filter (where src = 'commission'), 0) as commission,
           coalesce(sum(fee) filter (where src = 'stripe'), 0) as stripe, count(*) as n, count(*) filter (where kind = 'expense' and not receipt) as no_receipt, count(*) filter (where status = 'undated') as undated from x
  )
  select jsonb_build_object('ok', true, 'from', p_from, 'to', p_to, 'admin', adm, 'files', public.razom_expense_files_ok(),
    'market', adm and coalesce((select marketplace_enabled from public.platform_settings order by id::text limit 1), false),
    'gmv', case when adm then (select coalesce(sum(a.income + a.used), 0) from a where a.src = 'order') end,
    'totals', (select to_jsonb(t) from t),
    'expenses', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'date', e.date, 'amount', e.amount, 'category', e.category, 'description', e.description, 'payment_method', e.payment_method, 'receipt', e.receipt_url) order by e.date desc, e.created_at desc)
        from (select * from public.expenses e where e.deleted_at is null and e.date between p_from and p_to and ((e.scope = 'platform' and adm) or (e.scope = 'translator' and e.user_id = uid)) order by e.date desc, e.created_at desc limit 500) e), '[]'::jsonb),
    'rows', case when p_detail then coalesce((select jsonb_agg(to_jsonb(y) order by y.d, y.order_id nulls last, y.kind desc, y.src) from (select * from x order by x.d limit 20000) y), '[]'::jsonb) end) into r;
  return r;
end $$;
revoke all on function public.razom_finance(date, date, boolean) from public, anon;
grant execute on function public.razom_finance(date, date, boolean) to authenticated;

-- ---------- „Weg zum Ziel“: Umsatz aller bezahlten Aufträge und Ergebnis des Monats ----------
do $$ begin
  if to_regprocedure('public.razom_roadmap_metrics_t201()') is null then alter function public.razom_roadmap_metrics() rename to razom_roadmap_metrics_t201; end if;
end $$;
create or replace function public.razom_roadmap_metrics() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r jsonb := public.razom_roadmap_metrics_t201(); f jsonb;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  f := public.razom_finance(date_trunc('month', public.razom_berlin_today())::date, public.razom_berlin_today());
  return r || jsonb_build_object('gmv', f -> 'gmv', 'income', f -> 'totals' -> 'income', 'fee', f -> 'totals' -> 'fee', 'expense', f -> 'totals' -> 'expense', 'net', f -> 'totals' -> 'net');
end $$;
revoke all on function public.razom_roadmap_metrics_t201() from public, anon, authenticated;
revoke all on function public.razom_roadmap_metrics() from public, anon;
grant execute on function public.razom_roadmap_metrics() to authenticated;

-- ---------- Auskunft, Löschung, Aufbewahrung ----------
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t199()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t199; end if;
  if to_regprocedure('public.razom_retention_run_t199()') is null then alter function public.razom_retention_run() rename to razom_retention_run_t199; end if;
end $$;
create or replace function public.razom_my_data_export() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t199();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,expenses}', public.razom_rows('expenses', 'user_id::text = $1', auth.uid()::text));
end $$;
create or replace function public.razom_retention_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_retention_run_t199(); n integer;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  delete from public.expenses where date < date_trunc('year', public.razom_berlin_today())::date - interval '10 years'; get diagnostics n = row_count;   -- § 147 AO: 10 Jahre nach Jahresende
  return jsonb_set(r, '{deleted}', coalesce(r -> 'deleted', '{}'::jsonb) || jsonb_build_object('expenses', n));
end $$;
revoke all on function public.razom_my_data_export_t199(), public.razom_retention_run_t199() from public, anon, authenticated;
revoke all on function public.razom_my_data_export(), public.razom_retention_run() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;
grant execute on function public.razom_retention_run() to authenticated, service_role;

-- Ausgaben eines Dolmetschers sind seine eigene Buchführung: mit dem Konto gelöscht (die Belegdateien räumt der Bot weg)
create or replace function public.profiles_t202_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin delete from public.expenses where user_id = new.id and scope = 'translator'; return null; end $$;
revoke all on function public.profiles_t202_erase() from public, anon, authenticated;
drop trigger if exists profiles_t202_erase on public.profiles;
create trigger profiles_t202_erase after update of erased_at on public.profiles for each row when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t202_erase();

notify pgrst, 'reload schema';
