-- RAZOM · Teil 73: Vereinfachte Administration (3 Reiter: Aufträge · Kunden · Einstellungen)
--
--   * platform_settings.orders_group_id: EINE Telegram-Gruppe für Aufträge. Jede neue Anfrage aus der Kunden-App wird dort
--     automatisch nach der sauberen Vorlage (Teil 67, ohne Name/Telefon/Straße des Kunden) mit Knopf „Übernehmen“ veröffentlicht.
--     Leer = wie bisher translators_group_id (nur manuell über den Knopf in der Administration).
--   * platform_settings.orders_group_auto: automatische Veröffentlichung an/aus (Standard: an).
--   * orders.group_post_count: wie oft der Auftrag in die Gruppe gesendet wurde (Knopf „Erneut in die Gruppe senden“).
-- Keine neue Tabelle → keine neuen RLS-Politiken nötig (platform_settings/orders behalten ihre Politiken aus Teil 62/70).

alter table public.platform_settings add column if not exists orders_group_id text default '';
alter table public.platform_settings add column if not exists orders_group_auto boolean not null default true;
do $$ begin
  alter table public.platform_settings add constraint platform_settings_teil73_chk check (
    coalesce(orders_group_id, '') ~ '^(-?[0-9]{5,20}|@[A-Za-z0-9_]{5,32})?$');
exception when duplicate_object then null; end $$;

alter table public.orders add column if not exists group_post_count integer not null default 0;

-- Bisher eingetragene Dolmetscher-Gruppe als Auftragsgruppe übernehmen (nur wenn noch leer)
update public.platform_settings set orders_group_id = translators_group_id
  where coalesce(orders_group_id, '') = '' and coalesce(translators_group_id, '') <> '';

-- Index für den Nachhol-Lauf (Cron alle 10 Min.): neue offene Anfragen ohne Gruppen-Veröffentlichung
create index if not exists orders_teil73_group_pending_idx on public.orders (created_at) where group_forwarded_at is null;

-- Kunden löschen (Admin, Reiter „Kunden“): Kundenkarte samt App-Profil. Das Profil löscht admin_delete_profile (Teil 70) –
-- dort gelten weiter die Sperren: kein Admin-Konto, keine Profile mit Rechnungen (§ 147 AO, § 14b UStG).
-- Gutscheine, Guthaben-Journal und Schnellerfassung der Karte werden per „on delete cascade“ mitgelöscht.
create or replace function public.crm_client_delete(p_client uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c record; res jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select id, profile_id into c from public.clients where id = p_client;
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if c.profile_id is not null then
    res := public.admin_delete_profile(c.profile_id, null);
    if coalesce((res ->> 'ok')::boolean, false) is not true then return res; end if;
  end if;
  delete from public.clients where id = p_client;
  return jsonb_build_object('ok', true, 'deleted', true, 'profile', c.profile_id is not null);
end $$;
revoke all on function public.crm_client_delete(uuid) from public, anon;
grant execute on function public.crm_client_delete(uuid) to authenticated;
