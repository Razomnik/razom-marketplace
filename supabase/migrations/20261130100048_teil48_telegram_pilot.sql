-- =====================================================================================
-- RAZOM · Teil 48: Telegram Mini App, geschlossener Pilot (Einladungscodes), Steuernummer-Bestätigung,
--                  Ausschluss medizinischer Diagnosen (Art. 9 DSGVO) – Supabase Frankfurt (eu-central-1)
--
--   1. platform_settings: pilot_mode (geschlossener Pilot, keine Online-Zahlung), Bot-Name und Mini-App-Name
--   2. profiles: pilot_access, tax_verified (Steuernummer durch Admin bestätigt) – nur Admins/Serverfunktionen
--      dürfen diese Felder setzen; Rolle und Freischaltung kann ein Nutzer nicht selbst ändern
--   3. pilot_invites / pilot_invite_uses + RPCs pilot_status, pilot_invite_check, pilot_invite_redeem
--   4. telegram_links: Verknüpfung Telegram-Konto ↔ RAZOM-Konto (geschrieben nur von der Edge Function telegram-auth)
--   5. orders/offers: im Pilot nur mit Pilotzugang (restriktive RLS), kostenpflichtige Angebote und Zuweisungen
--      nur mit bestätigter Steuernummer (§ 14 Abs. 4 Nr. 2 UStG), keine Diagnosen in Beschreibung/Titel (Art. 9 DSGVO)
--
-- Wird automatisch per GitHub Action (.github/workflows/supabase-migrate.yml) beim Push nach main ausgeführt.
-- Manuell: Supabase → SQL Editor → gesamten Inhalt einfügen → Run. Mehrfach ausführbar (idempotent).
-- Ohne diese Migration funktioniert die App weiter (Pilot aus, fehlende Spalten werden übersprungen).
-- =====================================================================================

-- ---------- 0. Hilfsfunktionen ----------
create or replace function public.razom_is_admin() returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin');
$$;
grant execute on function public.razom_is_admin() to authenticated;

-- Serverfunktionen (security definer) setzen razom.trusted = '1' für die laufende Transaktion,
-- damit die Schutz-Trigger ihre Änderungen an geschützten Feldern zulassen.
create or replace function public.razom_trusted() returns boolean
  language sql stable as $$ select coalesce(current_setting('razom.trusted', true), '') = '1'; $$;

-- ---------- 1. platform_settings ----------
do $$ begin
  if to_regclass('public.platform_settings') is null then
    create table public.platform_settings (id text primary key default 'main', updated_at timestamptz default now());
    alter table public.platform_settings enable row level security;
    create policy platform_settings_read on public.platform_settings for select to anon, authenticated using (true);
    create policy platform_settings_admin_write on public.platform_settings for all to authenticated
      using (public.razom_is_admin()) with check (public.razom_is_admin());
    grant select on public.platform_settings to anon;
    grant select, insert, update on public.platform_settings to authenticated;
  end if;
end $$;
alter table public.platform_settings add column if not exists launch_promo_zero_fee boolean not null default false;
alter table public.platform_settings add column if not exists pilot_mode boolean not null default false;
alter table public.platform_settings add column if not exists telegram_bot_username text default '';   -- ohne @, z. B. razom_bot
alter table public.platform_settings add column if not exists telegram_app_name text default '';       -- Kurzname der Mini App (t.me/<bot>/<app>)
alter table public.platform_settings add column if not exists updated_at timestamptz default now();
do $$ begin
  insert into public.platform_settings (id) values ('main') on conflict do nothing;
exception when others then null;   -- abweichender Schlüsseltyp: Zeile legt die App beim ersten Speichern an
end $$;

-- Nur Admins dürfen Plattform-Einstellungen ändern (ergänzt vorhandene RLS-Regeln)
create or replace function public.platform_settings_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then
    return case when tg_op = 'DELETE' then old else new end;
  end if;
  raise exception 'RAZOM: Nur Administratoren dürfen Plattform-Einstellungen ändern.' using errcode = '42501';
end $$;
drop trigger if exists platform_settings_guard on public.platform_settings;
create trigger platform_settings_guard before insert or update or delete on public.platform_settings
  for each row execute function public.platform_settings_guard();

create or replace function public.razom_pilot_on() returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce(bool_or(pilot_mode), false) from public.platform_settings;
$$;
grant execute on function public.razom_pilot_on() to anon, authenticated;

