-- RAZOM · Teil 168: Kunden und Dolmetscher sauber getrennt, Bewerbung als Dolmetscher
--   Regel: profiles.role = 'translator' bekommt nur, wen RAZOM freigegeben hat. Bis dahin bleibt das Konto ein Kundenkonto.
--   1. profiles.translator_status: none | pending | approved | rejected (schreibt nur der Server, Trigger profiles_zz168_status)
--   2. Neue Konten sind immer Kunden, auch wenn beim Anmelden „Ich bin Dolmetscher“ gewählt wurde (Teil 158)
--   3. translator_applications: die Bewerbung (eine je Konto). Schreiben nur über razom_application_save / _withdraw / _decide
--   4. Bestand: nie freigegebene Dolmetscher-Konten ohne Tätigkeit werden Kundenkonten, ihre Angaben werden zur Bewerbung
--   5. Plan für heute zeigt neue Bewerbungen, Datenkopie, Löschen und Aufbewahrung (abgelehnt: 6 Monate)
-- Idempotent: darf mehrfach laufen.

alter table public.profiles add column if not exists translator_status text not null default 'none';
do $$ begin
  alter table public.profiles add constraint profiles_translator_status_ok check (translator_status in ('none', 'pending', 'approved', 'rejected'));
exception when duplicate_object then null; end $$;

create table if not exists public.translator_applications (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  data         jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and pg_column_size(data) < 16000),
  note         text not null default '' check (char_length(note) <= 500),        -- Rückfrage oder Grund, sieht die Person
  submitted_at timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  decided_at   timestamptz,
  decided_by   uuid
);
create index if not exists translator_applications_open_idx on public.translator_applications (submitted_at) where status = 'pending';
alter table public.translator_applications enable row level security;
revoke all on public.translator_applications from public, anon, authenticated;
grant select on public.translator_applications to authenticated;
grant all on public.translator_applications to service_role;
drop policy if exists "ta read" on public.translator_applications;
create policy "ta read" on public.translator_applications for select to authenticated using (user_id = auth.uid() or public.razom_is_admin());

-- ---------- 1. Wächter am Profil ----------
-- Stand Teil 75; neu: Selbst angelegte Konten bekommen nie die Rolle translator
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
    -- Teil 75: Rolle admin vergibt nur ein Admin oder der Server. Teil 168: dasselbe gilt für translator
    if coalesce(new.role, '') <> 'client' then new.role := 'client'; new.is_verified := true; end if;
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

-- translator_status folgt der Rolle; „pending“ und „rejected“ setzt nur der Server
create or replace function public.profiles_zz168_status() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if not (auth.uid() is null or public.razom_trusted() or public.razom_is_admin()) then
    new.translator_status := case when tg_op = 'INSERT' then 'none' else old.translator_status end;
  end if;
  if new.role = 'translator' then new.translator_status := 'approved';
  elsif new.role = 'admin' or coalesce(new.translator_status, 'approved') = 'approved' then new.translator_status := 'none'; end if;
  return new;
end $$;
revoke all on function public.profiles_zz168_status() from public, anon, authenticated;
drop trigger if exists profiles_zz168_status on public.profiles;
create trigger profiles_zz168_status before insert or update on public.profiles for each row execute function public.profiles_zz168_status();

