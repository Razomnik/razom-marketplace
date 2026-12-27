-- =====================================================================================
-- RAZOM · Teil 139: Belege, Teilzahlungen und Zahlungskontrolle im Arbeitsbereich
--
--   services_catalog   Leistungen (Sicht auf price_list: ein Preis, eine Quelle)
--   order_accounts     Abrechnungsstand je Auftrag (Summe, bezahlt, offen, Status, Zahlungsart)
--   order_items        Positionen des Auftrags
--   order_payments     Zahlungen, auch mehrere je Auftrag; Löschen = als gelöscht markieren (GoBD)
--   documents          ausgegebene Belege, unveränderbar:
--                        RE Rechnung · QU Quittung · REQ Zahlungsbestätigung · ST Storno · MA Mahnung
--   tasks              „Prüfen: RE-…“ mit Zahlungsziel, schließt sich bei vollständiger Zahlung selbst
--   invoice_reminders  Zahlungserinnerung und Mahnungen; die Rechnung selbst bleibt unverändert
--
-- Nummern: RE läuft im vorhandenen Nummernkreis aus Teil 44 (invoice_series) und jede RE, QU und ST steht zusätzlich
-- in der GoBD-Ablage invoices. So gibt es nur EINE Rechnungsfolge, und Finanzstatistik und E-Rechnung kennen die Belege.
--   RE-2027-001 · QU-2027-001 (eigener Kreis) · ST-RE-2027-001 · REQ-RE-2027-001 · MA-RE-2027-001-1
-- Belegtexte (Snapshot) sind Deutsch; Geld ist in Euro.
--
-- Schreiben nur über die Funktionen razom_ws_* (Aussteller = angemeldeter Dolmetscher bzw. Admin im eigenen Auftrag).
-- Lesen: nur der Aussteller und der Admin. Kunden und Gäste: nichts.
-- Läuft auch ohne translator_billing_profiles (Teil 140). Kann mehrmals ausgeführt werden.
-- =====================================================================================

-- ---------- 0. Schutz: gleichnamige fremde Tabellen nicht überschreiben ----------
do $$
declare r record;
begin
  for r in select * from (values ('documents', 'snapshot_json'), ('tasks', 'document_id'), ('order_items', 'unit_price'), ('order_payments', 'paid_at'),
                                 ('order_accounts', 'remaining_sum'), ('invoice_reminders', 'fee_amount')) v(t, c) loop
    if to_regclass('public.' || r.t) is not null and not exists (
      select 1 from information_schema.columns where table_schema = 'public' and table_name = r.t and column_name = r.c) then
      raise exception 'Teil 139: Es gibt schon eine andere Tabelle „%“. Bitte nichts ändern und Claude Bescheid geben.', r.t;
    end if;
  end loop;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'orders' and column_name = 'paid_method') then
    raise exception 'Teil 139: Bitte zuerst die Dateien zu Teil 136, 137 und 138 ausführen.';
  end if;
end $$;
-- „Geld erhalten“ (Teil 138) kennt jetzt auch PayPal und mehrere Zahlungsarten
alter table public.orders drop constraint if exists orders_paid_method_ok;
alter table public.orders add constraint orders_paid_method_ok check (paid_method is null or paid_method in ('bar', 'ueberweisung', 'karte', 'paypal', 'gemischt'));

-- ---------- 1. Leistungen ----------
create or replace view public.services_catalog with (security_invoker = true) as
  select key as id, key as code, name_de, name_ru, name_uk as name_ua, price as base_price, unit, min_eur, sort as sort_order, active
    from public.price_list;
revoke all on public.services_catalog from public, anon, authenticated;
grant select on public.services_catalog to authenticated;

-- ---------- 2. Tabellen ----------
create table if not exists public.documents (
  id                  uuid primary key default gen_random_uuid(),
  owner_id            uuid not null references auth.users (id),
  order_id            text not null,
  type                text not null check (type in ('RE', 'QU', 'REQ', 'ST', 'MA')),
  number              text not null,
  issued_at           timestamptz not null default now(),
  due_date            date,
  subtotal            numeric(12, 2) not null,
  discount            numeric(12, 2) not null default 0,
  total               numeric(12, 2) not null,
  is_locked           boolean not null default true check (is_locked),     -- Entwürfe werden nicht gespeichert
  related_document_id uuid references public.documents (id),
  invoice_id          uuid references public.invoices (id),                -- GoBD-Ablage (RE, QU, ST)
  snapshot_json       jsonb not null,
  pdf_url             text,
  constraint documents_number_uq unique (owner_id, number)
);
create index if not exists documents_order on public.documents (order_id);
create unique index if not exists documents_one_storno on public.documents (related_document_id) where type = 'ST';
create unique index if not exists documents_invoice on public.documents (invoice_id) where invoice_id is not null;

