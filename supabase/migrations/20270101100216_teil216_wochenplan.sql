-- RAZOM · Teil 216: Arbeitszeit je Wochentag.
-- profiles.schedule_prefs bekommt den Schlüssel week = { "1": ["09:00", "18:00"], … } für die eingeschalteten Tage; from / to bleiben (früheste und späteste Zeit).
-- Ohne week gilt wie bisher from / to für alle Arbeitstage: kein Zeitplan ändert sich, keine Daten werden umgeschrieben.
-- Mehrfach ausführbar, keine neue Tabelle, Rechte und Grenzen wie in Teil 144.

create or replace function public.razom_week_ok(w jsonb) returns boolean
  language sql immutable set search_path = public as $$
  select case when jsonb_typeof(w) is distinct from 'object' then false else not exists (
    select 1 from jsonb_each(w) x where x.key !~ '^[1-7]$' or jsonb_typeof(x.value) <> 'array' or case when jsonb_typeof(x.value) = 'array' then jsonb_array_length(x.value) <> 2 end
      or coalesce(x.value ->> 0, '') !~ '^([01]\d|2[0-3]):[0-5]\d$' or coalesce(x.value ->> 1, '') !~ '^([01]\d|2[0-3]):[0-5]\d$' or (x.value ->> 0) >= (x.value ->> 1)) end
$$;
revoke all on function public.razom_week_ok(jsonb) from public, anon, authenticated;

create or replace function public.razom_schedule_set(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare v jsonb; dur integer; buf integer; days jsonb; f text := coalesce(p ->> 'from', ''); u text := coalesce(p ->> 'to', ''); hrs boolean; wk jsonb; lo text; hi text;
begin
  if auth.uid() is null or not exists (select 1 from public.profiles where id = auth.uid() and role in ('translator', 'admin')) then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p ->> 'duration', '') !~ '^\d{1,3}$' or coalesce(p ->> 'buffer', '') !~ '^\d{1,3}$' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  dur := (p ->> 'duration')::int; buf := (p ->> 'buffer')::int; hrs := coalesce(p ->> 'hours', '') = 'true';
  if dur not between 15 and 480 or buf not between 0 and 240 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select coalesce(jsonb_agg(d order by d), '[]'::jsonb) into days from (select distinct x::int d from jsonb_array_elements_text(case when jsonb_typeof(p -> 'days') = 'array' then p -> 'days' else '[]'::jsonb end) x where x ~ '^[1-7]$') q;
  if hrs and jsonb_array_length(days) = 0 then return jsonb_build_object('ok', false, 'reason', 'days'); end if;
  if f !~ '^([01]\d|2[0-3]):[0-5]\d$' or u !~ '^([01]\d|2[0-3]):[0-5]\d$' or (hrs and f >= u) then return jsonb_build_object('ok', false, 'reason', 'hours'); end if;
  -- Teil 216: eigene Zeit je Tag. Passt von/bis nicht zur gespeicherten Woche (z. B. Einrichtung mit KI), gilt die neue Zeit für alle Tage.
  select min(x.value ->> 0), max(x.value ->> 1) into lo, hi from jsonb_each(case when jsonb_typeof(p -> 'week') = 'object' and p -> 'week' <> '{}' then p -> 'week' else '{}'::jsonb end) x where jsonb_typeof(x.value) = 'array';
  select coalesce(jsonb_object_agg(d, case when lo = f and hi = u then coalesce(nullif(p -> 'week' -> d, 'null'), jsonb_build_array(f, u)) else jsonb_build_array(f, u) end), '{}'::jsonb) into wk from jsonb_array_elements_text(days) d;
  if not public.razom_week_ok(wk) then
    if hrs then return jsonb_build_object('ok', false, 'reason', 'hours'); end if;
    wk := '{}'::jsonb;
  end if;
  v := jsonb_build_object('link', coalesce(p ->> 'link', 'true') = 'true', 'duration', dur, 'buffer', buf, 'hours', hrs, 'days', days, 'from', f, 'to', u, 'week', wk);
  -- der Admin arbeitet über das Standard-Konto: beide Profile bleiben gleich
  update public.profiles set schedule_prefs = v where id = auth.uid() or (public.razom_is_admin() and id::text = public.razom_default_tr());
  return jsonb_build_object('ok', true, 'prefs', v);
end $$;

