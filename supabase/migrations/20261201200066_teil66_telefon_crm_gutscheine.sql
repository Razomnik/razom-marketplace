-- RAZOM · Teil 66: Anmeldung per Telefonnummer (Telegram request_contact), CRM-Kundenkartei, Änderungsanträge,
--                  Einmal-Gutscheine und mobile Concierge-CRM für den Admin
--   * razom_phone_norm(): Telefonnummern einheitlich als +49… / +380… (Leerzeichen, „.00“ aus Tabellen, 00-Präfix, nationale Formate)
--   * client_tariffs: Tarif-/Rabattstufen (Razom Familie, Razom Freunde, Razom Standart, Immer 20€ bis 1,5 Stunde)
--   * clients: Kundenkartei (auch Kunden ohne App-Konto), legacy_crm_id (Import aus der alten CRM), referred_by, Zähler,
--     DSGVO-Einwilligung, Sperre (Hausverbot), interne Notiz. Kunden lesen ihre Karte nur über my_client() (Notiz bleibt intern).
--     Telefonnummer ist bewusst NICHT eindeutig (Familien mit gemeinsamer Nummer) – bei mehreren Treffern wählt der Kunde.
--   * profile_change_requests: Name/Telefon ändert der Kunde nur per Antrag; Admin bestätigt in der App oder per Bot-Knopf.
--   * client_coupons: Einmal-Gutscheine (persönlich, Promo-Code, Geburtstag) – ein Gutschein pro Anfrage, Rückgabe bei Storno.
--   * Geburtstagsgutschein (Teil 64) läuft jetzt über client_coupons (nur mit DSGVO-Einwilligung).
--   * CRM-RPCs für den Admin (crm_*), Auftrag selbst übernehmen, Telegram-Admin-Zuordnung für den Knopf „Admin-Panel“.
-- Personenbezogene Bestandsdaten werden NICHT hier importiert (öffentliches Repository) – Seed nur im SQL-Editor.
-- Idempotent.

-- ---------- 0. Telefonnummer normalisieren ----------
create or replace function public.razom_phone_norm(p text) returns text
  language plpgsql immutable set search_path = public as $$
declare x text := trim(coalesce(p, ''));
begin
  x := regexp_replace(x, '\.0+$', '');                  -- 491793983834.00 (aus Tabellen)
  x := regexp_replace(x, '[^0-9+]', '', 'g');
  if x = '' then return ''; end if;
  if left(x, 2) = '00' then x := '+' || substr(x, 3); end if;
  if left(x, 1) = '+' then x := '+' || regexp_replace(substr(x, 2), '\D', '', 'g');
  elsif x ~ '^0(39|50|63|66|67|68|73|91|92|93|94|95|96|97|98|99)\d{7}$' then x := '+38' || x;     -- UA national 0XX XXX XX XX
  elsif x ~ '^0[1-9]\d{5,13}$' then x := '+49' || substr(x, 2);                                    -- DE national 0151 …
  elsif x ~ '^[1-9]\d{9,14}$' then x := '+' || x;                                                  -- international ohne + (Telegram)
  else return ''; end if;
  if x ~ '^\+380\d{9}$' or x ~ '^\+49\d{6,13}$' or x ~ '^\+[1-9]\d{7,14}$' then return x; end if;
  return '';
end $$;
grant execute on function public.razom_phone_norm(text) to anon, authenticated, service_role;

-- ---------- 1. Tarife / Rabattstufen ----------
create table if not exists public.client_tariffs (
  key               text primary key check (key ~ '^[a-z0-9_]{2,30}$'),
  name              text not null check (char_length(name) between 2 and 80),
  discount_percent  numeric(5, 2) not null default 0 check (discount_percent between 0 and 100),
  includes          text not null default '' check (char_length(includes) <= 600),
  sort              integer not null default 0,
  active            boolean not null default true,
  updated_at        timestamptz not null default now()
);
alter table public.client_tariffs enable row level security;
drop policy if exists client_tariffs_read on public.client_tariffs;
create policy client_tariffs_read on public.client_tariffs for select to authenticated using (true);
drop policy if exists client_tariffs_admin on public.client_tariffs;
create policy client_tariffs_admin on public.client_tariffs for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.client_tariffs from anon;
grant select, insert, update, delete on public.client_tariffs to authenticated;
insert into public.client_tariffs (key, name, discount_percent, includes, sort) values
  ('familie',  'Razom Familie',            0, '', 10),
  ('freunde',  'Razom Freunde',            0, '', 20),
  ('standart', 'Razom Standart',           0, '', 30),
  ('flat20',   'Immer 20€ bis 1,5 Stunde', 0, 'Pauschal 20,00 € für Termine bis 1,5 Stunden.', 40)
on conflict (key) do nothing;

-- ---------- 2. Kundenkartei ----------
create table if not exists public.clients (
  id                    uuid primary key default gen_random_uuid(),
  legacy_crm_id         text unique check (legacy_crm_id is null or legacy_crm_id ~ '^[A-Za-z0-9_-]{3,40}$'),
  full_name             text not null check (char_length(full_name) between 1 and 160),
  phone                 text not null default '' check (char_length(phone) <= 40),
  phone_norm            text generated always as (public.razom_phone_norm(phone)) stored,
  email                 text not null default '' check (char_length(email) <= 160),
  telegram_username     text not null default '' check (char_length(telegram_username) <= 80),
  street                text not null default '' check (char_length(street) <= 160),
  house_number          text not null default '' check (char_length(house_number) <= 20),
  postal_code           text not null default '' check (char_length(postal_code) <= 10),
  city                  text not null default '' check (char_length(city) <= 80),
  birth_date            date check (birth_date is null or birth_date between date '1900-01-01' and date '2100-01-01'),
  tariff_key            text references public.client_tariffs (key) on update cascade on delete set null,
  referred_by           uuid references public.clients (id) on delete set null,
  referred_by_name      text not null default '' check (char_length(referred_by_name) <= 160),
  referrals_count       integer not null default 0 check (referrals_count between 0 and 10000),
  orders_count          integer not null default 0 check (orders_count between 0 and 100000),
  balance_eur           numeric(10, 2) not null default 0 check (balance_eur between -100000 and 100000),   -- nur solange kein App-Konto verknüpft ist
  gdpr_consent          boolean not null default false,
  gdpr_consent_at       timestamptz,
  gdpr_consent_source   text not null default '' check (gdpr_consent_source in ('', 'paper', 'oral', 'app', 'legacy')),
  is_blocked            boolean not null default false,
  admin_note            text not null default '' check (char_length(admin_note) <= 4000),
  profile_id            uuid unique references public.profiles (id) on delete set null,
  birthday_coupon_year  integer,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);
