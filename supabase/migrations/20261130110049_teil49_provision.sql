-- =====================================================================================
-- RAZOM · Teil 49: Plattformprovision, Split Payment (Stripe Connect), Provisionsrechnung
--   1. platform_settings: Provisionssätze (Standard / Pro) im Admin, USt-Status von RAZOM, Provisionsrechnung an/aus
--   2. orders: gross_amount, platform_fee, net_payout, fee_percent, fee_locked_at (+ Stripe-Referenzen)
--      Der Server rechnet die Provision selbst (Trigger). Geschlossener Pilot (is_pilot) und Start-Phase = 0 %.
--      Ab Zahlung (payment_status escrow_held / paid_out / invoice_*) sind die Beträge festgeschrieben.
--   3. invoices: gross_amount, platform_fee, net_payout (beim Ausstellen aus dem Auftrag übernommen,
--      danach durch invoices_guard aus Teil 44 unveränderbar – GoBD)
--   4. issue_platform_fee_invoice(order_id): Rechnung von RAZOM an den Dolmetscher über die einbehaltene
--      Provision (§ 14 UStG), eigener lückenloser Nummernkreis des RAZOM-Kontos, Dolmetscher kann sie lesen.
--
-- Idempotent: mehrfach ausführbar. Ohne diese Migration rechnet die App wie bisher im Browser.
-- =====================================================================================

-- ---------- 1. platform_settings ----------
alter table public.platform_settings add column if not exists commission_basis_pct numeric(5,2) not null default 4.78;
alter table public.platform_settings add column if not exists commission_pro_pct   numeric(5,2) not null default 2.9;
alter table public.platform_settings add column if not exists platform_vat_rate    numeric(5,2) not null default 19;
alter table public.platform_settings add column if not exists platform_kleinunternehmer boolean not null default false;
alter table public.platform_settings add column if not exists fee_invoice_enabled  boolean not null default true;
alter table public.platform_settings add column if not exists fee_invoice_issuer_id uuid;
alter table public.platform_settings add column if not exists fee_invoice_prefix   text not null default 'RZP-';
alter table public.platform_settings add column if not exists legal_name  text default '';
alter table public.platform_settings add column if not exists legal_addr  text default '';
alter table public.platform_settings add column if not exists legal_vat   text default '';
alter table public.platform_settings add column if not exists legal_email text default '';

do $$ begin
  alter table public.platform_settings add constraint platform_settings_commission_ck
    check (commission_basis_pct between 0 and 30 and commission_pro_pct between 0 and 30 and platform_vat_rate between 0 and 30);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.platform_settings add constraint platform_settings_fee_prefix_ck check (fee_invoice_prefix ~ '^[A-Za-z0-9-]{0,8}$');
exception when duplicate_object then null; end $$;

-- Aktueller Satz für einen Dolmetscher (in Prozent). Pilot und Start-Phase: 0 %.
create or replace function public.razom_fee_pct(p_translator uuid, p_pilot boolean default false) returns numeric
  language plpgsql stable security definer set search_path = public as $$
declare s jsonb; plan text;
begin
  if coalesce(p_pilot, false) then return 0; end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id = 'main') desc limit 1;
  if s is null then s := '{}'::jsonb; end if;
  if coalesce((s->>'launch_promo_zero_fee')::boolean, false) then return 0; end if;
  select to_jsonb(p)->>'plan' into plan from public.profiles p where p.id = p_translator;
  if plan = 'pro' then return coalesce((s->>'commission_pro_pct')::numeric, 2.9); end if;
  return coalesce((s->>'commission_basis_pct')::numeric, 4.78);
end $$;
revoke all on function public.razom_fee_pct(uuid, boolean) from public, anon;
grant execute on function public.razom_fee_pct(uuid, boolean) to authenticated, service_role;

