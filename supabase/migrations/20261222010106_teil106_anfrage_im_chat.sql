-- =====================================================================================
-- RAZOM · Teil 106: Neue Anfrage im Chat, Beleg passend zur Anfrage, Archiv je Anfrage
--   1) Chat „+“ (Neue Anfrage): Der KI-Assistent antwortet sofort, auch während der Arbeitszeit (ai_kind = 'intake').
--      Hat der Inhaber gerade selbst geschrieben, bleibt er am Zug. Jede normale Nachricht geht wieder an den Inhaber.
--   2) order_requests: Kommentar und Chat zu jeder Anfrage, automatisch beim Anlegen gesichert (Trigger). Lesbar für den
--      Kunden selbst und den Admin – nicht für Dolmetscher. Löschung: Ende des dritten Kalenderjahres nach der Anfrage
--      (§§ 195, 199 BGB) oder sofort mit dem Konto. Enthalten in Datenkopie und Admin-Sicherung.
--   3) Belege: Kunden fordern sie nur noch zu einer Anfrage an; ob Rechnung oder Quittung, ergibt sich aus der Anfrage.
--      Der Admin kann die Art je Auftrag festlegen (orders.doc_kind, crm_order_doc_kind).
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================

-- ---------- 1. Chat „Neue Anfrage“ ----------
alter table public.client_chat_threads drop constraint if exists client_chat_threads_ai_kind_check;
alter table public.client_chat_threads add constraint client_chat_threads_ai_kind_check check (ai_kind in ('off', 'late', 'intake'));

-- wie Teil 101; neu: 'intake' endet, sobald der Kunde außerhalb von „Neue Anfrage“ schreibt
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
  if th.ai_kind = 'intake' then th.ai_kind := null; th.waiting_since := null; end if;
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

-- Direkt nach razom_dm_client_msg: der Assistent übernimmt sofort. false = der Inhaber spricht gerade mit dem Kunden.
create or replace function public.razom_dm_intake(p_client uuid) returns boolean
  language plpgsql security definer set search_path = public as $$
begin
  update public.client_chat_threads set ai_kind = 'intake', ai_since = now(), waiting_since = null, updated_at = now()
   where client_id = p_client
     and (last_owner_at is null or last_owner_at <= now() - make_interval(mins => greatest(public.razom_dm_timeout(), 15)));
  return found;
end $$;
revoke all on function public.razom_dm_intake(uuid) from public, anon, authenticated;
grant execute on function public.razom_dm_intake(uuid) to service_role;

-- ---------- 2. Archiv je Anfrage ----------
create table if not exists public.order_requests (
  order_id   text primary key,
  client_id  uuid not null references public.profiles (id) on delete cascade,
  source     text not null default '' check (char_length(source) <= 20),        -- app_ai | bot_ai | '' (Formular)
  comment    text not null default '' check (char_length(comment) <= 600),
  chat       jsonb not null default '[]'::jsonb,                                 -- [{role, body, at}]
  created_at timestamptz not null default now()
);
create index if not exists order_requests_client_idx on public.order_requests (client_id, created_at);
alter table public.order_requests enable row level security;
drop policy if exists order_requests_read on public.order_requests;
create policy order_requests_read on public.order_requests for select to authenticated using (client_id = auth.uid() or public.razom_is_admin());
revoke all on public.order_requests from anon, authenticated;
grant select on public.order_requests to authenticated;
grant all on public.order_requests to service_role;

-- Ein Fehler hier darf eine Anfrage nie verhindern
create or replace function public.orders_zz106_archive() returns trigger
  language plpgsql security definer set search_path = public as $$
