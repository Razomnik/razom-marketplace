-- =====================================================================================
-- RAZOM · Teil 45: Verbraucherschutz (Supabase Frankfurt)
-- § 312j Abs. 3 BGB  – Nachweis der Bestellung über „Zahlungspflichtig bestellen“ (orders.order_consent)
-- § 356 Abs. 4 BGB   – ausdrückliches Verlangen des Leistungsbeginns vor Ablauf der Widerrufsfrist
-- § 356a BGB         – Widerrufsfunktion: Eingang mit Datum und Uhrzeit, auch ohne Anmeldung (public.withdrawals)
-- Art. 9 DSGVO       – Einwilligung in Gesundheitsangaben (orders.health_consent_at)
--
-- Ausführen: Supabase → SQL Editor → gesamten Inhalt einfügen → Run. Mehrfach ausführbar (idempotent).
-- Ohne diese Migration funktioniert die App weiter: fehlende Spalten werden übersprungen,
-- Widerrufe liegen dann nur im Browser und in der E-Mail-Warteschlange.
-- =====================================================================================

-- ---------- 1. Aufträge: Bestellnachweis, Gesundheits-Einwilligung, Widerruf ----------
alter table public.orders add column if not exists order_consent jsonb;          -- {at, button, consumer, earlyStart, terms, price, translatorId}
alter table public.orders add column if not exists health_consent_at timestamptz; -- Art. 9 Abs. 2 lit. a DSGVO
alter table public.orders add column if not exists withdrawn_at timestamptz;      -- Eingang des Widerrufs

-- ---------- 2. Widerrufe (Nachweis, unveränderbar) ----------
create table if not exists public.withdrawals (
  id uuid primary key default gen_random_uuid(),
  received_at timestamptz not null default now(),           -- maßgeblicher Eingangszeitpunkt (Server-Uhr)
  client_received_at timestamptz,                           -- Zeitpunkt laut Gerät des Verbrauchers (nur Info)
  user_id uuid references auth.users(id) on delete set null, -- leer bei Widerruf ohne Anmeldung
  consumer_name text not null check (length(consumer_name) between 2 and 120),
  email text not null check (email ~* '^[^\s@]+@[^\s@]+\.[^\s@]{2,}$' and length(email) <= 160),
  order_id text,
  package_id text,
  contract_label text not null check (length(contract_label) between 1 and 400),
  contract_note text not null default '' check (length(contract_note) <= 300),
  counterparty text not null default '' check (length(counterparty) <= 300),
  lang text not null default 'de' check (lang in ('de', 'uk', 'ru')),
  confirmation_text text not null default '' check (length(confirmation_text) <= 4000),
  status text not null default 'eingegangen' check (status in ('eingegangen', 'weitergeleitet', 'erstattet', 'abgelehnt')),
  handled_at timestamptz,
  handled_note text
);
create index if not exists withdrawals_user_idx on public.withdrawals (user_id, received_at desc);
create index if not exists withdrawals_order_idx on public.withdrawals (order_id);

-- Server setzt den Eingangszeitpunkt; der Wert des Geräts bleibt als Info erhalten.
create or replace function public.withdrawals_before_insert() returns trigger language plpgsql as $$
begin
  new.client_received_at := new.received_at;
  new.received_at := now();
  new.status := 'eingegangen'; new.handled_at := null; new.handled_note := null;
  if auth.uid() is not null then new.user_id := auth.uid(); else new.user_id := null; end if;
  return new;
end $$;
drop trigger if exists withdrawals_before_insert on public.withdrawals;
create trigger withdrawals_before_insert before insert on public.withdrawals for each row execute function public.withdrawals_before_insert();

-- Inhalt ist nach dem Eingang unveränderbar; nur Bearbeitungsstatus darf der Admin setzen. Kein Löschen.
create or replace function public.withdrawals_guard() returns trigger language plpgsql as $$
begin
  if tg_op = 'DELETE' then raise exception 'withdrawals_immutable'; end if;
  if (new.id, new.received_at, new.client_received_at, new.user_id, new.consumer_name, new.email, new.order_id, new.package_id,
      new.contract_label, new.contract_note, new.counterparty, new.lang, new.confirmation_text)
     is distinct from
     (old.id, old.received_at, old.client_received_at, old.user_id, old.consumer_name, old.email, old.order_id, old.package_id,
      old.contract_label, old.contract_note, old.counterparty, old.lang, old.confirmation_text)
  then raise exception 'withdrawals_immutable'; end if;
  return new;
end $$;
drop trigger if exists withdrawals_guard on public.withdrawals;
create trigger withdrawals_guard before update or delete on public.withdrawals for each row execute function public.withdrawals_guard();

-- ---------- 3. RLS ----------
alter table public.withdrawals enable row level security;

drop policy if exists withdrawals_insert on public.withdrawals;
create policy withdrawals_insert on public.withdrawals for insert to anon, authenticated
  with check (true);                                          -- § 356a: Widerruf muss auch ohne Anmeldung möglich sein

drop policy if exists withdrawals_select_own on public.withdrawals;
create policy withdrawals_select_own on public.withdrawals for select to authenticated
  using (user_id = auth.uid()
         or exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'));

drop policy if exists withdrawals_admin_update on public.withdrawals;
create policy withdrawals_admin_update on public.withdrawals for update to authenticated
  using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'))
  with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin'));

revoke all on public.withdrawals from anon;
grant insert on public.withdrawals to anon;
grant select, insert, update on public.withdrawals to authenticated;

-- Kontrolle: select id, received_at, consumer_name, contract_label, status from public.withdrawals order by received_at desc;