create index if not exists clients_phone_norm on public.clients (phone_norm) where phone_norm <> '';
create index if not exists clients_referred_by on public.clients (referred_by);
create index if not exists clients_name on public.clients (lower(full_name));
alter table public.clients enable row level security;
drop policy if exists clients_admin on public.clients;
create policy clients_admin on public.clients for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.clients from anon;
grant select, insert, update, delete on public.clients to authenticated;

-- Journal: auch Buchungen für Kunden ohne App-Konto
alter table public.client_balance_log add column if not exists client_id uuid references public.clients (id) on delete cascade;
alter table public.client_balance_log alter column profile_id drop not null;
create index if not exists client_balance_log_client on public.client_balance_log (client_id, created_at desc);
alter table public.client_balance_log drop constraint if exists client_balance_log_kind_check;
do $$ begin
  alter table public.client_balance_log add constraint client_balance_log_kind_check
    check (kind in ('admin', 'order_credit', 'order_refund', 'birthday', 'birthday_expired', 'referral', 'system', 'crm_transfer'));
exception when duplicate_object then null; end $$;

-- Profil: Standard-Erinnerungen des Kunden (Teil 63) und Telegram-Admin-Zuordnung
alter table public.profiles add column if not exists reminder_defaults text[] not null default array['24h', '2h']::text[];
do $$ begin
  alter table public.profiles add constraint profiles_teil66_rem_chk check (reminder_defaults <@ array['1w', '24h', '2h', '1h']::text[]);
exception when duplicate_object then null; end $$;

create table if not exists public.admin_telegram (
  telegram_id  bigint primary key,
  profile_id   uuid not null references public.profiles (id) on delete cascade,
  created_at   timestamptz not null default now()
);
alter table public.admin_telegram enable row level security;
drop policy if exists admin_telegram_admin on public.admin_telegram;
create policy admin_telegram_admin on public.admin_telegram for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.admin_telegram from anon;
grant select, insert, update, delete on public.admin_telegram to authenticated;

-- Vom Bot bestätigte Telefonnummern (Kontakt geteilt im Chat mit @RazomApp) – nur Service Role
create table if not exists public.telegram_phone_verifications (
  telegram_id  bigint primary key,
  phone        text not null,
  first_name   text not null default '',
  last_name    text not null default '',
  verified_at  timestamptz not null default now()
);
alter table public.telegram_phone_verifications enable row level security;
revoke all on public.telegram_phone_verifications from anon, authenticated;

-- ---------- 3. Abgleich Kundenkarte ↔ App-Profil ----------
create or replace function public.razom_addr(s text, h text, z text, c text) returns text
  language sql immutable as $$
  select trim(both ', ' from concat_ws(', ', nullif(trim(concat_ws(' ', nullif(s, ''), nullif(h, ''))), ''), nullif(trim(concat_ws(' ', nullif(z, ''), nullif(c, ''))), '')));
$$;

-- Karte → Profil (nur wenn verknüpft). Name/Telefon/Tarif/Zähler sind im Profil geschützt und werden hier gesetzt.
create or replace function public.razom_client_push(p_client uuid) returns void
  language plpgsql security definer set search_path = public as $$
declare c public.clients; tf public.client_tariffs; refs integer; ref_pid uuid;
begin
  select * into c from public.clients where id = p_client;
  if not found or c.profile_id is null then return; end if;
  if c.tariff_key is not null then select * into tf from public.client_tariffs where key = c.tariff_key; end if;
  select greatest(c.referrals_count, (select count(*) from public.clients x where x.referred_by = c.id)) into refs;
  select r.profile_id into ref_pid from public.clients r where r.id = c.referred_by;
  perform set_config('razom.trusted', '1', true); perform set_config('razom.sync', '1', true);
  update public.profiles p set
    full_name = c.full_name,
    phone = coalesce(nullif(c.phone_norm, ''), p.phone),
    street = c.street, house_number = c.house_number, postal_code = c.postal_code, city = c.city,
    address = coalesce(nullif(public.razom_addr(c.street, c.house_number, c.postal_code, c.city), ''), p.address),
    birth_date = c.birth_date,
    orders_count = c.orders_count, referrals_count = refs,
    referred_by = case when ref_pid is not null then ref_pid::text else p.referred_by end,
    discount_name = coalesce(tf.name, ''), discount_percent = coalesce(tf.discount_percent, 0), discount_includes = coalesce(tf.includes, '')
  where p.id = c.profile_id;
  perform set_config('razom.trusted', '', true); perform set_config('razom.sync', '', true);
end $$;
revoke all on function public.razom_client_push(uuid) from public, anon, authenticated;

create or replace function public.clients_teil66_touch() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  new.email := lower(trim(new.email)); new.full_name := trim(new.full_name);
  new.telegram_username := regexp_replace(trim(new.telegram_username), '^https?://t\.me/', '@');
  if new.gdpr_consent and new.gdpr_consent_at is null then new.gdpr_consent_at := now(); end if;
  if not new.gdpr_consent then new.gdpr_consent_at := null; new.gdpr_consent_source := ''; end if;
  if new.referred_by = new.id then new.referred_by := null; end if;
  return new;
end $$;
drop trigger if exists clients_teil66_touch on public.clients;
create trigger clients_teil66_touch before insert or update on public.clients for each row execute function public.clients_teil66_touch();

create or replace function public.clients_teil66_push() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('razom.sync', true), '') = '1' then return null; end if;
  if new.profile_id is not null then perform public.razom_client_push(new.id); end if;
  -- „Hat N empfohlen“ beim Empfehlenden aktualisieren
  if new.referred_by is not null and (tg_op = 'INSERT' or new.referred_by is distinct from old.referred_by) then
    perform public.razom_client_push(new.referred_by);
  end if;
  return null;
end $$;
drop trigger if exists clients_teil66_push on public.clients;
create trigger clients_teil66_push after insert or update on public.clients for each row execute function public.clients_teil66_push();