-- ---------- 2. orders ----------
do $$ begin
  if to_regclass('public.orders') is null then raise notice 'Teil 49: Tabelle orders fehlt – übersprungen'; return; end if;
  alter table public.orders add column if not exists gross_amount numeric(12,2);
  alter table public.orders add column if not exists platform_fee numeric(12,2);
  alter table public.orders add column if not exists net_payout   numeric(12,2);
  alter table public.orders add column if not exists fee_percent  numeric(5,2);
  alter table public.orders add column if not exists fee_locked_at timestamptz;
  alter table public.orders add column if not exists stripe_session_id text;
  alter table public.orders add column if not exists stripe_payment_intent_id text;
  alter table public.orders add column if not exists fee_invoice_id uuid;
  alter table public.orders add column if not exists fee_invoice_number text;
  alter table public.orders add column if not exists platform_fee_amount numeric(12,2);        -- ältere Spaltennamen (App bis Teil 48)
  alter table public.orders add column if not exists translator_payout_amount numeric(12,2);
  begin
    alter table public.orders add constraint orders_fee_split_ck check (
      gross_amount is null or platform_fee is null or net_payout is null
      or (platform_fee >= 0 and platform_fee <= gross_amount and abs(gross_amount - platform_fee - net_payout) <= 0.01));
  exception when duplicate_object then null; end;
end $$;

create or replace function public.orders_teil49_fee() returns trigger
  language plpgsql security definer set search_path = public as $$
declare
  n jsonb := to_jsonb(new); o jsonb;
  priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin();   -- Server, Webhook, Admin
  locked_before boolean := false; lock_now boolean; price numeric; pct numeric; fee numeric;
begin
  if tg_op = 'UPDATE' then o := to_jsonb(old); locked_before := old.fee_locked_at is not null; end if;

  -- Stripe- und Rechnungsreferenzen setzt nur der Server
  if not priv then
    new.stripe_session_id        := case when o is null then null else old.stripe_session_id end;
    new.stripe_payment_intent_id := case when o is null then null else old.stripe_payment_intent_id end;
    new.fee_invoice_id           := case when o is null then null else old.fee_invoice_id end;
    new.fee_invoice_number       := case when o is null then null else old.fee_invoice_number end;
  end if;

  -- Nach der Zahlung festgeschrieben: nur Server/Admin dürfen korrigieren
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

  -- Webhook (Server) liefert die tatsächlich bei Stripe einbehaltenen Beträge
  if priv and lock_now and new.fee_locked_at is not null and new.gross_amount is not null and new.platform_fee is not null then
    new.net_payout := round(new.gross_amount - new.platform_fee, 2);
  else
    price := public.razom_num(n->>'agreed_price');
    if price > 0 then
      pct := public.razom_fee_pct(public.razom_uuid(n->>'translator_id'), coalesce((n->>'is_pilot')::boolean, false));
      fee := round(price * pct / 100, 2);
      new.gross_amount := round(price, 2); new.fee_percent := pct; new.platform_fee := fee; new.net_payout := round(price - fee, 2);
    else
      new.gross_amount := null; new.fee_percent := null; new.platform_fee := null; new.net_payout := null;
    end if;
    new.fee_locked_at := case when lock_now and price > 0 then now() else null end;
  end if;

  -- Alte Spalten mitführen, außer die App setzt sie in diesem Schritt ausdrücklich (z. B. Bonus-Gutschrift)
  if o is null or (new.platform_fee_amount is not distinct from old.platform_fee_amount
                   and new.translator_payout_amount is not distinct from old.translator_payout_amount) then
    new.platform_fee_amount := new.platform_fee; new.translator_payout_amount := new.net_payout;
  end if;
  return new;
end $$;

do $$ begin
  if to_regclass('public.orders') is not null then
    execute 'drop trigger if exists orders_teil49_fee on public.orders';
    execute 'create trigger orders_teil49_fee before insert or update on public.orders for each row execute function public.orders_teil49_fee()';
  end if;
end $$;

