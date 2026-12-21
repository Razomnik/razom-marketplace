-- =====================================================================================
-- RAZOM · Teil 101: Ein Chat für alles – direkt mit dem Inhaber, außerhalb der Zeiten mit dem KI-Assistenten
--   * client_chat: Nachrichten Kunde ↔ RAZOM (role client | owner | ai | notice). Schreiben nur über die Edge Function
--     telegram-bot (dmSend); lesen: der Kunde seine eigenen, der Admin alle.
--   * client_chat_threads: Zustand je Kunde (wartet seit, Inhaber zuletzt, KI aktiv, Entwurf der Anfrage, zuletzt gesehen).
--   * client_chat_refs: Telegram-Nachricht → Kunde. Der Inhaber antwortet im Bot-Chat auf die weitergeleitete Nachricht,
--     die Antwort erscheint in der App.
--   * platform_settings.chat_*: Schalter (Zeitplan / online / nicht im Dienst), Tage, Uhrzeit, Wartezeit bis zur KI.
-- Regeln, wann die KI antwortet: siehe razom_dm_client_msg / razom_dm_due.
-- Löschung nach 180 Tagen, sofort bei Konto-Löschung; enthalten in der DSGVO-Datenkopie.
-- =====================================================================================

alter table public.platform_settings add column if not exists chat_mode text not null default 'auto';
alter table public.platform_settings add column if not exists chat_days text not null default '1,2,3,4,5';
alter table public.platform_settings add column if not exists chat_hours text not null default '09:00-18:00';
alter table public.platform_settings add column if not exists chat_timeout_min integer not null default 15;
do $$ begin
  alter table public.platform_settings add constraint platform_settings_chat_ok check (
    chat_mode in ('auto', 'online', 'offline') and chat_days ~ '^([1-7](,[1-7]){0,6})?$'
    and chat_hours ~ '^([01][0-9]|2[0-3]):[0-5][0-9]-(([01][0-9]|2[0-3]):[0-5][0-9]|24:00)$' and chat_timeout_min between 0 and 720);
exception when duplicate_object then null; end $$;

create table if not exists public.client_chat (
  id         uuid primary key default gen_random_uuid(),
  client_id  uuid not null references public.profiles (id) on delete cascade,
  role       text not null check (role in ('client', 'owner', 'ai', 'notice')),
  body       text not null check (char_length(body) between 1 and 4000),
  order_id   text check (order_id is null or char_length(order_id) <= 64),
  created_at timestamptz not null default clock_timestamp(),
  relayed_at timestamptz                                   -- an den Inhaber in Telegram zugestellt (nur role client)
);
create index if not exists client_chat_client_idx on public.client_chat (client_id, created_at);
create index if not exists client_chat_unrelayed_idx on public.client_chat (created_at) where role = 'client' and relayed_at is null;
alter table public.client_chat enable row level security;
drop policy if exists client_chat_read on public.client_chat;
create policy client_chat_read on public.client_chat for select to authenticated using (client_id = auth.uid() or public.razom_is_admin());
revoke all on public.client_chat from anon, authenticated;
grant select on public.client_chat to authenticated;
grant all on public.client_chat to service_role;

create table if not exists public.client_chat_threads (
  client_id     uuid primary key references public.profiles (id) on delete cascade,
  lang          text not null default 'ru' check (lang in ('de', 'ru', 'uk')),
  waiting_since timestamptz,                               -- erste unbeantwortete Kundennachricht
  last_owner_at timestamptz,
  ai_kind       text check (ai_kind in ('off', 'late')),   -- null = Inhaber antwortet; off = außerhalb der Zeiten; late = Wartezeit vorbei
  ai_since      timestamptz,
  draft         jsonb,
  seen_at       timestamptz,                               -- Chat zuletzt in der App geöffnet
  updated_at    timestamptz not null default now()
);
alter table public.client_chat_threads enable row level security;
revoke all on public.client_chat_threads from anon, authenticated;
grant all on public.client_chat_threads to service_role;

create table if not exists public.client_chat_refs (
  tg_chat    bigint not null,
  tg_msg     bigint not null,
  client_id  uuid not null references public.profiles (id) on delete cascade,
  order_id   text,
  created_at timestamptz not null default now(),
  primary key (tg_chat, tg_msg)
);
alter table public.client_chat_refs enable row level security;
revoke all on public.client_chat_refs from anon, authenticated;
grant all on public.client_chat_refs to service_role;

-- ---------- Arbeitszeit ----------
-- Gesetzliche Feiertage Baden-Württemberg (wie l67Holiday in der App)
create or replace function public.razom_bw_holiday(p_day date) returns boolean
  language plpgsql immutable set search_path = public as $$
