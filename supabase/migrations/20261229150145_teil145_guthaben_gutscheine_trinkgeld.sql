-- =====================================================================================================
-- RAZOM · Teil 145: Vorauszahlung (Guthaben), Gutscheine und Trinkgeld sauber getrennt
--   Vorauszahlung  echtes Geld des Kunden ohne festen Auftrag. Steht weiter in balance_eur (Teil 62/66, App-Konto oder
--                  Kundenkarte) – ein einziger Kontostand, kein zweites Feld. Verbrauch = Zahlung „Guthaben“ im Auftrag.
--   Gutschein      Geschenk von RAZOM (client_coupons). Mindert den Preis (Rabatt / Gutschein), auch in Teilen.
--   Trinkgeld      order_payments.tip_amount: kein Guthaben, mindert keine Forderung, zählt als Einnahme.
--   client_balance_transactions   Verlauf mit Stand nach jeder Buchung (Sicht auf das Journal client_balance_log).
-- Was zu einem Auftrag gebucht ist, steht nur in orders (credit_applied_eur, credit_parts). Das Auftragskonto (Teil 139)
-- zieht sich den Stand über den Trigger orders_zz145_pull: so stimmen Preisfenster, Zahlungsfenster und Storno überein.
-- Ausgestellte Belege bleiben unverändert; ein Gutschein lässt sich danach nur über ein Storno ändern.
-- Buchen dürfen Guthaben und Gutscheine nur Admins. Kunden lesen nur ihr eigenes Konto. Kann mehrmals ausgeführt werden.
-- =====================================================================================================

-- ---------- 1. Spalten ----------
alter table public.client_coupons add column if not exists min_order_amount numeric(10, 2) not null default 0;
do $$ begin
  alter table public.client_coupons add constraint client_coupons_min_chk check (min_order_amount between 0 and 10000);
exception when duplicate_object then null; end $$;
-- lesbare Namen, immer aus den vorhandenen Werten berechnet
alter table public.client_coupons add column if not exists initial_amount numeric(10, 2) generated always as (amount_eur) stored;
alter table public.client_coupons add column if not exists remaining_amount numeric(10, 2) generated always as (case when is_used or expired_at is not null then 0 else amount_eur - spent_eur end) stored;
alter table public.client_coupons add column if not exists status text generated always as (case when is_used then 'used' when expired_at is not null then 'expired' else 'active' end) stored;

alter table public.orders add column if not exists credit_client_id uuid;   -- Kundenkarte, von der abgebucht wurde (Rückbuchung bei Storno)
alter table public.orders drop constraint if exists orders_paid_method_ok;
alter table public.orders add constraint orders_paid_method_ok check (paid_method is null or paid_method in ('bar', 'ueberweisung', 'karte', 'paypal', 'guthaben', 'gemischt'));

alter table public.order_accounts add column if not exists coupon_sum numeric(12, 2) not null default 0 check (coupon_sum >= 0);
alter table public.order_accounts add column if not exists coupon_title text not null default '';
alter table public.order_accounts add column if not exists tip_sum numeric(12, 2) not null default 0;

-- amount = Teil für den Auftrag, tip_amount = Trinkgeld, credit_amount = Teil fürs Guthaben; zusammen das erhaltene Geld
alter table public.order_payments add column if not exists tip_amount numeric(12, 2) not null default 0 check (tip_amount >= 0);
alter table public.order_payments add column if not exists credit_amount numeric(12, 2) not null default 0 check (credit_amount >= 0);
alter table public.order_payments add column if not exists credit_client_id uuid;
alter table public.order_payments drop constraint if exists order_payments_amount_check;
alter table public.order_payments add constraint order_payments_amount_check check (amount >= 0 and amount + tip_amount + credit_amount > 0);
alter table public.order_payments drop constraint if exists order_payments_method_check;
alter table public.order_payments add constraint order_payments_method_check check (method in ('Barzahlung', 'Kartenzahlung', 'Banküberweisung', 'PayPal', 'Guthaben'));

-- Kunden konnten ihre Gutscheine bisher nur über my_client() lesen: die Regel fragte clients, das für Kunden gesperrt ist
create or replace function public.razom_my_client_id() returns uuid
  language sql stable security definer set search_path = public as $$ select id from public.clients where profile_id = auth.uid(); $$;
revoke all on function public.razom_my_client_id() from public, anon;
grant execute on function public.razom_my_client_id() to authenticated;
drop policy if exists client_coupons_read on public.client_coupons;
create policy client_coupons_read on public.client_coupons for select to authenticated using (public.razom_is_admin() or client_id = public.razom_my_client_id());

-- ---------- 2. Journal: neue Buchungsarten und Stand der Gutscheine nach jeder Buchung ----------
alter table public.client_balance_log add column if not exists coupon_after numeric(10, 2);
alter table public.client_balance_log add column if not exists pay_method text;      -- Zahlungsart einer Vorauszahlung
alter table public.client_balance_log drop constraint if exists client_balance_log_kind_check;
alter table public.client_balance_log add constraint client_balance_log_kind_check
  check (kind in ('admin', 'order_credit', 'order_refund', 'birthday', 'birthday_expired', 'referral', 'system', 'crm_transfer', 'gift', 'promo', 'coupon', 'coupon_expired',
                  'prepay', 'prepay_undo', 'prepay_out'));

update public.client_balance_log l set coupon_after = x.s
  from (select id, sum(delta_coupon) over (partition by coalesce(client_id::text, profile_id::text) order by created_at, id) as s from public.client_balance_log) x
 where x.id = l.id and l.delta_coupon <> 0 and l.coupon_after is null;

create or replace function public.client_balance_log_zz145_after() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.client_id is null and new.profile_id is not null then select c.id into new.client_id from public.clients c where c.profile_id = new.profile_id; end if;
  if new.delta_coupon <> 0 then
    perform pg_advisory_xact_lock(hashtextextended('razom.wallet:' || coalesce(new.client_id::text, new.profile_id::text, ''), 0));
    select coalesce(sum(l.delta_coupon), 0) + new.delta_coupon into new.coupon_after from public.client_balance_log l
     where l.client_id = new.client_id or (l.client_id is null and l.profile_id = new.profile_id);
  end if;
  return new;
end $$;
revoke all on function public.client_balance_log_zz145_after() from public, anon, authenticated;
drop trigger if exists client_balance_log_zz145_after on public.client_balance_log;
create trigger client_balance_log_zz145_after before insert on public.client_balance_log for each row execute function public.client_balance_log_zz145_after();

create or replace function public.profiles_teil62_ledger() returns trigger
  language plpgsql security definer set search_path = public as $$
declare k text := coalesce(nullif(current_setting('razom.ledger_kind', true), ''), case when public.razom_is_admin() then 'admin' else 'system' end);
begin
  if new.balance_eur is distinct from old.balance_eur or new.birthday_coupon_eur is distinct from old.birthday_coupon_eur then
    insert into public.client_balance_log (profile_id, client_id, delta_balance, delta_coupon, balance_after, kind, order_id, note, pay_method)
    values (new.id, (select c.id from public.clients c where c.profile_id = new.id), new.balance_eur - old.balance_eur, new.birthday_coupon_eur - old.birthday_coupon_eur, new.balance_eur,
            case when k in ('admin', 'order_credit', 'order_refund', 'birthday', 'birthday_expired', 'referral', 'system', 'crm_transfer', 'prepay', 'prepay_undo', 'prepay_out') then k else 'system' end,
            coalesce(current_setting('razom.ledger_order', true), ''), left(coalesce(current_setting('razom.ledger_note', true), ''), 300), nullif(current_setting('razom.ledger_method', true), ''));
  end if;
  return null;
end $$;

-- Verlauf in den Begriffen der App. Übernahme aus der Kundenkartei (crm_transfer) zählt nur, was nicht schon im Verlauf steht.
drop view if exists public.client_balance_transactions;
create view public.client_balance_transactions with (security_invoker = true) as
  with p as (
    select l.*, case when l.kind = 'crm_transfer' then l.balance_after - coalesce(lag(l.balance_after) over (partition by coalesce(l.client_id::text, l.profile_id::text) order by l.created_at, l.id), 0) else l.delta_balance end as d
      from public.client_balance_log l where l.delta_balance <> 0
  )
  select p.id * 2 as id, p.client_id, p.profile_id, nullif(p.order_id, '') as order_id, null::uuid as coupon_id, 'prepayment'::text as account,
         case when p.kind in ('prepay', 'order_refund', 'crm_transfer') then 'prepayment_in' when p.kind = 'order_credit' then 'prepayment_use' else 'adjustment' end as type,
         p.kind, p.d as amount, p.balance_after, p.note, p.pay_method, p.created_at
    from p where p.d <> 0
  union all
  select l.id * 2 + 1, l.client_id, l.profile_id, nullif(l.order_id, ''), l.coupon_id, 'coupon',
         case when l.kind in ('birthday', 'gift', 'promo', 'coupon', 'order_refund') then 'coupon_grant' when l.kind = 'order_credit' then 'coupon_use' else 'adjustment' end,
         l.kind, l.delta_coupon, l.coupon_after, l.note, null, l.created_at
    from public.client_balance_log l where l.delta_coupon <> 0;
revoke all on public.client_balance_transactions from public, anon, authenticated;
grant select on public.client_balance_transactions to authenticated;

