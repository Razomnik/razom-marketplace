-- =====================================================================================
-- RAZOM · Teil 122: Geburtstagskarte mit Gutschein, Geschenk-Link für neue Menschen, freiwillige Meinung
--   gift_invites: Geschenk-Link des Admins. Einmal und nur von einem Konto einlösbar, 21 Tage gültig.
--     Kein Name, keine Nummer: über die eingeladene Person ist bis zur Anmeldung nichts gespeichert (Art. 5 Abs. 1 lit. c DSGVO).
--     Der Name auf der Karte bleibt im Browser des Admins; verschickt wird die Karte vom Telefon des Admins, nie vom Server.
--   Einlösen = Geburtstagsgutschein (kind 'birthday'). Es gilt die Regel aus Teil 117: höchstens einer in 335 Tagen.
--     birthday_coupon_at wird gesetzt, der automatische Gutschein am Geburtstag kommt danach nicht zusätzlich.
--     Die 30-Tage-Regel für das selbst eingetragene Datum entfällt hier, weil RAZOM das Geschenk persönlich vergibt.
--   client_opinions: Meinung zu RAZOM, freiwillig und ohne Einfluss auf Geschenke (§§ 5a, 5b UWG).
--     publish_ok nur mit eigenem Häkchen des Kunden (Art. 6 Abs. 1 lit. a DSGVO), jederzeit widerrufbar.
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================
create table if not exists public.gift_invites (
  id           uuid primary key default gen_random_uuid(),
  token        text not null unique default replace(gen_random_uuid()::text, '-', '') check (token ~ '^[0-9a-f]{32}$'),
  amount_eur   numeric(10, 2) not null check (amount_eur > 0 and amount_eur <= 200),
  created_at   timestamptz not null default now(),
  created_by   uuid,
  expires_at   date not null,
  redeemed_at  timestamptz,
  client_id    uuid references public.clients (id) on delete set null
);
alter table public.gift_invites enable row level security;
drop policy if exists gift_invites_read on public.gift_invites;
create policy gift_invites_read on public.gift_invites for select to authenticated using (public.razom_is_admin());
revoke all on public.gift_invites from anon;
revoke insert, update, delete on public.gift_invites from authenticated;

create table if not exists public.client_opinions (
  profile_id   uuid primary key references public.profiles (id) on delete cascade,
  body         text not null default '' check (char_length(body) <= 1000),
  recommend    text not null default '' check (recommend in ('', 'yes', 'maybe', 'no')),
  publish_ok   boolean not null default false,
  publish_at   timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  notified_at  timestamptz
);
alter table public.client_opinions enable row level security;
drop policy if exists client_opinions_read on public.client_opinions;
create policy client_opinions_read on public.client_opinions for select to authenticated using (profile_id = auth.uid() or public.razom_is_admin());
revoke all on public.client_opinions from anon;
revoke insert, update, delete on public.client_opinions from authenticated;

