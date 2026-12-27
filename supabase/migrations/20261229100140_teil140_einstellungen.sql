-- =====================================================================================
-- RAZOM · Teil 140: Einstellungen – Karte, Urlaub, Zahlungsdaten, Aussehen, eigene Daten
--
--   1. profiles: translator_type (sworn | standard | volunteer), is_visible_in_catalog, theme, locale (de | ua | ru),
--      notifications_prefs. „sworn“ gilt nur mit bestätigtem Nachweis (Teil 52), auswählen allein reicht nicht.
--      Schon vorhanden und weiterbenutzt, damit es keine zwei Wahrheiten gibt:
--        Foto = avatar_base64 (Teil 2) · Beschreibung = bio_de/bio_ua/bio_ru · Urlaub = availability 'away',
--        away_until, availability_note (Teil 47).
--   2. translator_billing_profiles: Absender und Bankverbindung für RE, QU, REQ, ST, MA. Nur Inhaber und Admin.
--      Steuernummer und § 19 bleiben mit profiles.tax_number / is_kleinunternehmer im Gleichschritt.
--   3. razom_on_vacation(): im Urlaub gibt es keine Zustellung neuer Aufträge (Abschnitt 7, razom_wave_ok aus Teil 138).
--   4. razom_settings_export(): Datenkopie aus Teil 82 plus Angaben als Dolmetscher.
--   5. razom_account_check() / razom_account_delete(): Löschen erst, wenn nichts mehr offen ist. Rechnungen bleiben.
--
-- Nach Teil 138 ausführen. Wird Teil 138 später noch einmal ausgeführt, danach auch diese Datei wiederholen.
-- Kann mehrmals ausgeführt werden (von Hand im SQL Editor und später beim Merge). Die Kunden-App und der Bot aus main
-- laufen unverändert weiter: vorhandene Spalten und Funktionen behalten Namen und Verhalten.
-- =====================================================================================

-- ---------- 1. Profil ----------
alter table public.profiles add column if not exists translator_type text not null default 'standard';
alter table public.profiles add column if not exists is_visible_in_catalog boolean not null default true;
alter table public.profiles add column if not exists theme text;
alter table public.profiles add column if not exists locale text;
alter table public.profiles add column if not exists notifications_prefs jsonb not null default '{}'::jsonb;
alter table public.profiles add column if not exists is_kleinunternehmer boolean default false;   -- in der Produktion vorhanden

update public.profiles set locale = case when locale = 'uk' then 'ua' end where locale is not null and locale not in ('de', 'ua', 'ru');

alter table public.profiles drop constraint if exists profiles_teil140_chk;
alter table public.profiles add constraint profiles_teil140_chk check (
  translator_type in ('sworn', 'standard', 'volunteer')
  and (locale is null or locale in ('de', 'ua', 'ru'))
  and jsonb_typeof(notifications_prefs) = 'object' and length(notifications_prefs::text) <= 2000);
-- theme gab es in der Produktion schon ohne Prüfung: Altwerte nicht anfassen, nur neue prüfen
alter table public.profiles drop constraint if exists profiles_teil140_theme_chk;
alter table public.profiles add constraint profiles_teil140_theme_chk check (theme is null or theme in ('', 'dark', 'light', 'system')) not valid;

create or replace function public.profiles_zz140_type() returns trigger
  language plpgsql set search_path = public as $$
declare proved boolean := coalesce(new.is_sworn, false) and new.sworn_status = 'approved';
begin
  if new.role is distinct from 'translator' then new.translator_type := 'standard'; return new; end if;
  -- Nachweis gerade bestätigt: Typ folgt von selbst
  if proved and new.translator_type = 'standard' and tg_op = 'UPDATE' and old.sworn_status is distinct from 'approved' then new.translator_type := 'sworn'; end if;
  -- ohne bestätigten Nachweis kein „beeidigt“
  if new.translator_type = 'sworn' and not proved then new.translator_type := 'standard'; end if;
  return new;
end $$;
revoke all on function public.profiles_zz140_type() from public, anon, authenticated;
drop trigger if exists profiles_zz140_type on public.profiles;
create trigger profiles_zz140_type before insert or update on public.profiles for each row execute function public.profiles_zz140_type();

