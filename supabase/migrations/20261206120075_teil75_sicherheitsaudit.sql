-- =====================================================================================
-- RAZOM · Teil 75: Sicherheitsaudit – Zugriff auf Kundendaten nur für Berechtigte
--
-- Ziel: Über den öffentlichen Schlüssel (anon) oder ein normales Kundenkonto kann niemand fremde
-- Telefonnummern, Adressen, Namen, Auftragsverläufe oder Kundenlisten lesen. Voller Zugriff nur für
-- das Admin-Konto (razom_is_admin(): profiles.role = 'admin' bzw. die zugeordnete Telegram-ID).
--
--   1. Rechteausweitung geschlossen: profiles_teil48_guard erlaubte beim Anlegen des eigenen Profils
--      role = 'admin', wenn im Profil die E-Mail info@razomhilfe.de stand (frei eintragbar, nicht geprüft).
--      Neue Profile von Nutzern sind jetzt immer 'client' oder 'translator'.
--   2. Alt-Tabellen ohne Migration (profiles, orders, offers, messages, hour_packages, translator_glossary,
--      translator_clients, audit_logs, telegram_bridge_logs): ALLE bisherigen Politiken werden ersetzt –
--      nur eigene Datensätze bzw. Beteiligte eines Auftrags, Admin alles.
--      Öffentliche Dolmetscher-Vitrine nur noch über razom_public_translators() (ohne E-Mail, Telefon,
--      Adresse, Steuernummer, IBAN).
--   3. Jede Tabelle im Schema public: RLS an; offene Politiken (true) für alle werden entfernt (außer
--      Widerruf § 356a BGB und den öffentlichen Einstellungen/Preisen); Tabelle ohne Politik → nur Admin.
--   4. anon (öffentlicher Schlüssel) darf nur noch: Einstellungen, Preisliste, FAQ, Abo-Pläne,
--      freigegebene Nachweise lesen und einen Widerruf einreichen. Alle übrigen Tabellen- und
--      Funktionsrechte für anon werden entzogen (u. a. payouts_due() war ohne Anmeldung aufrufbar).
--   5. Views laufen mit den Rechten des Aufrufers (security_invoker), Storage-Buckets sind privat.
--   6. Prüfbericht als NOTICE „RAZOM-AUDIT …“ im Log der GitHub Action (keine personenbezogenen Daten).
-- =====================================================================================

-- ---------- Hilfsfunktionen ----------
create or replace function pg_temp.razom_has_col(t text, c text) returns boolean language sql stable as $$
  select exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = t and column_name = c);
$$;

-- Marktplatz (Börse) öffentlich? Solange nein, sehen Dolmetscher nur Aufträge, an denen sie beteiligt sind.
create or replace function public.razom_market_on() returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce((select bool_or(coalesce((to_jsonb(s) ->> 'marketplace_public')::boolean, false)) from public.platform_settings s), false);
$$;

-- Angemeldeter, freigeschalteter und nicht gesperrter Dolmetscher
create or replace function public.razom_is_active_translator() returns boolean
  language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (
    select 1 from public.profiles p
     where p.id = auth.uid() and p.role = 'translator' and coalesce(p.is_verified, false)
       and not coalesce((to_jsonb(p) ->> 'suspended')::boolean, false));
$$;

-- Der Angemeldete hat zu diesem Auftrag ein eigenes Angebot abgegeben
create or replace function public.razom_has_offer(p_order text) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare ok boolean := false;
begin
  if auth.uid() is null or p_order is null or to_regclass('public.offers') is null then return false; end if;
  execute 'select exists (select 1 from public.offers f where f.order_id::text = $1 and f.translator_id::text = $2)'
    into ok using p_order, auth.uid()::text;
  return coalesce(ok, false);
end $$;

-- Der Angemeldete ist Auftraggeber dieses Auftrags
create or replace function public.razom_order_client(p_order text) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare ok boolean := false;
begin
  if auth.uid() is null or p_order is null or to_regclass('public.orders') is null then return false; end if;
  execute 'select exists (select 1 from public.orders o where o.id::text = $1 and o.client_id::text = $2)'
    into ok using p_order, auth.uid()::text;
  return coalesce(ok, false);
