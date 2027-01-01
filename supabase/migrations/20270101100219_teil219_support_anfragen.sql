-- RAZOM · Teil 219: Anfragen aus „Support und Meldungen“ kommen beim Admin an, die Antwort kommt zurück.
-- Bisher: Die App schrieb in support_tickets (Tabelle aus der Anfangszeit). Dort fehlen Spalten, die sie mitschickt (opener_id, updated_at …),
-- darum hat der Server jede Anfrage abgelehnt und sie blieb nur auf dem Gerät. Neu: support_requests, Schreiben nur über RPC.
-- Ältere Anfragen: support_tickets wird übernommen (Kopie, das Original bleibt), die vom Gerät schickt die App beim nächsten Öffnen nach.
-- Diese Migration löscht nichts und verschickt nichts.

create table if not exists public.support_requests (
  id          uuid primary key,
  number      text not null unique,
  user_id     uuid references auth.users (id) on delete cascade,
  role        text not null default 'translator' check (role in ('client', 'translator')),
  ticket_type text not null default 'app',
  category    text not null default 'other',
  order_id    text,
  status      text not null default 'open' check (status in ('open', 'in_progress', 'resolved')),
  -- [{ id, role: client | translator | admin, text, ts }], höchstens 200
  messages    jsonb not null default '[]' check (jsonb_typeof(messages) = 'array' and length(messages::text) <= 500000),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  resolved_at timestamptz,
  seen_at     timestamptz,           -- die Person hat den Stand zuletzt gesehen
  told_admin_at timestamptz,         -- Telegram-Hinweis an den Admin
  told_user_at  timestamptz          -- Telegram-Hinweis „RAZOM hat geantwortet“
);
create index if not exists support_requests_user on public.support_requests (user_id);
create index if not exists support_requests_open on public.support_requests (updated_at) where status <> 'resolved';
create sequence if not exists public.support_requests_no;
revoke all on sequence public.support_requests_no from public, anon, authenticated;
alter table public.support_requests enable row level security;
revoke all on public.support_requests from public, anon, authenticated;
grant select on public.support_requests to authenticated;
grant all on public.support_requests to service_role;
drop policy if exists support_requests_t219_read on public.support_requests;
create policy support_requests_t219_read on public.support_requests for select to authenticated using (user_id = auth.uid() or public.razom_is_admin());

create or replace function public.razom_support_no() returns text
  language sql volatile security definer set search_path = public as $$
  select 'TKT-' || extract(year from now() at time zone 'Europe/Berlin')::int || '-' || lpad(nextval('public.support_requests_no')::text, 4, '0') $$;

create or replace function public.razom_support_row(g public.support_requests) returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', g.id, 'ticket_number', g.number, 'opener_id', g.user_id, 'opener_role', g.role, 'ticket_type', g.ticket_type, 'category', g.category, 'order_id', coalesce(g.order_id, ''),
    'status', g.status, 'messages', g.messages, 'created_at', g.created_at, 'updated_at', g.updated_at, 'resolved_at', g.resolved_at,
    'waiting', g.status <> 'resolved' and coalesce(g.messages -> -1 ->> 'role', '') <> 'admin',
    'unread', coalesce(g.messages -> -1 ->> 'role', '') = 'admin' and g.updated_at > coalesce(g.seen_at, '-infinity')) $$;

