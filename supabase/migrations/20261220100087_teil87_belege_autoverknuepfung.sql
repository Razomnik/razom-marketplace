-- =====================================================================================
-- RAZOM · Teil 87: Einfaches Kunden-Kabinett – Belege anfordern + automatische Verknüpfung
--   1) client_doc_requests: Kunde fordert in der App eine Rechnung, Quittung oder Zahlungsbestätigung an
--      (zu einer Anfrage oder für einen Zeitraum). RAZOM erstellt das Dokument wie bisher in AppSheet,
--      lädt das PDF hoch (App) oder antwortet im Telegram-Bot mit dem PDF → der Kunde bekommt es in der App
--      und per Telegram. Die Buchhaltung bleibt in AppSheet; die App sammelt nur die Wünsche.
--   2) Privater Storage-Bucket client-docs: Pfad <karten-id>/<anforderungs-id>/<datei>.
--      Lesen: Admin und der Kunde der Karte. Hochladen/Löschen: nur Admin (bzw. Bot mit Service Role).
--   3) Automatische Verknüpfung: Kundenkarten MIT DSGVO-Einwilligung (Papier/mündlich/Bestand) werden
--      dem App-Konto mit derselben, von Telegram bestätigten Telefonnummer automatisch zugeordnet –
--      auch wenn das Konto schon vorher (ohne Nummer) angelegt wurde oder die Karte erst später in der CRM entsteht.
--      Dann sieht der Kunde sofort Guthaben, Tarif-Rabatt und Gutscheine aus der Kartei.
--      Eindeutigkeit: genau eine offene Karte mit dieser Nummer, sonst bleibt alles wie es ist (Admin entscheidet).
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================

-- ---------- 1. Beleg-Anforderungen ----------
create table if not exists public.client_doc_requests (
  id           uuid primary key default gen_random_uuid(),
  client_id    uuid not null references public.clients (id) on delete cascade,
  profile_id   uuid references public.profiles (id) on delete set null,
  kind         text not null check (kind in ('rechnung', 'quittung', 'zahlung')),
  order_id     text,
  period       text not null default '' check (char_length(period) <= 60),
  note         text not null default '' check (char_length(note) <= 500),
  status       text not null default 'offen' check (status in ('offen', 'erledigt', 'abgelehnt')),
  admin_note   text not null default '' check (char_length(admin_note) <= 500),
  file_path    text check (file_path is null or char_length(file_path) <= 300),
  file_name    text not null default '' check (char_length(file_name) <= 160),
  admin_msgs   jsonb not null default '[]'::jsonb,
  created_at   timestamptz not null default now(),
  done_at      timestamptz,
  done_by      uuid,
  notified_at  timestamptz,
  appsheet_at  timestamptz
);
create index if not exists client_doc_requests_client on public.client_doc_requests (client_id, created_at desc);
create index if not exists client_doc_requests_open on public.client_doc_requests (created_at) where status = 'offen';
alter table public.client_doc_requests enable row level security;
drop policy if exists cdr_read on public.client_doc_requests;
create policy cdr_read on public.client_doc_requests for select to authenticated
  using (public.razom_is_admin() or client_id in (select c.id from public.clients c where c.profile_id = auth.uid()));
drop policy if exists cdr_admin_write on public.client_doc_requests;
create policy cdr_admin_write on public.client_doc_requests for update to authenticated
  using (public.razom_is_admin()) with check (public.razom_is_admin());
revoke all on public.client_doc_requests from anon;
revoke insert, delete, truncate on public.client_doc_requests from authenticated;
grant select, update on public.client_doc_requests to authenticated;
grant all on public.client_doc_requests to service_role;

-- Betrag einer Anfrage (Spalten je nach Ausbaustufe): brutto → vereinbart → Preis → Summe
create or replace function public.razom_t87_amount(o jsonb) returns numeric
  language sql immutable as $$
  select coalesce(nullif((o ->> 'gross_amount')::numeric, 0), nullif((o ->> 'agreed_price')::numeric, 0),
                  nullif((o ->> 'price')::numeric, 0), nullif((o ->> 'total')::numeric, 0));
