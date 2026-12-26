-- =====================================================================================
-- RAZOM · Teil 133: Anfrage ohne Registrierung – Belegung prüfen, annehmen oder an die Dolmetscher-Gruppe geben
--   1) orders: gewünschter Rückweg (WhatsApp / Telegram / Anruf), Telegram-Name, Ergebnis der Belegungsprüfung.
--   2) order_handovers: Aushang in der Gruppe. auto = der Kunde hat der Weitergabe zugestimmt; dann erhält ein Mitglied der
--      Gruppe die Kontaktdaten direkt nach der Bestätigung der Vertraulichkeit, ohne zweite Freigabe durch den Admin.
--   3) razom_web_take(): „Принять“ in Telegram – bestätigt die Anfrage und zieht einen offenen Aushang zurück.
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================
alter table public.orders add column if not exists contact_via text;
alter table public.orders add column if not exists contact_telegram text;
alter table public.orders add column if not exists web_busy text;

alter table public.order_handovers add column if not exists auto boolean not null default false;
alter table public.order_handovers add column if not exists group_chat text;
alter table public.order_handovers add column if not exists group_msg_id bigint;

create or replace function public.razom_web_take(p_order text, p_actor uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare st text; tid uuid; tname text; h record; g jsonb;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'admin') then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select status into st from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if coalesce(st, '') <> 'offen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  -- erst den Aushang sperren: wer gleichzeitig „Взять заказ“ drückt, war entweder schneller oder findet nichts mehr
  perform 1 from public.order_handovers where order_id = p_order for update;
  select status, taker_name into h from public.order_handovers where order_id = p_order and status <> 'offen' order by created_at desc limit 1;
  if found then return jsonb_build_object('ok', false, 'reason', h.status, 'name', h.taker_name); end if;
  with d as (delete from public.order_handovers where order_id = p_order and status = 'offen' returning group_chat, group_msg_id)
    select jsonb_build_object('chat', group_chat, 'msg', group_msg_id) into g from d where group_msg_id is not null limit 1;
  select id, full_name into tid, tname from public.profiles
   where id::text = (select default_translator_id::text from public.platform_settings where coalesce(default_translator_id::text, '') <> '' limit 1);
  if tid is null then select id, full_name into tid, tname from public.profiles where id = p_actor; end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = tid, preferred_translator_id = tid, translator_name = coalesce(tname, ''), status = 'angenommen', accepted_at = now()
   where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'group', g);
end $$;
revoke all on function public.razom_web_take(text, uuid) from public, anon, authenticated;
grant execute on function public.razom_web_take(text, uuid) to service_role;