end $$;

-- Der Angemeldete ist an diesem Auftrag beteiligt (Auftraggeber, Dolmetscher, angefragt, Angebot) oder Admin
create or replace function public.razom_order_party(p_order text) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare j jsonb; me text := auth.uid()::text;
begin
  if me is null or p_order is null then return false; end if;
  if public.razom_is_admin() then return true; end if;
  select jsonb_build_object(
           'c', o.client_id::text, 't', o.translator_id::text,
           'p', to_jsonb(o) ->> 'preferred_translator_id',
           'd', coalesce(to_jsonb(o) -> 'dispatched_to_ids', 'null'::jsonb)::text,
           'a', coalesce(to_jsonb(o) -> 'assigned_translators', 'null'::jsonb)::text)
    into j from public.orders o where o.id::text = p_order;
  if j is null then return false; end if;
  return j ->> 'c' = me or j ->> 't' = me or j ->> 'p' = me
      or position(me in coalesce(j ->> 'd', '')) > 0 or position(me in coalesce(j ->> 'a', '')) > 0
      or public.razom_has_offer(p_order);
end $$;

revoke all on function public.razom_market_on() from public, anon;
revoke all on function public.razom_is_active_translator() from public, anon;
revoke all on function public.razom_has_offer(text) from public, anon;
revoke all on function public.razom_order_client(text) from public, anon;
revoke all on function public.razom_order_party(text) from public, anon;
grant execute on function public.razom_market_on() to authenticated, service_role;
grant execute on function public.razom_is_active_translator() to authenticated, service_role;
grant execute on function public.razom_has_offer(text) to authenticated, service_role;
grant execute on function public.razom_order_client(text) to authenticated, service_role;
grant execute on function public.razom_order_party(text) to authenticated, service_role;

-- ---------- 1. Keine Selbst-Ernennung zum Admin beim Anlegen des Profils ----------
create or replace function public.profiles_teil48_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then
    if tg_op = 'INSERT' or new.tax_verified is distinct from old.tax_verified then
      new.tax_checked_at := case when new.tax_verified then now() else new.tax_checked_at end;
    end if;
    if new.pilot_access and new.pilot_joined_at is null then new.pilot_joined_at := now(); end if;
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.pilot_access := false; new.pilot_joined_at := null;
    new.tax_verified := false; new.tax_checked_at := null;
    -- Teil 75: Rolle admin vergibt nur ein Admin oder der Server (früher genügte die frei eintragbare E-Mail)
    if coalesce(new.role, '') not in ('client', 'translator') then new.role := 'client'; end if;
    if new.role = 'translator' then new.is_verified := false; end if;          -- Freischaltung nur durch Admin
    return new;
  end if;
  new.role := old.role;                                                       -- keine Selbst-Hochstufung
  new.pilot_access := old.pilot_access; new.pilot_joined_at := old.pilot_joined_at; new.pilot_invite_code := old.pilot_invite_code;
  if new.is_verified and not coalesce(old.is_verified, false) then new.is_verified := false; end if;
  if new.tax_number is distinct from old.tax_number or new.has_tax_number is distinct from old.has_tax_number then
    new.tax_verified := false; new.tax_checked_at := null;                    -- geänderte Steuernummer: erneut prüfen
  else
    new.tax_verified := old.tax_verified; new.tax_checked_at := old.tax_checked_at;
  end if;
  return new;
end $$;

