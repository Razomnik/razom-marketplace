-- =====================================================================================
-- RAZOM · Teil 125: Admin steuert die Kundenkarte vollständig
--   1) crm_client_set: einzelne Felder ändern. Bisher schrieb das Formular immer die ganze Karte zurück und überschrieb dabei
--      still, was der Kunde (oder ein Zähler) inzwischen geändert hatte.
--   2) client_change_log: was wurde wann geändert. Alte und neue Werte nur bei Änderungen durch den Admin; ändert der Kunde selbst,
--      stehen dort nur Feld und Zeit. 12 Monate, wird mit dem Konto gelöscht.
--   3) crm_client_block: sperren/freigeben mit interner Begründung (nutzt razom_spam_block aus Teil 111).
--   4) Ausgegebene Belege sind unveränderlich; Korrektur = neuer Beleg mit Bezug (corrects_id), der alte bleibt stehen.
--   5) clients.grp: eigene Gruppe „Dolmetscher“ in der Kartei. Rechte und Ansicht der Person in der App ändern sich dadurch nicht.
--   6) Gesperrte Dolmetscher konnten profiles.suspended selbst zurücksetzen → Trigger.
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================

alter table public.clients add column if not exists grp text not null default 'client';
alter table public.clients add column if not exists blocked_at timestamptz;
alter table public.clients add column if not exists block_reason text not null default '';
do $$ begin
  alter table public.clients add constraint clients_t125_chk check (grp in ('client', 'translator') and char_length(block_reason) <= 300);
exception when duplicate_object then null; end $$;

-- ---------- 1. Änderungsprotokoll ----------
create table if not exists public.client_change_log (
  id         bigint generated always as identity primary key,
  client_id  uuid not null references public.clients (id) on delete cascade,
  field      text not null check (char_length(field) <= 40),
  old_value  text not null default '',
  new_value  text not null default '',
  source     text not null check (source in ('admin', 'client', 'system')),
  created_at timestamptz not null default now()
);
create index if not exists client_change_log_client on public.client_change_log (client_id, created_at desc);
create index if not exists client_change_log_created on public.client_change_log (created_at);
alter table public.client_change_log enable row level security;
drop policy if exists client_change_log_admin on public.client_change_log;
create policy client_change_log_admin on public.client_change_log for select to authenticated using (public.razom_is_admin());
revoke all on public.client_change_log from anon, authenticated;
grant select on public.client_change_log to authenticated;
grant all on public.client_change_log to service_role;

create or replace function public.clients_zz125_log() returns trigger
  language plpgsql security definer set search_path = public as $$
declare r record; adm boolean := auth.uid() is not null and public.razom_is_admin();
        src text := case when adm then 'admin' when auth.uid() is not null and auth.uid() = new.profile_id then 'client' else 'system' end;
begin
  if new.erased_at is not null then delete from public.client_change_log where client_id = new.id; return null; end if;
  if old.created_at = now() then return null; end if;   -- gerade erst angelegt (gleiche Transaktion)
  for r in select v.f, coalesce(v.o, '') as o, coalesce(v.n, '') as n from (values
      ('full_name', old.full_name, new.full_name), ('phone', old.phone, new.phone), ('email', old.email, new.email),
      ('telegram', old.telegram_username, new.telegram_username), ('birth_date', old.birth_date::text, new.birth_date::text),
      ('address', public.razom_addr(old.street, old.house_number, old.postal_code, old.city), public.razom_addr(new.street, new.house_number, new.postal_code, new.city)),
      ('billing', case when old.needs_invoice then '1 ' || public.razom_addr(old.billing_street, old.billing_house_number, old.billing_zip, old.billing_city) end,
                  case when new.needs_invoice then '1 ' || public.razom_addr(new.billing_street, new.billing_house_number, new.billing_zip, new.billing_city) end),
      ('salutation', old.extras ->> 'salutation', new.extras ->> 'salutation'), ('phone2', old.extras ->> 'phone2', new.extras ->> 'phone2'),
      ('via', old.extras ->> 'via', new.extras ->> 'via'), ('time', old.extras ->> 'time', new.extras ->> 'time'),
      ('langs', old.extras ->> 'langs', new.extras ->> 'langs'), ('note', old.extra_contacts, new.extra_contacts),
      ('tariff', old.tariff_key, new.tariff_key), ('group', old.grp, new.grp), ('gdpr', old.gdpr_consent::text, new.gdpr_consent::text),
      ('blocked', old.is_blocked::text, new.is_blocked::text), ('admin_note', old.admin_note, new.admin_note),
      -- Zähler laufen von selbst weiter: nur die Korrektur von Hand; Name des Empfehlenden (dritte Person) nie als Wert
      ('orders_count', case when coalesce(current_setting('razom.crm_set', true), '') = '1' then old.orders_count::text end,
                       case when coalesce(current_setting('razom.crm_set', true), '') = '1' then new.orders_count::text end),
      ('referrals_count', old.referrals_count::text, new.referrals_count::text),
      ('referred_by', coalesce(old.referred_by::text, old.referred_by_name), coalesce(new.referred_by::text, new.referred_by_name))
    ) as v(f, o, n) where coalesce(v.o, '') is distinct from coalesce(v.n, '')
  loop
    -- Kunde leert ein Feld → auch frühere Werte dazu verschwinden (Art. 17 DSGVO)
    if src = 'client' and r.n = '' then update public.client_change_log set old_value = '', new_value = '' where client_id = new.id and field = r.f; end if;
    insert into public.client_change_log (client_id, field, old_value, new_value, source)
    values (new.id, r.f, case when adm and r.f <> 'referred_by' then left(r.o, 4000) else '' end, case when adm and r.f <> 'referred_by' then left(r.n, 4000) else '' end, src);
  end loop;
  return null;
