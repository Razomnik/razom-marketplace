-- RAZOM · Teil 62: Kunden-App im Fokus – Kundenkarte, Treueprogramm, Standard-Dolmetscher, Hub-Schalter
--   * profiles: Geburtsdatum, Anschrift, Anfragen-Zähler, Guthaben, Empfehlungen, Rabatt-Stufe, Geburtstagsgutschein
--   * client_admin_notes: interne Notiz des Admins (Kunden können ihre eigene Profilzeile lesen – darum eigene Tabelle)
--   * client_balance_log: Journal jeder Guthaben-/Gutschein-Bewegung
--   * RPC claim_referral(code), apply_client_credit(order); Rückbuchung bei Storno
--   * platform_settings: quick_rate_min/max (25/35 €), marketplace_public, default_translator_id, Gruppen-IDs, Gutschein
--   * orders: neue Anfragen gehen standardmäßig an den Standard-Dolmetscher (preferred_translator_id)
--   * Rumänisch aus dem Profil des Standard-Dolmetschers (Mykola Fedorinskyi) entfernen
-- Idempotent. platform_settings.id kann integer oder text sein (Teil 60): nie id = 'main' vergleichen ohne ::text.

-- ---------- 1. Spalten der Kundenkarte ----------
alter table public.profiles add column if not exists birth_date date;
alter table public.profiles add column if not exists street text default '';
alter table public.profiles add column if not exists house_number text default '';
alter table public.profiles add column if not exists postal_code text default '';
alter table public.profiles add column if not exists city text default '';
alter table public.profiles add column if not exists orders_count integer not null default 0;
alter table public.profiles add column if not exists balance_eur numeric(10, 2) not null default 0;
alter table public.profiles add column if not exists referral_code text;
alter table public.profiles add column if not exists referred_by_code text default '';
alter table public.profiles add column if not exists referred_by text default '';
alter table public.profiles add column if not exists referrals_count integer not null default 0;
alter table public.profiles add column if not exists discount_percent numeric(5, 2) not null default 0;
alter table public.profiles add column if not exists discount_name text default '';
alter table public.profiles add column if not exists discount_includes text default '';
alter table public.profiles add column if not exists birthday_coupon_eur numeric(10, 2) not null default 0;
alter table public.profiles add column if not exists birthday_coupon_until date;
alter table public.profiles add column if not exists birthday_coupon_year integer;
do $$ begin
  alter table public.profiles add constraint profiles_teil62_discount_chk check (discount_percent between 0 and 100);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.profiles add constraint profiles_teil62_texts_chk
    check (char_length(coalesce(discount_name, '')) <= 80 and char_length(coalesce(discount_includes, '')) <= 600);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.profiles add constraint profiles_teil62_money_chk
    check (balance_eur between -100000 and 100000 and birthday_coupon_eur between 0 and 1000);
exception when duplicate_object then null; end $$;

-- ---------- 2. Interne Notiz des Admins ----------
create table if not exists public.client_admin_notes (
  profile_id  uuid primary key references public.profiles (id) on delete cascade,
  admin_note  text not null default '' check (char_length(admin_note) <= 4000),
  updated_at  timestamptz not null default now(),
  updated_by  uuid default auth.uid()
);
alter table public.client_admin_notes enable row level security;
drop policy if exists client_admin_notes_admin on public.client_admin_notes;
create policy client_admin_notes_admin on public.client_admin_notes for all to authenticated
  using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.client_admin_notes from anon;
grant select, insert, update, delete on public.client_admin_notes to authenticated;

-- ---------- 3. Journal der Guthaben-Bewegungen ----------
create table if not exists public.client_balance_log (
  id             bigserial primary key,
  profile_id     uuid not null references public.profiles (id) on delete cascade,
  delta_balance  numeric(10, 2) not null default 0,
  delta_coupon   numeric(10, 2) not null default 0,
  balance_after  numeric(10, 2),
  kind           text not null default 'admin' check (kind in ('admin', 'order_credit', 'order_refund', 'birthday', 'birthday_expired', 'referral', 'system')),
  order_id       text default '',
  note           text default '' check (char_length(coalesce(note, '')) <= 300),
  created_at     timestamptz not null default now(),
  created_by     uuid default auth.uid()
);
create index if not exists client_balance_log_profile on public.client_balance_log (profile_id, created_at desc);
alter table public.client_balance_log enable row level security;
drop policy if exists client_balance_log_read on public.client_balance_log;
create policy client_balance_log_read on public.client_balance_log for select to authenticated
  using (profile_id = auth.uid() or public.razom_is_admin());