declare n jsonb := to_jsonb(new); bd jsonb; uid uuid; via text; c jsonb := '[]'::jsonb; since timestamptz;
begin
  begin
    uid := nullif(n ->> 'client_id', '')::uuid;
    if uid is null or nullif(n ->> 'team_parent_id', '') is not null then return null; end if;
    bd := case when jsonb_typeof(n -> 'estimate_breakdown') = 'object' then n -> 'estimate_breakdown' else '{}'::jsonb end;
    via := coalesce(bd ->> 'via', '');
    if via = 'app_ai' then
      select greatest(max(r.created_at), now() - interval '24 hours') into since from public.order_requests r where r.client_id = uid;
      select coalesce(jsonb_agg(jsonb_build_object('role', x.role, 'body', x.body, 'at', x.created_at) order by x.created_at), '[]'::jsonb) into c
        from (select m.role, m.body, m.created_at from public.client_chat m
               where m.client_id = uid and m.role <> 'notice' and m.order_id is null
                 and m.created_at > coalesce(since, now() - interval '24 hours')
               order by m.created_at desc limit 60) x;
    elsif via = 'bot_ai' then
      select coalesce(jsonb_agg(jsonb_build_object('role', case when e.v ->> 'role' = 'user' then 'client' else 'ai' end, 'body', e.v ->> 'content', 'at', b.updated_at) order by e.i), '[]'::jsonb) into c
        from public.telegram_links l join public.bot_ai_chats b on b.telegram_id = l.telegram_id
       cross join lateral jsonb_array_elements(case when jsonb_typeof(b.messages) = 'array' then b.messages else '[]'::jsonb end) with ordinality e(v, i)
       where l.user_id = uid;
    end if;
    insert into public.order_requests (order_id, client_id, source, comment, chat)
    values (n ->> 'id', uid, left(via, 20), left(coalesce(bd ->> 'comment', ''), 600), c)
    on conflict (order_id) do nothing;
  exception when others then raise warning 'RAZOM Teil 106: Archiv zur Anfrage nicht gespeichert (%)', sqlerrm; end;
  return null;
end $$;
revoke all on function public.orders_zz106_archive() from public, anon, authenticated;
drop trigger if exists orders_zz106_archive on public.orders;
create trigger orders_zz106_archive after insert on public.orders for each row execute function public.orders_zz106_archive();

-- Konto-Löschung: Archiv weg, Kommentar auch aus dem Auftrag entfernen
create or replace function public.razom_t106_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  delete from public.order_requests where client_id = new.id;
  update public.orders set estimate_breakdown = estimate_breakdown - 'comment'
   where client_id::text = new.id::text and jsonb_typeof(estimate_breakdown) = 'object' and estimate_breakdown ? 'comment';
  return null;
end $$;
revoke all on function public.razom_t106_erase() from public, anon, authenticated;
drop trigger if exists profiles_t106_erase on public.profiles;
create trigger profiles_t106_erase after update of erased_at on public.profiles
  for each row when (new.erased_at is not null and old.erased_at is distinct from new.erased_at) execute function public.razom_t106_erase();

create or replace function public.razom_t106_cleanup() returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  delete from public.order_requests r
   where r.created_at < (date_trunc('year', now() at time zone 'Europe/Berlin') - interval '3 years') at time zone 'Europe/Berlin'
      or not exists (select 1 from public.orders o where o.id::text = r.order_id);
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.razom_t106_cleanup() from public, anon, authenticated;
grant execute on function public.razom_t106_cleanup() to service_role;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-order-requests-cleanup', '45 3 * * *', $job$ select public.razom_t106_cleanup(); $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 106: Zeitplan nicht angelegt (%).', sqlerrm; end $$;

-- ---------- 3. Beleg passend zur Anfrage ----------
alter table public.orders add column if not exists doc_kind text;
do $$ begin
  alter table public.orders add constraint orders_doc_kind_ok check (doc_kind is null or doc_kind in ('rechnung', 'quittung'));
exception when duplicate_object then null; end $$;

-- Nur der Admin legt die Art fest
create or replace function public.orders_zz106_doc_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.razom_is_admin() then
    if tg_op = 'INSERT' then new.doc_kind := null; else new.doc_kind := old.doc_kind; end if;
  end if;
  return new;
end $$;
revoke all on function public.orders_zz106_doc_guard() from public, anon, authenticated;
drop trigger if exists orders_zz106_doc_guard on public.orders;
create trigger orders_zz106_doc_guard before insert or update on public.orders for each row execute function public.orders_zz106_doc_guard();

-- Reihenfolge wie in der App (l106Kind): Admin → vorhandener Beleg → Haken „Rechnung nötig“ → Quittung
create or replace function public.razom_order_doc_kind(p_order text) returns text
  language sql stable security definer set search_path = public as $$
  select coalesce(o.doc_kind,
    (select r.kind from public.client_doc_requests r where r.order_id = o.id::text and r.kind in ('rechnung', 'quittung') and r.status <> 'abgelehnt'
      order by r.created_at desc limit 1),
    case when exists (select 1 from public.clients c where c.profile_id::text = o.client_id::text and c.needs_invoice) then 'rechnung' else 'quittung' end)
  from public.orders o where o.id::text = p_order;
