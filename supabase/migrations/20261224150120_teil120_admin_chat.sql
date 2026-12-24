-- =====================================================================================
-- RAZOM · Teil 120: Chats in der Administration, „Dringend“ außerhalb der Arbeitszeit
--   1) Admin liest und beantwortet die Kundenchats (Teil 101) auch in der App: razom_dm_admin_list / _thread / _unread.
--      Senden läuft weiter über die Edge Function telegram-bot (dmOwner → razom_dm_owner_msg).
--   2) client_chat.for_owner = der Inhaber muss selbst antworten (zählt als ungelesen); was der Assistent erledigt, zählt nicht.
--   3) client_chat.urgent = der Kunde hat außerhalb der Arbeitszeit „Dringende Frage“ gewählt: geht sofort an den Inhaber,
--      der Assistent bleibt still (razom_dm_urgent).
--   4) Arbeitszeit Mo–Fr 09:00–17:00 (Vorgabe des Inhabers, 24.12.2026) – nur beim ersten Lauf, spätere Änderungen bleiben.
--   5) razom_dm_state: ungelesene Antworten + erreichbar ja/nein + Arbeitszeit für den Hinweis in der Kunden-App.
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================

do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'client_chat' and column_name = 'urgent') then
    update public.platform_settings set chat_hours = '09:00-17:00', chat_days = '1,2,3,4,5',
      chat_mode = case when chat_mode = 'online' then 'auto' else chat_mode end;
  end if;
end $$;
alter table public.platform_settings alter column chat_hours set default '09:00-17:00';

alter table public.client_chat add column if not exists urgent boolean not null default false;
alter table public.client_chat add column if not exists for_owner boolean not null default false;
alter table public.client_chat_threads add column if not exists owner_seen_at timestamptz;
create index if not exists client_chat_for_owner_idx on public.client_chat (client_id, created_at) where for_owner;

-- Direkt nach razom_dm_client_msg: Nachricht ist dringend, der Inhaber ist dran, keine Übernahme nach Wartezeit
create or replace function public.razom_dm_urgent(p_client uuid, p_id uuid) returns boolean
  language plpgsql security definer set search_path = public as $$
begin
  update public.client_chat set urgent = true, for_owner = true where id = p_id and client_id = p_client and role = 'client';
  if not found then return false; end if;
  update public.client_chat_threads set ai_kind = null, ai_since = null, waiting_since = null, updated_at = now() where client_id = p_client;
  return true;
end $$;

-- Antwort des Inhabers (wie Teil 101); neu: p_id gegen doppeltes Senden, open = gerade Arbeitszeit
drop function if exists public.razom_dm_owner_msg(uuid, text, text);
create or replace function public.razom_dm_owner_msg(p_client uuid, p_body text, p_order text, p_id uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare th public.client_chat_threads; ex public.client_chat;
begin
  if p_id is not null then
    select * into ex from public.client_chat where id = p_id;
    if found then
      if ex.client_id <> p_client or ex.role <> 'owner' then return jsonb_build_object('ok', false, 'reason', 'id'); end if;
      return jsonb_build_object('ok', true, 'duplicate', true);
    end if;
  end if;
  insert into public.client_chat (id, client_id, role, body, order_id) values (coalesce(p_id, gen_random_uuid()), p_client, 'owner', p_body, p_order);
  insert into public.client_chat_threads (client_id) values (p_client) on conflict do nothing;
  update public.client_chat_threads t set last_owner_at = clock_timestamp(), waiting_since = null, ai_kind = null, ai_since = null, updated_at = now()
   where t.client_id = p_client returning * into th;
  return jsonb_build_object('ok', true, 'lang', th.lang, 'watching', coalesce(th.seen_at > now() - interval '30 seconds', false), 'open', public.razom_dm_open());
end $$;

-- ---------- App des Kunden ----------
create or replace function public.razom_dm_poll() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); th public.client_chat_threads; tmo int := public.razom_dm_timeout();
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  update public.client_chat_threads set seen_at = now() where client_id = me returning * into th;
  return jsonb_build_object('ok', true, 'open', public.razom_dm_open(), 'timeout', tmo, 'ai', th.ai_kind is not null, 'draft', th.draft,
    'due_s', case when tmo > 0 and th.ai_kind is null and th.waiting_since > now() - interval '24 hours'
                  then greatest(0, ceil(extract(epoch from th.waiting_since + make_interval(mins => tmo) - now())))::int end,
    'msgs', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'role', x.role, 'body', x.body, 'order_id', x.order_id, 'at', x.created_at, 'urgent', x.urgent) order by x.created_at)
      from (select * from public.client_chat c where c.client_id = me order by c.created_at desc limit 100) x), '[]'::jsonb));
