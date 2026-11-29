-- =====================================================================================
-- RAZOM · Teil 44: Rechnungsablage in Supabase (Frankfurt)
--   § 14 Abs. 4 Nr. 4 UStG  – fortlaufende, einmalige Rechnungsnummer (lückenlos je Aussteller und Jahr)
--   § 14b UStG / § 147 AO   – Aufbewahrung 8 Jahre ab Ende des Ausstellungsjahres (seit BEG IV, 2025)
--   GoBD                     – Unveränderbarkeit: kein UPDATE der Rechnungsinhalte, kein DELETE,
--                              Korrektur ausschließlich per Stornorechnung (Typ 381), Protokoll aller Ereignisse
--   EN 16931 / XRechnung / ZUGFeRD – Datenmodell vorbereitet (Verkäufer/Käufer strukturiert, Positionen mit
--                              UN/ECE-Einheiten, USt-Kategorie, Zahlungsart-Code). XML-Erzeugung folgt später.
--
-- Ausführen: Supabase → SQL Editor → gesamten Inhalt einfügen → Run. Mehrfach ausführbar (idempotent).
-- Die App (dolmetscherhub_standalone.html) erkennt die Tabellen automatisch; ohne Migration nummeriert sie
-- wie bisher lokal im Browser.
-- =====================================================================================

-- ---------- 1. Nummernkreise: ein Zähler je Aussteller und Kalenderjahr ----------
create table if not exists public.invoice_series (
  issuer_id  uuid        not null references auth.users(id),
  year       int         not null check (year between 2000 and 2100),
  prefix     text        not null default '' check (prefix ~ '^[A-Za-z0-9-]{0,8}$'),
  start_no   int         not null default 1 check (start_no between 1 and 9999),
  next_no    int         not null default 1 check (next_no >= 1),
  created_at timestamptz not null default now(),
  primary key (issuer_id, year)
);

-- ---------- 2. Rechnungen (Kopf) ----------
create table if not exists public.invoices (
  id                   uuid primary key default gen_random_uuid(),
  issuer_id            uuid        not null references auth.users(id),
  client_ref           text        not null check (length(client_ref) between 1 and 120),   -- Idempotenzschlüssel der App
  kind                 text        not null check (kind in ('invoice', 'receipt', 'credit_note')),
  type_code            text        not null check (type_code in ('380', '381')),           -- UNTDID 1001 (BT-3)
  number               text        not null,                                                -- BT-1
  series_year          int,
  series_no            int,
  source               text        not null default 'app' check (source in ('app', 'auto', 'legacy_import')),
  issue_date           date        not null,                                                -- BT-2
  service_date         date,                                                                -- BT-72
  due_date             date,                                                                -- BT-9
  currency             char(3)     not null default 'EUR',                                  -- BT-5
  cancels_invoice_id   uuid        references public.invoices(id),                          -- BT-25 (Storno)
  order_id             text,                                                                -- Auftrag in der App
  buyer_id             uuid,                                                                -- reserviert: Konto des Auftraggebers
  seller               jsonb       not null,   -- {name,address{street,house_number,postal_code,city,country},address_text,tax_number,vat_id,finanzamt,iban,kleinunternehmer}
  buyer                jsonb       not null,   -- {name,address{…},address_text,vat_id,email,reference(BT-10 Leitweg-ID),order_reference(BT-13 Aktenzeichen),cost_center}
  vat_category         text        not null check (vat_category in ('S', 'E', 'Z', 'AE', 'O')),  -- BT-151 (E = § 19 UStG)
  vat_rate             numeric(5,2) not null check (vat_rate >= 0),
  vat_exemption_reason text,                                                                -- BT-120
  net_total            numeric(12,2) not null,                                              -- BT-109
  vat_total            numeric(12,2) not null,                                              -- BT-110
  gross_total          numeric(12,2) not null,                                              -- BT-112
  payment_means_code   text,                                                                -- UNTDID 4461 (BT-81): 58 SEPA, 10 bar, 48 Karte
  payment_status       text        not null default 'offen' check (payment_status in ('offen', 'bezahlt', 'n/a')),
  paid_on              date,
  payment_method       text,
  render               jsonb,      -- exakte PDF-Eingabe zum Zeitpunkt der Ausstellung (Reproduktion, GoBD)
  app_meta             jsonb       not null default '{}'::jsonb,   -- interne App-Daten (Statistik, Provision) – nur Aussteller
  content_sha256       text        not null,
  prev_sha256          text,
  chain_sha256         text        not null,      -- Hash-Kette je Aussteller: sha256(prev_sha256 || content_sha256)
  chain_pos            int         not null,
  retain_until         date        not null,      -- 31.12. (Ausstellungsjahr + 8); Ablaufhemmung § 147 Abs. 3 S. 5 AO beachten
  einvoice_format      text,                      -- reserviert: 'xrechnung-3.0-ubl' | 'zugferd-2.3-en16931'
  created_at           timestamptz not null default now(),
  created_by           uuid        not null,
  updated_at           timestamptz,
  constraint invoices_number_uq unique (issuer_id, number),
  constraint invoices_ref_uq    unique (issuer_id, client_ref),
  constraint invoices_chain_uq  unique (issuer_id, chain_pos),
  constraint invoices_series_uq unique (issuer_id, series_year, series_no),
  constraint invoices_totals_ck check (abs(net_total + vat_total - gross_total) <= 0.01),
  constraint invoices_storno_ck check ((kind = 'credit_note') = (cancels_invoice_id is not null) or source = 'legacy_import')
);
create unique index if not exists invoices_one_storno on public.invoices (cancels_invoice_id) where cancels_invoice_id is not null;
create index if not exists invoices_issuer_idx on public.invoices (issuer_id, issue_date);

