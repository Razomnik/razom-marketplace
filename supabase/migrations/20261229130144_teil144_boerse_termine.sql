-- RAZOM · Teil 144: Persönliche Anfragen und Auftragsbörse getrennt, Verfügbarkeit nach Zeitplan
-- Läuft beim Merge automatisch (supabase-migrate.yml). Mehrfach ausführbar. Baut auf Teil 136, 138 und 140 auf.
--   1. orders.direct_request = persönliche Anfrage an genau einen Dolmetscher (ausgewählt oder „Auftrag wiederholen“).
--      Solange sie offen ist, sieht sie nur dieser Dolmetscher. Alles andere ist allgemein und gehört in die Börse.
--   2. razom_request_accept / _decline / _release: annehmen, höflich ablehnen (auf Wunsch weiter in die Börse), Kunde gibt selbst frei.
--   3. Weitergegebene Anfragen mit Angaben zur Gesundheit (Art. 9 DSGVO): Beschreibung, Art und Straße bleiben in der Börse verborgen,
--      denn die Einwilligung gilt nur für die Person, die den Termin übernimmt.
--   4. profiles.schedule_prefs + razom_schedule_set: bestätigte Aufträge, Standarddauer, Puffer, Arbeitstage und -zeiten.
--   5. razom_busy_check: sagt nur „busy“, „off“ oder „free“, nie etwas über andere Termine.

-- ---------- 1. Spalten und Wächter ----------
alter table public.orders add column if not exists direct_request boolean;
alter table public.orders add column if not exists passed_on_at timestamptz;
alter table public.orders add column if not exists declined_by jsonb;
alter table public.profiles add column if not exists schedule_prefs jsonb;

comment on column public.orders.direct_request is 'Teil 144: persönliche Anfrage, nur für preferred_translator_id sichtbar';
comment on column public.orders.passed_on_at is 'Teil 144: aus einer persönlichen Anfrage in die Börse weitergegeben (setzt nur der Server)';
comment on column public.orders.declined_by is 'Teil 144: IDs der Dolmetscher, die abgelehnt haben (setzt nur der Server)';

-- Standard-Dolmetscher aus den Einstellungen (Konto, auf das der Admin Aufträge übernimmt)
create or replace function public.razom_default_tr() returns text
  language sql stable security definer set search_path = public as $$
  select default_translator_id::text from public.platform_settings where coalesce(default_translator_id::text, '') <> '' limit 1 $$;
revoke all on function public.razom_default_tr() from public, anon, authenticated;

-- Name vor orders_teil62_default_tr: hier ist noch zu erkennen, ob der Kunde selbst jemanden gewählt hat
create or replace function public.orders_b144_direct() returns trigger
  language plpgsql security definer set search_path = public as $$
declare priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin();
        pref text := coalesce(to_jsonb(new) ->> 'preferred_translator_id', ''); old_pref text;
begin
  if tg_op = 'INSERT' then
    new.direct_request := pref <> '' and coalesce(new.direct_request, pref is distinct from public.razom_default_tr());
    if not priv then new.passed_on_at := null; new.declined_by := null; end if;
    return new;
  end if;
  old_pref := coalesce(to_jsonb(old) ->> 'preferred_translator_id', '');
  if not priv then
    new.passed_on_at := old.passed_on_at; new.declined_by := old.declined_by;
    -- nur der Kunde darf eine offene Anfrage an jemand anderen richten
    if not (coalesce(new.direct_request, false) and pref <> old_pref and new.status = 'offen' and old.client_id::text = auth.uid()::text) then
      new.direct_request := old.direct_request;
    end if;
  end if;
  -- ohne Empfänger oder nach einer Rückgabe ist die Anfrage allgemein
  if pref = '' or (new.status = 'offen' and old.status is distinct from 'offen') then new.direct_request := false; end if;
  return new;
end $$;
revoke all on function public.orders_b144_direct() from public, anon, authenticated;
drop trigger if exists orders_b144_direct on public.orders;
create trigger orders_b144_direct before insert or update on public.orders for each row execute function public.orders_b144_direct();

-- ---------- 2. Sichtbarkeit: eine offene persönliche Anfrage gibt es nur für den Empfänger ----------
-- Gilt für Börse, Übernehmen und Angebote (alle fragen razom_wave_ok, Teil 138)
create or replace function public.razom_wave_ok(p_order text, p_translator uuid) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare o jsonb;
begin
  select jsonb_build_object('p', to_jsonb(x) ->> 'preferred_translator_id', 's', x.status, 'd', coalesce(x.direct_request, false), 'x', coalesce(x.declined_by, '[]'::jsonb))
    into o from public.orders x where x.id::text = p_order;
  if o ->> 'p' = p_translator::text then return true; end if;
  if (o ->> 'd')::boolean and o ->> 's' = 'offen' then return false; end if;
  if coalesce(o -> 'x', '[]'::jsonb) ? p_translator::text then return false; end if;      -- hat selbst abgelehnt
  if public.razom_on_vacation(p_translator) then return false; end if;
  if not exists (select 1 from public.platform_settings where priority_waves) then return true; end if;
  if exists (select 1 from public.translator_priority where translator_id = p_translator and priority_score >= 70) then return true; end if;
  return public.razom_wave_until(p_order) is null;
