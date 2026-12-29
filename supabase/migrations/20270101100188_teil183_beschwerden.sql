-- =====================================================================================
-- RAZOM · Teil 183: Beschwerden und Streitfälle in beide Richtungen
--   1. disputes (Fall mit case_code, Schnappschuss der Vorgeschichte beider Seiten) und dispute_entries (Texte, Nachweise, Fragen, Entscheidungen).
--      Tabellen liest nur der Admin. Beteiligte bekommen über razom_my_disputes() nur ihren Teil: Die Gegenseite sieht nie den Text des anderen.
--   2. Nachweise: privater Speicher „dispute-files“, Pfad <konto>/<fall>/<datei>; lesen nur, wer hochgeladen hat, und der Admin.
--   3. Vorübergehende Einschränkung profiles.is_temporarily_restricted + restriction_reason + restriction_until: keine neuen Anfragen und
--      Übernahmen, laufende Aufträge bleiben offen. Setzt nur der Admin; läuft von selbst ab. Eine Beschwerde schränkt niemanden automatisch ein.
--      Endgültige Sperre nur von Hand (admin_member_set).
--   4. platform_settings.disputes_on (Start: aus): erst nach Freigabe des Datenschutztextes einschalten.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
alter table public.platform_settings add column if not exists disputes_on boolean not null default false;
comment on column public.platform_settings.disputes_on is 'Teil 183: Knopf „Problem melden“ und neue Fälle; Abschnitt 10ad der Datenschutzerklärung erscheint nur, wenn eingeschaltet';

create table if not exists public.disputes (
  id            uuid primary key default gen_random_uuid(),
  case_code     text not null unique,
  order_id      text,
  opened_by     uuid references auth.users (id) on delete set null,
  opened_role   text not null check (opened_role in ('client', 'translator')),
  against_id    uuid references auth.users (id) on delete set null,
  category      text not null check (category in ('no_show', 'late', 'quality', 'conduct', 'payment', 'contact', 'data', 'other')),
  description   text not null default '',
  status        text not null default 'open' check (status in ('open', 'evidence', 'closed')),
  snapshot      jsonb not null default '{}',
  decision      text,
  decision_note text not null default '',
  decided_at    timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index if not exists disputes_t183_open on public.disputes (created_at desc) where status <> 'closed';
create index if not exists disputes_t183_by on public.disputes (opened_by);
create index if not exists disputes_t183_against on public.disputes (against_id);
create index if not exists disputes_t183_order on public.disputes (order_id);
create table if not exists public.dispute_entries (
  id          bigint generated always as identity primary key,
  dispute_id  uuid not null references public.disputes (id) on delete cascade,
  author_id   uuid references auth.users (id) on delete set null,
  author_role text not null check (author_role in ('client', 'translator', 'admin')),
  kind        text not null check (kind in ('statement', 'file', 'question', 'warning', 'restrict', 'lift', 'block', 'close')),
  to_user     uuid references auth.users (id) on delete set null,
  body        text not null default '',
  file_path   text,
  file_name   text,
  created_at  timestamptz not null default now()
);
create index if not exists dispute_entries_t183 on public.dispute_entries (dispute_id, id);
alter table public.disputes enable row level security;
alter table public.dispute_entries enable row level security;
drop policy if exists disputes_t183_admin on public.disputes;
create policy disputes_t183_admin on public.disputes for select to authenticated using (public.razom_is_admin());
drop policy if exists dispute_entries_t183_admin on public.dispute_entries;
create policy dispute_entries_t183_admin on public.dispute_entries for select to authenticated using (public.razom_is_admin());
revoke all on public.disputes, public.dispute_entries from public, anon, authenticated;
grant select on public.disputes, public.dispute_entries to authenticated;
grant all on public.disputes, public.dispute_entries to service_role;

-- ---------- Einschränkung ----------
alter table public.profiles add column if not exists is_temporarily_restricted boolean not null default false;
alter table public.profiles add column if not exists restriction_reason text;
alter table public.profiles add column if not exists restriction_until date;
create or replace function public.razom_restricted(p_uid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select p.is_temporarily_restricted and (p.restriction_until is null or p.restriction_until >= public.razom_berlin_today()) from public.profiles p where p.id = p_uid), false) $$;
revoke all on function public.razom_restricted(uuid) from public, anon, authenticated;
grant execute on function public.razom_restricted(uuid) to service_role;

