-- RAZOM · Teil 105: Stundenpakete nach Stundensatz, vom Admin einstellbar
--   Bisher standen drei Pakete fest im Code (1 Min. = 1 €, also 60 €/Std.) und das Guthaben ließ sich serverseitig nicht abbuchen.
--   * hour_plans: Pakete (Stunden, Stundensatz, Ersparnis, Gültigkeit, aktiv). Preis = Stunden × Satz − Ersparnis, von der Datenbank berechnet.
--   * client_hour_packages: gekaufte Pakete mit Restminuten. Getrennt von clients.remaining_minutes (Abo-Minuten werden monatlich überschrieben).
--   * crm_usage_add('minutes_used'): zuerst Abo-/Gutschrift-Minuten, dann Pakete (nächster Ablauf zuerst), der Rest geht ins Minus wie bisher.
--   * Kauf über Stripe: create-checkout-session → stripe-webhook → razom_hour_package_paid (nur service_role, einmal je Sitzung).
--     Zu jedem bezahlten Paket entsteht ein offener Belegwunsch „Rechnung“ (Rechnung kommt wie bisher aus AppSheet).

-- ---------- 1. Pakete ----------
create table if not exists public.hour_plans (
  key           text primary key check (key ~ '^[a-z0-9_]{2,30}$'),
  name_de       text not null check (char_length(name_de) between 2 and 60),
  name_ru       text not null default '' check (char_length(name_ru) <= 60),
  name_uk       text not null default '' check (char_length(name_uk) <= 60),
  minutes       integer not null check (minutes between 30 and 30000),
  rate_eur      numeric(6, 2) not null check (rate_eur between 1 and 500),
  discount_pct  numeric(4, 1) not null default 0 check (discount_pct between 0 and 90),
  months        integer not null default 12 check (months between 1 and 36),
  price_eur     numeric(10, 2) generated always as (round(minutes * rate_eur / 60 * (100 - discount_pct) / 100, 2)) stored,
  active        boolean not null default false,
  sort          integer not null default 0,
  updated_at    timestamptz not null default now(),
  constraint hour_plans_min_price check (round(minutes * rate_eur / 60 * (100 - discount_pct) / 100, 2) >= 1)
);
alter table public.hour_plans enable row level security;
drop policy if exists hour_plans_read on public.hour_plans;
create policy hour_plans_read on public.hour_plans for select to authenticated using (active or public.razom_is_admin());
revoke all on public.hour_plans from anon, authenticated;
grant select on public.hour_plans to authenticated;
grant select on public.hour_plans to service_role;

-- Stundensatz von Razom Hilfe: 30 € (Vorgabe Nik, 21.12.2026). Umfang und Ersparnis wie bei den bisherigen Paketen.
insert into public.hour_plans (key, name_de, name_ru, name_uk, minutes, rate_eur, discount_pct, months, active, sort) values
  ('start',    'Start',              'Старт',            'Старт',            300,  30, 5,  6,  true,  10),
  ('standard', 'Standard / Familie', 'Стандарт / Семья', 'Стандарт / Сім’я', 600,  30, 10, 12, true,  20),
  ('gross',    'Groß',               'Большой',          'Великий',          1500, 30, 15, 12, false, 30)
on conflict (key) do nothing;

-- ---------- 2. Gekaufte Pakete ----------
create table if not exists public.client_hour_packages (
  id                 uuid primary key default gen_random_uuid(),
  client_id          uuid references public.clients (id) on delete set null,
  profile_id         uuid references public.profiles (id) on delete set null,
  plan_key           text not null default '',
  name               text not null check (char_length(name) between 1 and 80),
  minutes_total      integer not null check (minutes_total between 1 and 60000),
  minutes_left       integer not null check (minutes_left between 0 and 60000),
  price_eur          numeric(10, 2) not null default 0 check (price_eur between 0 and 100000),
  source             text not null default 'manual' check (source in ('stripe', 'manual', 'alt')),
  status             text not null default 'active' check (status in ('active', 'canceled')),
  stripe_session_id  text unique,
  expires_at         date not null,
  created_by         uuid,
  created_at         timestamptz not null default now(),
  constraint client_hour_packages_left check (minutes_left <= minutes_total)
);
create index if not exists client_hour_packages_client on public.client_hour_packages (client_id);
create index if not exists client_hour_packages_profile on public.client_hour_packages (profile_id);
alter table public.client_hour_packages enable row level security;
drop policy if exists client_hour_packages_read on public.client_hour_packages;
create policy client_hour_packages_read on public.client_hour_packages for select to authenticated using (profile_id = auth.uid() or public.razom_is_admin());
revoke all on public.client_hour_packages from anon, authenticated;   -- Schreiben nur über die Funktionen unten
grant select on public.client_hour_packages to authenticated;