end $$;

create or replace function public.razom_dm_state() returns jsonb
  language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then jsonb_build_object('ok', false, 'reason', 'auth') else jsonb_build_object('ok', true,
    'unread', public.razom_dm_unread(), 'open', public.razom_dm_open(),
    'mode', (select chat_mode from public.platform_settings limit 1), 'days', (select chat_days from public.platform_settings limit 1),
    'hours', (select chat_hours from public.platform_settings limit 1)) end;
$$;

-- ---------- Administration ----------
-- Offene Nachrichten, die der Inhaber selbst beantworten muss: neuer als seine letzte Antwort und als sein letzter Blick in den Chat
create or replace function public.razom_dm_owner_open(p_client uuid) returns table (n integer, urgent boolean)
  language sql stable security definer set search_path = public as $$
  select count(*)::int, coalesce(bool_or(c.urgent), false) from public.client_chat c left join public.client_chat_threads t on t.client_id = c.client_id
   where c.client_id = p_client and c.for_owner and c.created_at > greatest(coalesce(t.owner_seen_at, '-infinity'), coalesce(t.last_owner_at, '-infinity'));
$$;

create or replace function public.razom_dm_admin_unread() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'forbidden'); end if;
  return (select jsonb_build_object('ok', true, 'n', coalesce(sum(u.n), 0)::int, 'urgent', coalesce(bool_or(u.urgent), false))
    from public.client_chat_threads t cross join lateral public.razom_dm_owner_open(t.client_id) u);
end $$;

create or replace function public.razom_dm_admin_list() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'forbidden'); end if;
  return jsonb_build_object('ok', true, 'open', public.razom_dm_open(), 'rows', coalesce((
    select jsonb_agg(jsonb_build_object('client_id', x.client_id, 'name', x.name, 'last', left(x.body, 160), 'role', x.role, 'at', x.created_at,
        'unread', x.n, 'urgent', x.urgent, 'ai', x.ai_kind is not null, 'blocked', public.razom_client_blocked(x.client_id::text)) order by x.urgent desc, x.created_at desc)
      from (select t.client_id, t.ai_kind, coalesce(nullif(p.full_name, ''), nullif(p.company_name, ''), '') as name, l.body, l.role, l.created_at, u.n, u.urgent
              from public.client_chat_threads t
              join public.profiles p on p.id = t.client_id
              cross join lateral (select c.body, c.role, c.created_at from public.client_chat c where c.client_id = t.client_id and c.role <> 'notice'
                                   order by c.created_at desc limit 1) l
              cross join lateral public.razom_dm_owner_open(t.client_id) u
             order by u.urgent desc, l.created_at desc limit 200) x), '[]'::jsonb));
end $$;

-- Ein Chat; markiert ihn als vom Inhaber gesehen. Auch ohne bisherige Nachrichten (der Inhaber schreibt zuerst).
create or replace function public.razom_dm_admin_thread(p_client uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare p public.profiles; th public.client_chat_threads;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'forbidden'); end if;
  select * into p from public.profiles where id = p_client;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  update public.client_chat_threads set owner_seen_at = clock_timestamp() where client_id = p_client returning * into th;
  return jsonb_build_object('ok', true, 'open', public.razom_dm_open(), 'name', coalesce(nullif(p.full_name, ''), nullif(p.company_name, ''), ''), 'phone', coalesce(p.phone, ''),
    'card', (select c.id from public.clients c where c.profile_id = p_client limit 1), 'ai', th.ai_kind is not null,
    'telegram', exists (select 1 from public.telegram_links l where l.user_id = p_client), 'blocked', public.razom_client_blocked(p_client::text),
    'msgs', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'role', x.role, 'body', x.body, 'order_id', x.order_id, 'at', x.created_at, 'urgent', x.urgent) order by x.created_at)
      from (select * from public.client_chat c where c.client_id = p_client order by c.created_at desc limit 200) x), '[]'::jsonb));
end $$;

revoke all on function public.razom_dm_urgent(uuid, uuid), public.razom_dm_owner_msg(uuid, text, text, uuid), public.razom_dm_owner_open(uuid),
  public.razom_dm_poll(), public.razom_dm_state(), public.razom_dm_admin_unread(), public.razom_dm_admin_list(), public.razom_dm_admin_thread(uuid) from public, anon, authenticated;
grant execute on function public.razom_dm_urgent(uuid, uuid), public.razom_dm_owner_msg(uuid, text, text, uuid) to service_role;
grant execute on function public.razom_dm_poll(), public.razom_dm_state(), public.razom_dm_admin_unread(), public.razom_dm_admin_list(), public.razom_dm_admin_thread(uuid) to authenticated;