end $$;
revoke all on function public.razom_wave_ok(text, uuid) from public, anon;
grant execute on function public.razom_wave_ok(text, uuid) to authenticated, service_role;

-- Persönliche Anfragen stehen nicht in der Börse (auch nicht für den Empfänger: er findet sie unter „Meine Aufträge“)
create or replace function public.razom_market_listed(j jsonb) returns boolean
  language sql immutable set search_path = public as $$
  select j ->> 'status' = 'offen' and j ->> 'translator_id' is null and not coalesce((j ->> 'is_volunteer')::boolean, false)
     and not coalesce((j ->> 'direct_request')::boolean, false)
     and (not coalesce((j ->> 'web_request')::boolean, false) or coalesce(j ->> 'web_consent_version', '') ~ '^\d{4}-\d{2}-\d{2}$' and j ->> 'web_consent_version' >= '2026-12-27');
$$;
revoke all on function public.razom_market_listed(jsonb) from public, anon, authenticated;

create or replace function public.razom_market_orders() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; o jsonb; addr text; plz text; txt text; w text; hide boolean; full_ok boolean; health boolean;
begin
  if not public.razom_market_access() then return; end if;
  full_ok := coalesce((select bool_and(s.show_full_address) from public.platform_settings s), true);
  for r in select to_jsonb(x) j from public.orders x where x.status = 'offen' and x.translator_id is null
            and x.client_id is distinct from auth.uid() order by x.created_at desc nulls last limit 300 loop
    if not public.razom_market_listed(r.j) then continue; end if;
    if not public.razom_wave_ok(r.j ->> 'id', auth.uid()) then continue; end if;
    addr := btrim(coalesce(r.j ->> 'event_address', ''));
    -- Teil 144: weitergegebene persönliche Anfrage mit Angaben zur Gesundheit
    health := r.j ->> 'health_consent_at' is not null and r.j ->> 'passed_on_at' is not null;
    -- Web-Einwilligungen vor dem 28.12.2026 versprachen, die Straße zu verbergen: gilt unabhängig vom Schalter
    hide := not full_ok or health or (coalesce((r.j ->> 'web_request')::boolean, false) and coalesce(r.j ->> 'web_consent_version', '') < '2026-12-28');
    txt := coalesce(r.j ->> 'description', '');
    if health or (coalesce((r.j ->> 'web_request')::boolean, false) and r.j ->> 'health_consent_at' is not null) then txt := ''; end if;   -- Art. 9 DSGVO
    if hide and addr <> '' and addr !~* '^(remote|nach absprache)' then
      if length(split_part(addr, ',', 1)) >= 3 then txt := replace(txt, split_part(addr, ',', 1), '…'); end if;
      plz := substring(addr from '\m\d{5}\s+[^,]+$');
      addr := coalesce(plz, nullif(btrim(coalesce(r.j -> 'estimate_breakdown' ->> 'city', '')), ''), '');
    end if;
    foreach w in array regexp_split_to_array(coalesce(r.j ->> 'client_name', ''), '[^[:alpha:]]+') loop
      if length(w) >= 3 then txt := regexp_replace(txt, w, '…', 'gi'); addr := regexp_replace(addr, w, '…', 'gi'); end if;
    end loop;
    txt := regexp_replace(txt, '[[:alnum:]_.+-]+@[[:alnum:]-]+\.[[:alnum:].]+', '…', 'g');
    txt := regexp_replace(txt, '@[[:alnum:]_]{4,}', '…', 'g');
    txt := regexp_replace(txt, '\+?\d[\d\s()/-]{7,}\d', '…', 'g');
    select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) into o from jsonb_each(r.j) e(k, v)
     where e.k in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'pages_count', 'count_unit', 'requires_sworn',
                   'is_urgent', 'agreed_price', 'duration_minutes', 'estimate_min', 'estimate_max', 'required_translators_count', 'target_languages',
                   'team_parent_id', 'delivery_mode', 'category_key', 'is_pilot', 'is_b2b', 'estimated_chars_count', 'estimated_normzeilen');
    if health then o := o - 'category_key'; end if;
    return next o || jsonb_build_object('event_address', addr, 'description', txt, 'market_view', true);
  end loop;