end $$;
revoke all on function public.clients_zz125_log() from public, anon, authenticated;
drop trigger if exists clients_zz125_log on public.clients;
create trigger clients_zz125_log after update on public.clients for each row execute function public.clients_zz125_log();

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-change-log-cleanup', '45 3 * * *', $job$ delete from public.client_change_log where created_at < now() - interval '12 months'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 125: Zeitplan nicht angelegt (%).', sqlerrm; end $$;

-- ---------- 2. Einzelne Felder ändern ----------
-- Nur mitgeschickte Schlüssel. Geburtstagsgutschein: birthday_coupon_at bleibt unberührt, deshalb gilt der Abstand von 335 Tagen
-- (Teil 117) auch nach einer Datumsänderung durch den Admin.
create or replace function public.crm_client_set(p_client uuid, p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; ph text; em text; bd date; ref uuid; heute date := (now() at time zone 'Europe/Berlin')::date; shared jsonb := '[]'::jsonb; k text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if jsonb_typeof(p) is distinct from 'object' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  for k in select jsonb_object_keys(p) loop
    if k not in ('full_name', 'phone', 'email', 'telegram_username', 'extra_contacts', 'birth_date', 'street', 'house_number', 'postal_code', 'city', 'grp',
                 'referred_by', 'referred_by_name', 'referrals_count', 'orders_count', 'admin_note', 'extras') then
      return jsonb_build_object('ok', false, 'reason', 'field');
    end if;
  end loop;
  select * into c from public.clients where id = p_client for update;
  if not found or c.erased_at is not null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if p ? 'full_name' and char_length(btrim(coalesce(p ->> 'full_name', ''))) < 2 then return jsonb_build_object('ok', false, 'reason', 'name'); end if;
  if p ? 'phone' then
    ph := public.razom_phone_norm(coalesce(p ->> 'phone', ''));
    if btrim(coalesce(p ->> 'phone', '')) <> '' and ph = '' then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;
    if ph = '' and c.profile_id is not null then return jsonb_build_object('ok', false, 'reason', 'phone_needed'); end if;
    if ph <> '' then select coalesce(jsonb_agg(x.full_name), '[]'::jsonb) into shared from public.clients x where x.phone_norm = ph and x.id <> c.id; end if;
  end if;
  em := lower(btrim(coalesce(p ->> 'email', '')));
  if em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then return jsonb_build_object('ok', false, 'reason', 'email'); end if;
  if coalesce(p ->> 'birth_date', '') <> '' then
    begin bd := (p ->> 'birth_date')::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end;
    if bd < date '1900-01-01' or bd > heute then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end if;
  end if;
  if p ? 'grp' and coalesce(p ->> 'grp', '') not in ('client', 'translator') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if coalesce(p ->> 'referrals_count', '0') !~ '^\d{1,4}$' or coalesce(p ->> 'orders_count', '0') !~ '^\d{1,5}$' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if coalesce(p ->> 'referred_by', '') <> '' then
    select x.id into ref from public.clients x where x.id::text = p ->> 'referred_by' and x.id <> c.id;
    if ref is null then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  end if;
  if coalesce(btrim(p -> 'extras' ->> 'phone2'), '') <> '' and public.razom_phone_norm(p -> 'extras' ->> 'phone2') = '' then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;

  perform set_config('razom.crm_set', '1', true);
  update public.clients set
    full_name = case when p ? 'full_name' then left(regexp_replace(btrim(p ->> 'full_name'), '\s+', ' ', 'g'), 160) else full_name end,
    phone = case when p ? 'phone' then ph else phone end,
    email = case when p ? 'email' then left(em, 160) else email end,
    telegram_username = case when p ? 'telegram_username' then left(coalesce(p ->> 'telegram_username', ''), 80) else telegram_username end,
    extra_contacts = case when p ? 'extra_contacts' then left(regexp_replace(btrim(coalesce(p ->> 'extra_contacts', '')), '[<>]', '', 'g'), 300) else extra_contacts end,
    birth_date = case when p ? 'birth_date' then bd else birth_date end,
    street = case when p ? 'street' then left(btrim(coalesce(p ->> 'street', '')), 160) else street end,
    house_number = case when p ? 'house_number' then left(btrim(coalesce(p ->> 'house_number', '')), 20) else house_number end,
    postal_code = case when p ? 'postal_code' then left(btrim(coalesce(p ->> 'postal_code', '')), 10) else postal_code end,
    city = case when p ? 'city' then left(btrim(coalesce(p ->> 'city', '')), 80) else city end,
    grp = case when p ? 'grp' then p ->> 'grp' else grp end,
    referred_by = case when p ? 'referred_by' then ref else referred_by end,
    referred_by_name = case when ref is not null then '' when p ? 'referred_by_name' then left(btrim(coalesce(p ->> 'referred_by_name', '')), 160) else referred_by_name end,
    referrals_count = coalesce((p ->> 'referrals_count')::int, referrals_count),
    orders_count = coalesce((p ->> 'orders_count')::int, orders_count),
    admin_note = case when p ? 'admin_note' then left(btrim(coalesce(p ->> 'admin_note', '')), 4000) else admin_note end,
    extras = case when jsonb_typeof(p -> 'extras') = 'object' then extras || (p -> 'extras') else extras end      -- Trigger clients_t116_extras bereinigt
  where id = c.id;
  perform set_config('razom.crm_set', '', true);

  -- razom_client_push lässt Empfehlenden und Adresszeile im Profil stehen, wenn sie geleert werden; der Abgleich holte sie sonst zurück
  if c.profile_id is not null and ((p ? 'referred_by' and ref is null) or (p ?| array['street', 'house_number', 'postal_code', 'city'])) then
    perform set_config('razom.trusted', '1', true); perform set_config('razom.sync', '1', true);
    if p ? 'referred_by' and ref is null then update public.profiles set referred_by = null where id = c.profile_id; end if;
    update public.profiles q set address = null from public.clients x
     where q.id = c.profile_id and x.id = c.id and public.razom_addr(x.street, x.house_number, x.postal_code, x.city) = '';
    perform set_config('razom.trusted', '', true); perform set_config('razom.sync', '', true);
  end if;
  -- Offener Antrag des Kunden mit genau diesem Wert ist damit erledigt
  update public.profile_change_requests r set status = 'approved', decided_at = now(), decided_by = auth.uid(), decided_via = 'app'
    from public.clients x where x.id = c.id and r.client_id = c.id and r.status = 'pending' and p ? r.field_name
     and r.new_value = case r.field_name when 'full_name' then x.full_name when 'phone' then x.phone_norm when 'birth_date' then to_char(x.birth_date, 'YYYY-MM-DD') end;
  select * into c from public.clients where id = c.id;
  return jsonb_build_object('ok', true, 'id', c.id, 'shared', shared, 'blocked', c.is_blocked,
    'coupon_from', case when p ? 'birth_date' and bd is not null and c.birthday_coupon_at > heute - 335 then c.birthday_coupon_at + 335 end);
end $$;
revoke all on function public.crm_client_set(uuid, jsonb) from public, anon;
grant execute on function public.crm_client_set(uuid, jsonb) to authenticated;

-- ---------- 3. Sperren und freigeben ----------
create or replace function public.clients_zz125_block() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null or not new.is_blocked then new.blocked_at := null; new.block_reason := '';
  elsif tg_op = 'INSERT' or not old.is_blocked then new.blocked_at := now(); end if;
  return new;
end $$;
revoke all on function public.clients_zz125_block() from public, anon, authenticated;
drop trigger if exists clients_zz125_block on public.clients;   -- „zz“: nach clients_teil111_block, der die Sperre selbst setzen kann
create trigger clients_zz125_block before insert or update on public.clients for each row execute function public.clients_zz125_block();

create or replace function public.crm_client_block(p_client uuid, p_on boolean, p_reason text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; r jsonb; n integer := 0;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_on is null then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select * into c from public.clients where id = p_client for update;
  if not found or c.erased_at is not null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if c.profile_id is not null then
    r := public.razom_spam_block(null, c.profile_id, null, p_on);
    if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
    n := coalesce((r ->> 'cancelled')::int, 0);
  else
    -- ohne App-Konto: genau diese Karte (eine Nummer kann mehreren Karten gehören)
    update public.clients set is_blocked = p_on where id = c.id;
    if p_on and c.phone_norm <> '' then
      perform set_config('razom.trusted', '1', true);
      update public.orders o set status = 'storniert', cancelled_at = now()
       where o.status = 'offen' and o.client_id is null and o.web_request and o.contact_phone = c.phone_norm;
      get diagnostics n = row_count;
      perform set_config('razom.trusted', '', true);
    end if;
  end if;
  if p_on then update public.clients set block_reason = left(regexp_replace(btrim(coalesce(p_reason, '')), '[<>]', '', 'g'), 300) where id = c.id; end if;
  return jsonb_build_object('ok', true, 'blocked', p_on, 'cancelled', n);
end $$;
revoke all on function public.crm_client_block(uuid, boolean, text) from public, anon;
grant execute on function public.crm_client_block(uuid, boolean, text) to authenticated;

-- Dolmetscher: Sperre setzt und löst nur der Admin
alter table public.profiles add column if not exists suspended boolean default false;
create or replace function public.profiles_zz125_suspend() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  new.suspended := case when tg_op = 'INSERT' then false else old.suspended end;
  return new;
end $$;
revoke all on function public.profiles_zz125_suspend() from public, anon, authenticated;
drop trigger if exists profiles_zz125_suspend on public.profiles;
create trigger profiles_zz125_suspend before insert or update on public.profiles for each row execute function public.profiles_zz125_suspend();

-- ---------- 4. Belege: ausgegeben = unveränderlich, Korrektur als neuer Beleg ----------
alter table public.client_doc_requests add column if not exists corrects_id uuid references public.client_doc_requests (id) on delete set null;
create unique index if not exists client_doc_requests_corrects on public.client_doc_requests (corrects_id) where corrects_id is not null;

create or replace function public.client_doc_requests_t125_issued() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'erledigt' and old.file_path is not null
     and (new.status, new.file_path, new.file_name, new.kind, new.order_id, new.period) is distinct from (old.status, old.file_path, old.file_name, old.kind, old.order_id, old.period) then
    raise exception 'RAZOM: ausgegebener Beleg ist unveränderlich, bitte korrigierten Beleg ausgeben' using errcode = 'P0001';
  end if;
  return new;
end $$;
revoke all on function public.client_doc_requests_t125_issued() from public, anon, authenticated;
drop trigger if exists client_doc_requests_t125_issued on public.client_doc_requests;
create trigger client_doc_requests_t125_issued before update on public.client_doc_requests for each row execute function public.client_doc_requests_t125_issued();

create or replace function public.crm_doc_correct(p_doc uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d public.client_doc_requests; n public.client_doc_requests; rid uuid;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into d from public.client_doc_requests where id = p_doc for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if d.status <> 'erledigt' or d.file_path is null then return jsonb_build_object('ok', false, 'reason', 'not_issued'); end if;
  if d.kind <> 'zahlung' and public.razom_doc_addr_missing(d.client_id, d.order_id) then return jsonb_build_object('ok', false, 'reason', 'addr_missing'); end if;
  select * into n from public.client_doc_requests where corrects_id = d.id;
  if n.id is not null then   -- abgebrochener Versuch wird fortgesetzt; ist die Korrektur schon raus, wird diese korrigiert
    if n.status = 'erledigt' then return jsonb_build_object('ok', false, 'reason', 'corrected'); end if;
    if n.status <> 'offen' then update public.client_doc_requests set status = 'offen', done_at = null, done_by = null where id = n.id; end if;
    return jsonb_build_object('ok', true, 'id', n.id);
  end if;
  insert into public.client_doc_requests (client_id, profile_id, kind, order_id, period, corrects_id)
  values (d.client_id, d.profile_id, d.kind, d.order_id, d.period, d.id) returning id into rid;
  return jsonb_build_object('ok', true, 'id', rid);
end $$;
revoke all on function public.crm_doc_correct(uuid) from public, anon;
grant execute on function public.crm_doc_correct(uuid) to authenticated;

create or replace function public.my_doc_requests() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'order_id', r.order_id, 'period', r.period, 'note', r.note,
           'status', r.status, 'admin_note', r.admin_note, 'file_path', r.file_path, 'file_name', r.file_name,
           'created_at', r.created_at, 'done_at', r.done_at, 'corrects_id', r.corrects_id) order by r.created_at desc), '[]'::jsonb)
    from public.client_doc_requests r
    join public.clients c on c.id = r.client_id
   where c.profile_id = auth.uid();