-- ---------- 2. Bewerbung absenden, ändern, zurückziehen ----------
create or replace function public.razom_application_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); pr public.profiles; a public.translator_applications; d jsonb; bad text[] := '{}'; tax text; tel text; ver text; langs text;
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into pr from public.profiles where id = me for update;
  if not found or pr.erased_at is not null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if pr.role <> 'client' then return jsonb_build_object('ok', false, 'reason', 'role'); end if;
  if coalesce(pr.suspended, false) or public.razom_client_blocked(me::text) then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  if p is null or jsonb_typeof(p) <> 'object' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if not public.razom_rate_hit('db:application:' || me::text, 30, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  select * into a from public.translator_applications where user_id = me;
  tax := upper(regexp_replace(coalesce(p ->> 'tax_number', ''), '\s', '', 'g'));
  tel := coalesce(btrim(p ->> 'phone'), '');
  ver := left(btrim(coalesce(p ->> 'partner_terms_version', '')), 20);
  select coalesce(string_agg(distinct left(btrim(x), 40), ','), '') into langs from (select x from unnest(string_to_array(coalesce(p ->> 'languages', ''), ',')) x where btrim(x) <> '' limit 40) q;
  if char_length(btrim(coalesce(p ->> 'full_name', ''))) < 2 then bad := array_append(bad, 'full_name'); end if;
  if char_length(btrim(coalesce(p ->> 'city', ''))) < 2 then bad := array_append(bad, 'city'); end if;
  if langs = '' then bad := array_append(bad, 'languages'); end if;
  if tel !~ '^\+[1-9][0-9]{7,14}$' then bad := array_append(bad, 'phone'); end if;
  if tax <> '' and tax !~ '^(DE[0-9]{9}|[0-9/]{10,16})$' then bad := array_append(bad, 'tax_number'); end if;
  if ver = '' then bad := array_append(bad, 'partner_terms_version'); end if;
  if cardinality(bad) > 0 then return jsonb_build_object('ok', false, 'reason', 'fields', 'fields', to_jsonb(bad)); end if;
  d := jsonb_build_object('full_name', left(btrim(p ->> 'full_name'), 120), 'city', left(btrim(p ->> 'city'), 80), 'languages', langs, 'phone', tel, 'tax_number', tax,
    'is_kleinunternehmer', tax <> '' and coalesce(p ->> 'is_kleinunternehmer', '') = 'true', 'is_sworn', coalesce(p ->> 'is_sworn', '') = 'true',
    'sworn_court', case when p ->> 'is_sworn' = 'true' then left(btrim(coalesce(p ->> 'sworn_court', '')), 200) else '' end,
    'sworn_reg_number', case when p ->> 'is_sworn' = 'true' then left(btrim(coalesce(p ->> 'sworn_reg_number', '')), 100) else '' end,
    'about', left(btrim(coalesce(p ->> 'about', '')), 1000), 'partner_terms_version', ver,
    'partner_terms_accepted_at', case when a.data ->> 'partner_terms_version' = ver and a.data ->> 'partner_terms_accepted_at' is not null then a.data ->> 'partner_terms_accepted_at' else to_jsonb(now()) #>> '{}' end);
  insert into public.translator_applications (user_id, data) values (me, d)
    on conflict (user_id) do update set data = excluded.data, status = 'pending', updated_at = now(), decided_at = null, decided_by = null,
      submitted_at = case when translator_applications.status = 'pending' then translator_applications.submitted_at else now() end,
      note = case when translator_applications.status = 'pending' then translator_applications.note else '' end
    returning * into a;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set translator_status = 'pending' where id = me and translator_status <> 'pending';
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'application', to_jsonb(a) - 'decided_by');
end $$;
revoke all on function public.razom_application_save(jsonb) from public, anon;
grant execute on function public.razom_application_save(jsonb) to authenticated;

-- Zurückziehen löscht die Angaben sofort (die Dateien löscht vorher die App aus dem privaten Speicher)
create or replace function public.razom_application_withdraw() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or not exists (select 1 from public.profiles where id = me and role = 'client') then return jsonb_build_object('ok', false, 'reason', 'role'); end if;
  delete from public.translator_applications where user_id = me;
  delete from public.translator_documents where translator_id = me;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set translator_status = 'none' where id = me;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_application_withdraw() from public, anon;
grant execute on function public.razom_application_withdraw() to authenticated;

-- ---------- 3. Entscheidung (nur Admin): approve | reject | ask ----------
create or replace function public.razom_application_decide(p_profile uuid, p_action text, p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare a public.translator_applications; pr public.profiles; n text := left(btrim(coalesce(p_note, '')), 500); s boolean; d jsonb; cols text; vals text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into pr from public.profiles where id = p_profile for update;
  if not found or pr.erased_at is not null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  select * into a from public.translator_applications where user_id = p_profile for update;
  if not found or a.status <> 'pending' or pr.role <> 'client' then return jsonb_build_object('ok', false, 'reason', 'app_state'); end if;
  if p_action = 'ask' then
    if char_length(n) < 3 then return jsonb_build_object('ok', false, 'reason', 'app_note'); end if;
    update public.translator_applications set note = n where user_id = p_profile;
  elsif p_action = 'reject' then
    update public.translator_applications set status = 'rejected', note = n, decided_at = now(), decided_by = auth.uid() where user_id = p_profile;
    update public.profiles set translator_status = 'rejected' where id = p_profile;
  elsif p_action = 'approve' then
    if coalesce(pr.suspended, false) then return jsonb_build_object('ok', false, 'reason', 'suspended'); end if;
    if coalesce(a.data ->> 'tax_number', '') = '' then return jsonb_build_object('ok', false, 'reason', 'app_tax'); end if;
    s := coalesce((a.data ->> 'is_sworn')::boolean, false);
    d := jsonb_build_object('role', 'translator', 'is_verified', true, 'tax_verified', true, 'has_tax_number', true, 'is_tg_guest', false, 'full_name', a.data ->> 'full_name',
      'phone', case when coalesce(pr.phone, '') = '' then a.data ->> 'phone' else pr.phone end, 'city', a.data ->> 'city', 'languages', a.data ->> 'languages',
      'tax_number', a.data ->> 'tax_number', 'is_kleinunternehmer', coalesce((a.data ->> 'is_kleinunternehmer')::boolean, false),
      'is_sworn', s, 'sworn_court', coalesce(a.data ->> 'sworn_court', ''), 'sworn_reg_number', coalesce(a.data ->> 'sworn_reg_number', ''), 'sworn_status', case when s then 'pending' else 'none' end,
      'partner_terms_version', nullif(a.data ->> 'partner_terms_version', ''), 'partner_terms_accepted_at', a.data ->> 'partner_terms_accepted_at');
    -- über das Zeilenmuster und nur vorhandene Spalten: die Alt-Tabelle profiles entstand ohne Migration (languages ist dort jsonb)
    select string_agg(format('%I', c.attname), ', ' order by c.attname), string_agg(format('r.%I', c.attname), ', ' order by c.attname) into cols, vals
      from pg_attribute c where c.attrelid = 'public.profiles'::regclass and c.attnum > 0 and not c.attisdropped and d ? c.attname::text;
    execute format('update public.profiles t set (%s) = (select %s from jsonb_populate_record(null::public.profiles, $1) r) where t.id = $2', cols, vals) using d, p_profile;
    -- die Angaben stehen jetzt im Profil, eine zweite Kopie ist nicht nötig
    update public.translator_applications set status = 'approved', data = '{}', note = '', decided_at = now(), decided_by = auth.uid() where user_id = p_profile;
  else return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select * into pr from public.profiles where id = p_profile;
  return jsonb_build_object('ok', true, 'role', pr.role, 'is_verified', coalesce(pr.is_verified, false), 'translator_status', pr.translator_status);
end $$;
revoke all on function public.razom_application_decide(uuid, text, text) from public, anon;
grant execute on function public.razom_application_decide(uuid, text, text) to authenticated;

-- ---------- 4. Bestand umstellen ----------
-- Wer je freigegeben war oder schon Aufträge, Rechnungen oder eine Seite hat, bleibt Dolmetscher. Gesperrte Konten bleiben, wie sie sind.
do $$ declare r record; filled boolean; begin
  for r in select p.*, to_jsonb(p) j from public.profiles p
            where p.role = 'translator' and not coalesce(p.is_verified, false) and not coalesce(p.tax_verified, false) and not coalesce(p.suspended, false) and p.erased_at is null
              and p.id::text is distinct from public.razom_default_tr()
              and not exists (select 1 from public.translator_applications a where a.user_id = p.id)
              and not exists (select 1 from public.orders o where o.translator_id::text = p.id::text)
              and not exists (select 1 from public.offers o where o.translator_id::text = p.id::text)
              and not exists (select 1 from public.invoices i where to_jsonb(i) ->> 'translator_id' = p.id::text)
              and not exists (select 1 from public.translator_pages g where g.owner_id = p.id)
              and not exists (select 1 from public.translator_tiers x where x.translator_id = p.id)
  loop
    filled := coalesce(r.j ->> 'tax_number', '') <> '' or coalesce(r.j ->> 'partner_terms_version', '') <> '' or coalesce((r.j ->> 'is_sworn')::boolean, false)
              or exists (select 1 from public.translator_documents d where d.translator_id = r.id);
    if filled then
      insert into public.translator_applications (user_id, submitted_at, data) values (r.id, coalesce(r.created_at, now()), jsonb_build_object(
        'full_name', left(coalesce(r.j ->> 'full_name', ''), 120), 'city', left(coalesce(r.j ->> 'city', ''), 80), 'languages', left(regexp_replace(coalesce(r.j ->> 'languages', ''), '[]["]', '', 'g'), 800), 'phone', coalesce(r.j ->> 'phone', ''),
        'tax_number', coalesce(r.j ->> 'tax_number', ''), 'is_kleinunternehmer', coalesce((r.j ->> 'is_kleinunternehmer')::boolean, false), 'is_sworn', coalesce((r.j ->> 'is_sworn')::boolean, false),
        'sworn_court', coalesce(r.j ->> 'sworn_court', ''), 'sworn_reg_number', coalesce(r.j ->> 'sworn_reg_number', ''), 'about', '',
        'partner_terms_version', coalesce(r.j ->> 'partner_terms_version', ''), 'partner_terms_accepted_at', r.j ->> 'partner_terms_accepted_at'));
    end if;
    update public.profiles set role = 'client', is_verified = true, translator_status = case when filled then 'pending' else 'none' end where id = r.id;
    insert into public.clients (full_name, phone, street, house_number, postal_code, city, birth_date, profile_id, gdpr_consent, gdpr_consent_source)
      values (coalesce(nullif(btrim(r.j ->> 'full_name'), ''), 'Kunde'), coalesce(r.j ->> 'phone', ''), coalesce(r.j ->> 'street', ''), coalesce(r.j ->> 'house_number', ''),
              coalesce(r.j ->> 'postal_code', ''), coalesce(r.j ->> 'city', ''), nullif(r.j ->> 'birth_date', '')::date, r.id, true, 'app') on conflict (profile_id) do nothing;
  end loop;
end $$;
update public.profiles set translator_status = 'approved' where role = 'translator' and translator_status <> 'approved';

-- ---------- 5. DSGVO: Löschen, Aufbewahrung, Datenkopie ----------
create or replace function public.razom_t168_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then delete from public.translator_applications where user_id = new.id; end if;
  return null;
end $$;
revoke all on function public.razom_t168_erase() from public, anon, authenticated;
drop trigger if exists razom_t168_erase on public.profiles;
create trigger razom_t168_erase after update on public.profiles for each row execute function public.razom_t168_erase();

do $$ begin
  if to_regprocedure('public.razom_retention_run_t167()') is null then alter function public.razom_retention_run() rename to razom_retention_run_t167; end if;
  if to_regprocedure('public.razom_my_data_export_t138()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t138; end if;
end $$;
revoke all on function public.razom_retention_run_t167() from public, anon, authenticated;
revoke all on function public.razom_my_data_export_t138() from public, anon, authenticated;
create or replace function public.razom_retention_run() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_retention_run_t167(); n integer;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  delete from public.translator_documents d using public.translator_applications a where a.user_id = d.translator_id and a.status = 'rejected' and a.decided_at < now() - interval '6 months';
  delete from public.translator_applications where status = 'rejected' and decided_at < now() - interval '6 months'; get diagnostics n = row_count;
  return jsonb_set(r, '{deleted}', coalesce(r -> 'deleted', '{}'::jsonb) || jsonb_build_object('translator_applications', n));
end $$;
revoke all on function public.razom_retention_run() from public, anon;
grant execute on function public.razom_retention_run() to authenticated, service_role;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t138();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,translator_application}', public.razom_rows('translator_applications', 'user_id::text = $1', auth.uid()::text, array['decided_by']));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;

-- ---------- 6. Plan für heute (Stand Teil 165, geändert nur Punkt 4: Bewerbungen) ----------
create or replace function public.razom_day_plan() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  since timestamptz := now() - interval '24 hours'; today date := public.razom_berlin_today(); loc timestamp := now() at time zone 'Europe/Berlin';
  items jsonb := '[]'; part jsonb; n_new integer; n_ver integer; n_inv integer; n_ref integer; n_auth integer; n_err integer;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;

  -- 1. Aufträge ohne Dolmetscher: Termin in höchstens 72 Stunden, als dringend markiert oder seit über 24 Stunden offen.
  --    Nicht dabei: abgelaufene (Teil 112), Ehrenamt, Teamplätze, schon an Kollegen übergebene (Teil 103).
  with o as (
    select x.id::text id, x.client_id::text client_id, x.created_at, to_jsonb(x) j, public.razom_date(to_jsonb(x) ->> 'order_date') d,
           case when to_jsonb(x) ->> 'event_time' ~ '^([01]\d|2[0-3]):[0-5]\d' then left(to_jsonb(x) ->> 'event_time', 5) end tm
      from public.orders x where x.status = 'offen' and x.translator_id is null
  ), k as (
    select o.*, d + coalesce(tm, '23:59')::time as due, coalesce(j ->> 'service_type', '') like 'written%' as written,
           coalesce(j ->> 'service_type', '') like 'written%' or coalesce(j ->> 'description', '') ~* '(so bald wie möglich|как можно скорее|якнайшвидше)' as grace from o   -- wie razom_orders_expire
     where j ->> 'team_parent_id' is null and not coalesce((j ->> 'is_volunteer')::boolean, false)
       and not exists (select 1 from public.order_handovers h where h.order_id = o.id and h.status = 'freigegeben')
  ), z as (
    select k.*, case when due <= loc + interval '24 hours' then 3
                     when due <= loc + interval '72 hours' or coalesce((j ->> 'is_urgent')::boolean, false) then 2
                     when created_at < since then 1 end lvl
      from k where due is null or due >= loc or (grace and d >= today - 7)
  )
  select coalesce(jsonb_agg(jsonb_build_object('category', 'unmatched_order', 'code', case when written then 'written' else 'open' end, 'level', lvl, 'entity_id', id, 'order_id', id,
           'name', coalesce(j ->> 'client_name', ''), 'date', d, 'time', tm, 'language', coalesce(j ->> 'language', ''), 'client_id', client_id,
           'phone', coalesce(nullif(j ->> 'contact_phone', ''), (select coalesce(nullif(c.phone_norm, ''), c.phone) from public.clients c where c.profile_id::text = z.client_id limit 1), ''),
           'email', coalesce(j ->> 'client_email', ''), 'days', floor(extract(epoch from now() - created_at) / 86400)::integer, 'sort', coalesce(due, '2999-01-01'::timestamp))), '[]') into part
    from z where lvl is not null;
  items := items || part;

  -- 2. Überfällige eigene Rechnungen mit offenem Rest
  with r as (
    select d.id, d.number, d.order_id, d.snapshot_json, a.remaining_sum rest, k.due_date
      from public.tasks k join public.documents d on d.id = k.document_id and d.type = 'RE' join public.order_accounts a on a.order_id = k.order_id and a.document_id = d.id
     where k.owner_id = auth.uid() and a.remaining_sum > 0
  )
  select count(*), coalesce(jsonb_agg(jsonb_build_object('category', 'unpaid_invoice', 'code', 'overdue', 'level', case when today - r.due_date >= 14 then 3 else 2 end, 'entity_id', r.id, 'order_id', r.order_id,
           'number', r.number, 'amount', r.rest, 'days', today - r.due_date, 'name', coalesce(r.snapshot_json -> 'buyer' ->> 'name', ''),
           'client_id', o.client_id, 'phone', coalesce(o.contact_phone, ''), 'email', coalesce(r.snapshot_json -> 'buyer' ->> 'email', ''), 'sort', r.due_date::timestamp)) filter (where r.due_date < today), '[]')
    into n_inv, part from r left join public.orders o on o.id::text = r.order_id;
  items := items || part;

  -- 3. Beschwerden: offene Streitfälle, schlechte Bewertungen der letzten 24 Stunden, Widerrufe innerhalb der Erstattungsfrist (§ 357 BGB)
  select coalesce(jsonb_agg(jsonb_build_object('category', 'dispute', 'code', 'dispute', 'level', 3, 'entity_id', o.id, 'order_id', o.id, 'name', coalesce(o.client_name, ''), 'client_id', o.client_id,
           'phone', coalesce(o.contact_phone, ''), 'email', '', 'note', left(coalesce(o.dispute_note, ''), 160), 'days', greatest(today - (o.dispute_at at time zone 'Europe/Berlin')::date, 0), 'sort', o.dispute_at at time zone 'Europe/Berlin')), '[]')
    into part from public.orders o where o.dispute_status = 'open' and to_jsonb(o) ->> 'team_parent_id' is null;
  items := items || part;
  with f as (   -- je Auftrag eine Zeile, auch wenn Telegram-Umfrage und Bewertung vorliegen
    select distinct on (order_id) * from (
      select r.order_id, r.client_id, r.rating, r.comment, r.created_at at from public.reviews r where r.rating <= 2 and r.created_at >= since and r.hidden_at is null
      union all select q.order_id, q.client_id, q.rating, q.comment, q.rated_at from public.order_feedback q where q.rating <= 2 and q.rated_at >= since) u order by order_id, at desc
  )
  select coalesce(jsonb_agg(jsonb_build_object('category', 'dispute', 'code', 'rating', 'level', 2, 'entity_id', f.order_id, 'order_id', f.order_id, 'name', coalesce(o.client_name, ''), 'client_id', f.client_id,
           'phone', coalesce(o.contact_phone, ''), 'email', '', 'note', left(f.comment, 160), 'rating', f.rating, 'sort', f.at at time zone 'Europe/Berlin')), '[]')
    into part from f left join public.orders o on o.id::text = f.order_id where o.dispute_status is distinct from 'open';
  items := items || part;
  select coalesce(jsonb_agg(jsonb_build_object('category', 'dispute', 'code', 'withdrawal', 'level', 3, 'entity_id', w.id, 'order_id', w.order_id, 'name', w.consumer_name, 'client_id', w.user_id,
           'phone', '', 'email', w.email, 'note', left(w.contract_label, 160), 'date', (w.received_at at time zone 'Europe/Berlin')::date + 14, 'sort', w.received_at at time zone 'Europe/Berlin')), '[]')
    into part from public.withdrawals w where w.status in ('eingegangen', 'weitergeleitet') and (w.received_at at time zone 'Europe/Berlin')::date + 14 >= today;
  items := items || part;

  -- 4. Dolmetscher, die auf eine Prüfung warten: Konto oder Nachweise
  with v as (
    select p.id, p.full_name, p.email, p.phone, p.created_at, p.role, coalesce(p.is_verified, false) ver, coalesce(p.has_tax_number, false) tax, p.sworn_status,
           (select count(*) from public.translator_documents d where d.translator_id = p.id and d.status = 'pending') docs
      from public.profiles p where p.role = 'translator' and not coalesce(p.suspended, false)
    union all   -- Teil 168: Bewerbungen; das Konto ist bis zur Freigabe ein Kundenkonto
    select p.id, coalesce(nullif(a.data ->> 'full_name', ''), p.full_name), p.email, coalesce(nullif(a.data ->> 'phone', ''), p.phone), a.submitted_at, p.role, false, coalesce(a.data ->> 'tax_number', '') <> '', 'none',
           (select count(*) from public.translator_documents d where d.translator_id = p.id and d.status = 'pending')
      from public.translator_applications a join public.profiles p on p.id = a.user_id where a.status = 'pending' and p.role = 'client' and not coalesce(p.suspended, false)
  )
  select count(*), coalesce(jsonb_agg(jsonb_build_object('category', 'verification', 'code', case when ver then 'documents' when tax then 'account' else 'no_tax' end, 'level', case when ver or tax then 2 else 1 end,
           'entity_id', id, 'name', coalesce(full_name, ''), 'client_id', null, 'phone', coalesce(phone, ''), 'email', case when email ~ '\.invalid$' then '' else coalesce(email, '') end, 'docs', docs,
           'days', floor(extract(epoch from now() - created_at) / 86400)::integer, 'sort', created_at at time zone 'Europe/Berlin')), '[]')
    into n_ver, part from v where not ver or docs > 0 or sworn_status = 'pending';
  items := items || part;

  -- 5. Anmeldung: abgewiesene Telegram-Anmeldungen (abgelaufene Daten mit Stufe „info“ sind normal) und App-Fehler auf den Anmeldeseiten
  select count(*) into n_auth from public.security_audit_logs s where s.created_at >= since and (s.kind = 'web_login_code_wrong'
     or s.kind in ('auth_failed', 'rate_limited') and s.severity <> 'info' and s.details ->> 'fn' = 'telegram-auth');
  select count(*) into n_err from public.client_error_logs e where e.created_at >= since and not e.resolved and e.kind in ('js', 'net')
     and e.screen in ('start', 'login', 'register', 'email', 'passwort');
  if n_auth >= 3 then items := items || jsonb_build_object('category', 'auth_error', 'code', 'rejected', 'level', case when n_auth >= 10 then 3 else 2 end, 'entity_id', 'telegram-auth', 'count', n_auth, 'sort', now() at time zone 'Europe/Berlin'); end if;
  if n_err > 0 then items := items || jsonb_build_object('category', 'auth_error', 'code', 'app', 'level', case when n_err >= 10 then 3 else 2 end, 'entity_id', 'app-login', 'count', n_err, 'sort', now() at time zone 'Europe/Berlin'); end if;

  -- 6. Zahlen
  select count(*) into n_new from public.orders o where o.created_at >= since and to_jsonb(o) ->> 'team_parent_id' is null;
  select (select count(*) from public.clients c where c.created_at >= since and c.erased_at is null
            and (c.referred_by is not null or c.referred_by_name <> '' or exists (select 1 from public.gift_invites g where g.client_id = c.id)
                 or exists (select 1 from public.profiles p where p.id = c.profile_id and coalesce(p.invited_by, '') <> '')))
       + (select count(*) from public.profiles p where p.role = 'client' and p.created_at >= since and coalesce(p.invited_by, '') <> '' and not exists (select 1 from public.clients c where c.profile_id = p.id)) into n_ref;

  -- Reihenfolge: Stufe, dann Geld und Ruf vor Verwaltung, dann der früheste Termin
  select coalesce(jsonb_agg(y.x - 'sort' order by y.n), '[]') into part from (
    select x, row_number() over (order by (x ->> 'level')::integer desc, array_position(array['unmatched_order', 'dispute', 'unpaid_invoice', 'auth_error', 'verification'], x ->> 'category'), x ->> 'sort', x ->> 'entity_id') n
      from jsonb_array_elements(items) x) y where y.n <= 30;
  return jsonb_build_object('ok', true, 'at', now(), 'total', jsonb_array_length(items), 'urgent', (select count(*) from jsonb_array_elements(items) x where (x ->> 'level')::integer = 3), 'items', part,
    'quick_stats', jsonb_build_object('new_orders', n_new, 'pending_verifications', n_ver, 'open_invoices_count', n_inv, 'referral_signups', n_ref));
end $$;
revoke all on function public.razom_day_plan() from public, anon;
grant execute on function public.razom_day_plan() to authenticated;

notify pgrst, 'reload schema';