create or replace function public.profiles_zz183_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then new.is_temporarily_restricted := false; new.restriction_reason := null; new.restriction_until := null;
  else new.is_temporarily_restricted := old.is_temporarily_restricted; new.restriction_reason := old.restriction_reason; new.restriction_until := old.restriction_until; end if;
  return new;
end $$;
revoke all on function public.profiles_zz183_guard() from public, anon, authenticated;
drop trigger if exists profiles_zz183_guard on public.profiles;
create trigger profiles_zz183_guard before insert or update on public.profiles for each row execute function public.profiles_zz183_guard();

-- keine neuen Anfragen, keine neuen Übernahmen; alles andere an laufenden Aufträgen bleibt möglich
create or replace function public.orders_zz183_restricted() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' and new.client_id is not null and public.razom_restricted(new.client_id::text::uuid) then raise exception 'RAZOM_RESTRICTED' using errcode = '42501'; end if;
  if new.translator_id is not null and (tg_op = 'INSERT' or new.translator_id is distinct from old.translator_id) and public.razom_restricted(new.translator_id::text::uuid) then raise exception 'RAZOM_RESTRICTED' using errcode = '42501'; end if;
  return new;
end $$;
create or replace function public.offers_zz183_restricted() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if public.razom_restricted(new.translator_id::text::uuid) and not (auth.uid() is not null and public.razom_is_admin()) then raise exception 'RAZOM_RESTRICTED' using errcode = '42501'; end if;
  return new;
end $$;
revoke all on function public.orders_zz183_restricted(), public.offers_zz183_restricted() from public, anon, authenticated;
drop trigger if exists orders_zz183_restricted on public.orders;
create trigger orders_zz183_restricted before insert or update of translator_id on public.orders for each row execute function public.orders_zz183_restricted();
drop trigger if exists offers_zz183_restricted on public.offers;
create trigger offers_zz183_restricted before insert on public.offers for each row execute function public.offers_zz183_restricted();

do $$
declare d text; a text;
begin
  d := pg_get_functiondef('public.razom_wave_ok(text, uuid)'::regprocedure);
  if position('razom_restricted' in d) = 0 then
    a := 'if o ->> ''p'' = p_translator::text then return true; end if;';
    if position(a in d) = 0 then raise exception 'Teil 183: razom_wave_ok unerwartet'; end if;
    execute replace(d, a, 'if public.razom_restricted(p_translator) then return false; end if;   -- Teil 183' || E'\n  ' || a);
  end if;
  d := pg_get_functiondef('public.razom_client_catalog()'::regprocedure);
  if position('razom_restricted' in d) = 0 then
    a := 'and not coalesce(p.suspended, false) and p.erased_at is null';
    if position(a in d) = 0 then raise exception 'Teil 183: razom_client_catalog unerwartet'; end if;
    execute replace(d, a, a || ' and not public.razom_restricted(p.id)');
  end if;
  d := pg_get_functiondef('public.razom_request_accept(text)'::regprocedure);
  if position('razom_restricted' in d) = 0 then
    a := 'select * into p from public.profiles where id = auth.uid();';
    if position(a in d) = 0 then raise exception 'Teil 183: razom_request_accept unerwartet'; end if;
    execute replace(d, a, 'if public.razom_restricted(auth.uid()) then return jsonb_build_object(''ok'', false, ''reason'', ''restricted''); end if;' || E'\n  ' || a);
  end if;
end $$;

-- ---------- Schnappschuss: nur Zahlen, keine Texte ----------
create or replace function public.razom_dispute_history(p_uid uuid) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('role', p.role, 'since', (p.created_at at time zone 'Europe/Berlin')::date,
      'orders', o.n, 'done', o.done, 'cancelled', o.off, 'returned', (select count(*) from public.translator_drops d where d.translator_id = p.id),
      'opened', (select count(*) from public.disputes x where x.opened_by = p.id), 'against', (select count(*) from public.disputes x where x.against_id = p.id),
      'warnings', (select count(*) from public.dispute_entries e where e.to_user = p.id and e.kind = 'warning'), 'restricted_before', (select count(*) from public.dispute_entries e where e.to_user = p.id and e.kind = 'restrict'))
    from public.profiles p cross join lateral (select count(*) n, count(*) filter (where x.status in ('abgeschlossen', 'bezahlt')) done, count(*) filter (where x.status = 'storniert') off
      from public.orders x where x.client_id::text = p.id::text or x.translator_id::text = p.id::text) o where p.id = p_uid $$;
revoke all on function public.razom_dispute_history(uuid) from public, anon, authenticated;