-- ---------- 1. Geburtstagsgutschein vergeben: eine Stelle für Link und Kundenkarte ----------
create or replace function public.razom_birthday_grant(p_client uuid, p_amount numeric, p_by uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; d date := (now() at time zone 'Europe/Berlin')::date; days integer; nid uuid;
begin
  select * into c from public.clients where id = p_client for update;
  if not found or c.erased_at is not null then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  if coalesce(p_amount, 0) <= 0 then return jsonb_build_object('ok', false, 'reason', 'value'); end if;
  if c.birthday_coupon_at > d - 335
     or exists (select 1 from public.client_coupons k where k.client_id = c.id and k.kind = 'birthday' and k.created_at > now() - interval '335 days') then
    return jsonb_build_object('ok', false, 'reason', 'gift_gap');
  end if;
  days := coalesce((select birthday_coupon_days from public.platform_settings limit 1), 30);
  insert into public.client_coupons (client_id, kind, title, amount_eur, expires_at, created_by)
  values (c.id, 'birthday', 'Geburtstagsgutschein', p_amount, d + days, p_by) returning id into nid;
  perform set_config('razom.sync', '1', true);
  update public.clients set birthday_coupon_year = extract(year from d)::int, birthday_coupon_at = d where id = c.id;
  perform set_config('razom.sync', '', true);
  return jsonb_build_object('ok', true, 'id', nid, 'amount', p_amount, 'until', d + days);
end $$;
revoke all on function public.razom_birthday_grant(uuid, numeric, uuid) from public, anon, authenticated;

create or replace function public.razom_birthday_amount() returns numeric
  language sql stable security definer set search_path = public as $$ select coalesce((select birthday_coupon_amount from public.platform_settings limit 1), 10)::numeric $$;
revoke all on function public.razom_birthday_amount() from public, anon, authenticated;

-- Admin schenkt aus der Kundenkarte
create or replace function public.crm_birthday_gift(p_client uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return public.razom_birthday_grant(p_client, public.razom_birthday_amount(), auth.uid());
end $$;
revoke all on function public.crm_birthday_gift(uuid) from public, anon;
grant execute on function public.crm_birthday_gift(uuid) to authenticated;

-- Zwei Karten einer Person werden zusammengeführt (Teil 66/87) → vom selben Geburtstag bleibt nur ein Gutschein gültig
create or replace function public.client_coupons_t122_merge() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'birthday' and new.spent_eur = 0 and not new.is_used and new.expired_at is null
     and exists (select 1 from public.client_coupons k where k.client_id = new.client_id and k.id <> new.id and k.kind = 'birthday'
                  and k.expired_at is null and abs(extract(epoch from k.created_at - new.created_at)) < 335 * 86400) then
    update public.client_coupons set expired_at = now(), expires_at = (now() at time zone 'Europe/Berlin')::date - 1 where id = new.id;
  end if;
  return null;
end $$;
revoke all on function public.client_coupons_t122_merge() from public, anon, authenticated;
drop trigger if exists client_coupons_t122_merge on public.client_coupons;
create trigger client_coupons_t122_merge after update of client_id on public.client_coupons
  for each row when (old.client_id is distinct from new.client_id) execute function public.client_coupons_t122_merge();

-- ---------- 2. Geschenk-Link ----------
create or replace function public.crm_gift_invite_new() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare g public.gift_invites; amt numeric := public.razom_birthday_amount();
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if amt <= 0 then return jsonb_build_object('ok', false, 'reason', 'value'); end if;
  insert into public.gift_invites (amount_eur, created_by, expires_at) values (amt, auth.uid(), (now() at time zone 'Europe/Berlin')::date + 21) returning * into g;
  return jsonb_build_object('ok', true, 'id', g.id, 'token', g.token, 'amount', g.amount_eur, 'expires_at', g.expires_at, 'state', 'open', 'created_at', g.created_at, 'days', coalesce((select birthday_coupon_days from public.platform_settings limit 1), 30));
end $$;
revoke all on function public.crm_gift_invite_new() from public, anon;
grant execute on function public.crm_gift_invite_new() to authenticated;

create or replace function public.crm_gift_invite_list() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare d date := (now() at time zone 'Europe/Berlin')::date;
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x.j order by x.at desc) from (
    select g.created_at as at, jsonb_build_object('id', g.id, 'token', case when g.redeemed_at is null then g.token end, 'amount', g.amount_eur, 'created_at', g.created_at,
             'expires_at', g.expires_at, 'state', case when g.redeemed_at is not null then 'used' when g.expires_at < d then 'expired' else 'open' end,
             'redeemed_at', g.redeemed_at, 'client_id', c.id, 'client_name', c.full_name, 'days', coalesce((select birthday_coupon_days from public.platform_settings limit 1), 30)) as j
      from public.gift_invites g left join public.clients c on c.id = g.client_id order by g.created_at desc limit 100) x), '[]'::jsonb);
end $$;
revoke all on function public.crm_gift_invite_list() from public, anon;
grant execute on function public.crm_gift_invite_list() to authenticated;

-- Zurückziehen, solange niemand eingelöst hat
create or replace function public.crm_gift_invite_revoke(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  delete from public.gift_invites where id = p_id and redeemed_at is null;
  return case when found then jsonb_build_object('ok', true) else jsonb_build_object('ok', false, 'reason', 'gift_used') end;
end $$;
revoke all on function public.crm_gift_invite_revoke(uuid) from public, anon;
grant execute on function public.crm_gift_invite_revoke(uuid) to authenticated;

-- Nur für den Bot: gilt der Link noch? (Begrüßung bei /start gift_…)
create or replace function public.razom_gift_peek(p_token text) returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_build_object('ok', g.redeemed_at is null and g.expires_at >= (now() at time zone 'Europe/Berlin')::date, 'amount', g.amount_eur, 'expires_at', g.expires_at)
                     from public.gift_invites g where g.token = p_token), jsonb_build_object('ok', false));
$$;
revoke all on function public.razom_gift_peek(text) from public, anon, authenticated;
grant execute on function public.razom_gift_peek(text) to service_role;