create table if not exists public.order_accounts (
  order_id        text primary key,
  owner_id        uuid not null references auth.users (id),
  buyer           jsonb not null default '{}',               -- leer = Angaben aus dem Auftrag bzw. der Kundenkarte
  service_date    date,
  small_business  boolean,                                   -- § 19 UStG; null = Vorgabe aus dem Profil
  subtotal        numeric(12, 2) not null default 0,
  discount        numeric(12, 2) not null default 0 check (discount >= 0),
  total           numeric(12, 2) not null default 0,
  paid_sum        numeric(12, 2) not null default 0,
  remaining_sum   numeric(12, 2) not null default 0,
  fees_sum        numeric(12, 2) not null default 0,         -- Mahngebühren zur aktuellen Rechnung
  payment_status  text not null default 'unpaid' check (payment_status in ('unpaid', 'partial', 'paid')),
  payment_method  text,                                      -- eine Zahlungsart oder „Gemischt“
  document_id     uuid references public.documents (id),     -- gültige RE oder QU; gesetzt = Positionen gesperrt
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index if not exists order_accounts_owner on public.order_accounts (owner_id);

create table if not exists public.order_items (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references auth.users (id),
  order_id    text not null references public.order_accounts (order_id),
  service_id  text,                                          -- services_catalog.id, leer = freie Position
  title       text not null check (char_length(title) between 1 and 200),
  qty         numeric(12, 3) not null check (qty > 0 and qty <= 100000),
  unit        text not null default 'fixed' check (unit in ('hour', 'minute', 'page', 'piece', 'km', 'fixed')),
  unit_price  numeric(12, 2) not null check (unit_price >= 0 and unit_price <= 100000),
  total       numeric(12, 2) not null,
  sort_order  integer not null default 0
);
create index if not exists order_items_order on public.order_items (order_id, sort_order);

create table if not exists public.order_payments (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references auth.users (id),
  order_id    text not null references public.order_accounts (order_id),
  amount      numeric(12, 2) not null check (amount > 0),
  method      text not null check (method in ('Barzahlung', 'Kartenzahlung', 'Banküberweisung', 'PayPal')),
  paid_at     date not null,
  note        text not null default '' check (char_length(note) <= 200),
  created_at  timestamptz not null default now(),
  deleted_at  timestamptz                                    -- gelöscht = bleibt nachvollziehbar, zählt aber nicht mehr
);
create index if not exists order_payments_order on public.order_payments (order_id);

create table if not exists public.tasks (
  id            uuid primary key default gen_random_uuid(),
  owner_id      uuid not null references auth.users (id),
  order_id      text not null,
  document_id   uuid not null references public.documents (id),
  title         text not null,
  due_date      date not null,
  status        text not null default 'plan' check (status in ('plan', 'done')),
  auto_done     boolean not null default false,              -- vom System geschlossen: öffnet sich wieder, wenn eine Zahlung gelöscht wird
  completed_at  timestamptz,
  created_at    timestamptz not null default now(),
  constraint tasks_document_uq unique (document_id)
);
create index if not exists tasks_owner on public.tasks (owner_id, status, due_date);

create table if not exists public.invoice_reminders (
  id                   uuid primary key default gen_random_uuid(),
  owner_id             uuid not null references auth.users (id),
  order_id             text not null,
  document_id          uuid not null references public.documents (id),     -- die Rechnung
  reminder_document_id uuid not null references public.documents (id),     -- der Beleg MA-…
  level                text not null check (level in ('reminder', 'mahnung_1', 'mahnung_2')),
  fee_amount           numeric(12, 2) not null default 0 check (fee_amount between 0 and 50),
  new_due_date         date not null,
  created_at           timestamptz not null default now(),
  constraint invoice_reminders_free_ck check (level <> 'reminder' or fee_amount = 0),
  constraint invoice_reminders_level_uq unique (document_id, level)
);

-- eigener Zähler für Quittungen (RE: invoice_series aus Teil 44)
create table if not exists public.document_series (
  owner_id  uuid not null references auth.users (id),
  type      text not null check (type in ('QU')),
  year      integer not null check (year between 2000 and 2100),
  next_no   integer not null default 1 check (next_no between 1 and 99999),
  primary key (owner_id, type, year)
);

-- ---------- 3. Rechte: lesen Aussteller und Admin, schreiben nur über Funktionen ----------
alter table public.documents         enable row level security;
alter table public.order_accounts    enable row level security;
alter table public.order_items       enable row level security;
alter table public.order_payments    enable row level security;
alter table public.tasks             enable row level security;
alter table public.invoice_reminders enable row level security;
alter table public.document_series   enable row level security;
do $$
declare x text;
begin
  foreach x in array array['documents', 'order_accounts', 'order_items', 'order_payments', 'tasks', 'invoice_reminders', 'document_series'] loop
    execute format('drop policy if exists %I on public.%I', x || '_t139_read', x);
    execute format('create policy %I on public.%I for select to authenticated using (owner_id = auth.uid() or public.razom_is_admin())', x || '_t139_read', x);
    execute format('revoke all on public.%I from public, anon, authenticated', x);
    execute format('grant select on public.%I to authenticated', x);
  end loop;
end $$;

-- ---------- 4. Unveränderbarkeit ----------
create or replace function public.documents_t139_guard() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and old.pdf_url is null and (to_jsonb(new) - 'pdf_url') = (to_jsonb(old) - 'pdf_url') then return new; end if;   -- PDF-Ablage einmalig
  raise exception 'GoBD: Beleg % ist unveränderbar. Korrektur nur per Storno.', old.number using errcode = 'P0001';
end $$;
revoke all on function public.documents_t139_guard() from public, anon, authenticated;
drop trigger if exists documents_t139_guard on public.documents;
create trigger documents_t139_guard before update or delete on public.documents for each row execute function public.documents_t139_guard();
drop trigger if exists documents_t139_no_truncate on public.documents;
create trigger documents_t139_no_truncate before truncate on public.documents for each statement execute function public.gobd_block();
drop trigger if exists invoice_reminders_t139_block on public.invoice_reminders;
create trigger invoice_reminders_t139_block before update or delete on public.invoice_reminders for each row execute function public.gobd_block();

-- Zahlungen: nur das Löschkennzeichen darf gesetzt werden
create or replace function public.order_payments_t139_guard() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and old.deleted_at is null and (to_jsonb(new) - 'deleted_at') = (to_jsonb(old) - 'deleted_at') then return new; end if;
  raise exception 'GoBD: Zahlungen werden nicht geändert, nur als gelöscht markiert.' using errcode = 'P0001';
end $$;
revoke all on function public.order_payments_t139_guard() from public, anon, authenticated;
drop trigger if exists order_payments_t139_guard on public.order_payments;
create trigger order_payments_t139_guard before update or delete on public.order_payments for each row execute function public.order_payments_t139_guard();

-- Positionen sind gesperrt, solange eine Rechnung oder Quittung gilt
create or replace function public.order_items_t139_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare oid text := case when tg_op = 'DELETE' then old.order_id else new.order_id end;
begin
  if exists (select 1 from public.order_accounts a where a.order_id = oid and a.document_id is not null) then
    raise exception 'RAZOM_WS:locked' using errcode = 'P0001';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function public.order_items_t139_guard() from public, anon, authenticated;
drop trigger if exists order_items_t139_guard on public.order_items;
create trigger order_items_t139_guard before insert or update or delete on public.order_items for each row execute function public.order_items_t139_guard();

-- Startnummer korrigierbar, solange im Jahr noch keine Rechnung ausgestellt ist (sonst wie Teil 44)
create or replace function public.invoice_series_guard() returns trigger language plpgsql as $$
declare used boolean;
begin
  if tg_op = 'DELETE' then raise exception 'GoBD: Nummernkreise können nicht gelöscht werden.' using errcode = 'P0001'; end if;
  used := exists (select 1 from public.invoices i where i.issuer_id = old.issuer_id and i.series_year = old.year);
  if new.next_no < old.next_no and used then raise exception 'Nummernkreis darf nicht zurückgesetzt werden.' using errcode = 'P0001'; end if;
  if (new.prefix <> old.prefix or new.start_no <> old.start_no) and used then
    raise exception 'Im Jahr % wurden bereits Rechnungen ausgestellt; Präfix und Startnummer sind gesperrt.', old.year using errcode = 'P0001';
  end if;
  return new;
end $$;

-- Verbindung zur Ablage aus Teil 44: Zahlungsziel übernehmen, keine zweite Rechnung und kein Storno am Auftrag vorbei
create or replace function public.invoices_zz139_link() returns trigger
  language plpgsql security definer set search_path = public as $$
declare mine boolean := coalesce(current_setting('razom.ws', true), '') = '1';
begin
  if tg_op = 'INSERT' then
    if mine then new.due_date := public.razom_date(new.app_meta ->> 'due_date'); return new; end if;
    if new.cancels_invoice_id is not null and exists (select 1 from public.documents d where d.invoice_id = new.cancels_invoice_id) then
      raise exception 'Dieser Beleg gehört zu einem Auftrag. Bitte dort „Storno erstellen“ antippen.' using errcode = 'P0001';
    end if;
    if new.kind <> 'credit_note' and new.order_id is not null
       and exists (select 1 from public.order_accounts a where a.order_id = new.order_id and a.owner_id = new.issuer_id and a.document_id is not null) then
      raise exception 'Zu diesem Auftrag gibt es schon eine Rechnung oder Quittung.' using errcode = 'P0001';
    end if;
  elsif not mine and (new.payment_status is distinct from old.payment_status or new.paid_on is distinct from old.paid_on)
        and exists (select 1 from public.documents d where d.invoice_id = old.id) then
    raise exception 'Zahlungen zu diesem Beleg werden im Auftrag eingetragen.' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke all on function public.invoices_zz139_link() from public, anon, authenticated;
drop trigger if exists invoices_zz139_link on public.invoices;
create trigger invoices_zz139_link before insert or update on public.invoices for each row execute function public.invoices_zz139_link();

-- Zahlungsvermerk aus Teil 114: Kunden ändern ihn weiterhin nicht, Server-Funktionen dürfen
create or replace function public.orders_zz114_pay_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.razom_is_admin() and coalesce(current_setting('razom.ws', true), '') <> '1' then
    if tg_op = 'INSERT' then new.pay_mark := null; else new.pay_mark := old.pay_mark; end if;
  end if;
  return new;
end $$;
revoke all on function public.orders_zz114_pay_guard() from public, anon, authenticated;

-- DSGVO-Löschung leert den Namen im Auftrag: dann auch die noch nicht abgerechneten Empfängerdaten
create or replace function public.orders_zz139_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if coalesce(old.client_name, '') <> '' and coalesce(new.client_name, '') = '' then
    update public.order_accounts set buyer = '{}' where order_id = new.id::text and document_id is null;
  end if;
  return null;
end $$;
revoke all on function public.orders_zz139_erase() from public, anon, authenticated;
drop trigger if exists orders_zz139_erase on public.orders;
create trigger orders_zz139_erase after update of client_name on public.orders for each row execute function public.orders_zz139_erase();

-- ---------- 5. Hilfsfunktionen (nicht über die API aufrufbar) ----------
create or replace function public.razom_ws_txt(p text, n integer) returns text
  language sql immutable as $$ select left(btrim(regexp_replace(coalesce(p, ''), '[<>]', '', 'g')), n) $$;

-- „Straße 1, 71638 Ort“ → Teile für die E-Rechnung
create or replace function public.razom_ws_addr(p text) returns jsonb
  language plpgsql immutable as $$
declare s text := regexp_replace(coalesce(p, ''), '\s*[\r\n]+\s*', ', ', 'g'); m text[]; h text[];
begin
  m := regexp_match(s, '^(.*?),?\s*(\d{5})\s+([^,]+)');
  if m is null then return jsonb_build_object('street', s, 'house_number', '', 'postal_code', '', 'city', '', 'country', 'DE'); end if;
  h := regexp_match(btrim(m[1], ', '), '^(.*\D)\s*(\d+\s*[a-zA-Z]?)$');
  return jsonb_build_object('street', btrim(coalesce(h[1], m[1]), ', '), 'house_number', coalesce(h[2], ''), 'postal_code', m[2], 'city', btrim(m[3]), 'country', 'DE');
end $$;

-- Wer stellt für diesen Auftrag Belege aus? Der übernehmende Dolmetscher; beim Admin auch freie Aufträge und die des Standard-Dolmetschers.
create or replace function public.razom_ws_may(o jsonb) returns boolean
  language sql stable security definer set search_path = public as $$
  select case
    when auth.uid() is null or o is null then false
    when o ->> 'translator_id' = auth.uid()::text then exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('translator', 'admin') and not coalesce(p.suspended, false))
    when public.razom_is_admin() then coalesce(o ->> 'translator_id', '') = ''
      or o ->> 'translator_id' = (select nullif(to_jsonb(s) ->> 'default_translator_id', '') from public.platform_settings s order by s.id::text limit 1)
    else false end;
