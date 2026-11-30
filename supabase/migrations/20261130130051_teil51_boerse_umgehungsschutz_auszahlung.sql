-- =====================================================================================
-- RAZOM · Teil 51: Auftragsbörse (Angebote mit eigenem Satz), Umgehungsschutz im Chat,
--                  Auszahlung innerhalb von 24 Stunden nach Bestätigung der Leistung
--   1. razom_mask_contacts(text): blendet Telefonnummern, E-Mail-Adressen, Links und Messenger-Namen aus.
--   2. razom_order_unlocked(order_id): Kontaktdaten frei, sobald der Auftrag bezahlt (Treuhand) bzw. ohne
--      Online-Zahlung (Rechnung, Pilot, ohne Preis) bestätigt ist.
--   3. messages: Inhalt wird vor der Zahlung serverseitig maskiert (Trigger), Spalte contact_masked.
--      offers: Kommentar der Angebote wird immer maskiert (Angebote liegen immer vor der Zahlung).
--   4. orders: service_done_at (Dolmetscher meldet Erledigung), payout_status / payout_due_at /
--      payout_released_at / stripe_transfer_id / payout_error / auto_confirmed.
--      Trigger: nach Bestätigung (completion_confirmed_at) ist die Auszahlung bis +24 Std. fällig
--      (bestätigt der Auftraggeber selbst: sofort; per Abschlusscode durch den Dolmetscher: nach 24 Std.,
--      solange kein Streitfall eröffnet wurde); confirmed_by setzt nur der Trigger.
--      „released“ / „failed“ und die Stripe-Referenzen setzt nur der Server (Edge Function release-payout).
--   5. payouts_due(): Liste für den zeitgesteuerten Lauf und die Admin-Übersicht.
-- Idempotent. Ohne diese Migration läuft die App weiter (fehlende Spalten werden übersprungen).
-- =====================================================================================

-- ---------- 1. Maskierung ----------
create or replace function public.razom_mask_contacts(p text) returns text
  language plpgsql immutable as $$
declare s text := coalesce(p, '');
begin
  -- E-Mail, auch „name (at) domain (dot) de“
  s := regexp_replace(s, '[A-Za-z0-9._%+-]+\s*(@|\(at\)|\[at\]|\{at\})\s*[A-Za-z0-9-]+(\s*(\.|\(dot\)|\[dot\]|\(punkt\))\s*[A-Za-z0-9-]+)*\s*(\.|\(dot\)|\[dot\]|\(punkt\))\s*[A-Za-z]{2,}', '[Kontakt ausgeblendet]', 'gi');
  -- Links und Messenger-Links
  s := regexp_replace(s, '(https?://|www\.)[^\s]+', '[Link ausgeblendet]', 'gi');
  s := regexp_replace(s, '\m(t\.me|wa\.me|telegram\.me|viber\.click|signal\.me|m\.me|instagram\.com|facebook\.com)/[^\s]*', '[Link ausgeblendet]', 'gi');
  s := regexp_replace(s, '\m[A-Za-z0-9-]{2,}\.(de|com|net|org|eu|ua|ru|info|io|me|app|biz|online|site|ly|to)\M(/[^\s]*)?', '[Link ausgeblendet]', 'gi');
  -- Telefonnummern: beginnt mit +, 00 oder 0, mindestens 7 Ziffern; Punkte zählen nicht als Trenner (Datum 01.12.2026 bleibt)
  s := regexp_replace(s, '(\+|\m0)\d?([\s()/-]*\d){6,}', '[Nummer ausgeblendet]', 'g');
  -- Messenger-Namen (@benutzer)
  s := regexp_replace(s, '(^|\s)@[A-Za-z0-9_]{4,}', '\1[Kontakt ausgeblendet]', 'g');
  return s;
end $$;
grant execute on function public.razom_mask_contacts(text) to anon, authenticated;

-- ---------- 2. Freigabe der Kontaktdaten ----------
create or replace function public.razom_order_unlocked(p_order_id text) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare j jsonb;
begin
  select to_jsonb(o) into j from public.orders o where o.id::text = p_order_id;
  if j is null then return false; end if;
  if coalesce(j->>'status', '') in ('offen', 'storniert') or coalesce(j->>'translator_id', '') = '' then return false; end if;
  if coalesce(j->>'status', '') in ('bezahlt', 'abgeschlossen') then return true; end if;
  if coalesce(j->>'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid') then return true; end if;
  if coalesce(j->>'b2b_payment_method', '') = 'invoice' then return true; end if;
  if coalesce((j->>'is_pilot')::boolean, false) then return true; end if;
  if coalesce(nullif(j->>'agreed_price', '')::numeric, 0) <= 0 then return true; end if;
  return false;
end $$;
grant execute on function public.razom_order_unlocked(text) to authenticated;

-- ---------- 3. Chat und Angebote ----------
do $$ begin
  if to_regclass('public.messages') is not null then
    alter table public.messages add column if not exists contact_masked boolean default false;
  end if;
end $$;

create or replace function public.messages_teil51_mask() returns trigger
  language plpgsql security definer set search_path = public as $$
declare j jsonb; txt text; m text; oid text;
begin
  if auth.uid() is not null and public.razom_is_admin() then return new; end if;
  j := to_jsonb(new);
  txt := j->>'content'; oid := j->>'order_id';
  if txt is null or oid is null then return new; end if;
  if public.razom_order_unlocked(oid) then return new; end if;
  m := public.razom_mask_contacts(txt);
  if m is distinct from txt then
    new := jsonb_populate_record(new, jsonb_build_object('content', m, 'contact_masked', true));
  end if;
  return new;
