-- RAZOM · Teil 69: Admin-Bindung an @razom_hilfe, Erstregistrierung (DSGVO, Name in Latein), Geburtsdatum einmalig,
-- zusätzliche Kontakte, Geschenk-Gutschein mit Konfetti, Geburtstags-/Geschenkgutschein bis 0 €, AppSheet-Warteschlange,
-- KI-Wissensbasis (ai_faq), privater Kalender (.ics) nur serverseitig, Preisliste: Terminvereinbarung 5 €, Sichtbarkeit.
--
-- Idempotent (mehrfach ausführbar). Sicherheit der Admin-Bindung:
--   * Telegram-Benutzername und Telefonnummer dienen NUR einmalig als Start-Kennung (admin_bootstrap). Sobald eine
--     numerische Telegram-ID festgelegt ist (pinned_tg_id), zählt ausschließlich diese ID (admin_telegram).
--   * Ein später geänderter / neu vergebener Benutzername bekommt dadurch keinen Admin-Zugang.

-- ---------- 1. Admin-Bindung ----------
create table if not exists public.admin_bootstrap (
  kind          text not null check (kind in ('tg_username', 'phone')),
  value         text not null check (char_length(value) between 3 and 80),
  pinned_tg_id  bigint,
  pinned_at     timestamptz,
  created_at    timestamptz not null default now(),
  primary key (kind, value)
);
alter table public.admin_bootstrap enable row level security;
drop policy if exists admin_bootstrap_admin on public.admin_bootstrap;
create policy admin_bootstrap_admin on public.admin_bootstrap for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.admin_bootstrap from anon;
grant select, insert, update, delete on public.admin_bootstrap to authenticated;
insert into public.admin_bootstrap (kind, value) values ('tg_username', 'razom_hilfe'), ('phone', '+4917626819653') on conflict do nothing;

-- Jetzt sofort: bekannte Telegram-IDs von @razom_hilfe bzw. +49 176 26819653 an das Admin-Konto binden
do $$
declare adm uuid; r record; n integer := 0;
begin
  select id into adm from public.profiles where role = 'admin' order by created_at nulls last, id limit 1;
  if adm is null then                                                              -- noch kein Admin: verknüpftes Konto befördern
    begin
      select c.profile_id into adm from public.clients c where c.phone_norm = '+4917626819653' and c.profile_id is not null limit 1;
      if adm is null then select l.user_id into adm from public.telegram_links l where lower(l.telegram_username) = 'razom_hilfe' limit 1; end if;
    exception when undefined_table or undefined_column then adm := null; end;
    if adm is not null then
      perform set_config('razom.trusted', '1', true);
      update public.profiles set role = 'admin' where id = adm;
      perform set_config('razom.trusted', '', true);
    end if;
  end if;
  if adm is null then return; end if;
  for r in
    select distinct tid from (
      select l.telegram_id as tid from public.telegram_links l where lower(l.telegram_username) = 'razom_hilfe'
      union select v.telegram_id from public.telegram_phone_verifications v where v.phone = '+4917626819653'
      union select l.telegram_id from public.telegram_links l join public.clients c on c.profile_id = l.user_id where c.phone_norm = '+4917626819653'
    ) x where tid is not null
  loop
    insert into public.admin_telegram (telegram_id, profile_id) values (r.tid, adm)
      on conflict (telegram_id) do update set profile_id = excluded.profile_id;
    update public.admin_bootstrap set pinned_tg_id = r.tid, pinned_at = now() where pinned_tg_id is null;
    n := n + 1;
  end loop;
  raise notice 'Teil 69: % Telegram-ID(s) an das Admin-Konto gebunden', n;
end $$;

-- ---------- 2. Kundenkarte: Erstregistrierung, zusätzliche Kontakte, AppSheet ----------
alter table public.clients add column if not exists extra_contacts text not null default '';
do $$ begin
  alter table public.clients add constraint clients_teil69_extra_chk check (char_length(extra_contacts) <= 300);