$$;

-- Konto des Auftrags sperren und bei Bedarf anlegen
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
    update public.order_accounts set owner_id = auth.uid(), buyer = '{}', service_date = null, small_business = null, subtotal = 0, discount = 0, total = 0, remaining_sum = 0
     where order_id = p_order returning * into a;
    return a;
  end if;
  insert into public.order_accounts (order_id, owner_id) values (p_order, auth.uid()) returning * into a;
  return a;
end $$;

-- Verkäufer: Reiter „Zahlungsdaten“ (Teil 140), Lücken aus den Angaben der App
create or replace function public.razom_ws_seller(p_uid uuid, p_fb jsonb default '{}') returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare b jsonb; pr jsonb; r jsonb := '{}'; k text; v text; tax text; vat text;
begin
  if to_regclass('public.translator_billing_profiles') is not null then
    execute 'select to_jsonb(x) from public.translator_billing_profiles x where x.user_id = $1' into b using p_uid;
  end if;
  select to_jsonb(x) into pr from public.profiles x where x.id = p_uid;
  b := coalesce(b, '{}'); pr := coalesce(pr, '{}'); p_fb := case when jsonb_typeof(p_fb) = 'object' then p_fb else '{}' end;
  foreach k in array array['business_name', 'address', 'phone', 'email', 'iban', 'bic', 'bank_name', 'paypal_email', 'tax_number', 'vat_id'] loop
    v := public.razom_ws_txt(coalesce(nullif(b ->> k, ''), p_fb ->> k), 300);
    r := r || jsonb_build_object(k, v);
  end loop;
  if r ->> 'business_name' = '' then r := r || jsonb_build_object('business_name', public.razom_ws_txt(coalesce(nullif(pr ->> 'company_name', ''), pr ->> 'full_name'), 200)); end if;
  if r ->> 'address' = '' then r := r || jsonb_build_object('address', public.razom_ws_txt(pr ->> 'address', 300)); end if;
  tax := r ->> 'tax_number'; vat := r ->> 'vat_id';
  if tax = '' and vat = '' then tax := public.razom_ws_txt(pr ->> 'tax_number', 40); end if;
  if vat = '' and regexp_replace(tax, '\s', '', 'g') ~* '^DE\d{9}$' then vat := upper(regexp_replace(tax, '\s', '', 'g')); tax := ''; end if;
  return r || jsonb_build_object('tax_number', tax, 'vat_id', vat, 'iban', upper(regexp_replace(r ->> 'iban', '\s', '', 'g')),
    -- ohne Angabe § 19: zu Unrecht ausgewiesene Umsatzsteuer wird geschuldet (§ 14c UStG)
    'small_business', coalesce((b ->> 'is_small_business_19_ustg')::boolean, case when pr ->> 'role' = 'translator' then (pr ->> 'is_kleinunternehmer')::boolean end, true),
    'invoice_prefix', coalesce(case when b ->> 'invoice_prefix' ~ '^[A-Za-z0-9-]{1,8}$' then b ->> 'invoice_prefix' end, 'RE-'),
    'payment_due_days', least(greatest(coalesce((b ->> 'payment_due_days')::integer, 14), 0), 90));
