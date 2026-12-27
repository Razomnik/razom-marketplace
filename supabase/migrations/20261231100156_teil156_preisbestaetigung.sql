-- RAZOM · Teil 156: Der Kunde bestätigt den berechneten Preis oder wartet auf ein anderes Angebot
-- Läuft beim Merge automatisch (supabase-migrate.yml). Mehrfach ausführbar. Baut auf Teil 137, 145 und 149 auf.
--   1. order_price_offers: jede Bitte um Preisbestätigung mit Summe, Positionen und Antwort. orders.price_offer_id zeigt auf die offene.
--   2. razom_price_ask   – nach „Preis berechnen“: legt die Bitte an und schreibt die Nachricht in order_notices (Teil 149).
--      Ändern sich Preis, Dolmetscher oder Status, verfällt eine offene Bitte von selbst: Bestätigt wird nur der Preis, den der Kunde sieht.
--   3. razom_price_answer – Ja: price_confirmed_at, agb_accepted_at und billing_snapshot (Teil 137), der Auftrag geht an den Dolmetscher,
--      von dem der Preis stammt; arbeitet er nur mit Anzahlung, folgt der Ablauf aus Teil 149. „Ja“ geht nur in der App (§ 312j BGB).
--      Nein: Preis, Gutschein und Guthaben dieses Angebots werden gelöst, die Anfrage steht wieder in der Börse.
--      War schon ein Preis bestätigt und nur der neue wird abgelehnt, gilt der bestätigte weiter.

alter table public.orders add column if not exists price_offer_id uuid;
comment on column public.orders.price_offer_id is 'Teil 156: offene Bitte um Preisbestätigung (order_price_offers), setzt nur der Server';

create table if not exists public.order_price_offers (
  id            uuid primary key default gen_random_uuid(),
  order_id      text not null,
  translator_id uuid not null references auth.users (id) on delete cascade,
  client_id     uuid not null references auth.users (id) on delete cascade,
  total         numeric(12, 2) not null check (total >= 0),
  snapshot      jsonb not null,
  status        text not null default 'sent' check (status in ('sent', 'accepted', 'declined', 'cancelled')),
  created_at    timestamptz not null default now(),
  answered_at   timestamptz,
  consent       jsonb
);
create unique index if not exists order_price_offers_one on public.order_price_offers (order_id) where status = 'sent';
alter table public.order_price_offers enable row level security;
drop policy if exists order_price_offers_read on public.order_price_offers;
create policy order_price_offers_read on public.order_price_offers for select to authenticated using (client_id = auth.uid() or public.razom_is_admin());
revoke all on public.order_price_offers from public, anon, authenticated;
grant select on public.order_price_offers to authenticated;
grant all on public.order_price_offers to service_role;

alter table public.order_notices drop constraint if exists order_notices_event_check;
alter table public.order_notices add constraint order_notices_event_check check (event in ('prepay_ask', 'prepay_ok', 'prepay_paid', 'prepay_no', 'prepay_late', 'prepay_refund', 'returned',
  'price_ask', 'price_ok', 'price_yes', 'price_no'));

-- Name nach orders_b149_guard: Status und Dolmetscher stehen fest
create or replace function public.orders_b156_offer() returns trigger
  language plpgsql security definer set search_path = public as $$
declare tr uuid;
begin
  if tg_op = 'INSERT' then
    if not (auth.uid() is null or public.razom_trusted()) then new.price_offer_id := null; end if;
    return new;
  end if;
  if not public.razom_trusted() and auth.uid() is not null then new.price_offer_id := old.price_offer_id; end if;
  if old.price_offer_id is not null and new.price_offer_id is not distinct from old.price_offer_id then
    select translator_id into tr from public.order_price_offers where id = old.price_offer_id;
    if new.status not in ('offen', 'angenommen') or (new.translator_id is not null and new.translator_id is distinct from tr)
       or (old.status = 'angenommen' and new.status = 'offen')
       or public.razom_fixed_total(to_jsonb(new)) is distinct from public.razom_fixed_total(to_jsonb(old)) then
      update public.order_price_offers set status = 'cancelled', answered_at = now() where id = old.price_offer_id and status = 'sent';
      new.price_offer_id := null;
    end if;
  end if;
  return new;
