-- RAZOM · Teil 86: Rechnungsanschrift des Kunden („Ich brauche eine offizielle Rechnung“).
--
-- 1) clients: needs_invoice + vier getrennte Felder billing_street / billing_house_number / billing_zip / billing_city
--    (Anschrift des Leistungsempfängers für Rechnungen nach § 14 Abs. 4 Nr. 1 UStG; getrennt von der bisherigen
--    Adresse, damit AppSheet und künftige Rechnungen sie direkt übernehmen können).
-- 2) my_client(): liefert die Felder an den Kunden (nur die eigene Karte, wie bisher).
--    my_client_save(p): speichert sie; ist needs_invoice = true, sind alle vier Felder Pflicht (PLZ 5-stellig).
-- 3) AppSheet: Prüfsumme berücksichtigt die Rechnungsanschrift nur, wenn needs_invoice gesetzt ist
--    (bestehende Kunden kommen dadurch NICHT erneut in die Warteschlange); crm_appsheet_queue liefert die Felder mit.
-- 4) CRM (Admin): crm_clients() liefert die Felder, crm_client_billing() zum Eintragen am Telefon.
-- 5) DSGVO-Löschung (Teil 82): beim Anonymisieren der Karte wird auch die Rechnungsanschrift geleert.
-- RLS unverändert: clients bleibt Admin-only, Kunden lesen/schreiben nur über die security-definer-RPCs (eigene Karte).

-- ---------- 1. Spalten ----------
alter table public.clients add column if not exists needs_invoice boolean not null default false;
alter table public.clients add column if not exists billing_street text not null default '';
alter table public.clients add column if not exists billing_house_number text not null default '';
alter table public.clients add column if not exists billing_zip text not null default '';
alter table public.clients add column if not exists billing_city text not null default '';
alter table public.clients add column if not exists billing_updated_at timestamptz;
alter table public.clients drop constraint if exists clients_billing_chk;
alter table public.clients add constraint clients_billing_chk check (
  char_length(billing_street) <= 120 and char_length(billing_house_number) <= 12 and char_length(billing_city) <= 80
  and (billing_zip = '' or billing_zip ~ '^[0-9]{5}$'));

-- Zeitstempel der letzten Änderung + Leeren bei Anonymisierung (erased_at aus Teil 82)
create or replace function public.clients_t86_billing() returns trigger
  language plpgsql set search_path = public as $$
begin
  if new.erased_at is not null then
    new.needs_invoice := false; new.billing_street := ''; new.billing_house_number := ''; new.billing_zip := ''; new.billing_city := '';
  end if;
  if tg_op = 'INSERT' or new.needs_invoice is distinct from old.needs_invoice or new.billing_street is distinct from old.billing_street
     or new.billing_house_number is distinct from old.billing_house_number or new.billing_zip is distinct from old.billing_zip
     or new.billing_city is distinct from old.billing_city then
    new.billing_updated_at := now();
  end if;
  return new;
end $$;
revoke all on function public.clients_t86_billing() from public, anon, authenticated;
drop trigger if exists clients_t86_billing on public.clients;
create trigger clients_t86_billing before insert or update on public.clients
  for each row execute function public.clients_t86_billing();

-- ---------- 2. Kundensicht ----------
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
    'extra_contacts', c.extra_contacts, 'onboarded_at', c.onboarded_at,
    'tariff', case when tf.key is null then null else jsonb_build_object('key', tf.key, 'name', tf.name, 'percent', tf.discount_percent, 'includes', tf.includes) end,
    'orders_count', c.orders_count, 'referrals', greatest(c.referrals_count, (select count(*) from public.clients x where x.referred_by = c.id)),
    'gdpr_consent', c.gdpr_consent, 'gdpr_consent_at', c.gdpr_consent_at, 'blocked', c.is_blocked,
    'coupons', coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'kind', k.kind, 'title', k.title, 'amount_eur', k.amount_eur, 'discount_percent', k.discount_percent,
                         'expires_at', k.expires_at, 'is_used', k.is_used, 'used_at', k.used_at, 'activated_at', k.activated_at, 'seen_at', k.seen_at,
                         'valid', not k.is_used and (k.expires_at is null or k.expires_at >= today)) order by k.is_used, k.expires_at nulls last, k.created_at desc)
                         from public.client_coupons k where k.client_id = c.id and (not k.is_used or k.used_at > now() - interval '90 days')), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'field', r.field_name, 'new_value', r.new_value, 'status', r.status, 'created_at', r.created_at, 'decided_at', r.decided_at) order by r.created_at desc)
                          from public.profile_change_requests r where r.client_id = c.id and (r.status = 'pending' or r.decided_at > now() - interval '14 days')), '[]'::jsonb));