-- ---------- 3. Guthaben: eine Stelle bucht, egal ob der Kunde die App nutzt ----------
create or replace function public.razom_client_credit(p_client uuid) returns numeric
  language sql stable security definer set search_path = public as $$
  select case when p.id is not null then p.balance_eur else c.balance_eur end from public.clients c left join public.profiles p on p.id = c.profile_id where c.id = p_client;
$$;
create or replace function public.razom_client_money(p_client uuid, p_delta numeric, p_kind text, p_order text default '', p_note text default '', p_method text default null) returns numeric
  language plpgsql security definer set search_path = public as $$
declare c public.clients; nb numeric; n text := left(btrim(coalesce(p_note, '')), 300);
begin
  select * into c from public.clients where id = p_client for update;
  if not found then raise exception 'RAZOM_WS:no_client'; end if;
  if c.profile_id is not null then
    perform set_config('razom.trusted', '1', true); perform set_config('razom.ledger_kind', p_kind, true); perform set_config('razom.ledger_order', coalesce(p_order, ''), true);
    perform set_config('razom.ledger_note', n, true); perform set_config('razom.ledger_method', coalesce(p_method, ''), true);
    update public.profiles set balance_eur = balance_eur + p_delta where id = c.profile_id returning balance_eur into nb;
    perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_order', '', true);
    perform set_config('razom.ledger_note', '', true); perform set_config('razom.ledger_method', '', true);
  else
    perform set_config('razom.sync', '1', true);
    update public.clients set balance_eur = balance_eur + p_delta where id = c.id returning balance_eur into nb;
    perform set_config('razom.sync', '', true);
    insert into public.client_balance_log (client_id, delta_balance, balance_after, kind, order_id, note, pay_method) values (c.id, p_delta, nb, p_kind, coalesce(p_order, ''), n, p_method);
  end if;
  return nb;
end $$;

-- eigenes Geld, das in einem Auftrag steckt
create or replace function public.razom_order_own(p_applied numeric, p_legacy numeric, p_parts jsonb) returns numeric
  language sql immutable set search_path = public as $$
  select greatest(coalesce(p_applied, 0) - coalesce(p_legacy, 0) - coalesce((select sum((e ->> 'eur')::numeric) from jsonb_array_elements(coalesce(p_parts, '[]'::jsonb)) e), 0), 0);
$$;

-- Kundenkarte zum Auftrag: gebuchte Karte, App-Konto, sonst die Telefonnummer – aber nur, wenn sie eindeutig ist
create or replace function public.razom_ws_client(p_order text) returns uuid
  language plpgsql stable security definer set search_path = public as $$
declare o jsonb; r uuid; ph text; ids uuid[];
begin
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  select id into r from public.clients where id::text = o ->> 'credit_client_id';
  if r is null then select id into r from public.clients where profile_id::text = o ->> 'client_id' and erased_at is null; end if;
  if r is null then
    ph := public.razom_phone_norm(coalesce(o ->> 'contact_phone', ''));
    if coalesce(ph, '') <> '' then select array_agg(id) into ids from public.clients where phone_norm = ph and erased_at is null; if array_length(ids, 1) = 1 then r := ids[1]; end if; end if;
  end if;
  return r;
end $$;

-- ---------- 4. Auftrag: gebuchte Gutscheine und Guthaben ----------
create or replace function public.razom_ws_credit_state(p_order text) returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('own', public.razom_order_own(o.credit_applied_eur, o.credit_coupon_eur, o.credit_parts),
    'gift', coalesce(o.credit_applied_eur, 0) - public.razom_order_own(o.credit_applied_eur, o.credit_coupon_eur, o.credit_parts), 'parts', o.credit_parts,
    'title', coalesce((select string_agg(distinct k.title, ', ') from jsonb_array_elements(o.credit_parts) e join public.client_coupons k on k.id::text = e ->> 'c'), ''))
    from public.orders o where o.id::text = p_order;
$$;

-- Auftragskonto an den Stand im Auftrag angleichen
create or replace function public.razom_ws_pull(p_order text) returns public.order_accounts
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; s jsonb; own numeric; have numeric;
begin
  select * into a from public.order_accounts where order_id = p_order for update;
  if not found then return a; end if;
  s := public.razom_ws_credit_state(p_order); own := coalesce((s ->> 'own')::numeric, 0);
  if a.document_id is null then   -- ausgestellter Beleg: Summe bleibt, bis er storniert ist
    update public.order_accounts set coupon_sum = coalesce((s ->> 'gift')::numeric, 0), coupon_title = left(coalesce(s ->> 'title', ''), 200) where order_id = p_order;
  end if;
  select coalesce(sum(amount), 0) into have from public.order_payments where order_id = p_order and method = 'Guthaben' and deleted_at is null;
  if own < have then update public.order_payments set deleted_at = now() where order_id = p_order and method = 'Guthaben' and deleted_at is null; have := 0; end if;
  if own > have then insert into public.order_payments (owner_id, order_id, amount, method, paid_at) values (a.owner_id, p_order, own - have, 'Guthaben', public.invoice_berlin_today()); end if;
  perform public.razom_ws_recalc(p_order);
  select * into a from public.order_accounts where order_id = p_order;
  return a;
end $$;

create or replace function public.orders_zz145_pull() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  perform public.razom_ws_pull(new.id::text);
  return null;
end $$;
drop trigger if exists orders_zz145_pull on public.orders;
create trigger orders_zz145_pull after update of status, credit_applied_eur, credit_parts on public.orders for each row
  when (old.credit_applied_eur is distinct from new.credit_applied_eur or old.credit_parts is distinct from new.credit_parts) execute function public.orders_zz145_pull();

-- neuen Stand in den Auftrag schreiben; der Endbetrag, den der Kunde sieht, folgt
create or replace function public.razom_ws_push(p_order text, p_own numeric, p_parts jsonb, p_client uuid) returns void
  language plpgsql security definer set search_path = public as $$
declare o public.orders; gift numeric; nw numeric; d numeric; bd jsonb; em numeric;
begin
  select * into o from public.orders where id::text = p_order for update;
  gift := coalesce(o.credit_coupon_eur, 0) + coalesce((select sum((e ->> 'eur')::numeric) from jsonb_array_elements(p_parts) e), 0);
  nw := gift + p_own; d := coalesce(o.credit_applied_eur, 0) - nw; bd := o.estimate_breakdown; em := o.estimate_min;
  if jsonb_typeof(bd -> 'total') = 'number' then
    bd := (bd - 'credit') || jsonb_build_object('total', greatest((bd ->> 'total')::numeric + d, 0)) || case when nw > 0 then jsonb_build_object('credit', jsonb_build_object('eur', nw, 'gift', gift, 'own', p_own)) else '{}'::jsonb end;
    em := greatest(em + d, 0);
  end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set credit_applied_eur = nw, credit_parts = p_parts, credit_client_id = case when nw > 0 then p_client end, estimate_breakdown = bd, estimate_min = em where id::text = p_order;
  perform set_config('razom.trusted', '', true);
end $$;

-- Passt ein angewendeter Gutschein noch zur Summe (vor Gutschein)?
create or replace function public.razom_ws_coupon_check(p_order text, p_base numeric) returns void
  language plpgsql stable security definer set search_path = public as $$
declare o public.orders; k record; sum_all numeric := 0; mn numeric := 20; th numeric := 25; pct numeric := 100;
begin
  select * into o from public.orders where id::text = p_order;
  select coalesce(min_total_eur, 20), coalesce(welcome_from_eur, 25), coalesce(credit_max_percent, 100) into mn, th, pct from public.platform_settings order by id::text limit 1;
  mn := coalesce(mn, 20); th := coalesce(th, 25); pct := coalesce(pct, 100);
  for k in select c.kind, c.min_order_amount, (e ->> 'eur')::numeric as eur from jsonb_array_elements(o.credit_parts) e join public.client_coupons c on c.id::text = e ->> 'c' loop
    sum_all := sum_all + k.eur;
    if p_base < k.min_order_amount or (k.kind not in ('birthday', 'gift') and p_base < th) then raise exception 'RAZOM_WS:coupon_min'; end if;
    if k.kind not in ('birthday', 'gift') and p_base - k.eur < mn then raise exception 'RAZOM_WS:coupon_rest'; end if;   -- Rabatt-Gutscheine nie unter den Mindestauftrag
  end loop;
  if sum_all > p_base then raise exception 'RAZOM_WS:coupon_big'; end if;
  if sum_all > floor(p_base * pct) / 100 then raise exception 'RAZOM_WS:coupon_percent'; end if;
end $$;

-- Was der Kunde zum Auftrag einsetzen kann (Admin)
create or replace function public.razom_ws_wallet(p_order text) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare c uuid := public.razom_ws_client(p_order); th numeric := 25;
begin
  if c is null then return null; end if;
  select coalesce(welcome_from_eur, 25) into th from public.platform_settings order by id::text limit 1;
  return jsonb_build_object('id', c, 'credit_balance', public.razom_client_credit(c), 'coupons', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'kind', k.kind, 'title', k.title,
      'rest', k.remaining_amount, 'initial', k.initial_amount, 'min', case when k.kind in ('birthday', 'gift') then k.min_order_amount else greatest(k.min_order_amount, coalesce(th, 25)) end, 'expires_at', k.expires_at) order by k.expires_at nulls last, k.created_at)
    from public.client_coupons k where k.client_id = c and k.remaining_amount > 0 and (k.expires_at is null or k.expires_at >= public.invoice_berlin_today())), '[]'::jsonb));