create or replace function public.razom_dispute_party(d public.disputes) returns boolean language sql stable security definer set search_path = public as $$ select auth.uid() is not null and auth.uid() in (d.opened_by, d.against_id) $$;
revoke all on function public.razom_dispute_party(public.disputes) from public, anon, authenticated;

-- ---------- Melden ----------
create or replace function public.razom_dispute_open(p_order text, p_against uuid, p_category text, p_text text) returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); p public.profiles; o public.orders; other uuid; code text; v uuid; txt text := btrim(coalesce(p_text, '')); n integer := 0; abc text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not exists (select 1 from public.platform_settings where disputes_on) then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  select * into p from public.profiles where id = me and erased_at is null;
  if p.id is null or p.role not in ('client', 'translator') then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if p_category is null or p_category not in ('no_show', 'late', 'quality', 'conduct', 'payment', 'contact', 'data', 'other') or length(txt) < 10 or length(txt) > 2000 then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if coalesce(p_order, '') <> '' then
    select * into o from public.orders where id::text = p_order and (client_id::text = me::text or translator_id::text = me::text);
    if o.id is null then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
    other := case when o.client_id::text = me::text then o.translator_id else o.client_id end;
    if other is null then return jsonb_build_object('ok', false, 'reason', 'nobody'); end if;
  else   -- aus dem Profil: Kunde über einen öffentlichen Dolmetscher, sonst nur bei gemeinsamem Auftrag
    other := p_against;
    if other is null or other = me or not (exists (select 1 from public.orders x where (x.client_id::text = me::text and x.translator_id::text = other::text) or (x.translator_id::text = me::text and x.client_id::text = other::text))
         or (p.role = 'client' and public.razom_tr_public(other))) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  end if;
  if (select role from public.profiles where id = other) = 'admin' then return jsonb_build_object('ok', false, 'reason', 'admin_party'); end if;   -- Auftrag bei RAZOM selbst: dafür gibt es den Chat
  perform pg_advisory_xact_lock(hashtext('dispute' || me::text));
  select x.case_code into code from public.disputes x where x.opened_by = me and x.against_id = other and coalesce(x.order_id, '') = coalesce(o.id::text, '') and x.status <> 'closed' limit 1;
  if code is not null then return jsonb_build_object('ok', false, 'reason', 'exists', 'case_code', code); end if;
  if (select count(*) from public.disputes where opened_by = me and created_at > now() - interval '24 hours') >= 3 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
  loop
    n := n + 1; code := 'F-' || to_char(now() at time zone 'Europe/Berlin', 'YYMM') || '-' || (select string_agg(substr(abc, 1 + floor(random() * length(abc))::integer, 1), '') from generate_series(1, 6));
    exit when not exists (select 1 from public.disputes where case_code = code) or n > 20;
  end loop;
  insert into public.disputes (case_code, order_id, opened_by, opened_role, against_id, category, description, snapshot)
    values (code, o.id::text, me, p.role, other, p_category, txt, jsonb_build_object('opened_by', public.razom_dispute_history(me), 'against', public.razom_dispute_history(other),
      'order', case when o.id is null then null else jsonb_build_object('status', o.status, 'date', o.order_date, 'time', o.event_time, 'service_type', to_jsonb(o) ->> 'service_type', 'price', to_jsonb(o) ->> 'agreed_price') end)) returning id into v;
  if o.id is not null then   -- vorhandenes Feld im Auftrag: hält die Auszahlung an und steht im Tagesplan; der Text gehört nicht dorthin, beide Seiten lesen es
    perform set_config('razom.trusted', '1', true);
    update public.orders set dispute_status = 'open', dispute_by = p.role, dispute_at = now(), dispute_note = code where id = o.id and dispute_status is distinct from 'open';
    perform set_config('razom.trusted', '', true);
  end if;
  return jsonb_build_object('ok', true, 'id', v, 'case_code', code);
end $$;

