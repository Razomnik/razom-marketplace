-- =====================================================================================
-- RAZOM · Teil 50: Tarife Start / Pro / Business und Konstruktor der Abrechnungseinheiten
--   1. platform_settings: Provision je Tarif (Start 15 %, Pro 10 %, Business 5 %),
--      Start: die ersten N bezahlten Aufträge pro Kalendermonat (Europe/Berlin) mit 0 % (Standard N = 5),
--      Abo-Preise (Pro 9 €/Monat bzw. 90 €/Jahr, Business 29 €/Monat bzw. 290 €/Jahr), Mindestlaufzeit 3 Monate.
--      Keine Unterscheidung zwischen „eigenen“ und über die Plattform gewonnenen Auftraggebern.
--   2. profiles: subscription_plan ('start' | 'pro' | 'business'), Abrechnung monatlich/jährlich, Laufzeit,
--      Mindestlaufzeit, Tarifwunsch des Dolmetschers. Tarif ändert nur der Admin (bzw. der Server).
--   3. razom_plan(), razom_fee_pct_order(): Satz je Auftrag; Trigger orders_teil49_fee nutzt ihn.
--   4. plan_usage(): Anzeige „x von 5 kostenlosen Aufträgen in diesem Monat genutzt“.
--   5. Fix aus Teil 49: razom_fee_pct las profiles.plan (gibt es nicht) statt subscription_plan.
--
-- Bezahlte Aufträge behalten ihren festgeschriebenen Satz (fee_locked_at). Idempotent.
-- Hinweis: Neue Sätze sind eine AGB-Änderung (§ 11) – Bestandsnutzer mindestens 15 Tage vorher informieren (§ 15).
-- =====================================================================================

-- ---------- 1. platform_settings ----------
alter table public.platform_settings add column if not exists commission_business_pct numeric(5,2) not null default 5;
alter table public.platform_settings add column if not exists start_free_orders integer not null default 5;
alter table public.platform_settings add column if not exists plan_pro_month      numeric(8,2) not null default 9;
alter table public.platform_settings add column if not exists plan_pro_year       numeric(8,2) not null default 90;
alter table public.platform_settings add column if not exists plan_business_month numeric(8,2) not null default 29;
alter table public.platform_settings add column if not exists plan_business_year  numeric(8,2) not null default 290;
alter table public.platform_settings add column if not exists plan_min_months     integer not null default 3;
alter table public.platform_settings add column if not exists tariff_version      integer not null default 50;

-- commission_basis_pct ist ab Teil 50 der Satz des Start-Tarifs
alter table public.platform_settings alter column commission_basis_pct set default 15;
alter table public.platform_settings alter column commission_pro_pct   set default 10;
do $$ begin
  -- Nur die alten Voreinstellungen (4,78 / 2,9) ersetzen, vom Admin gewählte Werte bleiben
  update public.platform_settings set commission_basis_pct = 15 where commission_basis_pct = 4.78;
  update public.platform_settings set commission_pro_pct = 10 where commission_pro_pct = 2.9;
  insert into public.platform_settings (id) values ('main') on conflict do nothing;
exception when others then raise notice 'Teil 50: platform_settings (%)', sqlerrm;
end $$;

do $$ begin
  alter table public.platform_settings add constraint platform_settings_teil50_ck check (
    commission_business_pct between 0 and 30 and start_free_orders between 0 and 100 and plan_min_months between 0 and 24
    and plan_pro_month >= 0 and plan_pro_year >= 0 and plan_business_month >= 0 and plan_business_year >= 0);
exception when duplicate_object then null; end $$;

-- ---------- 2. profiles ----------
alter table public.profiles add column if not exists subscription_plan text default 'start';
alter table public.profiles add column if not exists is_pro_plan boolean default false;
alter table public.profiles add column if not exists pro_until date;                 -- Ende der bezahlten Laufzeit (Pro/Business)
alter table public.profiles add column if not exists plan_billing text;              -- 'month' | 'year'
alter table public.profiles add column if not exists plan_started_at timestamptz;
alter table public.profiles add column if not exists plan_min_until date;            -- Mindestlaufzeit (3 Monate) bis
alter table public.profiles add column if not exists plan_requested text;            -- Wunsch des Dolmetschers
alter table public.profiles add column if not exists plan_requested_billing text;
alter table public.profiles add column if not exists plan_requested_at timestamptz;

