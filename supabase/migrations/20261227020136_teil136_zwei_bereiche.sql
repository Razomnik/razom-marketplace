-- =====================================================================================
-- RAZOM · Teil 136: Zwei Bereiche für die Verwaltung – Plattform-Einstellungen, Teilnehmer, Aufträge
--
--   1. platform_settings: neue Schalter (Zugang ohne Prüfung, Adresse vor der Übernahme, Sprachen, Städte,
--      Zahlungsarten, einheitliche Provision, Zeittakt, Support-Kontakte). Lesen: alle; ändern: nur Admin.
--   2. Provision: ein Satz für alle (commission_flat_pct, Standard 0 % = Zahlung direkt). null = Tarife aus Teil 50.
--      Bereits bezahlte Aufträge behalten ihren festgeschriebenen Satz.
--   3. RLS: alle Teilnehmer und alle Aufträge sieht nur der Admin. Offene Aufträge anderer Kunden liest ein
--      Dolmetscher nicht mehr direkt aus der Tabelle (dort stehen Name und Telefon), sondern nur über
--      razom_market_orders() – ohne Kontaktdaten, Straße je nach Einstellung.
--   4. Admin-Aktionen: admin_member_set (freischalten, Rolle, sperren), admin_order_set (zuweisen, Streitfall …).
--
-- Kann mehrmals ausgeführt werden (von Hand im SQL Editor und später beim Merge). Von Hand gesetzte Werte bleiben.
-- platform_settings.id ist in der Produktion integer (Teil 60): deshalb nie id = 'main' vergleichen.
-- =====================================================================================

-- ---------- 1. platform_settings ----------
alter table public.platform_settings add column if not exists unverified_market_access boolean not null default false;
alter table public.platform_settings add column if not exists unverified_link_take boolean not null default true;
alter table public.platform_settings add column if not exists show_full_address boolean not null default true;
alter table public.platform_settings add column if not exists market_languages text[] not null
  default array['Ukrainisch', 'Russisch', 'Englisch', 'Arabisch', 'Türkisch', 'Polnisch', 'Rumänisch', 'Persisch'];
alter table public.platform_settings add column if not exists market_cities text[] not null default '{}';          -- leer = alle Städte
alter table public.platform_settings add column if not exists payment_methods text[] not null default array['bar', 'ueberweisung', 'karte', 'stripe'];
alter table public.platform_settings add column if not exists commission_flat_pct numeric(5, 2) default 0;         -- null = Sätze nach Tarif
alter table public.platform_settings add column if not exists time_step_min integer not null default 15;
alter table public.platform_settings add column if not exists support_telegram text not null default '@razom_hilfe';
alter table public.platform_settings add column if not exists support_whatsapp text not null default '';
alter table public.platform_settings add column if not exists support_phone text not null default '+4917626819653';

alter table public.platform_settings drop constraint if exists platform_settings_teil136_chk;
alter table public.platform_settings add constraint platform_settings_teil136_chk check (
  (commission_flat_pct is null or commission_flat_pct between 0 and 30)
  and time_step_min in (1, 5, 10, 15, 30, 60)
  and payment_methods <@ array['bar', 'ueberweisung', 'karte', 'stripe'] and cardinality(payment_methods) >= 1
  and cardinality(market_languages) between 1 and 40 and cardinality(market_cities) <= 200
  and support_telegram ~ '^(@[A-Za-z0-9_]{5,32})?$'
  and support_whatsapp ~ '^(\+[0-9]{8,15})?$' and support_phone ~ '^(\+[0-9]{8,15})?$');

-- Lesen darf jeder (die App braucht Sprachen, Preise, Support schon vor der Anmeldung), ändern nur der Admin.
alter table public.platform_settings enable row level security;
drop policy if exists platform_settings_read on public.platform_settings;
drop policy if exists platform_settings_insert on public.platform_settings;
drop policy if exists platform_settings_update on public.platform_settings;
create policy platform_settings_read   on public.platform_settings for select to anon, authenticated using (true);
create policy platform_settings_insert on public.platform_settings for insert to authenticated with check (public.razom_is_admin());
create policy platform_settings_update on public.platform_settings for update to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
grant select on public.platform_settings to anon;
grant select, insert, update on public.platform_settings to authenticated;