end $$;

-- Gutschein (auch in Teilen) auf den Auftrag anwenden; p_amount = Gesamtbetrag dieses Gutscheins im Auftrag, 0 = entfernen
create or replace function public.razom_ws_coupon(p_order text, p_coupon uuid, p_amount numeric) returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; o public.orders; k public.client_coupons; c uuid; was numeric; amt numeric := round(coalesce(p_amount, 0), 2); parts jsonb;
begin
  if not public.razom_is_admin() then raise exception 'RAZOM_WS:credit_admin'; end if;
  a := public.razom_ws_acc(p_order);
  if a.document_id is not null then raise exception 'RAZOM_WS:locked'; end if;
  select * into o from public.orders where id::text = p_order;
  if coalesce(o.status, '') = 'storniert' then raise exception 'RAZOM_WS:order_cancelled'; end if;
  c := public.razom_ws_client(p_order);
  if c is null then raise exception 'RAZOM_WS:no_client'; end if;
  select * into k from public.client_coupons where id = p_coupon and client_id = c for update;
  if not found or k.amount_eur <= 0 then raise exception 'RAZOM_WS:coupon'; end if;
  was := coalesce((select sum((e ->> 'eur')::numeric) from jsonb_array_elements(o.credit_parts) e where e ->> 'c' = k.id::text), 0);
  if amt = was then return; end if;
  if amt < 0 then raise exception 'RAZOM_WS:amount'; end if;
  if amt > was then
    if a.subtotal <= 0 then raise exception 'RAZOM_WS:items'; end if;
    if k.expired_at is not null or k.expires_at < public.invoice_berlin_today() then raise exception 'RAZOM_WS:coupon_expired'; end if;
    if amt > k.amount_eur - k.spent_eur + was or (k.is_used and was = 0) then raise exception 'RAZOM_WS:coupon_limit'; end if;
    if amt - was > a.remaining_sum then raise exception 'RAZOM_WS:coupon_big'; end if;
  end if;
  select coalesce(jsonb_agg(e), '[]'::jsonb) into parts from jsonb_array_elements(o.credit_parts) e where e ->> 'c' <> k.id::text;
  if amt > 0 then parts := parts || jsonb_build_array(jsonb_build_object('c', k.id, 'eur', amt)); end if;
  perform set_config('razom.ledger_order', p_order, true);
  update public.client_coupons set spent_eur = spent_eur - was + amt, is_used = (spent_eur - was + amt >= amount_eur), used_order_id = case when amt > 0 then p_order end, used_at = case when amt > 0 then now() end,
         activated_at = coalesce(activated_at, now()), seen_at = coalesce(seen_at, now()) where id = k.id;
  perform set_config('razom.ledger_order', '', true);
  perform public.razom_ws_push(p_order, public.razom_order_own(o.credit_applied_eur, o.credit_coupon_eur, o.credit_parts), parts, c);
  if amt > 0 then select * into a from public.order_accounts where order_id = p_order; perform public.razom_ws_coupon_check(p_order, a.subtotal - a.discount); end if;   -- Fehler rollt alles zurück
end $$;

-- Mit dem Guthaben des Kunden bezahlen
create or replace function public.razom_ws_credit_use(p_order text, p_amount numeric) returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; o public.orders; c uuid; amt numeric := round(coalesce(p_amount, 0), 2);
begin
  if not public.razom_is_admin() then raise exception 'RAZOM_WS:credit_admin'; end if;
  a := public.razom_ws_acc(p_order);
  select * into o from public.orders where id::text = p_order;
  if coalesce(o.status, '') = 'storniert' then raise exception 'RAZOM_WS:order_cancelled'; end if;
  c := public.razom_ws_client(p_order);
  if c is null then raise exception 'RAZOM_WS:no_client'; end if;
  if amt <= 0 then raise exception 'RAZOM_WS:amount'; end if;
  if a.subtotal <= 0 then raise exception 'RAZOM_WS:items'; end if;
  if amt > a.remaining_sum then raise exception 'RAZOM_WS:overpaid'; end if;
  perform 1 from public.clients where id = c for update;
  if amt > public.razom_client_credit(c) then raise exception 'RAZOM_WS:credit_low'; end if;
  perform public.razom_client_money(c, -amt, 'order_credit', p_order);
  perform public.razom_ws_push(p_order, public.razom_order_own(o.credit_applied_eur, o.credit_coupon_eur, o.credit_parts) + amt, o.credit_parts, c);
  perform public.razom_ws_recalc(p_order, true);
end $$;

-- ---------- 5. Funktionen aus Teil 139/143 kennen Gutschein, Trinkgeld und Guthaben ----------
create or replace function public.razom_ws_payments(p_order text) returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', y.id, 'date', y.paid_at, 'amount', y.amount, 'method', y.method, 'note', y.note) order by y.paid_at, y.created_at), '[]'::jsonb)
    from public.order_payments y where y.order_id = p_order and y.deleted_at is null and y.amount > 0;   -- Trinkgeld und Überzahlung stehen nie auf Belegen
$$;

create or replace function public.razom_ws_recalc(p_order text, p_mark boolean default false) returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; d public.documents; sub numeric; paid numeric; tips numeric; last_paid date; m text; n integer; fees numeric; tot numeric; st text;
begin
  select * into a from public.order_accounts where order_id = p_order for update;
  select coalesce(sum(total), 0) into sub from public.order_items where order_id = p_order;
  select coalesce(sum(amount), 0), coalesce(sum(tip_amount), 0), max(paid_at) filter (where amount > 0), count(distinct method) filter (where amount > 0), min(method) filter (where amount > 0) into paid, tips, last_paid, n, m
    from public.order_payments where order_id = p_order and deleted_at is null;
  select coalesce(sum(fee_amount), 0) into fees from public.invoice_reminders where document_id = a.document_id;
  tot := greatest(sub - a.discount - a.coupon_sum, 0);
  st := case when tot = 0 and sub > 0 and a.coupon_sum > 0 then 'paid' when paid <= 0 then 'unpaid' when tot > 0 and paid >= tot then 'paid' else 'partial' end;
  update public.order_accounts set subtotal = sub, total = tot, paid_sum = paid, tip_sum = tips, remaining_sum = tot - paid, fees_sum = fees, payment_status = st,
         payment_method = case when n = 0 then null when n = 1 then m else 'Gemischt' end, updated_at = now()
   where order_id = p_order;

  if a.document_id is not null then
    if st = 'paid' then
      update public.tasks set status = 'done', auto_done = true, completed_at = now() where document_id = a.document_id and status = 'plan';
    else
      update public.tasks set status = 'plan', auto_done = false, completed_at = null where document_id = a.document_id and status = 'done' and auto_done;
    end if;
    select * into d from public.documents where id = a.document_id;
    if d.invoice_id is not null then
      perform set_config('razom.ws', '1', true);
      update public.invoices set payment_status = case when st = 'paid' then 'bezahlt' else 'offen' end, paid_on = case when st = 'paid' then last_paid end,
             payment_method = case when n = 0 then null when n > 1 then 'gemischt' when m = 'Barzahlung' then 'bar' when m = 'Kartenzahlung' then 'karte' when m = 'PayPal' then 'paypal' when m = 'Guthaben' then 'guthaben' else 'ueberweisung' end
       where id = d.invoice_id;
      perform set_config('razom.ws', '', true);
    end if;
  end if;
  p_mark := p_mark or (st <> a.payment_status and 'paid' in (st, a.payment_status));   -- Teil 145: Vermerk folgt auch, wenn ein Gutschein alles deckt
  if p_mark then   -- „Bezahlt“ / „Nicht bezahlt“ in der Kunden-App (Teil 114)
    perform set_config('razom.ws', '1', true); perform set_config('razom.trusted', '1', true);
    -- dazu „Geld erhalten“ aus Teil 138, damit beide Anzeigen dasselbe sagen
    update public.orders set pay_mark = case when st = 'paid' then 'bezahlt' when status = 'storniert' then null else 'offen' end,
           paid_confirmed_at = case when st = 'paid' then coalesce(paid_confirmed_at, now()) end,
           paid_method = case when st <> 'paid' or n = 0 then null when n > 1 then 'gemischt' when m = 'Barzahlung' then 'bar' when m = 'Kartenzahlung' then 'karte' when m = 'PayPal' then 'paypal' when m = 'Guthaben' then 'guthaben' else 'ueberweisung' end
     where id::text = p_order;
    perform set_config('razom.ws', '', true); perform set_config('razom.trusted', '', true);
  end if;
end $$;

create or replace function public.razom_ws_lines(p_items jsonb, p_discount numeric, p_kl boolean, p_sign integer) returns jsonb
  language plpgsql immutable set search_path = public as $$