exception when duplicate_object then null; end $$;
alter table public.clients add column if not exists onboarded_at timestamptz;
alter table public.clients add column if not exists appsheet_hash text;
alter table public.clients add column if not exists appsheet_at timestamptz;
alter table public.orders add column if not exists appsheet_at timestamptz;
-- Bestandskunden mit Einwilligung gelten als registriert (kein erneuter Registrierungsschirm)
update public.clients set onboarded_at = coalesce(gdpr_consent_at, created_at) where onboarded_at is null and gdpr_consent;

-- ---------- 3. Gutscheine: Geschenk, „gesehen“ (Konfetti nur einmal) ----------
alter table public.client_coupons drop constraint if exists client_coupons_kind_check;
do $$ begin
  alter table public.client_coupons add constraint client_coupons_kind_check check (kind in ('personal', 'promo', 'birthday', 'gift'));
exception when duplicate_object then null; end $$;
alter table public.client_coupons add column if not exists seen_at timestamptz;
-- Bereits bekannte Gutscheine nicht nachträglich feiern
update public.client_coupons set seen_at = coalesce(activated_at, created_at) where seen_at is null and created_at < now() - interval '1 day';

create or replace function public.coupon_seen(p_ids uuid[]) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  update public.client_coupons k set seen_at = now()
   where k.id = any(coalesce(p_ids, '{}')) and k.seen_at is null and k.client_id = (select id from public.clients where profile_id = auth.uid());
  get diagnostics n = row_count;
  return jsonb_build_object('ok', true, 'n', n);
end $$;
revoke all on function public.coupon_seen(uuid[]) from public, anon;
grant execute on function public.coupon_seen(uuid[]) to authenticated;

-- Geschenk-Gutschein aus der CRM (ein Tipp, Standard 20 €; Geburtstags- und Geschenkgutscheine dürfen bis 0 € mindern)
create or replace function public.crm_gift_coupon(p_client uuid, p_amount numeric) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare nid uuid; amt numeric := round(coalesce(p_amount, 20), 2);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if amt <= 0 or amt > 1000 then return jsonb_build_object('ok', false, 'reason', 'value'); end if;
  if not exists (select 1 from public.clients where id = p_client) then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  insert into public.client_coupons (client_id, kind, title, amount_eur, expires_at, created_by)
  values (p_client, 'gift', 'Geschenk von RAZOM', amt, (now() at time zone 'Europe/Berlin')::date + 365, auth.uid())
  returning id into nid;
  return jsonb_build_object('ok', true, 'id', nid, 'amount', amt);
end $$;
revoke all on function public.crm_gift_coupon(uuid, numeric) from public, anon;
grant execute on function public.crm_gift_coupon(uuid, numeric) to authenticated;

-- Gutschein auf eine Anfrage: Geburtstag/Geschenk bis 0 €, sonst höchstens bis auf den Mindestbetrag und nur ab Schwelle
create or replace function public.apply_client_coupon(p_order text, p_coupon uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; k public.client_coupons; c public.clients; eur numeric := 0; mn numeric := 20; th numeric := 25;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select id, client_id, status, coupon_id, estimate_max into o from public.orders where id::text = p_order for update;
  if not found or o.client_id::text <> auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if coalesce(o.status, '') <> 'offen' or o.coupon_id is not null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  select * into k from public.client_coupons where id = p_coupon and client_id = c.id for update;
  if not found or k.is_used then return jsonb_build_object('ok', false, 'reason', 'coupon'); end if;
  if k.expires_at is not null and k.expires_at < (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'expired'); end if;
  begin select coalesce(min_total_eur, 20), coalesce(welcome_from_eur, 25) into mn, th from public.platform_settings limit 1; exception when others then null; end;
  if k.kind in ('birthday', 'gift') then mn := 0; th := 0; end if;                   -- Teil 69: Geschenk deckt den Termin ganz
  if coalesce(o.estimate_max, 0) > 0 and o.estimate_max < th then return jsonb_build_object('ok', false, 'reason', 'threshold'); end if;
  if k.amount_eur > 0 then eur := case when coalesce(o.estimate_max, 0) > 0 then least(k.amount_eur, greatest(0, o.estimate_max - mn)) else k.amount_eur end;
  elsif k.discount_percent > 0 and coalesce(o.estimate_max, 0) > 0 then eur := least(round(o.estimate_max * k.discount_percent / 100, 2), greatest(0, o.estimate_max - mn)); end if;
  update public.client_coupons set is_used = true, used_order_id = p_order, used_at = now(), activated_at = coalesce(activated_at, now()), seen_at = coalesce(seen_at, now()) where id = k.id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set coupon_id = k.id, coupon_title = k.title, coupon_eur = eur, coupon_percent = case when k.amount_eur > 0 then 0 else k.discount_percent end where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'title', k.title, 'eur', eur, 'percent', k.discount_percent);
