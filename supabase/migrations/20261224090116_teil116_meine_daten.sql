-- =====================================================================================
-- RAZOM · Teil 116: „Meine Daten“ – freiwillige Zusatzangaben des Kunden
--   clients.extras (jsonb, nur bekannte Schlüssel, leere Werte werden nicht gespeichert):
--     salutation  frau | herr                              Anrede für Terminbuchung und Briefe
--     phone2      +49…                                     zweite Nummer / WhatsApp
--     via         telegram | call | whatsapp | email       bevorzugter Kontaktweg
--     time        morning | day | evening                  gut erreichbar
--     langs       [uk, ru, en, de]                         Sprachen beim Termin
--   Bewusst NICHT erfasst: Gesundheit, Krankenversicherung, Staatsangehörigkeit, Ausweisdaten (Art. 5 Abs. 1 lit. c, Art. 9 DSGVO).
-- Keine neue Tabelle → keine neuen RLS-Politiken nötig. Mehrfach ausführbar (idempotent).
-- =====================================================================================
alter table public.clients add column if not exists extras jsonb not null default '{}'::jsonb;

-- Nur erlaubte Schlüssel und Werte; alles andere fällt weg
create or replace function public.razom_client_extras(p jsonb) returns jsonb
  language sql stable set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object(
    'salutation', case when p->>'salutation' in ('frau', 'herr') then p->>'salutation' end,
    'phone2', nullif(public.razom_phone_norm(left(coalesce(p->>'phone2', ''), 40)), ''),
    'via', case when p->>'via' in ('telegram', 'call', 'whatsapp', 'email') then p->>'via' end,
    'time', case when p->>'time' in ('morning', 'day', 'evening') then p->>'time' end,
    'langs', (select jsonb_agg(l order by array_position(array['uk', 'ru', 'en', 'de'], l))
                from (select distinct x as l from jsonb_array_elements_text(case when jsonb_typeof(p->'langs') = 'array' then p->'langs' else '[]'::jsonb end) x
                       where x in ('uk', 'ru', 'en', 'de')) q)));
$$;
revoke all on function public.razom_client_extras(jsonb) from public, anon, authenticated;

-- Jeder Schreibweg wird bereinigt; Leeren bei Anonymisierung (erased_at aus Teil 82)
create or replace function public.clients_t116_extras() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  new.extras := case when new.erased_at is not null then '{}'::jsonb else public.razom_client_extras(coalesce(new.extras, '{}'::jsonb)) end;
  return new;
end $$;
revoke all on function public.clients_t116_extras() from public, anon, authenticated;
drop trigger if exists clients_t116_extras on public.clients;
create trigger clients_t116_extras before insert or update of extras, erased_at on public.clients
  for each row execute function public.clients_t116_extras();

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
    if c.birth_date is not null and c.birth_date <> bd then return jsonb_build_object('ok', false, 'reason', 'birth_locked'); end if;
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

create or replace function public.my_client_forget(p_field text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if p_field is null or p_field not in ('birth_date', 'address', 'billing', 'email', 'extra_contacts', 'extras') then
    return jsonb_build_object('ok', false, 'reason', 'field');
  end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if p_field = 'birth_date' then
    update public.clients set birth_date = null, birth_date_set_at = null where id = c.id;
    -- Profil direkt mit leeren (Push-Trigger überträgt NULL nicht in jedem Fall)
    perform set_config('razom.trusted', '1', true);
    update public.profiles set birth_date = null where id = auth.uid();
    perform set_config('razom.trusted', '', true);
  elsif p_field = 'address' then
    update public.clients set street = '', house_number = '', postal_code = '', city = '' where id = c.id;
    perform set_config('razom.trusted', '1', true);
    update public.profiles set street = '', house_number = '', postal_code = '', city = '', address = null where id = auth.uid();
    perform set_config('razom.trusted', '', true);
  elsif p_field = 'billing' then
    update public.clients set needs_invoice = false, billing_street = '', billing_house_number = '', billing_zip = '', billing_city = '' where id = c.id;
  elsif p_field = 'email' then
    update public.clients set email = '' where id = c.id;
  elsif p_field = 'extras' then
    update public.clients set extras = '{}'::jsonb where id = c.id;
  else
    update public.clients set extra_contacts = '' where id = c.id;
  end if;
  return jsonb_build_object('ok', true, 'field', p_field);
end $$;
revoke all on function public.my_client_forget(text) from public, anon;
grant execute on function public.my_client_forget(text) to authenticated;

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
    'extra_contacts', c.extra_contacts, 'onboarded_at', c.onboarded_at, 'extras', c.extras,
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
    'coupon_eur', (select coalesce(sum(k.amount_eur - k.spent_eur), 0) from public.client_coupons k where k.client_id = c.id and not k.is_used and k.amount_eur > 0 and (k.expires_at is null or k.expires_at >= today)),
    'gdpr_consent', c.gdpr_consent, 'gdpr_consent_at', c.gdpr_consent_at, 'gdpr_consent_source', c.gdpr_consent_source,
    'is_blocked', c.is_blocked, 'admin_note', c.admin_note, 'profile_id', c.profile_id,
    'tg_linked', exists (select 1 from public.telegram_links l where l.user_id = c.profile_id),
    'pending', (select count(*) from public.profile_change_requests q where q.client_id = c.id and q.status = 'pending'),
    'remaining_minutes', c.remaining_minutes, 'monthly_calls_count', case when c.usage_month < m0 then 0 else c.monthly_calls_count end,
    'open_amount_eur', c.open_amount_eur, 'sub_active', public.razom_sub_active(c), 'sub_plan_key', c.sub_plan_key, 'sub_status', c.sub_status,
    'sub_until', c.sub_until, 'sub_source', c.sub_source, 'sub_offered_at', c.sub_offered_at,
    'created_at', c.created_at)
    || jsonb_build_object('needs_invoice', c.needs_invoice, 'billing_street', c.billing_street, 'billing_house_number', c.billing_house_number,
                          'billing_zip', c.billing_zip, 'billing_city', c.billing_city, 'billing_updated_at', c.billing_updated_at, 'extras', c.extras) order by c.is_blocked, lower(c.full_name))
    from public.clients c left join public.profiles p on p.id = c.profile_id), '[]'::jsonb);
end $$;
revoke all on function public.crm_clients() from public, anon;
grant execute on function public.crm_clients() to authenticated;

-- Prüfen:
--   select full_name, extras from public.clients where extras <> '{}'::jsonb limit 20;