declare l jsonb; res jsonb := '[]'; f numeric := case when p_kl then 1 else 1.19 end; net numeric; s numeric := 0; g numeric := 0; i integer := 0; n integer; amt numeric; q numeric;
begin
  if p_discount > 0 then p_items := p_items || jsonb_build_array(jsonb_build_object('title', 'Rabatt / Gutschein', 'qty', -1, 'unit', 'fixed', 'unit_price', p_discount, 'total', -p_discount)); end if;
  n := jsonb_array_length(p_items);
  for l in select value from jsonb_array_elements(p_items) loop
    i := i + 1; amt := (l ->> 'total')::numeric; q := (l ->> 'qty')::numeric; g := g + amt;
    net := case when i = n then round(g / f, 2) - s else round(amt / f, 2) end; s := s + net;
    res := res || jsonb_build_array(jsonb_build_object('line_no', i, 'name', l ->> 'title', 'quantity', q * p_sign,
      'unit_code', case l ->> 'unit' when 'hour' then 'HUR' when 'minute' then 'MIN' when 'km' then 'KMT' when 'piece' then 'H87' else 'C62' end,
      'unit_price', abs(round(net / nullif(q, 0), 4)), 'line_net', net * p_sign));
  end loop;
  return res;
end $$;

create or replace function public.razom_ws_acc(p_order text) returns public.order_accounts
  language plpgsql security definer set search_path = public as $$
declare o jsonb; a public.order_accounts;
begin
  if auth.uid() is null then raise exception 'RAZOM_WS:auth'; end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  select * into a from public.order_accounts where order_id = p_order for update;
  if found and a.owner_id = auth.uid() then return a; end if;
  if o is null then raise exception 'RAZOM_WS:not_found'; end if;
  if not public.razom_ws_may(o) then raise exception 'RAZOM_WS:access'; end if;
  if a.order_id is not null then
    -- neu zugewiesener Auftrag: übernehmen nur, solange der Vorgänger nichts kassiert oder ausgestellt hat
    if exists (select 1 from public.documents d where d.order_id = p_order) or exists (select 1 from public.order_payments y where y.order_id = p_order) then
      raise exception 'RAZOM_WS:access';
    end if;
    delete from public.order_items where order_id = p_order;
    update public.order_accounts set owner_id = auth.uid(), buyer = '{}', service_date = null, small_business = null, subtotal = 0, discount = 0, coupon_sum = 0, coupon_title = '', total = 0, remaining_sum = 0
     where order_id = p_order;
    return public.razom_ws_pull(p_order);
  end if;
  insert into public.order_accounts (order_id, owner_id) values (p_order, auth.uid());
  return public.razom_ws_pull(p_order);   -- Teil 145: schon gebuchte Gutscheine und Guthaben übernehmen
end $$;

create or replace function public.razom_ws_order(p_order text, p_seller jsonb default '{}') returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare o jsonb; a public.order_accounts; s jsonb; w boolean;
begin
  if auth.uid() is null then raise exception 'RAZOM_WS:auth'; end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  select * into a from public.order_accounts where order_id = p_order;
  w := case when a.order_id is null then public.razom_ws_may(o)
            else a.owner_id = auth.uid() or (public.razom_ws_may(o) and not exists (select 1 from public.documents d where d.order_id = p_order) and not exists (select 1 from public.order_payments y where y.order_id = p_order)) end;
  if not w and not public.razom_is_admin() then raise exception 'RAZOM_WS:access'; end if;
  s := public.razom_ws_seller(coalesce(a.owner_id, auth.uid()), case when w then p_seller else '{}' end);
  return jsonb_build_object('ok', true, 'write', w, 'today', public.invoice_berlin_today(),
    'account', case when a.order_id is not null then to_jsonb(a) end, 'seller', s, 'buyer', public.razom_ws_buyer(p_order, a.buyer),
    'service_date', coalesce(a.service_date, public.razom_date(o ->> 'order_date')),
    'items', coalesce((select jsonb_agg(to_jsonb(i) - 'owner_id' order by i.sort_order) from public.order_items i where i.order_id = p_order), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object('id', y.id, 'date', y.paid_at, 'amount', y.amount, 'method', y.method, 'note', y.note, 'tip', y.tip_amount, 'credit', y.credit_amount) order by y.paid_at, y.created_at)
        from public.order_payments y where y.order_id = p_order and y.deleted_at is null), '[]'::jsonb),
    'credit', public.razom_ws_credit_state(p_order), 'client', case when public.razom_is_admin() and w then public.razom_ws_wallet(p_order) end,
    'documents', coalesce((select jsonb_agg(to_jsonb(d) - 'owner_id' order by d.issued_at desc) from public.documents d where d.order_id = p_order), '[]'::jsonb),
    'task', (select to_jsonb(k) from public.tasks k where k.document_id = a.document_id));
end $$;

create or replace function public.razom_ws_save(p_order text, p jsonb) returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; l jsonb; i integer := 0; q numeric; pr numeric; disc numeric; sd date;
begin
  a := public.razom_ws_acc(p_order);
  if a.document_id is not null then raise exception 'RAZOM_WS:locked'; end if;
  if jsonb_typeof(p -> 'items') = 'array' then
    if jsonb_array_length(p -> 'items') > 50 then raise exception 'RAZOM_WS:items'; end if;
    delete from public.order_items where order_id = p_order;
    for l in select value from jsonb_array_elements(p -> 'items') loop
      i := i + 1; q := round(public.razom_num(l ->> 'qty'), 3); pr := round(public.razom_num(l ->> 'unit_price'), 2);
      if public.razom_ws_txt(l ->> 'title', 200) = '' or q <= 0 or q > 100000 or pr < 0 or pr > 100000 then raise exception 'RAZOM_WS:items'; end if;
      insert into public.order_items (owner_id, order_id, service_id, title, qty, unit, unit_price, total, sort_order)
      values (auth.uid(), p_order, nullif(left(coalesce(l ->> 'service_id', ''), 40), ''), public.razom_ws_txt(l ->> 'title', 200), q,
              case when l ->> 'unit' in ('hour', 'minute', 'page', 'piece', 'km') then l ->> 'unit' else 'fixed' end, pr, round(q * pr, 2), i);
    end loop;
  end if;
  disc := case when p ? 'discount' then round(public.razom_num(p ->> 'discount'), 2) else a.discount end;
  if disc < 0 or disc > (select coalesce(sum(total), 0) from public.order_items where order_id = p_order) then
    if p ? 'discount' then raise exception 'RAZOM_WS:discount'; end if;
    disc := 0;   -- Positionen wurden kleiner als der alte Rabatt
  end if;
  -- Teil 145: Der angewendete Gutschein muss zur neuen Summe passen
  if a.coupon_sum > 0 and (p ? 'items' or p ? 'discount') then perform public.razom_ws_coupon_check(p_order, (select coalesce(sum(total), 0) from public.order_items where order_id = p_order) - disc); end if;
  if p ? 'service_date' then
    sd := public.razom_date(p ->> 'service_date'); if sd is null then raise exception 'RAZOM_WS:service_date'; end if;
  end if;
  update public.order_accounts set discount = disc, service_date = coalesce(sd, service_date),
         small_business = case when p ? 'small_business' then (p ->> 'small_business')::boolean else small_business end,
         buyer = case when jsonb_typeof(p -> 'buyer') = 'object' then jsonb_build_object('name', public.razom_ws_txt(p -> 'buyer' ->> 'name', 160), 'address', public.razom_ws_txt(p -> 'buyer' ->> 'address', 300), 'email', public.razom_ws_txt(p -> 'buyer' ->> 'email', 160)) else buyer end
   where order_id = p_order;
  perform public.razom_ws_recalc(p_order);
end $$;

-- Zahlung eintragen. Mehr als der offene Rest: p_over sagt, was der Überschuss ist – 'tip' (Trinkgeld) oder 'credit' (Guthaben).
drop function if exists public.razom_ws_pay_add(text, numeric, text, date, text);
create or replace function public.razom_ws_pay_add(p_order text, p_amount numeric, p_method text, p_date date, p_note text default '', p_over text default null) returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; amt numeric := round(coalesce(p_amount, 0), 2); ovr numeric := 0; c uuid;
begin
  a := public.razom_ws_acc(p_order);
  if amt <= 0 or amt > 100000 then raise exception 'RAZOM_WS:amount'; end if;
  if p_method is null or p_method not in ('Barzahlung', 'Kartenzahlung', 'Banküberweisung', 'PayPal') then raise exception 'RAZOM_WS:method'; end if;
  if p_date is null or p_date > public.invoice_berlin_today() or p_date < public.invoice_berlin_today() - 1100 then raise exception 'RAZOM_WS:date'; end if;
  if a.subtotal > 0 then ovr := greatest(amt - greatest(a.total + a.fees_sum - a.paid_sum, 0), 0); end if;
  if ovr > 0 then
    if p_over is null or p_over not in ('tip', 'credit') then raise exception 'RAZOM_WS:overpaid'; end if;
    if p_over = 'credit' then
      if not public.razom_is_admin() then raise exception 'RAZOM_WS:credit_admin'; end if;   -- das Guthaben führt RAZOM, nicht der einzelne Dolmetscher
      c := public.razom_ws_client(p_order);
      if c is null then raise exception 'RAZOM_WS:no_client'; end if;
      perform public.razom_client_money(c, ovr, 'prepay', p_order, '', p_method);
    end if;
  end if;
  insert into public.order_payments (owner_id, order_id, amount, tip_amount, credit_amount, credit_client_id, method, paid_at, note)
  values (auth.uid(), p_order, amt - ovr, case when p_over = 'tip' then ovr else 0 end, case when p_over = 'credit' then ovr else 0 end, c, p_method, p_date, public.razom_ws_txt(p_note, 200));
  perform public.razom_ws_recalc(p_order, true);