-- Verlauf: neue Art „package“; package_use merkt sich, welches Paket wie viele Minuten abgegeben hat (für „Rückgängig“)
alter table public.client_usage_logs drop constraint if exists client_usage_logs_type_check;
alter table public.client_usage_logs add constraint client_usage_logs_type_check
  check (type in ('call', 'termin_booking', 'minutes_used', 'minutes_added', 'visit', 'payment', 'renewal', 'package'));
alter table public.client_usage_logs add column if not exists package_use jsonb;

create or replace function public.razom_berlin_today() returns date language sql stable as $$ select (now() at time zone 'Europe/Berlin')::date $$;

-- Pakete einer Kundenkarte. Auch über das Profil: beim Zusammenführen von Karten (Teil 87) ändert sich die Karten-ID.
create or replace function public.razom_hour_packages_of(p_client uuid) returns setof public.client_hour_packages
  language sql stable security definer set search_path = public as $$
  select p.* from public.client_hour_packages p join public.clients c on c.id = p_client
   where p.client_id = c.id or (p.profile_id is not null and p.profile_id = c.profile_id)
$$;
revoke all on function public.razom_hour_packages_of(uuid) from public, anon, authenticated;

create or replace function public.razom_package_minutes(p_client uuid) returns integer
  language sql stable security definer set search_path = public as $$
  select coalesce(sum(minutes_left), 0)::integer from public.razom_hour_packages_of(p_client) where status = 'active' and expires_at >= public.razom_berlin_today()
$$;
revoke all on function public.razom_package_minutes(uuid) from public, anon, authenticated;

-- ---------- 3. Schnellerfassung: Pakete berücksichtigen ----------
do $$ begin
  if to_regprocedure('public.razom_usage_state_t71(uuid)') is null then
    alter function public.razom_usage_state(uuid) rename to razom_usage_state_t71;
  end if;