-- ---------- 2. Zahlungsdaten ----------
do $$ begin
  if to_regclass('public.translator_billing_profiles') is null then
    create table public.translator_billing_profiles (
      user_id                  uuid primary key references public.profiles (id) on delete cascade,
      business_name            text not null default '' check (char_length(business_name) <= 160),
      address                  text not null default '' check (char_length(address) <= 400),
      phone                    text not null default '' check (char_length(phone) <= 40),
      email                    text not null default '' check (char_length(email) <= 254),
      iban                     text not null default '' check (iban ~ '^([A-Z]{2}[0-9]{2}[A-Z0-9]{11,30})?$'),
      bic                      text not null default '' check (bic ~ '^([A-Z0-9]{8}([A-Z0-9]{3})?)?$'),
      bank_name                text not null default '' check (char_length(bank_name) <= 120),
      paypal_email             text not null default '' check (char_length(paypal_email) <= 254),
      is_small_business_19_ustg boolean not null default true,
      tax_number               text not null default '' check (char_length(tax_number) <= 30),
      vat_id                   text not null default '' check (vat_id ~ '^([A-Z]{2}[A-Z0-9]{2,13})?$'),
      invoice_prefix           text not null default 'RE-' check (invoice_prefix ~ '^[A-Za-z0-9-]{0,8}$'),
      payment_due_days         integer not null default 14 check (payment_due_days between 0 and 90),
      created_at               timestamptz not null default now(),
      updated_at               timestamptz not null default now()
    );
    -- Einmalig beim Anlegen: bekannte Angaben aus dem Profil übernehmen
    insert into public.translator_billing_profiles (user_id, business_name, address, phone, email, is_small_business_19_ustg, tax_number, vat_id)
    select p.id, left(coalesce(nullif(btrim(p.company_name), ''), p.full_name, ''), 160),
           left(btrim(regexp_replace(coalesce(p.address, ''), '\s*\n\s*', ', ', 'g')), 400), left(coalesce(p.phone, ''), 40), left(coalesce(p.email, ''), 254),
           p.role <> 'translator' or coalesce(p.is_kleinunternehmer, false),   -- beim Betreiber wurde das Feld im Profil nie gesetzt: § 19 bleibt an
           case when upper(replace(p.tax_number, ' ', '')) ~ '^DE[0-9]{9}$' then '' else left(btrim(p.tax_number), 30) end,
           case when upper(replace(p.tax_number, ' ', '')) ~ '^DE[0-9]{9}$' then upper(replace(p.tax_number, ' ', '')) else '' end
      from public.profiles p
     where p.role in ('translator', 'admin') and coalesce(btrim(p.tax_number), '') <> '' and p.erased_at is null;
  end if;
end $$;

alter table public.translator_billing_profiles enable row level security;
revoke all on public.translator_billing_profiles from anon, authenticated;
grant select, insert, update on public.translator_billing_profiles to authenticated;
grant all on public.translator_billing_profiles to service_role;
drop policy if exists tbp_own_select on public.translator_billing_profiles;
drop policy if exists tbp_own_insert on public.translator_billing_profiles;
drop policy if exists tbp_own_update on public.translator_billing_profiles;
create policy tbp_own_select on public.translator_billing_profiles for select to authenticated using (auth.uid() = user_id or public.razom_is_admin());
create policy tbp_own_insert on public.translator_billing_profiles for insert to authenticated
  with check (public.razom_is_admin() or (auth.uid() = user_id and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'translator')));
create policy tbp_own_update on public.translator_billing_profiles for update to authenticated
  using (auth.uid() = user_id or public.razom_is_admin()) with check (auth.uid() = user_id or public.razom_is_admin());

create or replace function public.razom_t140_billing_clean() returns trigger
  language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' then new.user_id := old.user_id; new.created_at := old.created_at; end if;
  new.iban := upper(regexp_replace(coalesce(new.iban, ''), '\s+', '', 'g'));
  new.bic := upper(regexp_replace(coalesce(new.bic, ''), '\s+', '', 'g'));
  new.vat_id := upper(regexp_replace(coalesce(new.vat_id, ''), '\s+', '', 'g'));
  new.tax_number := btrim(coalesce(new.tax_number, ''));
  new.updated_at := now();
  return new;
end $$;
revoke all on function public.razom_t140_billing_clean() from public, anon, authenticated;
drop trigger if exists tbp_a_clean on public.translator_billing_profiles;
create trigger tbp_a_clean before insert or update on public.translator_billing_profiles for each row execute function public.razom_t140_billing_clean();

