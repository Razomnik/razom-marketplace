-- RAZOM · Teil 227: Provisionsabrechnung (RAZOM → Dolmetscher) zu jedem erledigten Auftrag der Plattform.
--   * Eigener Nummernkreis PA-JJJJ-NNNN, lückenlos. Bei 0 % eine reine Abrechnung über 0,00 €, keine Rechnung und ohne Umsatzsteuer.
--   * Kommt später eine Provision, bleibt die Rechnung darüber der Beleg aus Teil 49 (issue_platform_fee_invoice); hier steht nur deren Nummer.
--   * Lesen: nur der Dolmetscher selbst und der Admin, nie der Kunde. Schreiben: nur der Server.
--   * Nichts rückwirkend: erst ab platform_settings.fee_statements_from (leer = aus).
-- Mehrfach ausführbar.

do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'platform_settings' and column_name = 'fee_statements_from') then
    alter table public.platform_settings add column fee_statements_from timestamptz;
    update public.platform_settings set fee_statements_from = now();
  end if;
end $$;

create table if not exists public.fee_statement_series (year integer primary key, next_no integer not null default 1);
alter table public.fee_statement_series enable row level security;
revoke all on public.fee_statement_series from anon, authenticated;

create table if not exists public.fee_statements (
  id            uuid primary key default gen_random_uuid(),
  translator_id uuid not null,            -- ohne Fremdschlüssel: der Beleg bleibt auch nach einer Kontolöschung (§ 147 AO)
  order_id      text not null,
  rev           integer not null default 1,
  number        text not null unique,
  replaces      text,                     -- Nummer der Abrechnung, die diese ersetzt
  issued_on     date not null,
  service_date  date,
  gross_eur     numeric(12,2) not null,
  fee_percent   numeric(5,2) not null,
  fee_eur       numeric(12,2) not null,
  promo         boolean not null default false,
  invoice_number text,                    -- Rechnung des Dolmetschers an den Kunden, falls schon ausgestellt
  seller        jsonb not null,
  recipient     jsonb not null,
  created_at    timestamptz not null default now(),
  unique (order_id, rev)
);
create index if not exists fee_statements_translator on public.fee_statements (translator_id, issued_on desc);
alter table public.fee_statements enable row level security;
revoke all on public.fee_statements from anon, authenticated;
grant select on public.fee_statements to authenticated;
drop policy if exists fee_statements_read on public.fee_statements;
create policy fee_statements_read on public.fee_statements for select to authenticated using (translator_id = auth.uid() or public.razom_is_admin());

-- p_fresh: Auftrag wird gerade erledigt; sonst zählt completed_at
create or replace function public.razom_fee_statement(p_order text, p_fresh boolean) returns text
  language plpgsql security definer set search_path = public as $$
declare o jsonb; s jsonb; tr public.profiles; last public.fee_statements; inv record; live timestamptz; done timestamptz; tid uuid;
  gross numeric; pct numeric; fee numeric; today date := public.invoice_berlin_today(); y integer := extract(year from public.invoice_berlin_today())::int; n integer; nr text;