$$;
revoke all on function public.razom_order_doc_kind(text) from public, anon, authenticated;
grant execute on function public.razom_order_doc_kind(text) to service_role;

create or replace function public.crm_order_doc_kind(p_order text, p_kind text) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if coalesce(p_kind, '') not in ('', 'rechnung', 'quittung') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  update public.orders set doc_kind = nullif(p_kind, '') where id::text = p_order;
  if not found then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  return jsonb_build_object('ok', true, 'kind', public.razom_order_doc_kind(p_order));
end $$;
revoke all on function public.crm_order_doc_kind(text, text) from public, anon;
grant execute on function public.crm_order_doc_kind(text, text) to authenticated;

-- wie Teil 87; neu: nur noch zu einer eigenen Anfrage, p_kind und p_period werden nicht mehr ausgewertet (alte App-Versionen senden sie)
create or replace function public.my_doc_request(p_kind text, p_order text default null, p_period text default '', p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; o record; amt numeric := 0; rid uuid; knd text; ord text := nullif(trim(coalesce(p_order, '')), '');
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  if ord is null then return jsonb_build_object('ok', false, 'reason', 'what'); end if;
  select * into o from public.orders where id::text = ord and client_id::text = auth.uid()::text;
  if not found then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  knd := public.razom_order_doc_kind(ord);
  amt := coalesce(public.razom_t87_amount(to_jsonb(o)), 0);
  -- dieselbe offene Anforderung nicht doppelt
  select id into rid from public.client_doc_requests where client_id = c.id and order_id = ord and kind = knd and status = 'offen' limit 1;
  if rid is not null then return jsonb_build_object('ok', true, 'id', rid, 'kind', knd, 'dup', true); end if;
  -- Rechnung ab 250 € braucht die Anschrift (§ 33 UStDV: darunter Kleinbetragsrechnung)
  if knd = 'rechnung' and amt >= 250
     and not (c.needs_invoice and c.billing_street <> '' and c.billing_zip <> '' and c.billing_city <> '')
     and not (c.street <> '' and c.postal_code <> '' and c.city <> '') then
    return jsonb_build_object('ok', false, 'reason', 'billing');
  end if;
  if (select count(*) from public.client_doc_requests where client_id = c.id and status = 'offen') >= 10 then
    return jsonb_build_object('ok', false, 'reason', 'too_many');
  end if;
  insert into public.client_doc_requests (client_id, profile_id, kind, order_id, note)
  values (c.id, auth.uid(), knd, ord, left(trim(coalesce(p_note, '')), 500))
  returning id into rid;
  return jsonb_build_object('ok', true, 'id', rid, 'kind', knd);
end $$;
revoke all on function public.my_doc_request(text, text, text, text) from public, anon;
grant execute on function public.my_doc_request(text, text, text, text) to authenticated;

-- ---------- Datenkopie (Art. 15/20 DSGVO) und Admin-Sicherung ----------
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t105()') is null then
    alter function public.razom_my_data_export() rename to razom_my_data_export_t105;
  end if;
  if to_regprocedure('public.razom_admin_backup_t105()') is null then
    alter function public.razom_admin_backup() rename to razom_admin_backup_t105;
  end if;
end $$;
revoke all on function public.razom_my_data_export_t105() from public, anon, authenticated;
revoke all on function public.razom_admin_backup_t105() from public, anon, authenticated;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t105();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,order_requests}', public.razom_rows('order_requests', 'client_id::text = $1', auth.uid()::text, array[]::text[]));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;
create or replace function public.razom_admin_backup() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_admin_backup_t105(); a jsonb;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  a := public.razom_rows('order_requests', 'true', '');
  r := jsonb_set(r, '{data}', (r -> 'data') || jsonb_build_object('order_requests', a));
  return jsonb_set(r, '{counts}', (r -> 'counts') || jsonb_build_object('order_requests', jsonb_array_length(a)));
end $$;
revoke all on function public.razom_admin_backup() from public, anon;
grant execute on function public.razom_admin_backup() to authenticated;