$$;

-- Kunde: Beleg anfordern
create or replace function public.my_doc_request(p_kind text, p_order text default null, p_period text default '', p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; o record; amt numeric := 0; rid uuid; ord text := nullif(trim(coalesce(p_order, '')), '');
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  if coalesce(p_kind, '') not in ('rechnung', 'quittung', 'zahlung') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if ord is null and coalesce(trim(p_period), '') = '' then return jsonb_build_object('ok', false, 'reason', 'what'); end if;
  if ord is not null then
    select * into o from public.orders where id::text = ord and client_id::text = auth.uid()::text;
    if not found then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
    amt := coalesce(public.razom_t87_amount(to_jsonb(o)), 0);
    -- dieselbe offene Anforderung nicht doppelt
    select id into rid from public.client_doc_requests where client_id = c.id and order_id = ord and kind = p_kind and status = 'offen' limit 1;
    if rid is not null then return jsonb_build_object('ok', true, 'id', rid, 'dup', true); end if;
  end if;
  -- Rechnung ab 250 € braucht die Anschrift (§ 33 UStDV: darunter Kleinbetragsrechnung)
  if p_kind = 'rechnung' and amt >= 250
     and not (c.needs_invoice and c.billing_street <> '' and c.billing_zip <> '' and c.billing_city <> '')
     and not (c.street <> '' and c.postal_code <> '' and c.city <> '') then
    return jsonb_build_object('ok', false, 'reason', 'billing');
  end if;
  if (select count(*) from public.client_doc_requests where client_id = c.id and status = 'offen') >= 10 then
    return jsonb_build_object('ok', false, 'reason', 'too_many');
  end if;
  insert into public.client_doc_requests (client_id, profile_id, kind, order_id, period, note)
  values (c.id, auth.uid(), p_kind, ord, left(trim(coalesce(p_period, '')), 60), left(trim(coalesce(p_note, '')), 500))
  returning id into rid;
  return jsonb_build_object('ok', true, 'id', rid);
end $$;
revoke all on function public.my_doc_request(text, text, text, text) from public, anon;
grant execute on function public.my_doc_request(text, text, text, text) to authenticated;

-- Kunde: eigene Anforderungen (letzte 12 Monate)
create or replace function public.my_doc_requests() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'order_id', r.order_id, 'period', r.period, 'note', r.note,
           'status', r.status, 'admin_note', r.admin_note, 'file_path', r.file_path, 'file_name', r.file_name,
           'created_at', r.created_at, 'done_at', r.done_at) order by r.created_at desc), '[]'::jsonb)
    from public.client_doc_requests r
    join public.clients c on c.id = r.client_id
   where c.profile_id = auth.uid() and r.created_at > now() - interval '12 months';
$$;
revoke all on function public.my_doc_requests() from public, anon;
grant execute on function public.my_doc_requests() to authenticated;

-- Admin: Liste mit allem, was für AppSheet nötig ist
create or replace function public.crm_doc_requests(p_status text default 'offen') returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then raise exception 'RAZOM: nur Admin' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(x.j order by x.created_at desc) from (
    select r.created_at, jsonb_build_object('id', r.id, 'kind', r.kind, 'order_id', r.order_id, 'period', r.period, 'note', r.note,
           'status', r.status, 'admin_note', r.admin_note, 'file_path', r.file_path, 'file_name', r.file_name,
           'created_at', r.created_at, 'done_at', r.done_at, 'appsheet_at', r.appsheet_at,
           'client_id', c.id, 'legacy_crm_id', c.legacy_crm_id, 'full_name', c.full_name, 'phone', coalesce(nullif(c.phone_norm, ''), c.phone),
           'email', c.email, 'in_app', c.profile_id is not null,
           'needs_invoice', c.needs_invoice, 'billing_street', c.billing_street, 'billing_house_number', c.billing_house_number,
           'billing_zip', c.billing_zip, 'billing_city', c.billing_city,
           'street', c.street, 'house_number', c.house_number, 'postal_code', c.postal_code, 'city', c.city,
           'order', (select jsonb_build_object('date', coalesce(to_jsonb(o) ->> 'date', to_jsonb(o) ->> 'order_date'), 'status', o.status,
                       'amount', public.razom_t87_amount(to_jsonb(o)),
                       'invoice_number', to_jsonb(o) ->> 'invoice_number', 'paid_at', to_jsonb(o) ->> 'paid_at')
                       from public.orders o where o.id::text = r.order_id)) as j
      from public.client_doc_requests r join public.clients c on c.id = r.client_id
     where (coalesce(p_status, 'offen') = 'alle' or r.status = coalesce(p_status, 'offen'))
       and (r.status = 'offen' or r.created_at > now() - interval '6 months')
     order by r.created_at desc limit 300) x), '[]'::jsonb);