-- Tarif geändert (Name/Prozent/Leistungen) → alle verknüpften Profile mit diesem Tarif aktualisieren
create or replace function public.client_tariffs_teil66_push() returns trigger
  language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  for cid in select id from public.clients where tariff_key = new.key and profile_id is not null loop
    perform public.razom_client_push(cid);
  end loop;
  return null;
end $$;
drop trigger if exists client_tariffs_teil66_push on public.client_tariffs;
create trigger client_tariffs_teil66_push after update on public.client_tariffs for each row execute function public.client_tariffs_teil66_push();

-- Profil → Karte (Kunde ändert Anschrift/Geburtsdatum im Kabinett, Empfehlung per App)
create or replace function public.profiles_teil66_pull() returns trigger
  language plpgsql security definer set search_path = public as $$
declare cid uuid; rc uuid;
begin
  if coalesce(current_setting('razom.sync', true), '') = '1' or new.role is distinct from 'client' then return null; end if;
  select id into cid from public.clients where profile_id = new.id;
  if cid is null then
    if tg_op = 'INSERT' then   -- neues App-Konto: Karte anlegen (Einwilligung über AGB/Datenschutz bei der Registrierung)
      perform set_config('razom.sync', '1', true);
      insert into public.clients (full_name, phone, street, house_number, postal_code, city, birth_date, profile_id, gdpr_consent, gdpr_consent_source)
      values (coalesce(nullif(trim(new.full_name), ''), 'Kunde'), coalesce(new.phone, ''), coalesce(new.street, ''), coalesce(new.house_number, ''),
              coalesce(new.postal_code, ''), coalesce(new.city, ''), new.birth_date, new.id, true, 'app')
      on conflict (profile_id) do nothing;
      perform set_config('razom.sync', '', true);
    end if;
    return null;
  end if;
  if tg_op = 'UPDATE' and (new.street, new.house_number, new.postal_code, new.city, new.birth_date, new.referred_by)
       is not distinct from (old.street, old.house_number, old.postal_code, old.city, old.birth_date, old.referred_by) then return null; end if;
  if coalesce(new.referred_by, '') <> '' then select c.id into rc from public.clients c where c.profile_id::text = new.referred_by; end if;
  perform set_config('razom.sync', '1', true);
  update public.clients set street = coalesce(new.street, ''), house_number = coalesce(new.house_number, ''), postal_code = coalesce(new.postal_code, ''),
         city = coalesce(new.city, ''), birth_date = new.birth_date, referred_by = coalesce(referred_by, rc)
   where id = cid;
  perform set_config('razom.sync', '', true);
  return null;
end $$;
drop trigger if exists profiles_teil66_pull on public.profiles;
create trigger profiles_teil66_pull after insert or update on public.profiles for each row execute function public.profiles_teil66_pull();

-- Schutz: Name und Telefon ändert ein verknüpfter Kunde nur per Antrag (profile_change_requests)
create or replace function public.profiles_teil66_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() or old.role is distinct from 'client' then return new; end if;
  if exists (select 1 from public.clients c where c.profile_id = old.id) then
    new.full_name := old.full_name; new.phone := old.phone; new.phone_verified := old.phone_verified;
  end if;
  return new;
end $$;
drop trigger if exists profiles_teil66_guard on public.profiles;
create trigger profiles_teil66_guard before update on public.profiles for each row execute function public.profiles_teil66_guard();

-- ---------- 4. Anfragen-Zähler: Karte zählt weiter (Bestand aus der alten CRM + neue Anfragen) ----------
create or replace function public.orders_teil62_count() returns trigger
  language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if new.client_id is not null then
    select id into cid from public.clients where profile_id::text = new.client_id::text;
    perform set_config('razom.trusted', '1', true);
    if cid is not null then
      update public.clients set orders_count = orders_count + 1 where id = cid;   -- Trigger überträgt den Zähler ins Profil
    else
      update public.profiles p set orders_count = (select count(*) from public.orders o where o.client_id::text = p.id::text) where p.id::text = new.client_id::text;
    end if;
    perform set_config('razom.trusted', '', true);
  end if;
  return null;
end $$;

-- Gesperrte Kunden (Hausverbot) können keine Anfrage anlegen
create or replace function public.orders_teil66_blocked() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and not public.razom_is_admin() and new.client_id is not null
     and exists (select 1 from public.clients c where c.profile_id::text = new.client_id::text and c.is_blocked) then
    raise exception 'RAZOM_BLOCKED: Bitte wenden Sie sich direkt an RAZOM.' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists orders_teil66_blocked on public.orders;
create trigger orders_teil66_blocked before insert on public.orders for each row execute function public.orders_teil66_blocked();

-- ---------- 5. Bestand: App-Kunden bekommen eine Karte ----------
do $$
begin
  perform set_config('razom.sync', '1', true);
  insert into public.clients (full_name, phone, street, house_number, postal_code, city, birth_date, orders_count, referrals_count, balance_eur,
                              profile_id, gdpr_consent, gdpr_consent_at, gdpr_consent_source, birthday_coupon_year, admin_note)
  select coalesce(nullif(trim(p.full_name), ''), 'Kunde'), coalesce(p.phone, ''), coalesce(p.street, ''), coalesce(p.house_number, ''), coalesce(p.postal_code, ''),
         coalesce(p.city, ''), case when p.birth_date between date '1900-01-01' and date '2100-01-01' then p.birth_date end,
         coalesce(p.orders_count, 0), coalesce(p.referrals_count, 0), 0, p.id, true, coalesce(p.created_at, now()), 'app', p.birthday_coupon_year,
         left(coalesce((select n.admin_note from public.client_admin_notes n where n.profile_id = p.id), ''), 4000)
    from public.profiles p
   where p.role = 'client' and not exists (select 1 from public.clients c where c.profile_id = p.id);
  update public.clients c set referred_by = r.id
    from public.profiles p, public.clients r
   where c.profile_id = p.id and c.referred_by is null and coalesce(p.referred_by, '') <> '' and r.profile_id::text = p.referred_by;
  perform set_config('razom.sync', '', true);
end $$;

-- ---------- 6. Verknüpfung beim Telefon-Login (Edge Function telegram-auth, Service Role) ----------
-- p_client null → neue Karte. Liefert die Karten-ID.
create or replace function public.razom_client_link(p_client uuid, p_profile uuid, p_phone text, p_name text, p_consent boolean) returns uuid
  language plpgsql security definer set search_path = public as $$
