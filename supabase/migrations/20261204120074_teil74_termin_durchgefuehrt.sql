-- RAZOM · Teil 74: „Meine Termine“ in der Administration (Reiter „Aufträge“)
--
--   * crm_order_done: Admin markiert einen bestätigten Termin mit einem Tipp als „durchgeführt“
--     (status 'angenommen' → 'abgeschlossen', completed_at = jetzt). Abrechnung/Quittung bleibt in AppSheet.
--     Läuft als security definer mit razom.trusted (wie crm_take_order aus Teil 66), damit Status-Wächter
--     auf orders den Wechsel durch den Admin nicht blockieren.
-- Keine neue Tabelle → keine neuen RLS-Politiken nötig.

create or replace function public.crm_order_done(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare st text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select status into st from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if coalesce(st, '') = 'abgeschlossen' then return jsonb_build_object('ok', true, 'already', true); end if;
  if coalesce(st, '') <> 'angenommen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set status = 'abgeschlossen', completed_at = now() where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'completed_at', now());
end $$;
revoke all on function public.crm_order_done(text) from public, anon;
grant execute on function public.crm_order_done(text) to authenticated;
