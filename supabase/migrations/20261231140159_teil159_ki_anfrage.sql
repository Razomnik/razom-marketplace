-- =====================================================================================================
-- RAZOM · Teil 159: KI-Aufgaben mit Schalter, Einwilligung und Limits; erste Aufgabe „intake“ = Anfrage aus Freitext
--   ai_tasks      je Aufgabe: eingeschaltet (Standard: AUS), Einwilligung nötig, Limit je Nutzer/Tag und für alle/Monat
--   ai_consents   Einwilligung je Nutzer und Aufgabe (Art. 6 Abs. 1 lit. a, Art. 9 Abs. 2 lit. a DSGVO), jederzeit widerrufbar
--   ai_usage      nur Zähler, keine Inhalte; ältere Monate werden gelöscht
-- Weitere Aufgaben tragen in ihrer eigenen Migration eine Zeile in ai_tasks ein. Die Einrichtung für Dolmetscher (Teil 148) bleibt unberührt.
-- Texte und Antworten der KI werden hier nicht gespeichert. Kann mehrmals ausgeführt werden.
-- =====================================================================================================
create table if not exists public.ai_tasks (
  kind           text primary key check (kind ~ '^[a-z_]{2,30}$'),
  enabled        boolean not null default false,
  needs_consent  boolean not null default true,
  day_limit      integer not null default 5 check (day_limit between 0 and 1000),
  month_limit    integer not null default 300 check (month_limit between 0 and 100000)
);
alter table public.ai_tasks enable row level security;
drop policy if exists ai_tasks_t159_admin on public.ai_tasks;
create policy ai_tasks_t159_admin on public.ai_tasks for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.ai_tasks from public, anon, authenticated;
grant select, update on public.ai_tasks to authenticated;
insert into public.ai_tasks (kind) values ('intake') on conflict (kind) do nothing;

create table if not exists public.ai_consents (
  user_id       uuid not null references auth.users (id) on delete cascade,
  kind          text not null references public.ai_tasks (kind) on delete cascade,
  version       text not null check (version ~ '^\d{4}-\d{2}-\d{2}$'),
  given_at      timestamptz not null default now(),
  withdrawn_at  timestamptz,
  primary key (user_id, kind)
);
alter table public.ai_consents enable row level security;
drop policy if exists ai_consents_t159_read on public.ai_consents;
create policy ai_consents_t159_read on public.ai_consents for select to authenticated using (user_id = auth.uid());
revoke all on public.ai_consents from public, anon, authenticated;
grant select on public.ai_consents to authenticated;

create table if not exists public.ai_usage (
  day      date not null,
  kind     text not null references public.ai_tasks (kind) on delete cascade,
  user_id  uuid not null references auth.users (id) on delete cascade,
  n        integer not null default 0 check (n >= 0),
  primary key (day, kind, user_id)
);
alter table public.ai_usage enable row level security;
drop policy if exists ai_usage_t159_admin on public.ai_usage;
create policy ai_usage_t159_admin on public.ai_usage for select to authenticated using (public.razom_is_admin());
revoke all on public.ai_usage from public, anon, authenticated;
grant select on public.ai_usage to authenticated;

-- Einwilligung geben (Version des Textes) oder widerrufen (null)
create or replace function public.razom_ai_consent(p_kind text, p_version text) returns boolean
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'RAZOM_AI:auth'; end if;
  if p_version is null then
    update public.ai_consents set withdrawn_at = now() where user_id = auth.uid() and kind = p_kind and withdrawn_at is null;
    return false;
  end if;
  insert into public.ai_consents (user_id, kind, version) values (auth.uid(), p_kind, p_version)
    on conflict (user_id, kind) do update set version = excluded.version, given_at = now(), withdrawn_at = null;
  return true;
end $$;
revoke all on function public.razom_ai_consent(text, text) from public, anon, authenticated;
grant execute on function public.razom_ai_consent(text, text) to authenticated;

-- 'off' | 'consent' | 'ok'. Unbekannte Aufgabe = 'off'
create or replace function public.razom_ai_gate(p_user uuid, p_kind text, p_version text) returns text
  language sql stable security definer set search_path = public as $$
  select coalesce((select case when not t.enabled then 'off' when not t.needs_consent then 'ok'
    when exists (select 1 from public.ai_consents c where c.user_id = p_user and c.kind = t.kind and c.version = p_version and c.withdrawn_at is null) then 'ok'
    else 'consent' end from public.ai_tasks t where t.kind = p_kind), 'off')
$$;
revoke all on function public.razom_ai_gate(uuid, text, text) from public, anon, authenticated;
grant execute on function public.razom_ai_gate(uuid, text, text) to service_role;

-- p_n: 1 = verbrauchen, -1 = zurückbuchen (Anbieter hat nicht geantwortet)
create or replace function public.razom_ai_take(p_user uuid, p_kind text, p_n integer) returns boolean
  language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Europe/Berlin')::date; t public.ai_tasks;
begin
  if p_user is null or p_n is null or p_n not in (1, -1) then return false; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.ai_usage', 0));   -- gleichzeitige Anfragen zählen nacheinander
  delete from public.ai_usage where day < date_trunc('month', d)::date;
  if p_n = -1 then update public.ai_usage set n = greatest(n - 1, 0) where day = d and kind = p_kind and user_id = p_user; return true; end if;
  select * into t from public.ai_tasks where kind = p_kind;
  if t.kind is null or not t.enabled
    or coalesce((select sum(n) from public.ai_usage where kind = p_kind), 0) >= t.month_limit
    or coalesce((select n from public.ai_usage where day = d and kind = p_kind and user_id = p_user), 0) >= t.day_limit then return false; end if;
  insert into public.ai_usage (day, kind, user_id, n) values (d, p_kind, p_user, 1) on conflict (day, kind, user_id) do update set n = public.ai_usage.n + 1;
  return true;
end $$;
revoke all on function public.razom_ai_take(uuid, text, integer) from public, anon, authenticated;
grant execute on function public.razom_ai_take(uuid, text, integer) to service_role;