-- ---------- 3. Positionen (EN 16931 BG-25) ----------
create table if not exists public.invoice_lines (
  invoice_id   uuid          not null references public.invoices(id),
  line_no      int           not null,                       -- BT-126
  name         text          not null,                       -- BT-153
  description  text,                                         -- BT-154
  quantity     numeric(14,4) not null,                       -- BT-129
  unit_code    text          not null default 'C62',         -- BT-130 UN/ECE Rec 20: HUR, MIN, KMT, H87, C62
  unit_price   numeric(14,4) not null,                       -- BT-146 (netto)
  line_net     numeric(12,2) not null,                       -- BT-131
  vat_category text          not null,                       -- BT-151
  vat_rate     numeric(5,2)  not null,                       -- BT-152
  display      jsonb,                                        -- Menge/Preis wie im PDF gedruckt
  primary key (invoice_id, line_no)
);

-- ---------- 4. Ereignisprotokoll (nur anfügen) ----------
create table if not exists public.invoice_events (
  id         bigint generated always as identity primary key,
  invoice_id uuid        not null references public.invoices(id),
  at         timestamptz not null default now(),
  actor      uuid,
  event      text        not null,     -- issued | imported | payment | replayed
  data       jsonb       not null default '{}'::jsonb
);

-- ---------- 5. Dokumente (reserviert für PDF/XRechnung/ZUGFeRD, nur anfügen) ----------
create table if not exists public.invoice_documents (
  id           bigint generated always as identity primary key,
  invoice_id   uuid        not null references public.invoices(id),
  kind         text        not null check (kind in ('pdf', 'xrechnung', 'zugferd')),
  sha256       text        not null,
  storage_path text,
  created_at   timestamptz not null default now()
);

-- ---------- 6. Unveränderbarkeit (gilt auch für service_role und Tabelleneigentümer) ----------
create or replace function public.gobd_block() returns trigger language plpgsql as $$
begin
  raise exception 'GoBD: % auf % ist nicht erlaubt (unveränderbare Aufzeichnung).', tg_op, tg_table_name using errcode = 'P0001';
end $$;

