-- =====================================================================================
-- RAZOM · Teil 117: Geburtstagsgutschein – kein zweiter Gutschein durch Datumsänderung
--   * Gutschein am Geburtstag, frühestens 335 Tage nach dem letzten (bisher nur „einmal je Kalenderjahr“).
--   * Datum trägt der Kunde einmal selbst ein. Ändern oder nach dem Löschen neu eintragen: nur per Änderungsantrag.
--     Bisher ließ sich das durch Löschen + neu eintragen und durch direktes Schreiben in profiles umgehen.
--   * Löschen bleibt jederzeit möglich (Art. 17 DSGVO); gespeichert bleibt nur die Sperre ohne das Datum.
-- Keine neue Tabelle → keine neuen RLS-Politiken nötig. Mehrfach ausführbar (idempotent).
-- =====================================================================================
alter table public.clients add column if not exists birth_date_locked boolean not null default false;
alter table public.clients add column if not exists birthday_coupon_at date;
update public.clients c set birthday_coupon_at = k.d
  from (select client_id, max((created_at at time zone 'Europe/Berlin')::date) as d from public.client_coupons where kind = 'birthday' group by client_id) k
 where k.client_id = c.id and c.birthday_coupon_at is null;
update public.clients set birth_date_locked = true where birth_date is null and birthday_coupon_at is not null and erased_at is null;

create or replace function public.clients_a82_birth_stamp() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.birth_date is not null and (tg_op = 'INSERT' or old.birth_date is distinct from new.birth_date) then
    -- vom Kunden selbst eingetragen → Zeitstempel; vom Admin/Import → gilt sofort
    new.birth_date_set_at := case when auth.uid() is not null and not public.razom_is_admin() and not public.razom_trusted() then now() else null end;
  end if;
  -- Teil 117: Kunde löscht sein Datum → ein neues nur noch per Änderungsantrag; löscht es der Admin, darf der Kunde neu eintragen
  if tg_op = 'UPDATE' and old.birth_date is not null and new.birth_date is null then
    new.birth_date_locked := auth.uid() is not null and not public.razom_is_admin();
  end if;
  return new;
end $$;

create or replace function public.profiles_teil66_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() or old.role is distinct from 'client' then return new; end if;
  if exists (select 1 from public.clients c where c.profile_id = old.id) then
    new.full_name := old.full_name; new.phone := old.phone; new.phone_verified := old.phone_verified;
    -- Teil 117: ein Geburtsdatum trägt der Kunde nur einmal selbst ein (razom.sync = Übertrag aus der Kundenkarte)
    if new.birth_date is not null and new.birth_date is distinct from old.birth_date and coalesce(current_setting('razom.sync', true), '') <> '1'
       and exists (select 1 from public.clients c where c.profile_id = old.id and (c.birth_date is not null or c.birth_date_locked)) then
      new.birth_date := old.birth_date;
    end if;
  end if;
  return new;
end $$;

create or replace function public.razom_birthday_run() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  d date := (now() at time zone 'Europe/Berlin')::date;
  y integer := extract(year from (now() at time zone 'Europe/Berlin'))::int;
  amt numeric := coalesce((select birthday_coupon_amount from public.platform_settings limit 1), 20);
  days integer := coalesce((select birthday_coupon_days from public.platform_settings limit 1), 30);
  feb28 boolean := extract(month from d) = 2 and extract(day from d) = 28 and not (y % 4 = 0 and (y % 100 <> 0 or y % 400 = 0));
  res jsonb := '[]'::jsonb; c record; n_exp integer := 0; n_skip integer := 0;