end $$;
revoke all on function public.razom_market_orders() from public, anon;
grant execute on function public.razom_market_orders() to authenticated;

-- ---------- 3. Persönliche Anfrage annehmen, ablehnen, freigeben ----------
create or replace function public.razom_request_accept(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; p public.profiles; n integer; pref text;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  pref := coalesce(o ->> 'preferred_translator_id', '');
  if o is null or o ->> 'status' <> 'offen' or o ->> 'translator_id' is not null or pref = '' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if public.razom_is_admin() then   -- der Admin übernimmt nur, was an ihn bzw. sein Dolmetscher-Konto gerichtet ist
    if pref not in (auth.uid()::text, coalesce(public.razom_default_tr(), '')) then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
    return public.crm_take_order(p_order);
  end if;
  if pref <> auth.uid()::text or o ->> 'client_id' = auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into p from public.profiles where id = auth.uid();
  if p.role is distinct from 'translator' or coalesce(p.suspended, false)
     or not (coalesce(p.is_verified, false) or coalesce((select bool_or(s.unverified_market_access) from public.platform_settings s), false)) then
    return jsonb_build_object('ok', false, 'reason', 'access');
  end if;
  if o ->> 'service_type' = 'written_doc' or coalesce((o ->> 'required_translators_count')::int, 1) > 1 then return jsonb_build_object('ok', false, 'reason', 'offer_only'); end if;
  if coalesce((o ->> 'requires_sworn')::boolean, false) and not (coalesce(p.is_sworn, false) and coalesce(p.is_verified, false) and coalesce(nullif(to_jsonb(p) ->> 'sworn_status', ''), 'approved') = 'approved') then return jsonb_build_object('ok', false, 'reason', 'sworn'); end if;
  if public.razom_num(o ->> 'agreed_price') > 0 and not public.razom_tax_ok(p.id) then return jsonb_build_object('ok', false, 'reason', 'tax'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = p.id, translator_name = coalesce(p.full_name, ''), status = 'angenommen', accepted_at = now(),
         completion_code = lpad((floor(random() * 10000))::int::text, 4, '0')
   where id::text = p_order and status = 'offen';
  get diagnostics n = row_count;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', n = 1, 'reason', case when n = 1 then '' else 'state' end);
end $$;
revoke all on function public.razom_request_accept(text) from public, anon;
grant execute on function public.razom_request_accept(text) to authenticated;

-- p_mode: market = in die Börse weitergeben | cancel = ablehnen, die Anfrage endet. p_message geht an den Kunden.
create or replace function public.razom_request_decline(p_order text, p_mode text, p_message text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; pref text; adm boolean := public.razom_is_admin(); msg text := left(btrim(coalesce(p_message, '')), 500);
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p_mode, '') not in ('market', 'cancel') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select x.* into o from public.orders x where x.id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  pref := coalesce(to_jsonb(o) ->> 'preferred_translator_id', '');
  if o.status is distinct from 'offen' or o.translator_id is not null or pref = ''
     or not (pref = auth.uid()::text or (adm and pref = coalesce(public.razom_default_tr(), ''))) then
    return jsonb_build_object('ok', false, 'reason', 'state');
  end if;
  -- Nachricht zuerst: danach hat der Dolmetscher keinen Zugriff mehr auf die Anfrage
  if msg <> '' and o.client_id is not null then
    insert into public.messages (order_id, sender_id, sender_role, content) values (o.id, auth.uid(), 'translator', msg);
  end if;
  if to_regclass('public.offers') is not null then
    update public.offers set status = 'zurueckgezogen' where order_id::text = p_order and translator_id::text = pref and status = 'offen';
  end if;
  perform set_config('razom.trusted', '1', true);
  if p_mode = 'market' then
    update public.orders set preferred_translator_id = null, direct_request = false, passed_on_at = now(),
           declined_by = (case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) || to_jsonb(pref)
     where id::text = p_order;
  else
    update public.orders set status = 'storniert', cancelled_at = now(), cancel_reason = 'Dolmetscher kann nicht', cancel_note = left(msg, 200)
     where id::text = p_order;
  end if;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'mode', p_mode);
end $$;
revoke all on function public.razom_request_decline(text, text, text) from public, anon;
grant execute on function public.razom_request_decline(text, text, text) to authenticated;

-- Der Kunde wartet nicht länger und gibt seine persönliche Anfrage selbst für alle passenden Dolmetscher frei
create or replace function public.razom_request_release(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set preferred_translator_id = null, direct_request = false, passed_on_at = now()
   where id::text = p_order and client_id::text = auth.uid()::text and status = 'offen' and translator_id is null and direct_request;
  get diagnostics n = row_count;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', n = 1, 'reason', case when n = 1 then '' else 'state' end);
end $$;
revoke all on function public.razom_request_release(text) from public, anon;
grant execute on function public.razom_request_release(text) to authenticated;

-- ---------- 4. Zeitplan ----------
-- {link: bestätigte Aufträge zählen, duration: Minuten, buffer: Minuten, hours: Arbeitszeit aktiv, days: [1..7] (1 = Montag), from, to}
create or replace function public.razom_schedule_set(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare v jsonb; dur integer; buf integer; days jsonb; f text := coalesce(p ->> 'from', ''); u text := coalesce(p ->> 'to', ''); hrs boolean;
begin
  if auth.uid() is null or not exists (select 1 from public.profiles where id = auth.uid() and role in ('translator', 'admin')) then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p ->> 'duration', '') !~ '^\d{1,3}$' or coalesce(p ->> 'buffer', '') !~ '^\d{1,3}$' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  dur := (p ->> 'duration')::int; buf := (p ->> 'buffer')::int; hrs := coalesce(p ->> 'hours', '') = 'true';
  if dur not between 15 and 480 or buf not between 0 and 240 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select coalesce(jsonb_agg(d order by d), '[]'::jsonb) into days from (select distinct x::int d from jsonb_array_elements_text(case when jsonb_typeof(p -> 'days') = 'array' then p -> 'days' else '[]'::jsonb end) x where x ~ '^[1-7]$') q;
  if hrs and jsonb_array_length(days) = 0 then return jsonb_build_object('ok', false, 'reason', 'days'); end if;
  if f !~ '^([01]\d|2[0-3]):[0-5]\d$' or u !~ '^([01]\d|2[0-3]):[0-5]\d$' or (hrs and f >= u) then return jsonb_build_object('ok', false, 'reason', 'hours'); end if;
  v := jsonb_build_object('link', coalesce(p ->> 'link', 'true') = 'true', 'duration', dur, 'buffer', buf, 'hours', hrs, 'days', days, 'from', f, 'to', u);
  -- der Admin arbeitet über das Standard-Konto: beide Profile bleiben gleich
  update public.profiles set schedule_prefs = v where id = auth.uid() or (public.razom_is_admin() and id::text = public.razom_default_tr());
  return jsonb_build_object('ok', true, 'prefs', v);
end $$;
revoke all on function public.razom_schedule_set(jsonb) from public, anon;
grant execute on function public.razom_schedule_set(jsonb) to authenticated;

-- Zeitplan nur über die geprüfte Funktion ändern
create or replace function public.profiles_b144_schedule() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.schedule_prefs is not null and (jsonb_typeof(new.schedule_prefs) <> 'object' or coalesce(new.schedule_prefs ->> 'duration', '') !~ '^\d{1,3}$'
     or coalesce(new.schedule_prefs ->> 'buffer', '') !~ '^\d{1,3}$' or jsonb_typeof(new.schedule_prefs -> 'days') is distinct from 'array'
     or coalesce(new.schedule_prefs ->> 'from', '') !~ '^([01]\d|2[0-3]):[0-5]\d$' or coalesce(new.schedule_prefs ->> 'to', '') !~ '^([01]\d|2[0-3]):[0-5]\d$') then
    if tg_op = 'UPDATE' then new.schedule_prefs := old.schedule_prefs; else new.schedule_prefs := null; end if;
  end if;
  return new;
end $$;
revoke all on function public.profiles_b144_schedule() from public, anon, authenticated;
drop trigger if exists profiles_b144_schedule on public.profiles;
create trigger profiles_b144_schedule before insert or update of schedule_prefs on public.profiles for each row execute function public.profiles_b144_schedule();

-- ---------- 5. Ist der gewählte Dolmetscher zu dieser Zeit frei? ----------
-- Nur Hinweis im Formular, nie eine Sperre. Antwort ohne jede Angabe zu anderen Terminen; je Konto höchstens 60 Abfragen pro Stunde.
create or replace function public.razom_busy_check(p_translator text, p_date text, p_time text, p_minutes integer default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare p public.profiles; s jsonb; ids text[]; d date; t0 timestamp; t1 timestamp; dur integer; buf integer; busy boolean := false;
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
     or (coalesce(s ->> 'hours', '') = 'true' and (not (s -> 'days') @> to_jsonb(extract(isodow from d)::int) or to_char(t0, 'HH24:MI') < s ->> 'from' or t1 > (p_date || ' ' || (s ->> 'to'))::timestamp)) then
    return jsonb_build_object('ok', true, 'state', 'off');
  end if;
  return jsonb_build_object('ok', true, 'state', 'free');
end $$;
revoke all on function public.razom_busy_check(text, text, text, integer) from public, anon;
grant execute on function public.razom_busy_check(text, text, text, integer) to authenticated;

notify pgrst, 'reload schema';