create or replace function public.invoices_guard() returns trigger language plpgsql as $$
declare mutable constant text[] := array['payment_status', 'paid_on', 'payment_method', 'updated_at'];
begin
  if tg_op = 'DELETE' then
    raise exception 'GoBD: Rechnung % kann nicht gelöscht werden (Aufbewahrung bis %).', old.number, old.retain_until using errcode = 'P0001';
  end if;
  if (to_jsonb(new) - mutable) is distinct from (to_jsonb(old) - mutable) then
    raise exception 'GoBD: Rechnung % ist unveränderbar. Korrektur nur per Stornorechnung.', old.number using errcode = 'P0001';
  end if;
  if old.kind = 'credit_note' and new.payment_status <> 'n/a' then
    raise exception 'Stornorechnungen haben keinen Zahlungsstatus.' using errcode = 'P0001';
  end if;
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists invoices_guard on public.invoices;
create trigger invoices_guard before update or delete on public.invoices for each row execute function public.invoices_guard();
drop trigger if exists invoices_no_truncate on public.invoices;
create trigger invoices_no_truncate before truncate on public.invoices for each statement execute function public.gobd_block();

do $$ declare t text; begin
  foreach t in array array['invoice_lines', 'invoice_events', 'invoice_documents'] loop
    execute format('drop trigger if exists %1$s_block on public.%1$s', t);
    execute format('create trigger %1$s_block before update or delete on public.%1$s for each row execute function public.gobd_block()', t);
    execute format('drop trigger if exists %1$s_no_truncate on public.%1$s', t);
    execute format('create trigger %1$s_no_truncate before truncate on public.%1$s for each statement execute function public.gobd_block()', t);
  end loop;
end $$;

-- Nummernkreis: Zähler darf nur steigen; Präfix/Start nur ändern, solange im Jahr noch nichts ausgestellt ist
create or replace function public.invoice_series_guard() returns trigger language plpgsql as $$
begin
  if tg_op = 'DELETE' then raise exception 'GoBD: Nummernkreise können nicht gelöscht werden.' using errcode = 'P0001'; end if;
  if new.next_no < old.next_no then raise exception 'Nummernkreis darf nicht zurückgesetzt werden.' using errcode = 'P0001'; end if;
  if (new.prefix <> old.prefix or new.start_no <> old.start_no)
     and exists (select 1 from public.invoices i where i.issuer_id = old.issuer_id and i.series_year = old.year) then
    raise exception 'Im Jahr % wurden bereits Rechnungen ausgestellt; Präfix und Startnummer sind gesperrt.', old.year using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists invoice_series_guard on public.invoice_series;
create trigger invoice_series_guard before update or delete on public.invoice_series for each row execute function public.invoice_series_guard();

-- ---------- 7. RLS: Lesen nur eigene Daten, Schreiben nur über die Funktionen unten ----------
alter table public.invoice_series    enable row level security;
alter table public.invoices          enable row level security;
alter table public.invoice_lines     enable row level security;
alter table public.invoice_events    enable row level security;
alter table public.invoice_documents enable row level security;

drop policy if exists "issuer read" on public.invoice_series;
create policy "issuer read" on public.invoice_series for select to authenticated using (issuer_id = auth.uid());
drop policy if exists "issuer read" on public.invoices;
create policy "issuer read" on public.invoices for select to authenticated using (issuer_id = auth.uid());
drop policy if exists "issuer read" on public.invoice_lines;
create policy "issuer read" on public.invoice_lines for select to authenticated
  using (exists (select 1 from public.invoices i where i.id = invoice_id and i.issuer_id = auth.uid()));
drop policy if exists "issuer read" on public.invoice_events;
create policy "issuer read" on public.invoice_events for select to authenticated
  using (exists (select 1 from public.invoices i where i.id = invoice_id and i.issuer_id = auth.uid()));
drop policy if exists "issuer read" on public.invoice_documents;
create policy "issuer read" on public.invoice_documents for select to authenticated
  using (exists (select 1 from public.invoices i where i.id = invoice_id and i.issuer_id = auth.uid()));

revoke insert, update, delete, truncate on public.invoice_series, public.invoices, public.invoice_lines, public.invoice_events, public.invoice_documents from anon, authenticated;
revoke all on public.invoice_series, public.invoices, public.invoice_lines, public.invoice_events, public.invoice_documents from anon;
grant select on public.invoice_series, public.invoices, public.invoice_lines, public.invoice_events, public.invoice_documents to authenticated;