end $$;
create or replace function public.razom_usage_state(p_client uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  select public.razom_usage_state_t71(p_client) || jsonb_build_object('package_minutes', public.razom_package_minutes(p_client))
$$;
revoke all on function public.razom_usage_state(uuid) from public, anon, authenticated;

do $$ begin
  if to_regprocedure('public.crm_usage_add_t71(uuid, text, integer, numeric, text)') is null then
    alter function public.crm_usage_add(uuid, text, integer, numeric, text) rename to crm_usage_add_t71;
  end if;
end $$;
revoke all on function public.crm_usage_add_t71(uuid, text, integer, numeric, text) from public, anon, authenticated;
create or replace function public.crm_usage_add(p_client uuid, p_type text, p_minutes integer default 0, p_amount numeric default null, p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; p public.client_hour_packages; mins integer; rest integer; own integer; take integer; uses jsonb := '[]'::jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_type is distinct from 'minutes_used' or public.razom_package_minutes(p_client) = 0 then
    return public.crm_usage_add_t71(p_client, p_type, p_minutes, p_amount, p_note);
  end if;
  mins := abs(coalesce(p_minutes, 0));
  if mins < 1 or mins > 6000 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  perform public.razom_usage_roll(p_client);
  select * into c from public.clients where id = p_client for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  own := least(mins, greatest(c.remaining_minutes, 0)); rest := mins - own;
  for p in select q.* from public.client_hour_packages q
            where q.id in (select h.id from public.razom_hour_packages_of(c.id) h) and q.status = 'active' and q.minutes_left > 0 and q.expires_at >= public.razom_berlin_today()
            order by q.expires_at, q.created_at for update loop
    exit when rest <= 0;
    take := least(rest, p.minutes_left);
    update public.client_hour_packages set minutes_left = minutes_left - take where id = p.id;
    uses := uses || jsonb_build_object('id', p.id, 'minutes', take); rest := rest - take;
  end loop;
  update public.clients set remaining_minutes = remaining_minutes - own - rest where id = c.id;
  insert into public.client_usage_logs (client_id, type, minutes_delta, note, package_use, created_by)
    values (c.id, 'minutes_used', -mins, left(regexp_replace(trim(coalesce(p_note, '')), '[<>]', '', 'g'), 300), uses, auth.uid());
  return public.razom_usage_state(c.id);
end $$;
revoke all on function public.crm_usage_add(uuid, text, integer, numeric, text) from public, anon;
grant execute on function public.crm_usage_add(uuid, text, integer, numeric, text) to authenticated;

create or replace function public.crm_usage_undo(p_log uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare l public.client_usage_logs; u jsonb; back integer := 0; n integer;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into l from public.client_usage_logs where id = p_log for update;
  if not found or l.stripe_invoice_id is not null or l.type in ('renewal', 'package') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if l.created_at < now() - interval '1 day' then return jsonb_build_object('ok', false, 'reason', 'too_old'); end if;
  for u in select * from jsonb_array_elements(coalesce(l.package_use, '[]'::jsonb)) loop   -- Paketminuten zurück ins Paket
    n := (u ->> 'minutes')::integer;
    update public.client_hour_packages set minutes_left = least(minutes_total, minutes_left + n) where id = (u ->> 'id')::uuid;
    back := back + n;
  end loop;
  update public.clients set
         remaining_minutes = remaining_minutes - l.minutes_delta - back,
         monthly_calls_count = case when l.type in ('call', 'termin_booking') and l.created_at >= public.razom_month0() then greatest(0, monthly_calls_count - 1) else monthly_calls_count end,
         open_amount_eur = greatest(0, open_amount_eur - l.amount_eur)
   where id = l.client_id;
  delete from public.client_usage_logs where id = l.id;
  return public.razom_usage_state(l.client_id);
end $$;
revoke all on function public.crm_usage_undo(uuid) from public, anon;
grant execute on function public.crm_usage_undo(uuid) to authenticated;

-- ---------- 4. Admin: Pakete einstellen, Paket gutschreiben (Überweisung / bar), stornieren ----------
create or replace function public.crm_hour_plans_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare k text := lower(trim(coalesce(p ->> 'key', '')));
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if k = '' then k := 'p' || substr(md5(gen_random_uuid()::text), 1, 8); end if;
  if char_length(trim(coalesce(p ->> 'name_de', ''))) < 2 then return jsonb_build_object('ok', false, 'reason', 'name'); end if;
  insert into public.hour_plans (key, name_de, name_ru, name_uk, minutes, rate_eur, discount_pct, months, active, sort, updated_at)
  values (k, trim(p ->> 'name_de'), trim(coalesce(p ->> 'name_ru', '')), trim(coalesce(p ->> 'name_uk', '')), round((p ->> 'hours')::numeric * 60)::integer, (p ->> 'rate_eur')::numeric,
          coalesce((p ->> 'discount_pct')::numeric, 0), (p ->> 'months')::integer, coalesce((p ->> 'active')::boolean, false),
          coalesce((select h.sort from public.hour_plans h where h.key = k), (select coalesce(max(h.sort), 0) + 10 from public.hour_plans h)), now())
  on conflict (key) do update set name_de = excluded.name_de, name_ru = excluded.name_ru, name_uk = excluded.name_uk, minutes = excluded.minutes, rate_eur = excluded.rate_eur,
     discount_pct = excluded.discount_pct, months = excluded.months, active = excluded.active, updated_at = now();
  return jsonb_build_object('ok', true, 'key', k, 'price_eur', (select h.price_eur from public.hour_plans h where h.key = k));
exception when check_violation or not_null_violation or invalid_text_representation or numeric_value_out_of_range then
  return jsonb_build_object('ok', false, 'reason', 'invalid');
end $$;
revoke all on function public.crm_hour_plans_save(jsonb) from public, anon;
grant execute on function public.crm_hour_plans_save(jsonb) to authenticated;

create or replace function public.crm_hour_packages(p_client uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then raise exception 'RAZOM: nur Admin' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'minutes_total', p.minutes_total, 'minutes_left', p.minutes_left, 'price_eur', p.price_eur,
           'source', p.source, 'status', p.status, 'expires_at', p.expires_at, 'created_at', p.created_at) order by p.created_at desc) from public.razom_hour_packages_of(p_client) p), '[]'::jsonb);