end $$;

create or replace function public.offers_teil51_mask() returns trigger
  language plpgsql set search_path = public as $$
declare j jsonb; txt text;
begin
  j := to_jsonb(new); txt := j->>'note';
  if txt is null or txt = '' then return new; end if;
  new := jsonb_populate_record(new, jsonb_build_object('note', public.razom_mask_contacts(txt)));
  return new;
end $$;

do $$ begin
  if to_regclass('public.messages') is not null then
    drop trigger if exists messages_teil51_mask on public.messages;
    create trigger messages_teil51_mask before insert or update on public.messages for each row execute function public.messages_teil51_mask();
  end if;
  if to_regclass('public.offers') is not null and exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'offers' and column_name = 'note') then
    drop trigger if exists offers_teil51_mask on public.offers;
    create trigger offers_teil51_mask before insert or update of note on public.offers for each row execute function public.offers_teil51_mask();
  end if;
end $$;

-- ---------- 4. Auszahlung nach Bestätigung ----------
alter table public.orders add column if not exists completion_confirmed_at timestamptz;   -- bestehende Spalten (App), falls noch nicht angelegt
alter table public.orders add column if not exists payment_status text;
alter table public.orders add column if not exists dispute_status text;
alter table public.orders add column if not exists service_done_at timestamptz;
alter table public.orders add column if not exists payout_status text;            -- held | pending | released | failed | simulated | manual
alter table public.orders add column if not exists payout_due_at timestamptz;
alter table public.orders add column if not exists payout_released_at timestamptz;
alter table public.orders add column if not exists stripe_transfer_id text;
alter table public.orders add column if not exists payout_error text;
alter table public.orders add column if not exists auto_confirmed boolean default false;
alter table public.orders add column if not exists confirmed_by text;             -- client | translator (Code) | auto | admin – setzt der Trigger
create index if not exists orders_payout_due_idx on public.orders (payout_due_at) where payout_status in ('pending', 'failed');

create or replace function public.orders_teil51_payout() returns trigger
  language plpgsql set search_path = public as $$
declare priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin();
begin
  if not priv then
    -- Nutzer dürfen nur „pending“ (nach Bestätigung) bzw. „simulated“ (Testmodus ohne Stripe) setzen
    if tg_op = 'INSERT' then
      new.payout_status := null; new.payout_released_at := null; new.stripe_transfer_id := null; new.payout_error := null; new.auto_confirmed := false; new.confirmed_by := null;
    else
      if new.payout_status is distinct from old.payout_status and not (coalesce(new.payout_status, '') in ('pending', 'simulated') and coalesce(old.payout_status, '') in ('', 'held', 'pending')) then
        new.payout_status := old.payout_status;
      end if;
      if old.payout_status = 'released' then new.payout_status := old.payout_status; end if;
      new.payout_released_at := case when new.payout_status = 'simulated' and old.payout_released_at is null then now() else old.payout_released_at end;
      new.stripe_transfer_id := old.stripe_transfer_id; new.payout_error := old.payout_error; new.auto_confirmed := old.auto_confirmed;
      new.payout_due_at := old.payout_due_at; new.confirmed_by := old.confirmed_by;
    end if;
  end if;
  -- Wer hat bestätigt? Auftraggeber → Auszahlung sofort; Dolmetscher per Code → nach 24 Std. (Beanstandungsfenster)
  if new.completion_confirmed_at is not null and (tg_op = 'INSERT' or old.completion_confirmed_at is null) then
    if priv then new.confirmed_by := coalesce(new.confirmed_by, case when new.auto_confirmed then 'auto' else 'admin' end);
    elsif auth.uid() = new.client_id then new.confirmed_by := 'client';
    else new.confirmed_by := 'translator';
    end if;
  end if;
  -- Bestätigung der Leistung → Auszahlung innerhalb von 24 Stunden fällig
  if new.completion_confirmed_at is not null and new.payout_due_at is null
     and coalesce(new.payment_status, '') in ('escrow_held', 'paid_out') then
    new.payout_due_at := new.completion_confirmed_at + interval '24 hours';
    if coalesce(new.payout_status, '') in ('', 'held') then new.payout_status := 'pending'; end if;
  end if;
  return new;
end $$;

drop trigger if exists orders_teil51_payout on public.orders;
create trigger orders_teil51_payout before insert or update on public.orders for each row execute function public.orders_teil51_payout();

-- Fällige bzw. fehlgeschlagene Auszahlungen (Admin-Übersicht)
create or replace function public.payouts_due() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not (auth.uid() is null or public.razom_is_admin()) then raise exception 'Keine Berechtigung'; end if;
  return query
    select (select jsonb_object_agg(k, v) from jsonb_each(to_jsonb(o)) as e(k, v)
             where k in ('id', 'translator_id', 'translator_name', 'net_payout', 'translator_payout_amount', 'payout_status', 'payout_due_at', 'payout_error', 'completion_confirmed_at', 'confirmed_by', 'order_date', 'language'))
      from public.orders o
     where o.payout_status in ('pending', 'failed')
     order by o.payout_due_at nulls last
     limit 200;
end $$;
grant execute on function public.payouts_due() to authenticated;