-- ---------- 8. Hilfsfunktionen ----------
create or replace function public.invoice_berlin_today() returns date language sql stable as $$
  select (now() at time zone 'Europe/Berlin')::date
$$;

create or replace function public.invoice_sha256(t text) returns text language sql immutable as $$
  select encode(sha256(convert_to(coalesce(t, ''), 'UTF8')), 'hex')
$$;

-- Positionen + Kette schreiben (intern, von issue_invoice und import_legacy_invoices genutzt)
create or replace function public.invoice_insert_internal(
  p_uid uuid, p jsonb, p_kind text, p_number text, p_year int, p_no int, p_issue date, p_source text, p_cancels uuid, p_render jsonb
) returns public.invoices language plpgsql security definer set search_path = public as $$
declare
  v_prev text; v_pos int; v_content text; v_hash text; v_row public.invoices%rowtype;
  v_kl boolean := coalesce((p->'seller'->>'kleinunternehmer')::boolean, false);
  v_lines jsonb := coalesce(p->'lines', '[]'::jsonb);
begin
  select chain_sha256, chain_pos into v_prev, v_pos from public.invoices where issuer_id = p_uid order by chain_pos desc limit 1;
  v_pos := coalesce(v_pos, 0) + 1;
  v_content := jsonb_build_object(
    'number', p_number, 'kind', p_kind, 'issue_date', p_issue, 'service_date', p->>'service_date',
    'seller', p->'seller', 'buyer', p->'buyer', 'net', round((p->>'net_total')::numeric, 2), 'vat', round((p->>'vat_total')::numeric, 2),
    'gross', round((p->>'gross_total')::numeric, 2), 'lines', v_lines, 'render', p_render, 'cancels', p_cancels)::text;
  v_hash := public.invoice_sha256(v_content);
  insert into public.invoices (
    issuer_id, client_ref, kind, type_code, number, series_year, series_no, source, issue_date, service_date, due_date,
    cancels_invoice_id, order_id, seller, buyer, vat_category, vat_rate, vat_exemption_reason,
    net_total, vat_total, gross_total, payment_means_code, payment_status, paid_on, payment_method,
    render, app_meta, content_sha256, prev_sha256, chain_sha256, chain_pos, retain_until, created_by
  ) values (
    p_uid, p->>'client_ref', p_kind, case when p_kind = 'credit_note' then '381' else '380' end, p_number, p_year, p_no, p_source,
    p_issue, nullif(p->>'service_date', '')::date,
    case when p_kind = 'invoice' then p_issue + 14 else null end,
    p_cancels, nullif(p->>'order_id', ''), coalesce(p->'seller', '{}'::jsonb), coalesce(p->'buyer', '{}'::jsonb),
    case when v_kl then 'E' else coalesce(nullif(p->>'vat_category', ''), 'S') end,
    case when v_kl then 0 else coalesce((p->>'vat_rate')::numeric, 19) end,
    case when v_kl then coalesce(nullif(p->>'vat_exemption_reason', ''), 'Kein Ausweis der Umsatzsteuer, da Kleinunternehmer gemäß § 19 UStG') else nullif(p->>'vat_exemption_reason', '') end,
    round((p->>'net_total')::numeric, 2), round((p->>'vat_total')::numeric, 2), round((p->>'gross_total')::numeric, 2),
    nullif(p->>'payment_means_code', ''),
    case when p_kind = 'credit_note' then 'n/a' when p->>'payment_status' = 'bezahlt' then 'bezahlt' else 'offen' end,
    case when p_kind <> 'credit_note' and p->>'payment_status' = 'bezahlt' then coalesce(nullif(p->>'paid_on', '')::date, p_issue) else null end,
    nullif(p->>'payment_method', ''),
    p_render, coalesce(p->'app_meta', '{}'::jsonb), v_hash, v_prev, public.invoice_sha256(coalesce(v_prev, '') || v_hash), v_pos,
    make_date(extract(year from p_issue)::int + 8, 12, 31), coalesce(auth.uid(), p_uid)
  ) returning * into v_row;

  insert into public.invoice_lines (invoice_id, line_no, name, description, quantity, unit_code, unit_price, line_net, vat_category, vat_rate, display)
  select v_row.id, coalesce((l->>'line_no')::int, o::int), left(coalesce(l->>'name', ''), 300), l->>'description',
         coalesce((l->>'quantity')::numeric, 1), coalesce(nullif(l->>'unit_code', ''), 'C62'),
         coalesce((l->>'unit_price')::numeric, (l->>'line_net')::numeric, 0), round(coalesce((l->>'line_net')::numeric, 0), 2),
         v_row.vat_category, v_row.vat_rate, l->'display'
  from jsonb_array_elements(v_lines) with ordinality as x(l, o);
  return v_row;