end $$;

create or replace function public.razom_ws_pay_del(p_payment uuid) returns void
  language plpgsql security definer set search_path = public as $$
declare y public.order_payments; a public.order_accounts; o public.orders; c uuid;
begin
  select * into y from public.order_payments where id = p_payment;
  if not found then raise exception 'RAZOM_WS:not_found'; end if;
  a := public.razom_ws_acc(y.order_id);
  select * into y from public.order_payments where id = p_payment;   -- nach der Sperre: nicht zweimal zurückbuchen
  if y.deleted_at is not null then raise exception 'RAZOM_WS:not_found'; end if;
  if y.amount > 0 and exists (select 1 from public.documents d where d.id = a.document_id and d.type = 'QU') then raise exception 'RAZOM_WS:receipt_issued'; end if;
  if (y.method = 'Guthaben' or y.credit_amount > 0) and not public.razom_is_admin() then raise exception 'RAZOM_WS:credit_admin'; end if;
  if y.credit_amount > 0 then
    perform 1 from public.clients where id = y.credit_client_id for update;
    if coalesce(public.razom_client_credit(y.credit_client_id), 0) < y.credit_amount then raise exception 'RAZOM_WS:credit_spent'; end if;
    perform public.razom_client_money(y.credit_client_id, -y.credit_amount, 'prepay_undo', y.order_id, '', y.method);
  end if;
  update public.order_payments set deleted_at = now() where id = p_payment;
  if y.method = 'Guthaben' then
    select * into o from public.orders where id::text = y.order_id; c := public.razom_ws_client(y.order_id);
    if c is null then raise exception 'RAZOM_WS:no_client'; end if;
    perform public.razom_client_money(c, y.amount, 'order_refund', y.order_id);
    perform public.razom_ws_push(y.order_id, public.razom_order_own(o.credit_applied_eur, o.credit_coupon_eur, o.credit_parts) - y.amount, o.credit_parts, c);
  end if;
  perform public.razom_ws_recalc(y.order_id, true);
end $$;

create or replace function public.razom_ws_issue(p_order text, p_type text, p_seller jsonb default '{}', p_due date default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; s jsonb; b jsonb; kl boolean; sd date; due date; today date := public.invoice_berlin_today(); net numeric; snap jsonb; num record; inv uuid; d public.documents; o jsonb;
begin
  if p_type is null or p_type not in ('RE', 'QU') then raise exception 'RAZOM_WS:type'; end if;
  a := public.razom_ws_acc(p_order);
  if a.document_id is not null then raise exception 'RAZOM_WS:locked'; end if;
  if a.total <= 0 and a.subtotal > 0 then raise exception 'RAZOM_WS:zero'; end if;   -- Gutschein deckt alles: kein Entgelt, kein Beleg
  if a.total <= 0 then raise exception 'RAZOM_WS:items'; end if;
  if p_type = 'QU' and a.payment_status <> 'paid' then raise exception 'RAZOM_WS:not_paid'; end if;
  -- auch über den alten Rechnungsweg (Teil 44) darf es keine gültige Rechnung zu diesem Auftrag geben
  if exists (select 1 from public.invoices i where i.issuer_id = auth.uid() and i.order_id = p_order and i.kind <> 'credit_note' and coalesce(i.app_meta ->> 'kind', '') <> 'platform_fee'
               and not exists (select 1 from public.invoices c where c.cancels_invoice_id = i.id)) then raise exception 'RAZOM_WS:invoice_exists'; end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  s := public.razom_ws_seller(auth.uid(), p_seller); b := public.razom_ws_buyer(p_order, a.buyer);
  kl := coalesce(a.small_business, (s ->> 'small_business')::boolean);
  sd := coalesce(a.service_date, public.razom_date(o ->> 'order_date'));
  if s ->> 'business_name' = '' or s ->> 'address' = '' or (s ->> 'tax_number' = '' and s ->> 'vat_id' = '') then raise exception 'RAZOM_WS:seller'; end if;
  if b ->> 'name' = '' then raise exception 'RAZOM_WS:buyer'; end if;
  if a.total >= 250 and (length(b ->> 'address') < 8 or b ->> 'address' !~ '\d{4,5}') then raise exception 'RAZOM_WS:buyer_address'; end if;   -- § 14 Abs. 4 UStG, §§ 33, 34a UStDV (wie Teil 119)
  if sd is null then raise exception 'RAZOM_WS:service_date'; end if;
  if p_type = 'RE' then
    due := coalesce(p_due, today + (s ->> 'payment_due_days')::integer);
    if due < today or due > today + 180 then raise exception 'RAZOM_WS:due'; end if;
  end if;
  net := case when kl then a.total else round(a.total / 1.19, 2) end;
  snap := jsonb_build_object('v', 1, 'type', p_type, 'date', today, 'due_date', due, 'service_date', sd, 'seller', s - 'invoice_prefix' - 'payment_due_days', 'buyer', b, 'small_business', kl,
    'items', (select jsonb_agg(jsonb_build_object('title', i.title, 'qty', i.qty, 'unit', i.unit, 'unit_price', i.unit_price, 'total', i.total) order by i.sort_order) from public.order_items i where i.order_id = p_order),
    'subtotal', a.subtotal, 'discount', a.discount + a.coupon_sum, 'coupon', a.coupon_sum, 'coupon_title', a.coupon_title, 'total', a.total, 'net', net, 'vat', a.total - net, 'payments', public.razom_ws_payments(p_order), 'paid', a.paid_sum);
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || auth.uid()::text, 0));
  select * into num from public.razom_ws_number(auth.uid(), p_type, s ->> 'invoice_prefix');
  snap := snap || jsonb_build_object('number', num.nr);
  inv := public.razom_ws_file(auth.uid(), p_order, p_type, num.nr, case when p_type = 'RE' then num.y end, case when p_type = 'RE' then num.n end, snap, due, null);
  insert into public.documents (owner_id, order_id, type, number, due_date, subtotal, discount, total, invoice_id, snapshot_json)
  values (auth.uid(), p_order, p_type, num.nr, due, a.subtotal, a.discount + a.coupon_sum, a.total, inv, snap) returning * into d;
  update public.order_accounts set document_id = d.id, service_date = sd, small_business = kl, buyer = b where order_id = p_order;
  if p_type = 'RE' then insert into public.tasks (owner_id, order_id, document_id, title, due_date) values (auth.uid(), p_order, d.id, 'Prüfen: ' || num.nr, due); end if;
  perform public.razom_ws_recalc(p_order, a.paid_sum > 0);
  return to_jsonb(d) - 'owner_id';
end $$;

create or replace function public.razom_ws_storno(p_document uuid, p_reason text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d public.documents; a public.order_accounts; snap jsonb; inv uuid; x public.documents; today date := public.invoice_berlin_today(); nr text;
begin
  select * into d from public.documents where id = p_document and owner_id = auth.uid();
  if not found or d.type not in ('RE', 'QU') then raise exception 'RAZOM_WS:not_found'; end if;
  a := public.razom_ws_acc(d.order_id);
  if a.document_id is distinct from d.id then raise exception 'RAZOM_WS:cancelled'; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || auth.uid()::text, 0));
  select x1.nr into nr from public.razom_ws_number(auth.uid(), 'ST', null) x1;
  snap := (d.snapshot_json - 'due_date' - 'payments' - 'paid') || jsonb_build_object('type', 'ST', 'number', nr, 'date', today, 'reason', public.razom_ws_txt(p_reason, 300),
    'related', jsonb_build_object('type', d.type, 'number', d.number, 'date', d.snapshot_json ->> 'date'));
  inv := public.razom_ws_file(auth.uid(), d.order_id, 'ST', nr, null, null, snap, null, d.invoice_id);
  insert into public.documents (owner_id, order_id, type, number, subtotal, discount, total, related_document_id, invoice_id, snapshot_json)
  values (auth.uid(), d.order_id, 'ST', nr, -d.subtotal, -d.discount, -d.total, d.id, inv, snap) returning * into x;
  update public.tasks set status = 'done', auto_done = false, completed_at = now() where document_id = d.id and status = 'plan';
  update public.order_accounts set document_id = null where order_id = d.order_id;
  perform public.razom_ws_pull(d.order_id);   -- Teil 145
  perform public.razom_ws_recalc(d.order_id);
  return to_jsonb(x) - 'owner_id';
end $$;

create or replace function public.razom_ws_overview() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('today', public.invoice_berlin_today(),
    'tasks', coalesce((select jsonb_agg(to_jsonb(t) - 'owner_id' order by t.status desc, t.due_date) from (
      select k.*, d.number, d.total, d.due_date as first_due, d.snapshot_json -> 'buyer' ->> 'name' as client, a.document_id is distinct from d.id as cancelled,
             case when a.document_id = d.id then greatest(a.remaining_sum, 0) else 0 end as remaining, case when a.document_id = d.id then a.fees_sum else 0 end as fees,
             (select r.level from public.invoice_reminders r where r.document_id = d.id order by r.created_at desc limit 1) as level
        from public.tasks k join public.documents d on d.id = k.document_id join public.order_accounts a on a.order_id = k.order_id
       where k.owner_id = auth.uid() order by k.status desc, case when k.status = 'plan' then k.due_date end, k.completed_at desc limit 500) t), '[]'::jsonb),
    'accounts', coalesce((select jsonb_object_agg(a.order_id, jsonb_build_object('st', a.payment_status, 'total', a.total, 'rest', a.remaining_sum, 'method', a.payment_method, 'nr', d.number, 'tip', a.tip_sum, 'coupon', a.coupon_sum))
        from public.order_accounts a left join public.documents d on d.id = a.document_id where a.owner_id = auth.uid() and (a.subtotal > 0 or a.paid_sum > 0)), '{}'::jsonb))
   where auth.uid() is not null;
