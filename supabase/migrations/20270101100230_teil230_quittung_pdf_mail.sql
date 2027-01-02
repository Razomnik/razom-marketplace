-- RAZOM · Teil 230: PDF-Beleg (Rechnung / Quittung) für beide Seiten, E-Mail mit Anhang, Link zum Beleg.
-- Der Beleg selbst bleibt unveränderbar in public.invoices (Teil 44/139). order_receipts merkt sich nur Datei, Link und Versand.
-- Wer einen Beleg sehen darf, entscheidet nur razom_receipt_client(); PDF und Versand macht telegram-bot (receiptFile, receiptMail).

create table if not exists public.order_receipts (
  invoice_id  uuid primary key references public.invoices(id) on delete cascade,
  order_id    text,
  owner_id    uuid not null,
  file_path   text,
  file_key    text,                                  -- Zahlungsstand, für den die Datei gilt (später bezahlt = neue Datei)
  share_token text unique,
  link_until  timestamptz,
  mail_status text not null default 'none' check (mail_status in ('none', 'no_email', 'queued', 'sending', 'sent', 'failed')),
  mail_error  text not null default '',
  mail_to     text,                                  -- nach 90 Tagen und bei Kontolöschung leer
  mail_at     timestamptz,
  mail_count  integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists order_receipts_order_i on public.order_receipts (order_id);
create index if not exists order_receipts_mail_i on public.order_receipts (mail_status) where mail_status in ('queued', 'sending');
alter table public.order_receipts enable row level security;
revoke all on public.order_receipts from public, anon, authenticated;
grant all on public.order_receipts to service_role;
drop policy if exists order_receipts_none on public.order_receipts;
create policy order_receipts_none on public.order_receipts for select to authenticated using (false);   -- lesen nur über razom_receipts()

-- ---------- Ablage der PDF-Dateien: nur der Server liest und schreibt ----------
do $$ begin
  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('order-receipts', 'order-receipts', false, 4194304, array['application/pdf'])
    on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
exception when undefined_table or invalid_schema_name then null; end $$;

-- ---------- Echte Adresse? (Telegram-Konten haben eine technische: tg-…@telegram.razom.invalid) ----------
create or replace function public.razom_mail_real(p text) returns boolean language sql immutable set search_path = public as $$
  select coalesce(length(btrim(p)) <= 160 and btrim(p) ~* '^[^@\s<>",;]+@[^@\s<>",;]+\.[a-z]{2,}$' and btrim(p) !~* '\.(invalid|local|test|example)$' and btrim(p) !~* '^tg[-_]?\d+', false) $$;

-- Kunde, der diesen Beleg sehen darf: Kunde des Auftrags, wenn der Aussteller der Dolmetscher dieses Auftrags ist oder RAZOM (admin).
-- Eine fremde Auftragsnummer auf einer Rechnung macht sie also für niemanden sichtbar.
create or replace function public.razom_receipt_client(i public.invoices) returns uuid
  language plpgsql stable security definer set search_path = public as $$
declare c uuid;
begin
  if coalesce(i.order_id, '') = '' or coalesce(i.app_meta ->> 'kind', '') = 'platform_fee' then return null; end if;
  select public.razom_uuid(o.client_id::text) into c from public.orders o
   where o.id::text = i.order_id and (o.translator_id::text = i.issuer_id::text or exists (select 1 from public.profiles p where p.id = i.issuer_id and p.role = 'admin'));
  return c;
end $$;

-- Bekannte E-Mail des Empfängers; gelöschte Kunden haben keine mehr
create or replace function public.razom_receipt_to(i public.invoices) returns text
  language plpgsql stable security definer set search_path = public as $$
declare c uuid := public.razom_receipt_client(i); m text; n text; found_order boolean := false;
begin
  select true, coalesce(o.client_name, '') into found_order, n from public.orders o where o.id::text = i.order_id;
  if c is not null then
    if exists (select 1 from public.profiles p where p.id = c and to_jsonb(p) ->> 'erased_at' is not null) then return null; end if;
    select p.email into m from public.profiles p where p.id = c; if public.razom_mail_real(m) then return lower(btrim(m)); end if;
    select k.email into m from public.clients k where k.profile_id = c and public.razom_mail_real(k.email) limit 1; if m is not null then return lower(btrim(m)); end if;
  end if;
  if coalesce(found_order, false) and n = '' then return null; end if;
  m := i.buyer ->> 'email';
  return case when public.razom_mail_real(m) then lower(btrim(m)) end;
end $$;

-- ---------- Neuer Beleg: Eintrag anlegen, E-Mail vormerken. Ein Fehler hier hält nie das Ausstellen auf. ----------
create or replace function public.invoices_z230_receipt() returns trigger
  language plpgsql security definer set search_path = public as $$
declare m text; c uuid; st text;
begin
  begin
    if new.kind in ('invoice', 'receipt') and coalesce(new.app_meta ->> 'kind', '') <> 'platform_fee' and new.source <> 'legacy_import' then
      m := public.razom_receipt_to(new); c := public.razom_receipt_client(new);
      st := case when m is null then 'no_email'
                 when new.issue_date < public.razom_berlin_today() - 2 or new.gross_total <= 0 then 'none'   -- nachgetragene Belege gehen nicht von selbst hinaus
                 when c is not null and exists (select 1 from public.profiles p where p.id = c and to_jsonb(p) ->> 'notify_email' = 'false') then 'none'
                 else 'queued' end;
      insert into public.order_receipts (invoice_id, order_id, owner_id, mail_status) values (new.id, new.order_id, new.issuer_id, st) on conflict (invoice_id) do nothing;
    end if;
  exception when others then raise warning 'invoices_z230_receipt: %', sqlerrm; end;
  return null;
end $$;
drop trigger if exists invoices_z230_receipt on public.invoices;
create trigger invoices_z230_receipt after insert on public.invoices for each row execute function public.invoices_z230_receipt();

-- Kunde gelöscht: Adresse und Link weg, der Beleg bleibt (§ 147 AO)
create or replace function public.orders_zz230_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if coalesce(old.client_name, '') <> '' and coalesce(new.client_name, '') = '' then
    update public.order_receipts set mail_to = null, share_token = null, link_until = null, mail_status = case when mail_status in ('queued', 'sending') then 'none' else mail_status end, updated_at = now() where order_id = new.id::text;
  end if;
  return null;
end $$;
drop trigger if exists orders_zz230_erase on public.orders;
create trigger orders_zz230_erase after update of client_name on public.orders for each row execute function public.orders_zz230_erase();

-- ---------- Link: 180 Tage gültig, läuft er bald ab, gibt es einen neuen ----------
create or replace function public.razom_receipt_token(p_id uuid) returns text
  language plpgsql security definer set search_path = public as $$
declare i public.invoices; r public.order_receipts;
begin
  select * into i from public.invoices where id = p_id and kind in ('invoice', 'receipt') and coalesce(app_meta ->> 'kind', '') <> 'platform_fee';
  if i.id is null then return null; end if;
  insert into public.order_receipts (invoice_id, order_id, owner_id) values (i.id, i.order_id, i.issuer_id) on conflict (invoice_id) do nothing;
  select * into r from public.order_receipts where invoice_id = p_id for update;
  if r.share_token is null or r.link_until < now() then r.share_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); end if;
  update public.order_receipts set share_token = r.share_token, link_until = greatest(coalesce(link_until, now()), now() + interval '180 days'), updated_at = now() where invoice_id = p_id;
  return r.share_token;