create or replace function public.profiles_b144_schedule() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.schedule_prefs is not null and (jsonb_typeof(new.schedule_prefs) <> 'object' or coalesce(new.schedule_prefs ->> 'duration', '') !~ '^\d{1,3}$'
     or coalesce(new.schedule_prefs ->> 'buffer', '') !~ '^\d{1,3}$' or jsonb_typeof(new.schedule_prefs -> 'days') is distinct from 'array'
     or coalesce(new.schedule_prefs ->> 'from', '') !~ '^([01]\d|2[0-3]):[0-5]\d$' or coalesce(new.schedule_prefs ->> 'to', '') !~ '^([01]\d|2[0-3]):[0-5]\d$'
     or not public.razom_week_ok(coalesce(new.schedule_prefs -> 'week', '{}'::jsonb))) then
    if tg_op = 'UPDATE' then new.schedule_prefs := old.schedule_prefs; else new.schedule_prefs := null; end if;
  end if;
  return new;
end $$;

-- Auskunft an Kunden unverändert: nur busy / off / free, ohne Zeiten.
create or replace function public.razom_busy_check(p_translator text, p_date text, p_time text, p_minutes integer default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare p public.profiles; s jsonb; ids text[]; d date; t0 timestamp; t1 timestamp; dur integer; buf integer; busy boolean := false; h jsonb;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p_date, '') !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(p_time, '') !~ '^([01]\d|2[0-3]):[0-5]\d' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  begin d := p_date::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'invalid'); end;
  if d < (now() at time zone 'Europe/Berlin')::date or d > (now() + interval '18 months')::date then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if not public.razom_rate_hit('busy144:' || auth.uid()::text, 60, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  select * into p from public.profiles where id::text = coalesce(nullif(p_translator, ''), public.razom_default_tr());
  if not found or coalesce(p.suspended, false) or not ((p.role = 'translator' and coalesce(p.is_verified, false)) or p.id::text = public.razom_default_tr()) then
    return jsonb_build_object('ok', false, 'reason', 'translator');
  end if;
  s := coalesce(p.schedule_prefs, '{}'::jsonb);
  h := coalesce(s -> 'week' -> (extract(isodow from d)::int)::text, jsonb_build_array(s ->> 'from', s ->> 'to'));   -- Teil 216: Zeit dieses Wochentags
  dur := coalesce((s ->> 'duration')::int, 60); buf := coalesce((s ->> 'buffer')::int, 60);
  t0 := (p_date || ' ' || left(p_time, 5))::timestamp;
  t1 := t0 + make_interval(mins => least(greatest(coalesce(nullif(p_minutes, 0), dur), 15), 1440));
  if coalesce(s ->> 'link', 'true') = 'true' then
    ids := array[p.id::text];
    if p.id::text = public.razom_default_tr() then ids := ids || array(select a.id::text from public.profiles a where a.role = 'admin'); end if;
    select exists (
      select 1 from (
        select case when coalesce(j ->> 'event_time', '') ~ '^([01]\d|2[0-3]):[0-5]\d' then public.razom_order_start(j) at time zone 'Europe/Berlin' end as a,
               case when coalesce(j ->> 'duration_minutes', '') ~ '^\d{1,4}(\.\d+)?$' and (j ->> 'duration_minutes')::numeric > 0 then (j ->> 'duration_minutes')::numeric::int else dur end as m
          from (select to_jsonb(x) - array['source_doc_base64', 'translated_doc_base64', 'ai_transcript'] j from public.orders x
                 where x.status = 'angenommen' and x.translator_id::text = any (ids)) q
         where j ->> 'service_type' is distinct from 'written_doc'
      ) b where t0 < b.a + make_interval(mins => b.m + buf) and b.a < t1 + make_interval(mins => buf)) into busy;
  end if;
  if busy then return jsonb_build_object('ok', true, 'state', 'busy'); end if;
  if (p.availability = 'away' and (p.away_until is null or p.away_until >= d))
     or (coalesce(s ->> 'hours', '') = 'true' and (not (s -> 'days') @> to_jsonb(extract(isodow from d)::int) or to_char(t0, 'HH24:MI') < h ->> 0 or t1 > (p_date || ' ' || (h ->> 1))::timestamp)) then
    return jsonb_build_object('ok', true, 'state', 'off');
  end if;
  return jsonb_build_object('ok', true, 'state', 'free');
end $$;

revoke all on function public.razom_schedule_set(jsonb) from public, anon;
grant execute on function public.razom_schedule_set(jsonb) to authenticated;
revoke all on function public.profiles_b144_schedule() from public, anon, authenticated;
revoke all on function public.razom_busy_check(text, text, text, integer) from public, anon;
grant execute on function public.razom_busy_check(text, text, text, integer) to authenticated;

notify pgrst, 'reload schema';