$$;

-- ---------- 6. Preisfenster (Teil 115) und Storno ----------
create or replace function public.crm_order_credit(p_order text, p_total numeric, p_amount numeric, p_dry boolean default false) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  o public.orders; c public.clients; p public.profiles; k public.client_coupons;
  tday date := (now() at time zone 'Europe/Berlin')::date;
  tot numeric := round(coalesce(p_total, 0), 2); want numeric := round(coalesce(p_amount, 0), 2);
  mn numeric := 20; th numeric := 25; pct numeric := 100;
  cash numeric := 0; cap numeric; was numeric; free numeric; lim numeric; take numeric; maxg numeric := 0; gift numeric := 0; own_was numeric; own_free numeric; own_max numeric; own numeric;
  parts jsonb := '[]'::jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if tot < 0 or tot > 100000 or want < 0 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  select * into o from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  select * into p from public.profiles where id::text = o.client_id::text for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_client'); end if;
  select * into c from public.clients where profile_id = p.id;
  if not p_dry and exists (select 1 from public.order_accounts a where a.order_id = p_order and a.document_id is not null) then return jsonb_build_object('ok', false, 'reason', 'doc_locked'); end if;   -- Teil 145
  select coalesce(sum(y.amount), 0) into cash from public.order_payments y where y.order_id = p_order and y.deleted_at is null and y.method <> 'Guthaben';
  if coalesce(o.status, '') = 'storniert' or coalesce(o.credit_coupon_eur, 0) > 0 then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  begin select coalesce(min_total_eur, 20), coalesce(welcome_from_eur, 25), coalesce(credit_max_percent, 100) into mn, th, pct from public.platform_settings limit 1; exception when others then null; end;
  mn := coalesce(mn, 20); th := coalesce(th, 25); pct := coalesce(pct, 100);
  cap := floor(tot * pct) / 100;
  if not p_dry then
    perform set_config('razom.trusted', '1', true);
    perform set_config('razom.ledger_order', p_order, true);
  end if;
  for k in select * from public.client_coupons x
            where x.client_id = c.id and x.amount_eur > 0
              and ((not x.is_used and x.expired_at is null and (x.expires_at is null or x.expires_at >= tday))
                   or exists (select 1 from jsonb_array_elements(o.credit_parts) e where e ->> 'c' = x.id::text))
            order by x.expires_at nulls last, x.created_at, x.id for update loop
    was := coalesce((select sum((e ->> 'eur')::numeric) from jsonb_array_elements(o.credit_parts) e where e ->> 'c' = k.id::text), 0);
    free := case when k.expired_at is not null or k.expires_at < tday then was else k.amount_eur - k.spent_eur + was end;   -- verfallener Rest zählt nicht
    lim := case when tot < k.min_order_amount then 0 when k.kind in ('birthday', 'gift') then tot - maxg when tot >= th then tot - maxg - mn else 0 end;
    maxg := maxg + greatest(0, least(free, lim, cap - maxg));
    lim := case when tot < k.min_order_amount then 0 when k.kind in ('birthday', 'gift') then tot - gift when tot >= th then tot - gift - mn else 0 end;
    take := greatest(0, least(free, lim, cap - gift, want - gift));
    gift := gift + take;
    if take > 0 then parts := parts || jsonb_build_array(jsonb_build_object('c', k.id, 'eur', take)); end if;
    if not p_dry and take <> was then
      update public.client_coupons set spent_eur = spent_eur - was + take, is_used = (spent_eur - was + take >= amount_eur),
             used_order_id = case when take > 0 then p_order end, used_at = case when take > 0 then now() end,
             activated_at = coalesce(activated_at, now()), seen_at = coalesce(seen_at, now())
       where id = k.id;
    end if;
  end loop;
  own_was := coalesce(o.credit_applied_eur, 0) - coalesce((select sum((e ->> 'eur')::numeric) from jsonb_array_elements(o.credit_parts) e), 0);
  own_free := greatest(coalesce(p.balance_eur, 0) + own_was, 0);
  own_max := greatest(0, least(own_free, tot - maxg - cash));   -- was schon anders bezahlt ist, nicht noch einmal abbuchen
  own := greatest(0, least(own_free, want - gift, tot - gift - cash));
  if p_dry then
    return jsonb_build_object('ok', true, 'max', maxg + own_max, 'gift_max', maxg, 'own_max', own_max, 'applied', coalesce(o.credit_applied_eur, 0), 'percent', pct);
  end if;
  if want > gift + own then raise exception 'RAZOM_LIMIT' using errcode = 'P0115'; end if;
  if own <> own_was then
    perform set_config('razom.ledger_kind', case when own > own_was then 'order_credit' else 'order_refund' end, true);
    update public.profiles set balance_eur = balance_eur + own_was - own where id = p.id;
    perform set_config('razom.ledger_kind', '', true);
  end if;
  update public.orders set credit_applied_eur = gift + own, credit_parts = parts, credit_client_id = case when gift + own > 0 then c.id end where id::text = p_order;
  perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_order', '', true);
  return jsonb_build_object('ok', true, 'applied', gift + own, 'gift', gift, 'own', own);
exception when sqlstate 'P0115' then
  return jsonb_build_object('ok', false, 'reason', 'limit', 'max', maxg + own_max);      -- alle Teilbuchungen sind zurückgerollt
end $$;

create or replace function public.apply_client_coupon(p_order text, p_coupon uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; k public.client_coupons; c public.clients; eur numeric := 0; mn numeric := 20; th numeric := 25;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select id, client_id, status, coupon_id, estimate_max into o from public.orders where id::text = p_order for update;
  if not found or o.client_id::text <> auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if coalesce(o.status, '') <> 'offen' or o.coupon_id is not null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  select * into k from public.client_coupons where id = p_coupon and client_id = c.id for update;
  if not found or k.is_used then return jsonb_build_object('ok', false, 'reason', 'coupon'); end if;
  if k.expires_at is not null and k.expires_at < (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'expired'); end if;
  begin select coalesce(min_total_eur, 20), coalesce(welcome_from_eur, 25) into mn, th from public.platform_settings limit 1; exception when others then null; end;
  if k.kind in ('birthday', 'gift') then mn := 0; th := 0; end if;
  th := greatest(th, k.min_order_amount);   -- Teil 145                   -- Teil 69: Geschenk deckt den Termin ganz
  if coalesce(o.estimate_max, 0) > 0 and o.estimate_max < th then return jsonb_build_object('ok', false, 'reason', 'threshold'); end if;
  if k.amount_eur > 0 then eur := case when coalesce(o.estimate_max, 0) > 0 then least(k.amount_eur - k.spent_eur, greatest(0, o.estimate_max - mn)) else k.amount_eur - k.spent_eur end;   -- Teil 115: nur der Rest
  elsif k.discount_percent > 0 and coalesce(o.estimate_max, 0) > 0 then eur := least(round(o.estimate_max * k.discount_percent / 100, 2), greatest(0, o.estimate_max - mn)); end if;
  perform set_config('razom.ledger_order', p_order, true);
  -- Teil 145: nur der gebrauchte Teil, der Rest bleibt dem Kunden
  update public.client_coupons set spent_eur = case when k.amount_eur > 0 then spent_eur + eur else 0 end, is_used = (k.amount_eur <= 0 or spent_eur + eur >= amount_eur), used_order_id = p_order, used_at = now(), activated_at = coalesce(activated_at, now()), seen_at = coalesce(seen_at, now()) where id = k.id;
  perform set_config('razom.ledger_order', '', true);
  perform set_config('razom.trusted', '1', true);
  update public.orders set coupon_id = k.id, coupon_title = k.title, coupon_eur = eur, coupon_percent = case when k.amount_eur > 0 then 0 else k.discount_percent end where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'title', k.title, 'eur', eur, 'percent', k.discount_percent);
end $$;

create or replace function public.orders_teil66_refund() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'storniert' and coalesce(old.status, '') <> 'storniert' and old.coupon_id is not null then
    update public.client_coupons set spent_eur = greatest(0, spent_eur - coalesce(old.coupon_eur, 0)), is_used = false, used_order_id = null, used_at = null
     where id = old.coupon_id and (expires_at is null or expires_at >= (now() at time zone 'Europe/Berlin')::date);
    new.coupon_id := null; new.coupon_title := ''; new.coupon_eur := 0; new.coupon_percent := 0;
  end if;
  return new;
end $$;

-- Storno: Gutschein-Teile und eigenes Guthaben zurück, auch bei Kunden ohne App-Konto
create or replace function public.orders_teil62_refund() returns trigger
  language plpgsql security definer set search_path = public as $$