-- ---------- 2a. Öffentliche Dolmetscher-Vitrine (nur unkritische Spalten) ----------
create or replace function public.razom_public_translators(p_id uuid default null) returns setof jsonb
  language sql stable security definer set search_path = public as $$
  select (select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) from jsonb_each(to_jsonb(p)) as e(k, v)
           where e.k in ('id', 'role', 'full_name', 'is_sworn', 'sworn_court', 'is_verified', 'has_tax_number', 'verified_diploma',
                         'avatar_base64', 'languages', 'services', 'city', 'subscription_plan', 'postal_code', 'bundesland',
                         'free_travel_km', 'max_travel_km', 'online_only', 'specializations', 'service_cities', 'custom_tariffs',
                         'is_kleinunternehmer', 'bdue_member', 'bdue_verified', 'hourly_rate', 'km_rate', 'page_rate', 'billing_takt',
                         'availability', 'away_until', 'availability_note', 'sworn_kind', 'sworn_status', 'verified_docs',
                         'bio_de', 'bio_ua', 'bio_ru', 'promo_tagline', 'is_online_radar', 'radar_since', 'suspended'))
    from public.profiles p
   where p.role = 'translator' and coalesce(p.is_verified, false)
     and not coalesce((to_jsonb(p) ->> 'suspended')::boolean, false)
     and (p_id is null or p.id = p_id)
   order by p.created_at nulls last
   limit 500;
$$;
revoke all on function public.razom_public_translators(uuid) from public;
grant execute on function public.razom_public_translators(uuid) to anon, authenticated, service_role;

