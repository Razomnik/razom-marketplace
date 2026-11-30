-- RAZOM · Teil 55: Zahlung in einem Klick ohne Konto des Zahlers (Zahlungslink ?pay=<token>)
--   * orders.pay_token: geheimes Token (Edge Function create-checkout-session, kind "paylink_create")
--   * Vorkasse für Privatkunden (B2C): Stripe Checkout, Betrag bleibt bis zur Bestätigung bei RAZOM (Teil 51)
--   * Kauf auf Rechnung für geprüfte B2B-Kunden: Bankverbindung des Dolmetschers + GiroCode (EPC-QR) auf der Zahlseite
--   * pay_consent: Zustimmung auf der Zahlseite („Zahlungspflichtig bestellen“, Verbraucher, vorzeitiger Beginn § 356 Abs. 4 BGB)
-- Token, Bankdaten und Zustimmung setzt nur der Server (Service Role); Nutzer können sie nicht ändern. Idempotent.

alter table public.orders add column if not exists pay_token text;
alter table public.orders add column if not exists pay_link_created_at timestamptz;
alter table public.orders add column if not exists pay_link_by uuid;
alter table public.orders add column if not exists pay_link_bank jsonb;
alter table public.orders add column if not exists pay_consent jsonb;
create unique index if not exists orders_pay_token_uidx on public.orders (pay_token) where pay_token is not null;

create or replace function public.orders_teil55_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.pay_token := null; new.pay_link_created_at := null; new.pay_link_by := null; new.pay_link_bank := null; new.pay_consent := null;
  else
    new.pay_token := old.pay_token; new.pay_link_created_at := old.pay_link_created_at; new.pay_link_by := old.pay_link_by;
    new.pay_link_bank := old.pay_link_bank; new.pay_consent := old.pay_consent;
  end if;
  return new;
end $$;
drop trigger if exists orders_teil55_guard on public.orders;
create trigger orders_teil55_guard before insert or update on public.orders for each row execute function public.orders_teil55_guard();

-- Prüfen:
--   select id, status, payment_status, pay_link_created_at, pay_consent from public.orders where pay_token is not null order by pay_link_created_at desc;