-- ---------- 2. Profile ----------
alter table public.profiles add column if not exists pilot_access boolean not null default false;
alter table public.profiles add column if not exists pilot_invite_code text default '';
alter table public.profiles add column if not exists pilot_joined_at timestamptz;
alter table public.profiles add column if not exists tax_verified boolean not null default false;
alter table public.profiles add column if not exists tax_checked_at timestamptz;

-- Einmalig beim ersten Lauf: Wer schon freigeschaltet ist, wurde bei der Freischaltung mit Steuernummer geprüft.
do $$ begin
  if not exists (select 1 from public.profiles where tax_checked_at is not null) then
    update public.profiles set tax_verified = true, tax_checked_at = now()
     where role = 'translator' and is_verified and has_tax_number and coalesce(tax_number, '') <> '';
  end if;
end $$;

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
    if new.role = 'translator' then new.is_verified := false; end if;          -- Freischaltung nur durch Admin
    if new.role = 'admin' and lower(coalesce(new.email, '')) <> 'info@razomhilfe.de' then new.role := 'client'; end if;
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
drop trigger if exists profiles_teil48_guard on public.profiles;
create trigger profiles_teil48_guard before insert or update on public.profiles for each row execute function public.profiles_teil48_guard();

create or replace function public.razom_tax_ok(p_uid uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = p_uid and (p.role = 'admin' or (p.tax_verified and p.has_tax_number)));
$$;
grant execute on function public.razom_tax_ok(uuid) to authenticated;

-- ---------- 3. Einladungscodes für den geschlossenen Pilot ----------
create table if not exists public.pilot_invites (
  code        text primary key check (code ~ '^[A-Z0-9-]{6,32}$'),
  role        text not null default 'any' check (role in ('any', 'client', 'translator')),
  max_uses    integer not null default 1 check (max_uses between 1 and 1000),
  used_count  integer not null default 0 check (used_count >= 0),
  expires_at  timestamptz,
  note        text default '' check (char_length(coalesce(note, '')) <= 200),
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  revoked_at  timestamptz
);
create table if not exists public.pilot_invite_uses (
  user_id  uuid primary key references auth.users (id) on delete cascade,
  code     text not null references public.pilot_invites (code) on delete cascade,
  used_at  timestamptz not null default now()
);
alter table public.pilot_invites enable row level security;
alter table public.pilot_invite_uses enable row level security;
drop policy if exists pilot_invites_admin on public.pilot_invites;
create policy pilot_invites_admin on public.pilot_invites for all to authenticated
  using (public.razom_is_admin()) with check (public.razom_is_admin());
drop policy if exists pilot_invite_uses_read on public.pilot_invite_uses;
create policy pilot_invite_uses_read on public.pilot_invite_uses for select to authenticated
  using (user_id = auth.uid() or public.razom_is_admin());
revoke all on public.pilot_invites, public.pilot_invite_uses from anon;
grant select, insert, update, delete on public.pilot_invites to authenticated;
grant select on public.pilot_invite_uses to authenticated;

-- Öffentlicher Status (auch vor der Anmeldung): Pilot an/aus, Bot für die Mini App
create or replace function public.pilot_status() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'pilot_mode', public.razom_pilot_on(),
    'bot', coalesce((select telegram_bot_username from public.platform_settings where coalesce(telegram_bot_username, '') <> '' limit 1), ''),
    'app', coalesce((select telegram_app_name from public.platform_settings where coalesce(telegram_app_name, '') <> '' limit 1), ''));
$$;
grant execute on function public.pilot_status() to anon, authenticated;

create or replace function public.pilot_invite_norm(p text) returns text
  language sql immutable as $$ select upper(regexp_replace(coalesce(p, ''), '[^A-Za-z0-9-]', '', 'g')); $$;

-- Prüfung vor der Registrierung (verrät nur gültig/ungültig und die Rolle)
create or replace function public.pilot_invite_check(p_code text) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare i public.pilot_invites;
begin
  select * into i from public.pilot_invites where code = public.pilot_invite_norm(p_code);
  if i.code is null or i.revoked_at is not null then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if i.expires_at is not null and i.expires_at < now() then return jsonb_build_object('ok', false, 'reason', 'expired'); end if;
  if i.used_count >= i.max_uses then return jsonb_build_object('ok', false, 'reason', 'used'); end if;
  return jsonb_build_object('ok', true, 'role', i.role);
end $$;
grant execute on function public.pilot_invite_check(text) to anon, authenticated;