end $$;

-- Empfänger: im Auftrag eingetragen, sonst Kundenkarte (Rechnungsanschrift vor Wohnanschrift; nur für den Admin) bzw. Name im Auftrag
create or replace function public.razom_ws_buyer(p_order text, p_buyer jsonb) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare o jsonb; c public.clients; nm text := ''; ad text := ''; em text := ''; ph text;
begin
  if coalesce(p_buyer ->> 'name', '') <> '' then return p_buyer; end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  nm := coalesce(o ->> 'client_name', '');
  if public.razom_is_admin() then
    ph := public.razom_phone_norm(coalesce(o ->> 'contact_phone', ''));
    select * into c from public.clients x where x.erased_at is null and ((o ->> 'client_id' is not null and x.profile_id::text = o ->> 'client_id') or (coalesce(ph, '') <> '' and x.phone_norm = ph))
     order by (x.profile_id::text = o ->> 'client_id') desc nulls last limit 1;
    if c.id is not null then
      nm := c.full_name; em := coalesce(c.email, '');
      ad := case when public.razom_t119_addr_ok(c.billing_street, c.billing_house_number, c.billing_zip, c.billing_city)
                 then c.billing_street || ' ' || c.billing_house_number || ', ' || c.billing_zip || ' ' || c.billing_city
                 when public.razom_t119_addr_ok(c.street, c.house_number, c.postal_code, c.city)
                 then c.street || ' ' || c.house_number || ', ' || c.postal_code || ' ' || c.city else '' end;
    end if;
  end if;
  return jsonb_build_object('name', public.razom_ws_txt(nm, 160), 'address', public.razom_ws_txt(ad, 300), 'email', case when em ~* '\.invalid$' then '' else public.razom_ws_txt(em, 160) end);
end $$;

create or replace function public.razom_ws_payments(p_order text) returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', y.id, 'date', y.paid_at, 'amount', y.amount, 'method', y.method, 'note', y.note) order by y.paid_at, y.created_at), '[]'::jsonb)
    from public.order_payments y where y.order_id = p_order and y.deleted_at is null;
$$;

