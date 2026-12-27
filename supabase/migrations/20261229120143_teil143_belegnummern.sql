-- =====================================================================================================
-- RAZOM · Teil 143: Eigene Belegnummern je Dolmetscher
--   Je Aussteller und Belegart (RE, QU, REQ, ST, MA): Kürzel, Trennzeichen, Jahr ja/nein, Stellen, letzte vergebene
--   Nummer und Neustart im Januar oder durchlaufend. Jede Nummer entsteht nur in razom_ws_number, auch für den
--   älteren Rechnungsweg (Teil 44) und die Provisionsrechnung (Teil 49): ein Zähler je Belegart.
--   § 14 Abs. 4 Nr. 4 UStG (jede Nummer nur einmal):
--     * Neustart ohne Jahr in der Nummer ist ausgeschlossen (CHECK).
--     * Zwei Belegarten dürfen nicht dasselbe Kürzel haben.
--     * Der Zähler geht nie unter die höchste in RAZOM vergebene Nummer zurück.
--     * Gibt es eine Nummer schon (z. B. nach einem Formatwechsel), nimmt die Vergabe die nächste freie.
--   Bereits ausgestellte Belege behalten ihre Nummer. Kann mehrmals ausgeführt werden.
-- =====================================================================================================

create table if not exists public.document_numbering (
  owner_id      uuid not null references auth.users (id),
  type          text not null check (type in ('RE', 'QU', 'REQ', 'ST', 'MA')),
  prefix        text not null check (prefix ~ '^([A-Za-z0-9]([A-Za-z0-9-]{0,8}[A-Za-z0-9])?)?$'),
  sep           text not null default '-' check (sep in ('-', '/')),
  with_year     boolean not null default true,
  digits        integer not null default 3 check (digits between 2 and 6),
  yearly_reset  boolean not null default true,
  last_no       integer not null default 0 check (last_no between 0 and 999999),   -- zuletzt vergeben, auch außerhalb von RAZOM
  floor_no      integer not null default 0 check (floor_no >= 0),                  -- höchste in RAZOM vergebene Nummer im laufenden Zähler
  period        integer not null,                                                  -- Jahr, zu dem der Zähler gehört
  updated_at    timestamptz not null default now(),
  primary key (owner_id, type),
  constraint document_numbering_reset_ck check (with_year or not yearly_reset),
  constraint document_numbering_floor_ck check (last_no >= floor_no)
);
alter table public.document_numbering enable row level security;
drop policy if exists document_numbering_t143_read on public.document_numbering;
create policy document_numbering_t143_read on public.document_numbering for select to authenticated using (owner_id = auth.uid());
revoke all on public.document_numbering from public, anon, authenticated;
grant select on public.document_numbering to authenticated;

create or replace function public.razom_ws_format(p_prefix text, p_sep text, p_year integer, p_digits integer, p_no integer) returns text
  language sql immutable set search_path = public as $$
  select concat_ws(p_sep, nullif(p_prefix, ''), p_year::text, lpad(p_no::text, greatest(p_digits, length(p_no::text)), '0'));
$$;

-- Nummer schon vergeben? (Belege aus dem Arbeitsbereich und Ablage aus Teil 44)
create or replace function public.razom_ws_nr_used(p_uid uuid, p_type text, p_nr text, p_year integer, p_no integer) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.documents where owner_id = p_uid and lower(number) = lower(p_nr))
      or exists (select 1 from public.invoices where issuer_id = p_uid and lower(number) = lower(p_nr))
      or (p_type = 'RE' and exists (select 1 from public.invoices where issuer_id = p_uid and series_year = p_year and series_no = p_no));
$$;

-- Zeilen anlegen: übernimmt Kürzel und Stand der bisherigen Zähler (Teil 44 und 139)
create or replace function public.razom_ws_numbering_seed(p_uid uuid) returns void
  language plpgsql security definer set search_path = public as $$