do $$ begin
  perform set_config('razom.trusted', '1', true);
  update public.profiles set subscription_plan = 'start' where subscription_plan is null or subscription_plan not in ('start', 'pro', 'business');
  perform set_config('razom.trusted', '', true);
exception when others then perform set_config('razom.trusted', '', true); raise notice 'Teil 50: profiles (%)', sqlerrm;
end $$;
do $$ begin
  alter table public.profiles add constraint profiles_teil50_plan_ck check (
    (subscription_plan is null or subscription_plan in ('start', 'pro', 'business'))
    and (plan_billing is null or plan_billing in ('month', 'year'))
    and (plan_requested is null or plan_requested in ('start', 'pro', 'business'))
    and (plan_requested_billing is null or plan_requested_billing in ('month', 'year')));
exception when duplicate_object then null; end $$;

-- Tarif und Laufzeit setzt nur Admin/Server; der Dolmetscher darf nur einen Wunsch eintragen
create or replace function public.profiles_teil50_plan_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare months int;
begin
  if new.subscription_plan = 'basis' then new.subscription_plan := 'start'; end if;      -- Bezeichnung bis Teil 49
  if new.plan_requested = 'basis' then new.plan_requested := 'start'; end if;
  if new.plan_requested is null then new.plan_requested_billing := null; new.plan_requested_at := null;
  elsif tg_op = 'INSERT' or new.plan_requested is distinct from old.plan_requested
        or new.plan_requested_billing is distinct from old.plan_requested_billing then
    new.plan_requested_at := now();
    if new.plan_requested in ('pro', 'business') and new.plan_requested_billing is null then new.plan_requested_billing := 'month'; end if;
    if new.plan_requested = 'start' then new.plan_requested_billing := null; end if;
  end if;

  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then
    new.subscription_plan := coalesce(new.subscription_plan, 'start');
    new.is_pro_plan := new.subscription_plan in ('pro', 'business');
    if new.subscription_plan = 'start' then
      new.pro_until := null; new.plan_billing := null; new.plan_min_until := null;
      if tg_op = 'INSERT' or old.subscription_plan is distinct from 'start' then new.plan_started_at := null; end if;
    elsif tg_op = 'INSERT' or new.subscription_plan is distinct from old.subscription_plan then
      -- neuer bezahlter Tarif: Beginn und Mindestlaufzeit
      select coalesce(max(x.plan_min_months), 3) into months from public.platform_settings x;
      new.plan_billing := coalesce(new.plan_billing, 'month');
      new.plan_started_at := coalesce(case when tg_op = 'UPDATE' and new.plan_started_at is distinct from old.plan_started_at then new.plan_started_at end, now());
      if tg_op = 'INSERT' or new.plan_min_until is not distinct from old.plan_min_until then
        new.plan_min_until := ((new.plan_started_at at time zone 'Europe/Berlin')::date + make_interval(months => case when new.plan_billing = 'year' then 12 else months end))::date;
      end if;
    end if;
    -- erfüllter Wunsch wird gelöscht
    if new.plan_requested is not null and new.plan_requested = new.subscription_plan
       and (new.plan_requested = 'start' or new.plan_requested_billing is not distinct from new.plan_billing) then
      new.plan_requested := null; new.plan_requested_billing := null; new.plan_requested_at := null;
    end if;
    return new;
  end if;

  if tg_op = 'INSERT' then
    new.subscription_plan := 'start'; new.is_pro_plan := false; new.pro_until := null; new.plan_billing := null;
    new.plan_started_at := null; new.plan_min_until := null;
    return new;
  end if;
  new.subscription_plan := old.subscription_plan; new.is_pro_plan := old.is_pro_plan; new.pro_until := old.pro_until;
  new.plan_billing := old.plan_billing; new.plan_started_at := old.plan_started_at; new.plan_min_until := old.plan_min_until;
  return new;
end $$;
drop trigger if exists profiles_teil50_plan_guard on public.profiles;
create trigger profiles_teil50_plan_guard before insert or update on public.profiles for each row execute function public.profiles_teil50_plan_guard();