end $$;
revoke all on function public.orders_b156_offer() from public, anon, authenticated;
drop trigger if exists orders_b156_offer on public.orders;
create trigger orders_b156_offer before insert or update on public.orders for each row execute function public.orders_b156_offer();

-- Gibt es zu dem Auftrag schon Geld (außer Guthaben und der Anzahlung) oder einen Beleg, klärt RAZOM den Preis persönlich
create or replace function public.razom_price_locked(p_order text) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.order_accounts a where a.order_id = p_order and a.document_id is not null)
      or exists (select 1 from public.order_payments y where y.order_id = p_order and y.deleted_at is null and y.method <> 'Guthaben')
      or exists (select 1 from public.orders o where o.id::text = p_order and coalesce(to_jsonb(o) ->> 'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid')) $$;
revoke all on function public.razom_price_locked(text) from public, anon, authenticated;

-- p_total: der eben gespeicherte Endbetrag. Weicht der Server ab, wurde noch nicht gespeichert.
create or replace function public.razom_price_ask(p_order text, p_total numeric) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; bd jsonb; tot numeric; tr uuid; st timestamptz; oid uuid; snap jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  if o is null or o ->> 'status' not in ('offen', 'angenommen') then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if coalesce(o ->> 'client_id', '') = '' then return jsonb_build_object('ok', false, 'reason', 'no_client'); end if;
  bd := o -> 'estimate_breakdown';
  if public.razom_num(o ->> 'agreed_price') > 0 or bd ->> 'src' is distinct from 'l67' or coalesce(bd ->> 'pending', '') in ('true', '1') or jsonb_typeof(bd -> 'total') is distinct from 'number' then
    return jsonb_build_object('ok', false, 'reason', 'price'); end if;
  tot := public.razom_fixed_total(o);
  if tot is distinct from round(p_total, 2) then return jsonb_build_object('ok', false, 'reason', 'changed'); end if;
  if coalesce(o ->> 'order_date', '') <> '' then st := public.razom_order_start(o); end if;
  if st <= now() or coalesce(o ->> 'service_done_at', '') <> '' then return jsonb_build_object('ok', false, 'reason', 'past'); end if;
  if public.razom_price_locked(p_order) then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  if o ->> 'price_confirmed_at' is not null and round(public.razom_num(o -> 'billing_snapshot' ->> 'total'), 2) = tot then return jsonb_build_object('ok', true, 'state', 'same'); end if;
  tr := coalesce(o ->> 'translator_id', nullif(public.razom_default_tr(), ''))::uuid;
  if tr is null then return jsonb_build_object('ok', false, 'reason', 'no_default'); end if;
  snap := jsonb_build_object('v', 2, 'src', 'price', 'translator_id', tr, 'mode', 'fixed', 'total', tot, 'currency', 'EUR', 'bd', bd - 'comment' - 'place');
  update public.order_price_offers set status = 'cancelled', answered_at = now() where order_id = p_order and status = 'sent';
  insert into public.order_price_offers (order_id, translator_id, client_id, total, snapshot) values (p_order, tr, (o ->> 'client_id')::uuid, tot, snap) returning id into oid;
  perform set_config('razom.trusted', '1', true);
  update public.orders set price_offer_id = oid where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  delete from public.order_notices where order_id = p_order and event = 'price_ask' and sent_at is null;   -- überholte Nachricht nicht mehr zustellen
  perform public.razom_notice(p_order, (o ->> 'client_id')::uuid, 'price_ask', jsonb_build_object('offer', oid));
  return jsonb_build_object('ok', true, 'state', 'sent', 'offer', oid);
end $$;
revoke all on function public.razom_price_ask(text, numeric) from public, anon;
grant execute on function public.razom_price_ask(text, numeric) to authenticated;

-- Gutscheine und eigenes Guthaben des Auftrags zurück an den Kunden (wie bei einer Absage, orders_teil62_refund)
create or replace function public.razom_credit_release(p_order text) returns void
  language plpgsql security definer set search_path = public as $$