declare y integer := extract(year from public.invoice_berlin_today())::integer; pf text; nx integer; fl integer; qn integer; qf integer; have boolean;
begin
  if (select count(*) from public.document_numbering where owner_id = p_uid) = 5 then return; end if;
  select prefix, next_no - 1 into pf, nx from public.invoice_series where issuer_id = p_uid and year = y;
  if pf is null then select prefix into pf from public.invoice_series where issuer_id = p_uid and year < y order by year desc limit 1; end if;
  pf := coalesce(nullif(pf, ''), public.razom_ws_seller(p_uid) ->> 'invoice_prefix', 'RE');
  pf := btrim(pf, '-'); if lower(pf) in ('', 'qu', 'req', 'st', 'ma') then pf := 'RE'; end if;
  select max(series_no) into fl from public.invoices where issuer_id = p_uid and series_year = y;
  select next_no - 1 into qn from public.document_series where owner_id = p_uid and type = 'QU' and year = y;
  have := exists (select 1 from public.documents where owner_id = p_uid and type = 'QU' and number like 'QU-' || y || '-%');
  qf := case when have then coalesce(qn, 0) else 0 end;
  insert into public.document_numbering (owner_id, type, prefix, period, last_no, floor_no)
  select p_uid, t, case when t = 'RE' then pf else t end, y,
         case t when 'RE' then greatest(coalesce(nx, 0), coalesce(fl, 0)) when 'QU' then coalesce(qn, 0) else 0 end,
         case t when 'RE' then coalesce(fl, 0) when 'QU' then qf else 0 end
    from unnest(array['RE', 'QU', 'REQ', 'ST', 'MA']) t
  on conflict do nothing;
end $$;

-- p_prefix stammt aus Teil 139 und wird nicht mehr benutzt.
-- Einzige Stelle, die eine Belegnummer vergibt. Läuft in der Transaktion des Belegs: Fehler = keine Nummer verbraucht.
create or replace function public.razom_ws_number(p_uid uuid, p_type text, p_prefix text) returns table (nr text, y integer, n integer)
  language plpgsql security definer set search_path = public as $$
declare s public.document_numbering;
begin
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || p_uid::text, 0));
  perform public.razom_ws_numbering_seed(p_uid);
  y := extract(year from public.invoice_berlin_today())::integer;
  select * into s from public.document_numbering where owner_id = p_uid and type = p_type for update;
  n := case when s.yearly_reset and s.period <> y then 0 else s.last_no end;
  loop
    n := n + 1; nr := public.razom_ws_format(s.prefix, s.sep, case when s.with_year then y end, s.digits, n);
    exit when not public.razom_ws_nr_used(p_uid, p_type, nr, y, n);
  end loop;
  update public.document_numbering set last_no = n, floor_no = n, period = y, updated_at = now() where owner_id = p_uid and type = p_type;
  return next;
end $$;

-- Einstellungen: Stand und nächste Nummer je Belegart
create or replace function public.razom_ws_numbering() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); y integer := extract(year from public.invoice_berlin_today())::integer; s public.document_numbering; r jsonb := '[]'; l integer; f integer; n integer; nr text;
begin
  if uid is null then raise exception 'RAZOM_WS:auth'; end if;
  if not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  perform public.razom_ws_numbering_seed(uid);
  for s in select * from public.document_numbering where owner_id = uid order by array_position(array['RE', 'QU', 'REQ', 'ST', 'MA'], type) loop
    l := case when s.yearly_reset and s.period <> y then 0 else s.last_no end; f := case when s.yearly_reset and s.period <> y then 0 else s.floor_no end; n := l;
    loop
      n := n + 1; nr := public.razom_ws_format(s.prefix, s.sep, case when s.with_year then y end, s.digits, n);
      exit when not public.razom_ws_nr_used(uid, s.type, nr, y, n);
    end loop;
    r := r || jsonb_build_object('type', s.type, 'prefix', s.prefix, 'sep', s.sep, 'with_year', s.with_year, 'digits', s.digits, 'yearly_reset', s.yearly_reset, 'last_no', l, 'floor_no', f, 'year', y, 'next', nr);
  end loop;
  return r;
end $$;