begin
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  if o is null or not public.razom_order_done(o ->> 'status') then return null; end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id::text = 'main') desc limit 1;
  live := (s ->> 'fee_statements_from')::timestamptz; if live is null then return null; end if;
  tid := public.razom_uuid(o ->> 'translator_id');
  select * into tr from public.profiles where id = tid;
  if tr.id is null or tr.role <> 'translator' or tr.erased_at is not null or tid::text = coalesce(s ->> 'default_translator_id', '') then return null; end if;   -- RAZOM rechnet nicht mit sich selbst ab

  perform pg_advisory_xact_lock(hashtextextended('razom.fee_statement:' || p_order, 0));
  select * into last from public.fee_statements where order_id = p_order order by rev desc limit 1;
  done := nullif(o ->> 'completed_at', '')::timestamptz;
  if last.id is null and not p_fresh and (done is null or done < live) then return null; end if;

  select i.number, i.gross_total into inv from public.invoices i
   where i.order_id = p_order and i.issuer_id = tid and i.kind <> 'credit_note' and coalesce(i.app_meta ->> 'kind', '') <> 'platform_fee'
     and not exists (select 1 from public.invoices c where c.cancels_invoice_id = i.id) order by i.created_at desc limit 1;
  gross := coalesce(nullif(round(public.razom_num(o ->> 'gross_amount'), 2), 0), inv.gross_total);
  if coalesce(gross, 0) <= 0 then return null; end if;   -- Preis steht noch nicht fest: der nächste Schritt (Preis oder Rechnung) löst es aus
  pct := public.razom_num(o ->> 'fee_percent'); fee := round(public.razom_num(o ->> 'platform_fee'), 2);
  if fee is null or pct is null then
    pct := public.razom_fee_pct_order(tid, coalesce((o ->> 'is_pilot')::boolean, false), p_order); fee := round(gross * pct / 100, 2);
  end if;
  if last.id is not null and last.gross_eur = gross and last.fee_eur = fee then return last.number; end if;

  insert into public.fee_statement_series (year) values (y) on conflict do nothing;
  update public.fee_statement_series set next_no = next_no + 1 where year = y returning next_no - 1 into n;
  nr := 'PA-' || y || '-' || lpad(n::text, greatest(4, length(n::text)), '0');
  insert into public.fee_statements (translator_id, order_id, rev, number, replaces, issued_on, service_date, gross_eur, fee_percent, fee_eur, promo, invoice_number, seller, recipient)
  values (tid, p_order, coalesce(last.rev, 0) + 1, nr, last.number, today, public.razom_date(o ->> 'order_date'), gross, pct, fee,
    fee = 0 and (coalesce((s ->> 'launch_promo_zero_fee')::boolean, false) or coalesce((s ->> 'commission_flat_pct')::numeric, -1) = 0), inv.number,
    jsonb_build_object('name', coalesce(s ->> 'legal_name', ''), 'address', coalesce(s ->> 'legal_addr', ''), 'email', coalesce(s ->> 'legal_email', ''), 'vat_id', coalesce(s ->> 'legal_vat', '')),
    jsonb_build_object('name', coalesce(nullif(to_jsonb(tr) ->> 'company_name', ''), nullif(tr.full_name, ''), 'Dolmetscher'),
      'address', coalesce(nullif(to_jsonb(tr) ->> 'address', ''), concat_ws(E'\n', nullif(concat_ws(' ', to_jsonb(tr) ->> 'street', to_jsonb(tr) ->> 'house_number'), ''), nullif(concat_ws(' ', to_jsonb(tr) ->> 'postal_code', to_jsonb(tr) ->> 'city'), '')))));
  return nr;
end $$;
revoke all on function public.razom_fee_statement(text, boolean) from public, anon, authenticated;

create or replace function public.orders_z227_statement() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.translator_id is null or not public.razom_order_done(new.status) then return null; end if;
  if tg_op = 'UPDATE' and public.razom_order_done(old.status) and new.gross_amount is not distinct from old.gross_amount and new.platform_fee is not distinct from old.platform_fee then return null; end if;
  begin
    perform public.razom_fee_statement(new.id::text, tg_op = 'INSERT' or not public.razom_order_done(old.status));
  exception when others then raise warning 'RAZOM 227: Provisionsabrechnung nicht erstellt (%)', sqlstate;   -- der Abschluss des Auftrags darf daran nie scheitern
  end;
  return null;
end $$;
revoke all on function public.orders_z227_statement() from public, anon, authenticated;
drop trigger if exists orders_z227_statement on public.orders;
create trigger orders_z227_statement after insert or update on public.orders for each row execute function public.orders_z227_statement();

-- Preis stand beim Abschluss noch nicht fest: die Rechnung des Dolmetschers holt die Abrechnung nach
create or replace function public.invoices_z227_statement() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.order_id, '') = '' or new.kind = 'credit_note' or coalesce(new.app_meta ->> 'kind', '') = 'platform_fee' then return null; end if;
  begin
    update public.fee_statements set invoice_number = new.number where order_id = new.order_id and translator_id = new.issuer_id and invoice_number is null;   -- nur der Verweis, Beträge bleiben
    if exists (select 1 from public.fee_statements where order_id = new.order_id) then return null; end if;
    perform public.razom_fee_statement(new.order_id, false);
  exception when others then raise warning 'RAZOM 227: Provisionsabrechnung nicht erstellt (%)', sqlstate;
  end;
  return null;
end $$;
revoke all on function public.invoices_z227_statement() from public, anon, authenticated;
drop trigger if exists invoices_z227_statement on public.invoices;
create trigger invoices_z227_statement after insert on public.invoices for each row execute function public.invoices_z227_statement();