revoke all on public.client_balance_log from anon;
grant select on public.client_balance_log to authenticated;

-- ---------- 4. Empfehlungscode ----------
create or replace function public.razom_new_ref_code() returns text
  language plpgsql volatile security definer set search_path = public as $$
declare c text; i integer := 0;
begin
  loop
    c := 'RAZOM-' || lpad((1000 + floor(random() * 9000))::int::text, 4, '0');
    exit when not exists (select 1 from public.profiles where referral_code = c);
    i := i + 1;
    if i > 200 then c := 'RAZOM-' || (10000 + floor(random() * 89999))::int::text; exit; end if;
  end loop;
  return c;
end $$;

-- ---------- 5. Schutz-Trigger: geschützte Felder nur Server/Admin ----------
create or replace function public.profiles_teil62_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if new.birth_date is not null and (new.birth_date < date '1900-01-01' or new.birth_date > current_date) then
    raise exception 'RAZOM: Geburtsdatum ungültig' using errcode = '22007';
  end if;
  new.referral_code := nullif(upper(trim(coalesce(new.referral_code, ''))), '');
  if tg_op = 'UPDATE' and old.referral_code is not null and not (public.razom_trusted() or public.razom_is_admin() or auth.uid() is null) then
    new.referral_code := old.referral_code;                                   -- einmal vergeben, bleibt stabil
  end if;
  if new.referral_code is null or exists (select 1 from public.profiles x where x.referral_code = new.referral_code and x.id <> new.id) then
    new.referral_code := public.razom_new_ref_code();
  end if;
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.orders_count := 0; new.balance_eur := 0; new.referrals_count := 0;
    new.discount_percent := 0; new.discount_name := ''; new.discount_includes := '';
    new.birthday_coupon_eur := 0; new.birthday_coupon_until := null; new.birthday_coupon_year := null;
    new.referred_by := '';
    if coalesce(new.referred_by_code, '') <> '' then                         -- Code aus dem Registrierungsformular
      select x.id::text into v from public.profiles x where x.referral_code = upper(trim(new.referred_by_code)) and x.id <> new.id limit 1;
      new.referred_by := coalesce(v, '');
    end if;
  else
    new.orders_count := old.orders_count; new.balance_eur := old.balance_eur; new.referrals_count := old.referrals_count;
    new.discount_percent := old.discount_percent; new.discount_name := old.discount_name; new.discount_includes := old.discount_includes;
    new.birthday_coupon_eur := old.birthday_coupon_eur; new.birthday_coupon_until := old.birthday_coupon_until; new.birthday_coupon_year := old.birthday_coupon_year;
    new.referred_by := old.referred_by;
  end if;
  return new;
end $$;
drop trigger if exists profiles_teil62_guard on public.profiles;
create trigger profiles_teil62_guard before insert or update on public.profiles for each row execute function public.profiles_teil62_guard();

-- Zähler „hat N Personen empfohlen“ beim Empfehlenden aktuell halten
create or replace function public.profiles_teil62_refcount() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.referred_by, '') <> '' and (tg_op = 'INSERT' or coalesce(old.referred_by, '') is distinct from new.referred_by) then
    perform set_config('razom.trusted', '1', true);
    update public.profiles r set referrals_count = (select count(*) from public.profiles c where c.referred_by = r.id::text)
      where r.id::text = new.referred_by;
    perform set_config('razom.trusted', '', true);
  end if;
  return null;
end $$;
drop trigger if exists profiles_teil62_refcount on public.profiles;
create trigger profiles_teil62_refcount after insert or update of referred_by on public.profiles for each row execute function public.profiles_teil62_refcount();

-- Journal: jede Änderung von Guthaben oder Gutschein (Admin, RPC, Cron) protokollieren
create or replace function public.profiles_teil62_ledger() returns trigger
  language plpgsql security definer set search_path = public as $$
