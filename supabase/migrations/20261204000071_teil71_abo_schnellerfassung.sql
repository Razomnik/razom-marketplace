-- RAZOM · Teil 71: Schnellerfassung von Anrufen/Terminbuchungen/Minuten und Kunden-Abo
--   * clients: remaining_minutes, monthly_calls_count, usage_month, open_amount_eur (angesammelt, noch nicht bezahlt),
--     Abo-Felder (sub_plan_key, sub_status, sub_until, sub_source, stripe_customer_id, stripe_subscription_id, sub_offered_at)
--   * client_sub_plans: Abo-Tarife (Preis/Monat, Minuten/Monat, Terminbuchungen unbegrenzt) – Admin pflegt sie in der CRM („Abos“)
--   * client_usage_logs: Verlauf (call | termin_booking | minutes_used | minutes_added | visit | payment | renewal)
--   * RPC crm_usage_add (Admin, 1 Tipp), crm_sub_set (Abo manuell), crm_sub_plans_save, my_usage (Kunde), crm_clients (+ neue Felder)
--   * razom_usage_month_reset(): 1. des Monats – Zähler auf 0, manuelle Abos wieder auffüllen (pg_cron 'razom-usage-month')
--   * razom_sub_stripe(): stripe-webhook (invoice.paid / subscription.updated|deleted) – Minuten auffüllen, Status setzen

-- ---------- 1. Abo-Tarife ----------
create table if not exists public.client_sub_plans (
  key               text primary key check (key ~ '^[a-z0-9_]{2,30}$'),
  name_de           text not null check (char_length(name_de) between 2 and 80),
  name_ru           text not null default '' check (char_length(name_ru) <= 80),
  name_uk           text not null default '' check (char_length(name_uk) <= 80),
  price_eur         numeric(8, 2) not null check (price_eur between 1 and 5000),
  minutes           integer not null default 0 check (minutes between 0 and 100000),
  unlimited_termin  boolean not null default true,
  includes_de       text not null default '' check (char_length(includes_de) <= 300),
  includes_ru       text not null default '' check (char_length(includes_ru) <= 300),
  includes_uk       text not null default '' check (char_length(includes_uk) <= 300),
  active            boolean not null default false,
  sort              integer not null default 0,
  updated_at        timestamptz not null default now()
);
alter table public.client_sub_plans enable row level security;
drop policy if exists client_sub_plans_read on public.client_sub_plans;
create policy client_sub_plans_read on public.client_sub_plans for select to anon, authenticated using (active or public.razom_is_admin());
drop policy if exists client_sub_plans_admin on public.client_sub_plans;
create policy client_sub_plans_admin on public.client_sub_plans for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
grant select on public.client_sub_plans to anon, authenticated;
grant insert, update, delete on public.client_sub_plans to authenticated;

-- Entwurf: inaktiv, bis Razom Hilfe Preise prüft und in der CRM („Abos“) freischaltet
insert into public.client_sub_plans (key, name_de, name_ru, name_uk, price_eur, minutes, unlimited_termin, includes_de, includes_ru, includes_uk, active, sort) values
  ('basis',   'RAZOM Basis',   'RAZOM Базовый', 'RAZOM Базовий', 19, 60,  true, 'Terminbuchungen unbegrenzt, 60 Min. Telefon/Begleitung', 'Записи на термины без ограничений, 60 мин. звонков/сопровождения', 'Записи на терміни без обмежень, 60 хв. дзвінків/супроводу', false, 10),
  ('plus',    'RAZOM Plus',    'RAZOM Плюс',    'RAZOM Плюс',    39, 180, true, 'Terminbuchungen unbegrenzt, 180 Min. Telefon/Begleitung', 'Записи на термины без ограничений, 180 мин. звонков/сопровождения', 'Записи на терміни без обмежень, 180 хв. дзвінків/супроводу', false, 20),
  ('familie', 'RAZOM Familie', 'RAZOM Семья',   'RAZOM Сім’я',   69, 360, true, 'Für die ganze Familie: Terminbuchungen unbegrenzt, 360 Min.', 'Для всей семьи: записи на термины без ограничений, 360 мин.', 'Для всієї родини: записи на терміни без обмежень, 360 хв.', false, 30)