end $$;
revoke all on function public.my_client() from public, anon;
grant execute on function public.my_client() to authenticated;

-- Speichern nur der übergebenen Felder; Geburtsdatum nur, solange es leer ist (danach Änderungsantrag)
create or replace function public.my_client_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; bd date; em text := lower(trim(coalesce(p->>'email', ''))); rem text[];
        ni boolean; bs text; bh text; bz text; bc text;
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
  -- Rechnungsanschrift (Teil 86)
  ni := case when p ? 'needs_invoice' then coalesce((p->>'needs_invoice')::boolean, false) else c.needs_invoice end;
  bs := case when p ? 'billing_street' then left(regexp_replace(btrim(p->>'billing_street'), '[<>]', '', 'g'), 120) else c.billing_street end;
  bh := case when p ? 'billing_house_number' then left(regexp_replace(btrim(p->>'billing_house_number'), '[<>]', '', 'g'), 12) else c.billing_house_number end;
  bz := case when p ? 'billing_zip' then left(regexp_replace(coalesce(p->>'billing_zip', ''), '\D', '', 'g'), 5) else c.billing_zip end;
  bc := case when p ? 'billing_city' then left(regexp_replace(btrim(p->>'billing_city'), '[<>]', '', 'g'), 80) else c.billing_city end;
  if bz <> '' and (bz !~ '^[0-9]{5}$' or bz = '00000') then return jsonb_build_object('ok', false, 'reason', 'billing_zip'); end if;
  if ni then
    if char_length(bs) < 2 then return jsonb_build_object('ok', false, 'reason', 'billing_street'); end if;
    if bh !~ '[0-9]' then return jsonb_build_object('ok', false, 'reason', 'billing_house_number'); end if;
    if bz = '' then return jsonb_build_object('ok', false, 'reason', 'billing_zip'); end if;
    if char_length(bc) < 2 then return jsonb_build_object('ok', false, 'reason', 'billing_city'); end if;
  end if;
  update public.clients set
         email = case when p ? 'email' then em else email end,
         birth_date = coalesce(birth_date, bd),
         extra_contacts = case when p ? 'extra_contacts' then left(regexp_replace(trim(p->>'extra_contacts'), '[<>]', '', 'g'), 300) else extra_contacts end,
         street = case when p ? 'street' then left(trim(p->>'street'), 160) else street end,
         house_number = case when p ? 'house_number' then left(trim(p->>'house_number'), 20) else house_number end,
         postal_code = case when p ? 'postal_code' then left(trim(p->>'postal_code'), 10) else postal_code end,
         city = case when p ? 'city' then left(trim(p->>'city'), 80) else city end,
         needs_invoice = ni, billing_street = bs, billing_house_number = bh, billing_zip = bz, billing_city = bc
   where id = c.id;                                                                    -- Trigger überträgt ins Profil
  if rem is not null then update public.profiles set reminder_defaults = rem where id = auth.uid(); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_client_save(jsonb) from public, anon;
grant execute on function public.my_client_save(jsonb) to authenticated;

-- ---------- 3. AppSheet ----------
-- Ohne „Rechnung nötig“ bleibt die Prüfsumme identisch zu Teil 69 (concat_ws überspringt NULL).
create or replace function public.razom_client_sheet_hash(c public.clients) returns text
  language sql stable set search_path = public as $$
  select md5(concat_ws('|', c.full_name, coalesce(nullif(c.phone_norm, ''), c.phone), c.email, c.street, c.house_number, c.postal_code, c.city,
                       c.birth_date::text, c.tariff_key, c.gdpr_consent::text, c.gdpr_consent_at::date::text, c.referred_by::text, c.referred_by_name, c.extra_contacts,
                       case when c.needs_invoice then concat_ws('|', 'rechnung', c.billing_street, c.billing_house_number, c.billing_zip, c.billing_city) end));
$$;