end $$;
revoke all on function public.apply_client_coupon(text, uuid) from public, anon;
grant execute on function public.apply_client_coupon(text, uuid) to authenticated;

-- ---------- 4. Änderungsanträge: auch Geburtsdatum (Schutz vor mehrfachen Geburtstagsgutscheinen) ----------
alter table public.profile_change_requests drop constraint if exists profile_change_requests_field_name_check;
do $$ begin
  alter table public.profile_change_requests add constraint profile_change_requests_field_name_check check (field_name in ('full_name', 'phone', 'birth_date'));
exception when duplicate_object then null; end $$;

create or replace function public.request_profile_change(p_field text, p_value text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; v text := trim(coalesce(p_value, '')); old text; rid uuid; d date;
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
  elsif p_field = 'birth_date' then
    begin d := v::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end;
    if d < date '1900-01-01' or d > (now() at time zone 'Europe/Berlin')::date then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end if;
    v := to_char(d, 'YYYY-MM-DD'); old := coalesce(to_char(c.birth_date, 'YYYY-MM-DD'), '');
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
    elsif r.field_name = 'birth_date' then update public.clients set birth_date = r.new_value::date where id = r.client_id;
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

-- ---------- 5. Kundensicht ----------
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
  update public.clients set
         email = case when p ? 'email' then em else email end,
         birth_date = coalesce(birth_date, bd),
         extra_contacts = case when p ? 'extra_contacts' then left(regexp_replace(trim(p->>'extra_contacts'), '[<>]', '', 'g'), 300) else extra_contacts end,
         street = case when p ? 'street' then left(trim(p->>'street'), 160) else street end,
         house_number = case when p ? 'house_number' then left(trim(p->>'house_number'), 20) else house_number end,
         postal_code = case when p ? 'postal_code' then left(trim(p->>'postal_code'), 10) else postal_code end,
         city = case when p ? 'city' then left(trim(p->>'city'), 80) else city end
   where id = c.id;                                                                    -- Trigger überträgt ins Profil
  if rem is not null then update public.profiles set reminder_defaults = rem where id = auth.uid(); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_client_save(jsonb) from public, anon;
grant execute on function public.my_client_save(jsonb) to authenticated;

-- Erstregistrierung: Name in lateinischer Schrift (wie im Ausweis) + DSGVO-Einwilligung, nur einmal
create or replace function public.my_client_onboard(p_name text, p_consent boolean) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; v text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p_consent, false) is not true then return jsonb_build_object('ok', false, 'reason', 'consent'); end if;
  if char_length(v) < 4 or char_length(v) > 120 or v !~ ' ' or v !~ '^[A-Za-zÀ-ÖØ-öø-ÿĀ-žẞ'' .-]+$' then return jsonb_build_object('ok', false, 'reason', 'latin'); end if;
  select * into c from public.clients where profile_id = auth.uid() for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.onboarded_at is not null then return jsonb_build_object('ok', false, 'reason', 'done'); end if;
  update public.clients set full_name = v, gdpr_consent = true, gdpr_consent_at = now(), gdpr_consent_source = 'app', onboarded_at = now() where id = c.id;
  return jsonb_build_object('ok', true, 'full_name', v);
end $$;
revoke all on function public.my_client_onboard(text, boolean) from public, anon;
grant execute on function public.my_client_onboard(text, boolean) to authenticated;