-- Eingeladene Person löst nach der Anmeldung ein. Scheitert es an der eigenen Karte, bleibt der Link unverbraucht.
create or replace function public.my_gift_redeem(p_token text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare g public.gift_invites; c public.clients; r jsonb;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not public.razom_rate_hit('db:gift:' || auth.uid()::text, 20, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'client') then return jsonb_build_object('ok', false, 'reason', 'not_client'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  select * into g from public.gift_invites where token = p_token for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'gift_link'); end if;
  if g.redeemed_at is not null then return jsonb_build_object('ok', false, 'reason', case when g.client_id = c.id then 'gift_mine' else 'gift_used' end); end if;
  if g.expires_at < (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'gift_expired'); end if;
  r := public.razom_birthday_grant(c.id, g.amount_eur, g.created_by);
  if (r ->> 'ok')::boolean then update public.gift_invites set redeemed_at = now(), client_id = c.id where id = g.id; end if;
  return r;
end $$;
revoke all on function public.my_gift_redeem(text) from public, anon;
grant execute on function public.my_gift_redeem(text) to authenticated;

-- Aufräumen: nicht eingelöste Links 30 Tage nach Ablauf, eingelöste nach einem Jahr
create or replace function public.razom_gift_cleanup() returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  delete from public.gift_invites where (redeemed_at is null and expires_at < (now() at time zone 'Europe/Berlin')::date - 30) or redeemed_at < now() - interval '365 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.razom_gift_cleanup() from public, anon, authenticated;
grant execute on function public.razom_gift_cleanup() to service_role;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-gift-cleanup', '25 3 * * *', $job$ select public.razom_gift_cleanup(); $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 122: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;

-- ---------- 3. Meinung ----------
create or replace function public.my_opinion() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('body', body, 'recommend', recommend, 'publish_ok', publish_ok, 'updated_at', updated_at) from public.client_opinions where profile_id = auth.uid();
$$;
revoke all on function public.my_opinion() from public, anon;
grant execute on function public.my_opinion() to authenticated;

create or replace function public.my_opinion_save(p_body text, p_recommend text, p_publish boolean) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare b text := left(regexp_replace(btrim(coalesce(p_body, '')), '[<>]', '', 'g'), 1000); r text := coalesce(p_recommend, ''); pub boolean := coalesce(p_publish, false);
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'client' and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'not_client'); end if;
  if r not in ('', 'yes', 'maybe', 'no') then r := ''; end if;
  if b = '' and r = '' then return jsonb_build_object('ok', false, 'reason', 'opinion_empty'); end if;
  if b <> '' and public.razom_has_diagnosis(b) then return jsonb_build_object('ok', false, 'reason', 'opinion_health'); end if;
  if not public.razom_rate_hit('db:opinion:' || auth.uid()::text, 10, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  pub := pub and b <> '';
  insert into public.client_opinions as o (profile_id, body, recommend, publish_ok, publish_at)
  values (auth.uid(), b, r, pub, case when pub then now() end)
  on conflict (profile_id) do update set body = excluded.body, recommend = excluded.recommend, publish_ok = excluded.publish_ok,
    publish_at = case when not excluded.publish_ok then null when o.publish_ok and o.body = excluded.body then o.publish_at else now() end, updated_at = now();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_opinion_save(text, text, boolean) from public, anon;
grant execute on function public.my_opinion_save(text, text, boolean) to authenticated;

create or replace function public.my_opinion_delete() returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  delete from public.client_opinions where profile_id = auth.uid();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_opinion_delete() from public, anon;
grant execute on function public.my_opinion_delete() to authenticated;

-- Admin: dazu, was bei einer Veröffentlichung offenzulegen ist (Geschenk erhalten? schon Kunde mit erledigtem Termin?)
create or replace function public.crm_opinions() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(x.j order by x.at desc) from (
    select o.updated_at as at, jsonb_build_object('client_id', c.id, 'name', coalesce(c.full_name, p.full_name, ''), 'body', o.body, 'recommend', o.recommend, 'publish_ok', o.publish_ok, 'updated_at', o.updated_at,
             'gift', exists (select 1 from public.client_coupons k where k.client_id = c.id),
             'customer', exists (select 1 from public.orders r where r.client_id::text = o.profile_id::text and r.status in ('abgeschlossen', 'bezahlt'))) as j
      from public.client_opinions o join public.profiles p on p.id = o.profile_id left join public.clients c on c.profile_id = o.profile_id
     order by o.updated_at desc limit 200) x), '[]'::jsonb);
end $$;
revoke all on function public.crm_opinions() from public, anon;
grant execute on function public.crm_opinions() to authenticated;

-- Kontolöschung (Teil 82) → Meinung löschen
create or replace function public.razom_t122_opinion_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then delete from public.client_opinions where profile_id = new.id; end if;
  return new;
end $$;
revoke all on function public.razom_t122_opinion_erase() from public, anon, authenticated;
drop trigger if exists profiles_t122_opinion_erase on public.profiles;
create trigger profiles_t122_opinion_erase after update of erased_at on public.profiles
  for each row execute function public.razom_t122_opinion_erase();

-- ---------- 4. Datenkopie (Art. 15/20 DSGVO) und Admin-Sicherung ----------
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t121()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t121; end if;
  if to_regprocedure('public.razom_admin_backup_t121()') is null then alter function public.razom_admin_backup() rename to razom_admin_backup_t121; end if;
end $$;
revoke all on function public.razom_my_data_export_t121() from public, anon, authenticated;
revoke all on function public.razom_admin_backup_t121() from public, anon, authenticated;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t121();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,client_opinions}', public.razom_rows('client_opinions', 'profile_id::text = $1', auth.uid()::text, array[]::text[]));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;
create or replace function public.razom_admin_backup() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_admin_backup_t121(); a jsonb;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  a := public.razom_rows('client_opinions', 'true', '');
  r := jsonb_set(r, '{data}', (r -> 'data') || jsonb_build_object('client_opinions', a));
  return jsonb_set(r, '{counts}', (r -> 'counts') || jsonb_build_object('client_opinions', jsonb_array_length(a)));
end $$;
revoke all on function public.razom_admin_backup() from public, anon;
grant execute on function public.razom_admin_backup() to authenticated;