declare c public.clients; auto public.clients; bal numeric;
begin
  select * into auto from public.clients where profile_id = p_profile;
  if p_client is null then
    if auto.id is not null then p_client := auto.id;
    else
      perform set_config('razom.sync', '1', true);
      insert into public.clients (full_name, phone, profile_id) values (coalesce(nullif(trim(p_name), ''), 'Kunde'), coalesce(p_phone, ''), p_profile) returning id into p_client;
      perform set_config('razom.sync', '', true);
    end if;
  elsif auto.id is not null and auto.id <> p_client then
    -- leere Automatik-Karte des neuen Profils auflösen (Daten stehen in der Bestandskarte)
    update public.client_balance_log set client_id = p_client where client_id = auto.id;
    update public.client_coupons set client_id = p_client where client_id = auto.id;
    delete from public.clients where id = auto.id;
  end if;
  select * into c from public.clients where id = p_client for update;
  if not found then raise exception 'RAZOM: Karte nicht gefunden'; end if;
  if c.profile_id is not null and c.profile_id <> p_profile then raise exception 'RAZOM: Karte ist bereits verknüpft'; end if;
  update public.clients set profile_id = p_profile,
         phone = case when coalesce(phone_norm, '') = '' then coalesce(p_phone, '') else phone end,
         gdpr_consent = gdpr_consent or coalesce(p_consent, false),
         gdpr_consent_source = case when gdpr_consent then gdpr_consent_source when coalesce(p_consent, false) then 'app' else '' end
   where id = p_client;
  -- Guthaben der Karte ins App-Konto übernehmen (Journal)
  select balance_eur into bal from public.clients where id = p_client;
  if coalesce(bal, 0) <> 0 then
    perform set_config('razom.trusted', '1', true); perform set_config('razom.ledger_kind', 'crm_transfer', true);
    perform set_config('razom.ledger_note', 'Übernahme aus der Kundenkartei', true);
    update public.profiles set balance_eur = balance_eur + bal where id = p_profile;
    perform set_config('razom.sync', '1', true);
    update public.clients set balance_eur = 0 where id = p_client;
    perform set_config('razom.sync', '', true);
    perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_note', '', true);
  end if;
  update public.client_balance_log set profile_id = p_profile where client_id = p_client and profile_id is null;
  perform public.razom_client_push(p_client);
  if public.razom_phone_norm(p_phone) <> '' then   -- Nummer hat Telegram bestätigt (eigener Kontakt)
    perform set_config('razom.trusted', '1', true);
    update public.profiles set phone_verified = true where id = p_profile and phone = public.razom_phone_norm(p_phone);
    perform set_config('razom.trusted', '', true);
  end if;
  return p_client;
end $$;
revoke all on function public.razom_client_link(uuid, uuid, text, text, boolean) from public, anon, authenticated;
grant execute on function public.razom_client_link(uuid, uuid, text, text, boolean) to service_role;

-- Ledger-Trigger (Teil 62) kennt jetzt auch crm_transfer
create or replace function public.profiles_teil62_ledger() returns trigger
  language plpgsql security definer set search_path = public as $$
declare k text := coalesce(nullif(current_setting('razom.ledger_kind', true), ''), case when public.razom_is_admin() then 'admin' else 'system' end);
begin
  if new.balance_eur is distinct from old.balance_eur or new.birthday_coupon_eur is distinct from old.birthday_coupon_eur then
    insert into public.client_balance_log (profile_id, client_id, delta_balance, delta_coupon, balance_after, kind, order_id, note)
    values (new.id, (select c.id from public.clients c where c.profile_id = new.id), new.balance_eur - old.balance_eur, new.birthday_coupon_eur - old.birthday_coupon_eur, new.balance_eur,
            case when k in ('admin', 'order_credit', 'order_refund', 'birthday', 'birthday_expired', 'referral', 'system', 'crm_transfer') then k else 'system' end,
            coalesce(current_setting('razom.ledger_order', true), ''), left(coalesce(current_setting('razom.ledger_note', true), ''), 300));
  end if;
  return null;
end $$;

-- ---------- 7. Änderungsanträge (Name / Telefon) ----------
create table if not exists public.profile_change_requests (
  id            uuid primary key default gen_random_uuid(),
  client_id     uuid not null references public.clients (id) on delete cascade,
  profile_id    uuid references public.profiles (id) on delete set null,
  field_name    text not null check (field_name in ('full_name', 'phone')),
  old_value     text not null default '' check (char_length(old_value) <= 160),
  new_value     text not null check (char_length(new_value) between 1 and 160),
  status        text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at    timestamptz not null default now(),
  decided_at    timestamptz,
  decided_by    uuid,
  decided_via   text not null default '' check (decided_via in ('', 'app', 'telegram')),
  admin_msgs    jsonb not null default '[]'::jsonb     -- [{chat, msg}] – Bot-Nachrichten an Admins (zum Aktualisieren nach der Entscheidung)
);
create unique index if not exists pcr_one_pending on public.profile_change_requests (client_id, field_name) where status = 'pending';
create index if not exists pcr_status on public.profile_change_requests (status, created_at desc);
alter table public.profile_change_requests enable row level security;
drop policy if exists pcr_read on public.profile_change_requests;
create policy pcr_read on public.profile_change_requests for select to authenticated using (profile_id = auth.uid() or public.razom_is_admin());
revoke all on public.profile_change_requests from anon;
grant select on public.profile_change_requests to authenticated;

