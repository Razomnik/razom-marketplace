-- RAZOM · Teil 111: Spamschutz und Pause der ehrenamtlichen Hilfe.
--   1. Ehrenamt (Teil 98) ausgeschaltet; Tabellen und Funktionen bleiben, razom_hilfe_on() liefert false.
--   2. razom_junk(): Müll-Erkennung (Zeichenwiederholung, Link-Listen); streng = öffentliche Anfrage ohne Konto.
--   3. orders: Kunde höchstens 5 Anfragen je Stunde, 10 je Tag, 8 offene; keine doppelte, keine Müll-Anfrage. Admin ausgenommen.
--   4. razom_dm_guard(): Prüfung vor jeder Chat-Nachricht (gesperrt, Müll, dieselbe Nachricht immer wieder).
--   5. razom_spam_block(): sperren/freigeben per Anfrage, Kunde oder Nummer (Admin und Bot); offene Anfragen werden dabei storniert.
--   6. razom_web_request(): gesperrte Nummern, Müll und Wiederholungen; insgesamt 30 statt 60 Anfragen je Stunde.
-- Fehlercodes für die App: RAZOM_BLOCKED, RAZOM_LIMIT, RAZOM_OPEN, RAZOM_DUP, RAZOM_JUNK.

-- ---------- 1. Ehrenamt pausiert ----------
update public.platform_settings set hilfe_public = false where hilfe_public is distinct from false;

-- ---------- 2. Müll-Erkennung ----------
create or replace function public.razom_junk(p text, p_strict boolean default false) returns boolean
  language plpgsql immutable set search_path = public as $$
declare v text := lower(btrim(coalesce(p, ''))); links integer; letters text; kinds integer;
begin
  if v = '' then return false; end if;
  select count(*) into links from regexp_matches(v, '(https?://|www\.|t\.me/)', 'g');
  if links >= 3 or (p_strict and links > 0) then return true; end if;
  if v ~ '([^[:space:]_.…=*–-])\1{11,}' then return true; end if;                       -- „ааааааааааааа“
  if links = 0 and v ~ '[^[:space:]/]{60,}' then return true; end if;                    -- ein „Wort“ mit 60 Zeichen
  letters := regexp_replace(v, '[[:space:][:digit:][:punct:]]', '', 'g');
  select count(distinct c) into kinds from regexp_split_to_table(letters, '') c;
  if length(letters) >= 15 and kinds <= 3 then return true; end if;                      -- „хахахахахахахаха“
  return p_strict and (length(letters) < 5 or kinds < 4);
end $$;
revoke all on function public.razom_junk(text, boolean) from public, anon, authenticated;
grant execute on function public.razom_junk(text, boolean) to service_role;

-- ---------- 3. Gesperrte Nummern ohne Kundenkarte (Anfragen von der Website) ----------
create table if not exists public.spam_blocks (
  phone      text primary key check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  name       text not null default '' check (char_length(name) <= 160),
  created_at timestamptz not null default now()
);
alter table public.spam_blocks enable row level security;
drop policy if exists spam_blocks_admin on public.spam_blocks;
create policy spam_blocks_admin on public.spam_blocks for select to authenticated using (public.razom_is_admin());
revoke all on public.spam_blocks from anon, authenticated;
grant select on public.spam_blocks to authenticated;
grant all on public.spam_blocks to service_role;

-- Meldet sich eine gesperrte Nummer später an, ist auch die Kundenkarte gesperrt; Freigabe in der Karte hebt beides auf
create or replace function public.clients_teil111_block() returns trigger
  language plpgsql security definer set search_path = public as $$
declare ph text := public.razom_phone_norm(new.phone);
begin
  if tg_op = 'UPDATE' and old.is_blocked and not new.is_blocked then
    delete from public.spam_blocks where phone = ph;
  elsif ph <> '' and not new.is_blocked and (tg_op = 'INSERT' or new.phone is distinct from old.phone)
        and exists (select 1 from public.spam_blocks s where s.phone = ph) then
    new.is_blocked := true;
  end if;
  return new;
