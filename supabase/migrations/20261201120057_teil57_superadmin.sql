-- =====================================================================================
-- Teil 57: Pult des Super-Admins
--   1. translator_fee_overrides: individueller Provisionssatz je Dolmetscher (z. B. 0 % für einen Test),
--      optional befristet. Eigene Tabelle, damit der Satz nicht über öffentliche Profilabfragen sichtbar wird.
--      RLS: Admin alles, Dolmetscher liest nur den eigenen Satz.
--   2. razom_fee_pct_order(): individueller Satz hat Vorrang vor Tarif und Freikontingent
--      (Pilot und Launch-Aktion bleiben 0 %). Bereits festgeschriebene Aufträge (fee_locked_at) bleiben unverändert.
--   3. admin_set_fee_override(): Setzen/Entfernen mit Protokoll (fee_override_log).
--   4. admin_live(): Echtzeit-Übersicht für den Admin – letzte Aufträge, Rechnungen aller Aussteller und Auszahlungen.
--   5. Realtime: orders und invoices in der Publikation supabase_realtime (RLS gilt auch für Realtime).
-- Idempotent.
-- =====================================================================================

-- ---------- 1. Individuelle Provisionssätze ----------
create table if not exists public.translator_fee_overrides (
  translator_id uuid primary key references public.profiles(id) on delete cascade,
  fee_pct       numeric(5,2) not null check (fee_pct between 0 and 30),
  valid_until   date,
  note          text not null default '' check (char_length(note) <= 300),
  set_by        uuid,
  updated_at    timestamptz not null default now()
);
alter table public.translator_fee_overrides enable row level security;
drop policy if exists "admin all" on public.translator_fee_overrides;
create policy "admin all" on public.translator_fee_overrides for all to authenticated
  using (public.razom_is_admin()) with check (public.razom_is_admin());
drop policy if exists "own read" on public.translator_fee_overrides;
create policy "own read" on public.translator_fee_overrides for select to authenticated using (translator_id = auth.uid());
revoke all on public.translator_fee_overrides from anon;
grant select on public.translator_fee_overrides to authenticated;

create table if not exists public.fee_override_log (
  id            bigint generated always as identity primary key,
  translator_id uuid not null,
  old_pct       numeric(5,2),
  new_pct       numeric(5,2),
  valid_until   date,
  note          text not null default '',
  changed_by    uuid,
  changed_at    timestamptz not null default now()
);
alter table public.fee_override_log enable row level security;
drop policy if exists "admin read" on public.fee_override_log;
create policy "admin read" on public.fee_override_log for select to authenticated using (public.razom_is_admin());
revoke all on public.fee_override_log from anon;
grant select on public.fee_override_log to authenticated;

-- gültiger individueller Satz (Stichtag: Kalendertag in Europe/Berlin), sonst null
create or replace function public.razom_fee_override(p_translator uuid) returns numeric
  language sql stable security definer set search_path = public as $$
  select f.fee_pct from public.translator_fee_overrides f
  where f.translator_id = p_translator
    and (f.valid_until is null or f.valid_until >= (now() at time zone 'Europe/Berlin')::date);
$$;
revoke all on function public.razom_fee_override(uuid) from public, anon;
grant execute on function public.razom_fee_override(uuid) to authenticated, service_role;

-- ---------- 2. Satz je Auftrag (ersetzt die Fassung aus Teil 50) ----------
create or replace function public.razom_fee_pct_order(p_translator uuid, p_pilot boolean, p_order_id text) returns numeric
  language plpgsql stable security definer set search_path = public as $$
declare s jsonb; pl text; free int; ov numeric;
begin
  if coalesce(p_pilot, false) then return 0; end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id = 'main') desc limit 1;
  if s is null then s := '{}'::jsonb; end if;
  if coalesce((s->>'launch_promo_zero_fee')::boolean, false) then return 0; end if;
  ov := public.razom_fee_override(p_translator);                       -- Teil 57: individueller Satz
  if ov is not null then return ov; end if;
  pl := public.razom_plan(p_translator);
  if pl = 'business' then return coalesce((s->>'commission_business_pct')::numeric, 5); end if;
  if pl = 'pro' then return coalesce((s->>'commission_pro_pct')::numeric, 10); end if;
  free := coalesce((s->>'start_free_orders')::int, 5);
  if free > 0 and public.razom_paid_orders_month(p_translator, p_order_id) < free then return 0; end if;
  return coalesce((s->>'commission_basis_pct')::numeric, 15);
end $$;
revoke all on function public.razom_fee_pct_order(uuid, boolean, text) from public, anon;
grant execute on function public.razom_fee_pct_order(uuid, boolean, text) to authenticated, service_role;

-- ---------- 3. Setzen / Entfernen (nur Admin) ----------
create or replace function public.admin_set_fee_override(p_translator uuid, p_pct numeric, p_until date default null, p_note text default '')
  returns jsonb language plpgsql security definer set search_path = public as $$