end $$;
revoke all on function public.crm_hour_packages(uuid) from public, anon;
grant execute on function public.crm_hour_packages(uuid) to authenticated;

create or replace function public.crm_hour_package_add(p_client uuid, p_plan text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; h public.hour_plans;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into c from public.clients where id = p_client;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  select * into h from public.hour_plans where key = p_plan;
  if not found then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  insert into public.client_hour_packages (client_id, profile_id, plan_key, name, minutes_total, minutes_left, price_eur, source, expires_at, created_by)
    values (c.id, c.profile_id, h.key, h.name_de, h.minutes, h.minutes, h.price_eur, 'manual', (public.razom_berlin_today() + make_interval(months => h.months))::date, auth.uid());
  insert into public.client_usage_logs (client_id, type, minutes_delta, note, created_by) values (c.id, 'package', h.minutes, h.name_de, auth.uid());
  return public.razom_usage_state(c.id);
end $$;
revoke all on function public.crm_hour_package_add(uuid, text) from public, anon;
grant execute on function public.crm_hour_package_add(uuid, text) to authenticated;

-- Storno (Widerruf, Fehltipp): Restminuten verfallen. Eine Erstattung läuft im Stripe-Dashboard bzw. per Überweisung.
create or replace function public.crm_hour_package_cancel(p_client uuid, p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare q public.client_hour_packages;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  update public.client_hour_packages p set status = 'canceled' where p.id = p_id and p.status = 'active' and p.id in (select h.id from public.razom_hour_packages_of(p_client) h) returning * into q;
  if not found then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  insert into public.client_usage_logs (client_id, type, minutes_delta, note, created_by) values (p_client, 'package', -q.minutes_left, 'Storno ' || q.name, auth.uid());
  return public.razom_usage_state(p_client);
end $$;
revoke all on function public.crm_hour_package_cancel(uuid, uuid) from public, anon;
grant execute on function public.crm_hour_package_cancel(uuid, uuid) to authenticated;

-- ---------- 5. Kunde ----------
create or replace function public.my_hour_packages() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare cid uuid;
begin
  if auth.uid() is null then return null; end if;
  select id into cid from public.clients where profile_id = auth.uid();
  return jsonb_build_object('minutes_left', case when cid is null then 0 else public.razom_package_minutes(cid) end,
    'packages', case when cid is null then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('name', p.name, 'plan_key', p.plan_key, 'minutes_total', p.minutes_total, 'minutes_left', p.minutes_left,
        'expires_at', p.expires_at, 'status', p.status) order by p.expires_at desc) from public.razom_hour_packages_of(cid) p where p.status = 'active'), '[]'::jsonb) end,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('key', h.key, 'name_de', h.name_de, 'name_ru', h.name_ru, 'name_uk', h.name_uk, 'minutes', h.minutes, 'rate_eur', h.rate_eur,
        'discount_pct', h.discount_pct, 'months', h.months, 'price_eur', h.price_eur) order by h.sort, h.minutes) from public.hour_plans h where h.active), '[]'::jsonb));
end $$;
revoke all on function public.my_hour_packages() from public, anon;
grant execute on function public.my_hour_packages() to authenticated;