$$;
revoke all on function public.my_doc_requests() from public, anon;
grant execute on function public.my_doc_requests() to authenticated;

-- ---------- 5. Kundenkarte: Verlauf, Belege, Summen in einem Abruf ----------
create or replace function public.crm_client_more(p_client uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return jsonb_build_object('ok', true,
    'log', coalesce((select jsonb_agg(jsonb_build_object('field', l.field, 'old', l.old_value, 'new', l.new_value, 'source', l.source, 'at', l.created_at) order by l.created_at desc, l.id desc)
                     from (select * from public.client_change_log where client_id = p_client order by created_at desc, id desc limit 60) l), '[]'::jsonb),
    'docs', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'order_id', r.order_id, 'period', r.period, 'note', r.note, 'status', r.status, 'admin_note', r.admin_note,
                       'file_path', r.file_path, 'file_name', r.file_name, 'created_at', r.created_at, 'done_at', r.done_at, 'corrects_id', r.corrects_id) order by r.created_at desc)
                     from public.client_doc_requests r where r.client_id = p_client), '[]'::jsonb),
    'usage', (select jsonb_build_object('calls', count(*) filter (where type = 'call'), 'termine', count(*) filter (where type = 'termin_booking'),
                       'minutes', coalesce(-sum(minutes_delta) filter (where type = 'minutes_used'), 0)) from public.client_usage_logs where client_id = p_client),
    'gifts', (select jsonb_build_object('given', coalesce(sum(amount_eur), 0), 'spent', coalesce(sum(spent_eur), 0)) from public.client_coupons where client_id = p_client));