-- Zahlungsdaten → Profil (Rechnungen aus Teil 44 und die Prüfung der Steuernummer lesen dort).
-- Leeren löscht die Steuernummer im Profil nicht: sonst verlöre man aus Versehen den Zugang zu Aufträgen.
create or replace function public.razom_t140_billing_out() returns trigger
  language plpgsql security definer set search_path = public as $$
declare tax text := coalesce(nullif(new.vat_id, ''), new.tax_number);
begin
  if coalesce(current_setting('razom.t140', true), '') = '1' then return null; end if;
  perform set_config('razom.t140', '1', true);
  update public.profiles p set is_kleinunternehmer = new.is_small_business_19_ustg,
         tax_number = case when tax <> '' then tax else p.tax_number end,
         has_tax_number = case when tax <> '' then true else p.has_tax_number end
   where p.id = new.user_id and p.erased_at is null
     and (p.is_kleinunternehmer is distinct from new.is_small_business_19_ustg or (tax <> '' and (p.tax_number is distinct from tax or not coalesce(p.has_tax_number, false))));
  perform set_config('razom.t140', '', true);
  return null;
end $$;
revoke all on function public.razom_t140_billing_out() from public, anon, authenticated;
drop trigger if exists tbp_b_out on public.translator_billing_profiles;
create trigger tbp_b_out after insert or update on public.translator_billing_profiles for each row execute function public.razom_t140_billing_out();

-- Profil → Zahlungsdaten (ältere Formulare ändern Steuernummer und § 19 im Profil); beim Löschen des Kontos alles leeren
create or replace function public.razom_t140_profile_out() returns trigger
  language plpgsql security definer set search_path = public as $$
declare tax text := btrim(coalesce(new.tax_number, '')); vat boolean := upper(replace(coalesce(new.tax_number, ''), ' ', '')) ~ '^DE[0-9]{9}$';
begin
  if new.erased_at is not null then
    if old.erased_at is null then
      delete from public.translator_billing_profiles where user_id = new.id;
      if to_regclass('public.translator_documents') is not null then delete from public.translator_documents where translator_id = new.id; end if;
      perform public.razom_wipe_cols('profiles', 'id', new.id::text, array['sworn_doc_base64', 'diploma_doc_base64', 'sworn_court', 'sworn_reg_number',
        'bdue_number', 'availability_note', 'promo_tagline', 'service_cities', 'company_ust_id', 'billing_email', 'cost_center', 'locale']);
      update public.profiles set is_visible_in_catalog = false, is_verified = false, is_sworn = false, notifications_prefs = '{}'::jsonb where id = new.id;
    end if;
    return null;
  end if;
  if coalesce(current_setting('razom.t140', true), '') = '1' then return null; end if;
  if new.tax_number is distinct from old.tax_number or new.is_kleinunternehmer is distinct from old.is_kleinunternehmer then
    perform set_config('razom.t140', '1', true);
    update public.translator_billing_profiles b set
           is_small_business_19_ustg = case when new.role = 'translator' and new.is_kleinunternehmer is distinct from old.is_kleinunternehmer then coalesce(new.is_kleinunternehmer, false) else b.is_small_business_19_ustg end,
           vat_id = case when vat then upper(replace(tax, ' ', '')) when tax <> '' and new.tax_number is distinct from old.tax_number then '' else b.vat_id end,
           tax_number = case when tax <> '' and not vat then left(tax, 30) else b.tax_number end
     where b.user_id = new.id;
    perform set_config('razom.t140', '', true);
  end if;
  return null;
end $$;
revoke all on function public.razom_t140_profile_out() from public, anon, authenticated;
drop trigger if exists profiles_zz140_billing on public.profiles;
create trigger profiles_zz140_billing after update of tax_number, is_kleinunternehmer, erased_at on public.profiles
  for each row execute function public.razom_t140_profile_out();

-- Änderungen an Bankdaten stehen im Sicherheitsprotokoll (nur Feldnamen, keine Werte)
drop trigger if exists sec140_billing on public.translator_billing_profiles;
create trigger sec140_billing after update on public.translator_billing_profiles for each row
  execute function public.razom_sec_audit_trg('payout_data_change', 'high', 'iban,bic,paypal_email,tax_number,vat_id', '');

-- ---------- 3. Urlaub ----------
create or replace function public.razom_on_vacation(p_profile uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = p_profile and p.availability = 'away'
                   and (p.away_until is null or p.away_until >= (now() at time zone 'Europe/Berlin')::date));