end $$;
revoke all on function public.clients_teil111_block() from public, anon, authenticated;
drop trigger if exists clients_teil111_block on public.clients;
create trigger clients_teil111_block before insert or update on public.clients for each row execute function public.clients_teil111_block();

create or replace function public.razom_client_blocked(p_profile text) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.clients c where c.profile_id::text = p_profile and c.is_blocked) $$;
revoke all on function public.razom_client_blocked(text) from public, anon, authenticated;
grant execute on function public.razom_client_blocked(text) to service_role;

-- ---------- 4. Neue Anfragen von Kunden ----------
create or replace function public.orders_teil111_spam() returns trigger
  language plpgsql security definer set search_path = public as $$
declare me text := auth.uid()::text; heute text := to_char(now() at time zone 'Europe/Berlin', 'YYYY-MM-DD'); n integer;
begin
  if new.client_id is null then return new; end if;
  if coalesce(auth.role(), '') = 'service_role' and public.razom_client_blocked(new.client_id::text) then   -- Anfrage über den Bot
    raise exception 'RAZOM_BLOCKED' using errcode = '42501';
  end if;
  if me is null or new.client_id::text <> me or public.razom_is_admin() then return new; end if;
  if public.razom_junk(new.description) then raise exception 'RAZOM_JUNK' using errcode = '22023'; end if;
  if btrim(coalesce(new.description, '')) <> '' and exists (select 1 from public.orders o
       where o.client_id::text = me and o.status = 'offen' and o.created_at > now() - interval '24 hours'
         and lower(btrim(o.description)) = lower(btrim(new.description))
         and o.order_date is not distinct from new.order_date and o.event_time is not distinct from new.event_time) then
    raise exception 'RAZOM_DUP' using errcode = '23505';
  end if;
  select count(*) into n from public.orders o where o.client_id::text = me and o.status = 'offen' and (o.order_date is null or o.order_date::text >= heute);
  if n >= 8 then raise exception 'RAZOM_OPEN' using errcode = 'P0429'; end if;
  perform public.razom_rate_guard('spam:order:h:' || me, 5, 3600, 'RAZOM_LIMIT');
  perform public.razom_rate_guard('spam:order:d:' || me, 10, 86400, 'RAZOM_LIMIT');
  return new;
end $$;
revoke all on function public.orders_teil111_spam() from public, anon, authenticated;
drop trigger if exists orders_teil111_spam on public.orders;
create trigger orders_teil111_spam before insert on public.orders for each row execute function public.orders_teil111_spam();

-- ---------- 5. Chat ----------
create or replace function public.razom_dm_guard(p_client uuid, p_body text) returns text
  language plpgsql stable security definer set search_path = public as $$
declare v text := lower(btrim(coalesce(p_body, '')));
begin
  if public.razom_client_blocked(p_client::text) then return 'blocked'; end if;
  if public.razom_junk(v) then return 'junk'; end if;
  -- kurze Antworten („ja“, „по телефону“) dürfen sich wiederholen
  if length(v) >= 15 and (select count(*) from public.client_chat c where c.client_id = p_client and c.role = 'client'
       and c.created_at > now() - interval '10 minutes' and lower(btrim(c.body)) = v) >= 2 then return 'repeat'; end if;
  return null;
end $$;
revoke all on function public.razom_dm_guard(uuid, text) from public, anon, authenticated;
grant execute on function public.razom_dm_guard(uuid, text) to service_role;

-- ---------- 6. Sperren und freigeben ----------
alter table public.orders add column if not exists cancelled_at timestamptz;
-- Genau eine Angabe: Anfrage, Kunde (Profil) oder Telefonnummer. p_on null = nur nachsehen (für die Rückfrage im Bot).
create or replace function public.razom_spam_block(p_order text default null, p_client uuid default null, p_phone text default null, p_on boolean default null)
  returns jsonb language plpgsql security definer set search_path = public as $$