-- ---------- 2b. Alt-Tabellen: Politiken vollständig ersetzen ----------
do $$
declare r record; t text; me text := 'auth.uid()::text'; adm text := 'public.razom_is_admin()'; party text; chk text; n int;
begin
  foreach t in array array['profiles', 'orders', 'offers', 'messages', 'hour_packages', 'translator_glossary',
                           'translator_clients', 'audit_logs', 'telegram_bridge_logs'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    execute format('alter table public.%I enable row level security', t);
    n := 0;
    for r in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
      execute format('drop policy %I on public.%I', r.policyname, t); n := n + 1;
    end loop;
    raise notice 'RAZOM-AUDIT Tabelle %: % alte Politik(en) ersetzt', t, n;
  end loop;

  -- profiles: nur das eigene Profil; Admin alles. Vitrine über razom_public_translators().
  if to_regclass('public.profiles') is not null then
    execute format('create policy profiles_own_select on public.profiles for select to authenticated using (id::text = %s or %s)', me, adm);
    execute format('create policy profiles_own_insert on public.profiles for insert to authenticated with check (id::text = %s or %s)', me, adm);
    execute format('create policy profiles_own_update on public.profiles for update to authenticated using (id::text = %s or %s) with check (id::text = %s or %s)', me, adm, me, adm);
    execute format('create policy profiles_admin_delete on public.profiles for delete to authenticated using (%s)', adm);
  end if;

  -- orders: Auftraggeber, zuständiger/angefragter Dolmetscher, Anbieter, Admin; Börse nur bei öffentlichem Marktplatz
  if to_regclass('public.orders') is not null then
    party := format('%s or client_id::text = %s or translator_id::text = %s', adm, me, me);
    if pg_temp.razom_has_col('orders', 'preferred_translator_id') then party := party || format(' or preferred_translator_id::text = %s', me); end if;
    if pg_temp.razom_has_col('orders', 'dispatched_to_ids') then party := party || format(' or position(%s in coalesce(dispatched_to_ids::text, '''')) > 0', me); end if;
    if pg_temp.razom_has_col('orders', 'assigned_translators') then party := party || format(' or position(%s in coalesce(assigned_translators::text, '''')) > 0', me); end if;
    party := party || ' or public.razom_has_offer(id::text)';
    execute format('create policy orders_party_select on public.orders for select to authenticated using (%s or (status = ''offen'' and public.razom_market_on() and public.razom_is_active_translator()))', party);
    chk := format('%s or client_id::text = %s or translator_id::text = %s', adm, me, me);
    execute format('create policy orders_own_insert on public.orders for insert to authenticated with check (%s)', chk);
    execute format('create policy orders_party_update on public.orders for update to authenticated using (%s or (status = ''offen'' and public.razom_market_on() and public.razom_is_active_translator())) with check (%s or translator_id is null)', party, chk);
    execute format('create policy orders_admin_delete on public.orders for delete to authenticated using (%s)', adm);
    if to_regprocedure('public.razom_pilot_ok()') is not null then
      execute 'create policy orders_pilot_gate on public.orders as restrictive for insert to public with check (public.razom_pilot_ok())';
    end if;
  end if;

  -- offers: eigener Dolmetscher, Auftraggeber des Auftrags, Admin
  if to_regclass('public.offers') is not null then
    execute format('create policy offers_party_select on public.offers for select to authenticated using (%s or translator_id::text = %s or public.razom_order_client(order_id::text))', adm, me);
    execute format('create policy offers_own_insert on public.offers for insert to authenticated with check (%s or translator_id::text = %s)', adm, me);
    execute format('create policy offers_party_update on public.offers for update to authenticated using (%s or translator_id::text = %s or public.razom_order_client(order_id::text)) with check (%s or translator_id::text = %s or public.razom_order_client(order_id::text))', adm, me, adm, me);
    execute format('create policy offers_own_delete on public.offers for delete to authenticated using (%s or translator_id::text = %s)', adm, me);
    if to_regprocedure('public.razom_pilot_ok()') is not null then
      execute 'create policy offers_pilot_gate on public.offers as restrictive for insert to public with check (public.razom_pilot_ok())';
    end if;
  end if;

  -- messages: nur Beteiligte des Auftrags; Absender ist man selbst
  if to_regclass('public.messages') is not null then
    execute 'create policy messages_party_select on public.messages for select to authenticated using (public.razom_order_party(order_id::text))';
    execute format('create policy messages_party_insert on public.messages for insert to authenticated with check ((sender_id::text = %s or %s) and public.razom_order_party(order_id::text))', me, adm);
    execute format('create policy messages_admin_update on public.messages for update to authenticated using (%s) with check (%s)', adm, adm);
    execute format('create policy messages_admin_delete on public.messages for delete to authenticated using (%s)', adm);
  end if;

  -- hour_packages: Eigentümer liest; anlegen/ändern nur Server (Stripe-Webhook) oder Admin
  if to_regclass('public.hour_packages') is not null then
    if pg_temp.razom_has_col('hour_packages', 'owner_id') then
      execute format('create policy hour_packages_own_select on public.hour_packages for select to authenticated using (owner_id::text = %s or %s)', me, adm);
    end if;
    execute format('create policy hour_packages_admin on public.hour_packages for all to authenticated using (%s) with check (%s)', adm, adm);
  end if;

  -- Dolmetscher-eigene Listen
  foreach t in array array['translator_glossary', 'translator_clients'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    if pg_temp.razom_has_col(t, 'translator_id') then
      execute format('create policy %I on public.%I for all to authenticated using (translator_id::text = %s or %s) with check (translator_id::text = %s or %s)', t || '_own', t, me, adm, me, adm);
    else
      execute format('create policy %I on public.%I for all to authenticated using (%s) with check (%s)', t || '_admin', t, adm, adm);
    end if;
  end loop;

  -- Protokolle: lesen nur Admin; audit_logs: eigener Eintrag darf angelegt werden
  if to_regclass('public.audit_logs') is not null then
    execute format('create policy audit_logs_admin on public.audit_logs for all to authenticated using (%s) with check (%s)', adm, adm);
    if pg_temp.razom_has_col('audit_logs', 'actor_id') then
      execute format('create policy audit_logs_own_insert on public.audit_logs for insert to authenticated with check (actor_id::text = %s)', me);
    end if;
  end if;
  if to_regclass('public.telegram_bridge_logs') is not null then
    execute format('create policy telegram_bridge_logs_admin on public.telegram_bridge_logs for all to authenticated using (%s) with check (%s)', adm, adm);
  end if;
end $$;

-- ---------- 3. Alle Tabellen: RLS an, offene Politiken weg, ohne Politik → nur Admin ----------
do $$
declare r record; keep text[] := array['withdrawals.withdrawals_insert', 'platform_settings.platform_settings_read', 'client_tariffs.client_tariffs_read'];
begin
  for r in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity loop
    begin
      execute format('alter table public.%I enable row level security', r.relname);
      raise notice 'RAZOM-AUDIT RLS war AUS und ist jetzt AN: %', r.relname;
    exception when others then raise notice 'RAZOM-AUDIT RLS für % nicht einschaltbar (%): bitte prüfen', r.relname, sqlerrm;
    end;
  end loop;

  for r in select tablename, policyname, cmd, roles, qual, with_check from pg_policies
            where schemaname = 'public'
              and (roles && array['public', 'anon']::name[] or (cmd = 'SELECT' and roles && array['authenticated']::name[]))
              and (coalesce(qual, '') = 'true' or coalesce(with_check, '') = 'true')
              and not (tablename || '.' || policyname = any (keep)) loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
    raise notice 'RAZOM-AUDIT offene Politik entfernt: %.% (% für %)', r.tablename, r.policyname, r.cmd, array_to_string(r.roles, ',');
  end loop;

  for r in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r', 'p')
              and not exists (select 1 from pg_policies p where p.schemaname = 'public' and p.tablename = c.relname) loop
    if r.relname in ('razom_cron_cfg', 'telegram_phone_verifications') then continue; end if;   -- nur Server
    execute format('create policy %I on public.%I for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin())', r.relname || '_admin_only', r.relname);
    raise notice 'RAZOM-AUDIT Tabelle ohne Politik → nur Admin: %', r.relname;
  end loop;

  -- Views umgehen sonst RLS (sie laufen mit den Rechten des Eigentümers)
  for r in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind = 'v' loop
    begin
      execute format('alter view public.%I set (security_invoker = on)', r.relname);
      raise notice 'RAZOM-AUDIT View auf security_invoker umgestellt: %', r.relname;
    exception when others then raise notice 'RAZOM-AUDIT View % nicht umstellbar (%): bitte prüfen', r.relname, sqlerrm;
    end;
  end loop;
end $$;

-- ---------- 4. anon (öffentlicher Schlüssel): nur das Nötigste ----------
do $$
declare r record; n int := 0;
begin
  for r in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm')
              and (has_table_privilege('anon', c.oid, 'SELECT') or has_table_privilege('anon', c.oid, 'INSERT')
                   or has_table_privilege('anon', c.oid, 'UPDATE') or has_table_privilege('anon', c.oid, 'DELETE')) loop
    n := n + 1;
  end loop;
  raise notice 'RAZOM-AUDIT anon hatte Tabellenrechte auf % Tabellen/Views – werden entzogen', n;
end $$;
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
do $$ begin
  if to_regclass('public.platform_settings') is not null then grant select on public.platform_settings to anon; end if;
  if to_regclass('public.price_list') is not null then grant select on public.price_list to anon; end if;
  if to_regclass('public.ai_faq') is not null then grant select on public.ai_faq to anon; end if;
  if to_regclass('public.client_sub_plans') is not null then grant select on public.client_sub_plans to anon; end if;
  if to_regclass('public.translator_documents') is not null then grant select on public.translator_documents to anon; end if;
  if to_regclass('public.withdrawals') is not null then grant insert on public.withdrawals to anon; end if;   -- § 356a BGB
end $$;

-- Funktionen: anon nur die öffentlichen; Rechte von authenticated/service_role bleiben genau wie bisher
do $$
declare r record; had_auth boolean; had_srv boolean; allow text[] := array['pilot_status', 'pilot_invite_check', 'razom_pilot_ok', 'razom_pilot_on',
  'razom_tr_public', 'razom_doc_shared', 'razom_is_admin', 'razom_public_translators'];
begin
  for r in select p.oid, p.proname, p.prosecdef, p.prorettype as rettype, pg_get_function_identity_arguments(p.oid) as args
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prokind = 'f'
              and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')   -- keine Erweiterungsfunktionen
              and has_function_privilege('anon', p.oid, 'EXECUTE') loop
    if r.proname = any (allow) then continue; end if;
    had_auth := has_function_privilege('authenticated', r.oid, 'EXECUTE');
    had_srv := has_function_privilege('service_role', r.oid, 'EXECUTE');
    execute format('revoke execute on function public.%I(%s) from public, anon', r.proname, r.args);
    if had_auth then execute format('grant execute on function public.%I(%s) to authenticated', r.proname, r.args); end if;
    if had_srv then execute format('grant execute on function public.%I(%s) to service_role', r.proname, r.args); end if;
    if r.prosecdef and r.rettype <> 'trigger'::regtype then raise notice 'RAZOM-AUDIT anon durfte SECURITY-DEFINER-Funktion aufrufen (entzogen): %(%)', r.proname, r.args; end if;
  end loop;
  grant execute on function public.razom_is_admin() to anon;   -- in Lese-Politiken für anon verwendet (liefert ohne Anmeldung false)
end $$;

-- Neue Tabellen/Funktionen künftig ohne Rechte für anon (bewusst freigeben: grant … to anon)
do $$ begin
  alter default privileges for role postgres in schema public revoke all on tables from anon;
  alter default privileges for role postgres in schema public revoke all on sequences from anon;
  alter default privileges for role postgres in schema public revoke execute on functions from anon;
exception when others then raise notice 'RAZOM-AUDIT default privileges nicht änderbar: %', sqlerrm;
end $$;

-- ---------- 5. Storage: alle Buckets privat ----------
do $$
declare r record;
begin
  if to_regclass('storage.buckets') is null then return; end if;
  for r in select id from storage.buckets where public loop
    update storage.buckets set public = false where id = r.id;
    raise notice 'RAZOM-AUDIT Storage-Bucket war öffentlich, jetzt privat: %', r.id;
  end loop;
  for r in select policyname, cmd from pg_policies
            where schemaname = 'storage' and tablename = 'objects' and roles && array['public', 'anon']::name[]
              and (coalesce(qual, '') = 'true' or coalesce(with_check, '') = 'true') loop
    execute format('drop policy %I on storage.objects', r.policyname);
    raise notice 'RAZOM-AUDIT offene Storage-Politik entfernt: % (%)', r.policyname, r.cmd;
  end loop;
end $$;

-- ---------- 6. Prüfbericht (nur Strukturdaten, keine personenbezogenen Daten) ----------
do $$
declare r record; n int;
begin
  select count(*) into n from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where s.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity;
  raise notice 'RAZOM-AUDIT Tabellen ohne RLS: %', n;
  for r in select tablename, policyname, cmd, array_to_string(roles, ',') as roles from pg_policies
            where schemaname = 'public' and (roles && array['public', 'anon']::name[]) order by 1, 2 loop
    raise notice 'RAZOM-AUDIT Politik für anon/public: %.% (%, %)', r.tablename, r.policyname, r.cmd, r.roles;
  end loop;
  for r in select c.relname from pg_class c join pg_namespace s on s.oid = c.relnamespace
            where s.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm') and has_table_privilege('anon', c.oid, 'SELECT') order by 1 loop
    raise notice 'RAZOM-AUDIT anon darf lesen: %', r.relname;
  end loop;
  select count(*) into n from public.profiles where role = 'admin';
  raise notice 'RAZOM-AUDIT Konten mit Rolle admin: %', n;
  if to_regclass('public.admin_telegram') is not null then
    execute 'select count(*) from public.admin_telegram' into n;
    raise notice 'RAZOM-AUDIT zugeordnete Admin-Telegram-IDs: %', n;
  end if;
  if to_regclass('public.admin_bootstrap') is not null then
    execute 'select count(*) from public.admin_bootstrap where pinned_tg_id is null' into n;
    raise notice 'RAZOM-AUDIT admin_bootstrap ohne festgelegte Telegram-ID: %', n;
  end if;
  if to_regclass('storage.buckets') is not null then
    for r in select id, public from storage.buckets order by 1 loop
      raise notice 'RAZOM-AUDIT Bucket % (öffentlich: %)', r.id, r.public;
    end loop;
  end if;
end $$;