create or replace function public.request_profile_change(p_field text, p_value text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; v text := trim(coalesce(p_value, '')); old text; rid uuid;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if p_field = 'full_name' then
    v := regexp_replace(v, '\s+', ' ', 'g');
    if char_length(v) < 2 or char_length(v) > 120 or v ~ '[<>{}\[\]\\]' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    old := c.full_name;
  elsif p_field = 'phone' then
    v := public.razom_phone_norm(v);
    if v = '' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    old := coalesce(nullif(c.phone_norm, ''), c.phone);
  else return jsonb_build_object('ok', false, 'reason', 'field'); end if;
  if v = old then return jsonb_build_object('ok', false, 'reason', 'same'); end if;
  update public.profile_change_requests set new_value = v, old_value = old, created_at = now(), admin_msgs = '[]'::jsonb
   where client_id = c.id and field_name = p_field and status = 'pending' returning id into rid;
  if rid is null then
    insert into public.profile_change_requests (client_id, profile_id, field_name, old_value, new_value) values (c.id, auth.uid(), p_field, old, v) returning id into rid;
  end if;
  return jsonb_build_object('ok', true, 'id', rid, 'value', v);
end $$;
revoke all on function public.request_profile_change(text, text) from public, anon;
grant execute on function public.request_profile_change(text, text) to authenticated;

-- Entscheidung: Service Role (Bot-Knopf) oder Admin (App, Wrapper unten)
create or replace function public.razom_pcr_decide(p_id uuid, p_approve boolean, p_actor uuid, p_via text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r public.profile_change_requests; c public.clients;
begin
  select * into r from public.profile_change_requests where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if r.status <> 'pending' then return jsonb_build_object('ok', false, 'reason', 'decided', 'status', r.status); end if;
  update public.profile_change_requests set status = case when p_approve then 'approved' else 'rejected' end, decided_at = now(), decided_by = p_actor,
         decided_via = case when p_via in ('app', 'telegram') then p_via else '' end
   where id = p_id;
  if p_approve then
    if r.field_name = 'full_name' then update public.clients set full_name = r.new_value where id = r.client_id;
    else
      update public.clients set phone = r.new_value where id = r.client_id;
      perform set_config('razom.trusted', '1', true);
      update public.profiles set phone_verified = true where id = (select profile_id from public.clients where id = r.client_id);
      perform set_config('razom.trusted', '', true);
    end if;
  end if;
  select * into c from public.clients where id = r.client_id;
  return jsonb_build_object('ok', true, 'status', case when p_approve then 'approved' else 'rejected' end, 'field', r.field_name, 'new_value', r.new_value,
                            'old_value', r.old_value, 'profile_id', c.profile_id, 'client_id', c.id, 'name', c.full_name, 'admin_msgs', r.admin_msgs);
end $$;
revoke all on function public.razom_pcr_decide(uuid, boolean, uuid, text) from public, anon, authenticated;
grant execute on function public.razom_pcr_decide(uuid, boolean, uuid, text) to service_role;

create or replace function public.pcr_decide(p_id uuid, p_approve boolean) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return public.razom_pcr_decide(p_id, p_approve, auth.uid(), 'app');
end $$;
revoke all on function public.pcr_decide(uuid, boolean) from public, anon;
grant execute on function public.pcr_decide(uuid, boolean) to authenticated;

-- ---------- 8. Einmal-Gutscheine ----------
create table if not exists public.client_coupons (
  id                uuid primary key default gen_random_uuid(),
  client_id         uuid references public.clients (id) on delete cascade,     -- null = allgemeiner Promo-Code
  parent_id         uuid references public.client_coupons (id) on delete set null,
  kind              text not null default 'personal' check (kind in ('personal', 'promo', 'birthday')),
  code              text check (code is null or code ~ '^[A-Z0-9_-]{3,30}$'),
  title             text not null check (char_length(title) between 2 and 80),
  amount_eur        numeric(10, 2) not null default 0 check (amount_eur between 0 and 1000),
  discount_percent  numeric(5, 2) not null default 0 check (discount_percent between 0 and 100),
  is_used           boolean not null default false,
  used_order_id     text,
  used_at           timestamptz,
  activated_at      timestamptz,
  max_uses          integer check (max_uses is null or max_uses between 1 and 100000),
  uses_count        integer not null default 0,
  expires_at        date,
  notified_at       timestamptz,
  created_at        timestamptz not null default now(),
  created_by        uuid default auth.uid(),
  constraint client_coupons_value_chk check ((amount_eur > 0) <> (discount_percent > 0)),
  constraint client_coupons_promo_chk check ((client_id is null) = (kind = 'promo')),
  constraint client_coupons_code_chk check (kind <> 'promo' or code is not null)
);
create unique index if not exists client_coupons_code_uq on public.client_coupons (code) where kind = 'promo';
create unique index if not exists client_coupons_parent_uq on public.client_coupons (client_id, parent_id) where parent_id is not null;
create index if not exists client_coupons_client on public.client_coupons (client_id, is_used, expires_at);
alter table public.client_coupons enable row level security;
drop policy if exists client_coupons_read on public.client_coupons;
create policy client_coupons_read on public.client_coupons for select to authenticated
  using (public.razom_is_admin() or (client_id is not null and client_id in (select c.id from public.clients c where c.profile_id = auth.uid())));
drop policy if exists client_coupons_admin on public.client_coupons;
create policy client_coupons_admin on public.client_coupons for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.client_coupons from anon;
grant select, insert, update, delete on public.client_coupons to authenticated;

alter table public.orders add column if not exists coupon_id uuid;
alter table public.orders add column if not exists coupon_title text not null default '';
alter table public.orders add column if not exists coupon_eur numeric(10, 2) not null default 0;
alter table public.orders add column if not exists coupon_percent numeric(5, 2) not null default 0;

-- Gutschein-Spalten setzt nur die RPC
create or replace function public.orders_teil66_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then new.coupon_id := null; new.coupon_title := ''; new.coupon_eur := 0; new.coupon_percent := 0;
  else new.coupon_id := old.coupon_id; new.coupon_title := old.coupon_title; new.coupon_eur := old.coupon_eur; new.coupon_percent := old.coupon_percent; end if;
  return new;
end $$;
drop trigger if exists orders_teil66_guard on public.orders;
create trigger orders_teil66_guard before insert or update on public.orders for each row execute function public.orders_teil66_guard();

-- Promo-Code einlösen → persönliche Kopie
create or replace function public.redeem_promo_code(p_code text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pr public.client_coupons; nid uuid; k text := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  select * into pr from public.client_coupons where kind = 'promo' and code = k for update;
  if not found or (pr.expires_at is not null and pr.expires_at < (now() at time zone 'Europe/Berlin')::date) then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if pr.max_uses is not null and pr.uses_count >= pr.max_uses then return jsonb_build_object('ok', false, 'reason', 'exhausted'); end if;
  if exists (select 1 from public.client_coupons where client_id = c.id and parent_id = pr.id) then return jsonb_build_object('ok', false, 'reason', 'already'); end if;
  insert into public.client_coupons (client_id, parent_id, kind, code, title, amount_eur, discount_percent, expires_at, activated_at, created_by)
  values (c.id, pr.id, 'personal', pr.code, pr.title, pr.amount_eur, pr.discount_percent, pr.expires_at, now(), auth.uid()) returning id into nid;
  update public.client_coupons set uses_count = uses_count + 1 where id = pr.id;
  return jsonb_build_object('ok', true, 'id', nid, 'title', pr.title);
end $$;
revoke all on function public.redeem_promo_code(text) from public, anon;
grant execute on function public.redeem_promo_code(text) to authenticated;

create or replace function public.activate_coupon(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  update public.client_coupons k set activated_at = coalesce(activated_at, now())
   where k.id = p_id and k.client_id in (select c.id from public.clients c where c.profile_id = auth.uid());
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.activate_coupon(uuid) from public, anon;
grant execute on function public.activate_coupon(uuid) to authenticated;

-- Einen Gutschein auf eine offene eigene Anfrage anwenden
create or replace function public.apply_client_coupon(p_order text, p_coupon uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; k public.client_coupons; c public.clients; eur numeric := 0;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select id, client_id, status, coupon_id, estimate_max into o from public.orders where id::text = p_order for update;
  if not found or o.client_id::text <> auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if coalesce(o.status, '') <> 'offen' or o.coupon_id is not null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  select * into k from public.client_coupons where id = p_coupon and client_id = c.id for update;
  if not found or k.is_used then return jsonb_build_object('ok', false, 'reason', 'coupon'); end if;
  if k.expires_at is not null and k.expires_at < (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'expired'); end if;
  if k.amount_eur > 0 then eur := case when coalesce(o.estimate_max, 0) > 0 then least(k.amount_eur, o.estimate_max) else k.amount_eur end; end if;
  update public.client_coupons set is_used = true, used_order_id = p_order, used_at = now(), activated_at = coalesce(activated_at, now()) where id = k.id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set coupon_id = k.id, coupon_title = k.title, coupon_eur = eur, coupon_percent = k.discount_percent where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'title', k.title, 'eur', eur, 'percent', k.discount_percent);
end $$;
revoke all on function public.apply_client_coupon(text, uuid) from public, anon;
grant execute on function public.apply_client_coupon(text, uuid) to authenticated;

-- Storno: Gutschein zurückgeben (solange gültig)
create or replace function public.orders_teil66_refund() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'storniert' and coalesce(old.status, '') <> 'storniert' and old.coupon_id is not null then
    update public.client_coupons set is_used = false, used_order_id = null, used_at = null
     where id = old.coupon_id and (expires_at is null or expires_at >= (now() at time zone 'Europe/Berlin')::date);
    new.coupon_id := null; new.coupon_title := ''; new.coupon_eur := 0; new.coupon_percent := 0;
  end if;
  return new;
end $$;
drop trigger if exists orders_teil66_refund on public.orders;
create trigger orders_teil66_refund before update of status on public.orders for each row execute function public.orders_teil66_refund();

-- ---------- 9. Geburtstag (Teil 64) über client_coupons – nur Kunden mit DSGVO-Einwilligung ----------
create or replace function public.razom_birthday_run() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  d date := (now() at time zone 'Europe/Berlin')::date;
  y integer := extract(year from (now() at time zone 'Europe/Berlin'))::int;
  amt numeric := coalesce((select birthday_coupon_amount from public.platform_settings limit 1), 20);
  days integer := coalesce((select birthday_coupon_days from public.platform_settings limit 1), 30);
  feb28 boolean := extract(month from d) = 2 and extract(day from d) = 28 and not (y % 4 = 0 and (y % 100 <> 0 or y % 400 = 0));
  res jsonb := '[]'::jsonb; c record; n_exp integer := 0;
begin
  perform set_config('razom.trusted', '1', true);
  -- alte Profil-Gutscheine (vor Teil 66) verfallen lassen
  perform set_config('razom.ledger_kind', 'birthday_expired', true);
  update public.profiles set birthday_coupon_eur = 0 where birthday_coupon_eur > 0 and birthday_coupon_until < d;
  get diagnostics n_exp = row_count;
  perform set_config('razom.ledger_kind', '', true);
  if amt > 0 then
    for c in
      select x.id, x.profile_id, split_part(x.full_name, ' ', 1) as first_name from public.clients x
       where x.birth_date is not null and x.gdpr_consent and not x.is_blocked and coalesce(x.birthday_coupon_year, 0) <> y
         and ((extract(month from x.birth_date) = extract(month from d) and extract(day from x.birth_date) = extract(day from d))
              or (feb28 and extract(month from x.birth_date) = 2 and extract(day from x.birth_date) = 29))
    loop
      insert into public.client_coupons (client_id, kind, title, amount_eur, expires_at, created_by)
      values (c.id, 'birthday', 'Geburtstagsgutschein', amt, d + days, null);
      perform set_config('razom.sync', '1', true);
      update public.clients set birthday_coupon_year = y where id = c.id;
      perform set_config('razom.sync', '', true);
      res := res || jsonb_build_array(jsonb_build_object('id', c.profile_id, 'client_id', c.id, 'name', c.first_name, 'amount', amt, 'until', d + days));
    end loop;
  end if;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('date', d, 'granted', res, 'expired', n_exp);
end $$;
revoke all on function public.razom_birthday_run() from public, anon, authenticated;
grant execute on function public.razom_birthday_run() to service_role;

-- ---------- 10. Kundensicht ----------
create or replace function public.my_client() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare c public.clients; tf public.client_tariffs; today date := (now() at time zone 'Europe/Berlin')::date;
begin
  if auth.uid() is null then return null; end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return null; end if;
  if c.tariff_key is not null then select * into tf from public.client_tariffs where key = c.tariff_key; end if;
  return jsonb_build_object(
    'id', c.id, 'full_name', c.full_name, 'phone', coalesce(nullif(c.phone_norm, ''), c.phone), 'email', c.email,
    'street', c.street, 'house_number', c.house_number, 'postal_code', c.postal_code, 'city', c.city, 'birth_date', c.birth_date,
    'tariff', case when tf.key is null then null else jsonb_build_object('key', tf.key, 'name', tf.name, 'percent', tf.discount_percent, 'includes', tf.includes) end,
    'orders_count', c.orders_count, 'referrals', greatest(c.referrals_count, (select count(*) from public.clients x where x.referred_by = c.id)),
    'gdpr_consent', c.gdpr_consent, 'blocked', c.is_blocked,
    'coupons', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'kind', k.kind, 'title', k.title, 'amount_eur', k.amount_eur, 'discount_percent', k.discount_percent,
                         'expires_at', k.expires_at, 'is_used', k.is_used, 'used_at', k.used_at, 'activated_at', k.activated_at,
                         'valid', not k.is_used and (k.expires_at is null or k.expires_at >= today)) order by k.is_used, k.expires_at nulls last, k.created_at desc)
                         from public.client_coupons k where k.client_id = c.id and (not k.is_used or k.used_at > now() - interval '90 days')), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'field', r.field_name, 'new_value', r.new_value, 'status', r.status, 'created_at', r.created_at, 'decided_at', r.decided_at) order by r.created_at desc)
                          from public.profile_change_requests r where r.client_id = c.id and (r.status = 'pending' or r.decided_at > now() - interval '14 days')), '[]'::jsonb));