-- ---------- 3. Satz je Auftrag ----------
-- Gültiger Tarif: Pro/Business nur bis pro_until (falls gesetzt), sonst Start
create or replace function public.razom_plan(p_translator uuid) returns text
  language sql stable security definer set search_path = public as $$
  select coalesce((select case when p.subscription_plan in ('pro', 'business')
                                and (p.pro_until is null or p.pro_until >= (now() at time zone 'Europe/Berlin')::date)
                               then p.subscription_plan else 'start' end
                     from public.profiles p where p.id = p_translator), 'start');
$$;
grant execute on function public.razom_plan(uuid) to authenticated, service_role;

-- Bezahlte (festgeschriebene) Aufträge des Dolmetschers im laufenden Kalendermonat (Europe/Berlin), ohne Pilot
create or replace function public.razom_paid_orders_month(p_translator uuid, p_except text default null) returns integer
  language plpgsql stable security definer set search_path = public as $$
declare n int := 0; m0 timestamptz;
begin
  if p_translator is null or to_regclass('public.orders') is null then return 0; end if;
  m0 := date_trunc('month', now() at time zone 'Europe/Berlin') at time zone 'Europe/Berlin';
  execute 'select count(*) from public.orders o where to_jsonb(o)->>''translator_id'' = $1 and o.fee_locked_at >= $2
             and not coalesce(o.is_pilot, false) and o.id::text is distinct from $3'
    into n using p_translator::text, m0, p_except;
  return coalesce(n, 0);
end $$;
revoke all on function public.razom_paid_orders_month(uuid, text) from public, anon;
grant execute on function public.razom_paid_orders_month(uuid, text) to authenticated, service_role;

create or replace function public.razom_fee_pct_order(p_translator uuid, p_pilot boolean, p_order_id text) returns numeric
  language plpgsql stable security definer set search_path = public as $$
declare s jsonb; pl text; free int;
begin
  if coalesce(p_pilot, false) then return 0; end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id = 'main') desc limit 1;
  if s is null then s := '{}'::jsonb; end if;
  if coalesce((s->>'launch_promo_zero_fee')::boolean, false) then return 0; end if;
  pl := public.razom_plan(p_translator);
  if pl = 'business' then return coalesce((s->>'commission_business_pct')::numeric, 5); end if;
  if pl = 'pro' then return coalesce((s->>'commission_pro_pct')::numeric, 10); end if;
  free := coalesce((s->>'start_free_orders')::int, 5);
  if free > 0 and public.razom_paid_orders_month(p_translator, p_order_id) < free then return 0; end if;
  return coalesce((s->>'commission_basis_pct')::numeric, 15);
end $$;
revoke all on function public.razom_fee_pct_order(uuid, boolean, text) from public, anon;
grant execute on function public.razom_fee_pct_order(uuid, boolean, text) to authenticated, service_role;

-- Bisherige Signatur (fee_quote, Edge Functions) bleibt erhalten
create or replace function public.razom_fee_pct(p_translator uuid, p_pilot boolean default false) returns numeric
  language sql stable security definer set search_path = public as $$
  select public.razom_fee_pct_order(p_translator, p_pilot, null);
$$;
revoke all on function public.razom_fee_pct(uuid, boolean) from public, anon;
grant execute on function public.razom_fee_pct(uuid, boolean) to authenticated, service_role;

-- Trigger aus Teil 49, jetzt mit Satz je Auftrag (Start: Freikontingent) und Sperre je Dolmetscher beim Festschreiben
create or replace function public.orders_teil49_fee() returns trigger
  language plpgsql security definer set search_path = public as $$
declare
  n jsonb := to_jsonb(new); o jsonb;
  priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin();   -- Server, Webhook, Admin
  locked_before boolean := false; lock_now boolean; price numeric; pct numeric; fee numeric; tid uuid;