declare y int := extract(year from p_day); a int; b int; c int; d int; e int; f int; g int; h int; i int; k int; l int; m int; easter date;
begin
  if to_char(p_day, 'MM-DD') in ('01-01', '01-06', '05-01', '10-03', '11-01', '12-25', '12-26') then return true; end if;
  a := y % 19; b := y / 100; c := y % 100; d := b / 4; e := b % 4; f := (b + 8) / 25; g := (b - f + 1) / 3;
  h := (19 * a + b - d - g + 15) % 30; i := c / 4; k := c % 4; l := (32 + 2 * e + 2 * i - h - k) % 7; m := (a + 11 * h + 22 * l) / 451;
  easter := make_date(y, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1);
  return p_day - easter in (-2, 1, 39, 50, 60);
end $$;

-- Ist RAZOM gerade erreichbar? (Schalter vor Zeitplan; Zeitplan in Europe/Berlin, Feiertage = frei)
create or replace function public.razom_dm_open(p_at timestamptz default now()) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare md text := 'auto'; ds text := '1,2,3,4,5'; hr text := '09:00-18:00'; l timestamp := p_at at time zone 'Europe/Berlin'; hm text := to_char(l, 'HH24:MI');
begin
  select coalesce(max(chat_mode), md), coalesce(max(chat_days), ds), coalesce(max(chat_hours), hr) into md, ds, hr
    from (select * from public.platform_settings limit 1) x;
  if md = 'online' then return true; elsif md = 'offline' then return false; end if;
  return extract(isodow from l)::int::text = any (string_to_array(ds, ','))
     and hm >= split_part(hr, '-', 1) and hm < split_part(hr, '-', 2)
     and not public.razom_bw_holiday(l::date);
end $$;

create or replace function public.razom_dm_timeout() returns integer
  language sql stable security definer set search_path = public as $$
  select coalesce((select chat_timeout_min from public.platform_settings limit 1), 15);
$$;

-- ---------- Kundennachricht ----------
-- Antwort: ai = der KI-Assistent soll antworten, notice = 'off' | 'late', wenn der Hinweis neu zu senden ist.
--   * erreichbar → der Inhaber antwortet; die KI erst nach der Wartezeit (razom_dm_due)
--   * nicht erreichbar → KI sofort, außer der Inhaber hat gerade eben selbst geschrieben
--   * hat die KI in der Nacht geantwortet und der Kunde schreibt am nächsten Arbeitstag, ist wieder der Inhaber dran
create or replace function public.razom_dm_client_msg(p_client uuid, p_id uuid, p_body text, p_order text, p_lang text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare th public.client_chat_threads; op boolean := public.razom_dm_open(); tmo int := public.razom_dm_timeout(); hot boolean; nt text; ex uuid;
begin
  insert into public.client_chat_threads (client_id) values (p_client) on conflict do nothing;
  select * into th from public.client_chat_threads where client_id = p_client for update;
  select client_id into ex from public.client_chat where id = p_id;
  if found then
    if ex <> p_client then return jsonb_build_object('ok', false, 'reason', 'id'); end if;
    return jsonb_build_object('ok', true, 'duplicate', true, 'ai', th.ai_kind is not null);
  end if;
  insert into public.client_chat (id, client_id, role, body, order_id) values (p_id, p_client, 'client', p_body, p_order);
  hot := th.last_owner_at > now() - make_interval(mins => greatest(tmo, 15));
  if op and th.ai_kind is not null and (th.ai_kind = 'off' or th.ai_since < now() - interval '12 hours') then
    th.ai_kind := null; th.waiting_since := null;
  end if;
  if not op and th.ai_kind = 'late' then th.ai_kind := 'off'; end if;
  if not op and th.ai_kind is null and not coalesce(hot, false) then th.ai_kind := 'off'; th.ai_since := now(); nt := 'off'; end if;
  if th.waiting_since < now() - interval '24 hours' then th.waiting_since := null; end if;
  update public.client_chat_threads set lang = case when p_lang in ('de', 'ru', 'uk') then p_lang else lang end,
         ai_kind = th.ai_kind, ai_since = th.ai_since, waiting_since = coalesce(th.waiting_since, now()), updated_at = now()
   where client_id = p_client;
  return jsonb_build_object('ok', true, 'ai', th.ai_kind is not null, 'notice', nt, 'open', op);
end $$;

-- Wartezeit abgelaufen: diese Kunden übernimmt jetzt der KI-Assistent (jede Zeile wird genau einmal geliefert)
create or replace function public.razom_dm_due(p_client uuid default null) returns table (client_id uuid, lang text, kind text)
  language plpgsql security definer set search_path = public as $$
declare tmo int := public.razom_dm_timeout(); k text := case when public.razom_dm_open() then 'late' else 'off' end;
begin
  if tmo <= 0 then return; end if;
  return query update public.client_chat_threads t set ai_kind = k, ai_since = now(), updated_at = now()
    where t.ai_kind is null and t.waiting_since <= now() - make_interval(mins => tmo) and t.waiting_since > now() - interval '24 hours'
      and (p_client is null or t.client_id = p_client)
    returning t.client_id, t.lang, t.ai_kind;
end $$;

-- Antwort des Inhabers: KI schweigt wieder. Liefert, ob der Kunde den Chat gerade offen hat.
create or replace function public.razom_dm_owner_msg(p_client uuid, p_body text, p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare th public.client_chat_threads;
begin
  insert into public.client_chat (client_id, role, body, order_id) values (p_client, 'owner', p_body, p_order);
  insert into public.client_chat_threads (client_id) values (p_client) on conflict do nothing;
  update public.client_chat_threads t set last_owner_at = now(), waiting_since = null, ai_kind = null, ai_since = null, updated_at = now()
   where t.client_id = p_client returning * into th;
  return jsonb_build_object('ok', true, 'lang', th.lang, 'watching', coalesce(th.seen_at > now() - interval '30 seconds', false));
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
    'msgs', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'role', x.role, 'body', x.body, 'order_id', x.order_id, 'at', x.created_at) order by x.created_at)
      from (select * from public.client_chat c where c.client_id = me order by c.created_at desc limit 100) x), '[]'::jsonb));