-- ---------- Person: senden (auch nachreichen) und lesen ----------
-- p: { id, ticket_type, category, order_id, created_at, messages: [{ id, text, ts }] }. Was es schon gibt (gleiche id), bleibt; der Aufruf darf wiederholt werden.
create or replace function public.razom_support_send(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); v_role text; v_id uuid; g public.support_requests; m jsonb; add jsonb := '[]'; tx text; at timestamptz; oid text; v_new boolean;
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select role into v_role from public.profiles where id = me and erased_at is null;
  if coalesce(v_role, '') not in ('client', 'translator') then return jsonb_build_object('ok', false, 'reason', 'role'); end if;
  if p is null or jsonb_typeof(p) <> 'object' or jsonb_typeof(p -> 'messages') is distinct from 'array' or jsonb_array_length(p -> 'messages') > 200 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  begin v_id := (p ->> 'id')::uuid; exception when others then v_id := null; end;
  if v_id is null or coalesce(p ->> 'ticket_type', '') !~ '^[a-z_]{2,20}$' or coalesce(p ->> 'category', '') !~ '^[a-z_]{2,30}$' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  perform pg_advisory_xact_lock(hashtext('support:' || v_id::text));
  select * into g from public.support_requests where id = v_id for update;
  v_new := g.id is null;
  if not v_new and g.user_id is distinct from me then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  for m in select value from jsonb_array_elements(p -> 'messages') loop
    tx := left(btrim(coalesce(m ->> 'text', '')), 1000);
    continue when tx = '' or coalesce(m ->> 'id', '') !~ '^[A-Za-z0-9-]{6,60}$' or (coalesce(g.messages, '[]') || add) @> jsonb_build_array(jsonb_build_object('id', m ->> 'id'));
    begin at := least(now(), greatest(timestamptz '2026-01-01', (m ->> 'ts')::timestamptz)); exception when others then at := now(); end;
    add := add || jsonb_build_object('id', m ->> 'id', 'role', v_role, 'text', tx, 'ts', at);
  end loop;
  if add = '[]' then
    if v_new then return jsonb_build_object('ok', false, 'reason', 'empty'); end if;
    return jsonb_build_object('ok', true, 'item', public.razom_support_row(g));
  end if;
  if not public.razom_rate_hit('support:' || me::text, 60, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  if v_new then
    oid := nullif(left(coalesce(p ->> 'order_id', ''), 80), '');
    if oid is not null and not public.razom_order_party(oid) then oid := null; end if;
    begin at := least(now(), greatest(timestamptz '2026-01-01', (p ->> 'created_at')::timestamptz)); exception when others then at := now(); end;
    insert into public.support_requests (id, number, user_id, role, ticket_type, category, order_id, messages, created_at)
      values (v_id, public.razom_support_no(), me, v_role, p ->> 'ticket_type', p ->> 'category', oid, add, at) returning * into g;
  else
    if jsonb_array_length(g.messages) + jsonb_array_length(add) > 200 then return jsonb_build_object('ok', false, 'reason', 'long'); end if;
    update public.support_requests set messages = messages || add, updated_at = now(), seen_at = now(), told_admin_at = null, resolved_at = null,
      status = case when status = 'resolved' then 'open' else status end where id = v_id returning * into g;
  end if;
  return jsonb_build_object('ok', true, 'item', public.razom_support_row(g));
end $$;

create or replace function public.razom_support_mine() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('ok', auth.uid() is not null, 'items', coalesce((select jsonb_agg(public.razom_support_row(g) order by g.updated_at desc) from public.support_requests g where g.user_id = auth.uid()), '[]')) $$;

create or replace function public.razom_support_seen(p_id uuid) returns void
  language sql volatile security definer set search_path = public as $$
  update public.support_requests set seen_at = now() where id = p_id and user_id = auth.uid() $$;

-- ---------- Admin: Liste (Wartende zuerst, die ältesten oben), Antwort, Stand ----------
create or replace function public.razom_support_list(p_done boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return jsonb_build_object('ok', true,
    'waiting', (select count(*) from public.support_requests where status <> 'resolved' and coalesce(messages -> -1 ->> 'role', '') <> 'admin'),
    'items', coalesce((select jsonb_agg(x.j order by x.w desc, x.s) from (
      select public.razom_support_row(g) || jsonb_build_object('name', case when p.erased_at is null then coalesce(p.full_name, '') else '' end) as j,
             (g.status <> 'resolved' and coalesce(g.messages -> -1 ->> 'role', '') <> 'admin')::int as w,
             extract(epoch from g.updated_at) * case when p_done then -1 else 1 end as s
        from public.support_requests g left join public.profiles p on p.id = g.user_id
       where (g.status = 'resolved') = coalesce(p_done, false) order by g.updated_at desc limit 200) x), '[]'));
end $$;

create or replace function public.razom_support_answer(p_id uuid, p_text text default '', p_status text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare g public.support_requests; tx text := left(btrim(coalesce(p_text, '')), 2000); st text := coalesce(p_status, '');
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if st not in ('', 'in_progress', 'resolved') or (tx = '' and st = '') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select * into g from public.support_requests where id = p_id for update;
  if g.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  update public.support_requests set
    messages = messages || case when tx = '' then '[]'::jsonb else jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'role', 'admin', 'text', tx, 'ts', now())) end,
    status = case when st <> '' then st when g.status = 'open' then 'in_progress' else g.status end,
    resolved_at = case st when 'resolved' then now() when 'in_progress' then null else g.resolved_at end,
    updated_at = now(), told_admin_at = coalesce(told_admin_at, now()), told_user_at = case when tx = '' then told_user_at else null end
    where id = p_id returning * into g;
  return jsonb_build_object('ok', true, 'item', public.razom_support_row(g));
end $$;

-- ---------- Bot: was ist zu melden? Nur Anzahl und Nummern, nie der Text. Der Aufruf merkt sich, was er ausgegeben hat. ----------
create or replace function public.razom_support_due() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n integer; a jsonb;
begin
  with u as (update public.support_requests set told_admin_at = now() where told_admin_at is null and status <> 'resolved' returning 1) select count(*) into n from u;
  with u as (update public.support_requests g set told_user_at = now() where told_user_at is null and user_id is not null and coalesce(messages -> -1 ->> 'role', '') = 'admin'
               and updated_at > coalesce(seen_at, '-infinity') returning g.user_id, g.number)
    select coalesce(jsonb_agg(jsonb_build_object('user_id', user_id, 'number', number)), '[]') into a from u;
  return jsonb_build_object('fresh', n, 'answers', a);
end $$;

revoke all on function public.razom_support_no(), public.razom_support_row(public.support_requests), public.razom_support_send(jsonb), public.razom_support_mine(), public.razom_support_seen(uuid),
  public.razom_support_list(boolean), public.razom_support_answer(uuid, text, text), public.razom_support_due() from public, anon, authenticated;
grant execute on function public.razom_support_send(jsonb), public.razom_support_mine(), public.razom_support_seen(uuid), public.razom_support_list(boolean), public.razom_support_answer(uuid, text, text) to authenticated;
grant execute on function public.razom_support_due() to service_role;

-- ---------- Alte Tabelle übernehmen (ihre Spalten sind nicht dokumentiert, darum über to_jsonb) ----------
do $$
declare r record; j jsonb; m jsonb; ms jsonb; uid uuid; k text; n integer := 0; w integer := 0; v_role text; st text;
begin
  if to_regclass('public.support_tickets') is null then return; end if;
  for r in execute 'select to_jsonb(s) as j from public.support_tickets s' loop
    j := r.j; uid := null; v_role := null; n := n + 1;
    foreach k in array '{opener_id,user_id,creator_id,created_by,profile_id,author_id,client_id,translator_id}'::text[] loop
      if uid is null and coalesce(j ->> k, '') ~ '^[0-9a-f-]{36}$' then select id into uid from auth.users where id = (j ->> k)::uuid; end if;
    end loop;
    select case when role = 'client' then 'client' else 'translator' end into v_role from public.profiles where id = uid; v_role := coalesce(v_role, 'translator');
    ms := case when jsonb_typeof(j -> 'messages') = 'array' then j -> 'messages' when jsonb_typeof(j -> 'messages') = 'string' and (j ->> 'messages') ~ '^\s*\[' then (j ->> 'messages')::jsonb else '[]'::jsonb end;
    select coalesce(jsonb_agg(jsonb_build_object('id', coalesce(nullif(x ->> 'id', ''), gen_random_uuid()::text), 'role', case when x ->> 'role' = 'admin' then 'admin' else v_role end,
             'text', left(coalesce(x ->> 'text', x ->> 'body', x ->> 'content', ''), 1000), 'ts', coalesce(x ->> 'ts', x ->> 'created_at', j ->> 'created_at'))), '[]')
      into m from jsonb_array_elements(ms) x where jsonb_typeof(x) = 'object' and coalesce(x ->> 'text', x ->> 'body', x ->> 'content', '') <> '';
    if coalesce(j ->> 'subject', '') <> '' then m := jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'role', v_role, 'text', left(j ->> 'subject', 1000), 'ts', j ->> 'created_at')) || m; end if;
    st := case when j ->> 'status' in ('resolved', 'closed', 'done') then 'resolved' when j ->> 'status' = 'in_progress' then 'in_progress' else 'open' end;
    if st <> 'resolved' and coalesce(m -> -1 ->> 'role', '') <> 'admin' then w := w + 1; end if;
    insert into public.support_requests (id, number, user_id, role, ticket_type, category, order_id, status, messages, created_at, updated_at, resolved_at, told_admin_at, told_user_at)
      select (j ->> 'id')::uuid, public.razom_support_no(), uid, v_role, coalesce(nullif(j ->> 'ticket_type', ''), 'app'), coalesce(nullif(j ->> 'category', ''), 'other'), nullif(j ->> 'order_id', ''), st, m,
             coalesce((j ->> 'created_at')::timestamptz, now()), coalesce((j ->> 'created_at')::timestamptz, now()), (j ->> 'resolved_at')::timestamptz, now(), now()
      where not exists (select 1 from public.support_requests where id = (j ->> 'id')::uuid);
  end loop;
  raise notice 'RAZOM Teil 219: alte Anfragen in support_tickets: %, davon ohne Antwort: %', n, w;