end $$;
revoke all on function public.invoice_insert_internal(uuid, jsonb, text, text, int, int, date, text, uuid, jsonb) from public, anon, authenticated;

-- ---------- 9. Rechnung ausstellen: einzige Stelle, die eine Nummer vergibt ----------
-- Lückenlos: Zähler + Rechnung entstehen in derselben Transaktion (bei Fehler wird beides zurückgerollt).
-- Idempotent: gleiche client_ref liefert die bereits ausgestellte Rechnung zurück (z. B. nach Verbindungsabbruch).
create or replace function public.issue_invoice(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  v_kind text := p->>'kind';
  v_ref text := nullif(p->>'client_ref', '');
  v_today date := public.invoice_berlin_today();
  v_year int := extract(year from public.invoice_berlin_today())::int;
  v_net numeric; v_vat numeric; v_gross numeric; v_kl boolean;
  s public.invoice_series%rowtype; v_orig public.invoices%rowtype; v_row public.invoices%rowtype;
  v_number text; v_render jsonb; v_prefix text;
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

  -- Nummernkreis des Ausstellungsjahres (Europe/Berlin); neues Jahr übernimmt das Präfix des Vorjahres
  select prefix into v_prefix from public.invoice_series where issuer_id = uid and year < v_year order by year desc limit 1;
  v_prefix := coalesce(v_prefix, nullif(p->>'prefix', ''), '');
  if v_prefix !~ '^[A-Za-z0-9-]{0,8}$' then v_prefix := ''; end if;
  insert into public.invoice_series (issuer_id, year, prefix, start_no, next_no) values (uid, v_year, v_prefix, 1, 1) on conflict do nothing;
  select * into s from public.invoice_series where issuer_id = uid and year = v_year for update;
  if s.next_no > 9999 then raise exception 'series_exhausted'; end if;
  v_number := s.prefix || v_year::text || '-' || lpad(s.next_no::text, 4, '0');
  if exists (select 1 from public.invoices where issuer_id = uid and number = v_number) then raise exception 'number_collision'; end if;
  update public.invoice_series set next_no = s.next_no + 1 where issuer_id = uid and year = v_year;

  v_render := coalesce(p->'render', '{}'::jsonb);
  v_render := jsonb_set(v_render, '{j}', coalesce(v_render->'j', '{}'::jsonb) || jsonb_build_object('nr', v_number)
              || case when v_kind = 'credit_note' then jsonb_build_object('stornoOf', v_orig.number, 'stornoDate', v_orig.issue_date) else '{}'::jsonb end);
  v_render := jsonb_set(v_render, '{date}', to_jsonb(v_today::text));

  v_row := public.invoice_insert_internal(uid, p, v_kind, v_number, v_year, s.next_no, v_today,
             case when p->>'source' = 'auto' then 'auto' else 'app' end, v_orig.id, v_render);
  insert into public.invoice_events (invoice_id, actor, event, data) values (v_row.id, uid, 'issued', jsonb_build_object('number', v_number, 'sha256', v_row.content_sha256));
  return to_jsonb(v_row) || jsonb_build_object('replayed', false);
end $$;

-- ---------- 10. Vorschau der nächsten Nummer (reserviert nichts) ----------
create or replace function public.invoice_peek_next(p_prefix text default '') returns text
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); y int := extract(year from public.invoice_berlin_today())::int; s public.invoice_series%rowtype; pf text;
begin
  if uid is null then return null; end if;
  select * into s from public.invoice_series where issuer_id = uid and year = y;
  if found then return s.prefix || y::text || '-' || lpad(s.next_no::text, 4, '0'); end if;
  select prefix into pf from public.invoice_series where issuer_id = uid and year < y order by year desc limit 1;
  pf := coalesce(pf, nullif(p_prefix, ''), '');
  if pf !~ '^[A-Za-z0-9-]{0,8}$' then pf := ''; end if;
  return pf || y::text || '-0001';