-- ---------- 6. Stripe: bezahltes Paket gutschreiben (idempotent je Checkout-Sitzung) ----------
create or replace function public.razom_hour_package_paid(p_session text, p_profile uuid, p_plan text, p_name text, p_minutes integer, p_months integer, p_price numeric) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare cid uuid; pid uuid;
begin
  if coalesce(p_session, '') = '' then raise exception 'RAZOM: Sitzung fehlt'; end if;
  select id into cid from public.clients where profile_id = p_profile;
  insert into public.client_hour_packages (client_id, profile_id, plan_key, name, minutes_total, minutes_left, price_eur, source, stripe_session_id, expires_at)
    values (cid, p_profile, coalesce(p_plan, ''), left(coalesce(nullif(p_name, ''), 'Stundenpaket'), 80), p_minutes, p_minutes, p_price, 'stripe', p_session,
            (public.razom_berlin_today() + make_interval(months => p_months))::date)
    on conflict (stripe_session_id) do nothing returning id into pid;
  if pid is null then return jsonb_build_object('ok', true, 'duplicate', true); end if;
  if cid is not null then
    insert into public.client_usage_logs (client_id, type, minutes_delta, note) values (cid, 'package', p_minutes, left(coalesce(p_name, ''), 80));
    insert into public.client_doc_requests (client_id, profile_id, kind, period, note)
      values (cid, p_profile, 'rechnung', to_char(public.razom_berlin_today(), 'MM/YYYY'), left('Stundenpaket „' || coalesce(p_name, '') || '“ – ' || p_minutes || ' Min., ' || replace(p_price::text, '.', ',') || ' €, bezahlt über Stripe', 500));
  end if;
  return jsonb_build_object('ok', true, 'id', pid);
end $$;
revoke all on function public.razom_hour_package_paid(text, uuid, text, text, integer, integer, numeric) from public, anon, authenticated;
grant execute on function public.razom_hour_package_paid(text, uuid, text, text, integer, integer, numeric) to service_role;

-- ---------- 7. Alte, über Stripe bezahlte Pakete übernehmen ----------
-- 1 alte Paketminute = 1 € Auftragswert, bei 30 €/Std. also 2 Minuten. Nur echte Zahlungen (stripe_session_id).
do $$ begin
  if to_regclass('public.hour_packages') is not null then
    insert into public.client_hour_packages (client_id, profile_id, plan_key, name, minutes_total, minutes_left, price_eur, source, stripe_session_id, expires_at)
    select c.id, pr.id, coalesce(j ->> 'plan', ''), left(coalesce(nullif(j ->> 'name', ''), 'Stundenpaket'), 80), (j ->> 'minutes_total')::numeric::integer * 2,
           least((j ->> 'minutes_left')::numeric::integer, (j ->> 'minutes_total')::numeric::integer) * 2, coalesce((j ->> 'price_paid')::numeric, 0), 'alt', j ->> 'stripe_session_id', (j ->> 'expires_at')::date
      from (select to_jsonb(h) j from public.hour_packages h) x join public.profiles pr on pr.id::text = j ->> 'owner_id' left join public.clients c on c.profile_id = pr.id
     where coalesce(j ->> 'stripe_session_id', '') <> '' and (j ->> 'minutes_left')::numeric >= 0 and (j ->> 'minutes_total')::numeric >= 1 and j ->> 'expires_at' is not null
    on conflict (stripe_session_id) do nothing;
  end if;
end $$;

-- ---------- 8. DSGVO-Datenkopie und Sicherung ----------
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t101()') is null then
    alter function public.razom_my_data_export() rename to razom_my_data_export_t101;
  end if;
  if to_regprocedure('public.razom_admin_backup_t82()') is null then
    alter function public.razom_admin_backup() rename to razom_admin_backup_t82;
  end if;
end $$;
revoke all on function public.razom_my_data_export_t101() from public, anon, authenticated;
revoke all on function public.razom_admin_backup_t82() from public, anon, authenticated;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t101();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,client_hour_packages}', public.razom_rows('client_hour_packages', 'profile_id::text = $1', auth.uid()::text, array['created_by']));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;
create or replace function public.razom_admin_backup() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_admin_backup_t82(); a jsonb; b jsonb;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  a := public.razom_rows('client_hour_packages', 'true', ''); b := public.razom_rows('hour_plans', 'true', '');
  r := jsonb_set(r, '{data}', (r -> 'data') || jsonb_build_object('client_hour_packages', a, 'hour_plans', b));
  return jsonb_set(r, '{counts}', (r -> 'counts') || jsonb_build_object('client_hour_packages', jsonb_array_length(a), 'hour_plans', jsonb_array_length(b)));
end $$;
revoke all on function public.razom_admin_backup() from public, anon;
grant execute on function public.razom_admin_backup() to authenticated;