create or replace function public.razom_ws_numbering_set(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); y integer := extract(year from public.invoice_berlin_today())::integer; s public.document_numbering; pf text := btrim(coalesce(p ->> 'prefix', '')); f integer; l integer; wy boolean; yr boolean;
begin
  if uid is null then raise exception 'RAZOM_WS:auth'; end if;
  if not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || uid::text, 0));
  perform public.razom_ws_numbering_seed(uid);
  select * into s from public.document_numbering where owner_id = uid and type = p ->> 'type' for update;
  if not found then raise exception 'RAZOM_WS:type'; end if;
  if pf !~ '^([A-Za-z0-9]([A-Za-z0-9-]{0,8}[A-Za-z0-9])?)?$' then raise exception 'RAZOM_WS:prefix'; end if;
  if exists (select 1 from public.document_numbering where owner_id = uid and type <> s.type and lower(prefix) = lower(pf)) then raise exception 'RAZOM_WS:prefix_taken'; end if;
  if coalesce(p ->> 'sep', '') not in ('-', '/') or coalesce(p ->> 'digits', '') !~ '^[2-6]$' or coalesce(p ->> 'last_no', '') !~ '^\d{1,6}$' then raise exception 'RAZOM_WS:number'; end if;
  wy := coalesce((p ->> 'with_year')::boolean, true); yr := coalesce((p ->> 'yearly_reset')::boolean, wy);
  if yr and not wy then raise exception 'RAZOM_WS:reset_year'; end if;
  f := case when s.yearly_reset and s.period <> y then 0 else s.floor_no end; l := (p ->> 'last_no')::integer;
  if l < f then raise exception 'RAZOM_WS:number_back'; end if;
  update public.document_numbering set prefix = pf, sep = p ->> 'sep', with_year = wy, digits = (p ->> 'digits')::integer, yearly_reset = yr, last_no = l, floor_no = f, period = y, updated_at = now()
   where owner_id = uid and type = s.type;
  return public.razom_ws_numbering();
end $$;

-- ---------- Ausstellen über dieselbe Vergabe ----------
create or replace function public.issue_invoice(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  v_kind text := p->>'kind';
  v_ref text := nullif(p->>'client_ref', '');
  v_today date := public.invoice_berlin_today();
  v_net numeric; v_vat numeric; v_gross numeric; v_kl boolean;
  num record; v_orig public.invoices%rowtype; v_row public.invoices%rowtype;
  v_number text; v_render jsonb;
begin
  if uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if v_kind is null or v_kind not in ('invoice', 'receipt', 'credit_note') then raise exception 'invalid_kind'; end if;
  if v_ref is null or length(v_ref) > 120 then raise exception 'invalid_client_ref'; end if;

  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || uid::text, 0));   -- je Aussteller serialisiert

  select * into v_row from public.invoices where issuer_id = uid and client_ref = v_ref;
  if found then
    insert into public.invoice_events (invoice_id, actor, event) values (v_row.id, uid, 'replayed');
    return to_jsonb(v_row) || jsonb_build_object('replayed', true);
  end if;

  if not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'not_translator'; end if;

  v_net := round((p->>'net_total')::numeric, 2); v_vat := round((p->>'vat_total')::numeric, 2); v_gross := round((p->>'gross_total')::numeric, 2);
  v_kl := coalesce((p->'seller'->>'kleinunternehmer')::boolean, false);
  if v_net is null or v_vat is null or v_gross is null or abs(v_net + v_vat - v_gross) > 0.01 then raise exception 'totals_mismatch'; end if;
  if v_kl and v_vat <> 0 then raise exception 'kleinunternehmer_vat'; end if;
  if coalesce(p->'seller'->>'name', '') = '' or coalesce(p->'seller'->>'address_text', '') = '' or (coalesce(p->'seller'->>'tax_number', '') = '' and coalesce(p->'seller'->>'vat_id', '') = '') then
    raise exception 'seller_incomplete';   -- § 14 Abs. 4 Nr. 1, 2 UStG
  end if;
  if coalesce(p->'buyer'->>'name', '') = '' then raise exception 'buyer_missing'; end if;

  if v_kind = 'credit_note' then
    select * into v_orig from public.invoices where id = nullif(p->>'cancels_invoice_id', '')::uuid and issuer_id = uid;
    if not found or v_orig.kind = 'credit_note' then raise exception 'storno_target_invalid'; end if;
    if exists (select 1 from public.invoices where cancels_invoice_id = v_orig.id) then raise exception 'already_cancelled'; end if;
    if abs(v_gross + v_orig.gross_total) > 0.01 then raise exception 'storno_amount_mismatch'; end if;
  elsif v_gross < 0 then
    raise exception 'negative_invoice';
  end if;

  -- Teil 143: Nummer nach dem Muster des Ausstellers, gleicher Zähler wie im Arbeitsbereich
  select * into num from public.razom_ws_number(uid, case v_kind when 'invoice' then 'RE' when 'receipt' then 'QU' else 'ST' end, null);
  v_number := num.nr;

  v_render := coalesce(p->'render', '{}'::jsonb);
  v_render := jsonb_set(v_render, '{j}', coalesce(v_render->'j', '{}'::jsonb) || jsonb_build_object('nr', v_number)
              || case when v_kind = 'credit_note' then jsonb_build_object('stornoOf', v_orig.number, 'stornoDate', v_orig.issue_date) else '{}'::jsonb end);
  v_render := jsonb_set(v_render, '{date}', to_jsonb(v_today::text));

  v_row := public.invoice_insert_internal(uid, p, v_kind, v_number, case when v_kind = 'invoice' then num.y end, case when v_kind = 'invoice' then num.n end, v_today,
             case when p->>'source' = 'auto' then 'auto' else 'app' end, v_orig.id, v_render);
  insert into public.invoice_events (invoice_id, actor, event, data) values (v_row.id, uid, 'issued', jsonb_build_object('number', v_number, 'sha256', v_row.content_sha256));
  return to_jsonb(v_row) || jsonb_build_object('replayed', false);