begin
  perform set_config('razom.trusted', '1', true);
  perform set_config('razom.ledger_kind', 'birthday_expired', true);
  update public.profiles set birthday_coupon_eur = 0 where birthday_coupon_eur > 0 and birthday_coupon_until < d;
  get diagnostics n_exp = row_count;
  perform set_config('razom.ledger_kind', '', true);
  if amt > 0 then
    for c in
      select x.id, x.profile_id, split_part(x.full_name, ' ', 1) as first_name, x.birth_date_set_at from public.clients x
       where x.birth_date is not null and x.gdpr_consent and not x.is_blocked and coalesce(x.birthday_coupon_year, 0) <> y
         and ((extract(month from x.birth_date) = extract(month from d) and extract(day from x.birth_date) = extract(day from d))
              or (feb28 and extract(month from x.birth_date) = 2 and extract(day from x.birth_date) = 29))
    loop
      -- Teil 82: Geburtsdatum muss mindestens 30 Tage vor dem Geburtstag eingetragen worden sein
      if c.birth_date_set_at is not null and (c.birth_date_set_at at time zone 'Europe/Berlin')::date > d - 30 then
        n_skip := n_skip + 1;
        perform public.razom_sec_log('birthday_coupon_skipped', 'warn', 'clients', c.id::text, jsonb_build_object('reason', 'birth_date_recent'));
        continue;
      end if;
      -- Teil 117: mindestens 335 Tage seit dem letzten Geburtstagsgutschein, auch über den Jahreswechsel und nach Datumsänderung
      if exists (select 1 from public.clients x where x.id = c.id and x.birthday_coupon_at > d - 335)
         or exists (select 1 from public.client_coupons k where k.client_id = c.id and k.kind = 'birthday' and k.created_at > now() - interval '335 days') then
        n_skip := n_skip + 1;
        perform public.razom_sec_log('birthday_coupon_skipped', 'warn', 'clients', c.id::text, jsonb_build_object('reason', 'gap'));
        continue;
      end if;
      insert into public.client_coupons (client_id, kind, title, amount_eur, expires_at, created_by)
      values (c.id, 'birthday', 'Geburtstagsgutschein', amt, d + days, null);
      perform set_config('razom.sync', '1', true);
      update public.clients set birthday_coupon_year = y, birthday_coupon_at = d where id = c.id;
      perform set_config('razom.sync', '', true);
      res := res || jsonb_build_array(jsonb_build_object('id', c.profile_id, 'client_id', c.id, 'name', c.first_name, 'amount', amt, 'until', d + days));
    end loop;
  end if;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('date', d, 'granted', res, 'expired', n_exp, 'skipped_recent', n_skip);
end $$;
revoke all on function public.razom_birthday_run() from public, anon, authenticated;
grant execute on function public.razom_birthday_run() to service_role;