end $$;
revoke all on function public.my_client() from public, anon;
grant execute on function public.my_client() to authenticated;

-- Kunde ändert sofort: Rechnungsanschrift, E-Mail, Geburtsdatum, Standard-Erinnerungen
create or replace function public.my_client_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare cid uuid; bd date; em text := lower(trim(coalesce(p->>'email', ''))); rem text[];
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select id into cid from public.clients where profile_id = auth.uid();
  if cid is null then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then return jsonb_build_object('ok', false, 'reason', 'email'); end if;
  if coalesce(p->>'birth_date', '') <> '' then
    bd := (p->>'birth_date')::date;
    if bd < date '1900-01-01' or bd > current_date then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end if;
  end if;
  if p ? 'reminder_defaults' then
    select coalesce(array_agg(x), '{}') into rem from jsonb_array_elements_text(p->'reminder_defaults') x where x in ('1w', '24h', '2h', '1h');
  end if;
  update public.clients set email = em, birth_date = bd,
         street = left(trim(coalesce(p->>'street', '')), 160), house_number = left(trim(coalesce(p->>'house_number', '')), 20),
         postal_code = left(trim(coalesce(p->>'postal_code', '')), 10), city = left(trim(coalesce(p->>'city', '')), 80)
   where id = cid;                                                                     -- Trigger überträgt ins Profil
  if rem is not null then update public.profiles set reminder_defaults = rem where id = auth.uid(); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_client_save(jsonb) from public, anon;