$$;
revoke all on function public.razom_on_vacation(uuid) from public, anon;
grant execute on function public.razom_on_vacation(uuid) to authenticated, service_role;

-- ---------- 4. Datenkopie ----------
-- Aufträge, die jemand als Dolmetscher ausgeführt hat, ohne Kontaktdaten der Kunden (Art. 15 Abs. 4 DSGVO)
create or replace function public.razom_settings_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; s text := auth.uid()::text; tr jsonb;
begin
  r := public.razom_my_data_export();
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  select coalesce(jsonb_agg((select jsonb_object_agg(e.key, e.value) from jsonb_each(o.v) e
           where e.key in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'agreed_price', 'payment_status',
                           'duration_minutes', 'actual_duration_minutes', 'billed_minutes', 'delivery_mode', 'billing_snapshot'))), '[]'::jsonb) into tr
    from jsonb_array_elements(public.razom_rows('orders', 'translator_id::text = $1', s)) as o(v);
  return jsonb_set(r, '{data}', (r -> 'data') || jsonb_build_object(
    'orders_as_translator', tr,
    'billing_profile', (select to_jsonb(b) from public.translator_billing_profiles b where b.user_id = auth.uid()),
    'offers', public.razom_rows('offers', 'translator_id::text = $1', s),
    'translator_documents', public.razom_rows('translator_documents', 'translator_id::text = $1', s, array['reviewed_by']),
    'invoices_issued', public.razom_rows('invoices', 'issuer_id::text = $1', s, array['render', 'app_meta', 'prev_sha256', 'chain_sha256', 'content_sha256'])));
end $$;
revoke all on function public.razom_settings_export() from public, anon;
grant execute on function public.razom_settings_export() to authenticated;

-- ---------- 5. Konto löschen ----------
-- Noch nicht abgeschlossen: angenommene Aufträge (als Kunde nur künftige), reserviertes Geld, offene Rechnungen (Teil 139)
create or replace function public.razom_account_check() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); n integer := 0; d integer := 0; o record; today text := to_char((now() at time zone 'Europe/Berlin')::date, 'YYYY-MM-DD');
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  for o in select to_jsonb(x) j from public.orders x where x.client_id::text = me::text or x.translator_id::text = me::text loop
    if o.j ->> 'payment_status' = 'escrow_held'
       or (o.j ->> 'status' = 'angenommen' and (o.j ->> 'translator_id' = me::text or coalesce(nullif(left(o.j ->> 'order_date', 10), ''), today) >= today)) then n := n + 1; end if;
  end loop;
  if to_regprocedure('public.razom_open_documents(uuid)') is not null then
    execute 'select coalesce(public.razom_open_documents($1), 0)' into d using me;
  end if;
  return jsonb_build_object('ok', true, 'active_orders', n, 'open_documents', d, 'can_delete', n = 0 and d = 0
    and not exists (select 1 from public.profiles p where p.id = me and p.role = 'admin'));
end $$;
revoke all on function public.razom_account_check() from public, anon;
grant execute on function public.razom_account_check() to authenticated;