-- Summen, Status, Aufgabe, Ablage und Zahlungsvermerk neu berechnen
create or replace function public.razom_ws_recalc(p_order text, p_mark boolean default false) returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; d public.documents; sub numeric; paid numeric; last_paid date; m text; n integer; fees numeric; tot numeric; st text;
begin
  select * into a from public.order_accounts where order_id = p_order for update;
  select coalesce(sum(total), 0) into sub from public.order_items where order_id = p_order;
  select coalesce(sum(amount), 0), max(paid_at), count(distinct method), min(method) into paid, last_paid, n, m
    from public.order_payments where order_id = p_order and deleted_at is null;
  select coalesce(sum(fee_amount), 0) into fees from public.invoice_reminders where document_id = a.document_id;
  tot := greatest(sub - a.discount, 0);
  st := case when paid <= 0 then 'unpaid' when tot > 0 and paid >= tot then 'paid' else 'partial' end;
  update public.order_accounts set subtotal = sub, total = tot, paid_sum = paid, remaining_sum = tot - paid, fees_sum = fees, payment_status = st,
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
             payment_method = case when n = 0 then null when n > 1 then 'gemischt' when m = 'Barzahlung' then 'bar' when m = 'Kartenzahlung' then 'karte' when m = 'PayPal' then 'paypal' else 'ueberweisung' end
       where id = d.invoice_id;
      perform set_config('razom.ws', '', true);
    end if;
  end if;
  if p_mark then   -- „Bezahlt“ / „Nicht bezahlt“ in der Kunden-App (Teil 114)
    perform set_config('razom.ws', '1', true); perform set_config('razom.trusted', '1', true);
    -- dazu „Geld erhalten“ aus Teil 138, damit beide Anzeigen dasselbe sagen
    update public.orders set pay_mark = case when st = 'paid' then 'bezahlt' else 'offen' end,
           paid_confirmed_at = case when st = 'paid' then coalesce(paid_confirmed_at, now()) end,
           paid_method = case when st <> 'paid' then null when n > 1 then 'gemischt' when m = 'Barzahlung' then 'bar' when m = 'Kartenzahlung' then 'karte' when m = 'PayPal' then 'paypal' else 'ueberweisung' end
     where id::text = p_order;
    perform set_config('razom.ws', '', true); perform set_config('razom.trusted', '', true);
  end if;
end $$;

-- Nettozeilen für die Ablage (EN 16931); der Rundungsrest geht in die letzte Zeile
create or replace function public.razom_ws_lines(p_items jsonb, p_discount numeric, p_kl boolean, p_sign integer) returns jsonb
  language plpgsql immutable set search_path = public as $$
declare l jsonb; res jsonb := '[]'; f numeric := case when p_kl then 1 else 1.19 end; net numeric; s numeric := 0; g numeric := 0; i integer := 0; n integer; amt numeric; q numeric;
begin
  if p_discount > 0 then p_items := p_items || jsonb_build_array(jsonb_build_object('title', 'Rabatt', 'qty', -1, 'unit', 'fixed', 'unit_price', p_discount, 'total', -p_discount)); end if;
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

-- Beleg in die GoBD-Ablage schreiben (gleiche Funktion und Kette wie Teil 44)
create or replace function public.razom_ws_file(p_uid uuid, p_order text, p_type text, p_number text, p_year integer, p_no integer, p_snap jsonb, p_due date, p_cancels uuid) returns uuid
  language plpgsql security definer set search_path = public as $$
declare s jsonb := p_snap -> 'seller'; b jsonb := p_snap -> 'buyer'; kl boolean := (p_snap ->> 'small_business')::boolean; sg integer := case when p_type = 'ST' then -1 else 1 end;
        tot numeric := (p_snap ->> 'total')::numeric; net numeric := (p_snap ->> 'net')::numeric; r public.invoices; k text; rows jsonb; j jsonb; ref text;
begin
  k := case p_type when 'RE' then 'invoice' when 'QU' then 'receipt' else 'credit_note' end;
  select coalesce(jsonb_agg(jsonb_build_object('name', x ->> 'title', 'sub', '', 'qty', replace(trim_scale((x ->> 'qty')::numeric)::text, '.', ','), 'price', x ->> 'unit_price', 'amount', abs((x ->> 'total')::numeric))), '[]') into rows
    from jsonb_array_elements(p_snap -> 'items') x;
  ref := p_snap -> 'related' ->> 'number';
  j := jsonb_build_object('nr', p_number, 'doc', case p_type when 'QU' then 'quittung' when 'ST' then 'storno' else 'rechnung' end, 'datum', p_snap ->> 'service_date',
    'desc', p_snap -> 'items' -> 0 ->> 'title', 'kunde', b ->> 'name', 'kaddr', b ->> 'address')
    || case when p_type = 'ST' then jsonb_build_object('stornoOf', ref, 'stornoDate', p_snap -> 'related' ->> 'date') else '{}' end;
  perform set_config('razom.ws', '1', true);
  r := public.invoice_insert_internal(p_uid, jsonb_build_object(
    'client_ref', 'ws:' || p_number, 'order_id', p_order, 'service_date', p_snap ->> 'service_date',
    'seller', jsonb_build_object('name', s ->> 'business_name', 'address_text', s ->> 'address', 'address', public.razom_ws_addr(s ->> 'address'), 'tax_number', s ->> 'tax_number', 'vat_id', s ->> 'vat_id',
                                 'finanzamt', '', 'iban', s ->> 'iban', 'email', s ->> 'email', 'phone', s ->> 'phone', 'kleinunternehmer', kl),
    'buyer', jsonb_build_object('name', b ->> 'name', 'address_text', b ->> 'address', 'address', public.razom_ws_addr(b ->> 'address'), 'email', b ->> 'email'),
    'net_total', sg * net, 'vat_total', sg * (tot - net), 'gross_total', sg * tot, 'payment_status', 'offen',
    'app_meta', jsonb_build_object('ws', 1, 'kunde', b ->> 'name', 'summe', sg * tot, 'due_date', p_due) || case when p_type = 'ST' then jsonb_build_object('stornoOf', ref) else '{}' end,
    'lines', public.razom_ws_lines(p_snap -> 'items', (p_snap ->> 'discount')::numeric, kl, sg)),
    k, p_number, p_year, p_no, public.invoice_berlin_today(), 'app', p_cancels,
    jsonb_build_object('p', jsonb_build_object('name', s ->> 'business_name', 'addr', s ->> 'address', 'tax', coalesce(nullif(s ->> 'vat_id', ''), s ->> 'tax_number'), 'finanzamt', '', 'iban', s ->> 'iban', 'kleinu', kl),
      'j', j, 'c', jsonb_build_object('rows', rows || case when (p_snap ->> 'discount')::numeric > 0 then jsonb_build_array(jsonb_build_object('name', 'Rabatt', 'sub', '', 'qty', '', 'price', '', 'amount', -(p_snap ->> 'discount')::numeric)) else '[]' end,
      'net', net, 'vat', tot - net, 'total', tot), 'date', public.invoice_berlin_today()));
  insert into public.invoice_events (invoice_id, actor, event, data) values (r.id, p_uid, 'issued', jsonb_build_object('number', p_number, 'sha256', r.content_sha256, 'via', 'order'));
  perform set_config('razom.ws', '', true);
  return r.id;