grant execute on function public.my_client_save(jsonb) to authenticated;

-- ---------- 11. Concierge-CRM (nur Admin) ----------
create or replace function public.crm_clients() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare today date := (now() at time zone 'Europe/Berlin')::date;
begin
  if not public.razom_is_admin() then raise exception 'RAZOM: nur Admin' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id', c.id, 'legacy_crm_id', c.legacy_crm_id, 'full_name', c.full_name, 'phone', c.phone, 'phone_norm', c.phone_norm, 'email', c.email,
    'telegram_username', c.telegram_username, 'street', c.street, 'house_number', c.house_number, 'postal_code', c.postal_code, 'city', c.city,
    'birth_date', c.birth_date, 'tariff_key', c.tariff_key, 'referred_by', c.referred_by,
    'referred_by_label', coalesce((select r.full_name from public.clients r where r.id = c.referred_by), nullif(c.referred_by_name, '')),
    'referrals_count', c.referrals_count, 'referrals_actual', (select count(*) from public.clients x where x.referred_by = c.id),
    'orders_count', c.orders_count,
    'balance', case when p.id is not null then p.balance_eur else c.balance_eur end,
    'coupons_active', (select count(*) from public.client_coupons k where k.client_id = c.id and not k.is_used and (k.expires_at is null or k.expires_at >= today)),
    'gdpr_consent', c.gdpr_consent, 'gdpr_consent_at', c.gdpr_consent_at, 'gdpr_consent_source', c.gdpr_consent_source,
    'is_blocked', c.is_blocked, 'admin_note', c.admin_note, 'profile_id', c.profile_id,
    'tg_linked', exists (select 1 from public.telegram_links l where l.user_id = c.profile_id),
    'pending', (select count(*) from public.profile_change_requests q where q.client_id = c.id and q.status = 'pending'),
    'created_at', c.created_at) order by c.is_blocked, lower(c.full_name))
    from public.clients c left join public.profiles p on p.id = c.profile_id), '[]'::jsonb);
end $$;
revoke all on function public.crm_clients() from public, anon;
grant execute on function public.crm_clients() to authenticated;

-- Karte speichern / neu anlegen (p.id leer → neu)
create or replace function public.crm_client_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare cid uuid := nullif(p->>'id', '')::uuid; ref uuid := nullif(p->>'referred_by', '')::uuid; tk text := nullif(p->>'tariff_key', '');
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if char_length(trim(coalesce(p->>'full_name', ''))) < 1 then return jsonb_build_object('ok', false, 'reason', 'name'); end if;
  if coalesce(p->>'phone', '') <> '' and public.razom_phone_norm(p->>'phone') = '' then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;
  if cid is null then
    insert into public.clients (full_name) values (trim(p->>'full_name')) returning id into cid;
  end if;
  update public.clients set
    full_name = left(trim(p->>'full_name'), 160),
    phone = coalesce(nullif(public.razom_phone_norm(p->>'phone'), ''), trim(coalesce(p->>'phone', ''))),
    email = left(coalesce(p->>'email', ''), 160), telegram_username = left(coalesce(p->>'telegram_username', ''), 80),
    street = left(coalesce(p->>'street', ''), 160), house_number = left(coalesce(p->>'house_number', ''), 20),
    postal_code = left(coalesce(p->>'postal_code', ''), 10), city = left(coalesce(p->>'city', ''), 80),
    birth_date = nullif(p->>'birth_date', '')::date,
    tariff_key = tk,
    referred_by = case when ref = cid then null else ref end,
    referred_by_name = left(coalesce(p->>'referred_by_name', ''), 160),
    referrals_count = greatest(0, coalesce(nullif(p->>'referrals_count', '')::int, 0)),
    orders_count = greatest(0, coalesce(nullif(p->>'orders_count', '')::int, 0)),
    is_blocked = coalesce((p->>'is_blocked')::boolean, false),
    admin_note = left(coalesce(p->>'admin_note', ''), 4000)
  where id = cid;
  return jsonb_build_object('ok', true, 'id', cid);
