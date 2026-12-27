-- =====================================================================================================
-- RAZOM · Teil 146: Belegnummern über den Assistenten einrichten, einfaches Muster zum Jahreswechsel
--   Ohne Einrichtung bleibt es bei RE-JJJJ-001 / QU-JJJJ-001 (Teil 143): nichts wird blockiert.
--   razom_ws_numbering_state  : Stand für die App (Frage beantwortet? Angebot zum Jahreswechsel? Umstellung vorgemerkt?)
--   razom_ws_numbering_setup  : speichert RE und QU zusammen („Mit 001 beginnen“ oder eigenes Muster)
--   razom_ws_numbering_year   : 15.–31. Dezember: ab 1. Januar einfaches Muster oder beim eigenen bleiben
--   Neu im Muster: Monat in der Nummer (RE-2026-12-024) und auf Wunsch Neustart jeden Monat, nur zusammen mit Jahr und Monat.
--   Die Umstellung greift erst im neuen Jahr, vor der ersten Nummer (razom_ws_numbering_seed). Kann mehrmals ausgeführt werden.
-- =====================================================================================================

create table if not exists public.document_numbering_setup (
  owner_id     uuid primary key references auth.users (id),
  answered_at  timestamptz,
  mode         text check (mode in ('fresh', 'own', 'manual')),
  year_for     integer,                                             -- Jahr, für das die Frage zum Jahreswechsel beantwortet ist
  year_choice  text check (year_choice in ('simple', 'keep')),
  switch_year  integer,                                             -- vorgemerkt: ab diesem Jahr RE-JJJJ-001 / QU-JJJJ-001
  updated_at   timestamptz not null default now()
);
alter table public.document_numbering_setup enable row level security;
drop policy if exists document_numbering_setup_t146_read on public.document_numbering_setup;
create policy document_numbering_setup_t146_read on public.document_numbering_setup for select to authenticated using (owner_id = auth.uid());
revoke all on public.document_numbering_setup from public, anon, authenticated;
grant select on public.document_numbering_setup to authenticated;

-- Monat in der Nummer. Neustart im Monat nur, wenn Jahr und Monat in der Nummer stehen (§ 14 Abs. 4 Nr. 4 UStG)
alter table public.document_numbering add column if not exists with_month boolean not null default false;
alter table public.document_numbering add column if not exists monthly_reset boolean not null default false;
alter table public.document_numbering add column if not exists period_month integer;
alter table public.document_numbering drop constraint if exists document_numbering_month_ck;
alter table public.document_numbering add constraint document_numbering_month_ck check ((with_year or not with_month) and (not monthly_reset or (with_month and yearly_reset)));

create or replace function public.razom_ws_format(p_prefix text, p_sep text, p_year integer, p_month integer, p_digits integer, p_no integer) returns text
  language sql immutable set search_path = public as $$
  select concat_ws(p_sep, nullif(p_prefix, ''), p_year::text, lpad(p_month::text, 2, '0'), lpad(p_no::text, greatest(p_digits, length(p_no::text)), '0'));
$$;

-- Beginnt der Zähler heute neu?
create or replace function public.razom_ws_numbering_fresh(s public.document_numbering) returns boolean
  language sql stable set search_path = public as $$
  select (s.yearly_reset and s.period <> extract(year from d)) or (s.monthly_reset and s.period_month is distinct from extract(month from d)::integer) from (select public.invoice_berlin_today() d) x;
$$;

-- Nächste freie Nummer nach p_no. k = Zählerstand für invoices.series_no: je Jahr eindeutig, beim Neustart im Monat mit dem Monat davor
create or replace function public.razom_ws_numbering_next(s public.document_numbering, out nr text, out n integer, out k integer)
  language plpgsql stable security definer set search_path = public as $$
declare d date := public.invoice_berlin_today(); y integer := extract(year from d); m integer := extract(month from d);
begin
  n := case when public.razom_ws_numbering_fresh(s) then 0 else s.last_no end;
  loop
    n := n + 1; k := case when s.monthly_reset then m * 1000000 + n else n end;
    nr := public.razom_ws_format(s.prefix, s.sep, case when s.with_year then y end, case when s.with_month then m end, s.digits, n);
    exit when not public.razom_ws_nr_used(s.owner_id, s.type, nr, y, k);
  end loop;