declare k text := coalesce(nullif(current_setting('razom.ledger_kind', true), ''), case when public.razom_is_admin() then 'admin' else 'system' end);
begin
  if new.balance_eur is distinct from old.balance_eur or new.birthday_coupon_eur is distinct from old.birthday_coupon_eur then
    insert into public.client_balance_log (profile_id, delta_balance, delta_coupon, balance_after, kind, order_id, note)
    values (new.id, new.balance_eur - old.balance_eur, new.birthday_coupon_eur - old.birthday_coupon_eur, new.balance_eur,
            case when k in ('admin', 'order_credit', 'order_refund', 'birthday', 'birthday_expired', 'referral', 'system') then k else 'system' end,
            coalesce(current_setting('razom.ledger_order', true), ''), left(coalesce(current_setting('razom.ledger_note', true), ''), 300));
  end if;
  return null;
end $$;
drop trigger if exists profiles_teil62_ledger on public.profiles;
create trigger profiles_teil62_ledger after update of balance_eur, birthday_coupon_eur on public.profiles for each row execute function public.profiles_teil62_ledger();

-- Vorhandene Konten: Empfehlungscode nachtragen
do $$ begin
  perform set_config('razom.trusted', '1', true);
  update public.profiles set referral_code = public.razom_new_ref_code() where coalesce(referral_code, '') = '';
  -- doppelte Codes (früher im Browser erzeugt): ältestes Konto behält den Code
  update public.profiles p set referral_code = public.razom_new_ref_code()
    from (select id, row_number() over (partition by referral_code order by created_at nulls last, id) as rn from public.profiles where referral_code is not null) d
    where p.id = d.id and d.rn > 1;
  perform set_config('razom.trusted', '', true);
end $$;
create unique index if not exists profiles_referral_code_uq on public.profiles (referral_code) where referral_code is not null;

-- ---------- 6. Empfehlung nachträglich (Telegram-Link ref-RAZOM-1234) ----------
create or replace function public.claim_referral(p_code text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me public.profiles; v uuid; c text := upper(trim(coalesce(p_code, '')));
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into me from public.profiles where id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'profile'); end if;
  if coalesce(me.referred_by, '') <> '' then return jsonb_build_object('ok', false, 'reason', 'already'); end if;
  if coalesce(me.orders_count, 0) > 0 and me.created_at < now() - interval '1 day' then return jsonb_build_object('ok', false, 'reason', 'too_late'); end if;
  select id into v from public.profiles where referral_code = c and id <> auth.uid();
  if v is null then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set referred_by = v::text, referred_by_code = c where id = auth.uid();
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.claim_referral(text) from public, anon;
grant execute on function public.claim_referral(text) to authenticated;

-- ---------- 7. Anfragen-Zähler ----------
create or replace function public.orders_teil62_count() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.client_id is not null then
    perform set_config('razom.trusted', '1', true);
    update public.profiles p set orders_count = (select count(*) from public.orders o where o.client_id::text = p.id::text)
      where p.id::text = new.client_id::text;
    perform set_config('razom.trusted', '', true);
  end if;
  return null;
end $$;
drop trigger if exists orders_teil62_count on public.orders;
create trigger orders_teil62_count after insert on public.orders for each row execute function public.orders_teil62_count();
do $$ begin
  perform set_config('razom.trusted', '1', true);
  update public.profiles p set orders_count = s.n from (select client_id::text as cid, count(*) as n from public.orders where client_id is not null group by 1) s
    where p.id::text = s.cid and p.orders_count is distinct from s.n;
  perform set_config('razom.trusted', '', true);
end $$;

-- ---------- 8. Guthaben/Gutschein auf eine Anfrage anrechnen ----------
alter table public.orders add column if not exists credit_applied_eur numeric(10, 2) not null default 0;
alter table public.orders add column if not exists credit_coupon_eur numeric(10, 2) not null default 0;
alter table public.orders add column if not exists estimate_max numeric(10, 2);