declare cid text := p_client::text; ph text := public.razom_phone_norm(p_phone); nm text := ''; c public.clients; ist boolean; n integer := 0;
begin
  if auth.uid() is not null and not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_order is not null then
    select o.client_id::text, public.razom_phone_norm(o.contact_phone), coalesce(o.client_name, '') into cid, ph, nm from public.orders o where o.id::text = p_order;
    if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  end if;
  if cid is not null then
    if exists (select 1 from public.profiles p where p.id::text = cid and p.role = 'admin') then return jsonb_build_object('ok', false, 'reason', 'admin_profile'); end if;
    select * into c from public.clients where profile_id::text = cid limit 1;
    if c.id is null then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  else
    if coalesce(ph, '') = '' then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
    select * into c from public.clients where phone_norm = ph order by is_blocked desc limit 1;
    if c.id is not null and exists (select 1 from public.profiles p where p.id = c.profile_id and p.role = 'admin') then return jsonb_build_object('ok', false, 'reason', 'admin_profile'); end if;
  end if;
  nm := left(coalesce(nullif(c.full_name, ''), nm), 160);
  ist := coalesce(c.is_blocked, false) or exists (select 1 from public.spam_blocks s where s.phone = ph);
  if p_on is not null then
    if c.id is not null then update public.clients set is_blocked = p_on where id = c.id;
    elsif p_on then insert into public.spam_blocks (phone, name) values (ph, nm) on conflict (phone) do nothing; end if;
    if not p_on then delete from public.spam_blocks where phone = ph; end if;
    if p_on then   -- noch nicht angenommene Anfragen verschwinden aus der Liste
      perform set_config('razom.trusted', '1', true);
      update public.orders o set status = 'storniert', cancelled_at = now()
       where o.status = 'offen' and ((cid is not null and o.client_id::text = cid) or (c.profile_id is not null and o.client_id::text = c.profile_id::text)
          or (o.client_id is null and o.web_request and o.contact_phone = coalesce(nullif(c.phone_norm, ''), ph)));
      get diagnostics n = row_count;
      perform set_config('razom.trusted', '', true);
    end if;
    ist := p_on;
  end if;
  return jsonb_build_object('ok', true, 'blocked', ist, 'name', nm, 'cancelled', n);
end $$;
revoke all on function public.razom_spam_block(text, uuid, text, boolean) from public, anon;
grant execute on function public.razom_spam_block(text, uuid, text, boolean) to authenticated, service_role;

-- ---------- 7. Öffentliche Anfrage (Teil 99) mit den neuen Prüfungen ----------
create or replace function public.razom_web_request(p jsonb, p_ip_hash text default '')
  returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id text := lower(coalesce(p ->> 'id', ''));
  v_name text := left(btrim(regexp_replace(coalesce(p ->> 'name', ''), '[[:cntrl:]]+', ' ', 'g')), 120);
  v_phone text := coalesce(p ->> 'phone', '');
  v_desc text := left(btrim(coalesce(p ->> 'description', '')), 1200);
  v_lang text := coalesce(p ->> 'language', '');
  v_date date;
  r jsonb; cols text;
