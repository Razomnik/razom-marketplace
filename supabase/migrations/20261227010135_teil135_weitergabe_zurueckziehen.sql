-- RAZOM · Teil 135: Wird eine offene Anfrage angenommen (App, Telegram oder Tabelle), verfallen noch offene Links „Взять заказ“.
--   Seit Teil 135 erhält der Erste, der den Link nutzt, sofort Name und Telefon – ein vergessener Link darf dann nichts mehr herausgeben.
--   Eine Weitergabe NACH der Annahme (Inhaber gibt seinen Termin ab) legt einen neuen Link an und bleibt möglich.
create or replace function public.orders_teil135_handover_close() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  delete from public.order_handovers where order_id = new.id::text and status = 'offen';
  return null;
end $$;
revoke all on function public.orders_teil135_handover_close() from public, anon, authenticated;
drop trigger if exists orders_teil135_handover_close on public.orders;
create trigger orders_teil135_handover_close after update of status on public.orders for each row
  when (old.status = 'offen' and new.status is distinct from 'offen') execute function public.orders_teil135_handover_close();