create or replace function public.apply_client_credit(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; p public.profiles; cp numeric := 0; bal numeric := 0; cap numeric; c numeric; b numeric;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select id, client_id, status, credit_applied_eur, estimate_max into o from public.orders where id::text = p_order for update;
  if not found or o.client_id::text <> auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if coalesce(o.status, '') <> 'offen' or coalesce(o.credit_applied_eur, 0) > 0 then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into p from public.profiles where id = auth.uid() for update;
  if p.birthday_coupon_eur > 0 and p.birthday_coupon_until >= current_date then cp := p.birthday_coupon_eur; end if;
  bal := greatest(coalesce(p.balance_eur, 0), 0);
  cap := case when coalesce(o.estimate_max, 0) > 0 then o.estimate_max else cp + bal end;
  c := least(cp, cap); b := least(bal, greatest(cap - c, 0));
  if c + b <= 0 then return jsonb_build_object('ok', false, 'reason', 'empty'); end if;
  perform set_config('razom.trusted', '1', true);
  perform set_config('razom.ledger_kind', 'order_credit', true); perform set_config('razom.ledger_order', p_order, true);
  update public.profiles set birthday_coupon_eur = birthday_coupon_eur - c, balance_eur = balance_eur - b where id = auth.uid();
  update public.orders set credit_applied_eur = c + b, credit_coupon_eur = c where id::text = p_order;
  perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_order', '', true);
  return jsonb_build_object('ok', true, 'applied', c + b, 'coupon', c, 'balance', b);
end $$;
revoke all on function public.apply_client_credit(text) from public, anon;
grant execute on function public.apply_client_credit(text) to authenticated;

-- Storno: angerechnetes Guthaben zurückbuchen (Gutschein nur, solange er noch gültig ist)
create or replace function public.orders_teil62_refund() returns trigger
  language plpgsql security definer set search_path = public as $$
declare cc numeric := coalesce(old.credit_coupon_eur, 0); cb numeric := coalesce(old.credit_applied_eur, 0) - coalesce(old.credit_coupon_eur, 0); ok boolean;
begin
  if new.status = 'storniert' and coalesce(old.status, '') <> 'storniert' and coalesce(old.credit_applied_eur, 0) > 0 and new.client_id is not null then
    perform set_config('razom.trusted', '1', true);
    perform set_config('razom.ledger_kind', 'order_refund', true); perform set_config('razom.ledger_order', new.id::text, true);
    select birthday_coupon_until >= current_date into ok from public.profiles where id::text = new.client_id::text;
    update public.profiles set balance_eur = balance_eur + cb, birthday_coupon_eur = birthday_coupon_eur + case when coalesce(ok, false) then cc else 0 end
      where id::text = new.client_id::text;
    perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_order', '', true);
    new.credit_applied_eur := 0; new.credit_coupon_eur := 0;
  end if;
  return new;
end $$;
drop trigger if exists orders_teil62_refund on public.orders;
create trigger orders_teil62_refund before update of status on public.orders for each row execute function public.orders_teil62_refund();

-- Anrechnung nur über die RPC (Kunden dürfen die Spalten nicht selbst setzen)
create or replace function public.orders_teil62_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then new.credit_applied_eur := 0; new.credit_coupon_eur := 0;
  else new.credit_applied_eur := old.credit_applied_eur; new.credit_coupon_eur := old.credit_coupon_eur; end if;   -- Storno setzt danach orders_teil62_refund zurück
  return new;
end $$;
drop trigger if exists orders_teil62_guard on public.orders;
create trigger orders_teil62_guard before insert or update on public.orders for each row execute function public.orders_teil62_guard();

-- ---------- 9. Plattform-Einstellungen ----------
alter table public.platform_settings add column if not exists quick_rate_min numeric(10, 2) not null default 25;
alter table public.platform_settings add column if not exists quick_rate_max numeric(10, 2) not null default 35;
alter table public.platform_settings add column if not exists marketplace_public boolean not null default false;
alter table public.platform_settings add column if not exists default_translator_id text default '';
alter table public.platform_settings add column if not exists news_group_id text default '';
alter table public.platform_settings add column if not exists translators_group_id text default '';
alter table public.platform_settings add column if not exists birthday_coupon_amount numeric(10, 2) not null default 20;
alter table public.platform_settings add column if not exists birthday_coupon_days integer not null default 30;
do $$ begin
  alter table public.platform_settings add constraint platform_settings_teil62_chk check (
    quick_rate_min between 0 and 500 and quick_rate_max between 0 and 500 and quick_rate_max >= quick_rate_min
    and birthday_coupon_amount between 0 and 200 and birthday_coupon_days between 1 and 365
    and coalesce(news_group_id, '') ~ '^(-?[0-9]{5,20}|@[A-Za-z0-9_]{5,32})?$'
    and coalesce(translators_group_id, '') ~ '^(-?[0-9]{5,20}|@[A-Za-z0-9_]{5,32})?$');
exception when duplicate_object then null; end $$;

-- Standard-Dolmetscher: Mykola Fedorinskyi (nur wenn noch nichts eingetragen ist)
update public.platform_settings s set default_translator_id = x.id::text
  from (select id from public.profiles where role = 'translator' and full_name ilike '%fedorinsk%' order by created_at limit 1) x
  where coalesce(s.default_translator_id, '') = '';

-- Öffentlicher Status (auch vor der Anmeldung) um Hub-Schalter und Preis-Startwert erweitern
create or replace function public.pilot_status() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'pilot_mode', public.razom_pilot_on(),
    'bot', coalesce((select telegram_bot_username from public.platform_settings where coalesce(telegram_bot_username, '') <> '' limit 1), ''),
    'app', coalesce((select telegram_app_name from public.platform_settings where coalesce(telegram_app_name, '') <> '' limit 1), ''),
    'guest', coalesce((select bool_and(tg_guest_requests) from public.platform_settings), true),
    'market', coalesce((select bool_or(marketplace_public) from public.platform_settings), false),
    'rate_min', coalesce((select quick_rate_min from public.platform_settings limit 1), 25),
    'rate_max', coalesce((select quick_rate_max from public.platform_settings limit 1), 35),
    'default_tid', coalesce((select default_translator_id from public.platform_settings where coalesce(default_translator_id, '') <> '' limit 1), ''));