end $$;
revoke all on function public.crm_doc_requests(text) from public, anon;
grant execute on function public.crm_doc_requests(text) to authenticated;

-- Admin: erledigt / abgelehnt / wieder offen, PDF-Pfad, Notiz, „in AppSheet übernommen“
create or replace function public.crm_doc_request_set(p_id uuid, p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r public.client_doc_requests; st text := nullif(p ->> 'status', ''); fp text := p ->> 'file_path';
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into r from public.client_doc_requests where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if st is not null and st not in ('offen', 'erledigt', 'abgelehnt') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if fp is not null and fp <> '' and fp not like r.client_id::text || '/' || r.id::text || '/%' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  update public.client_doc_requests set
    status = coalesce(st, status),
    admin_note = case when p ? 'admin_note' then left(coalesce(p ->> 'admin_note', ''), 500) else admin_note end,
    file_path = case when p ? 'file_path' then nullif(fp, '') else file_path end,
    file_name = case when p ? 'file_name' then left(coalesce(p ->> 'file_name', ''), 160) else file_name end,
    appsheet_at = case when (p ->> 'appsheet')::boolean is true then now() when (p ->> 'appsheet')::boolean is false then null else appsheet_at end,
    done_at = case when coalesce(st, status) = 'offen' then null when st is not null and st <> r.status then now() else done_at end,
    done_by = case when coalesce(st, status) = 'offen' then null when st is not null and st <> r.status then auth.uid() else done_by end
  where id = p_id returning * into r;
  return jsonb_build_object('ok', true, 'id', r.id, 'status', r.status);
end $$;
revoke all on function public.crm_doc_request_set(uuid, jsonb) from public, anon;
grant execute on function public.crm_doc_request_set(uuid, jsonb) to authenticated;

-- DSGVO-Löschung der Karte: Freitexte leeren (das Dokument selbst ist Rechnungskopie, § 147 AO)
create or replace function public.clients_t87_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then
    update public.client_doc_requests set note = '', period = '', admin_note = '', profile_id = null where client_id = new.id;
  end if;
  return null;
end $$;
revoke all on function public.clients_t87_erase() from public, anon, authenticated;
drop trigger if exists clients_t87_erase on public.clients;
create trigger clients_t87_erase after update of erased_at on public.clients for each row execute function public.clients_t87_erase();

-- ---------- 2. Storage: client-docs (PDF/Bild der Rechnung bzw. Quittung) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('client-docs', 'client-docs', false, 10485760, array['application/pdf', 'image/jpeg', 'image/png'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "client-docs read" on storage.objects;
create policy "client-docs read" on storage.objects for select to authenticated
  using (bucket_id = 'client-docs' and (
    public.razom_is_admin()
    or (storage.foldername(name))[1] in (select c.id::text from public.clients c where c.profile_id = auth.uid())));
drop policy if exists "client-docs admin insert" on storage.objects;
create policy "client-docs admin insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'client-docs' and public.razom_is_admin());
drop policy if exists "client-docs admin update" on storage.objects;
create policy "client-docs admin update" on storage.objects for update to authenticated
  using (bucket_id = 'client-docs' and public.razom_is_admin()) with check (bucket_id = 'client-docs' and public.razom_is_admin());
drop policy if exists "client-docs admin delete" on storage.objects;
create policy "client-docs admin delete" on storage.objects for delete to authenticated
  using (bucket_id = 'client-docs' and public.razom_is_admin());

-- ---------- 3. Automatische Verknüpfung von Karten mit Einwilligung ----------
-- Bestätigte Nummer eines Kontos: vom Telegram-Kontakt (signiert) oder profiles.phone mit phone_verified.
create or replace function public.razom_verified_phone(p_profile uuid) returns text
  language sql stable security definer set search_path = public as $$
  select coalesce(
    (select public.razom_phone_norm(v.phone) from public.telegram_phone_verifications v
       join public.telegram_links l on l.telegram_id = v.telegram_id where l.user_id = p_profile limit 1),
    (select public.razom_phone_norm(p.phone) from public.profiles p where p.id = p_profile and p.phone_verified is true),
    '');
$$;
revoke all on function public.razom_verified_phone(uuid) from public, anon, authenticated;
grant execute on function public.razom_verified_phone(uuid) to service_role;

-- Eigene Karte gilt als „automatisch angelegt“, wenn sie aus der App stammt (keine Bestandsdaten aus der CRM).
create or replace function public.razom_client_is_auto(c public.clients) returns boolean
  language sql immutable as $$
  select c.id is not null and c.legacy_crm_id is null and c.gdpr_consent_source = 'app';
$$;

create or replace function public.razom_client_autolink(p_profile uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare p public.profiles; ph text; own public.clients; cand public.clients; n int;
begin
  select * into p from public.profiles where id = p_profile;
  if not found or p.role is distinct from 'client' or p.erased_at is not null then return jsonb_build_object('ok', false, 'reason', 'no_profile'); end if;
  ph := public.razom_verified_phone(p_profile);
  if coalesce(ph, '') = '' then return jsonb_build_object('ok', false, 'reason', 'no_phone'); end if;
  select * into own from public.clients where profile_id = p_profile;
  if own.id is not null and not public.razom_client_is_auto(own) then return jsonb_build_object('ok', false, 'reason', 'has_card'); end if;
  select count(*) into n from public.clients c
   where c.phone_norm = ph and c.profile_id is null and c.gdpr_consent and not c.is_blocked and c.erased_at is null;
  if n = 0 then return jsonb_build_object('ok', false, 'reason', 'none'); end if;
  if n > 1 then return jsonb_build_object('ok', false, 'reason', 'ambiguous'); end if;
  select * into cand from public.clients c
   where c.phone_norm = ph and c.profile_id is null and c.gdpr_consent and not c.is_blocked and c.erased_at is null;

  perform set_config('razom.autolink', '1', true);
  if own.id is not null then
    -- Verlauf der App-Karte in die Bestandskarte übernehmen (Journal/Gutscheine verschiebt razom_client_link)
    update public.client_usage_logs set client_id = cand.id where client_id = own.id;
    update public.client_doc_requests set client_id = cand.id where client_id = own.id;
    update public.profile_change_requests set client_id = cand.id where client_id = own.id;
    update public.clients set referred_by = cand.id where referred_by = own.id;
    perform set_config('razom.sync', '1', true);
    update public.clients x set
      orders_count = least(100000, x.orders_count + own.orders_count),
      email = case when x.email = '' then own.email else x.email end,
      telegram_username = case when x.telegram_username = '' then own.telegram_username else x.telegram_username end,
      birth_date = coalesce(x.birth_date, own.birth_date),
      street = case when x.street = '' and x.postal_code = '' then own.street else x.street end,
      house_number = case when x.street = '' and x.postal_code = '' then own.house_number else x.house_number end,
      postal_code = case when x.street = '' and x.postal_code = '' then own.postal_code else x.postal_code end,
      city = case when x.street = '' and x.postal_code = '' then own.city else x.city end,
      needs_invoice = x.needs_invoice or own.needs_invoice,
      billing_street = case when not x.needs_invoice and own.needs_invoice then own.billing_street else x.billing_street end,
      billing_house_number = case when not x.needs_invoice and own.needs_invoice then own.billing_house_number else x.billing_house_number end,
      billing_zip = case when not x.needs_invoice and own.needs_invoice then own.billing_zip else x.billing_zip end,
      billing_city = case when not x.needs_invoice and own.needs_invoice then own.billing_city else x.billing_city end,
      extra_contacts = case when x.extra_contacts = '' then own.extra_contacts else x.extra_contacts end
    where x.id = cand.id;
    perform set_config('razom.sync', '', true);
  end if;
  perform public.razom_client_link(cand.id, p_profile, ph, cand.full_name, false);
  perform set_config('razom.autolink', '', true);
  begin
    insert into public.security_audit_logs (kind, severity, actor_id, actor_kind, target_table, target_id, details)
    values ('client_autolink', 'info', null, 'server', 'profiles', p_profile::text, jsonb_build_object('client_id', cand.id, 'merged_auto_card', own.id is not null));
  exception when others then null;   -- Protokoll ist optional
  end;
  return jsonb_build_object('ok', true, 'client_id', cand.id, 'merged', own.id is not null);
end $$;
revoke all on function public.razom_client_autolink(uuid) from public, anon, authenticated;
grant execute on function public.razom_client_autolink(uuid) to service_role;

-- a) Telegram bestätigt eine Nummer (Kontakt im Bot oder in der Mini App) → Konto prüfen
create or replace function public.tpv_t87_autolink() returns trigger
  language plpgsql security definer set search_path = public as $$
declare uid uuid;
begin
  if coalesce(current_setting('razom.autolink', true), '') = '1' then return null; end if;
  select user_id into uid from public.telegram_links where telegram_id = new.telegram_id;
  if uid is not null then
    begin perform public.razom_client_autolink(uid); exception when others then raise warning 'autolink %: %', uid, sqlerrm; end;
  end if;
  return null;
end $$;
revoke all on function public.tpv_t87_autolink() from public, anon, authenticated;
drop trigger if exists tpv_t87_autolink on public.telegram_phone_verifications;
create trigger tpv_t87_autolink after insert or update of phone on public.telegram_phone_verifications
  for each row execute function public.tpv_t87_autolink();

-- b) Admin legt eine Karte mit Einwilligung an (oder trägt Einwilligung/Telefon nach) → passendes App-Konto suchen
create or replace function public.clients_t87_autolink() returns trigger
  language plpgsql security definer set search_path = public as $$
declare uid uuid; n int;
begin
  if coalesce(current_setting('razom.autolink', true), '') = '1' or coalesce(current_setting('razom.sync', true), '') = '1' then return null; end if;
  if new.profile_id is not null or not new.gdpr_consent or new.is_blocked or new.erased_at is not null or coalesce(new.phone_norm, '') = '' then return null; end if;
  if tg_op = 'UPDATE' and (old.gdpr_consent, old.phone_norm, old.is_blocked) is not distinct from (new.gdpr_consent, new.phone_norm, new.is_blocked) then return null; end if;
  select count(*), min(x.id::text)::uuid into n, uid from (
    select p.id from public.profiles p
     where p.role = 'client' and p.erased_at is null
       and public.razom_verified_phone(p.id) = new.phone_norm
       and not exists (select 1 from public.clients c where c.profile_id = p.id and not public.razom_client_is_auto(c))) x;
  if n = 1 then
    begin perform public.razom_client_autolink(uid); exception when others then raise warning 'autolink %: %', uid, sqlerrm; end;
  end if;
  return null;
end $$;
revoke all on function public.clients_t87_autolink() from public, anon, authenticated;
drop trigger if exists clients_t87_autolink on public.clients;
create trigger clients_t87_autolink after insert or update of gdpr_consent, phone, is_blocked on public.clients
  for each row execute function public.clients_t87_autolink();

-- c) Bestand: einmal alle App-Kunden mit bestätigter Nummer prüfen
do $$
declare r record;
begin
  for r in select p.id from public.profiles p where p.role = 'client' and p.erased_at is null loop
    begin perform public.razom_client_autolink(r.id); exception when others then raise warning 'autolink %: %', r.id, sqlerrm; end;
  end loop;
end $$;

-- Prüfen:
--   select kind, status, created_at from public.client_doc_requests order by created_at desc limit 20;
--   select target_id, details, created_at from public.security_audit_logs where kind = 'client_autolink' order by created_at desc limit 20;
