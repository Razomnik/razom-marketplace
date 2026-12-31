-- RAZOM · Teil 197: Ein Konto = eine Rolle
--   1. Ein Dolmetscher-Konto stellt keine eigenen Anfragen als Kunde, ein Kunden-Konto trägt sich nie als Dolmetscher ein.
--      Bestehende Aufträge bleiben unverändert: sie sind weiter lesbar und lassen sich stornieren. Server und Admin sind ausgenommen.
--      Angebote und Börse verlangen schon seit Teil 136 die Rolle translator, die Rolle selbst schützt Teil 168.
--   2. Einmalige Zählung für den Admin (nur Zahlen): Konten mit Aufträgen in beiden Rollen. Rollen und Daten werden nicht geändert.
-- Idempotent: darf mehrfach laufen.

create or replace function public.orders_zz197_role() returns trigger
  language plpgsql security definer set search_path = public as $$
declare me text := auth.uid()::text; r text;
begin
  if me is null or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    if me not in (coalesce(new.client_id::text, ''), coalesce(new.translator_id::text, '')) then return new; end if;
  elsif new.translator_id::text is distinct from me or old.translator_id::text = me then return new; end if;
  select p.role into r from public.profiles p where p.id = auth.uid();
  if tg_op = 'INSERT' and r = 'translator' and new.client_id::text = me then raise exception 'RAZOM_ROLE:client'; end if;
  -- Ehrenamt (Teil 98, pausiert) dürfen auch Kunden übernehmen
  if r = 'client' and new.translator_id::text = me and not coalesce(new.is_volunteer, false) then raise exception 'RAZOM_ROLE:translator'; end if;
  return new;
end $$;
revoke all on function public.orders_zz197_role() from public, anon, authenticated;
drop trigger if exists orders_zz197_role on public.orders;
create trigger orders_zz197_role before insert or update on public.orders for each row execute function public.orders_zz197_role();

do $$
declare a int; b int; c int;
begin
  if exists (select 1 from public.security_audit_logs where kind = 'konten_pruefung_197') then return; end if;
  select count(distinct p.id), count(distinct p.id) filter (where o.status in ('offen', 'angenommen', 'awaiting_prepayment')) into a, b
    from public.profiles p join public.orders o on o.client_id::text = p.id::text and o.translator_id::text is distinct from p.id::text where p.role = 'translator';
  select count(distinct p.id) into c from public.profiles p join public.orders o on o.translator_id::text = p.id::text where p.role = 'client';
  perform public.razom_sec_log('konten_pruefung_197', 'info', '', '', jsonb_build_object('dolmetscher_mit_anfragen', a, 'davon_offen', b, 'kunden_mit_auftraegen', c));
end $$;

notify pgrst, 'reload schema';