declare old_v numeric;
begin
  if not public.razom_is_admin() then raise exception 'nur für Admins' using errcode = '42501'; end if;
  if not exists (select 1 from public.profiles where id = p_translator and role = 'translator') then
    raise exception 'Dolmetscher nicht gefunden' using errcode = 'P0002';
  end if;
  if p_pct is not null and (p_pct < 0 or p_pct > 30) then raise exception 'Satz muss zwischen 0 und 30 %% liegen' using errcode = '22023'; end if;
  select fee_pct into old_v from public.translator_fee_overrides where translator_id = p_translator;
  if p_pct is null then
    delete from public.translator_fee_overrides where translator_id = p_translator;
  else
    insert into public.translator_fee_overrides (translator_id, fee_pct, valid_until, note, set_by, updated_at)
    values (p_translator, round(p_pct, 2), p_until, left(coalesce(p_note, ''), 300), auth.uid(), now())
    on conflict (translator_id) do update set fee_pct = excluded.fee_pct, valid_until = excluded.valid_until,
      note = excluded.note, set_by = excluded.set_by, updated_at = now();
  end if;
  insert into public.fee_override_log (translator_id, old_pct, new_pct, valid_until, note, changed_by)
  values (p_translator, old_v, case when p_pct is null then null else round(p_pct, 2) end, p_until, left(coalesce(p_note, ''), 300), auth.uid());
  return jsonb_build_object('ok', true, 'translator_id', p_translator, 'fee_pct', p_pct, 'valid_until', p_until);
end $$;
revoke all on function public.admin_set_fee_override(uuid, numeric, date, text) from public, anon;
grant execute on function public.admin_set_fee_override(uuid, numeric, date, text) to authenticated;

-- ---------- 4. Echtzeit-Übersicht ----------
-- Spalten werden über to_jsonb gelesen, damit ältere Datenbanken ohne einzelne Spalten nicht scheitern.
create or replace function public.admin_live(p_limit integer default 40) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare lim int := least(greatest(coalesce(p_limit, 40), 5), 200); res jsonb;
begin
  if not public.razom_is_admin() then raise exception 'nur für Admins' using errcode = '42501'; end if;
  with o as (
    select to_jsonb(x) j from public.orders x
  ), ord as (
    select j from o order by coalesce(j->>'updated_at', j->>'created_at') desc nulls last limit lim
  ), pay as (
    select j from o where coalesce(j->>'payout_status', '') <> ''
    order by coalesce(j->>'payout_released_at', j->>'payout_due_at', j->>'created_at') desc nulls last limit lim
  ), inv as (
    select i.id, i.number, i.kind, i.issue_date, i.gross_total, i.order_id, i.created_at, i.cancels_invoice_id,
           coalesce(nullif(p.company_name, ''), p.full_name, i.seller->>'name') issuer, i.buyer->>'name' buyer
    from public.invoices i left join public.profiles p on p.id = i.issuer_id
    order by i.created_at desc limit lim
  )
  select jsonb_build_object(
    'at', now(),
    'pilot_mode', public.razom_pilot_on(),
    'orders', coalesce((select jsonb_agg(jsonb_build_object(
        'id', j->>'id', 'status', j->>'status', 'payment_status', j->>'payment_status', 'created_at', j->>'created_at',
        'updated_at', j->>'updated_at', 'order_date', j->>'order_date', 'event_time', j->>'event_time', 'language', j->>'language',
        'client_name', j->>'client_name', 'translator_name', j->>'translator_name', 'price', j->>'price',
        'gross_amount', j->>'gross_amount', 'platform_fee', j->>'platform_fee', 'fee_percent', j->>'fee_percent',
        'payout_status', j->>'payout_status', 'is_pilot', j->>'is_pilot')) from ord), '[]'::jsonb),
    'payouts', coalesce((select jsonb_agg(jsonb_build_object(
        'id', j->>'id', 'translator_name', j->>'translator_name', 'net_payout', j->>'net_payout', 'gross_amount', j->>'gross_amount',
        'payout_status', j->>'payout_status', 'payout_due_at', j->>'payout_due_at', 'payout_released_at', j->>'payout_released_at',
        'payout_error', j->>'payout_error', 'stripe_transfer_id', j->>'stripe_transfer_id')) from pay), '[]'::jsonb),
    'invoices', coalesce((select jsonb_agg(to_jsonb(inv)) from inv), '[]'::jsonb),
    'kpi', (select jsonb_build_object(
        'orders_today', count(*) filter (where (j->>'created_at')::timestamptz >= date_trunc('day', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin'),
        'open', count(*) filter (where j->>'status' = 'offen'),
        'active', count(*) filter (where j->>'status' = 'angenommen'),
        'held_sum', coalesce(sum((j->>'gross_amount')::numeric) filter (where j->>'payment_status' = 'escrow_held'), 0),
        'payout_pending', count(*) filter (where j->>'payout_status' in ('pending', 'held')),
        'payout_failed', count(*) filter (where j->>'payout_status' = 'failed'))
      from o)
  ) into res;
  return res;
end $$;
revoke all on function public.admin_live(integer) from public, anon;
grant execute on function public.admin_live(integer) to authenticated;

-- ---------- 5. Realtime (Änderungssignal für den Admin; RLS schützt die Zeilen der übrigen Nutzer) ----------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'orders') then
      execute 'alter publication supabase_realtime add table public.orders';
    end if;
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'invoices') then
      execute 'alter publication supabase_realtime add table public.invoices';
    end if;
  else
    raise notice 'Teil 57: Publikation supabase_realtime fehlt – das Pult aktualisiert per Abfrage alle 20 Sekunden.';
  end if;
exception when others then
  raise notice 'Teil 57: Realtime nicht eingerichtet (%), das Pult aktualisiert per Abfrage.', sqlerrm;
end $$;