end $$;

-- Nächste Nummer vergeben (Aufrufer hält die Sperre je Aussteller, dieselbe wie issue_invoice)
create or replace function public.razom_ws_number(p_uid uuid, p_type text, p_prefix text) returns table (nr text, y integer, n integer)
  language plpgsql security definer set search_path = public as $$
declare s public.invoice_series; pf text;
begin
  y := extract(year from public.invoice_berlin_today())::integer;
  if p_type = 'QU' then
    insert into public.document_series (owner_id, type, year) values (p_uid, 'QU', y) on conflict do nothing;
    update public.document_series set next_no = next_no + 1 where owner_id = p_uid and type = 'QU' and year = y returning next_no - 1 into n;
    nr := 'QU-' || y || '-' || lpad(n::text, greatest(3, length(n::text)), '0');
    return next; return;
  end if;
  insert into public.invoice_series (issuer_id, year, prefix, start_no, next_no) values (p_uid, y, p_prefix, 1, 1) on conflict do nothing;
  select * into s from public.invoice_series where issuer_id = p_uid and year = y for update;
  if s.prefix = '' and not exists (select 1 from public.invoices i where i.issuer_id = p_uid and i.series_year = y) then
    update public.invoice_series set prefix = p_prefix where issuer_id = p_uid and year = y; s.prefix := p_prefix;
  end if;
  update public.invoice_series set next_no = s.next_no + 1 where issuer_id = p_uid and year = y;
  n := s.next_no; nr := s.prefix || y || '-' || lpad(n::text, greatest(3, length(n::text)), '0');
  if exists (select 1 from public.invoices i where i.issuer_id = p_uid and i.number = nr) then raise exception 'RAZOM_WS:number_taken'; end if;
  return next;
end $$;

-- ---------- 6. Funktionen für die App ----------
-- Alles zu einem Auftrag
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
    'payments', public.razom_ws_payments(p_order),
    'documents', coalesce((select jsonb_agg(to_jsonb(d) - 'owner_id' order by d.issued_at desc) from public.documents d where d.order_id = p_order), '[]'::jsonb),
    'task', (select to_jsonb(k) from public.tasks k where k.document_id = a.document_id));
end $$;

-- Positionen, Rabatt, Empfänger, Leistungsdatum, § 19 speichern (nur übergebene Felder)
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
  if p ? 'service_date' then
    sd := public.razom_date(p ->> 'service_date'); if sd is null then raise exception 'RAZOM_WS:service_date'; end if;
  end if;
  update public.order_accounts set discount = disc, service_date = coalesce(sd, service_date),
         small_business = case when p ? 'small_business' then (p ->> 'small_business')::boolean else small_business end,
         buyer = case when jsonb_typeof(p -> 'buyer') = 'object' then jsonb_build_object('name', public.razom_ws_txt(p -> 'buyer' ->> 'name', 160), 'address', public.razom_ws_txt(p -> 'buyer' ->> 'address', 300), 'email', public.razom_ws_txt(p -> 'buyer' ->> 'email', 160)) else buyer end
   where order_id = p_order;
  perform public.razom_ws_recalc(p_order);
end $$;

create or replace function public.razom_ws_pay_add(p_order text, p_amount numeric, p_method text, p_date date, p_note text default '') returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; amt numeric := round(coalesce(p_amount, 0), 2);
begin
  a := public.razom_ws_acc(p_order);
  if amt <= 0 or amt > 100000 then raise exception 'RAZOM_WS:amount'; end if;
  if p_method is null or p_method not in ('Barzahlung', 'Kartenzahlung', 'Banküberweisung', 'PayPal') then raise exception 'RAZOM_WS:method'; end if;
  if p_date is null or p_date > public.invoice_berlin_today() or p_date < public.invoice_berlin_today() - 1100 then raise exception 'RAZOM_WS:date'; end if;
  if a.total > 0 and a.paid_sum + amt > a.total + a.fees_sum then raise exception 'RAZOM_WS:overpaid'; end if;
  insert into public.order_payments (owner_id, order_id, amount, method, paid_at, note) values (auth.uid(), p_order, amt, p_method, p_date, public.razom_ws_txt(p_note, 200));
  perform public.razom_ws_recalc(p_order, true);
end $$;

create or replace function public.razom_ws_pay_del(p_payment uuid) returns void
  language plpgsql security definer set search_path = public as $$
declare y public.order_payments; a public.order_accounts;
begin
  select * into y from public.order_payments where id = p_payment;
  if not found then raise exception 'RAZOM_WS:not_found'; end if;
  a := public.razom_ws_acc(y.order_id);
  if exists (select 1 from public.documents d where d.id = a.document_id and d.type = 'QU') then raise exception 'RAZOM_WS:receipt_issued'; end if;
  update public.order_payments set deleted_at = now() where id = p_payment and deleted_at is null;
  perform public.razom_ws_recalc(y.order_id, true);
end $$;