end $$;

-- ---------- Konto gelöscht: Anfragen gehen mit, die Bestätigung (Teil 217) nennt ihre Zahl ----------
create or replace function public.profiles_zz219_erased() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then delete from public.support_requests where user_id = new.id; end if;
  return null;
end $$;
revoke all on function public.profiles_zz219_erased() from public, anon, authenticated;
drop trigger if exists profiles_zz219_erased on public.profiles;
create trigger profiles_zz219_erased after update on public.profiles for each row execute function public.profiles_zz219_erased();

create or replace function public.razom_erase_with_receipt(p_uid uuid, p_source text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; v_role text; s text := p_uid::text; n_docs integer; n_sup integer; n integer; del jsonb := '[]'; kept jsonb := '[]'; files jsonb := '[]'; rec public.erasure_receipts;
begin
  select role into v_role from public.profiles where id = p_uid and erased_at is null for update;
  if v_role is null then return public.razom_erase_profile(p_uid, p_source); end if;
  select count(*) into n_docs from public.translator_documents where translator_id = p_uid;
  select count(*) into n_sup from public.support_requests where user_id = p_uid;   -- Teil 219
  r := public.razom_erase_profile(p_uid, p_source);
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;

  del := jsonb_build_array(jsonb_build_object('k', 'profile'), jsonb_build_object('k', 'settings'), jsonb_build_object('k', 'login'));
  if v_role = 'translator' then
    del := del || jsonb_build_array(jsonb_build_object('k', 'bank'), jsonb_build_object('k', 'work'));
    if n_docs > 0 then del := del || jsonb_build_object('k', 'docs', 'n', n_docs); end if;
  end if;
  if (r ->> 'orders_anonymised')::int > 0 then del := del || jsonb_build_object('k', 'requests', 'n', (r ->> 'orders_anonymised')::int); end if;
  if (r ->> 'messages_cleared')::int > 0 then del := del || jsonb_build_object('k', 'messages', 'n', (r ->> 'messages_cleared')::int); end if;

  if n_sup > 0 then del := del || jsonb_build_object('k', 'support', 'n', n_sup); end if;

  select count(*) into n from public.orders where client_id::text = s or translator_id::text = s;
  if n > 0 then kept := kept || jsonb_build_object('k', 'orders', 'n', n); end if;
  select (select count(*) from public.invoices i where i.issuer_id::text = s or to_jsonb(i) ->> 'buyer_id' = s)
       + (select count(*) from public.documents d where d.owner_id::text = s or exists (select 1 from public.orders o where o.id::text = to_jsonb(d) ->> 'order_id' and o.client_id::text = s)) into n;
  if n > 0 then kept := kept || jsonb_build_object('k', 'invoices', 'n', n); end if;
  select (select count(*) from public.order_payments p where p.owner_id::text = s or exists (select 1 from public.orders o where o.id::text = to_jsonb(p) ->> 'order_id' and o.client_id::text = s))
       + (select count(*) from public.expenses e where e.user_id::text = s) + (select count(*) from public.client_balance_log b where b.profile_id::text = s) into n;
  if n > 0 then kept := kept || jsonb_build_object('k', 'payments', 'n', n); end if;
  if exists (select 1 from public.translator_tax_data where translator_id = p_uid) then kept := kept || jsonb_build_object('k', 'tax'); end if;
  select count(*) into n from public.disputes where s in (opened_by::text, against_id::text);
  if n > 0 then kept := kept || jsonb_build_object('k', 'disputes', 'n', n); end if;
  kept := kept || jsonb_build_object('k', 'log');

  if to_regclass('storage.objects') is not null then
    begin execute 'select coalesce(jsonb_agg(name), ''[]''::jsonb) from storage.objects where bucket_id = ''translator-docs'' and split_part(name, ''/'', 1) = $1' into files using s;
    exception when others then files := '[]'; end;
  end if;
  insert into public.erasure_receipts (account_code, role, source, deleted, kept, files_due)
    values (public.razom_account_code(p_uid), v_role, p_source, del, kept, files) returning * into rec;
  return r || jsonb_build_object('receipt', jsonb_build_object('account_code', rec.account_code, 'role', rec.role, 'source', rec.source, 'erased_at', rec.erased_at, 'deleted', rec.deleted, 'kept', rec.kept));
end $$;
revoke all on function public.razom_erase_with_receipt(uuid, text) from public, anon, authenticated;

-- ---------- Datenkopie (Art. 15 DSGVO) mit den eigenen Anfragen ----------
do $$ begin
  if to_regprocedure('public.razom_settings_export_t167()') is null then alter function public.razom_settings_export() rename to razom_settings_export_t167; end if;
end $$;
revoke all on function public.razom_settings_export_t167() from public, anon, authenticated;
create or replace function public.razom_settings_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_settings_export_t167();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,support_requests}', public.razom_rows('support_requests', 'user_id::text = $1', auth.uid()::text));
end $$;
revoke all on function public.razom_settings_export() from public, anon;
grant execute on function public.razom_settings_export() to authenticated;

notify pgrst, 'reload schema';