end $$;

-- Einzige Stelle, die eine Belegnummer vergibt (Teil 143, jetzt mit Monat)
create or replace function public.razom_ws_number(p_uid uuid, p_type text, p_prefix text) returns table (nr text, y integer, n integer)
  language plpgsql security definer set search_path = public as $$
declare s public.document_numbering; x record;
begin
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || p_uid::text, 0));
  perform public.razom_ws_numbering_seed(p_uid);
  y := extract(year from public.invoice_berlin_today())::integer;
  select * into s from public.document_numbering where owner_id = p_uid and type = p_type for update;
  select * into x from public.razom_ws_numbering_next(s);
  nr := x.nr; n := x.k;
  update public.document_numbering set last_no = x.n, floor_no = x.n, period = y, period_month = extract(month from public.invoice_berlin_today()), updated_at = now() where owner_id = p_uid and type = p_type;
  return next;
end $$;

create or replace function public.razom_ws_numbering() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); d date := public.invoice_berlin_today(); s public.document_numbering; r jsonb := '[]'; z boolean; x record;
begin
  if uid is null then raise exception 'RAZOM_WS:auth'; end if;
  if not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  perform public.razom_ws_numbering_seed(uid);
  for s in select * from public.document_numbering where owner_id = uid order by array_position(array['RE', 'QU', 'REQ', 'ST', 'MA'], type) loop
    z := public.razom_ws_numbering_fresh(s); select * into x from public.razom_ws_numbering_next(s);
    r := r || jsonb_build_object('type', s.type, 'prefix', s.prefix, 'sep', s.sep, 'with_year', s.with_year, 'with_month', s.with_month, 'digits', s.digits, 'yearly_reset', s.yearly_reset, 'monthly_reset', s.monthly_reset,
      'last_no', case when z then 0 else s.last_no end, 'floor_no', case when z then 0 else s.floor_no end, 'year', extract(year from d)::integer, 'month', extract(month from d)::integer, 'next', x.nr);
  end loop;
  return r;
end $$;

-- Wer schon ein eigenes Muster oder eine Startnummer hat, wird nicht noch einmal gefragt
insert into public.document_numbering_setup (owner_id, answered_at, mode)
select distinct owner_id, now(), 'manual' from public.document_numbering
 where last_no > floor_no or prefix <> type or sep <> '-' or digits <> 3 or not with_year or not yearly_reset
on conflict (owner_id) do nothing;

-- Teil 143 + vorgemerkte Umstellung. Jede Vergabe und jede Anzeige läuft zuerst hier durch.
create or replace function public.razom_ws_numbering_seed(p_uid uuid) returns void
  language plpgsql security definer set search_path = public as $$
declare y integer := extract(year from public.invoice_berlin_today())::integer; pf text; nx integer; fl integer; qn integer; qf integer; have boolean;
begin
  if (select count(*) from public.document_numbering where owner_id = p_uid) < 5 then
    select prefix, next_no - 1 into pf, nx from public.invoice_series where issuer_id = p_uid and year = y;
    if pf is null then select prefix into pf from public.invoice_series where issuer_id = p_uid and year < y order by year desc limit 1; end if;
    pf := coalesce(nullif(pf, ''), public.razom_ws_seller(p_uid) ->> 'invoice_prefix', 'RE');
    pf := btrim(pf, '-'); if lower(pf) in ('', 'qu', 'req', 'st', 'ma') then pf := 'RE'; end if;
    select max(series_no) into fl from public.invoices where issuer_id = p_uid and series_year = y;
    select next_no - 1 into qn from public.document_series where owner_id = p_uid and type = 'QU' and year = y;
    have := exists (select 1 from public.documents where owner_id = p_uid and type = 'QU' and number like 'QU-' || y || '-%');
    qf := case when have then coalesce(qn, 0) else 0 end;
    insert into public.document_numbering (owner_id, type, prefix, period, last_no, floor_no)
    select p_uid, t, case when t = 'RE' then pf else t end, y,
           case t when 'RE' then greatest(coalesce(nx, 0), coalesce(fl, 0)) when 'QU' then coalesce(qn, 0) else 0 end,
           case t when 'RE' then coalesce(fl, 0) when 'QU' then qf else 0 end
      from unnest(array['RE', 'QU', 'REQ', 'ST', 'MA']) t
    on conflict do nothing;
  end if;
  update public.document_numbering_setup set switch_year = null, updated_at = now() where owner_id = p_uid and switch_year <= y;
  if found then
    update public.document_numbering set prefix = type, sep = '-', with_year = true, digits = 3, yearly_reset = true, with_month = false, monthly_reset = false, last_no = 0, floor_no = 0, period = y, updated_at = now()
     where owner_id = p_uid and type in ('RE', 'QU');
  end if;