create or replace function public.my_client_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; bd date; em text := lower(trim(coalesce(p->>'email', ''))); rem text[];
        xt jsonb; ni boolean; bs text; bh text; bz text; bc text;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if p ? 'email' and em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then return jsonb_build_object('ok', false, 'reason', 'email'); end if;
  if coalesce(p->>'birth_date', '') <> '' then
    begin bd := (p->>'birth_date')::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end;
    if bd < date '1900-01-01' or bd > current_date then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end if;
    if c.birth_date is distinct from bd and (c.birth_date is not null or c.birth_date_locked) then return jsonb_build_object('ok', false, 'reason', 'birth_locked'); end if;
  end if;
  if p ? 'reminder_defaults' then
    select coalesce(array_agg(x), '{}') into rem from jsonb_array_elements_text(p->'reminder_defaults') x where x in ('1w', '24h', '2h', '1h');
  end if;
  -- Freiwillige Zusatzangaben (Teil 116): nur die mitgeschickten Felder ändern sich
  xt := c.extras;
  if jsonb_typeof(p->'extras') = 'object' then
    if coalesce(btrim(p->'extras'->>'phone2'), '') <> '' and public.razom_phone_norm(p->'extras'->>'phone2') = '' then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;
    xt := public.razom_client_extras(c.extras || (p->'extras'));
  end if;
  -- Rechnungsanschrift (Teil 86)
  ni := case when p ? 'needs_invoice' then coalesce((p->>'needs_invoice')::boolean, false) else c.needs_invoice end;
  bs := case when p ? 'billing_street' then left(regexp_replace(btrim(p->>'billing_street'), '[<>]', '', 'g'), 120) else c.billing_street end;
  bh := case when p ? 'billing_house_number' then left(regexp_replace(btrim(p->>'billing_house_number'), '[<>]', '', 'g'), 12) else c.billing_house_number end;
  bz := case when p ? 'billing_zip' then left(regexp_replace(coalesce(p->>'billing_zip', ''), '\D', '', 'g'), 5) else c.billing_zip end;
  bc := case when p ? 'billing_city' then left(regexp_replace(btrim(p->>'billing_city'), '[<>]', '', 'g'), 80) else c.billing_city end;
  if bz <> '' and (bz !~ '^[0-9]{5}$' or bz = '00000') then return jsonb_build_object('ok', false, 'reason', 'billing_zip'); end if;
  if ni and public.razom_t103_billing_gap(bs, bh, bz, bc) <> '' then   -- Teil 103: leer ist erlaubt, halb ausgefüllt nicht
    return jsonb_build_object('ok', false, 'reason', public.razom_t103_billing_gap(bs, bh, bz, bc));
  end if;
  update public.clients set
         email = case when p ? 'email' then em else email end,
         birth_date = coalesce(birth_date, bd),
         extra_contacts = case when p ? 'extra_contacts' then left(regexp_replace(trim(p->>'extra_contacts'), '[<>]', '', 'g'), 300) else extra_contacts end,
         street = case when p ? 'street' then left(trim(p->>'street'), 160) else street end,
         house_number = case when p ? 'house_number' then left(trim(p->>'house_number'), 20) else house_number end,
         postal_code = case when p ? 'postal_code' then left(trim(p->>'postal_code'), 10) else postal_code end,
         city = case when p ? 'city' then left(trim(p->>'city'), 80) else city end,
         needs_invoice = ni, billing_street = bs, billing_house_number = bh, billing_zip = bz, billing_city = bc, extras = xt
   where id = c.id;                                                                    -- Trigger überträgt ins Profil
  if rem is not null then update public.profiles set reminder_defaults = rem where id = auth.uid(); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_client_save(jsonb) from public, anon;
grant execute on function public.my_client_save(jsonb) to authenticated;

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
    'needs_invoice', c.needs_invoice, 'billing_street', c.billing_street, 'billing_house_number', c.billing_house_number,
    'billing_zip', c.billing_zip, 'billing_city', c.billing_city,
    'extra_contacts', c.extra_contacts, 'onboarded_at', c.onboarded_at, 'extras', c.extras, 'birth_locked', c.birth_date_locked,
    'tariff', case when tf.key is null then null else jsonb_build_object('key', tf.key, 'name', tf.name, 'percent', tf.discount_percent, 'includes', tf.includes) end,
    'orders_count', c.orders_count, 'referrals', greatest(c.referrals_count, (select count(*) from public.clients x where x.referred_by = c.id)),
    'gdpr_consent', c.gdpr_consent, 'gdpr_consent_at', c.gdpr_consent_at, 'blocked', c.is_blocked,
    'coupons', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'kind', k.kind, 'title', k.title, 'amount_eur', k.amount_eur, 'discount_percent', k.discount_percent,
                         'expires_at', k.expires_at, 'is_used', k.is_used, 'used_at', k.used_at, 'activated_at', k.activated_at, 'rest_eur', greatest(k.amount_eur - k.spent_eur, 0), 'seen_at', k.seen_at,
                         'valid', not k.is_used and (k.expires_at is null or k.expires_at >= today)) order by k.is_used, k.expires_at nulls last, k.created_at desc)
                         from public.client_coupons k where k.client_id = c.id and (not k.is_used or k.used_at > now() - interval '90 days')), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'field', r.field_name, 'new_value', r.new_value, 'status', r.status, 'created_at', r.created_at, 'decided_at', r.decided_at) order by r.created_at desc)
                          from public.profile_change_requests r where r.client_id = c.id and (r.status = 'pending' or r.decided_at > now() - interval '14 days')), '[]'::jsonb));
end $$;
revoke all on function public.my_client() from public, anon;
grant execute on function public.my_client() to authenticated;