end $$;
revoke all on function public.crm_client_save(jsonb) from public, anon;
grant execute on function public.crm_client_save(jsonb) to authenticated;

create or replace function public.crm_adjust_balance(p_client uuid, p_delta numeric, p_note text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; nb numeric; d numeric := round(coalesce(p_delta, 0), 2); n text := left(trim(coalesce(p_note, '')), 300);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if d = 0 or abs(d) > 10000 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  select * into c from public.clients where id = p_client for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if c.profile_id is not null then
    perform set_config('razom.ledger_kind', 'admin', true); perform set_config('razom.ledger_note', n, true);
    update public.profiles set balance_eur = balance_eur + d where id = c.profile_id returning balance_eur into nb;
    perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_note', '', true);
  else
    perform set_config('razom.sync', '1', true);
    update public.clients set balance_eur = balance_eur + d where id = c.id returning balance_eur into nb;
    perform set_config('razom.sync', '', true);
    insert into public.client_balance_log (profile_id, client_id, delta_balance, balance_after, kind, note) values (null, c.id, d, nb, 'admin', n);
  end if;
  return jsonb_build_object('ok', true, 'balance', nb);
end $$;
revoke all on function public.crm_adjust_balance(uuid, numeric, text) from public, anon;
grant execute on function public.crm_adjust_balance(uuid, numeric, text) to authenticated;

create or replace function public.crm_set_tariff(p_client uuid, p_tariff text) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if nullif(p_tariff, '') is not null and not exists (select 1 from public.client_tariffs where key = p_tariff) then return jsonb_build_object('ok', false, 'reason', 'tariff'); end if;
  update public.clients set tariff_key = nullif(p_tariff, '') where id = p_client;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.crm_set_tariff(uuid, text) from public, anon;
grant execute on function public.crm_set_tariff(uuid, text) to authenticated;

-- Einwilligung (mündlich/Papier) bestätigen oder widerrufen
create or replace function public.crm_confirm_gdpr(p_client uuid, p_source text, p_on boolean) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  update public.clients set gdpr_consent = coalesce(p_on, true), gdpr_consent_at = case when coalesce(p_on, true) then now() end,
         gdpr_consent_source = case when coalesce(p_on, true) then (case when p_source in ('paper', 'oral', 'app', 'legacy') then p_source else 'oral' end) else '' end
   where id = p_client;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.crm_confirm_gdpr(uuid, text, boolean) from public, anon;
grant execute on function public.crm_confirm_gdpr(uuid, text, boolean) to authenticated;

-- Gutschein ausgeben (p_client null + p_code → Promo-Code)
create or replace function public.crm_issue_coupon(p_client uuid, p_title text, p_amount numeric, p_percent numeric, p_expires date, p_code text, p_max_uses integer) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare nid uuid; k text := nullif(upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g')), '');
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if (coalesce(p_amount, 0) > 0) = (coalesce(p_percent, 0) > 0) then return jsonb_build_object('ok', false, 'reason', 'value'); end if;
  if p_expires is not null and p_expires < (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'expires'); end if;
  if p_client is null and k is null then return jsonb_build_object('ok', false, 'reason', 'code'); end if;
  if p_client is null and exists (select 1 from public.client_coupons where kind = 'promo' and code = k) then return jsonb_build_object('ok', false, 'reason', 'code_taken'); end if;
  insert into public.client_coupons (client_id, kind, code, title, amount_eur, discount_percent, expires_at, max_uses, created_by)
  values (p_client, case when p_client is null then 'promo' else 'personal' end, k, left(trim(coalesce(p_title, '')), 80),
          round(coalesce(p_amount, 0), 2), round(coalesce(p_percent, 0), 2), p_expires, case when p_client is null then p_max_uses end, auth.uid())
  returning id into nid;
  return jsonb_build_object('ok', true, 'id', nid);
end $$;
revoke all on function public.crm_issue_coupon(uuid, text, numeric, numeric, date, text, integer) from public, anon;
grant execute on function public.crm_issue_coupon(uuid, text, numeric, numeric, date, text, integer) to authenticated;

-- Auftrag selbst übernehmen: Standard-Dolmetscher (bzw. der Admin selbst, falls er auch Dolmetscher ist)
create or replace function public.crm_take_order(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare tid text; tname text; st text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select status into st from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if coalesce(st, '') <> 'offen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select default_translator_id into tid from public.platform_settings where coalesce(default_translator_id, '') <> '' limit 1;
  if coalesce(tid, '') = '' then return jsonb_build_object('ok', false, 'reason', 'no_default'); end if;
  select full_name into tname from public.profiles where id::text = tid;
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = tid::uuid, preferred_translator_id = tid::uuid, translator_name = coalesce(tname, ''), status = 'angenommen', accepted_at = now()
   where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'translator_id', tid, 'translator_name', coalesce(tname, ''));
end $$;
revoke all on function public.crm_take_order(text) from public, anon;
grant execute on function public.crm_take_order(text) to authenticated;

-- ---------- 12. Telegram-Login per Telefonnummer: Kandidaten (Edge Function, Service Role) ----------
create or replace function public.razom_phone_candidates(p_phone text) returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'full_name', c.full_name, 'linked', c.profile_id is not null, 'profile_id', c.profile_id,
                   'blocked', c.is_blocked, 'gdpr', c.gdpr_consent) order by c.profile_id nulls first, c.created_at), '[]'::jsonb)
    from public.clients c where c.phone_norm = public.razom_phone_norm(p_phone) and c.phone_norm <> '';
$$;
revoke all on function public.razom_phone_candidates(text) from public, anon, authenticated;
grant execute on function public.razom_phone_candidates(text) to service_role;

-- Prüfen:
--   select public.razom_phone_norm('+49 179 398 38 34'), public.razom_phone_norm('491793983834.00'), public.razom_phone_norm('0151 1947 3619'), public.razom_phone_norm('0992986035');
--   select full_name, phone_norm, gdpr_consent, profile_id from public.clients order by created_at desc limit 20;
--   select * from public.profile_change_requests order by created_at desc limit 20;
--   select * from public.client_coupons order by created_at desc limit 20;