-- Rechnung (RE, „Beim Kunden“) oder Quittung (QU, nur voll bezahlt) ausstellen und Positionen sperren
create or replace function public.razom_ws_issue(p_order text, p_type text, p_seller jsonb default '{}', p_due date default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; s jsonb; b jsonb; kl boolean; sd date; due date; today date := public.invoice_berlin_today(); net numeric; snap jsonb; num record; inv uuid; d public.documents; o jsonb;
begin
  if p_type is null or p_type not in ('RE', 'QU') then raise exception 'RAZOM_WS:type'; end if;
  a := public.razom_ws_acc(p_order);
  if a.document_id is not null then raise exception 'RAZOM_WS:locked'; end if;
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
    'subtotal', a.subtotal, 'discount', a.discount, 'total', a.total, 'net', net, 'vat', a.total - net, 'payments', public.razom_ws_payments(p_order), 'paid', a.paid_sum);
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || auth.uid()::text, 0));
  select * into num from public.razom_ws_number(auth.uid(), p_type, s ->> 'invoice_prefix');
  snap := snap || jsonb_build_object('number', num.nr);
  inv := public.razom_ws_file(auth.uid(), p_order, p_type, num.nr, case when p_type = 'RE' then num.y end, case when p_type = 'RE' then num.n end, snap, due, null);
  insert into public.documents (owner_id, order_id, type, number, due_date, subtotal, discount, total, invoice_id, snapshot_json)
  values (auth.uid(), p_order, p_type, num.nr, due, a.subtotal, a.discount, a.total, inv, snap) returning * into d;
  update public.order_accounts set document_id = d.id, service_date = sd, small_business = kl, buyer = b where order_id = p_order;
  if p_type = 'RE' then insert into public.tasks (owner_id, order_id, document_id, title, due_date) values (auth.uid(), p_order, d.id, 'Prüfen: ' || num.nr, due); end if;
  perform public.razom_ws_recalc(p_order, a.paid_sum > 0);
  return to_jsonb(d) - 'owner_id';
end $$;

-- Storno: hebt RE oder QU auf und gibt die Positionen wieder frei
create or replace function public.razom_ws_storno(p_document uuid, p_reason text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d public.documents; a public.order_accounts; snap jsonb; inv uuid; x public.documents; today date := public.invoice_berlin_today();
begin
  select * into d from public.documents where id = p_document and owner_id = auth.uid();
  if not found or d.type not in ('RE', 'QU') then raise exception 'RAZOM_WS:not_found'; end if;
  a := public.razom_ws_acc(d.order_id);
  if a.document_id is distinct from d.id then raise exception 'RAZOM_WS:cancelled'; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || auth.uid()::text, 0));
  snap := (d.snapshot_json - 'due_date' - 'payments' - 'paid') || jsonb_build_object('type', 'ST', 'number', 'ST-' || d.number, 'date', today, 'reason', public.razom_ws_txt(p_reason, 300),
    'related', jsonb_build_object('type', d.type, 'number', d.number, 'date', d.snapshot_json ->> 'date'));
  inv := public.razom_ws_file(auth.uid(), d.order_id, 'ST', 'ST-' || d.number, null, null, snap, null, d.invoice_id);
  insert into public.documents (owner_id, order_id, type, number, subtotal, discount, total, related_document_id, invoice_id, snapshot_json)
  values (auth.uid(), d.order_id, 'ST', 'ST-' || d.number, -d.subtotal, -d.discount, -d.total, d.id, inv, snap) returning * into x;
  update public.tasks set status = 'done', auto_done = false, completed_at = now() where document_id = d.id and status = 'plan';
  update public.order_accounts set document_id = null where order_id = d.order_id;
  perform public.razom_ws_recalc(d.order_id);
  return to_jsonb(x) - 'owner_id';
end $$;