-- ---------- 6. CRM: Karte mit zusätzlichen Kontakten ----------
create or replace function public.crm_clients() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare today date := (now() at time zone 'Europe/Berlin')::date;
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
    'created_at', c.created_at) order by c.is_blocked, lower(c.full_name))
    from public.clients c left join public.profiles p on p.id = c.profile_id), '[]'::jsonb);
end $$;
revoke all on function public.crm_clients() from public, anon;
grant execute on function public.crm_clients() to authenticated;

create or replace function public.crm_client_extra(p_client uuid, p_text text) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  update public.clients set extra_contacts = left(regexp_replace(trim(coalesce(p_text, '')), '[<>]', '', 'g'), 300) where id = p_client;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.crm_client_extra(uuid, text) from public, anon;
grant execute on function public.crm_client_extra(uuid, text) to authenticated;

-- ---------- 7. AppSheet-Warteschlange (neue Anfragen, neue/geänderte Kunden) ----------
-- Prüfsumme über die Felder, die in AppSheet stehen: ändert sich eine davon, kommt der Kunde wieder in die Warteschlange.
create or replace function public.razom_client_sheet_hash(c public.clients) returns text
  language sql stable set search_path = public as $$
  select md5(concat_ws('|', c.full_name, coalesce(nullif(c.phone_norm, ''), c.phone), c.email, c.street, c.house_number, c.postal_code, c.city,
                       c.birth_date::text, c.tariff_key, c.gdpr_consent::text, c.gdpr_consent_at::date::text, c.referred_by::text, c.referred_by_name, c.extra_contacts));
$$;