-- ---------- 2. Provision: ein Satz für alle ----------
create or replace function public.razom_fee_pct_order(p_translator uuid, p_pilot boolean, p_order_id text) returns numeric
  language plpgsql stable security definer set search_path = public as $$
declare s jsonb; pl text; free int; ov numeric;
begin
  if coalesce(p_pilot, false) then return 0; end if;
  select to_jsonb(x) into s from public.platform_settings x order by (x.id::text = 'main') desc limit 1;
  if s is null then s := '{}'::jsonb; end if;
  if coalesce((s ->> 'launch_promo_zero_fee')::boolean, false) then return 0; end if;
  ov := public.razom_fee_override(p_translator);                       -- Teil 57: individueller Satz
  if ov is not null then return ov; end if;
  if s ->> 'commission_flat_pct' is not null then return (s ->> 'commission_flat_pct')::numeric; end if;   -- Teil 136
  pl := public.razom_plan(p_translator);
  if pl = 'business' then return coalesce((s ->> 'commission_business_pct')::numeric, 5); end if;
  if pl = 'pro' then return coalesce((s ->> 'commission_pro_pct')::numeric, 10); end if;
  free := coalesce((s ->> 'start_free_orders')::int, 5);
  if free > 0 and public.razom_paid_orders_month(p_translator, p_order_id) < free then return 0; end if;
  return coalesce((s ->> 'commission_basis_pct')::numeric, 15);
end $$;
revoke all on function public.razom_fee_pct_order(uuid, boolean, text) from public, anon;
grant execute on function public.razom_fee_pct_order(uuid, boolean, text) to authenticated, service_role;

-- ---------- 3. RLS: Teilnehmer und Aufträge ----------
-- Teilnehmer: jeder nur sich selbst, alle nur der Admin (wie Teil 75, hier vollständig wiederholt)
alter table public.profiles enable row level security;
drop policy if exists profiles_own_select on public.profiles;
drop policy if exists profiles_own_insert on public.profiles;
drop policy if exists profiles_own_update on public.profiles;
drop policy if exists profiles_admin_delete on public.profiles;
create policy profiles_own_select on public.profiles for select to authenticated using (id = auth.uid() or public.razom_is_admin());
create policy profiles_own_insert on public.profiles for insert to authenticated with check (id = auth.uid() or public.razom_is_admin());
create policy profiles_own_update on public.profiles for update to authenticated using (id = auth.uid() or public.razom_is_admin()) with check (id = auth.uid() or public.razom_is_admin());
create policy profiles_admin_delete on public.profiles for delete to authenticated using (public.razom_is_admin());