create or replace function public.crm_appsheet_queue(p_archive boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then raise exception 'RAZOM: nur Admin' using errcode = '42501'; end if;
  return jsonb_build_object(
    'clients', coalesce((select jsonb_agg(x order by x->>'created_at' desc) from (
      select jsonb_build_object('id', c.id, 'full_name', c.full_name, 'phone', coalesce(nullif(c.phone_norm, ''), c.phone), 'email', c.email,
        'street', trim(concat_ws(' ', nullif(c.street, ''), nullif(c.house_number, ''))), 'plz_city', trim(concat_ws(' ', nullif(c.postal_code, ''), nullif(c.city, ''))),
        'needs_invoice', c.needs_invoice, 'billing_street', c.billing_street, 'billing_house_number', c.billing_house_number,
        'billing_zip', c.billing_zip, 'billing_city', c.billing_city,
        'birth_date', c.birth_date, 'tariff', (select tf.name from public.client_tariffs tf where tf.key = c.tariff_key),
        'gdpr', c.gdpr_consent, 'gdpr_at', c.gdpr_consent_at,
        'referred_by', coalesce((select r.full_name from public.clients r where r.id = c.referred_by), nullif(c.referred_by_name, '')),
        'extra_contacts', c.extra_contacts, 'is_new', c.appsheet_hash is null, 'appsheet_at', c.appsheet_at, 'created_at', c.created_at) as x
      from public.clients c
      where case when p_archive then c.appsheet_hash is not null and c.appsheet_hash = public.razom_client_sheet_hash(c) and c.appsheet_at > now() - interval '60 days'
                 else c.appsheet_hash is distinct from public.razom_client_sheet_hash(c) and (c.profile_id is not null or c.created_at > now() - interval '30 days') end
      limit 300) s), '[]'::jsonb),
    'orders', coalesce((select jsonb_agg(x order by x->>'created_at' desc) from (
      select jsonb_build_object('id', o.id::text, 'order_date', o.order_date, 'event_time', o.event_time, 'event_address', o.event_address, 'language', o.language,
        'description', o.description, 'status', o.status, 'client_name', o.client_name, 'contact_phone', o.contact_phone,
        'estimate_min', o.estimate_min, 'estimate_max', o.estimate_max, 'breakdown', o.estimate_breakdown, 'reminders', o.reminder_offsets,
        'coupon_title', o.coupon_title, 'coupon_eur', o.coupon_eur, 'appsheet_at', o.appsheet_at, 'created_at', o.created_at,
        'client', (select jsonb_build_object('id', c.id, 'full_name', c.full_name, 'phone', coalesce(nullif(c.phone_norm, ''), c.phone),
                   'needs_invoice', c.needs_invoice, 'billing_street', c.billing_street, 'billing_house_number', c.billing_house_number,
                   'billing_zip', c.billing_zip, 'billing_city', c.billing_city)
                   from public.clients c where c.profile_id::text = o.client_id::text)) as x
      from public.orders o
      where case when p_archive then o.appsheet_at > now() - interval '60 days' else o.appsheet_at is null and o.created_at > now() - interval '120 days' end
        and coalesce(o.status, '') <> 'storniert'
      limit 300) s), '[]'::jsonb));
end $$;
revoke all on function public.crm_appsheet_queue(boolean) from public, anon;
grant execute on function public.crm_appsheet_queue(boolean) to authenticated;

-- ---------- 4. CRM (Admin): Liste mit Rechnungsanschrift, Admin trägt sie auch telefonisch ein ----------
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
    'created_at', c.created_at)
    || jsonb_build_object('needs_invoice', c.needs_invoice, 'billing_street', c.billing_street, 'billing_house_number', c.billing_house_number,
                          'billing_zip', c.billing_zip, 'billing_city', c.billing_city, 'billing_updated_at', c.billing_updated_at) order by c.is_blocked, lower(c.full_name))
    from public.clients c left join public.profiles p on p.id = c.profile_id), '[]'::jsonb);
end $$;
revoke all on function public.crm_clients() from public, anon;
grant execute on function public.crm_clients() to authenticated;

create or replace function public.crm_client_billing(p_client uuid, p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare ni boolean := coalesce((p->>'needs_invoice')::boolean, false);
        bs text := left(regexp_replace(btrim(coalesce(p->>'billing_street', '')), '[<>]', '', 'g'), 120);
        bh text := left(regexp_replace(btrim(coalesce(p->>'billing_house_number', '')), '[<>]', '', 'g'), 12);
        bz text := left(regexp_replace(coalesce(p->>'billing_zip', ''), '\D', '', 'g'), 5);
        bc text := left(regexp_replace(btrim(coalesce(p->>'billing_city', '')), '[<>]', '', 'g'), 80);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if bz <> '' and (bz !~ '^[0-9]{5}$' or bz = '00000') then return jsonb_build_object('ok', false, 'reason', 'billing_zip'); end if;
  if ni then
    if char_length(bs) < 2 then return jsonb_build_object('ok', false, 'reason', 'billing_street'); end if;
    if bh !~ '[0-9]' then return jsonb_build_object('ok', false, 'reason', 'billing_house_number'); end if;
    if bz = '' then return jsonb_build_object('ok', false, 'reason', 'billing_zip'); end if;
    if char_length(bc) < 2 then return jsonb_build_object('ok', false, 'reason', 'billing_city'); end if;
  end if;
  update public.clients set needs_invoice = ni, billing_street = bs, billing_house_number = bh, billing_zip = bz, billing_city = bc
   where id = p_client;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.crm_client_billing(uuid, jsonb) from public, anon;
grant execute on function public.crm_client_billing(uuid, jsonb) to authenticated;