end $$;

create or replace function public.issue_platform_fee_invoice(p_order_id text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  s jsonb; ord jsonb; tr jsonb; issuer uuid; v_row public.invoices%rowtype; num record;
  v_today date := public.invoice_berlin_today();
  v_number text; kl boolean; rate numeric; gross numeric; fee numeric; net numeric; vat numeric; pct numeric;
  seller jsonb; buyer jsonb; vat_no text; ref text; p jsonb; sdate date; oid text;
begin
  if auth.uid() is not null and not public.razom_is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  if to_regclass('public.orders') is null then return jsonb_build_object('skipped', 'no_orders'); end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id::text = 'main') desc limit 1;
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
    select * into num from public.razom_ws_number(issuer, 'RE', null);   -- Teil 143
    v_number := num.nr;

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
    v_row := public.invoice_insert_internal(issuer, p, 'invoice', v_number, num.y, num.n, v_today, 'auto', null,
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
  perform public.razom_ws_recalc(d.order_id);
  return to_jsonb(x) - 'owner_id';
end $$;

create or replace function public.razom_ws_confirm(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; d public.documents; x public.documents; pay jsonb; nr text; snap jsonb;
begin
  a := public.razom_ws_acc(p_order);
  select * into d from public.documents where id = a.document_id;
  if not found or d.type <> 'RE' then raise exception 'RAZOM_WS:no_invoice'; end if;
  if a.paid_sum <= 0 then raise exception 'RAZOM_WS:not_paid'; end if;
  pay := public.razom_ws_payments(p_order);
  select * into x from public.documents where related_document_id = d.id and type = 'REQ' order by issued_at desc limit 1;
  if found and x.snapshot_json -> 'payments' = pay then return to_jsonb(x) - 'owner_id'; end if;
  select x1.nr into nr from public.razom_ws_number(auth.uid(), 'REQ', null) x1;
  snap := (d.snapshot_json - 'due_date') || jsonb_build_object('type', 'REQ', 'number', nr, 'date', public.invoice_berlin_today(), 'payments', pay, 'paid', a.paid_sum, 'remaining', greatest(a.remaining_sum, 0),
    'fees', least(a.fees_sum, greatest(-a.remaining_sum, 0)), 'method', a.payment_method, 'related', jsonb_build_object('type', 'RE', 'number', d.number, 'date', d.snapshot_json ->> 'date'));
  insert into public.documents (owner_id, order_id, type, number, subtotal, discount, total, related_document_id, snapshot_json)
  values (auth.uid(), p_order, 'REQ', nr, d.subtotal, d.discount, d.total, d.id, snap) returning * into x;
  return to_jsonb(x) - 'owner_id';
end $$;

create or replace function public.razom_ws_remind(p_document uuid, p_level text, p_fee numeric, p_due date) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d public.documents; a public.order_accounts; k public.tasks; x public.documents; today date := public.invoice_berlin_today(); lv text[] := array['reminder', 'mahnung_1', 'mahnung_2'];
        fee numeric := round(coalesce(p_fee, 0), 2); prev numeric; open_sum numeric; snap jsonb; nr text;
begin
  select * into d from public.documents where id = p_document and owner_id = auth.uid() and type = 'RE';
  if not found then raise exception 'RAZOM_WS:not_found'; end if;
  a := public.razom_ws_acc(d.order_id);
  if a.document_id is distinct from d.id then raise exception 'RAZOM_WS:cancelled'; end if;
  if a.remaining_sum <= 0 then raise exception 'RAZOM_WS:paid'; end if;
  select * into k from public.tasks where document_id = d.id for update;
  if k.due_date >= today then raise exception 'RAZOM_WS:not_overdue'; end if;
  if p_level is null or array_position(lv, p_level) is null
     or exists (select 1 from public.invoice_reminders r where r.document_id = d.id and array_position(lv, r.level) >= array_position(lv, p_level)) then raise exception 'RAZOM_WS:level'; end if;
  if fee < 0 or fee > 50 or (p_level = 'reminder' and fee > 0) then raise exception 'RAZOM_WS:fee'; end if;
  if p_due is null or p_due <= today or p_due > today + 60 then raise exception 'RAZOM_WS:due'; end if;
  select coalesce(sum(fee_amount), 0) into prev from public.invoice_reminders where document_id = d.id;
  open_sum := a.remaining_sum; select x1.nr into nr from public.razom_ws_number(auth.uid(), 'MA', null) x1;
  snap := jsonb_build_object('v', 1, 'type', 'MA', 'number', nr, 'date', today, 'due_date', p_due, 'service_date', d.snapshot_json ->> 'service_date', 'level', p_level,
    'seller', d.snapshot_json -> 'seller', 'buyer', d.snapshot_json -> 'buyer', 'small_business', d.snapshot_json -> 'small_business',
    'related', jsonb_build_object('type', 'RE', 'number', d.number, 'date', d.snapshot_json ->> 'date', 'due_date', d.due_date, 'total', d.total),
    'payments', public.razom_ws_payments(d.order_id), 'paid', a.paid_sum, 'open', open_sum, 'fee', fee, 'fees_before', prev, 'total', open_sum + prev + fee);
  insert into public.documents (owner_id, order_id, type, number, due_date, subtotal, total, related_document_id, snapshot_json)
  values (auth.uid(), d.order_id, 'MA', nr, p_due, open_sum, open_sum + prev + fee, d.id, snap) returning * into x;
  insert into public.invoice_reminders (owner_id, order_id, document_id, reminder_document_id, level, fee_amount, new_due_date) values (auth.uid(), d.order_id, d.id, x.id, p_level, fee, p_due);
  update public.tasks set due_date = p_due, status = 'plan', auto_done = false, completed_at = null where id = k.id;
  perform public.razom_ws_recalc(d.order_id);
  return to_jsonb(x) - 'owner_id';
end $$;

-- ältere App-Fassungen: Vorschau und Startnummer zeigen auf dieselben Einstellungen
create or replace function public.invoice_peek_next(p_prefix text default '') returns text
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return null; end if;
  return (select x ->> 'next' from jsonb_array_elements(public.razom_ws_numbering()) x where x ->> 'type' = 'RE');
end $$;
create or replace function public.set_invoice_series(p_year int, p_prefix text, p_start int) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  raise exception 'Bitte die Nummern unter Einstellungen → Nummern der Belege ändern.' using errcode = 'P0001';
end $$;
drop function if exists public.razom_ws_series(text, integer, integer);

do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('razom_ws_format', 'razom_ws_nr_used', 'razom_ws_numbering_seed', 'razom_ws_number', 'razom_ws_numbering', 'razom_ws_numbering_set',
                                                         'razom_ws_storno', 'razom_ws_confirm', 'razom_ws_remind', 'issue_invoice', 'issue_platform_fee_invoice', 'invoice_peek_next', 'set_invoice_series') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.razom_ws_numbering(), public.razom_ws_numbering_set(jsonb), public.razom_ws_storno(uuid, text), public.razom_ws_confirm(text), public.razom_ws_remind(uuid, text, numeric, date),
  public.issue_invoice(jsonb), public.issue_platform_fee_invoice(text), public.invoice_peek_next(text), public.set_invoice_series(int, text, int) to authenticated;
grant execute on function public.issue_platform_fee_invoice(text) to service_role;

notify pgrst, 'reload schema';