end $$;

create or replace function public.razom_dm_unread() returns integer
  language sql stable security definer set search_path = public as $$
  select count(*)::int from public.client_chat c join public.client_chat_threads t on t.client_id = c.client_id
   where c.client_id = auth.uid() and c.role = 'owner' and c.created_at > coalesce(t.seen_at, '-infinity');
$$;

create or replace function public.razom_dm_draft_done() returns void
  language sql security definer set search_path = public as $$
  update public.client_chat_threads set draft = null where client_id = auth.uid();
$$;

revoke all on function public.razom_dm_open(timestamptz), public.razom_dm_timeout(), public.razom_dm_client_msg(uuid, uuid, text, text, text),
  public.razom_dm_due(uuid), public.razom_dm_owner_msg(uuid, text, text), public.razom_dm_poll(), public.razom_dm_unread(), public.razom_dm_draft_done(),
  public.razom_bw_holiday(date) from public, anon, authenticated;
grant execute on function public.razom_dm_open(timestamptz), public.razom_dm_timeout(), public.razom_dm_client_msg(uuid, uuid, text, text, text),
  public.razom_dm_due(uuid), public.razom_dm_owner_msg(uuid, text, text), public.razom_bw_holiday(date) to service_role;
grant execute on function public.razom_dm_poll(), public.razom_dm_unread(), public.razom_dm_draft_done() to authenticated;

-- ---------- DSGVO: Löschung, Datenkopie, Aufbewahrung ----------
create or replace function public.razom_dm_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  delete from public.client_chat where client_id = new.id;
  delete from public.client_chat_refs where client_id = new.id;
  delete from public.client_chat_threads where client_id = new.id;
  return null;
end $$;
revoke all on function public.razom_dm_erase() from public, anon, authenticated;
drop trigger if exists profiles_t101_dm_erase on public.profiles;
create trigger profiles_t101_dm_erase after update of erased_at on public.profiles
  for each row when (new.erased_at is not null and old.erased_at is distinct from new.erased_at) execute function public.razom_dm_erase();

-- Datenkopie: bisherige Funktion bleibt unverändert (umbenannt), der Chat kommt dazu
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t82()') is null then
    alter function public.razom_my_data_export() rename to razom_my_data_export_t82;
  end if;
end $$;
revoke all on function public.razom_my_data_export_t82() from public, anon, authenticated;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t82();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,direct_chat}', public.razom_rows('client_chat', 'client_id::text = $1', auth.uid()::text, array['relayed_at']));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;

create or replace function public.razom_dm_cleanup() returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  delete from public.client_chat where created_at < now() - interval '180 days';
  get diagnostics n = row_count;
  delete from public.client_chat_refs where created_at < now() - interval '180 days';
  update public.client_chat_threads set draft = null where draft is not null and updated_at < now() - interval '7 days';
  return n;
end $$;
revoke all on function public.razom_dm_cleanup() from public, anon, authenticated;
grant execute on function public.razom_dm_cleanup() to service_role;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-dm-cleanup', '35 3 * * *', $job$ select public.razom_dm_cleanup(); $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 101: Zeitplan nicht angelegt (%).', sqlerrm; end $$;