-- ---------- Kontolöschung: die Abrechnungen zählen zu den aufbewahrten Belegen (sonst wie Teil 219) ----------
create or replace function public.razom_erase_with_receipt(p_uid uuid, p_source text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; v_role text; s text := p_uid::text; n_docs integer; n_sup integer; n integer; del jsonb := '[]'; kept jsonb := '[]'; files jsonb := '[]'; rec public.erasure_receipts;
begin
  select role into v_role from public.profiles where id = p_uid and erased_at is null for update;
  if v_role is null then return public.razom_erase_profile(p_uid, p_source); end if;
  select count(*) into n_docs from public.translator_documents where translator_id = p_uid;
  select count(*) into n_sup from public.support_requests where user_id = p_uid;   -- Teil 219
  r := public.razom_erase_profile(p_uid, p_source);
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;

  del := jsonb_build_array(jsonb_build_object('k', 'profile'), jsonb_build_object('k', 'settings'), jsonb_build_object('k', 'login'));
  if v_role = 'translator' then
    del := del || jsonb_build_array(jsonb_build_object('k', 'bank'), jsonb_build_object('k', 'work'));
    if n_docs > 0 then del := del || jsonb_build_object('k', 'docs', 'n', n_docs); end if;
  end if;
  if (r ->> 'orders_anonymised')::int > 0 then del := del || jsonb_build_object('k', 'requests', 'n', (r ->> 'orders_anonymised')::int); end if;
  if (r ->> 'messages_cleared')::int > 0 then del := del || jsonb_build_object('k', 'messages', 'n', (r ->> 'messages_cleared')::int); end if;

  if n_sup > 0 then del := del || jsonb_build_object('k', 'support', 'n', n_sup); end if;

  select count(*) into n from public.orders where client_id::text = s or translator_id::text = s;
  if n > 0 then kept := kept || jsonb_build_object('k', 'orders', 'n', n); end if;
  select (select count(*) from public.invoices i where i.issuer_id::text = s or to_jsonb(i) ->> 'buyer_id' = s)
       + (select count(*) from public.fee_statements f where f.translator_id = p_uid)
       + (select count(*) from public.documents d where d.owner_id::text = s or exists (select 1 from public.orders o where o.id::text = to_jsonb(d) ->> 'order_id' and o.client_id::text = s)) into n;
  if n > 0 then kept := kept || jsonb_build_object('k', 'invoices', 'n', n); end if;
  select (select count(*) from public.order_payments p where p.owner_id::text = s or exists (select 1 from public.orders o where o.id::text = to_jsonb(p) ->> 'order_id' and o.client_id::text = s))
       + (select count(*) from public.expenses e where e.user_id::text = s) + (select count(*) from public.client_balance_log b where b.profile_id::text = s) into n;
  if n > 0 then kept := kept || jsonb_build_object('k', 'payments', 'n', n); end if;
  if exists (select 1 from public.translator_tax_data where translator_id = p_uid) then kept := kept || jsonb_build_object('k', 'tax'); end if;
  select count(*) into n from public.disputes where s in (opened_by::text, against_id::text);
  if n > 0 then kept := kept || jsonb_build_object('k', 'disputes', 'n', n); end if;
  kept := kept || jsonb_build_object('k', 'log');

  if to_regclass('storage.objects') is not null then
    begin execute 'select coalesce(jsonb_agg(name), ''[]''::jsonb) from storage.objects where bucket_id = ''translator-docs'' and split_part(name, ''/'', 1) = $1' into files using s;
    exception when others then files := '[]'; end;
  end if;
  insert into public.erasure_receipts (account_code, role, source, deleted, kept, files_due)
    values (public.razom_account_code(p_uid), v_role, p_source, del, kept, files) returning * into rec;
  return r || jsonb_build_object('receipt', jsonb_build_object('account_code', rec.account_code, 'role', rec.role, 'source', rec.source, 'erased_at', rec.erased_at, 'deleted', rec.deleted, 'kept', rec.kept));
end $$;
revoke all on function public.razom_erase_with_receipt(uuid, text) from public, anon, authenticated;

-- ---------- Datenkopie (Art. 15 DSGVO) mit den eigenen Abrechnungen ----------
do $$ begin
  if to_regprocedure('public.razom_settings_export_t219()') is null then alter function public.razom_settings_export() rename to razom_settings_export_t219; end if;
end $$;
revoke all on function public.razom_settings_export_t219() from public, anon, authenticated;
create or replace function public.razom_settings_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_settings_export_t219();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,fee_statements}', public.razom_rows('fee_statements', 'translator_id::text = $1', auth.uid()::text));
end $$;
revoke all on function public.razom_settings_export() from public, anon;
grant execute on function public.razom_settings_export() to authenticated;

notify pgrst, 'reload schema';