-- Stellungnahme oder Nachweis: beide Seiten, solange der Fall offen ist
create or replace function public.razom_dispute_add(p_id uuid, p_text text, p_file text default null, p_name text default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare d public.disputes; me uuid := auth.uid(); txt text := left(btrim(coalesce(p_text, '')), 2000);
begin
  select * into d from public.disputes where id = p_id for update;
  if d.id is null or not public.razom_dispute_party(d) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if d.status = 'closed' then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if p_file is null and txt = '' then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if p_file is not null and (p_file !~ ('^' || me || '/' || d.id || '/[A-Za-z0-9._-]{1,120}$')) then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if (select count(*) from public.dispute_entries where dispute_id = d.id and author_id = me) >= 20 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
  insert into public.dispute_entries (dispute_id, author_id, author_role, kind, body, file_path, file_name)
    values (d.id, me, case when me = d.opened_by then d.opened_role when d.opened_role = 'client' then 'translator' else 'client' end, case when p_file is null then 'statement' else 'file' end, txt, p_file, left(p_name, 120));
  update public.disputes set updated_at = now(), status = case when status = 'evidence' then 'open' else status end where id = d.id;
  return jsonb_build_object('ok', true);
end $$;

-- Was Beteiligte sehen: eigener Text, eigene Nachweise, Fragen und Entscheidungen an sie. Nie Text, Nachweise oder Vorgeschichte der anderen Seite.
create or replace function public.razom_my_disputes() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'case_code', d.case_code, 'order_id', d.order_id, 'category', d.category, 'status', d.status, 'created_at', d.created_at, 'mine', d.opened_by = auth.uid(),
      'description', case when d.opened_by = auth.uid() then d.description end,
      'entries', coalesce((select jsonb_agg(jsonb_build_object('kind', e.kind, 'body', e.body, 'file_name', e.file_name, 'file_path', e.file_path, 'at', e.created_at, 'me', e.author_id = auth.uid()) order by e.id)
        from public.dispute_entries e where e.dispute_id = d.id and (e.author_id = auth.uid() or e.to_user = auth.uid() or (e.kind = 'close' and e.to_user is null))), '[]'::jsonb)) order by d.status = 'closed', d.created_at desc), '[]'::jsonb)
    from public.disputes d where auth.uid() is not null and auth.uid() in (d.opened_by, d.against_id) $$;

-- ---------- Admin ----------
create or replace function public.razom_dispute_list(p_closed boolean default false) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return jsonb_build_object('ok', true, 'open', (select count(*) from public.disputes where status <> 'closed'), 'items', (select coalesce(jsonb_agg(x.j order by x.at desc), '[]'::jsonb) from (
    select d.created_at at, jsonb_build_object('id', d.id, 'case_code', d.case_code, 'order_id', d.order_id, 'category', d.category, 'status', d.status, 'created_at', d.created_at, 'opened_role', d.opened_role, 'decision', d.decision,
        'opened_name', coalesce(a.full_name, ''), 'against_name', coalesce(b.full_name, ''), 'restricted', public.razom_restricted(d.against_id), 'files', (select count(*) from public.dispute_entries e where e.dispute_id = d.id and e.kind = 'file')) j
      from public.disputes d left join public.profiles a on a.id = d.opened_by left join public.profiles b on b.id = d.against_id
     where (d.status = 'closed') = coalesce(p_closed, false) order by d.created_at desc limit 200) x));
end $$;

create or replace function public.razom_dispute_get(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare d public.disputes;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into d from public.disputes where id = p_id; if d.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  return jsonb_build_object('ok', true, 'case', to_jsonb(d),
    'people', (select jsonb_object_agg(k, jsonb_build_object('id', p.id, 'name', coalesce(p.full_name, ''), 'role', p.role, 'phone', case when p.erased_at is null then coalesce(p.phone, '') else '' end, 'email', case when p.erased_at is null and p.email !~ '\.invalid$' then p.email else '' end,
        'lang', coalesce(public.razom_person_lang(to_jsonb(p)), 'de'), 'erased', p.erased_at is not null, 'suspended', coalesce(p.suspended, false), 'restricted', public.razom_restricted(p.id), 'reason', coalesce(p.restriction_reason, ''), 'until', p.restriction_until, 'now', public.razom_dispute_history(p.id)))
      from (values ('opened_by', d.opened_by), ('against', d.against_id)) v(k, uid) join public.profiles p on p.id = v.uid),
    'entries', coalesce((select jsonb_agg(to_jsonb(e) order by e.id) from public.dispute_entries e where e.dispute_id = d.id), '[]'::jsonb),
    'earlier', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'case_code', x.case_code, 'category', x.category, 'status', x.status, 'decision', x.decision, 'created_at', x.created_at, 'about', case when x.against_id = d.against_id then 'against' else 'opened_by' end) order by x.created_at desc)
      from public.disputes x where x.id <> d.id and (x.against_id in (d.against_id, d.opened_by))), '[]'::jsonb));
end $$;