$$;
grant execute on function public.pilot_status() to anon, authenticated;

-- ---------- 10. Neue Anfragen gehen an den Standard-Dolmetscher ----------
create or replace function public.orders_teil62_default_tr() returns trigger
  language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if coalesce(new.preferred_translator_id::text, '') = '' and coalesce(new.translator_id::text, '') = '' and coalesce(new.status, 'offen') = 'offen' then
    select default_translator_id into v from public.platform_settings where coalesce(default_translator_id, '') <> '' limit 1;
    if coalesce(v, '') <> '' and v <> coalesce(new.client_id::text, '') then new.preferred_translator_id := v; end if;
  end if;
  return new;
end $$;
drop trigger if exists orders_teil62_default_tr on public.orders;
create trigger orders_teil62_default_tr before insert on public.orders for each row execute function public.orders_teil62_default_tr();

-- ---------- 11. Rumänisch aus dem Profil des Standard-Dolmetschers entfernen ----------
do $$
declare typ text;
begin
  select data_type into typ from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'languages';
  perform set_config('razom.trusted', '1', true);
  if typ = 'ARRAY' then
    execute $q$update public.profiles set languages = array(select x from unnest(languages) x where x !~* '^\s*(rumänisch|rumaenisch|romanian|ro)\s*$')
      where full_name ilike '%fedorinsk%' and array_to_string(languages, ',') ~* 'rum|roman|(^|,)\s*ro\s*(,|$)'$q$;
  elsif typ = 'jsonb' then
    execute $q$update public.profiles set languages = case jsonb_typeof(languages::jsonb)
        when 'array' then (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(languages::jsonb) x where (x #>> '{}') !~* '^\s*(rumänisch|rumaenisch|romanian|ro)\s*$')
        when 'string' then to_jsonb(array_to_string(array(select trim(y) from unnest(string_to_array(languages::jsonb #>> '{}', ',')) y where trim(y) !~* '^(rumänisch|rumaenisch|romanian|ro)$'), ','))
        else languages::jsonb end
      where full_name ilike '%fedorinsk%' and languages::text ~* 'rum|roman|"ro"'$q$;
  elsif typ is not null then
    execute $q$update public.profiles set languages = array_to_string(array(select trim(x) from unnest(string_to_array(languages, ',')) x where trim(x) !~* '^(rumänisch|rumaenisch|romanian|ro)$'), ',')
      where full_name ilike '%fedorinsk%' and languages ~* 'rum|roman|(^|,)\s*ro\s*(,|$)'$q$;
  end if;
  perform set_config('razom.trusted', '', true);
end $$;

-- Prüfen:
--   select public.pilot_status();
--   select full_name, languages, referral_code, orders_count, balance_eur from public.profiles where full_name ilike '%fedorinsk%';
--   select * from public.client_balance_log order by created_at desc limit 20;