on conflict (key) do nothing;

-- ---------- 2. Kundenkarte: Zähler und Abo ----------
alter table public.clients add column if not exists remaining_minutes integer not null default 0;
alter table public.clients add column if not exists monthly_calls_count integer not null default 0;
alter table public.clients add column if not exists usage_month date not null default (date_trunc('month', now() at time zone 'Europe/Berlin'))::date;
alter table public.clients add column if not exists open_amount_eur numeric(10, 2) not null default 0;
alter table public.clients add column if not exists sub_plan_key text references public.client_sub_plans (key) on update cascade on delete set null;
alter table public.clients add column if not exists sub_status text not null default 'none';
alter table public.clients add column if not exists sub_until date;
alter table public.clients add column if not exists sub_source text not null default '';
alter table public.clients add column if not exists stripe_customer_id text;
alter table public.clients add column if not exists stripe_subscription_id text;
alter table public.clients add column if not exists sub_offered_at timestamptz;
do $$ begin
  alter table public.clients add constraint clients_t71_status check (sub_status in ('none', 'active', 'past_due', 'canceled'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.clients add constraint clients_t71_ranges check (remaining_minutes between -100000 and 100000 and monthly_calls_count between 0 and 100000 and open_amount_eur between -100000 and 100000);
exception when duplicate_object then null; end $$;
create index if not exists clients_stripe_sub on public.clients (stripe_subscription_id) where stripe_subscription_id is not null;

-- ---------- 3. Verlauf ----------
create table if not exists public.client_usage_logs (
  id             uuid primary key default gen_random_uuid(),
  client_id      uuid not null references public.clients (id) on delete cascade,
  type           text not null check (type in ('call', 'termin_booking', 'minutes_used', 'minutes_added', 'visit', 'payment', 'renewal')),
  minutes_delta  integer not null default 0 check (minutes_delta between -100000 and 100000),
  amount_eur     numeric(10, 2) not null default 0 check (amount_eur between -100000 and 100000),
  note           text not null default '' check (char_length(note) <= 300),
  stripe_invoice_id text unique,
  created_by     uuid,
  created_at     timestamptz not null default now()
);
create index if not exists client_usage_logs_client on public.client_usage_logs (client_id, created_at desc);
alter table public.client_usage_logs enable row level security;
drop policy if exists client_usage_logs_admin on public.client_usage_logs;
create policy client_usage_logs_admin on public.client_usage_logs for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.client_usage_logs from anon;
grant select, insert, update, delete on public.client_usage_logs to authenticated;

-- Einstellung: ab wie vielen Anrufen/Terminbuchungen im Monat das Abo vorgeschlagen wird
alter table public.platform_settings add column if not exists sub_suggest_threshold integer not null default 3;

-- ---------- 4. Hilfsfunktionen ----------
create or replace function public.razom_month0() returns date
  language sql stable as $$ select (date_trunc('month', now() at time zone 'Europe/Berlin'))::date $$;

create or replace function public.razom_sub_active(c public.clients) returns boolean
  language sql stable as $$
  select c.sub_status = 'active' and c.sub_plan_key is not null and (c.sub_until is null or c.sub_until >= (now() at time zone 'Europe/Berlin')::date)
$$;

-- Monatswechsel für eine Karte (falls der Cron-Job ausgefallen ist): Zähler auf 0, manuelles Abo auffüllen
create or replace function public.razom_usage_roll(p_client uuid) returns void
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pl public.client_sub_plans; m0 date := public.razom_month0();
begin
  select * into c from public.clients where id = p_client for update;
  if not found or c.usage_month >= m0 then return; end if;
  update public.clients set monthly_calls_count = 0, usage_month = m0 where id = c.id;
  if public.razom_sub_active(c) and c.sub_source = 'manual' then
    select * into pl from public.client_sub_plans where key = c.sub_plan_key;
    if found and pl.minutes > 0 then
      update public.clients set remaining_minutes = pl.minutes where id = c.id;
      insert into public.client_usage_logs (client_id, type, minutes_delta, note)
        values (c.id, 'renewal', pl.minutes - c.remaining_minutes, 'Monatliche Auffüllung ' || pl.name_de);
    end if;
  end if;
end $$;
revoke all on function public.razom_usage_roll(uuid) from public, anon, authenticated;

create or replace function public.razom_usage_month_reset() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare cid uuid; n integer := 0;
begin
  for cid in select id from public.clients where usage_month < public.razom_month0() loop
    perform public.razom_usage_roll(cid); n := n + 1;
  end loop;
  -- abgelaufene manuelle Abos beenden
  update public.clients set sub_status = 'canceled'
   where sub_status = 'active' and sub_source = 'manual' and sub_until is not null and sub_until < (now() at time zone 'Europe/Berlin')::date;
  return jsonb_build_object('rolled', n);
end $$;
revoke all on function public.razom_usage_month_reset() from public, anon, authenticated;
grant execute on function public.razom_usage_month_reset() to service_role;

-- Zustand einer Karte (für Admin-Antworten)
create or replace function public.razom_usage_state(p_client uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('ok', true, 'client_id', c.id, 'remaining_minutes', c.remaining_minutes, 'monthly_calls_count', c.monthly_calls_count,
    'open_amount_eur', c.open_amount_eur, 'sub_active', public.razom_sub_active(c), 'sub_plan_key', c.sub_plan_key, 'sub_status', c.sub_status,
    'sub_until', c.sub_until, 'sub_source', c.sub_source, 'sub_offered_at', c.sub_offered_at,
    'plan_minutes', (select p.minutes from public.client_sub_plans p where p.key = c.sub_plan_key))
  from public.clients c where c.id = p_client
$$;
revoke all on function public.razom_usage_state(uuid) from public, anon, authenticated;

-- ---------- 5. Admin: Schnellerfassung (1 Tipp) ----------
create or replace function public.crm_usage_add(p_client uuid, p_type text, p_minutes integer default 0, p_amount numeric default null, p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pl public.client_sub_plans; amt numeric(10, 2) := 0; mins integer := 0; nt text := left(regexp_replace(trim(coalesce(p_note, '')), '[<>]', '', 'g'), 300);
  termin_price numeric(10, 2);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_type not in ('call', 'termin_booking', 'minutes_used', 'minutes_added', 'visit', 'payment') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  perform public.razom_usage_roll(p_client);
  select * into c from public.clients where id = p_client for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if p_type in ('minutes_used', 'minutes_added') then
    mins := abs(coalesce(p_minutes, 0));
    if mins < 1 or mins > 6000 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    if p_type = 'minutes_used' then mins := -mins; end if;
    update public.clients set remaining_minutes = remaining_minutes + mins where id = c.id;
  elsif p_type = 'call' then
    update public.clients set monthly_calls_count = monthly_calls_count + 1 where id = c.id;
  elsif p_type = 'termin_booking' then
    if public.razom_sub_active(c) then select * into pl from public.client_sub_plans where key = c.sub_plan_key; end if;
    if pl.key is not null and pl.unlimited_termin then amt := 0;
    else
      select coalesce(nullif(p.price, 0), 5) into termin_price from public.price_list p where p.key = 'termin' limit 1;
      amt := round(coalesce(p_amount, termin_price, 5), 2);
      if amt < 0 or amt > 1000 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
    end if;
    update public.clients set monthly_calls_count = monthly_calls_count + 1, open_amount_eur = open_amount_eur + amt where id = c.id;
  elsif p_type = 'visit' then
    amt := round(coalesce(p_amount, 0), 2);
    if amt < 0 or amt > 10000 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
    update public.clients set open_amount_eur = open_amount_eur + amt where id = c.id;
  else -- payment: angesammelten Betrag als bezahlt markieren (ganz oder teilweise)
    amt := round(coalesce(p_amount, c.open_amount_eur), 2);
    if amt <= 0 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
    update public.clients set open_amount_eur = greatest(0, open_amount_eur - amt) where id = c.id;
    amt := -amt;
  end if;
  insert into public.client_usage_logs (client_id, type, minutes_delta, amount_eur, note, created_by)
    values (c.id, p_type, mins, amt, nt, auth.uid());
  return public.razom_usage_state(c.id);
end $$;
revoke all on function public.crm_usage_add(uuid, text, integer, numeric, text) from public, anon;
grant execute on function public.crm_usage_add(uuid, text, integer, numeric, text) to authenticated;

-- letzten Eintrag rückgängig machen (Fehltipp)
create or replace function public.crm_usage_undo(p_log uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare l public.client_usage_logs;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into l from public.client_usage_logs where id = p_log;
  if not found or l.stripe_invoice_id is not null or l.type = 'renewal' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if l.created_at < now() - interval '1 day' then return jsonb_build_object('ok', false, 'reason', 'too_old'); end if;
  update public.clients set
         remaining_minutes = remaining_minutes - l.minutes_delta,
         monthly_calls_count = case when l.type in ('call', 'termin_booking') and l.created_at >= public.razom_month0() then greatest(0, monthly_calls_count - 1) else monthly_calls_count end,
         open_amount_eur = greatest(0, open_amount_eur - l.amount_eur)
   where id = l.client_id;
  delete from public.client_usage_logs where id = l.id;
  return public.razom_usage_state(l.client_id);
end $$;
revoke all on function public.crm_usage_undo(uuid) from public, anon;
grant execute on function public.crm_usage_undo(uuid) to authenticated;

create or replace function public.crm_usage_logs(p_client uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then raise exception 'RAZOM: nur Admin' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'type', l.type, 'minutes_delta', l.minutes_delta, 'amount_eur', l.amount_eur, 'note', l.note,
           'created_at', l.created_at, 'stripe', l.stripe_invoice_id is not null) order by l.created_at desc)
    from (select * from public.client_usage_logs where client_id = p_client order by created_at desc limit 40) l), '[]'::jsonb);
end $$;
revoke all on function public.crm_usage_logs(uuid) from public, anon;
grant execute on function public.crm_usage_logs(uuid) to authenticated;

-- Abo manuell (Zahlung außerhalb von Stripe, z. B. Überweisung – Buchhaltung in AppSheet)
create or replace function public.crm_sub_set(p_client uuid, p_plan text, p_months integer default 1) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pl public.client_sub_plans; m integer := least(greatest(coalesce(p_months, 1), 1), 24);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  perform public.razom_usage_roll(p_client);
  select * into c from public.clients where id = p_client for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if coalesce(p_plan, '') = '' then
    if c.sub_source = 'stripe' and c.sub_status = 'active' then return jsonb_build_object('ok', false, 'reason', 'stripe_sub'); end if;
    update public.clients set sub_status = 'canceled', sub_until = least(coalesce(sub_until, (now() at time zone 'Europe/Berlin')::date), (now() at time zone 'Europe/Berlin')::date - 1) where id = c.id;
    return public.razom_usage_state(c.id);
  end if;
  select * into pl from public.client_sub_plans where key = p_plan;
  if not found then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  update public.clients set sub_plan_key = pl.key, sub_status = 'active', sub_source = case when sub_source = 'stripe' and sub_status = 'active' then 'stripe' else 'manual' end,
         sub_until = case when sub_source = 'stripe' and sub_status = 'active' then sub_until else ((now() at time zone 'Europe/Berlin')::date + make_interval(months => m))::date end,
         remaining_minutes = pl.minutes where id = c.id;
  insert into public.client_usage_logs (client_id, type, minutes_delta, note, created_by)
    values (c.id, 'renewal', pl.minutes - c.remaining_minutes, 'Abo ' || pl.name_de || ' aktiviert', auth.uid());
  return public.razom_usage_state(c.id);
end $$;
revoke all on function public.crm_sub_set(uuid, text, integer) from public, anon;
grant execute on function public.crm_sub_set(uuid, text, integer) to authenticated;

-- ---------- 6. Kundensicht ----------
create or replace function public.my_usage() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pl public.client_sub_plans; m0 date := public.razom_month0(); app_n integer := 0; thr integer := 3; cid uuid;
begin
  if auth.uid() is null then return null; end if;
  select id into cid from public.clients where profile_id = auth.uid();
  if cid is null then return null; end if;
  perform public.razom_usage_roll(cid);
  select * into c from public.clients where id = cid;
  if c.sub_plan_key is not null then select * into pl from public.client_sub_plans where key = c.sub_plan_key; end if;
  begin
    select count(*) into app_n from public.orders o
     where o.client_id::text = auth.uid()::text and coalesce(o.status, '') <> 'storniert'
       and (o.created_at at time zone 'Europe/Berlin')::date >= m0
       and o.estimate_breakdown->>'svc' in ('telefon', 'termin');
  exception when others then app_n := 0; end;
  begin select coalesce(max(sub_suggest_threshold), 3) into thr from public.platform_settings; exception when others then thr := 3; end;
  return jsonb_build_object(
    'client_id', c.id, 'sub_active', public.razom_sub_active(c), 'sub_status', c.sub_status, 'sub_until', c.sub_until, 'sub_source', c.sub_source,
    'has_portal', c.stripe_customer_id is not null,
    'plan', case when pl.key is null then null else jsonb_build_object('key', pl.key, 'name_de', pl.name_de, 'name_ru', pl.name_ru, 'name_uk', pl.name_uk,
             'minutes', pl.minutes, 'unlimited_termin', pl.unlimited_termin, 'price_eur', pl.price_eur) end,
    'remaining_minutes', c.remaining_minutes, 'monthly_calls_count', c.monthly_calls_count, 'app_requests_month', app_n,
    'contacts_month', greatest(c.monthly_calls_count, app_n), 'open_amount_eur', c.open_amount_eur, 'threshold', thr,
    'plans', coalesce((select jsonb_agg(jsonb_build_object('key', p.key, 'name_de', p.name_de, 'name_ru', p.name_ru, 'name_uk', p.name_uk, 'price_eur', p.price_eur,
             'minutes', p.minutes, 'unlimited_termin', p.unlimited_termin, 'includes_de', p.includes_de, 'includes_ru', p.includes_ru, 'includes_uk', p.includes_uk) order by p.sort, p.price_eur)
             from public.client_sub_plans p where p.active), '[]'::jsonb),
    'logs', coalesce((select jsonb_agg(jsonb_build_object('type', l.type, 'minutes_delta', l.minutes_delta, 'amount_eur', l.amount_eur, 'note', l.note, 'created_at', l.created_at) order by l.created_at desc)
             from (select * from public.client_usage_logs where client_id = c.id order by created_at desc limit 30) l), '[]'::jsonb));
end $$;
revoke all on function public.my_usage() from public, anon;
grant execute on function public.my_usage() to authenticated;

-- ---------- 7. Admin: Abo-Tarife speichern ----------
create or replace function public.crm_sub_plans_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare k text := lower(trim(coalesce(p->>'key', '')));
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if k !~ '^[a-z0-9_]{2,30}$' or char_length(trim(coalesce(p->>'name_de', ''))) < 2 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if coalesce((p->>'price_eur')::numeric, 0) < 1 or coalesce((p->>'minutes')::integer, -1) < 0 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  insert into public.client_sub_plans as x (key, name_de, name_ru, name_uk, price_eur, minutes, unlimited_termin, includes_de, includes_ru, includes_uk, active, sort, updated_at)
  values (k, left(trim(p->>'name_de'), 80), left(trim(coalesce(p->>'name_ru', '')), 80), left(trim(coalesce(p->>'name_uk', '')), 80), round((p->>'price_eur')::numeric, 2),
          (p->>'minutes')::integer, coalesce((p->>'unlimited_termin')::boolean, true), left(trim(coalesce(p->>'includes_de', '')), 300), left(trim(coalesce(p->>'includes_ru', '')), 300),
          left(trim(coalesce(p->>'includes_uk', '')), 300), coalesce((p->>'active')::boolean, false), coalesce((p->>'sort')::integer, 0), now())
  on conflict (key) do update set name_de = excluded.name_de, name_ru = excluded.name_ru, name_uk = excluded.name_uk, price_eur = excluded.price_eur, minutes = excluded.minutes,
     unlimited_termin = excluded.unlimited_termin, includes_de = excluded.includes_de, includes_ru = excluded.includes_ru, includes_uk = excluded.includes_uk,
     active = excluded.active, sort = excluded.sort, updated_at = now();
  return jsonb_build_object('ok', true, 'key', k);
exception when invalid_text_representation then return jsonb_build_object('ok', false, 'reason', 'invalid');
end $$;
revoke all on function public.crm_sub_plans_save(jsonb) from public, anon;
grant execute on function public.crm_sub_plans_save(jsonb) to authenticated;

-- ---------- 8. Stripe (stripe-webhook, service_role) ----------
-- p_event: 'checkout' (Kunde verknüpfen), 'invoice_paid' (Minuten auffüllen, idempotent je Rechnung), 'status' (updated/deleted)
create or replace function public.razom_sub_stripe(p_event text, p_client uuid, p_plan text, p_customer text, p_subscription text, p_status text, p_until date, p_invoice text, p_amount numeric) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pl public.client_sub_plans; st text;
begin
  if p_client is null and coalesce(p_subscription, '') <> '' then select id into p_client from public.clients where stripe_subscription_id = p_subscription limit 1; end if;
  select * into c from public.clients where id = p_client for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if coalesce(p_plan, '') <> '' then select * into pl from public.client_sub_plans where key = p_plan; end if;
  if pl.key is null and c.sub_plan_key is not null then select * into pl from public.client_sub_plans where key = c.sub_plan_key; end if;
  if p_event = 'checkout' then
    update public.clients set stripe_customer_id = coalesce(nullif(p_customer, ''), stripe_customer_id), stripe_subscription_id = coalesce(nullif(p_subscription, ''), stripe_subscription_id),
           sub_plan_key = coalesce(pl.key, sub_plan_key), sub_source = 'stripe', sub_status = 'active', sub_until = coalesce(p_until, sub_until) where id = c.id;
  elsif p_event = 'invoice_paid' then
    if coalesce(p_invoice, '') <> '' and exists (select 1 from public.client_usage_logs where stripe_invoice_id = p_invoice) then return jsonb_build_object('ok', true, 'dup', true); end if;
    perform public.razom_usage_roll(c.id);
    select * into c from public.clients where id = c.id;
    update public.clients set stripe_customer_id = coalesce(nullif(p_customer, ''), stripe_customer_id), stripe_subscription_id = coalesce(nullif(p_subscription, ''), stripe_subscription_id),
           sub_plan_key = coalesce(pl.key, sub_plan_key), sub_source = 'stripe', sub_status = 'active', sub_until = coalesce(p_until, sub_until),
           remaining_minutes = coalesce(pl.minutes, remaining_minutes) where id = c.id;
    insert into public.client_usage_logs (client_id, type, minutes_delta, amount_eur, note, stripe_invoice_id)
      values (c.id, 'renewal', coalesce(pl.minutes, c.remaining_minutes) - c.remaining_minutes, 0,
              'Abo ' || coalesce(pl.name_de, '') || ' bezahlt (Stripe' || case when p_amount is not null then ', ' || to_char(p_amount, 'FM999990.00') || ' €' else '' end || ')', nullif(p_invoice, ''));
  else
    st := case when p_status in ('active', 'trialing') then 'active' when p_status in ('past_due', 'unpaid', 'incomplete') then 'past_due' else 'canceled' end;
    update public.clients set sub_status = st, sub_until = coalesce(p_until, sub_until), sub_plan_key = coalesce(pl.key, sub_plan_key),
           stripe_subscription_id = coalesce(nullif(p_subscription, ''), stripe_subscription_id) where id = c.id;
  end if;
  return jsonb_build_object('ok', true, 'client_id', c.id);
end $$;
revoke all on function public.razom_sub_stripe(text, uuid, text, text, text, text, date, text, numeric) from public, anon, authenticated;
grant execute on function public.razom_sub_stripe(text, uuid, text, text, text, text, date, text, numeric) to service_role;

-- ---------- 9. CRM-Liste: neue Felder ----------
create or replace function public.crm_clients() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare today date := (now() at time zone 'Europe/Berlin')::date; m0 date := public.razom_month0();
begin
  if not public.razom_is_admin() then raise exception 'RAZOM: nur Admin' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id', c.id, 'legacy_crm_id', c.legacy_crm_id, 'full_name', c.full_name, 'phone', c.phone, 'phone_norm', c.phone_norm, 'email', c.email,
    'telegram_username', c.telegram_username, 'street', c.street, 'house_number', c.house_number, 'postal_code', c.postal_code, 'city', c.city,
    'birth_date', c.birth_date, 'tariff_key', c.tariff_key, 'referred_by', c.referred_by, 'extra_contacts', c.extra_contacts, 'onboarded_at', c.onboarded_at,
    'referred_by_label', coalesce((select r.full_name from public.clients r where r.id = c.referred_by), nullif(c.referred_by_name, '')),
    'referrals_count', c.referrals_count, 'referrals_actual', (select count(*) from public.clients x where x.referred_by = c.id),
    'orders_count', c.orders_count,
    'balance', case when p.id is not null then p.balance_eur else c.balance_eur end,
    'coupons_active', (select count(*) from public.client_coupons k where k.client_id = c.id and not k.is_used and (k.expires_at is null or k.expires_at >= today)),
    'gdpr_consent', c.gdpr_consent, 'gdpr_consent_at', c.gdpr_consent_at, 'gdpr_consent_source', c.gdpr_consent_source,
    'is_blocked', c.is_blocked, 'admin_note', c.admin_note, 'profile_id', c.profile_id,
    'tg_linked', exists (select 1 from public.telegram_links l where l.user_id = c.profile_id),
    'pending', (select count(*) from public.profile_change_requests q where q.client_id = c.id and q.status = 'pending'),
    'remaining_minutes', c.remaining_minutes, 'monthly_calls_count', case when c.usage_month < m0 then 0 else c.monthly_calls_count end,
    'open_amount_eur', c.open_amount_eur, 'sub_active', public.razom_sub_active(c), 'sub_plan_key', c.sub_plan_key, 'sub_status', c.sub_status,
    'sub_until', c.sub_until, 'sub_source', c.sub_source, 'sub_offered_at', c.sub_offered_at,
    'created_at', c.created_at) order by c.is_blocked, lower(c.full_name))
    from public.clients c left join public.profiles p on p.id = c.profile_id), '[]'::jsonb);
end $$;
revoke all on function public.crm_clients() from public, anon;
grant execute on function public.crm_clients() to authenticated;

-- ---------- 10. Zeitplan: 1. des Monats ----------
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-usage-month', '5 0 1 * *', $job$ select public.razom_usage_month_reset(); $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 71: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;

-- Prüfen:
--   select jobname, schedule, active from cron.job where jobname = 'razom-usage-month';
--   select full_name, monthly_calls_count, remaining_minutes, open_amount_eur, sub_status from public.clients order by monthly_calls_count desc limit 20;