declare cc numeric := coalesce(old.credit_coupon_eur, 0); own numeric; ok boolean; e jsonb; c uuid;
begin
  if new.status = 'storniert' and coalesce(old.status, '') <> 'storniert' and coalesce(old.credit_applied_eur, 0) > 0 then
    c := coalesce(old.credit_client_id, (select id from public.clients where profile_id::text = old.client_id::text));
    own := public.razom_order_own(old.credit_applied_eur, old.credit_coupon_eur, old.credit_parts);
    perform set_config('razom.trusted', '1', true);
    perform set_config('razom.ledger_kind', 'order_refund', true); perform set_config('razom.ledger_order', new.id::text, true);
    for e in select * from jsonb_array_elements(coalesce(old.credit_parts, '[]'::jsonb)) loop
      update public.client_coupons set spent_eur = greatest(0, spent_eur - (e ->> 'eur')::numeric), is_used = false, used_order_id = null, used_at = null
       where id = (e ->> 'c')::uuid;
    end loop;
    if cc <> 0 then
      select birthday_coupon_until >= current_date into ok from public.profiles where id::text = new.client_id::text;
      if coalesce(ok, false) then update public.profiles set birthday_coupon_eur = birthday_coupon_eur + cc where id::text = new.client_id::text; end if;
    end if;
    if own <> 0 and c is not null then perform public.razom_client_money(c, own, 'order_refund', new.id::text); end if;
    perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_order', '', true);
    if new.estimate_breakdown is not null and new.estimate_breakdown ? 'credit' then      -- Endbetrag wieder ohne Abzug
      new.estimate_breakdown := (new.estimate_breakdown - 'credit') || jsonb_build_object('total', coalesce((new.estimate_breakdown ->> 'total')::numeric, 0) + old.credit_applied_eur);
    end if;
    new.credit_applied_eur := 0; new.credit_coupon_eur := 0; new.credit_parts := '[]'::jsonb; new.credit_client_id := null;
  end if;
  return new;
end $$;

-- ---------- 7. Kundenkarte und Kunden-App ----------
-- Vorauszahlung eintragen (p_amount > 0) oder an den Kunden zurückgeben (p_amount < 0)
create or replace function public.crm_prepay_add(p_client uuid, p_amount numeric, p_method text, p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d numeric := round(coalesce(p_amount, 0), 2);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if d = 0 or abs(d) > 10000 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  if p_method is null or p_method not in ('Barzahlung', 'Kartenzahlung', 'Banküberweisung', 'PayPal') then return jsonb_build_object('ok', false, 'reason', 'method'); end if;
  perform 1 from public.clients where id = p_client for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if d < 0 and public.razom_client_credit(p_client) < -d then return jsonb_build_object('ok', false, 'reason', 'credit_low'); end if;
  return jsonb_build_object('ok', true, 'balance', public.razom_client_money(p_client, d, case when d > 0 then 'prepay' else 'prepay_out' end, '', p_note, p_method));
end $$;

create or replace function public.crm_coupon_grant(p_client uuid, p_title text, p_amount numeric, p_min numeric default 0, p_expires date default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare nid uuid; amt numeric := round(coalesce(p_amount, 0), 2); mn numeric := round(coalesce(p_min, 0), 2); ti text := left(btrim(coalesce(p_title, '')), 80);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if amt <= 0 or amt > 1000 or mn < 0 or mn > 10000 then return jsonb_build_object('ok', false, 'reason', 'value'); end if;
  if char_length(ti) < 2 then return jsonb_build_object('ok', false, 'reason', 'title'); end if;
  if p_expires < public.invoice_berlin_today() then return jsonb_build_object('ok', false, 'reason', 'expires'); end if;
  if not exists (select 1 from public.clients where id = p_client) then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  insert into public.client_coupons (client_id, kind, title, amount_eur, min_order_amount, expires_at, created_by) values (p_client, 'gift', ti, amt, mn, p_expires, auth.uid()) returning id into nid;
  return jsonb_build_object('ok', true, 'id', nid, 'amount', amt);
end $$;

-- Ein Konto für beide Ansichten: der Kunde bekommt nur das eigene (p_client wird ignoriert), der Admin jedes
create or replace function public.razom_client_account(p_client uuid default null) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare c public.clients; p public.profiles; adm boolean := public.razom_is_admin(); th numeric := 25; today date := public.invoice_berlin_today(); leg numeric := 0;
begin
  if auth.uid() is null then return null; end if;
  if adm and p_client is not null then select * into c from public.clients where id = p_client; else adm := false; select * into c from public.clients where profile_id = auth.uid(); end if;
  if c.id is null then return null; end if;
  select * into p from public.profiles where id = c.profile_id;
  if p.birthday_coupon_eur > 0 and p.birthday_coupon_until >= today then leg := p.birthday_coupon_eur; end if;
  select coalesce(welcome_from_eur, 25) into th from public.platform_settings order by id::text limit 1;
  return jsonb_build_object('client_id', c.id, 'credit_balance', public.razom_client_credit(c.id),
    'coupon_balance', leg + coalesce((select sum(k.remaining_amount) from public.client_coupons k where k.client_id = c.id and (k.expires_at is null or k.expires_at >= today)), 0),
    'coupons', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'kind', k.kind, 'title', k.title, 'initial', k.initial_amount, 'rest', k.remaining_amount, 'percent', k.discount_percent, 'expires_at', k.expires_at,
        'min', case when k.kind in ('birthday', 'gift') then k.min_order_amount else greatest(k.min_order_amount, coalesce(th, 25)) end) order by k.expires_at nulls last, k.created_at)
      from public.client_coupons k where k.client_id = c.id and k.status = 'active' and (k.expires_at is null or k.expires_at >= today)), '[]'::jsonb),
    'tx', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'at', x.created_at, 'account', x.account, 'type', x.type, 'kind', x.kind, 'amount', x.amount, 'after', x.balance_after, 'method', x.pay_method,
        'note', case when adm or x.kind not in ('admin', 'system') then x.note else '' end, 'order_id', x.order_id, 'order_date', (select public.razom_date(to_jsonb(o) ->> 'order_date') from public.orders o where o.id::text = x.order_id)) order by x.created_at desc, x.id desc)
      from (select * from public.client_balance_transactions v where v.client_id = c.id or (v.client_id is null and v.profile_id = c.profile_id) order by v.created_at desc, v.id desc limit 500) x), '[]'::jsonb));
end $$;

-- ---------- 8. Einnahmen: Zufluss nach Zahlungsdatum ----------
-- received = Zahlungen für Aufträge (ohne „Guthaben“, das kam schon früher herein), tips = Trinkgeld, prepay = Vorauszahlungen abzüglich Rückzahlungen
create or replace function public.razom_income(p_from date, p_to date) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); adm boolean := public.razom_is_admin(); r jsonb;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  if p_from is null or p_to is null or p_from > p_to or p_to - p_from > 3700 then raise exception 'RAZOM_WS:date'; end if;
  with x as (
    select y.paid_at as d, case when y.method <> 'Guthaben' then y.amount else 0 end as rec, y.tip_amount as tip, y.credit_amount as pre, case when y.method = 'Guthaben' then y.amount else 0 end as used
      from public.order_payments y where y.owner_id = uid and y.deleted_at is null and y.paid_at between p_from and p_to
    union all
    select (l.created_at at time zone 'Europe/Berlin')::date, 0, 0, l.delta_balance, 0 from public.client_balance_log l
     where adm and l.kind in ('prepay', 'prepay_out') and coalesce(l.order_id, '') = '' and (l.created_at at time zone 'Europe/Berlin')::date between p_from and p_to
  ), m as (select to_char(d, 'YYYY-MM') as mon, sum(rec) as rec, sum(tip) as tip, sum(pre) as pre, sum(used) as used from x group by 1)
  select jsonb_build_object('received', coalesce(sum(rec), 0), 'tips', coalesce(sum(tip), 0), 'prepay', coalesce(sum(pre), 0), 'used', coalesce(sum(used), 0), 'total', coalesce(sum(rec + tip + pre), 0),
    'months', coalesce(jsonb_agg(jsonb_build_object('m', mon, 'received', rec, 'tips', tip, 'prepay', pre, 'used', used, 'total', rec + tip + pre) order by mon), '[]'::jsonb)) into r from m;
  return r;
end $$;

create or replace function public.razom_analytics(p_from timestamptz, p_to timestamptz) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  f timestamptz := coalesce(p_from, '2020-01-01'::timestamptz);
  t timestamptz := coalesce(p_to, now());
  pf timestamptz := f - (t - f);
  r jsonb;