-- p_action: lift | warn | evidence | restrict | block | close. p_target: um wen es geht (nur eine der beiden Seiten).
create or replace function public.razom_dispute_decide(p_id uuid, p_action text, p_note text default '', p_target uuid default null) returns jsonb language plpgsql security definer set search_path = public as $$
declare d public.disputes; uid uuid; note text := left(btrim(coalesce(p_note, '')), 1000); r jsonb; k text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into d from public.disputes where id = p_id for update; if d.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  uid := coalesce(p_target, d.against_id);
  if p_action is null or p_action not in ('lift', 'warn', 'evidence', 'restrict', 'block', 'close') then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if d.status = 'closed' and p_action <> 'lift' then return jsonb_build_object('ok', false, 'reason', 'closed'); end if;
  if p_action <> 'close' and (uid is null or uid not in (d.opened_by, d.against_id)) then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if p_action in ('warn', 'evidence', 'restrict', 'block') and length(note) < 5 then return jsonb_build_object('ok', false, 'reason', 'note'); end if;   -- ohne Begründung keine Maßnahme
  if p_action = 'restrict' then
    if exists (select 1 from public.profiles where id = uid and (role = 'admin' or erased_at is not null)) then return jsonb_build_object('ok', false, 'reason', 'is_admin'); end if;
    update public.profiles set is_temporarily_restricted = true, restriction_reason = note, restriction_until = public.razom_berlin_today() + 14 where id = uid;
  elsif p_action = 'lift' then
    update public.profiles set is_temporarily_restricted = false, restriction_reason = null, restriction_until = null where id = uid;
  elsif p_action = 'block' then
    r := public.admin_member_set(uid, 'block', d.case_code || ': ' || note); if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  end if;
  k := case p_action when 'warn' then 'warning' when 'evidence' then 'question' else p_action end;
  insert into public.dispute_entries (dispute_id, author_id, author_role, kind, to_user, body) values (d.id, auth.uid(), 'admin', k, case when p_action = 'close' then null else uid end, note);
  update public.disputes set updated_at = now(), status = case when p_action = 'close' then 'closed' when p_action = 'evidence' then 'evidence' else status end,
         decision = case when p_action = 'close' then coalesce(decision, 'close') when p_action = 'evidence' then decision else p_action end,
         decision_note = case when p_action = 'close' and note <> '' then note else decision_note end, decided_at = case when p_action = 'close' then now() else decided_at end where id = d.id;
  if p_action = 'close' and d.order_id is not null and not exists (select 1 from public.disputes x where x.order_id = d.order_id and x.status <> 'closed') then
    update public.orders set dispute_status = 'resolved' where id::text = d.order_id and dispute_status = 'open' and dispute_note = d.case_code;
  end if;
  return jsonb_build_object('ok', true, 'action', p_action);
end $$;
revoke all on function public.razom_dispute_open(text, uuid, text, text), public.razom_dispute_add(uuid, text, text, text), public.razom_my_disputes(), public.razom_dispute_list(boolean), public.razom_dispute_get(uuid),
  public.razom_dispute_decide(uuid, text, text, uuid) from public, anon;
grant execute on function public.razom_dispute_open(text, uuid, text, text), public.razom_dispute_add(uuid, text, text, text), public.razom_my_disputes(), public.razom_dispute_list(boolean), public.razom_dispute_get(uuid),
  public.razom_dispute_decide(uuid, text, text, uuid) to authenticated;