end $$;

-- Eine Belegart prüfen und speichern (ohne Vergleich der Kürzel, den macht razom_ws_numbering_uniq)
create or replace function public.razom_ws_numbering_put(p_uid uuid, p jsonb) returns void
  language plpgsql security definer set search_path = public as $$
declare y integer := extract(year from public.invoice_berlin_today())::integer; s public.document_numbering; pf text := btrim(coalesce(p ->> 'prefix', '')); f integer; l integer; wy boolean; yr boolean; wm boolean; mr boolean;
begin
  select * into s from public.document_numbering where owner_id = p_uid and type = p ->> 'type' for update;
  if not found then raise exception 'RAZOM_WS:type'; end if;
  if pf !~ '^([A-Za-z0-9]([A-Za-z0-9-]{0,8}[A-Za-z0-9])?)?$' then raise exception 'RAZOM_WS:prefix'; end if;
  if coalesce(p ->> 'sep', '') not in ('-', '/') or coalesce(p ->> 'digits', '') !~ '^[2-6]$' or coalesce(p ->> 'last_no', '') !~ '^\d{1,6}$' then raise exception 'RAZOM_WS:number'; end if;
  wy := coalesce((p ->> 'with_year')::boolean, true); yr := coalesce((p ->> 'yearly_reset')::boolean, wy);
  wm := coalesce((p ->> 'with_month')::boolean, s.with_month and wy); mr := coalesce((p ->> 'monthly_reset')::boolean, s.monthly_reset and wm and yr);
  if (yr or wm) and not wy then raise exception 'RAZOM_WS:reset_year'; end if;
  if mr and not (wm and yr) then raise exception 'RAZOM_WS:reset_month'; end if;
  f := case when public.razom_ws_numbering_fresh(s) then 0 else s.floor_no end; l := (p ->> 'last_no')::integer;
  if l < f then raise exception 'RAZOM_WS:number_back'; end if;
  update public.document_numbering set prefix = pf, sep = p ->> 'sep', with_year = wy, digits = (p ->> 'digits')::integer, yearly_reset = yr, with_month = wm, monthly_reset = mr, last_no = l, floor_no = f, period = y, period_month = extract(month from public.invoice_berlin_today()), updated_at = now()
   where owner_id = p_uid and type = s.type;
end $$;

-- Kein Kürzel doppelt; RE und QU bleiben frei, solange die Umstellung vorgemerkt ist
create or replace function public.razom_ws_numbering_uniq(p_uid uuid) returns void
  language plpgsql stable security definer set search_path = public as $$
begin
  if exists (select 1 from public.document_numbering where owner_id = p_uid group by lower(prefix) having count(*) > 1)
     or (exists (select 1 from public.document_numbering_setup where owner_id = p_uid and switch_year is not null)
         and exists (select 1 from public.document_numbering where owner_id = p_uid and type not in ('RE', 'QU') and lower(prefix) in ('re', 'qu'))) then
    raise exception 'RAZOM_WS:prefix_taken';
  end if;
end $$;

-- Anmeldung, Rolle, Sperre und Zeilen: gemeinsamer Anfang aller Änderungen
create or replace function public.razom_ws_numbering_begin() returns uuid
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'RAZOM_WS:auth'; end if;
  if not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || uid::text, 0));
  perform public.razom_ws_numbering_seed(uid);
  return uid;
end $$;

