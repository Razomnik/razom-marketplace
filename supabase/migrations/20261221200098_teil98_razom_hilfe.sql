-- RAZOM · Teil 98: Razom Hilfe – kostenlose ehrenamtliche Sprachhilfe neben dem bezahlten RAZOM
--
-- Rechtlicher Rahmen (Dokument „AVV, Verarbeitungsverzeichnis und Ehrenamt“, 2026-12-21):
--   * Ehrenamtliche helfen Kunden unentgeltlich (Gefälligkeit, § 662 BGB). Weder der Kunde noch Razom Hilfe zahlt etwas,
--     RAZOM verdient an diesen Anfragen nichts (keine Buchungsgebühr, kein Guthaben, kein Gutschein, keine Minuten).
--   * Bezahlte Arbeit bleibt Dolmetschern mit bestätigter Steuernummer vorbehalten (Teil 48: razom_tax_ok).
--   * Kein Trinkgeld: Dankeschön nur als freiwillige Spende direkt an eine gemeinnützige Organisation (Link, RAZOM
--     berührt das Geld nicht).
--
-- 1. platform_settings: hilfe_public (Schalter, Standard aus), hilfe_fallback_hours (ab wann der Kunde „Über RAZOM
--    beauftragen“ sieht), hilfe_orgs (Spenden-Links [{name,url}]).
-- 2. profiles: hilfe_volunteer, hilfe_terms_at, hilfe_helps, hilfe_pro_requested_at – nur über die RPCs unten änderbar.
-- 3. orders: is_volunteer, hilfe_taken_at, hilfe_converted_at. Trigger orders_zz98_hilfe_guard:
--    Hilfe-Anfrage hat nie einen Preis/Guthaben/Gutschein; Kennzeichen nach dem Anlegen nur per RPC/Admin änderbar.
-- 4. RPCs: hilfe_status, hilfe_join, hilfe_leave, hilfe_board, hilfe_my, hilfe_take, hilfe_release, hilfe_done,
--    hilfe_to_razom, hilfe_pro_request, hilfe_admin_list.

-- ---------- 1. Einstellungen ----------
alter table public.platform_settings add column if not exists hilfe_public boolean not null default false;
alter table public.platform_settings add column if not exists hilfe_fallback_hours integer not null default 24;
alter table public.platform_settings add column if not exists hilfe_orgs jsonb not null default '[]'::jsonb;

create or replace function public.razom_hilfe_on() returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce((select bool_or(s.hilfe_public) from public.platform_settings s), false);
$$;
revoke all on function public.razom_hilfe_on() from public, anon;
grant execute on function public.razom_hilfe_on() to authenticated, service_role;

-- ---------- 2. Profile ----------
alter table public.profiles add column if not exists hilfe_volunteer boolean not null default false;
alter table public.profiles add column if not exists hilfe_terms_at timestamptz;
alter table public.profiles add column if not exists hilfe_helps integer not null default 0;
alter table public.profiles add column if not exists hilfe_pro_requested_at timestamptz;

create or replace function public.profiles_zz98_hilfe_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then
    new.hilfe_volunteer := false; new.hilfe_terms_at := null; new.hilfe_helps := 0; new.hilfe_pro_requested_at := null;
  else
    new.hilfe_volunteer := old.hilfe_volunteer; new.hilfe_terms_at := old.hilfe_terms_at;
    new.hilfe_helps := old.hilfe_helps; new.hilfe_pro_requested_at := old.hilfe_pro_requested_at;
  end if;
  return new;
end $$;
revoke all on function public.profiles_zz98_hilfe_guard() from public, anon, authenticated;
drop trigger if exists profiles_zz98_hilfe_guard on public.profiles;
create trigger profiles_zz98_hilfe_guard before insert or update on public.profiles
  for each row execute function public.profiles_zz98_hilfe_guard();

-- ---------- 3. Aufträge ----------
alter table public.orders add column if not exists is_volunteer boolean not null default false;
alter table public.orders add column if not exists hilfe_taken_at timestamptz;
alter table public.orders add column if not exists hilfe_converted_at timestamptz;
create index if not exists orders_hilfe_open_idx on public.orders (created_at) where is_volunteer and status = 'offen';