-- Bestand übernehmen: bezahlte Aufträge mit den damals gespeicherten Beträgen festschreiben, offene neu berechnen
do $$ begin
  if to_regclass('public.orders') is null then return; end if;
  perform set_config('razom.trusted', '1', true);
  execute $q$
    update public.orders set gross_amount = round(public.razom_num(to_jsonb(orders)->>'agreed_price'), 2),
           platform_fee = coalesce(platform_fee_amount, 0), fee_locked_at = coalesce(fee_locked_at, now()),
           fee_percent = case when public.razom_num(to_jsonb(orders)->>'agreed_price') > 0
                              then round(coalesce(platform_fee_amount, 0) * 100 / public.razom_num(to_jsonb(orders)->>'agreed_price'), 2) end
     where gross_amount is null and fee_locked_at is null
       and to_jsonb(orders)->>'payment_status' in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid')
       and public.razom_num(to_jsonb(orders)->>'agreed_price') > 0
       and coalesce(platform_fee_amount, 0) <= public.razom_num(to_jsonb(orders)->>'agreed_price')$q$;
  execute $q$ update public.orders set gross_amount = gross_amount where gross_amount is null and fee_locked_at is null
                and public.razom_num(to_jsonb(orders)->>'agreed_price') > 0 $q$;
  perform set_config('razom.trusted', '', true);
exception when others then
  perform set_config('razom.trusted', '', true);
  raise notice 'Teil 49: Bestandsübernahme übersprungen (%)', sqlerrm;
end $$;

-- ---------- 3. invoices: Aufteilung beim Ausstellen festhalten ----------
alter table public.invoices add column if not exists gross_amount numeric(12,2);
alter table public.invoices add column if not exists platform_fee numeric(12,2);
alter table public.invoices add column if not exists net_payout   numeric(12,2);
alter table public.invoices add column if not exists fee_percent  numeric(5,2);

create or replace function public.invoices_teil49_split() returns trigger
  language plpgsql security definer set search_path = public as $$
declare ord jsonb; orig public.invoices%rowtype;
begin
  if coalesce(new.app_meta->>'kind', '') = 'platform_fee' then
    -- Provisionsrechnung von RAZOM: Bruttoauftragswert, Provision (= Rechnungsbetrag), Auszahlung an den Dolmetscher
    new.buyer_id := public.razom_uuid(new.app_meta->>'buyer_id');
    new.gross_amount := round(public.razom_num(new.app_meta->>'order_gross'), 2);
    new.platform_fee := new.gross_total;
    new.fee_percent := nullif(public.razom_num(new.app_meta->>'fee_percent'), 0);
    new.net_payout := round(new.gross_amount - new.platform_fee, 2);
    return new;
  end if;
  if new.kind = 'credit_note' and new.cancels_invoice_id is not null then
    select * into orig from public.invoices where id = new.cancels_invoice_id;
    if found then
      new.gross_amount := -orig.gross_amount; new.platform_fee := -orig.platform_fee; new.net_payout := -orig.net_payout; new.fee_percent := orig.fee_percent;
      return new;
    end if;
  end if;
  new.gross_amount := new.gross_total; new.platform_fee := 0; new.fee_percent := null;
  if new.order_id is not null and to_regclass('public.orders') is not null then
    execute 'select to_jsonb(o) from public.orders o where o.id::text = $1 limit 1' into ord using new.order_id;
    if ord is not null and public.razom_uuid(ord->>'translator_id') = new.issuer_id and ord->>'platform_fee' is not null then
      new.platform_fee := least(round(public.razom_num(ord->>'platform_fee'), 2), greatest(new.gross_total, 0));
      new.fee_percent := nullif(public.razom_num(ord->>'fee_percent'), 0);
    end if;
  end if;
  new.net_payout := round(new.gross_amount - new.platform_fee, 2);
  return new;
end $$;
drop trigger if exists invoices_teil49_split on public.invoices;
create trigger invoices_teil49_split before insert on public.invoices for each row execute function public.invoices_teil49_split();

-- Dolmetscher sieht die an ihn gerichteten Provisionsrechnungen (nur lesen)
drop policy if exists "buyer read" on public.invoices;
create policy "buyer read" on public.invoices for select to authenticated using (buyer_id = auth.uid());
drop policy if exists "buyer read" on public.invoice_lines;
create policy "buyer read" on public.invoice_lines for select to authenticated
  using (exists (select 1 from public.invoices i where i.id = invoice_id and i.buyer_id = auth.uid()));