create or replace function public.razom_ws_numbering_set(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := public.razom_ws_numbering_begin();
begin
  perform public.razom_ws_numbering_put(uid, p);
  perform public.razom_ws_numbering_uniq(uid);
  insert into public.document_numbering_setup (owner_id, answered_at, mode) values (uid, now(), 'manual')
  on conflict (owner_id) do update set answered_at = now(), mode = 'manual', updated_at = now() where document_numbering_setup.answered_at is null;
  return public.razom_ws_numbering();
end $$;

create or replace function public.razom_ws_numbering_state() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare rows jsonb := public.razom_ws_numbering(); uid uuid := auth.uid(); d date := public.invoice_berlin_today(); y integer := extract(year from d)::integer; s public.document_numbering_setup;
begin
  select * into s from public.document_numbering_setup where owner_id = uid;
  return jsonb_build_object('rows', rows, 'year', y, 'month', extract(month from d)::integer, 'answered', s.answered_at is not null, 'switch_year', s.switch_year,
    'offer', to_char(d, 'MMDD') >= '1215' and s.year_for is distinct from y + 1
             and exists (select 1 from public.document_numbering where owner_id = uid and type in ('RE', 'QU')
                          and (prefix <> type or sep <> '-' or not with_year or digits <> 3 or not yearly_reset or with_month)));
end $$;

create or replace function public.razom_ws_numbering_setup(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := public.razom_ws_numbering_begin(); m text := coalesce(p ->> 'mode', ''); x jsonb;
begin
  if m = 'fresh' then      -- was RAZOM schon vergeben hat, bleibt stehen
    update public.document_numbering set prefix = type, sep = '-', with_year = true, digits = 3, yearly_reset = true, with_month = false, monthly_reset = false, last_no = 0, updated_at = now()
     where owner_id = uid and type in ('RE', 'QU') and floor_no = 0;
  elsif m = 'own' and jsonb_typeof(p -> 'items') = 'array' and jsonb_array_length(p -> 'items') between 1 and 2 then
    for x in select * from jsonb_array_elements(p -> 'items') loop
      if coalesce(x ->> 'type', '') not in ('RE', 'QU') then raise exception 'RAZOM_WS:type'; end if;
      perform public.razom_ws_numbering_put(uid, x);
    end loop;
  else raise exception 'RAZOM_WS:type'; end if;
  perform public.razom_ws_numbering_uniq(uid);
  insert into public.document_numbering_setup (owner_id, answered_at, mode) values (uid, now(), m)
  on conflict (owner_id) do update set answered_at = now(), mode = excluded.mode, updated_at = now();
  return public.razom_ws_numbering_state();
end $$;

create or replace function public.razom_ws_numbering_year(p_choice text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := public.razom_ws_numbering_begin(); d date := public.invoice_berlin_today(); y integer := extract(year from d)::integer;
begin
  if coalesce(p_choice, '') not in ('simple', 'keep') then raise exception 'RAZOM_WS:type'; end if;
  -- Zurücknehmen geht jederzeit, solange die Umstellung noch vorgemerkt ist
  if to_char(d, 'MMDD') < '1215' and not (p_choice = 'keep' and exists (select 1 from public.document_numbering_setup where owner_id = uid and switch_year is not null)) then raise exception 'RAZOM_WS:window'; end if;
  insert into public.document_numbering_setup (owner_id, year_for, year_choice, switch_year) values (uid, y + 1, p_choice, case when p_choice = 'simple' then y + 1 end)
  on conflict (owner_id) do update set year_for = excluded.year_for, year_choice = excluded.year_choice, switch_year = excluded.switch_year, updated_at = now();
  perform public.razom_ws_numbering_uniq(uid);
  return public.razom_ws_numbering_state();
end $$;

do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('razom_ws_format', 'razom_ws_numbering_fresh', 'razom_ws_numbering_next', 'razom_ws_number', 'razom_ws_numbering', 'razom_ws_numbering_seed', 'razom_ws_numbering_put', 'razom_ws_numbering_uniq', 'razom_ws_numbering_begin', 'razom_ws_numbering_set',
                                                         'razom_ws_numbering_state', 'razom_ws_numbering_setup', 'razom_ws_numbering_year') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.razom_ws_numbering(), public.razom_ws_numbering_set(jsonb), public.razom_ws_numbering_state(), public.razom_ws_numbering_setup(jsonb), public.razom_ws_numbering_year(text) to authenticated;

notify pgrst, 'reload schema';
