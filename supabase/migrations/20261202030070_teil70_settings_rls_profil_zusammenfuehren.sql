-- RAZOM · Teil 70: Speichern der Plattform-Einstellungen (RLS), Admin über die festgelegte Telegram-ID,
-- Profile zusammenführen / löschen (Duplikate), Status „Mein Konto · Verknüpfung“ für die Verifizierung.
--
-- Idempotent. Hintergrund:
--   * platform_settings existierte in der Produktion schon vor Teil 48 (id integer). Teil 48 hat seine RLS-Regeln nur
--     für eine NEU angelegte Tabelle gesetzt – in der Produktion fehlten Regeln für UPDATE/INSERT durch den Admin.
--     Folge: update traf 0 Zeilen, die App versuchte INSERT → „new row violates row-level security policy“.
--   * Admin bleibt an die NUMERISCHE Telegram-ID gebunden (Teil 69, admin_telegram). Benutzernamen zählen nicht.

-- ---------- 1. Admin-Erkennung: Rolle admin ODER mit der festgelegten Telegram-ID verknüpftes Konto ----------
create or replace function public.razom_is_admin() returns boolean
  language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (
    exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin')
    or exists (select 1 from public.telegram_links l join public.admin_telegram a on a.telegram_id = l.telegram_id
                where l.user_id = auth.uid())
  );
$$;
grant execute on function public.razom_is_admin() to authenticated;

-- ---------- 2. platform_settings: Regeln neu, Grundzeile ----------
alter table public.platform_settings enable row level security;
do $$ declare r record; begin
  for r in select policyname from pg_policies where schemaname = 'public' and tablename = 'platform_settings' loop
    execute format('drop policy %I on public.platform_settings', r.policyname);
  end loop;
end $$;
create policy platform_settings_read   on public.platform_settings for select to anon, authenticated using (true);
create policy platform_settings_insert on public.platform_settings for insert to authenticated with check (public.razom_is_admin());
create policy platform_settings_update on public.platform_settings for update to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
grant select on public.platform_settings to anon;
grant select, insert, update on public.platform_settings to authenticated;
do $$ declare typ text; begin
  select data_type into typ from information_schema.columns where table_schema = 'public' and table_name = 'platform_settings' and column_name = 'id';
  if exists (select 1 from public.platform_settings) then return; end if;   -- vorhandene Zeile bleibt maßgeblich
  if typ in ('integer', 'bigint', 'smallint', 'numeric') then
    execute 'insert into public.platform_settings (id) values (1) on conflict do nothing';
  else
    execute 'insert into public.platform_settings (id) values (''main'') on conflict do nothing';
  end if;
  -- Folge-Sequenz hinter id = 1 stellen, falls vorhanden
  begin perform setval(pg_get_serial_sequence('public.platform_settings', 'id'), greatest(1, (select max(id::text::bigint) from public.platform_settings)));
  exception when others then null; end;
end $$;