begin
  if not public.razom_is_admin() then raise exception 'Nur für Admins'; end if;
  with
  ev as (select * from public.analytics_events where created_at >= f and created_at < t),
  evp as (select * from public.analytics_events where created_at >= pf and created_at < f),
  od as (select * from public.orders where created_at >= f and created_at < t),
  odp as (select * from public.orders where created_at >= pf and created_at < f),
  -- Teil 145: estimate_min ist um eigenes Guthaben gemindert; das ist bezahlter Umsatz und zählt mit
  -- Umsatz: Bruttobetrag (Stripe) oder vom Admin festgelegter Endbetrag (estimate_min, Teil 78)
  money as (
    select
      coalesce(sum(coalesce(o.gross_amount, o.estimate_min)) filter (where o.created_at >= f and o.created_at < t and o.status not in ('storniert')), 0) as rev,
      count(*) filter (where o.created_at >= f and o.created_at < t and o.status not in ('storniert') and coalesce(o.gross_amount, o.estimate_min) > 0) as rev_n,
      coalesce(sum(coalesce(o.gross_amount, o.estimate_min)) filter (where o.created_at >= pf and o.created_at < f and o.status not in ('storniert')), 0) as rev_p,
      count(*) filter (where o.created_at >= pf and o.created_at < f and o.status not in ('storniert') and coalesce(o.gross_amount, o.estimate_min) > 0) as rev_pn
    from (select x.created_at, x.status, x.gross_amount, x.estimate_min + public.razom_order_own(x.credit_applied_eur, x.credit_coupon_eur, x.credit_parts) as estimate_min from public.orders x) o where o.created_at >= pf and o.created_at < t
  )
  select jsonb_build_object(
    'from', f, 'to', t,
    'visits', (select count(*) from ev where name = 'app_open'),
    'visits_prev', (select count(*) from evp where name = 'app_open'),
    'active_clients', (select count(*) from auth.users u join public.profiles p on p.id = u.id where p.role = 'client' and u.last_sign_in_at >= f and u.last_sign_in_at < t),
    'clients_ordering', (select count(distinct client_id) from od),
    'clients_ordering_prev', (select count(distinct client_id) from odp),
    'orders', (select count(*) from od),
    'orders_prev', (select count(*) from odp),
    'orders_storno', (select count(*) from od where status = 'storniert'),
    'revenue', (select rev from money), 'revenue_n', (select rev_n from money),
    'revenue_prev', (select rev_p from money), 'revenue_prev_n', (select rev_pn from money),
    'tips', (select coalesce(sum(y.tip_amount), 0) from public.order_payments y where y.deleted_at is null and y.paid_at >= (f at time zone 'Europe/Berlin')::date and y.paid_at < (t at time zone 'Europe/Berlin')::date + 1),
    'tips_prev', (select coalesce(sum(y.tip_amount), 0) from public.order_payments y where y.deleted_at is null and y.paid_at >= (pf at time zone 'Europe/Berlin')::date and y.paid_at < (f at time zone 'Europe/Berlin')::date),
    'invoices_open_eur', (select coalesce(sum(gross_total), 0) from public.invoices where kind = 'invoice' and payment_status = 'offen' and cancels_invoice_id is null),
    'invoices_open_n', (select count(*) from public.invoices where kind = 'invoice' and payment_status = 'offen' and cancels_invoice_id is null),
    'subs_active', (select count(*) from public.clients where sub_status = 'active' and (sub_until is null or sub_until >= current_date)),
    'coupons_used', (select count(*) from public.client_coupons where is_used and used_at >= f and used_at < t),
    'coupons_used_prev', (select count(*) from public.client_coupons where is_used and used_at >= pf and used_at < f),
    'funnel', jsonb_build_object(
      'open', (select count(distinct sid) from ev where name = 'app_open'),
      'form', (select count(distinct sid) from ev where name = 'form_started' or (name = 'tab_view' and props ->> 'tab' = 'gesuch')),
      'filled', (select count(distinct sid) from ev where name = 'form_filled'),
      'sent', (select count(distinct sid) from ev where name = 'order_submitted')),
    'funnel_extra', jsonb_build_object(
      'photo', (select count(distinct sid) from ev where name = 'photo_ocr_used'),
      'ai', (select count(distinct sid) from ev where name = 'ai_helper_opened')),
    'top_places', (select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb) from (
        select left(btrim(coalesce(nullif(estimate_breakdown ->> 'place', ''), '')), 60) as k, count(*) as n
        from od where coalesce(estimate_breakdown ->> 'place', '') <> '' group by 1 order by 2 desc limit 10) x),
    'top_cities', (select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb) from (
        select coalesce(nullif(btrim(city), ''), postal_code) as k, sum(use_count)::int as n
        from public.saved_addresses where last_used_at >= f and coalesce(nullif(btrim(city), ''), postal_code) <> '' group by 1 order by 2 desc limit 10) x),
    'top_plz', (select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb) from (
        select postal_code as k, sum(use_count)::int as n from public.saved_addresses
        where last_used_at >= f and postal_code ~ '^\d{5}$' group by 1 order by 2 desc limit 10) x),
    'langs_orders', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(nullif(language, ''), '–') as k, count(*) as n from od group by 1) x),
    'langs_app', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(nullif(lang, ''), '–') as k, count(*) as n from ev where name = 'app_open' group by 1) x),
    'platforms', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(nullif(platform, ''), '–') as k, count(*) as n from ev where name = 'app_open' group by 1) x),
    'features', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(props ->> 'f', '–') as k, count(*) as n from ev where name = 'feature_click' group by 1) x),
    'heat_orders', (select coalesce(jsonb_agg(jsonb_build_array(d, h, n)), '[]'::jsonb) from (
        select extract(isodow from created_at at time zone 'Europe/Berlin')::int as d, extract(hour from created_at at time zone 'Europe/Berlin')::int as h, count(*) as n
        from od group by 1, 2) x),
    'heat_visits', (select coalesce(jsonb_agg(jsonb_build_array(d, h, n)), '[]'::jsonb) from (
        select extract(isodow from created_at at time zone 'Europe/Berlin')::int as d, extract(hour from created_at at time zone 'Europe/Berlin')::int as h, count(*) as n
        from ev where name = 'app_open' group by 1, 2) x),
    'sessions', (select count(distinct sid) from ev),
    'sessions_err', (select count(distinct e.sid) from public.client_error_logs e where e.created_at >= f and e.created_at < t and e.kind in ('js', 'net') and e.sid <> ''),
    'load_ms_avg', (select round(avg((props ->> 'ms')::numeric)) from ev where name = 'app_open' and (props ->> 'ms') ~ '^\d{1,6}$'),
    'load_ms_p90', (select percentile_cont(0.9) within group (order by (props ->> 'ms')::numeric) from ev where name = 'app_open' and (props ->> 'ms') ~ '^\d{1,6}$'),
    'errors_n', (select count(*) from public.client_error_logs where created_at >= f and created_at < t),
    'errors', (select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) from (
        select id, created_at, kind, message, screen, platform, ms, resolved from public.client_error_logs
        where not resolved order by created_at desc limit 25) x)
  ) into r;
  return r;
end $$;

-- ---------- 9. Rechte ----------
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('razom_client_credit', 'razom_client_money', 'razom_order_own', 'razom_ws_client', 'razom_ws_credit_state', 'razom_ws_pull', 'orders_zz145_pull', 'razom_ws_push', 'razom_ws_coupon_check',
              'razom_ws_wallet', 'razom_ws_coupon', 'razom_ws_credit_use', 'razom_ws_payments', 'razom_ws_recalc', 'razom_ws_lines', 'razom_ws_acc', 'razom_ws_order', 'razom_ws_save', 'razom_ws_pay_add', 'razom_ws_pay_del',
              'razom_ws_issue', 'razom_ws_storno', 'razom_ws_overview', 'crm_prepay_add', 'crm_coupon_grant', 'razom_client_account', 'razom_income') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.razom_ws_coupon(text, uuid, numeric), public.razom_ws_credit_use(text, numeric), public.razom_ws_order(text, jsonb), public.razom_ws_save(text, jsonb), public.razom_ws_pay_add(text, numeric, text, date, text, text),
  public.razom_ws_pay_del(uuid), public.razom_ws_issue(text, text, jsonb, date), public.razom_ws_storno(uuid, text), public.razom_ws_overview(), public.crm_prepay_add(uuid, numeric, text, text),
  public.crm_coupon_grant(uuid, text, numeric, numeric, date), public.razom_client_account(uuid), public.razom_income(date, date) to authenticated;

-- ---------- 10. Bestand: vorhandene Auftragskonten angleichen (Summen bleiben gleich) ----------
-- Bis Teil 143 steckte der Gutschein im Rabatt und eigenes Guthaben fehlte unter den Zahlungen.
do $$
declare r record;
begin
  for r in select a.order_id, a.owner_id, a.discount, a.total, a.paid_sum, s.gift, s.own, s.title from public.order_accounts a
             cross join lateral (select (j ->> 'gift')::numeric as gift, (j ->> 'own')::numeric as own, j ->> 'title' as title from public.razom_ws_credit_state(a.order_id) j) s
            where a.coupon_sum = 0 and (s.gift > 0 or s.own > 0) and not exists (select 1 from public.order_payments y where y.order_id = a.order_id and y.method = 'Guthaben') loop
    if r.gift > 0 and r.discount >= r.gift then update public.order_accounts set discount = discount - r.gift, coupon_sum = r.gift, coupon_title = left(r.title, 200) where order_id = r.order_id; end if;
    if r.own > 0 and r.paid_sum + r.own <= r.total then insert into public.order_payments (owner_id, order_id, amount, method, paid_at) values (r.owner_id, r.order_id, r.own, 'Guthaben', public.invoice_berlin_today()); end if;
    perform public.razom_ws_recalc(r.order_id);
  end loop;
end $$;

notify pgrst, 'reload schema';

-- Prüfen (SQL Editor):
--   select created_at, type, amount, balance_after, note from public.client_balance_transactions order by created_at desc limit 20;
--   select title, initial_amount, remaining_amount, min_order_amount, expires_at, status from public.client_coupons order by created_at desc limit 20;