end $$;

-- ---------- Was App und Bot über einen Beleg wissen ----------
create or replace function public.razom_receipt_json(i public.invoices, p_uid uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r public.order_receipts; c uuid := public.razom_receipt_client(i); own boolean := i.issuer_id = p_uid; m text; known text := public.razom_receipt_to(i); t uuid; p jsonb; tr jsonb; hide boolean;
begin
  select * into r from public.order_receipts where invoice_id = i.id;
  -- Dolmetscher im Beleg: der des Auftrags, bei Belegen von RAZOM das Standardkonto
  select public.razom_uuid(o.translator_id::text) into t from public.orders o where o.id::text = i.order_id;
  if t is null or c is null then t := i.issuer_id; end if;
  select to_jsonb(x) into p from public.profiles x where x.id = t;
  tr := jsonb_build_object('name', coalesce(nullif(btrim(p ->> 'full_name'), ''), i.seller ->> 'name'), 'city', coalesce(p ->> 'city', ''),
    'id', case when p ->> 'role' = 'translator' and coalesce((p ->> 'is_visible_in_catalog')::boolean, false) and p ->> 'erased_at' is null then t end);
  hide := own and c is not null and c <> p_uid and not public.razom_is_admin();   -- Teil 222: Adresse des Kunden nur verdeckt
  m := coalesce(r.mail_to, known);
  return jsonb_build_object('id', i.id, 'order_id', i.order_id, 'number', i.number, 'kind', i.kind, 'date', i.issue_date, 'service_date', i.service_date, 'total', i.gross_total,
    'paid', i.payment_status = 'bezahlt' or i.kind = 'receipt' or i.render #>> '{j,pay,status}' = 'bezahlt', 'paid_on', coalesce(i.paid_on::text, i.render #>> '{j,pay,date}'), 'method', i.payment_method,
    'cancelled', exists (select 1 from public.invoices s where s.cancels_invoice_id = i.id), 'role', case when own then 'owner' else 'client' end, 'client', c is not null,
    'rows', coalesce((select jsonb_agg(jsonb_build_object('name', left(x ->> 'name', 160), 'amount', x -> 'amount')) from jsonb_array_elements(case when jsonb_typeof(i.render #> '{c,rows}') = 'array' then i.render #> '{c,rows}' else '[]' end) x), '[]'),
    'desc', i.render #>> '{j,desc}', 'translator', tr, 'lang', (select to_jsonb(x) ->> 'locale' from public.profiles x where x.id = c),
    'has_email', known is not null, 'to', case when known is null then '' when hide then regexp_replace(known, '^(.).*(@.*)$', '\1…\2') else known end, 'mail', case when m is null then '' when hide then regexp_replace(m, '^(.).*(@.*)$', '\1…\2') else m end,
    'mail_status', coalesce(r.mail_status, 'none'), 'mail_error', coalesce(r.mail_error, ''), 'mail_at', r.mail_at, 'mail_count', coalesce(r.mail_count, 0));
end $$;

create or replace function public.razom_receipts(p_id uuid default null) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); res jsonb;
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select coalesce(jsonb_agg(public.razom_receipt_json(i, me) order by i.created_at desc), '[]') into res from (
    select v.* from public.invoices v
     where (p_id is null or v.id = p_id) and v.kind in ('invoice', 'receipt') and coalesce(v.app_meta ->> 'kind', '') <> 'platform_fee'
       and (v.issuer_id = me or (v.order_id in (select o.id::text from public.orders o where o.client_id::text = me::text) and public.razom_receipt_client(v) = me))
     order by v.created_at desc limit 300) i;
  return jsonb_build_object('ok', true, 'rows', res);
end $$;

create or replace function public.razom_receipt_link(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); i public.invoices;
begin
  select * into i from public.invoices where id = p_id;
  if me is null or i.id is null or not (i.issuer_id = me or coalesce(public.razom_receipt_client(i) = me, false)) then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  return jsonb_build_object('ok', true, 'token', public.razom_receipt_token(p_id));
end $$;

-- Nur für telegram-bot: Beleg samt Grundlage für das PDF, mit Person (p_uid), Link (p_token) oder ganz intern (beides leer = Cron)
create or replace function public.razom_receipt_open(p_id uuid, p_uid uuid default null, p_token text default null) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare i public.invoices; r public.order_receipts; snap jsonb;
begin
  if p_token is not null then
    select * into r from public.order_receipts where share_token = p_token and link_until > now(); if r.invoice_id is null then return jsonb_build_object('ok', false, 'reason', 'link'); end if;
    select * into i from public.invoices where id = r.invoice_id;
  else select * into i from public.invoices where id = p_id; end if;
  if i.id is null or i.kind not in ('invoice', 'receipt') or coalesce(i.app_meta ->> 'kind', '') = 'platform_fee'
     or (p_token is null and p_uid is not null and not (i.issuer_id = p_uid or coalesce(public.razom_receipt_client(i) = p_uid, false))) then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  select * into r from public.order_receipts where invoice_id = i.id;
  select d.snapshot_json into snap from public.documents d where d.invoice_id = i.id limit 1;
  return jsonb_build_object('ok', true, 'inv', to_jsonb(i) - 'seller' - 'content_sha256' - 'prev_sha256' - 'chain_sha256', 'snap', snap, 'card', public.razom_receipt_json(i, coalesce(p_uid, i.issuer_id)),
    'to', public.razom_receipt_to(i), 'file_path', r.file_path, 'file_key', r.file_key);
end $$;

revoke all on function public.razom_mail_real(text), public.razom_receipt_client(public.invoices), public.razom_receipt_to(public.invoices), public.invoices_z230_receipt(), public.orders_zz230_erase(),
  public.razom_receipt_token(uuid), public.razom_receipt_json(public.invoices, uuid), public.razom_receipts(uuid), public.razom_receipt_link(uuid), public.razom_receipt_open(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.razom_receipts(uuid), public.razom_receipt_link(uuid) to authenticated, service_role;
grant execute on function public.razom_receipt_token(uuid), public.razom_receipt_open(uuid, uuid, text) to service_role;

-- ---------- Aufräumen und Datenkopie ----------
do $$ begin
  if to_regprocedure('public.razom_retention_run_t228()') is null then alter function public.razom_retention_run() rename to razom_retention_run_t228; end if;
  if to_regprocedure('public.razom_settings_export_t228()') is null then alter function public.razom_settings_export() rename to razom_settings_export_t228; end if;
end $$;
create or replace function public.razom_receipt_purge() returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update public.order_receipts set mail_to = case when mail_at < now() - interval '90 days' then null else mail_to end, share_token = case when link_until < now() then null else share_token end,
         link_until = case when link_until < now() then null else link_until end
   where (mail_to is not null and mail_at < now() - interval '90 days') or (share_token is not null and link_until < now());
  get diagnostics n = row_count; return n;
end $$;
create or replace function public.razom_retention_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_retention_run_t228();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{deleted}', coalesce(r -> 'deleted', '{}'::jsonb) || jsonb_build_object('receipt_mail', public.razom_receipt_purge()));
end $$;
create or replace function public.razom_settings_export() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_settings_export_t228();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,receipts}', coalesce(public.razom_receipts() -> 'rows', '[]'));
end $$;
revoke all on function public.razom_receipt_purge(), public.razom_retention_run_t228(), public.razom_settings_export_t228() from public, anon, authenticated;
revoke all on function public.razom_retention_run(), public.razom_settings_export() from public, anon;
grant execute on function public.razom_retention_run() to authenticated, service_role;
grant execute on function public.razom_settings_export() to authenticated;

notify pgrst, 'reload schema';