-- Zahlungsbestätigung zur Rechnung mit jeder einzelnen Zahlung; unveränderte Zahlungen = derselbe Beleg
create or replace function public.razom_ws_confirm(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; d public.documents; x public.documents; pay jsonb; n integer; nr text; snap jsonb;
begin
  a := public.razom_ws_acc(p_order);
  select * into d from public.documents where id = a.document_id;
  if not found or d.type <> 'RE' then raise exception 'RAZOM_WS:no_invoice'; end if;
  if a.paid_sum <= 0 then raise exception 'RAZOM_WS:not_paid'; end if;
  pay := public.razom_ws_payments(p_order);
  select * into x from public.documents where related_document_id = d.id and type = 'REQ' order by issued_at desc, number desc limit 1;
  if found and x.snapshot_json -> 'payments' = pay then return to_jsonb(x) - 'owner_id'; end if;
  select count(*) into n from public.documents where related_document_id = d.id and type = 'REQ';
  nr := 'REQ-' || d.number || case when n > 0 then '-' || (n + 1) else '' end;
  snap := (d.snapshot_json - 'due_date') || jsonb_build_object('type', 'REQ', 'number', nr, 'date', public.invoice_berlin_today(), 'payments', pay, 'paid', a.paid_sum, 'remaining', greatest(a.remaining_sum, 0),
    'fees', least(a.fees_sum, greatest(-a.remaining_sum, 0)), 'method', a.payment_method, 'related', jsonb_build_object('type', 'RE', 'number', d.number, 'date', d.snapshot_json ->> 'date'));
  insert into public.documents (owner_id, order_id, type, number, subtotal, discount, total, related_document_id, snapshot_json)
  values (auth.uid(), p_order, 'REQ', nr, d.subtotal, d.discount, d.total, d.id, snap) returning * into x;
  return to_jsonb(x) - 'owner_id';
end $$;

-- Zahlungserinnerung (immer kostenlos) und Mahnungen; die Rechnung bleibt unverändert
create or replace function public.razom_ws_remind(p_document uuid, p_level text, p_fee numeric, p_due date) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d public.documents; a public.order_accounts; k public.tasks; x public.documents; today date := public.invoice_berlin_today(); lv text[] := array['reminder', 'mahnung_1', 'mahnung_2'];
        fee numeric := round(coalesce(p_fee, 0), 2); prev numeric; open_sum numeric; n integer; snap jsonb; nr text;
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
  select count(*) + 1, coalesce(sum(fee_amount), 0) into n, prev from public.invoice_reminders where document_id = d.id;
  open_sum := a.remaining_sum; nr := 'MA-' || d.number || '-' || n;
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

create or replace function public.razom_ws_task(p_task uuid, p_status text) returns void
  language plpgsql security definer set search_path = public as $$
begin
  if p_status is null or p_status not in ('plan', 'done') then raise exception 'RAZOM_WS:type'; end if;
  if p_status = 'plan' and not exists (select 1 from public.tasks k join public.order_accounts a on a.document_id = k.document_id where k.id = p_task and a.remaining_sum > 0) then raise exception 'RAZOM_WS:closed'; end if;
  update public.tasks set status = p_status, auto_done = false, completed_at = case when p_status = 'done' then now() end where id = p_task and owner_id = auth.uid();
  if not found then raise exception 'RAZOM_WS:not_found'; end if;
end $$;

-- Aufgabenliste und Zahlungsstand aller eigenen Aufträge
create or replace function public.razom_ws_overview() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('today', public.invoice_berlin_today(),
    'tasks', coalesce((select jsonb_agg(to_jsonb(t) - 'owner_id' order by t.status desc, t.due_date) from (
      select k.*, d.number, d.total, d.due_date as first_due, d.snapshot_json -> 'buyer' ->> 'name' as client, a.document_id is distinct from d.id as cancelled,
             case when a.document_id = d.id then greatest(a.remaining_sum, 0) else 0 end as remaining, case when a.document_id = d.id then a.fees_sum else 0 end as fees,
             (select r.level from public.invoice_reminders r where r.document_id = d.id order by r.created_at desc limit 1) as level
        from public.tasks k join public.documents d on d.id = k.document_id join public.order_accounts a on a.order_id = k.order_id
       where k.owner_id = auth.uid() order by k.status desc, case when k.status = 'plan' then k.due_date end, k.completed_at desc limit 500) t), '[]'::jsonb),
    'accounts', coalesce((select jsonb_object_agg(a.order_id, jsonb_build_object('st', a.payment_status, 'total', a.total, 'rest', a.remaining_sum, 'method', a.payment_method, 'nr', d.number))
        from public.order_accounts a left join public.documents d on d.id = a.document_id where a.owner_id = auth.uid() and (a.total > 0 or a.paid_sum > 0)), '{}'::jsonb))
   where auth.uid() is not null;
$$;

-- Nächste Nummern ansehen und – nur vor dem ersten Beleg des Jahres – festlegen (Anschluss an AppSheet)
create or replace function public.razom_ws_series(p_type text default null, p_year integer default null, p_next integer default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); cy integer := extract(year from public.invoice_berlin_today())::integer; pf text;
begin
  if uid is null then raise exception 'RAZOM_WS:auth'; end if;
  if not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  pf := public.razom_ws_seller(uid) ->> 'invoice_prefix';
  if p_type is not null then
    if p_type not in ('RE', 'QU') or p_year is null or p_year not in (cy, cy + 1) or p_next is null or p_next not between 1 and 9999 then raise exception 'RAZOM_WS:number'; end if;
    perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || uid::text, 0));
    if p_type = 'RE' then
      if exists (select 1 from public.invoices where issuer_id = uid and series_year = p_year) then raise exception 'RAZOM_WS:series_locked'; end if;
      insert into public.invoice_series (issuer_id, year, prefix, start_no, next_no) values (uid, p_year, pf, p_next, p_next)
      on conflict (issuer_id, year) do update set prefix = excluded.prefix, start_no = excluded.start_no, next_no = excluded.next_no;
    else
      if exists (select 1 from public.documents where owner_id = uid and type = 'QU' and number like 'QU-' || p_year || '-%') then raise exception 'RAZOM_WS:series_locked'; end if;
      insert into public.document_series (owner_id, type, year, next_no) values (uid, 'QU', p_year, p_next) on conflict (owner_id, type, year) do update set next_no = excluded.next_no;
    end if;
  end if;
  return (select jsonb_agg(jsonb_build_object('type', t, 'year', y,
      'next', case when t = 'RE' then coalesce((select next_no from public.invoice_series where issuer_id = uid and year = y), 1) else coalesce((select next_no from public.document_series where owner_id = uid and year = y), 1) end,
      'prefix', case when t = 'RE' then coalesce((select nullif(prefix, '') from public.invoice_series where issuer_id = uid and year = y), pf) else 'QU-' end,
      'locked', case when t = 'RE' then exists (select 1 from public.invoices where issuer_id = uid and series_year = y) else exists (select 1 from public.documents where owner_id = uid and type = 'QU' and number like 'QU-' || y || '-%') end) order by y, t desc)
    from unnest(array['RE', 'QU']) t, unnest(array[cy, cy + 1]) y);
end $$;

-- Offene Rechnungen einer Person (Teil 140 fragt vor der Kontolöschung)
create or replace function public.razom_open_documents(p_user uuid) returns integer
  language sql stable security definer set search_path = public as $$
  select count(*)::integer from public.order_accounts where owner_id = p_user and document_id is not null and remaining_sum > 0 and (p_user = auth.uid() or public.razom_is_admin());
$$;

-- ---------- 7. Ausführungsrechte ----------
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and (p.proname like 'razom\_ws\_%' or p.proname = 'razom_open_documents') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('razom_ws_order', 'razom_ws_save', 'razom_ws_pay_add', 'razom_ws_pay_del', 'razom_ws_issue', 'razom_ws_storno', 'razom_ws_confirm',
                                                         'razom_ws_remind', 'razom_ws_task', 'razom_ws_overview', 'razom_ws_series', 'razom_open_documents') loop
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

notify pgrst, 'reload schema';

-- Prüfen (SQL Editor):
--   select tablename, policyname, cmd from pg_policies where policyname like '%_t139_read' order by 1;
--   select * from public.services_catalog limit 5;