end $$;

-- ---------- 11. Präfix / Startnummer festlegen (nur solange im Jahr nichts ausgestellt ist) ----------
create or replace function public.set_invoice_series(p_year int, p_prefix text, p_start int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v public.invoice_series%rowtype;
begin
  if uid is null then raise exception 'not_authenticated'; end if;
  if p_year < extract(year from public.invoice_berlin_today())::int or p_year > extract(year from public.invoice_berlin_today())::int + 1 then raise exception 'series_year_invalid'; end if;
  if coalesce(p_prefix, '') !~ '^[A-Za-z0-9-]{0,8}$' or p_start is null or p_start < 1 or p_start > 9999 then raise exception 'series_invalid'; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || uid::text, 0));
  if exists (select 1 from public.invoices where issuer_id = uid and series_year = p_year) then raise exception 'series_locked'; end if;
  insert into public.invoice_series (issuer_id, year, prefix, start_no, next_no) values (uid, p_year, coalesce(p_prefix, ''), p_start, p_start)
  on conflict (issuer_id, year) do update set prefix = excluded.prefix, start_no = excluded.start_no, next_no = greatest(public.invoice_series.next_no, excluded.next_no)
  returning * into v;
  -- next_no kann nicht sinken (Trigger); eine kleinere Startnummer als ein bereits gesetzter Zähler wird ignoriert
  return to_jsonb(v);
end $$;