begin
  if v_id !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('ok', false, 'reason', 'id'); end if;
  if length(v_name) < 2 or v_name ~* '(https?:|www\.|@)' then return jsonb_build_object('ok', false, 'reason', 'name'); end if;
  if v_phone !~ '^\+[1-9][0-9]{7,14}$' then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;
  if length(v_desc) < 10 then return jsonb_build_object('ok', false, 'reason', 'description'); end if;
  if public.razom_junk(v_desc, true) then return jsonb_build_object('ok', false, 'reason', 'junk'); end if;   -- Teil 111
  if v_lang not in ('Ukrainisch', 'Russisch') then return jsonb_build_object('ok', false, 'reason', 'language'); end if;
  if (p -> 'consent') is distinct from 'true'::jsonb then return jsonb_build_object('ok', false, 'reason', 'consent'); end if;
  if coalesce(p ->> 'date', '') <> '' then
    begin v_date := (p ->> 'date')::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'date'); end;
    if v_date < (now() at time zone 'Europe/Berlin')::date or v_date > current_date + 730 then return jsonb_build_object('ok', false, 'reason', 'date'); end if;
  end if;

  -- gleiche ID erneut (Doppeltipp, Netz-Wiederholung): kein zweiter Auftrag
  if exists (select 1 from public.orders where id::text = v_id) then return jsonb_build_object('ok', true, 'duplicate', true); end if;

  -- Teil 111: gesperrte Nummer → gleiche Antwort wie bei zu vielen Anfragen (verrät die Sperre nicht)
  if exists (select 1 from public.spam_blocks s where s.phone = v_phone)
     or exists (select 1 from public.clients c where c.phone_norm = v_phone and c.is_blocked) then
    return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'blocked');
  end if;
  -- Teil 111: gleicher Text derselben Nummer, noch offen → kein zweiter Auftrag, keine zweite Meldung
  if exists (select 1 from public.orders o where o.web_request and o.contact_phone = v_phone and o.status = 'offen'
             and lower(o.description) = lower(v_desc) and o.created_at > now() - interval '7 days') then
    return jsonb_build_object('ok', true, 'duplicate', true);
  end if;

  if coalesce(p_ip_hash, '') <> '' and (not public.razom_rate_hit('web:ip:h:' || p_ip_hash, 5, 3600) or not public.razom_rate_hit('web:ip:d:' || p_ip_hash, 10, 86400)) then
    return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'ip');
  end if;
  if not public.razom_rate_hit('web:tel:' || md5('razom-web:' || v_phone), 3, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'phone'); end if;
  if not public.razom_rate_hit('web:all', 30, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'all'); end if;

  r := jsonb_build_object(
    'id', v_id, 'created_at', now(), 'status', 'offen', 'client_name', v_name, 'contact_phone', v_phone, 'language', v_lang,
    'description', v_desc, 'event_address', 'Nach Absprache (persönlich)', 'order_date', v_date, 'service_type', 'oral_onsite',
    'privacy_strict', true, 'web_request', true, 'web_consent_at', now(), 'web_consent_version', left(coalesce(p ->> 'consent_version', ''), 20),
    'health_consent_at', case when (p -> 'health') = 'true'::jsonb then now() end,
    'estimate_breakdown', jsonb_build_object('src', 'l67', 'pending', true, 'kind', 'unklar', 'web', true, 'items', '[]'::jsonb, 'min', 20, 'at', now()));
  -- nur vorhandene Spalten; Typen (uuid/text, date/text) übernimmt jsonb_populate_record
  select string_agg(quote_ident(column_name), ', ') into cols from information_schema.columns
    where table_schema = 'public' and table_name = 'orders' and r ? column_name;
  execute format('insert into public.orders (%1$s) select %1$s from jsonb_populate_record(null::public.orders, $1)', cols) using r;
  return jsonb_build_object('ok', true, 'id', v_id);
exception when unique_violation then return jsonb_build_object('ok', true, 'duplicate', true);
end $$;
revoke all on function public.razom_web_request(jsonb, text) from public, anon, authenticated;
grant execute on function public.razom_web_request(jsonb, text) to service_role;

-- Aufräumen (täglich über den Bot): zusätzlich Nummern-Sperren nach 12 Monaten
create or replace function public.razom_web_request_cleanup()
  returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  delete from public.spam_blocks where created_at < now() - interval '12 months';
  delete from public.orders where web_request and client_id is null and status in ('offen', 'storniert') and created_at < now() - interval '180 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.razom_web_request_cleanup() from public, anon, authenticated;
grant execute on function public.razom_web_request_cleanup() to service_role;