begin
  if tg_op = 'UPDATE' then o := to_jsonb(old); locked_before := old.fee_locked_at is not null; end if;

  if not priv then
    new.stripe_session_id        := case when o is null then null else old.stripe_session_id end;
    new.stripe_payment_intent_id := case when o is null then null else old.stripe_payment_intent_id end;
    new.fee_invoice_id           := case when o is null then null else old.fee_invoice_id end;
    new.fee_invoice_number       := case when o is null then null else old.fee_invoice_number end;
  end if;

  if locked_before then
    if not priv then
      new.gross_amount := old.gross_amount; new.platform_fee := old.platform_fee; new.net_payout := old.net_payout;
      new.fee_percent := old.fee_percent; new.fee_locked_at := old.fee_locked_at;
    elsif new.gross_amount is not null and new.platform_fee is not null then
      new.net_payout := round(new.gross_amount - new.platform_fee, 2);
    end if;
    return new;
  end if;

  lock_now := coalesce(n->>'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid');

  if priv and lock_now and new.fee_locked_at is not null and new.gross_amount is not null and new.platform_fee is not null then
    new.net_payout := round(new.gross_amount - new.platform_fee, 2);
  else
    price := public.razom_num(n->>'agreed_price');
    if price > 0 then
      tid := public.razom_uuid(n->>'translator_id');
      -- gleichzeitige Zahlungen desselben Dolmetschers nacheinander zählen (Freikontingent Start)
      if lock_now and tid is not null then perform pg_advisory_xact_lock(hashtextextended('razom.fee:' || tid::text, 0)); end if;
      pct := public.razom_fee_pct_order(tid, coalesce((n->>'is_pilot')::boolean, false), n->>'id');
      fee := round(price * pct / 100, 2);
      new.gross_amount := round(price, 2); new.fee_percent := pct; new.platform_fee := fee; new.net_payout := round(price - fee, 2);
    else
      new.gross_amount := null; new.fee_percent := null; new.platform_fee := null; new.net_payout := null;
    end if;
    new.fee_locked_at := case when lock_now and price > 0 then now() else null end;
  end if;

  if o is null or (new.platform_fee_amount is not distinct from old.platform_fee_amount
                   and new.translator_payout_amount is not distinct from old.translator_payout_amount) then
    new.platform_fee_amount := new.platform_fee; new.translator_payout_amount := new.net_payout;
  end if;
  return new;
end $$;

-- Vorschau für die Checkout-Funktion: Satz eines offenen Auftrags neu berechnen (Freikontingent kann sich geändert haben)
create or replace function public.order_fee_refresh(p_order_id text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare ord jsonb;
begin
  if to_regclass('public.orders') is null then return null; end if;
  execute 'select to_jsonb(o) from public.orders o where o.id::text = $1' into ord using p_order_id;
  if ord is null then return null; end if;
  if auth.uid() is not null and not public.razom_is_admin()
     and auth.uid()::text not in (coalesce(ord->>'client_id', ''), coalesce(ord->>'translator_id', '')) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if coalesce(ord->>'fee_locked_at', '') = '' then
    execute 'update public.orders set agreed_price = agreed_price where id::text = $1' using p_order_id;
    execute 'select to_jsonb(o) from public.orders o where o.id::text = $1' into ord using p_order_id;
  end if;
  return jsonb_build_object('gross', ord->'gross_amount', 'pct', ord->'fee_percent', 'fee', ord->'platform_fee', 'net', ord->'net_payout',
                            'locked', coalesce(ord->>'fee_locked_at', '') <> '');
end $$;
revoke all on function public.order_fee_refresh(text) from public, anon;
grant execute on function public.order_fee_refresh(text) to authenticated, service_role;

-- ---------- 4. Anzeige im Kabinett ----------
create or replace function public.plan_usage() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare s jsonb; uid uuid := auth.uid(); pl text; used int; free int;
begin
  if uid is null then return null; end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id = 'main') desc limit 1;
  pl := public.razom_plan(uid);
  used := public.razom_paid_orders_month(uid, null);
  free := coalesce((s->>'start_free_orders')::int, 5);
  return jsonb_build_object('plan', pl, 'paid_this_month', used, 'free_orders', free,
                            'free_left', case when pl = 'start' then greatest(free - used, 0) else 0 end,
                            'next_pct', public.razom_fee_pct_order(uid, false, null));
end $$;
revoke all on function public.plan_usage() from public, anon;
grant execute on function public.plan_usage() to authenticated;