create or replace function public.orders_zz98_hilfe_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare n jsonb; k text;
begin
  if tg_op = 'UPDATE' and auth.uid() is not null and not public.razom_trusted() and not public.razom_is_admin() then
    new.is_volunteer := old.is_volunteer;                 -- Umstellen nur über hilfe_to_razom
    new.hilfe_taken_at := old.hilfe_taken_at; new.hilfe_converted_at := old.hilfe_converted_at;
  end if;
  if tg_op = 'INSERT' and auth.uid() is not null and not public.razom_trusted() and not public.razom_is_admin() then
    new.hilfe_taken_at := null; new.hilfe_converted_at := null;
  end if;
  if not coalesce(new.is_volunteer, false) then return new; end if;
  -- Ehrenamtliche Hilfe ist immer kostenlos – auch für den Admin
  n := to_jsonb(new);
  foreach k in array array['agreed_price', 'price', 'total', 'gross_amount', 'platform_fee', 'platform_fee_amount',
                           'translator_payout_amount', 'net_payout', 'credit_applied_eur', 'credit_coupon_eur', 'coupon_eur',
                           'package_minutes_used'] loop
    if public.razom_num(n->>k) > 0 then
      raise exception 'RAZOM_HILFE_FREE: Razom-Hilfe-Anfragen sind kostenlos (Feld %).', k using errcode = '22023';
    end if;
  end loop;
  if coalesce(n->>'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid') then
    raise exception 'RAZOM_HILFE_FREE: Razom-Hilfe-Anfragen haben keine Zahlung.' using errcode = '22023';
  end if;
  return new;
end $$;
revoke all on function public.orders_zz98_hilfe_guard() from public, anon, authenticated;
drop trigger if exists orders_zz98_hilfe_guard on public.orders;
create trigger orders_zz98_hilfe_guard before insert or update on public.orders
  for each row execute function public.orders_zz98_hilfe_guard();

-- ---------- 4. RPCs ----------
create or replace function public.hilfe_status() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'public', public.razom_hilfe_on(),
    'fallback_hours', coalesce((select s.hilfe_fallback_hours from public.platform_settings s order by s.id::text limit 1), 24),
    'orgs', coalesce((select s.hilfe_orgs from public.platform_settings s order by s.id::text limit 1), '[]'::jsonb),
    'volunteer', coalesce(p.hilfe_volunteer, false), 'terms_at', p.hilfe_terms_at, 'helps', coalesce(p.hilfe_helps, 0),
    'pro_requested_at', p.hilfe_pro_requested_at, 'tax_ok', public.razom_tax_ok(auth.uid()), 'admin', public.razom_is_admin())
  from (select 1) x left join public.profiles p on p.id = auth.uid();
$$;

-- Mitmachen: Regeln bestätigt (Checkbox in der App)
create or replace function public.hilfe_join(p_accept boolean) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'login'); end if;
  if not public.razom_hilfe_on() and not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  if not coalesce(p_accept, false) then return jsonb_build_object('ok', false, 'reason', 'terms'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set hilfe_volunteer = true, hilfe_terms_at = now() where id = auth.uid();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.hilfe_leave() returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'login'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set hilfe_volunteer = false where id = auth.uid();
  -- übernommene, noch offene Hilfen gehen zurück auf die Tafel
  update public.orders set translator_id = null, translator_name = null, status = 'offen', accepted_at = null, hilfe_taken_at = null
   where is_volunteer and translator_id = auth.uid() and status = 'angenommen';
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.razom_hilfe_helper() returns boolean
  language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (public.razom_is_admin() or (public.razom_hilfe_on() and exists (
    select 1 from public.profiles p where p.id = auth.uid() and (p.hilfe_volunteer or public.razom_tax_ok(p.id))
      and not coalesce((to_jsonb(p) ->> 'suspended')::boolean, false))));
$$;

-- Ort ohne Straße/Hausnummer: nur PLZ + Ort oder „Telefon/Video“
create or replace function public.razom_hilfe_place(p_addr text) returns text
  language sql immutable as $$
  select case when coalesce(p_addr, '') ~* '^remote|telefon|video' then 'remote'
              else coalesce(substring(coalesce(p_addr, '') from '(\d{5}\s+[^,]+)\s*$'), substring(coalesce(p_addr, '') from '(\d{5})'), '') end;
$$;

-- Tafel: offene Hilfe-Anfragen ohne Kontaktdaten
create or replace function public.hilfe_board() returns setof jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', o.id, 'created_at', o.created_at, 'date', o.order_date, 'time', o.event_time, 'language', o.language,
           'service_type', o.service_type, 'kind', coalesce((to_jsonb(o) -> 'estimate_breakdown') ->> 'kind', ''),
           'place', public.razom_hilfe_place(o.event_address), 'text', left(coalesce(o.description, ''), 400))
    from public.orders o
   where public.razom_hilfe_helper() and o.is_volunteer and o.status = 'offen' and o.translator_id is null
     and o.created_at > now() - interval '45 days' and o.client_id is distinct from auth.uid()
   order by o.created_at
   limit 100;
$$;

-- Eigene übernommene Hilfen (mit Kontakt des Kunden)
create or replace function public.hilfe_my() returns setof jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', o.id, 'status', o.status, 'date', o.order_date, 'time', o.event_time, 'language', o.language,
           'service_type', o.service_type, 'address', o.event_address, 'text', left(coalesce(o.description, ''), 1400),
           'client_name', o.client_name, 'phone', o.contact_phone, 'taken_at', o.hilfe_taken_at, 'completed_at', o.completed_at)
    from public.orders o
   where auth.uid() is not null and o.is_volunteer and o.translator_id = auth.uid() and o.status in ('angenommen', 'abgeschlossen')
     and o.created_at > now() - interval '90 days'
   order by (o.status = 'abgeschlossen'), o.order_date nulls last
   limit 100;