-- ---------- 4. Provisionsrechnung RAZOM → Dolmetscher ----------
create or replace function public.issue_platform_fee_invoice(p_order_id text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  s jsonb; ord jsonb; tr jsonb; issuer uuid; v_row public.invoices%rowtype; ser public.invoice_series%rowtype;
  v_today date := public.invoice_berlin_today(); v_year int := extract(year from public.invoice_berlin_today())::int;
  v_number text; v_prefix text; kl boolean; rate numeric; gross numeric; fee numeric; net numeric; vat numeric; pct numeric;
  seller jsonb; buyer jsonb; vat_no text; ref text; p jsonb; sdate date; oid text;
begin
  if auth.uid() is not null and not public.razom_is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  if to_regclass('public.orders') is null then return jsonb_build_object('skipped', 'no_orders'); end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id = 'main') desc limit 1;
  if s is null or not coalesce((s->>'fee_invoice_enabled')::boolean, true) then return jsonb_build_object('skipped', 'disabled'); end if;

  execute 'select to_jsonb(o) from public.orders o where o.id::text = $1 limit 1' into ord using p_order_id;
  if ord is null then return jsonb_build_object('skipped', 'order_not_found'); end if;
  oid := ord->>'id';
  if coalesce(ord->>'fee_invoice_id', '') <> '' then
    return jsonb_build_object('skipped', 'exists', 'id', ord->>'fee_invoice_id', 'number', ord->>'fee_invoice_number');
  end if;
  fee := round(public.razom_num(ord->>'platform_fee'), 2); gross := round(public.razom_num(ord->>'gross_amount'), 2);
  pct := public.razom_num(ord->>'fee_percent');
  if coalesce(ord->>'fee_locked_at', '') = '' then return jsonb_build_object('skipped', 'not_paid'); end if;
  if coalesce((ord->>'is_pilot')::boolean, false) or fee <= 0 then return jsonb_build_object('skipped', 'no_fee'); end if;

  issuer := coalesce(public.razom_uuid(s->>'fee_invoice_issuer_id'),
                     (select p2.id from public.profiles p2 where p2.role = 'admin' order by p2.id limit 1));
  if issuer is null or not exists (select 1 from auth.users u where u.id = issuer) then return jsonb_build_object('skipped', 'no_issuer'); end if;

  -- Verkäufer = RAZOM (Impressum-Daten aus dem Admin). Platzhalter ([…]) gelten als unvollständig.
  vat_no := upper(regexp_replace(coalesce(s->>'legal_vat', ''), '\s', '', 'g'));
  if coalesce(s->>'legal_name', '') = '' or coalesce(s->>'legal_addr', '') = '' or vat_no = ''
     or (coalesce(s->>'legal_name', '') || coalesce(s->>'legal_addr', '') || vat_no) ~ '[\[\]]' then
    return jsonb_build_object('skipped', 'seller_incomplete');
  end if;
  kl := coalesce((s->>'platform_kleinunternehmer')::boolean, false);
  rate := case when kl then 0 else coalesce((s->>'platform_vat_rate')::numeric, 19) end;
  seller := jsonb_build_object('name', s->>'legal_name', 'address_text', s->>'legal_addr', 'email', coalesce(s->>'legal_email', ''),
                               'vat_id', case when vat_no ~ '^DE[0-9]{9}$' then vat_no else '' end,
                               'tax_number', case when vat_no ~ '^DE[0-9]{9}$' then '' else s->>'legal_vat' end,
                               'kleinunternehmer', kl, 'address', jsonb_build_object('country', 'DE'));

  select to_jsonb(t) into tr from public.profiles t where t.id = public.razom_uuid(ord->>'translator_id');
  buyer := jsonb_build_object('name', coalesce(nullif(tr->>'company_name', ''), nullif(tr->>'full_name', ''), nullif(ord->>'translator_name', ''), 'Dolmetscher'),
                              'address_text', coalesce(nullif(tr->>'address', ''), concat_ws(' ', nullif(tr->>'street', ''), nullif(tr->>'house_number', ''), nullif(tr->>'postal_code', ''), nullif(tr->>'city', ''))),
                              'email', coalesce(tr->>'email', ''), 'order_reference', left(oid, 40), 'address', jsonb_build_object('country', 'DE'));

  net := case when kl then fee else round(fee / (1 + rate / 100), 2) end;
  vat := round(fee - net, 2);
  sdate := coalesce(nullif(left(ord->>'paid_at', 10), '')::date, (ord->>'fee_locked_at')::timestamptz::date, v_today);
  ref := 'fee:' || oid;

  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || issuer::text, 0));
  select * into v_row from public.invoices where issuer_id = issuer and client_ref = ref;
  if not found then
    select prefix into v_prefix from public.invoice_series where issuer_id = issuer and year < v_year order by year desc limit 1;
    v_prefix := coalesce(v_prefix, nullif(s->>'fee_invoice_prefix', ''), '');
    if v_prefix !~ '^[A-Za-z0-9-]{0,8}$' then v_prefix := ''; end if;
    insert into public.invoice_series (issuer_id, year, prefix, start_no, next_no) values (issuer, v_year, v_prefix, 1, 1) on conflict do nothing;
    select * into ser from public.invoice_series where issuer_id = issuer and year = v_year for update;
    if ser.next_no > 9999 then raise exception 'series_exhausted'; end if;
    v_number := ser.prefix || v_year::text || '-' || lpad(ser.next_no::text, 4, '0');
    update public.invoice_series set next_no = ser.next_no + 1 where issuer_id = issuer and year = v_year;

    p := jsonb_build_object(
      'client_ref', ref, 'order_id', oid, 'service_date', sdate, 'seller', seller, 'buyer', buyer,
      'vat_category', case when kl then 'E' else 'S' end, 'vat_rate', rate,
      'net_total', net, 'vat_total', vat, 'gross_total', fee, 'payment_means_code', '97',
      'payment_status', 'bezahlt', 'paid_on', v_today, 'payment_method', 'Einbehalt über Stripe Connect',
      'app_meta', jsonb_build_object('kind', 'platform_fee', 'buyer_id', ord->>'translator_id', 'order_gross', gross, 'fee_percent', pct,
                                     'kunde', buyer->>'name', 'summe', fee, 'orderId', oid),
      'lines', jsonb_build_array(jsonb_build_object(
        'line_no', 1, 'name', 'Vermittlungsprovision RAZOM',
        'description', format('Auftrag %s vom %s · %s %% von %s EUR (Bruttoauftragswert) · einbehalten bei Zahlung', left(oid, 8), to_char(sdate, 'DD.MM.YYYY'),
                              replace(trim(to_char(pct, 'FM990.00')), '.', ','), replace(to_char(gross, 'FM9999990.00'), '.', ',')),
        'quantity', 1, 'unit_code', 'C62', 'unit_price', net, 'line_net', net)));
    perform set_config('razom.trusted', '1', true);
    v_row := public.invoice_insert_internal(issuer, p, 'invoice', v_number, v_year, ser.next_no, v_today, 'auto', null,
                                            jsonb_build_object('kind', 'platform_fee', 'date', v_today));
    insert into public.invoice_events (invoice_id, actor, event, data)
      values (v_row.id, auth.uid(), 'issued', jsonb_build_object('number', v_number, 'sha256', v_row.content_sha256, 'kind', 'platform_fee'));
  else
    perform set_config('razom.trusted', '1', true);
  end if;
  execute 'update public.orders set fee_invoice_id = $1, fee_invoice_number = $2 where id::text = $3' using v_row.id, v_row.number, oid;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('id', v_row.id, 'number', v_row.number, 'gross_total', v_row.gross_total);
end $$;
revoke all on function public.issue_platform_fee_invoice(text) from public, anon;
grant execute on function public.issue_platform_fee_invoice(text) to authenticated, service_role;

-- Vorschau für Admin/App: Aufteilung eines Betrags mit dem aktuellen Satz
create or replace function public.fee_quote(p_amount numeric, p_translator uuid, p_pilot boolean default false) returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('gross', round(p_amount, 2), 'pct', x.pct, 'fee', round(p_amount * x.pct / 100, 2),
                            'net', round(p_amount, 2) - round(p_amount * x.pct / 100, 2))
  from (select public.razom_fee_pct(p_translator, p_pilot) as pct) x;
$$;
revoke all on function public.fee_quote(numeric, uuid, boolean) from public, anon;
grant execute on function public.fee_quote(numeric, uuid, boolean) to authenticated, service_role;