-- Aufträge: nur Beteiligte und Admin; der bisherige Zusatz „offen + Marktplatz an“ entfällt
alter table public.orders enable row level security;
drop policy if exists orders_party_select on public.orders;
drop policy if exists orders_party_update on public.orders;
do $$
declare me text := 'auth.uid()::text'; party text; chk text; c text;
begin
  chk := format('public.razom_is_admin() or client_id::text = %s or translator_id::text = %s', me, me);
  party := chk;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'orders' and column_name = 'preferred_translator_id') then
    party := party || format(' or preferred_translator_id::text = %s', me);
  end if;
  foreach c in array array['dispatched_to_ids', 'assigned_translators'] loop
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'orders' and column_name = c) then
      party := party || format(' or position(%s in coalesce(%I::text, '''')) > 0', me, c);
    end if;
  end loop;
  -- razom_has_offer entfällt: sonst sähe jeder Name und Telefon, sobald er ein Angebot abgibt
  execute format('create policy orders_party_select on public.orders for select to authenticated using (%s)', party);
  execute format('create policy orders_party_update on public.orders for update to authenticated using (%s) with check (%s or translator_id is null)', party, chk);
end $$;

-- Darf der Angemeldete die Börse sehen? Geprüft oder – wenn der Admin es erlaubt – auch ungeprüft, nie gesperrt.
create or replace function public.razom_market_access() returns boolean
  language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and public.razom_market_on() and exists (
    select 1 from public.profiles p
     where p.id = auth.uid() and p.role = 'translator' and not coalesce(p.suspended, false)
       and (coalesce(p.is_verified, false) or coalesce((select bool_or(s.unverified_market_access) from public.platform_settings s), false)));
$$;
revoke all on function public.razom_market_access() from public, anon;
grant execute on function public.razom_market_access() to authenticated, service_role;

-- Angebote gibt nur ab, wer die Börse sehen darf
do $$ begin
  if to_regclass('public.offers') is not null then
    drop policy if exists offers_teil136_access on public.offers;
    create policy offers_teil136_access on public.offers as restrictive for insert to authenticated with check (public.razom_is_admin() or public.razom_market_access());
  end if;
end $$;

-- Auftrag passt in die Börse: offen, frei, kein Ehrenamt; Web-Anfragen nur mit Einwilligung in die Weitergabe (ab 27.12.2026)
create or replace function public.razom_market_listed(j jsonb) returns boolean
  language sql immutable set search_path = public as $$
  select j ->> 'status' = 'offen' and j ->> 'translator_id' is null and not coalesce((j ->> 'is_volunteer')::boolean, false)
     and (not coalesce((j ->> 'web_request')::boolean, false) or coalesce(j ->> 'web_consent_version', '') ~ '^\d{4}-\d{2}-\d{2}$' and j ->> 'web_consent_version' >= '2026-12-27');
$$;
revoke all on function public.razom_market_listed(jsonb) from public, anon, authenticated;

-- Offene Aufträge für die Börse: feste Liste unkritischer Spalten, nie Name, Telefon, E-Mail oder Kunden-ID.
create or replace function public.razom_market_orders() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; o jsonb; addr text; plz text; txt text; w text; hide boolean; full_ok boolean;
begin
  if not public.razom_market_access() then return; end if;
  full_ok := coalesce((select bool_and(s.show_full_address) from public.platform_settings s), true);
  for r in select to_jsonb(x) j from public.orders x where x.status = 'offen' and x.translator_id is null
            and x.client_id is distinct from auth.uid() order by x.created_at desc nulls last limit 300 loop
    if not public.razom_market_listed(r.j) then continue; end if;
    addr := btrim(coalesce(r.j ->> 'event_address', ''));
    -- Web-Einwilligungen vor dem 28.12.2026 versprachen, die Straße zu verbergen: gilt unabhängig vom Schalter
    hide := not full_ok or (coalesce((r.j ->> 'web_request')::boolean, false) and coalesce(r.j ->> 'web_consent_version', '') < '2026-12-28');
    txt := coalesce(r.j ->> 'description', '');
    if coalesce((r.j ->> 'web_request')::boolean, false) and r.j ->> 'health_consent_at' is not null then txt := ''; end if;   -- Art. 9 DSGVO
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
    return next o || jsonb_build_object('event_address', addr, 'description', txt, 'market_view', true);
  end loop;
end $$;
revoke all on function public.razom_market_orders() from public, anon;
grant execute on function public.razom_market_orders() to authenticated;

-- Auftrag aus der Börse übernehmen: der Erste gewinnt, danach sieht er den Auftrag vollständig (RLS: translator_id).
create or replace function public.razom_market_take(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; p public.profiles; n integer;
begin
  if not public.razom_market_access() then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  if o is null or not public.razom_market_listed(o) or o ->> 'client_id' = auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if o ->> 'service_type' = 'written_doc' or coalesce((o ->> 'required_translators_count')::int, 1) > 1 then return jsonb_build_object('ok', false, 'reason', 'offer_only'); end if;
  select * into p from public.profiles where id = auth.uid();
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
revoke all on function public.razom_market_take(text) from public, anon;
grant execute on function public.razom_market_take(text) to authenticated;

-- ---------- 4. Teilnehmer verwalten (nur Admin) ----------
-- approve | unapprove | role_client | role_translator | block | unblock
-- Admin-Rechte vergibt oder entzieht diese Funktion bewusst nicht (nur gepinnte Telegram-ID, Teil 69).
create or replace function public.admin_member_set(p_profile uuid, p_action text, p_reason text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare p public.profiles; cid uuid; r jsonb; n integer := 0;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into p from public.profiles where id = p_profile for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if p.role = 'admin' or p.id = auth.uid() then return jsonb_build_object('ok', false, 'reason', 'is_admin'); end if;
  if p_action in ('approve', 'unapprove') then
    if p.role <> 'translator' then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
    if p_action = 'approve' and not coalesce(p.has_tax_number, false) then return jsonb_build_object('ok', false, 'reason', 'no_tax'); end if;
    update public.profiles set is_verified = (p_action = 'approve'), tax_verified = (p_action = 'approve' or tax_verified) where id = p.id;
  elsif p_action in ('role_client', 'role_translator') then
    if p_action = 'role_client' and exists (select 1 from public.orders o where o.translator_id = p.id and o.status = 'angenommen') then
      return jsonb_build_object('ok', false, 'reason', 'active_orders');
    end if;
    -- Neue Dolmetscher warten auf die Freischaltung, auch wenn die Rolle der Admin vergibt
    update public.profiles set role = case when p_action = 'role_client' then 'client' else 'translator' end, is_verified = false where id = p.id and role is distinct from substr(p_action, 6);
  elsif p_action in ('block', 'unblock') then
    update public.profiles set suspended = (p_action = 'block') where id = p.id;
    select c.id into cid from public.clients c where c.profile_id = p.id and c.erased_at is null limit 1;
    if cid is not null and (p.role = 'client' or p_action = 'unblock') then
      r := public.crm_client_block(cid, p_action = 'block', p_reason);
      n := coalesce((r ->> 'cancelled')::int, 0);
    end if;
  else
    return jsonb_build_object('ok', false, 'reason', 'invalid');
  end if;
  select * into p from public.profiles where id = p_profile;
  return jsonb_build_object('ok', true, 'role', p.role, 'is_verified', coalesce(p.is_verified, false), 'suspended', coalesce(p.suspended, false), 'cancelled', n);
end $$;
revoke all on function public.admin_member_set(uuid, text, text) from public, anon;
grant execute on function public.admin_member_set(uuid, text, text) to authenticated;

-- Sperre gilt auch für Kunden-Konten ohne Kundenkarte (Chat, neue Anfragen)
create or replace function public.razom_client_blocked(p_profile text) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.clients c where c.profile_id::text = p_profile and c.is_blocked)
      or exists (select 1 from public.profiles p where p.id::text = p_profile and p.role = 'client' and coalesce(p.suspended, false)) $$;
revoke all on function public.razom_client_blocked(text) from public, anon, authenticated;
grant execute on function public.razom_client_blocked(text) to service_role;

create or replace function public.orders_teil136_suspended() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.client_id is not null and not public.razom_is_admin()
     and exists (select 1 from public.profiles p where p.id = new.client_id and coalesce(p.suspended, false)) then
    raise exception 'RAZOM_BLOCKED' using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function public.orders_teil136_suspended() from public, anon, authenticated;
drop trigger if exists orders_teil136_suspended on public.orders;
create trigger orders_teil136_suspended before insert on public.orders for each row execute function public.orders_teil136_suspended();

-- ---------- 5. In Aufträge eingreifen (nur Admin) ----------
alter table public.orders add column if not exists dispute_status text;
alter table public.orders add column if not exists dispute_note text;
alter table public.orders add column if not exists dispute_by text;
alter table public.orders add column if not exists dispute_at timestamptz;
alter table public.orders add column if not exists admin_resolution text;
alter table public.orders add column if not exists cancelled_at timestamptz;
alter table public.orders add column if not exists cancel_reason text;

-- assign (p_translator) | reopen | cancel | dispute_open | dispute_resolve
create or replace function public.admin_order_set(p_order text, p_action text, p_translator uuid default null, p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; p public.profiles; note text := left(regexp_replace(btrim(coalesce(p_note, '')), '[<>]', '', 'g'), 500); paid boolean; why text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  if o is null then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  paid := coalesce(o ->> 'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid');
  if p_action in ('assign', 'reopen', 'cancel') then
    if coalesce(o ->> 'status', '') not in ('offen', 'angenommen') then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
    if paid then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;   -- Geld ist zugeordnet: erst erstatten
  end if;
  if p_action = 'assign' then
    select * into p from public.profiles where id = p_translator;
    if not found or p.role not in ('translator', 'admin') then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
    if coalesce(p.suspended, false) then return jsonb_build_object('ok', false, 'reason', 'suspended'); end if;
    if p.role = 'translator' and not coalesce(p.is_verified, false) then return jsonb_build_object('ok', false, 'reason', 'unverified'); end if;
    if o ->> 'translator_id' = p.id::text and o ->> 'status' = 'angenommen' then return jsonb_build_object('ok', false, 'reason', 'same_translator'); end if;
    if public.razom_num(o ->> 'agreed_price') > 0 and not public.razom_tax_ok(p.id) then return jsonb_build_object('ok', false, 'reason', 'tax'); end if;
  elsif p_action = 'reopen' and o ->> 'status' <> 'angenommen' then
    return jsonb_build_object('ok', false, 'reason', 'state');
  end if;
  perform set_config('razom.trusted', '1', true);
  if p_action = 'assign' then
    update public.orders set translator_id = p.id, preferred_translator_id = p.id, translator_name = coalesce(p.full_name, ''), status = 'angenommen', accepted_at = now() where id::text = p_order;
    if to_regclass('public.order_handovers') is not null then delete from public.order_handovers where order_id = p_order and status = 'offen'; end if;
  elsif p_action = 'reopen' then
    update public.orders set translator_id = null, preferred_translator_id = null, translator_name = '', status = 'offen', accepted_at = null where id::text = p_order;
  elsif p_action = 'cancel' then
    update public.orders set status = 'storniert', cancelled_at = now(), cancel_reason = coalesce(nullif(note, ''), 'Von RAZOM storniert') where id::text = p_order;
  elsif p_action = 'dispute_open' then
    update public.orders set dispute_status = 'open', dispute_by = 'admin', dispute_note = note, dispute_at = now() where id::text = p_order;
  elsif p_action = 'dispute_resolve' then
    update public.orders set dispute_status = 'resolved', admin_resolution = coalesce(nullif(note, ''), admin_resolution) where id::text = p_order;
  else
    why := 'invalid';
  end if;
  perform set_config('razom.trusted', '', true);
  if why is not null then return jsonb_build_object('ok', false, 'reason', why); end if;
  return (select jsonb_build_object('ok', true, 'status', j ->> 'status', 'translator_id', j ->> 'translator_id', 'translator_name', j ->> 'translator_name',
                                    'dispute_status', j ->> 'dispute_status', 'cancel_reason', j ->> 'cancel_reason')
            from (select to_jsonb(x) j from public.orders x where x.id::text = p_order) y);
end $$;
revoke all on function public.admin_order_set(text, text, uuid, text) from public, anon;
grant execute on function public.admin_order_set(text, text, uuid, text) to authenticated;

notify pgrst, 'reload schema';

-- Prüfen (SQL Editor):
--   select commission_flat_pct, commission_basis_pct, show_full_address, unverified_link_take, unverified_market_access, time_step_min, payment_methods from public.platform_settings;
--   select tablename, policyname, cmd from pg_policies where tablename in ('platform_settings', 'profiles', 'orders') order by 1, 2;