-- Einlösen nach der Registrierung: schaltet den Pilotzugang für das eigene Konto frei
create or replace function public.pilot_invite_redeem(p_code text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare i public.pilot_invites; me public.profiles; c text := public.pilot_invite_norm(p_code);
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into me from public.profiles where id = auth.uid();
  if me.id is null then return jsonb_build_object('ok', false, 'reason', 'profile'); end if;
  if me.pilot_access then return jsonb_build_object('ok', true, 'already', true); end if;
  select * into i from public.pilot_invites where code = c for update;
  if i.code is null or i.revoked_at is not null then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if i.expires_at is not null and i.expires_at < now() then return jsonb_build_object('ok', false, 'reason', 'expired'); end if;
  if i.used_count >= i.max_uses then return jsonb_build_object('ok', false, 'reason', 'used'); end if;
  if i.role <> 'any' and i.role <> me.role then return jsonb_build_object('ok', false, 'reason', 'role', 'role', i.role); end if;
  perform set_config('razom.trusted', '1', true);
  insert into public.pilot_invite_uses (user_id, code) values (me.id, i.code) on conflict (user_id) do nothing;
  update public.pilot_invites set used_count = used_count + 1 where code = i.code;
  update public.profiles set pilot_access = true, pilot_invite_code = i.code, pilot_joined_at = now() where id = me.id;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.pilot_invite_redeem(text) from public, anon;
grant execute on function public.pilot_invite_redeem(text) to authenticated;

-- ---------- 4. Telegram-Verknüpfung (Mini App) ----------
create table if not exists public.telegram_links (
  user_id            uuid primary key references auth.users (id) on delete cascade,
  telegram_id        bigint not null unique,
  telegram_username  text default '' check (char_length(coalesce(telegram_username, '')) <= 64),
  linked_at          timestamptz not null default now(),
  last_login_at      timestamptz
);
alter table public.telegram_links enable row level security;
drop policy if exists telegram_links_own_read on public.telegram_links;
create policy telegram_links_own_read on public.telegram_links for select to authenticated
  using (user_id = auth.uid() or public.razom_is_admin());
drop policy if exists telegram_links_own_delete on public.telegram_links;
create policy telegram_links_own_delete on public.telegram_links for delete to authenticated
  using (user_id = auth.uid() or public.razom_is_admin());
revoke all on public.telegram_links from anon;
grant select, delete on public.telegram_links to authenticated;
-- Anlegen/Ändern nur durch die Edge Function telegram-auth (Service Role) nach Prüfung der initData-Signatur

-- ---------- 5. Art. 9 DSGVO: keine Diagnosen in Aufträgen ----------
-- Gleiche Begriffsliste wie L48_DIAG_RE im Browser (dolmetscherhub_standalone.html, Teil 48)
create or replace function public.razom_has_diagnosis(p text) returns boolean
  language sql immutable as $$
  select translate(coalesce(p, ''), 'ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜАБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯІЇЄҐ', 'abcdefghijklmnopqrstuvwxyzäöüабвгдеёжзийклмнопрстуфхцчшщъыьэюяіїєґ')
         ~ '(^|[^a-z0-9äöüßа-яёіїєґ])(diagnos|icd|karzinom|tumor|metasta|leukäm|lymphom|hepatitis|diabet|depressi|schizophren|bipolar|demenz|alzheimer|parkinson|epilep|multiple sklerose|autis|tuberkulos|schlaganfall|herzinfarkt|chemotherap|psychose|suizid|abtreibung|schwangerschaftsabbruch|fehlgeburt|borderline|magersucht|bulimi|anorexi|alkoholsucht|drogensucht|krebs|діагноз|диагноз|пухлин|опухол|метастаз|лейкем|лейкоз|лімфом|лимфом|гепатит|діабет|диабет|депрес|шизофрен|біполяр|биполяр|деменц|альцгеймер|паркінсон|паркинсон|епілеп|эпилеп|склероз|аутизм|туберкульоз|туберкул[её]з|інсульт|инсульт|інфаркт|инфаркт|хіміотерап|химиотерап|психоз|суїцид|суицид|аборт|викидень|выкидыш|(hiv|aids|adhs|ptbs|ptsd|chemo|рак(у|а|ом|е|и|ові)?|віл(у|ом)?|вич|снід(у)?|спид(а|ом)?|[a-tv-z][0-9]{2}\.[0-9]{1,2})([^a-z0-9äöüßа-яёіїєґ]|$))';
$$;

alter table public.orders add column if not exists is_pilot boolean not null default false;

-- Tolerante Umwandlung (Spalten können je nach Schema text oder uuid/numeric sein)
create or replace function public.razom_uuid(p text) returns uuid
  language sql immutable as $$
  select case when p ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then p::uuid end;
$$;
create or replace function public.razom_num(p text) returns numeric
  language sql immutable as $$
  select case when replace(coalesce(p, ''), ',', '.') ~ '^-?[0-9]+(\.[0-9]+)?$' then replace(p, ',', '.')::numeric else 0 end;
$$;

create or replace function public.orders_teil48_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare n jsonb := to_jsonb(new); o jsonb; txt text; tid uuid; price numeric;
begin
  if tg_op = 'UPDATE' then o := to_jsonb(old); end if;
  -- Art. 9 DSGVO
  txt := coalesce(n->>'description', '') || ' ' || coalesce(n->>'event_title', '');
  if (o is null or txt is distinct from coalesce(o->>'description', '') || ' ' || coalesce(o->>'event_title', ''))
     and public.razom_has_diagnosis(txt) then
    raise exception 'RAZOM_ART9: Bitte keine Diagnosen oder Krankheitsbezeichnungen eintragen.' using errcode = '22023';
  end if;
  -- Pilot-Kennzeichen setzt der Server
  if tg_op = 'INSERT' then new.is_pilot := public.razom_pilot_on();
  elsif auth.uid() is not null and not public.razom_is_admin() then new.is_pilot := old.is_pilot; end if;
  -- Kostenpflichtige Zuweisung nur mit bestätigter Steuernummer
  tid := public.razom_uuid(n->>'translator_id');
  price := public.razom_num(n->>'agreed_price');
  if auth.uid() is not null and tid is not null and price > 0
     and (o is null or tid is distinct from public.razom_uuid(o->>'translator_id') or price is distinct from public.razom_num(o->>'agreed_price'))
     and not public.razom_tax_ok(tid) then
    raise exception 'RAZOM_TAX: Der Dolmetscher hat noch keine bestätigte Steuernummer.' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists orders_teil48_guard on public.orders;
create trigger orders_teil48_guard before insert or update on public.orders for each row execute function public.orders_teil48_guard();

create or replace function public.offers_teil48_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare n jsonb := to_jsonb(new); o jsonb; price numeric;
begin
  if tg_op = 'UPDATE' then o := to_jsonb(old); end if;
  price := public.razom_num(n->>'price');
  if auth.uid() is not null and price > 0
     and (o is null or price is distinct from public.razom_num(o->>'price'))
     and not public.razom_tax_ok(public.razom_uuid(n->>'translator_id')) then
    raise exception 'RAZOM_TAX: Kostenpflichtige Angebote erst nach Bestätigung der Steuernummer.' using errcode = '42501';
  end if;
  return new;
end $$;
do $$ begin
  if to_regclass('public.offers') is not null then
    execute 'drop trigger if exists offers_teil48_guard on public.offers';
    execute 'create trigger offers_teil48_guard before insert or update on public.offers for each row execute function public.offers_teil48_guard()';
  end if;
end $$;

-- ---------- 6. Geschlossener Pilot: neue Aufträge/Angebote nur mit Pilotzugang ----------
create or replace function public.razom_pilot_ok() returns boolean
  language sql stable security definer set search_path = public as $$
  select not public.razom_pilot_on()
      or exists (select 1 from public.profiles p where p.id = auth.uid() and (p.pilot_access or p.role = 'admin'));
$$;
grant execute on function public.razom_pilot_ok() to anon, authenticated;
do $$ begin
  if to_regclass('public.orders') is not null then
    execute 'drop policy if exists orders_pilot_gate on public.orders';
    execute 'create policy orders_pilot_gate on public.orders as restrictive for insert to public with check (public.razom_pilot_ok())';
  end if;
  if to_regclass('public.offers') is not null then
    execute 'drop policy if exists offers_pilot_gate on public.offers';
    execute 'create policy offers_pilot_gate on public.offers as restrictive for insert to public with check (public.razom_pilot_ok())';
  end if;
end $$;

create index if not exists profiles_pilot_idx on public.profiles (pilot_access) where pilot_access;

-- Kontrolle:
--   select public.pilot_status();
--   select code, role, used_count, max_uses, expires_at, revoked_at from public.pilot_invites order by created_at desc;
--   select id, full_name, has_tax_number, tax_verified, tax_checked_at from public.profiles where role = 'translator';
--   select public.razom_has_diagnosis('Arzttermin, Innere Medizin'), public.razom_has_diagnosis('Diagnose F32.1');