-- ---------- Nachweise ----------
create or replace function public.razom_dispute_may(p_id text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.disputes d where d.id::text = p_id and d.status <> 'closed' and auth.uid() in (d.opened_by, d.against_id)) $$;
revoke all on function public.razom_dispute_may(text) from public, anon;
grant execute on function public.razom_dispute_may(text) to authenticated;
do $$ begin
  if to_regclass('storage.buckets') is null then return; end if;
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('dispute-files', 'dispute-files', false, 4194304, array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
    on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
  execute 'drop policy if exists "dispute-files read" on storage.objects';
  execute 'create policy "dispute-files read" on storage.objects for select to authenticated using (bucket_id = ''dispute-files'' and ((storage.foldername(name))[1] = auth.uid()::text or public.razom_is_admin()))';
  execute 'drop policy if exists "dispute-files insert" on storage.objects';
  execute 'create policy "dispute-files insert" on storage.objects for insert to authenticated with check (bucket_id = ''dispute-files'' and (storage.foldername(name))[1] = auth.uid()::text and public.razom_dispute_may((storage.foldername(name))[2]))';
  execute 'drop policy if exists "dispute-files admin delete" on storage.objects';
  execute 'create policy "dispute-files admin delete" on storage.objects for delete to authenticated using (bucket_id = ''dispute-files'' and public.razom_is_admin())';
end $$;

-- Dateien, die weg müssen: Fall gelöscht, Fall abgeschlossen und Konto gelöscht, oder hochgeladen und nie eingetragen. SQL darf Storage nicht löschen,
-- deshalb holt sich telegram-bot (retentionSweep, täglich) diese Liste und löscht über die Storage-API.
create or replace function public.razom_dispute_orphans() returns setof text language plpgsql stable security definer set search_path = public as $$
begin
  if to_regclass('storage.objects') is null then return; end if;
  return query execute $q$ select o.name::text from storage.objects o left join public.disputes d on d.id::text = split_part(o.name, '/', 2)
      left join public.profiles p on p.id::text = split_part(o.name, '/', 1)
    where o.bucket_id = 'dispute-files' and (d.id is null or (d.status = 'closed' and (p.id is null or p.erased_at is not null))
      or (o.created_at < now() - interval '1 day' and not exists (select 1 from public.dispute_entries e where e.file_path = o.name))) limit 1000 $q$;
end $$;
revoke all on function public.razom_dispute_orphans() from public, anon, authenticated;
grant execute on function public.razom_dispute_orphans() to service_role;

-- ---------- Löschung: Texte eines gelöschten Kontos, sobald der Fall abgeschlossen ist (Art. 17 Abs. 3 lit. e DSGVO); Fälle 3 Jahre nach Jahresende ----------
create or replace function public.razom_dispute_wipe(p_id uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  update public.dispute_entries e set body = '', file_name = null from public.disputes d where d.id = e.dispute_id and d.id = p_id and d.status = 'closed' and e.author_role <> 'admin'
     and (e.author_id is null or exists (select 1 from public.profiles p where p.id = e.author_id and p.erased_at is not null)) and (e.body <> '' or e.file_name is not null);
  update public.disputes d set description = '', snapshot = '{}' where d.id = p_id and d.status = 'closed' and (d.description <> '' or d.snapshot <> '{}')
     and (d.opened_by is null or exists (select 1 from public.profiles p where p.id = d.opened_by and p.erased_at is not null));
end $$;
create or replace function public.disputes_t183_closed() returns trigger language plpgsql security definer set search_path = public as $$ begin perform public.razom_dispute_wipe(new.id); return null; end $$;
drop trigger if exists disputes_t183_closed on public.disputes;
create trigger disputes_t183_closed after update of status on public.disputes for each row when (new.status = 'closed') execute function public.disputes_t183_closed();
create or replace function public.razom_t183_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin perform public.razom_dispute_wipe(d.id) from public.disputes d where d.status = 'closed' and new.id in (d.opened_by, d.against_id); return null; end $$;
drop trigger if exists razom_t183_erase on public.profiles;
create trigger razom_t183_erase after update of erased_at on public.profiles for each row when (new.erased_at is not null and old.erased_at is null) execute function public.razom_t183_erase();
revoke all on function public.razom_dispute_wipe(uuid), public.disputes_t183_closed(), public.razom_t183_erase() from public, anon, authenticated;

create or replace function public.razom_retention_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_retention_run_t167(); n integer; m integer;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  delete from public.translator_documents d using public.translator_applications a where a.user_id = d.translator_id and a.status = 'rejected' and a.decided_at < now() - interval '6 months';
  delete from public.translator_applications where status = 'rejected' and decided_at < now() - interval '6 months'; get diagnostics n = row_count;
  delete from public.disputes where status = 'closed' and date_trunc('year', decided_at) + interval '4 years' <= now(); get diagnostics m = row_count;   -- Teil 183
  return jsonb_set(r, '{deleted}', coalesce(r -> 'deleted', '{}'::jsonb) || jsonb_build_object('translator_applications', n, 'disputes', m));
end $$;

-- ---------- Auskunft ----------
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t138();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  r := jsonb_set(r, '{data,translator_application}', public.razom_rows('translator_applications', 'user_id::text = $1', auth.uid()::text, array['decided_by']));
  r := jsonb_set(r, '{data,preferences}', public.razom_rows('user_preferences', 'user_id::text = $1', auth.uid()::text));   -- Teil 182
  return jsonb_set(r, '{data,disputes}', public.razom_my_disputes());
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;

notify pgrst, 'reload schema';