declare o public.orders; own numeric; cc numeric; c uuid; e jsonb;
begin
  select * into o from public.orders where id::text = p_order for update;
  if not found or coalesce(o.credit_applied_eur, 0) <= 0 then return; end if;
  c := coalesce(o.credit_client_id, (select id from public.clients where profile_id::text = o.client_id::text));
  own := public.razom_order_own(o.credit_applied_eur, o.credit_coupon_eur, o.credit_parts); cc := coalesce(o.credit_coupon_eur, 0);
  perform set_config('razom.trusted', '1', true); perform set_config('razom.ledger_kind', 'order_refund', true); perform set_config('razom.ledger_order', p_order, true);
  for e in select * from jsonb_array_elements(coalesce(o.credit_parts, '[]'::jsonb)) loop
    update public.client_coupons set spent_eur = greatest(0, spent_eur - (e ->> 'eur')::numeric), is_used = false, used_order_id = null, used_at = null where id = (e ->> 'c')::uuid;
  end loop;
  if cc <> 0 then update public.profiles set birthday_coupon_eur = birthday_coupon_eur + cc where id::text = o.client_id::text and birthday_coupon_until >= current_date; end if;
  if own <> 0 and c is not null then perform public.razom_client_money(c, own, 'order_refund', p_order); end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set credit_applied_eur = 0, credit_coupon_eur = 0, credit_parts = '[]'::jsonb, credit_client_id = null where id::text = p_order;
  perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_order', '', true);
end $$;
revoke all on function public.razom_credit_release(text) from public, anon, authenticated;