create or replace function public.crm_appsheet_queue(p_archive boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then raise exception 'RAZOM: nur Admin' using errcode = '42501'; end if;
  return jsonb_build_object(
    'clients', coalesce((select jsonb_agg(x order by x->>'created_at' desc) from (
      select jsonb_build_object('id', c.id, 'full_name', c.full_name, 'phone', coalesce(nullif(c.phone_norm, ''), c.phone), 'email', c.email,
        'street', trim(concat_ws(' ', nullif(c.street, ''), nullif(c.house_number, ''))), 'plz_city', trim(concat_ws(' ', nullif(c.postal_code, ''), nullif(c.city, ''))),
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
        'client', (select jsonb_build_object('id', c.id, 'full_name', c.full_name, 'phone', coalesce(nullif(c.phone_norm, ''), c.phone)) from public.clients c where c.profile_id::text = o.client_id::text)) as x
      from public.orders o
      where case when p_archive then o.appsheet_at > now() - interval '60 days' else o.appsheet_at is null and o.created_at > now() - interval '120 days' end
        and coalesce(o.status, '') <> 'storniert'
      limit 300) s), '[]'::jsonb));
end $$;
revoke all on function public.crm_appsheet_queue(boolean) from public, anon;
grant execute on function public.crm_appsheet_queue(boolean) to authenticated;

create or replace function public.crm_appsheet_mark(p_kind text, p_ids text[], p_done boolean default true) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n integer := 0;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_kind = 'order' then
    update public.orders set appsheet_at = case when coalesce(p_done, true) then now() end where id::text = any(coalesce(p_ids, '{}'));
    get diagnostics n = row_count;
  elsif p_kind = 'client' then
    perform set_config('razom.sync', '1', true);
    update public.clients c set appsheet_hash = case when coalesce(p_done, true) then public.razom_client_sheet_hash(c) end,
           appsheet_at = case when coalesce(p_done, true) then now() end
     where c.id::text = any(coalesce(p_ids, '{}'));
    get diagnostics n = row_count;
    perform set_config('razom.sync', '', true);
  else return jsonb_build_object('ok', false, 'reason', 'kind'); end if;
  return jsonb_build_object('ok', true, 'n', n);
end $$;
revoke all on function public.crm_appsheet_mark(text, text[], boolean) from public, anon;
grant execute on function public.crm_appsheet_mark(text, text[], boolean) to authenticated;

-- ---------- 8. KI-Wissensbasis (häufige Fragen) ----------
create table if not exists public.ai_faq (
  id            uuid primary key default gen_random_uuid(),
  question_ru   text not null default '' check (char_length(question_ru) <= 300),
  question_ua   text not null default '' check (char_length(question_ua) <= 300),
  question_de   text not null default '' check (char_length(question_de) <= 300),
  answer_ru     text not null default '' check (char_length(answer_ru) <= 2000),
  answer_ua     text not null default '' check (char_length(answer_ua) <= 2000),
  answer_de     text not null default '' check (char_length(answer_de) <= 2000),
  keywords      text not null default '' check (char_length(keywords) <= 300),   -- Suchwörter, durch Komma getrennt
  is_quick_chip boolean not null default false,
  sort_order    integer not null default 0,
  active        boolean not null default true,
  updated_at    timestamptz not null default now()
);
alter table public.ai_faq enable row level security;
drop policy if exists ai_faq_read on public.ai_faq;
create policy ai_faq_read on public.ai_faq for select to anon, authenticated using (active or public.razom_is_admin());
drop policy if exists ai_faq_admin on public.ai_faq;
create policy ai_faq_admin on public.ai_faq for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
grant select on public.ai_faq to anon;
grant select, insert, update, delete on public.ai_faq to authenticated;
insert into public.ai_faq (question_ru, question_ua, question_de, answer_ru, answer_ua, answer_de, keywords, is_quick_chip, sort_order)
select 'Сколько стоит поход в Jobcenter на термин?', 'Скільки коштує похід у Jobcenter на термін?', 'Was kostet die Begleitung zum Jobcenter-Termin?',
  'Поход в Jobcenter на стандартный термин обычно стоит 20,00 € (минимальный заказ), так как термин длится до 30–40 минут. Если встреча длится дольше, расчёт идёт по тарифу 30,00 € / час, а первые 10 км дороги уже входят в стоимость.',
  'Похід у Jobcenter на стандартний термін зазвичай коштує 20,00 € (мінімальне замовлення), бо термін триває до 30–40 хвилин. Якщо зустріч триває довше, розрахунок іде за тарифом 30,00 € / год, а перші 10 км дороги вже входять у вартість.',
  'Die Begleitung zu einem Standardtermin im Jobcenter kostet in der Regel 20,00 € (Mindestbetrag), da der Termin meist 30–40 Minuten dauert. Dauert er länger, rechnen wir 30,00 € / Stunde ab; die ersten 10 km Fahrt sind bereits enthalten.',
  'jobcenter, джобцентр, джоб центр, джобцентер, jobcentr', true, 10
where not exists (select 1 from public.ai_faq where question_ru = 'Сколько стоит поход в Jobcenter на термин?');

-- ---------- 9. Privater Kalender (.ics) – nur serverseitig lesbar ----------
create table if not exists public.admin_secrets (
  key         text primary key check (key ~ '^[a-z0-9_]{2,40}$'),
  value       text not null default '' check (char_length(value) <= 2000),
  updated_at  timestamptz not null default now()
);
alter table public.admin_secrets enable row level security;
drop policy if exists admin_secrets_admin on public.admin_secrets;
create policy admin_secrets_admin on public.admin_secrets for all to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.admin_secrets from anon;
grant select, insert, update, delete on public.admin_secrets to authenticated;

-- ---------- 10. Preisliste: Terminvereinbarung 5 €, Sichtbarkeit im Kundenformular ----------
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'price_list' and column_name = 'client_visible') then
    alter table public.price_list add column client_visible boolean not null default true;
    -- nur beim ersten Lauf: Seniorentarif (vergibt RAZOM selbst) und Sonder-Briefe nicht im Kundenformular
    update public.price_list set client_visible = false where key in ('senioren', 'brief_komplex', 'brief_premium', 'lebenslauf');
  end if;
end $$;
update public.price_list set price = 5.00, updated_at = now() where key = 'termin' and price = 10.00;

-- Prüfen (SQL Editor):
--   select * from public.admin_bootstrap;  select * from public.admin_telegram;
--   select key, price, client_visible from public.price_list order by sort;
--   select public.crm_appsheet_queue(false);   -- als Admin