-- ---------- 12. Zahlungsstatus (einzige erlaubte Änderung, wird protokolliert) ----------
create or replace function public.set_invoice_payment(p_id uuid, p_status text, p_paid_on date default null, p_method text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v public.invoices%rowtype;
begin
  if uid is null then raise exception 'not_authenticated'; end if;
  if p_status not in ('offen', 'bezahlt') then raise exception 'invalid_status'; end if;
  update public.invoices
     set payment_status = p_status,
         paid_on = case when p_status = 'bezahlt' then coalesce(p_paid_on, public.invoice_berlin_today()) else null end,
         payment_method = coalesce(nullif(p_method, ''), payment_method)
   where id = p_id and issuer_id = uid and kind <> 'credit_note'
  returning * into v;
  if not found then raise exception 'invoice_not_found'; end if;
  insert into public.invoice_events (invoice_id, actor, event, data)
  values (v.id, uid, 'payment', jsonb_build_object('status', v.payment_status, 'paid_on', v.paid_on, 'method', v.payment_method));
  return jsonb_build_object('id', v.id, 'payment_status', v.payment_status, 'paid_on', v.paid_on, 'payment_method', v.payment_method);
end $$;

-- ---------- 13. Einmalige Übernahme der bisher nur lokal gespeicherten Rechnungen ----------
-- Nur solange der Aussteller noch keine Rechnung über issue_invoice ausgestellt hat (danach geschlossen),
-- damit die lückenlose Serverfolge nicht nachträglich verändert werden kann. Herkunft = 'legacy_import'.
create or replace function public.import_legacy_invoices(p_items jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid(); it jsonb; v_row public.invoices%rowtype; m text[]; v_year int; v_no int; v_kind text;
  v_issue date; v_orig uuid; imported int := 0; skipped jsonb := '[]'::jsonb; v_pf text;
begin
  if uid is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'not_translator'; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || uid::text, 0));
  if exists (select 1 from public.invoices where issuer_id = uid and source <> 'legacy_import') then raise exception 'legacy_import_closed'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 2000 then raise exception 'invalid_items'; end if;

  -- zuerst Rechnungen/Quittungen, danach Stornos (Bezug über die Nummer)
  for it in select x from jsonb_array_elements(p_items) x order by (x->>'kind' = 'credit_note'), x->>'issue_date', x->>'number' loop
    begin
      v_kind := coalesce(it->>'kind', 'invoice');
      if v_kind not in ('invoice', 'receipt', 'credit_note') then raise exception 'invalid_kind'; end if;
      if coalesce(it->>'number', '') = '' or coalesce(it->>'client_ref', '') = '' then raise exception 'missing_number'; end if;
      if exists (select 1 from public.invoices where issuer_id = uid and (number = it->>'number' or client_ref = it->>'client_ref')) then raise exception 'duplicate'; end if;
      if abs(round((it->>'net_total')::numeric, 2) + round((it->>'vat_total')::numeric, 2) - round((it->>'gross_total')::numeric, 2)) > 0.01 then raise exception 'totals_mismatch'; end if;
      v_issue := coalesce(nullif(it->>'issue_date', '')::date, nullif(it->>'service_date', '')::date, public.invoice_berlin_today());
      if v_issue > public.invoice_berlin_today() then raise exception 'future_date'; end if;
      m := regexp_match(it->>'number', '^(.*?)(\d{4})-(\d+)$');
      v_year := case when m is null then null else m[2]::int end;
      v_no := case when m is null then null else m[3]::int end;
      if v_year is not null and (v_year < 2000 or v_year > 2100) then v_year := null; v_no := null; end if;
      v_orig := null;
      if v_kind = 'credit_note' and coalesce(it->>'stornoOf', '') <> '' then
        select id into v_orig from public.invoices where issuer_id = uid and number = it->>'stornoOf' and kind <> 'credit_note';
        if v_orig is not null and exists (select 1 from public.invoices where cancels_invoice_id = v_orig) then v_orig := null; end if;
      end if;
      v_row := public.invoice_insert_internal(uid, it, v_kind, it->>'number', v_year, v_no, v_issue, 'legacy_import', v_orig, it->'render');
      insert into public.invoice_events (invoice_id, actor, event, data) values (v_row.id, uid, 'imported', jsonb_build_object('number', v_row.number));
      if v_year is not null then
        v_pf := coalesce(m[1], '');
        if v_pf !~ '^[A-Za-z0-9-]{0,8}$' then v_pf := ''; end if;
        insert into public.invoice_series (issuer_id, year, prefix, start_no, next_no) values (uid, v_year, v_pf, 1, v_no + 1)
        on conflict (issuer_id, year) do update set next_no = greatest(public.invoice_series.next_no, excluded.next_no);
      end if;
      imported := imported + 1;
    exception when others then
      skipped := skipped || jsonb_build_object('number', it->>'number', 'reason', sqlerrm);
    end;
  end loop;
  return jsonb_build_object('imported', imported, 'skipped', skipped);
end $$;

revoke all on function public.issue_invoice(jsonb) from public, anon;
revoke all on function public.invoice_peek_next(text) from public, anon;
revoke all on function public.set_invoice_series(int, text, int) from public, anon;
revoke all on function public.set_invoice_payment(uuid, text, date, text) from public, anon;
revoke all on function public.import_legacy_invoices(jsonb) from public, anon;
grant execute on function public.issue_invoice(jsonb) to authenticated;
grant execute on function public.invoice_peek_next(text) to authenticated;
grant execute on function public.set_invoice_series(int, text, int) to authenticated;
grant execute on function public.set_invoice_payment(uuid, text, date, text) to authenticated;
grant execute on function public.import_legacy_invoices(jsonb) to authenticated;

-- Hinweis Betriebsprüfung (§ 147 Abs. 6 AO): Export je Aussteller z. B. über
--   select * from invoices where issuer_id = '<uuid>' order by chain_pos;   (Hash-Kette prüfbar)
