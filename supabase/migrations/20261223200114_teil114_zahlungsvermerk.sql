-- =====================================================================================
-- RAZOM · Teil 114: „Meine Rechnungen und Termine“ mit Reitern Aufträge / Rechnungen
--   orders.pay_mark: Zahlungsvermerk des Admins (offen | bezahlt | leer = automatisch). Barzahlungen und Überweisungen
--   werden in AppSheet gebucht, die App kennt sie sonst nicht. Kunden sehen daraus „Bezahlt“ / „Nicht bezahlt“.
--   crm_order_pay_mark: setzt den Vermerk (nur Admin). Kunde und Dolmetscher können ihn nicht ändern (Trigger).
-- Keine neue Tabelle → keine neuen RLS-Politiken nötig. Mehrfach ausführbar (idempotent).
-- =====================================================================================
alter table public.orders add column if not exists pay_mark text;
do $$ begin
  alter table public.orders add constraint orders_pay_mark_ok check (pay_mark is null or pay_mark in ('offen', 'bezahlt'));
exception when duplicate_object then null; end $$;

create or replace function public.orders_zz114_pay_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.razom_is_admin() then
    if tg_op = 'INSERT' then new.pay_mark := null; else new.pay_mark := old.pay_mark; end if;
  end if;
  return new;
end $$;
revoke all on function public.orders_zz114_pay_guard() from public, anon, authenticated;
drop trigger if exists orders_zz114_pay_guard on public.orders;
create trigger orders_zz114_pay_guard before insert or update on public.orders for each row execute function public.orders_zz114_pay_guard();

create or replace function public.crm_order_pay_mark(p_order text, p_mark text) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if coalesce(p_mark, '') not in ('', 'offen', 'bezahlt') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  update public.orders set pay_mark = nullif(p_mark, '') where id::text = p_order;
  if not found then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  return jsonb_build_object('ok', true, 'mark', coalesce(p_mark, ''));
end $$;
revoke all on function public.crm_order_pay_mark(text, text) from public, anon;
grant execute on function public.crm_order_pay_mark(text, text) to authenticated;

-- Prüfen:
--   select id, status, pay_mark from public.orders where pay_mark is not null limit 20;