end $$;
revoke all on function public.crm_client_more(uuid) from public, anon;
grant execute on function public.crm_client_more(uuid) to authenticated;

-- wie Teil 116, zusätzlich Gruppe, Sperre und letzter Geburtstagsgutschein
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
                          'billing_zip', c.billing_zip, 'billing_city', c.billing_city, 'billing_updated_at', c.billing_updated_at, 'extras', c.extras, 'grp', c.grp, 'blocked_at', c.blocked_at, 'block_reason', c.block_reason, 'birthday_coupon_at', c.birthday_coupon_at) order by c.is_blocked, lower(c.full_name))
    from public.clients c left join public.profiles p on p.id = c.profile_id), '[]'::jsonb);
end $$;
revoke all on function public.crm_clients() from public, anon;
grant execute on function public.crm_clients() to authenticated;

-- ---------- 6. Datenkopie (Art. 15/20 DSGVO) und Admin-Sicherung ----------
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t124()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t124; end if;
  if to_regprocedure('public.razom_admin_backup_t124()') is null then alter function public.razom_admin_backup() rename to razom_admin_backup_t124; end if;
end $$;
revoke all on function public.razom_my_data_export_t124() from public, anon, authenticated;
revoke all on function public.razom_admin_backup_t124() from public, anon, authenticated;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t124(); cid uuid := (select id from public.clients where profile_id = auth.uid());
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  -- interne Vermerke wie bisher nicht automatisch, sondern auf Anfrage (Datenschutz 10p)
  r := r #- '{data,client_card,block_reason}';
  return jsonb_set(r, '{data,change_log}', public.razom_rows('client_change_log', 'client_id::text = $1 and field <> ''admin_note''', cid::text, array['client_id']));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;
create or replace function public.razom_admin_backup() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_admin_backup_t124(); a jsonb;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  a := public.razom_rows('client_change_log', 'true', '');
  r := jsonb_set(r, '{data}', (r -> 'data') || jsonb_build_object('client_change_log', a));
  return jsonb_set(r, '{counts}', (r -> 'counts') || jsonb_build_object('client_change_log', jsonb_array_length(a)));
end $$;
revoke all on function public.razom_admin_backup() from public, anon;
grant execute on function public.razom_admin_backup() to authenticated;

-- Prüfen:
--   select field, source, created_at from public.client_change_log order by id desc limit 20;
--   select full_name, blocked_at, block_reason from public.clients where is_blocked;
