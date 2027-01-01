-- RAZOM · Teil 213: 18 Felder des Auftrags, die die App schreibt, für die es aber keine Spalte gab (still verloren).
-- Nur Ergänzungen. Nichts davon kommt in die Börse: dort liefert razom_public_view eine feste Liste von Feldern,
-- und die Tabelle orders lesen nur Kunde, beauftragter Dolmetscher, Team und Admin (orders_party_select).
alter table public.orders
  add column if not exists case_number text,
  add column if not exists cost_center text,
  add column if not exists is_b2b boolean,
  add column if not exists privacy_strict boolean,
  add column if not exists delivery_mode text,
  add column if not exists delivery_address text,
  add column if not exists translated_at timestamptz,
  add column if not exists translator_data text,
  add column if not exists team_parent_id text,
  add column if not exists arrival_status text,
  add column if not exists arrived_at timestamptz,
  add column if not exists late_cancel boolean,
  add column if not exists reviewed_at timestamptz,
  add column if not exists sos_at timestamptz,
  add column if not exists dispatch_prev_ids jsonb,
  add column if not exists package_minutes_used numeric,
  add column if not exists package_use text,
  add column if not exists refund_percent numeric;

-- Erstattung in Prozent setzt nur RAZOM. Gibt der Dolmetscher den Auftrag ab, gehen seine Angaben (Telefon, Preisaufstellung) und die Ankunft mit.
-- Paketminuten sperrt schon orders_a82_money_guard, sobald es die Spalten gibt.
create or replace function public.orders_b213_fields() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.razom_trusted() and not public.razom_is_admin() then
    new.refund_percent := case when tg_op = 'UPDATE' then old.refund_percent end;
  end if;
  if tg_op = 'UPDATE' and old.translator_id is not null and new.translator_id is distinct from old.translator_id then
    if new.translator_data is not distinct from old.translator_data then new.translator_data := null; end if;
    new.arrival_status := null; new.arrived_at := null;
  end if;
  return new;
end $$;
revoke all on function public.orders_b213_fields() from public, anon, authenticated;
drop trigger if exists orders_b213_fields on public.orders;
create trigger orders_b213_fields before insert or update on public.orders for each row execute function public.orders_b213_fields();

-- Löschung des Dolmetschers nach DSGVO: auch diese Kopie seiner Angaben leeren
create or replace function public.profiles_t213_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
declare was text := coalesce(current_setting('razom.trusted', true), '');
begin
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_data = null where translator_id::text = new.id::text and translator_data is not null;
  perform set_config('razom.trusted', was, true);
  return null;
end $$;
revoke all on function public.profiles_t213_erase() from public, anon, authenticated;
drop trigger if exists profiles_t213_erase on public.profiles;
create trigger profiles_t213_erase after update of erased_at on public.profiles for each row
  when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t213_erase();

-- Wiederherstellen, was noch woanders steht: die Angaben des beauftragten Dolmetschers aus seinem Angebot
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'offers' and column_name = 'translator_data') then return; end if;
  perform set_config('razom.trusted', '1', true); perform set_config('razom.sync', '1', true);
  execute $q$
    update public.orders o set translator_data = x.d
      from (select distinct on (f.order_id::text) f.order_id::text as oid, f.translator_id::text as tid, to_jsonb(f) ->> 'translator_data' as d
              from public.offers f join public.orders p on p.id::text = f.order_id::text and p.translator_id::text = f.translator_id::text
             where coalesce(to_jsonb(f) ->> 'translator_data', '') <> '' order by f.order_id::text, f.created_at desc) x
     where o.id::text = x.oid and o.translator_id::text = x.tid and o.translator_data is null $q$;
  perform set_config('razom.trusted', '', true); perform set_config('razom.sync', '', true);
end $$;

notify pgrst, 'reload schema';