-- Antwort des Kunden. App: eigenes Konto. Bot: service_role mit p_client, dort nur „Nein“.
create or replace function public.razom_price_answer(p_offer uuid, p_yes boolean, p_consent jsonb default null, p_client uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare f public.order_price_offers; o jsonb; bd jsonb; me uuid := auth.uid(); app boolean := auth.uid() is not null; p public.profiles; st timestamptz; pp jsonb; own uuid; cr numeric; tot numeric; plain boolean := false;
begin
  if me is null then me := p_client; end if;
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into f from public.order_price_offers where id = p_offer and client_id = me;
  if not found then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = f.order_id for update;      -- Auftrag zuerst sperren, dann das Angebot neu lesen
  select * into f from public.order_price_offers where id = p_offer for update;
  if o is null or f.status <> 'sent' or o ->> 'price_offer_id' is distinct from p_offer::text or o ->> 'status' not in ('offen', 'angenommen')
     or o ->> 'client_id' is distinct from me::text or public.razom_fixed_total(o) is distinct from f.total then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if coalesce(o ->> 'order_date', '') <> '' then st := public.razom_order_start(o); end if;
  if st <= now() then return jsonb_build_object('ok', false, 'reason', 'past'); end if;
  own := public.razom_tr_inbox(f.translator_id);

  if p_yes then
    if not app or coalesce(p_consent ->> 'accepted', '') <> 'true' then return jsonb_build_object('ok', false, 'reason', 'consent'); end if;
    if f.total > 0 and coalesce(p_consent ->> 'consumer', 'true') <> 'false' and coalesce(p_consent ->> 'early', '') <> 'true'
       and (st is null or (st at time zone 'Europe/Berlin')::date <= (now() at time zone 'Europe/Berlin')::date + 14) then return jsonb_build_object('ok', false, 'reason', 'early'); end if;
    update public.order_price_offers set status = 'accepted', answered_at = now(), consent = jsonb_build_object('accepted', true, 'consumer', p_consent -> 'consumer', 'early', p_consent -> 'early',
      'terms', left(p_consent ->> 'terms', 40), 'button', left(p_consent ->> 'button', 120)) where id = f.id;
    perform set_config('razom.trusted', '1', true);
    update public.orders set price_offer_id = null, price_confirmed_at = now(), agb_accepted_at = now(), billing_snapshot = f.snapshot where id::text = f.order_id;
    perform set_config('razom.trusted', '', true);
    if o ->> 'status' = 'offen' then
      pp := public.razom_prepay_begin(f.order_id, f.translator_id);
      if coalesce((pp ->> 'ok')::boolean, false) then
        perform public.razom_notice(f.order_id, own, 'price_yes', jsonb_build_object('total', f.total, 'prepay', true));
        return pp;
      end if;
      plain := pp is not null;      -- Anzahlung nicht möglich: Der Auftrag bleibt nicht hängen, bezahlt wird wie üblich
      select * into p from public.profiles where id = f.translator_id;
      perform set_config('razom.trusted', '1', true);
      update public.orders set translator_id = p.id, preferred_translator_id = p.id, translator_name = coalesce(p.full_name, ''), status = 'angenommen', accepted_at = now(),
             completion_code = coalesce(completion_code, lpad((floor(random() * 10000))::int::text, 4, '0')) where id::text = f.order_id;
      perform set_config('razom.trusted', '', true);
    end if;
    perform public.razom_notice(f.order_id, me, 'price_ok', jsonb_build_object('total', f.total));
    perform public.razom_notice(f.order_id, own, 'price_yes', jsonb_build_object('total', f.total, 'plain', plain));
    return jsonb_build_object('ok', true, 'state', 'confirmed');
  end if;

  -- Nein
  if public.razom_price_locked(f.order_id) and o ->> 'price_confirmed_at' is null then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  update public.order_price_offers set status = 'declined', answered_at = now() where id = f.id;
  if o ->> 'price_confirmed_at' is not null then      -- schon bestätigter Preis gilt weiter, der Dolmetscher bleibt
    bd := coalesce(o -> 'billing_snapshot' -> 'bd', '{}'); cr := coalesce(public.razom_num(o ->> 'credit_applied_eur'), 0);
    tot := public.razom_num(o -> 'billing_snapshot' ->> 'total');
    if cr is distinct from coalesce(public.razom_num(bd -> 'credit' ->> 'eur'), 0) then      -- inzwischen anders verrechnetes Guthaben: gleicher Preis, anderer Rest
      tot := greatest(0, tot + coalesce(public.razom_num(bd -> 'credit' ->> 'eur'), 0) - cr);
      bd := (bd - 'credit') || jsonb_build_object('total', tot) || case when cr > 0 then jsonb_build_object('credit', o -> 'estimate_breakdown' -> 'credit') else '{}'::jsonb end;
    end if;
    perform set_config('razom.trusted', '1', true);
    update public.orders set price_offer_id = null, estimate_breakdown = coalesce(o -> 'estimate_breakdown', '{}') - 'credit' || bd, estimate_min = tot,
           estimate_max = coalesce(public.razom_num(bd ->> 'list'), tot), duration_minutes = nullif(public.razom_num(bd ->> 'dur'), 0),
           billing_snapshot = billing_snapshot || jsonb_build_object('total', tot, 'bd', bd) where id::text = f.order_id;
    perform set_config('razom.trusted', '', true);
    perform public.razom_ws_recalc(f.order_id, true);
    perform public.razom_notice(f.order_id, own, 'price_no', jsonb_build_object('total', f.total, 'kept', tot));
    return jsonb_build_object('ok', true, 'state', 'kept', 'total', tot);
  end if;
  perform public.razom_credit_release(f.order_id);
  bd := (o -> 'estimate_breakdown') - 'credit' - 'set_by_admin_at'
        || '{"src":"l67","pending":true,"svc":"","sub":"","how":"","rate":"","dur":0,"km":null,"items":[],"list":null,"from":false,"discount":null,"total":null}'::jsonb;
  perform set_config('razom.trusted', '1', true);
  update public.orders set price_offer_id = null, estimate_breakdown = bd, estimate_min = null, estimate_max = null,
         status = 'offen', translator_id = null, translator_name = '', preferred_translator_id = null, direct_request = false, passed_on_at = now(), accepted_at = null, completion_code = null, group_forwarded_at = null,
         declined_by = (case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) || to_jsonb(f.translator_id::text)
   where id::text = f.order_id;
  perform set_config('razom.trusted', '', true);
  perform public.razom_ws_recalc(f.order_id, true);
  perform public.razom_notice(f.order_id, own, 'price_no', jsonb_build_object('total', f.total));
  return jsonb_build_object('ok', true, 'state', 'open');
end $$;
revoke all on function public.razom_price_answer(uuid, boolean, jsonb, uuid) from public, anon;
grant execute on function public.razom_price_answer(uuid, boolean, jsonb, uuid) to authenticated, service_role;

notify pgrst, 'reload schema';