create or replace function public.razom_account_delete(p_confirm text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c jsonb := public.razom_account_check();
begin
  if not coalesce((c ->> 'ok')::boolean, false) then return c; end if;
  if (c ->> 'active_orders')::int > 0 or (c ->> 'open_documents')::int > 0 then return c || jsonb_build_object('ok', false, 'reason', 'active'); end if;
  return public.razom_my_account_erase(p_confirm);   -- Teil 82: Bestätigung, Rate Limit, Anonymisierung; Rechnungen bleiben
end $$;
revoke all on function public.razom_account_delete(text) from public, anon;
grant execute on function public.razom_account_delete(text) to authenticated;

-- ---------- 6. Katalog ----------
-- Verborgene Karten fehlen in der Liste; der persönliche Link (p_id) und laufende Aufträge funktionieren weiter.
create or replace function public.razom_public_translators(p_id uuid default null) returns setof jsonb
  language sql stable security definer set search_path = public as $$
  select (select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) from jsonb_each(to_jsonb(p)) as e(k, v)
           where e.k in ('id', 'role', 'full_name', 'is_sworn', 'sworn_court', 'is_verified', 'has_tax_number', 'verified_diploma',
                         'avatar_base64', 'languages', 'services', 'city', 'subscription_plan', 'postal_code', 'bundesland',
                         'free_travel_km', 'max_travel_km', 'online_only', 'specializations', 'service_cities', 'custom_tariffs',
                         'is_kleinunternehmer', 'bdue_member', 'bdue_verified', 'hourly_rate', 'km_rate', 'page_rate', 'billing_takt',
                         'availability', 'away_until', 'availability_note', 'sworn_kind', 'sworn_status', 'verified_docs',
                         'bio_de', 'bio_ua', 'bio_ru', 'promo_tagline', 'is_online_radar', 'radar_since', 'suspended',
                         'accepts_urgent', 'remote_available', 'remote_price', 'id_checked', 'b2_checked', 'translator_type'))
         || jsonb_build_object('avg_rating', s.avg_rating, 'reviews_count', coalesce(s.reviews_count, 0), 'completed_orders_count', coalesce(s.completed_orders_count, 0))
    from public.profiles p
    left join public.razom_translator_stats(case when p_id is null then null else array[p_id] end) s on s.translator_id = p.id
   where p.role = 'translator' and coalesce(p.is_verified, false)
     and not coalesce((to_jsonb(p) ->> 'suspended')::boolean, false)
     and (p.id = p_id or (p_id is null and p.is_visible_in_catalog))
   order by p.created_at nulls last
   limit 500;
$$;
revoke all on function public.razom_public_translators(uuid) from public;
grant execute on function public.razom_public_translators(uuid) to anon, authenticated, service_role;

-- ---------- 7. Urlaub: keine neuen Aufträge (baut auf den Wellen aus Teil 138 auf) ----------
-- Wer im Urlaub ist, sieht neue Anfragen nicht, kann sie nicht annehmen und bekommt keine Nachricht der ersten Welle.
-- Direkt an ihn gerichtete Anfragen und bereits angenommene Aufträge bleiben.
create or replace function public.razom_wave_fit(p_order jsonb, p_profile jsonb) returns boolean
  language sql stable set search_path = public as $$
  select coalesce(p_profile ->> 'role', '') = 'translator' and coalesce((p_profile ->> 'is_verified')::boolean, false)
     and not coalesce((p_profile ->> 'suspended')::boolean, false)
     and not (coalesce(p_profile ->> 'availability', '') = 'away' and coalesce(nullif(p_profile ->> 'away_until', '')::date, 'infinity') >= (now() at time zone 'Europe/Berlin')::date)
     and coalesce(p_profile ->> 'id', '') <> coalesce(p_order ->> 'client_id', '')
     and (not coalesce((p_order ->> 'requires_sworn')::boolean, false) or coalesce((p_profile ->> 'is_sworn')::boolean, false))
     and (coalesce(p_profile ->> 'languages', '') in ('', '[]') or position(lower(coalesce(p_order ->> 'language', '')) in lower(p_profile ->> 'languages')) > 0)
     and (coalesce(p_order ->> 'service_type', 'oral_onsite') <> 'oral_onsite'
          or (not coalesce((p_profile ->> 'online_only')::boolean, false) and exists (
                select 1 from unnest(string_to_array(regexp_replace(lower(coalesce(p_profile ->> 'city', '') || ',' || coalesce(p_profile ->> 'service_cities', '')), '["\[\]]', '', 'g'), ',')) c
                 where length(btrim(c)) > 2 and position(btrim(c) in lower(coalesce(p_order ->> 'event_address', ''))) > 0)));
$$;
revoke all on function public.razom_wave_fit(jsonb, jsonb) from public, anon, authenticated;

create or replace function public.razom_wave_ok(p_order text, p_translator uuid) returns boolean
  language plpgsql stable security definer set search_path = public as $$
begin
  if exists (select 1 from public.orders o where o.id::text = p_order and to_jsonb(o) ->> 'preferred_translator_id' = p_translator::text) then return true; end if;
  if public.razom_on_vacation(p_translator) then return false; end if;
  if not exists (select 1 from public.platform_settings where priority_waves) then return true; end if;
  if exists (select 1 from public.translator_priority where translator_id = p_translator and priority_score >= 70) then return true; end if;
  return public.razom_wave_until(p_order) is null;
end $$;
revoke all on function public.razom_wave_ok(text, uuid) from public, anon;
grant execute on function public.razom_wave_ok(text, uuid) to authenticated, service_role;