$$;

create or replace function public.hilfe_take(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare nm text; n int;
begin
  if not public.razom_hilfe_helper() then return jsonb_build_object('ok', false, 'reason', 'not_volunteer'); end if;
  select coalesce(nullif(trim(full_name), ''), 'Razom Hilfe') into nm from public.profiles where id = auth.uid();
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = auth.uid(), translator_name = nm, status = 'angenommen', accepted_at = now(), hilfe_taken_at = now()
   where id::text = p_order and is_volunteer and status = 'offen' and translator_id is null and client_id is distinct from auth.uid();
  get diagnostics n = row_count;
  if n = 0 then return jsonb_build_object('ok', false, 'reason', 'taken'); end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.hilfe_release(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'login'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = null, translator_name = null, status = 'offen', accepted_at = null, hilfe_taken_at = null
   where id::text = p_order and is_volunteer and translator_id = auth.uid() and status = 'angenommen';
  get diagnostics n = row_count;
  return jsonb_build_object('ok', n > 0);
end $$;

create or replace function public.hilfe_done(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n int; h int;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'login'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set status = 'abgeschlossen', completed_at = now()
   where id::text = p_order and is_volunteer and translator_id = auth.uid() and status = 'angenommen';
  get diagnostics n = row_count;
  if n = 0 then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  update public.profiles set hilfe_helps = coalesce(hilfe_helps, 0) + 1 where id = auth.uid() returning hilfe_helps into h;
  return jsonb_build_object('ok', true, 'helps', coalesce(h, 0));
end $$;

-- Kunde: niemand hat übernommen → normale (bezahlte) RAZOM-Anfrage
create or replace function public.hilfe_to_razom(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n int; def text;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'login'); end if;
  select nullif(to_jsonb(s) ->> 'default_translator_id', '') into def from public.platform_settings s order by s.id::text limit 1;
  perform set_config('razom.trusted', '1', true);
  update public.orders set is_volunteer = false, hilfe_converted_at = now(), admin_notified_at = null,   -- Admin erhält die Anfrage erneut (jetzt bezahlt)
         preferred_translator_id = case when public.razom_uuid(def) is not null and public.razom_uuid(def) <> auth.uid() then public.razom_uuid(def) else preferred_translator_id end
   where id::text = p_order and is_volunteer and client_id = auth.uid() and status = 'offen' and translator_id is null;
  get diagnostics n = row_count;
  return jsonb_build_object('ok', n > 0);
end $$;

-- Ehrenamtliche/r möchte bezahlt arbeiten → Admin sieht es im Hub
create or replace function public.hilfe_pro_request() returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'login'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set hilfe_pro_requested_at = coalesce(hilfe_pro_requested_at, now()) where id = auth.uid();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.hilfe_admin_list() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then raise exception 'RAZOM_ADMIN: nur für Admin' using errcode = '42501'; end if;
  return jsonb_build_object(
    'volunteers', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name, 'phone', p.phone, 'helps', coalesce(p.hilfe_helps, 0),
        'terms_at', p.hilfe_terms_at, 'pro_requested_at', p.hilfe_pro_requested_at, 'tax_ok', public.razom_tax_ok(p.id), 'active', p.hilfe_volunteer)
        order by p.hilfe_pro_requested_at desc nulls last, p.hilfe_helps desc)
      from public.profiles p where p.hilfe_volunteer or p.hilfe_terms_at is not null), '[]'::jsonb),
    'open', (select count(*) from public.orders where is_volunteer and status = 'offen' and translator_id is null),
    'taken', (select count(*) from public.orders where is_volunteer and status = 'angenommen'),
    'done', (select count(*) from public.orders where is_volunteer and status = 'abgeschlossen'),
    'converted', (select count(*) from public.orders where hilfe_converted_at is not null));
end $$;

do $$
declare f text;
begin
  foreach f in array array['hilfe_status()', 'hilfe_join(boolean)', 'hilfe_leave()', 'razom_hilfe_helper()', 'hilfe_board()', 'hilfe_my()',
                           'hilfe_take(text)', 'hilfe_release(text)', 'hilfe_done(text)', 'hilfe_to_razom(text)', 'hilfe_pro_request()', 'hilfe_admin_list()'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated, service_role', f);
  end loop;
end $$;
revoke all on function public.razom_hilfe_place(text) from public, anon;
grant execute on function public.razom_hilfe_place(text) to authenticated, service_role;

-- Prüfen:
--   select hilfe_public, hilfe_fallback_hours, hilfe_orgs from public.platform_settings;
--   select id, status, is_volunteer, translator_id, hilfe_converted_at from public.orders where is_volunteer or hilfe_converted_at is not null order by created_at desc limit 20;
--   select full_name, hilfe_volunteer, hilfe_helps, hilfe_pro_requested_at from public.profiles where hilfe_terms_at is not null;