-- ---------- 3. Profile zusammenführen (intern) ----------
-- Überträgt alle Verweise (Fremdschlüssel auf profiles / auth.users, dazu uuid-Spalten und *_id/*_by-Textspalten
-- mit genau dieser ID) von p_from auf p_into, löscht p_from und füllt leere Felder von p_into mit den Werten von p_from.
create or replace function public.razom_merge_profile(p_from uuid, p_into uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r record; n integer; moved integer := 0; errs text[] := '{}'; snap jsonb; done boolean := false; c text;
begin
  if p_from is null or p_into is null or p_from = p_into then return jsonb_build_object('ok', false, 'reason', 'args'); end if;
  if not exists (select 1 from public.profiles where id = p_into) then return jsonb_build_object('ok', false, 'reason', 'target'); end if;
  select to_jsonb(p) into snap from public.profiles p where p.id = p_from;
  perform set_config('razom.trusted', '1', true);
  for r in
    select distinct cl.relname as tbl, a.attname as col, not a.attnotnull as nullable
      from pg_attribute a
      join pg_class cl on cl.oid = a.attrelid and cl.relkind = 'r'
      join pg_namespace ns on ns.oid = cl.relnamespace and ns.nspname = 'public'
     where a.attnum > 0 and not a.attisdropped and a.attgenerated = ''
       and (a.atttypid = 'uuid'::regtype or (a.atttypid = 'text'::regtype and (a.attname like '%\_id' or a.attname like '%\_by')))
       and not (cl.relname = 'profiles' and a.attname = 'id')
  loop
    begin
      execute format('update public.%I set %I = $2 where %I::text = $1::text', r.tbl, r.col, r.col) using p_from, p_into;
      get diagnostics n = row_count; moved := moved + n;
    exception
      when unique_violation then
        begin
          if r.nullable then execute format('update public.%I set %I = null where %I::text = $1::text', r.tbl, r.col, r.col) using p_from;
          else execute format('delete from public.%I where %I::text = $1::text', r.tbl, r.col) using p_from; end if;
        exception when others then errs := errs || (r.tbl || '.' || r.col || ': ' || sqlerrm); end;
      when others then errs := errs || (r.tbl || '.' || r.col || ': ' || sqlerrm);
    end;
  end loop;
  if array_length(errs, 1) is not null then
    perform set_config('razom.trusted', '', true);
    return jsonb_build_object('ok', false, 'reason', 'move', 'errors', to_jsonb(errs), 'moved', moved);
  end if;
  if snap is not null then
    delete from public.profiles where id = p_from;
    begin execute 'delete from auth.users where id = $1' using p_from; exception when others then raise notice 'auth.users: %', sqlerrm; end;
    done := true;
    for c in
      select column_name from information_schema.columns
       where table_schema = 'public' and table_name = 'profiles' and is_generated = 'NEVER' and is_identity = 'NO'
         and column_name not in ('id', 'created_at', 'updated_at', 'role', 'email')
    loop
      begin
        execute format($f$update public.profiles p set %1$I = x.%1$I from jsonb_populate_record(null::public.profiles, $1) x
                          where p.id = $2 and x.%1$I is not null and x.%1$I::text not in ('', 'false', '0', '{}', '[]')
                            and (p.%1$I is null or p.%1$I::text in ('', 'false', '0', '{}', '[]'))$f$, c) using snap, p_into;
      exception when others then null;   -- z. B. eindeutiger Wert oder Prüfregel: Feld des Ziels bleibt
      end;
    end loop;
  end if;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'moved', moved, 'deleted', done);
end $$;
revoke all on function public.razom_merge_profile(uuid, uuid) from public, anon, authenticated;

-- ---------- 4. Admin: Profil / Duplikat löschen ----------
create or replace function public.admin_delete_profile(p_id uuid, p_into uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare tgt record; n integer; r record;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_id is null or p_id = auth.uid() then return jsonb_build_object('ok', false, 'reason', 'self'); end if;
  select id, role into tgt from public.profiles where id = p_id;
  if tgt.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if p_into is not null then
    if p_into = p_id or not exists (select 1 from public.profiles where id = p_into) then return jsonb_build_object('ok', false, 'reason', 'target'); end if;
    return public.razom_merge_profile(p_id, p_into);
  end if;
  -- Ohne Übertragung: kein Admin-Konto und keine Rechnungen löschen (Aufbewahrung § 147 AO, § 14b UStG)
  if tgt.role = 'admin' or exists (select 1 from public.admin_telegram where profile_id = p_id) then
    return jsonb_build_object('ok', false, 'reason', 'admin_profile');
  end if;
  for r in
    select cl.relname as tbl, a.attname as col from pg_constraint k
      join pg_class cl on cl.oid = k.conrelid join pg_namespace ns on ns.oid = cl.relnamespace and ns.nspname = 'public'
      join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
     where k.contype = 'f' and array_length(k.conkey, 1) = 1 and cl.relname like '%invoice%'
       and k.confrelid in ('public.profiles'::regclass, 'auth.users'::regclass)
  loop
    execute format('select count(*) from public.%I where %I = $1', r.tbl, r.col) into n using p_id;
    if n > 0 then return jsonb_build_object('ok', false, 'reason', 'invoices', 'n', n); end if;
  end loop;
  perform set_config('razom.trusted', '1', true);
  delete from public.profiles where id = p_id;
  begin execute 'delete from auth.users where id = $1' using p_id; exception when others then raise notice 'auth.users: %', sqlerrm; end;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'deleted', true, 'moved', 0);
end $$;
revoke all on function public.admin_delete_profile(uuid, uuid) from public, anon;
grant execute on function public.admin_delete_profile(uuid, uuid) to authenticated;

-- ---------- 5. Status „Mein Konto · Verknüpfung“ (Verifizierung im Admin) ----------
create or replace function public.admin_my_binding() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare me jsonb; lnk jsonb; adm jsonb; boot jsonb; dup jsonb; ph text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select jsonb_build_object('id', p.id, 'full_name', p.full_name, 'phone', p.phone, 'role', p.role, 'email', p.email,
           'is_verified', p.is_verified, 'tax_number', p.tax_number, 'tax_verified', p.tax_verified), p.phone
    into me, ph from public.profiles p where p.id = auth.uid();
  select jsonb_build_object('telegram_id', l.telegram_id, 'username', l.telegram_username, 'linked_at', l.linked_at, 'last_login_at', l.last_login_at)
    into lnk from public.telegram_links l where l.user_id = auth.uid();
  select coalesce(jsonb_agg(jsonb_build_object('telegram_id', a.telegram_id, 'profile_id', a.profile_id, 'mine', a.profile_id = auth.uid(),
           'name', (select full_name from public.profiles where id = a.profile_id))), '[]'::jsonb)
    into adm from public.admin_telegram a;
  select coalesce(jsonb_agg(jsonb_build_object('kind', b.kind, 'pinned_tg_id', b.pinned_tg_id)), '[]'::jsonb) into boot from public.admin_bootstrap b;
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'full_name', p.full_name, 'email', p.email, 'role', p.role)), '[]'::jsonb)
    into dup from public.profiles p
   where p.id <> auth.uid() and coalesce(ph, '') <> ''
     and regexp_replace(coalesce(p.phone, ''), '[^0-9]', '', 'g') = regexp_replace(ph, '[^0-9]', '', 'g');
  return jsonb_build_object('ok', true, 'me', me, 'link', lnk, 'admin_telegram', adm, 'bootstrap', boot, 'same_phone', dup);
end $$;
revoke all on function public.admin_my_binding() from public, anon;
grant execute on function public.admin_my_binding() to authenticated;

-- ---------- 6. Einmalig: Duplikat kol113fed@gmail.com → Haupt-Telegram-Konto, Daten und Freischaltung ----------
do $$
declare tg bigint; tgt uuid; dup uuid; res jsonb; vat text;
begin
  select pinned_tg_id into tg from public.admin_bootstrap where pinned_tg_id is not null order by pinned_at nulls last limit 1;
  if tg is null then select telegram_id into tg from public.admin_telegram order by created_at limit 1; end if;
  if tg is null then raise notice 'Teil 70: keine festgelegte Admin-Telegram-ID – Zusammenführung übersprungen'; return; end if;
  select user_id into tgt from public.telegram_links where telegram_id = tg;
  if tgt is null then select profile_id into tgt from public.admin_telegram where telegram_id = tg; end if;
  if tgt is null then raise notice 'Teil 70: kein Konto für Telegram-ID % – übersprungen', tg; return; end if;

  select u.id into dup from auth.users u where lower(u.email) = 'kol113fed@gmail.com' limit 1;
  if dup is null then select p.id into dup from public.profiles p where lower(coalesce(p.email, '')) = 'kol113fed@gmail.com' limit 1; end if;
  if dup is not null and dup <> tgt then
    res := public.razom_merge_profile(dup, tgt);
    raise notice 'Teil 70: Duplikat zusammengeführt: %', res;
  elsif dup = tgt then
    raise notice 'Teil 70: kol113fed@gmail.com ist selbst das Telegram-Konto – nicht gelöscht';
  else
    raise notice 'Teil 70: kol113fed@gmail.com nicht gefunden (bereits gelöscht?)';
  end if;

  perform set_config('razom.trusted', '1', true);
  update public.profiles set role = 'admin', full_name = 'Mykola Fedorinskyi', phone = '+4917626819653', is_verified = true, tax_verified = true
   where id = tgt;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'verification_status') then
    execute 'update public.profiles set verification_status = ''approved'' where id = $1' using tgt; end if;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'suspended') then
    execute 'update public.profiles set suspended = false where id = $1' using tgt; end if;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'phone_verified') then
    execute 'update public.profiles set phone_verified = true where id = $1' using tgt; end if;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'is_tg_guest') then
    execute 'update public.profiles set is_tg_guest = false where id = $1' using tgt; end if;
  -- Steuernummer: aus dem Duplikat übernommen; fehlt sie, die eigene USt-IdNr. aus den Betreiberangaben (Teil 61)
  if exists (select 1 from public.profiles where id = tgt and coalesce(tax_number, '') = '') then
    begin execute 'select nullif(trim(legal_vat), '''') from public.platform_settings where coalesce(legal_vat, '''') <> '''' limit 1' into vat;
    exception when others then vat := null; end;
    if vat is not null then update public.profiles set tax_number = vat where id = tgt; end if;
  end if;
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'has_tax_number' and is_generated = 'NEVER') then
    execute 'update public.profiles set has_tax_number = true where id = $1 and coalesce(tax_number, '''') <> ''''' using tgt; end if;
  update public.profiles set tax_verified = true where id = tgt;
  -- Kundenkarte und Admin-Zuordnung auf das Hauptkonto
  begin
    update public.clients set full_name = 'Mykola Fedorinskyi', phone = '+4917626819653' where profile_id = tgt;
  exception when others then raise notice 'Teil 70 clients: %', sqlerrm; end;
  insert into public.admin_telegram (telegram_id, profile_id) values (tg, tgt) on conflict (telegram_id) do update set profile_id = excluded.profile_id;
  perform set_config('razom.trusted', '', true);
  raise notice 'Teil 70: Hauptkonto % (Telegram-ID %) ist Admin und freigeschaltet', tgt, tg;
end $$;

-- Prüfen (SQL-Editor):
--   select policyname, cmd from pg_policies where tablename = 'platform_settings';
--   select id, full_name, phone, role, is_verified, tax_number from public.profiles where role = 'admin';
--   select * from public.admin_telegram;
