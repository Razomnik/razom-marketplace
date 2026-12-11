-- =====================================================================================
-- RAZOM · Teil 82: Sicherheits- und DSGVO-Kontrollzentrum (Art. 5, 15, 17, 20, 25, 32 DSGVO)
--
-- Ergebnis des nächtlichen Pentests (lokale Kopie aller Migrationen, Angriffe als anon und als fremder Kunde):
--   * Lesen fremder Daten über die REST-API: keine Lücke (Teil 75 hält).
--   * KRITISCH: Ein Kunde konnte an SEINEM Auftrag Betrag und Zahlungsstatus selbst setzen
--     (agreed_price → gross_amount → Stripe-Checkout-Betrag; payment_status = escrow_held/paid_out,
--     package_minutes_used → release-payout überweist ohne Stripe-Zahlung aus dem Plattform-Guthaben).
--     → Trigger orders_a82_money_guard: Geldfelder ändern nur Server, Webhook und Admin; Kunde nur
--       nach den Regeln der App (Angebot annehmen, stornieren, Leistung bestätigen).
--   * Geburtstagsgutschein: neues Konto mit Geburtsdatum „morgen“ bekam am nächsten Tag 20 €.
--     → Gutschein nur, wenn das Geburtsdatum mindestens 30 Tage vorher eingetragen wurde.
--   * Kein Schutz gegen Flut: Anfragen, Nachrichten, Widerrufe (anon), Promo-/Empfehlungscodes durchprobieren.
--     → Rate Limiting in der Datenbank (Tabelle rate_limits aus Teil 79).
--
-- Neu:
--   1. security_audit_logs – unveränderbares Sicherheitsprotokoll, lesbar NUR für den Super-Admin
--      (zugeordnete Telegram-ID aus admin_bootstrap.pinned_tg_id = @razom_hilfe). Keine Klartext-
--      Personendaten: nur IDs, geänderte Feldnamen, Preise/Rollen alt → neu, gehashte IP.
--   2. Geld-Wächter für Aufträge, Rate Limits, Geburtstags-Missbrauchsschutz.
--   3. DSGVO: razom_my_data_export() (Art. 15/20, JSON + Zusammenfassung), razom_my_account_erase('LÖSCHEN')
--      (Art. 17: Konto, Kundenkarte, Aufträge, Nachrichten werden gelöscht bzw. anonymisiert; Rechnungen bleiben
--      nach § 147 AO / § 14b UStG unverändert erhalten, Art. 17 Abs. 3 lit. b DSGVO).
--   4. razom_retention_run() – tägliche Löschung abgelaufener Protokolle (pg_cron 03:15 UTC) und Liste alter
--      Anhänge (Storage) für die Löschung über die Storage-API.
--   5. razom_admin_backup() – vollständige Sicherung (Kunden, Aufträge, Adressen …) für den Admin,
--      Verschlüsselung erfolgt im Browser mit Passwort (AES-GCM).
--   6. razom_security_selfcheck() – Prüfbericht (RLS, anon-Rechte, offene Politiken, öffentliche Buckets).
-- Idempotent (create or replace, if not exists).
-- =====================================================================================

-- ---------- 0. Hilfsfunktionen ----------
-- Super-Admin = Konto, das mit der festgelegten numerischen Telegram-ID verknüpft ist (nie Benutzername).
-- Solange noch keine ID festgelegt ist, gilt jeder Admin (sonst könnte niemand das Protokoll lesen).
create or replace function public.razom_is_superadmin() returns boolean
  language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and case
    when exists (select 1 from public.admin_bootstrap where pinned_tg_id is not null) then exists (
      select 1 from public.telegram_links l join public.admin_bootstrap b on b.pinned_tg_id = l.telegram_id
       where l.user_id = auth.uid())
    else public.razom_is_admin() end;
$$;
revoke all on function public.razom_is_superadmin() from public, anon;
grant execute on function public.razom_is_superadmin() to authenticated, service_role;

-- Server/Webhook/Admin (wie in den bisherigen Wächtern)
create or replace function public.razom_priv() returns boolean
  language sql stable security definer set search_path = public as $$
  select auth.uid() is null or public.razom_trusted() or public.razom_is_admin();
$$;
revoke all on function public.razom_priv() from public, anon;
grant execute on function public.razom_priv() to authenticated, service_role;

-- Gehashte Client-IP aus den Request-Headern von PostgREST (kein Klartext; leer außerhalb der REST-API)
create or replace function public.razom_req_ip_hash() returns text
  language plpgsql stable security definer set search_path = public as $$
declare h jsonb; ip text;
begin
  begin h := nullif(current_setting('request.headers', true), '')::jsonb; exception when others then h := null; end;
  if h is null then return ''; end if;
  ip := btrim(split_part(coalesce(h ->> 'x-forwarded-for', h ->> 'cf-connecting-ip', h ->> 'x-real-ip', ''), ',', 1));
  if ip = '' then return ''; end if;
  return left(encode(sha256(convert_to('razom-ip:' || ip || ':' || to_char(now(), 'YYYY-MM'), 'UTF8')), 'hex'), 24);
end $$;
revoke all on function public.razom_req_ip_hash() from public, anon, authenticated;
grant execute on function public.razom_req_ip_hash() to service_role;

-- ---------- 1. Sicherheitsprotokoll ----------
create table if not exists public.security_audit_logs (
  id           bigint generated always as identity primary key,
  created_at   timestamptz not null default now(),
  kind         text not null,                          -- role_change, settings_change, price_change, coupon_change, gdpr_erase, tamper_blocked …
  severity     text not null default 'info' check (severity in ('info', 'warn', 'high')),
  actor_id     uuid,                                   -- auth.uid() bzw. null (Server)
  actor_kind   text not null default '',               -- admin | client | translator | server | anon
  target_table text not null default '',
  target_id    text not null default '',
  ip_hash      text not null default '',
  details      jsonb not null default '{}'::jsonb
);
create index if not exists security_audit_logs_created_idx on public.security_audit_logs (created_at desc);
create index if not exists security_audit_logs_kind_idx on public.security_audit_logs (kind, created_at desc);
alter table public.security_audit_logs enable row level security;
revoke all on public.security_audit_logs from anon, authenticated;
grant select on public.security_audit_logs to authenticated;
drop policy if exists security_audit_logs_superadmin on public.security_audit_logs;
create policy security_audit_logs_superadmin on public.security_audit_logs for select to authenticated
  using (public.razom_is_superadmin());

-- Unveränderbar: Ändern/Löschen nur durch die Aufbewahrungsroutine (GUC razom.retention, nur in razom_retention_run)
create or replace function public.security_audit_logs_lock() returns trigger
  language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' and coalesce(current_setting('razom.retention', true), '') = '1' then return old; end if;
  raise exception 'RAZOM: Das Sicherheitsprotokoll kann nicht geändert werden.' using errcode = '42501';
end $$;
drop trigger if exists security_audit_logs_lock on public.security_audit_logs;
create trigger security_audit_logs_lock before update or delete on public.security_audit_logs
  for each row execute function public.security_audit_logs_lock();

create or replace function public.razom_sec_log(p_kind text, p_severity text, p_table text, p_id text, p_details jsonb)
  returns void language plpgsql security definer set search_path = public as $$
declare who text := 'server';
begin
  if auth.uid() is not null then
    who := case when public.razom_is_admin() then 'admin'
                else coalesce((select p.role from public.profiles p where p.id = auth.uid()), 'user') end;
  elsif coalesce(auth.role(), '') = 'anon' then who := 'anon';
  end if;
  insert into public.security_audit_logs (kind, severity, actor_id, actor_kind, target_table, target_id, ip_hash, details)
  values (left(coalesce(p_kind, ''), 60), case when p_severity in ('info', 'warn', 'high') then p_severity else 'info' end,
          auth.uid(), who, left(coalesce(p_table, ''), 60), left(coalesce(p_id, ''), 80),
          public.razom_req_ip_hash(), coalesce(p_details, '{}'::jsonb));
exception when others then
  raise notice 'RAZOM security log: %', sqlerrm;   -- Protokoll darf nie den eigentlichen Vorgang verhindern
end $$;
revoke all on function public.razom_sec_log(text, text, text, text, jsonb) from public, anon, authenticated;
grant execute on function public.razom_sec_log(text, text, text, text, jsonb) to service_role;

-- Für Edge Functions (service_role): fehlgeschlagene Anmeldung, falsche Webhook-Signatur, Rate Limit …
create or replace function public.razom_security_log(p_kind text, p_severity text default 'warn', p_actor uuid default null,
                                                     p_details jsonb default '{}'::jsonb, p_ip_hash text default '')
  returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.security_audit_logs (kind, severity, actor_id, actor_kind, ip_hash, details)
  values (left(coalesce(p_kind, ''), 60), case when p_severity in ('info', 'warn', 'high') then p_severity else 'warn' end,
          p_actor, 'edge', left(coalesce(p_ip_hash, ''), 64),
          case when pg_column_size(coalesce(p_details, '{}'::jsonb)) > 4000 then jsonb_build_object('truncated', true) else coalesce(p_details, '{}'::jsonb) end);
end $$;
revoke all on function public.razom_security_log(text, text, uuid, jsonb, text) from public, anon, authenticated;
grant execute on function public.razom_security_log(text, text, uuid, jsonb, text) to service_role;

-- Allgemeiner Protokoll-Trigger. Argumente: kind, severity, beobachtete Spalten ('*' = alle), 'values' = alt/neu mitschreiben
create or replace function public.razom_sec_audit_trg() returns trigger
  language plpgsql security definer set search_path = public as $$
declare
  o jsonb := case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end;
  n jsonb := case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end;
  cols text[] := string_to_array(coalesce(tg_argv[2], '*'), ',');
  vals boolean := coalesce(tg_argv[3], '') = 'values';
  ch jsonb := '{}'::jsonb; k text; tid text;
begin
  tid := coalesce(n ->> 'id', o ->> 'id', n ->> 'key', o ->> 'key', n ->> 'telegram_id', o ->> 'telegram_id', n ->> 'kind', o ->> 'kind', '');
  if tg_op = 'UPDATE' then
    for k in select jsonb_object_keys(n) loop
      if k in ('updated_at', 'updated_by') then continue; end if;
      if cols <> array['*'] and not (k = any (cols)) then continue; end if;
      if (o -> k) is distinct from (n -> k) then
        ch := ch || jsonb_build_object(k, case when vals then jsonb_build_object('alt', o -> k, 'neu', n -> k) else to_jsonb('geändert'::text) end);
      end if;
    end loop;
    if ch = '{}'::jsonb then return new; end if;
  elsif vals then
    ch := (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(coalesce(n, o)) e
            where (cols = array['*'] or e.key = any (cols)) and e.key not in ('created_at', 'updated_at'));
  end if;
  perform public.razom_sec_log(tg_argv[0], coalesce(tg_argv[1], 'info'), tg_table_name, tid,
                               jsonb_build_object('op', lower(tg_op), 'changes', ch));
  return coalesce(new, old);
end $$;
revoke all on function public.razom_sec_audit_trg() from public, anon, authenticated;

do $$
declare t record;
begin
  for t in select * from (values
      -- Tabelle, Trigger-Name, Ereignisse, kind, severity, Spalten, values
      ('profiles',            'sec82_profiles_priv',  'update', 'role_change',      'high', 'role,is_verified,tax_verified,suspended,is_sworn,sworn_status,pilot_access', 'values'),
      ('profiles',            'sec82_profiles_bank',  'update', 'payout_data_change', 'high', 'tax_number,iban,stripe_account_id', ''),   -- nur Feldnamen, keine Werte
      ('profiles',            'sec82_profiles_del',   'delete', 'profile_deleted',  'high', 'id,role', 'values'),
      ('admin_telegram',      'sec82_admin_tg',       'insert or update or delete', 'admin_binding_change', 'high', '*', 'values'),
      ('admin_bootstrap',     'sec82_admin_boot',     'insert or update or delete', 'admin_binding_change', 'high', 'kind,pinned_tg_id,pinned_at', 'values'),
      ('admin_secrets',       'sec82_admin_secrets',  'insert or update or delete', 'secret_change',   'high', 'key', 'values'),
      ('platform_settings',   'sec82_settings',       'update', 'settings_change',  'warn', '*', 'values'),
      ('price_list',          'sec82_prices',         'insert or update or delete', 'price_change', 'warn', '*', 'values'),
      ('client_tariffs',      'sec82_tariffs',        'insert or update or delete', 'tariff_change', 'warn', '*', 'values'),
      ('client_sub_plans',    'sec82_sub_plans',      'insert or update or delete', 'price_change', 'warn', '*', 'values'),
      ('client_coupons',      'sec82_coupons',        'insert or delete', 'coupon_change', 'info', 'id,client_id,kind,amount_eur,discount_percent,max_uses,expires_at,created_by', 'values'),
      ('client_coupons',      'sec82_coupons_upd',    'update', 'coupon_change',     'info', 'amount_eur,discount_percent,is_used,used_order_id,max_uses,expires_at,client_id', 'values'),
      ('clients',             'sec82_clients_del',    'delete', 'client_deleted',    'high', 'id,profile_id,legacy_crm_id', 'values'),
      ('clients',             'sec82_clients_block',  'update', 'client_blocked',    'warn', 'is_blocked,tariff_key,balance_eur', 'values'),
      ('orders',              'sec82_orders_del',     'delete', 'order_deleted',     'high', 'id,client_id,translator_id,status,payment_status', 'values'),
      ('translator_fee_overrides', 'sec82_fee_overrides', 'insert or update or delete', 'price_change', 'warn', '*', 'values')
    ) as v(tbl, trg, ev, kind, sev, cols, vals)
  loop
    if to_regclass('public.' || t.tbl) is null then continue; end if;
    execute format('drop trigger if exists %I on public.%I', t.trg, t.tbl);
    execute format('create trigger %I after %s on public.%I for each row execute function public.razom_sec_audit_trg(%L, %L, %L, %L)',
                   t.trg, t.ev, t.tbl, t.kind, t.sev, t.cols, t.vals);
  end loop;
end $$;

-- ---------- 2. Rate Limiting in der Datenbank ----------
-- Zähler in rate_limits (Teil 79). Wird die Anfrage abgelehnt, rollt die Transaktion zurück – der Zähler bleibt
-- auf dem Grenzwert stehen, weitere Versuche im selben Fenster werden ebenfalls abgelehnt.
create or replace function public.razom_rate_guard(p_key text, p_limit integer, p_window_s integer, p_msg text default null)
  returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_rate_hit(p_key, p_limit, p_window_s) then
    raise exception '%', coalesce(p_msg, 'Zu viele Anfragen. Bitte später erneut versuchen. / Слишком много запросов, попробуйте позже. / Забагато запитів, спробуйте пізніше. (RAZOM_RATE)')
      using errcode = 'P0429', hint = 'rate_limit';
  end if;
end $$;
revoke all on function public.razom_rate_guard(text, integer, integer, text) from public, anon, authenticated;

create or replace function public.razom_rate_trg() returns trigger
  language plpgsql security definer set search_path = public as $$
declare who text := coalesce(auth.uid()::text, 'ip:' || public.razom_req_ip_hash());
begin
  if public.razom_trusted() or (auth.uid() is not null and public.razom_is_admin()) then return new; end if;
  if auth.uid() is null and coalesce(auth.role(), '') <> 'anon' then return new; end if;   -- Server (service_role, Cron)
  -- tg_argv: Bereich, Grenze je Stunde, Grenze je Tag
  perform public.razom_rate_guard('db:' || tg_argv[0] || ':h:' || who, tg_argv[1]::int, 3600);
  perform public.razom_rate_guard('db:' || tg_argv[0] || ':d:' || who, tg_argv[2]::int, 86400);
  return new;
end $$;
revoke all on function public.razom_rate_trg() from public, anon, authenticated;

do $$
declare t record;
begin
  for t in select * from (values
      ('orders',                  'rate82_orders',      'insert',            'order', 10, 30),
      ('messages',                'rate82_messages',    'insert',            'msg', 120, 600),
      ('offers',                  'rate82_offers',      'insert',            'offer', 30, 150),
      ('withdrawals',             'rate82_withdrawals', 'insert',            'wd', 5, 20),
      ('profile_change_requests', 'rate82_pcr',         'insert',            'pcr', 5, 15),
      ('saved_addresses',         'rate82_addresses',   'insert or update',  'addr', 60, 300),
      ('translator_documents',    'rate82_docs',        'insert',            'doc', 20, 60)
    ) as v(tbl, trg, ev, scope, per_h, per_d)
  loop
    if to_regclass('public.' || t.tbl) is null then continue; end if;
    execute format('drop trigger if exists %I on public.%I', t.trg, t.tbl);
    execute format('create trigger %I before %s on public.%I for each row execute function public.razom_rate_trg(%L, %L, %L)',
                   t.trg, t.ev, t.tbl, t.scope, t.per_h, t.per_d);
  end loop;
end $$;

-- Codes durchprobieren: Promo-Codes und Empfehlungscodes (RAZOM-NNNN) – höchstens 10 Versuche je Stunde
create or replace function public.redeem_promo_code(p_code text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pr public.client_coupons; nid uuid; k text := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not public.razom_rate_hit('db:promo:' || auth.uid()::text, 10, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  if length(k) > 40 then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  select * into pr from public.client_coupons where kind = 'promo' and code = k for update;
  if not found or (pr.expires_at is not null and pr.expires_at < (now() at time zone 'Europe/Berlin')::date) then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if pr.max_uses is not null and pr.uses_count >= pr.max_uses then return jsonb_build_object('ok', false, 'reason', 'exhausted'); end if;
  if exists (select 1 from public.client_coupons where client_id = c.id and parent_id = pr.id) then return jsonb_build_object('ok', false, 'reason', 'already'); end if;
  insert into public.client_coupons (client_id, parent_id, kind, code, title, amount_eur, discount_percent, expires_at, activated_at, created_by)
  values (c.id, pr.id, 'personal', pr.code, pr.title, pr.amount_eur, pr.discount_percent, pr.expires_at, now(), auth.uid()) returning id into nid;
  update public.client_coupons set uses_count = uses_count + 1 where id = pr.id;
  return jsonb_build_object('ok', true, 'id', nid, 'title', pr.title);
end $$;
revoke all on function public.redeem_promo_code(text) from public, anon;
grant execute on function public.redeem_promo_code(text) to authenticated;

create or replace function public.claim_referral(p_code text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me public.profiles; v uuid; c text := upper(trim(coalesce(p_code, '')));
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not public.razom_rate_hit('db:ref:' || auth.uid()::text, 10, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  select * into me from public.profiles where id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'profile'); end if;
  if coalesce(me.referred_by, '') <> '' then return jsonb_build_object('ok', false, 'reason', 'already'); end if;
  if coalesce(me.orders_count, 0) > 0 and me.created_at < now() - interval '1 day' then return jsonb_build_object('ok', false, 'reason', 'too_late'); end if;
  select id into v from public.profiles where referral_code = c and id <> auth.uid();
  if v is null then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set referred_by = v::text, referred_by_code = c where id = auth.uid();
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.claim_referral(text) from public, anon;
grant execute on function public.claim_referral(text) to authenticated;

-- ---------- 3. Geld-Wächter für Aufträge ----------
-- Läuft vor allen anderen Wächtern (Name „orders_a82…“ < „orders_teil…“), damit orders_teil49_fee den Betrag
-- aus dem geprüften agreed_price berechnet. Nur für angemeldete Nutzer ohne Admin-Rechte; Server, Stripe-Webhook,
-- RPCs mit razom.trusted und Admin sind nicht betroffen. Unzulässige Änderungen werden still zurückgesetzt und
-- im Sicherheitsprotokoll vermerkt (kind tamper_blocked) – die übrige Änderung (z. B. Erinnerung) bleibt gültig.
create or replace function public.razom_offer_ok(p_order text, p_parent text, p_tid text, p_price numeric)
  returns boolean language plpgsql stable security definer set search_path = public as $$
declare ok boolean := false;
begin
  if p_tid is null or p_tid = '' or to_regclass('public.offers') is null then return false; end if;
  execute 'select exists (select 1 from public.offers f where f.order_id::text in ($1, $2) and f.translator_id::text = $3
             and ($4 is null or coalesce(nullif(to_jsonb(f) ->> ''price'', '''')::numeric, -1) = $4))'
    into ok using coalesce(p_order, ''), coalesce(p_parent, ''), p_tid, p_price;
  return coalesce(ok, false);
exception when others then return false;
end $$;
revoke all on function public.razom_offer_ok(text, text, text, numeric) from public, anon, authenticated;

-- Preis des (neuesten) Angebots dieses Dolmetschers für den Auftrag bzw. den Team-Hauptauftrag
create or replace function public.razom_offer_price(p_order text, p_parent text, p_tid text)
  returns numeric language plpgsql stable security definer set search_path = public as $$
declare v numeric;
begin
  if p_tid is null or p_tid = '' or to_regclass('public.offers') is null then return null; end if;
  execute 'select nullif(to_jsonb(f) ->> ''price'', '''')::numeric from public.offers f
            where f.order_id::text in ($1, $2) and f.translator_id::text = $3
            order by f.order_id::text = $1 desc, to_jsonb(f) ->> ''created_at'' desc nulls last limit 1'
    into v using coalesce(p_order, ''), coalesce(p_parent, ''), p_tid;
  return v;
exception when others then return null;
end $$;
revoke all on function public.razom_offer_price(text, text, text) from public, anon, authenticated;

create or replace function public.orders_a82_money_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare
  me text := auth.uid()::text;
  n jsonb := to_jsonb(new);
  o jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) else '{}'::jsonb end;
  fix jsonb := '{}'::jsonb;                 -- zurückzusetzende Spalten
  blocked text[] := '{}';
  is_tr boolean; is_cl boolean;
  ps_old text; ps_new text; st_old text; st_new text; price_new numeric; tid_new text; offer_price numeric;
  paid constant text[] := array['escrow_held', 'paid_out', 'invoice_open', 'invoice_paid'];
  cancel constant text[] := array['storniert', 'storno', 'abgesagt', 'zurueckgezogen'];
  k text;
begin
  if me is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;

  -- Spalten, die nur der Server setzt (Paket-Abbuchung → release-payout ohne Stripe-Zahlung)
  foreach k in array array['package_minutes_used', 'package_use', 'invoice_number'] loop
    if n ? k and (n -> k) is distinct from (case when tg_op = 'UPDATE' then o -> k else 'null'::jsonb end)
       and not (tg_op = 'INSERT' and coalesce(n ->> k, '') = '') then
      fix := fix || jsonb_build_object(k, case when tg_op = 'UPDATE' then o -> k else 'null'::jsonb end); blocked := blocked || k;
    end if;
  end loop;

  ps_new := coalesce(n ->> 'payment_status', ''); st_new := coalesce(n ->> 'status', '');
  price_new := nullif(n ->> 'agreed_price', '')::numeric; tid_new := nullif(n ->> 'translator_id', '');

  if tg_op = 'INSERT' then
    is_tr := tid_new = me;
    -- Auftrag für eine fremde Person anlegen: nicht erlaubt (Kunde ist immer man selbst oder leer)
    if coalesce(n ->> 'client_id', '') not in ('', me) then fix := fix || jsonb_build_object('client_id', null); blocked := blocked || 'client_id'::text; end if;
    if ps_new not in ('', 'unpaid') then fix := fix || jsonb_build_object('payment_status', null); blocked := blocked || 'payment_status'::text; end if;
    if n ? 'completion_confirmed_at' and coalesce(n ->> 'completion_confirmed_at', '') <> '' then
      fix := fix || jsonb_build_object('completion_confirmed_at', null); blocked := blocked || 'completion_confirmed_at'::text;
    end if;
    if not is_tr then
      -- Kunde: neuer Auftrag ist offen und ohne Dolmetscher – außer Team-Teilauftrag mit passendem Angebot
      if tid_new is not null and public.razom_offer_ok(n ->> 'id', n ->> 'team_parent_id', tid_new, null) then
        offer_price := public.razom_offer_price(n ->> 'id', n ->> 'team_parent_id', tid_new);
        if offer_price is not null and offer_price is distinct from price_new then fix := fix || jsonb_build_object('agreed_price', offer_price); end if;
      elsif tid_new is not null then
        fix := fix || jsonb_build_object('translator_id', null); blocked := blocked || 'translator_id'::text; tid_new := null;
      end if;
      if st_new not in ('', 'offen') and tid_new is null then fix := fix || jsonb_build_object('status', 'offen'); blocked := blocked || 'status'::text; end if;
    end if;
  else
    is_tr := coalesce(o ->> 'translator_id', '') = me;
    is_cl := coalesce(o ->> 'client_id', '') = me;
    ps_old := coalesce(o ->> 'payment_status', ''); st_old := coalesce(o ->> 'status', '');

    -- Auftrag gehört immer demselben Kunden
    if (n -> 'client_id') is distinct from (o -> 'client_id') then fix := fix || jsonb_build_object('client_id', o -> 'client_id'); blocked := blocked || 'client_id'::text; end if;

    -- Zahlungsstatus: reserviert (escrow_held) und „Rechnung bezahlt“ setzt nur Server/Admin
    if ps_new is distinct from ps_old and not (
         (ps_new = 'paid_out' and ps_old in ('escrow_held', '', 'unpaid', 'invoice_open') and (ps_old = 'escrow_held' or is_tr))
      or (ps_new = 'invoice_open' and ps_old in ('', 'unpaid') and is_tr)
      or (ps_new = 'refunded' and ps_old in ('', 'unpaid', 'escrow_held'))
      or (ps_new in ('', 'unpaid') and ps_old in ('', 'unpaid'))) then
      fix := fix || jsonb_build_object('payment_status', o -> 'payment_status'); blocked := blocked || 'payment_status'::text; ps_new := ps_old;
    end if;

    if is_tr then
      -- Dolmetscher: nur sich selbst zuweisen oder abgeben
      if tid_new is distinct from nullif(o ->> 'translator_id', '') and tid_new is not null and tid_new <> me then
        fix := fix || jsonb_build_object('translator_id', o -> 'translator_id'); blocked := blocked || 'translator_id'::text;
      end if;
    elsif is_cl then
      -- Angebot annehmen: der Betrag kommt IMMER aus dem Angebot (Server), nie aus der App
      if st_old = 'offen' and st_new = 'angenommen' and tid_new is not null and public.razom_offer_ok(o ->> 'id', o ->> 'team_parent_id', tid_new, null) then
        offer_price := public.razom_offer_price(o ->> 'id', o ->> 'team_parent_id', tid_new);
        if offer_price is not null and offer_price is distinct from price_new then
          if price_new is not null then blocked := blocked || 'agreed_price'::text; end if;
          fix := fix || jsonb_build_object('agreed_price', offer_price); price_new := offer_price;
        end if;
      -- Betrag: sonst nur solange der Auftrag offen ist (Budget der Anfrage)
      elsif price_new is distinct from nullif(o ->> 'agreed_price', '')::numeric then
        if not (st_old = 'offen' and st_new = 'offen')
           and not (price_new is null and st_new = 'offen' and ps_old not in (select unnest(paid))) then
          fix := fix || jsonb_build_object('agreed_price', o -> 'agreed_price'); blocked := blocked || 'agreed_price'::text; price_new := nullif(o ->> 'agreed_price', '')::numeric;
        end if;
      end if;
      -- Dolmetscher wählen: nur aus den Angeboten; zurück auf offen (SOS) ohne Dolmetscher
      if tid_new is distinct from nullif(o ->> 'translator_id', '') then
        if not ((tid_new is null and st_new = 'offen' and ps_old not in (select unnest(paid)))
                or (st_old = 'offen' and public.razom_offer_ok(o ->> 'id', o ->> 'team_parent_id', tid_new, null))) then
          fix := fix || jsonb_build_object('translator_id', o -> 'translator_id'); blocked := blocked || 'translator_id'::text; tid_new := nullif(o ->> 'translator_id', '');
        end if;
      end if;
      -- Status: stornieren, Angebot annehmen, Leistung bestätigen (nur bezahlt), SOS zurück auf offen
      if st_new is distinct from st_old and not (
           st_new = any (cancel)
        or (st_new = 'angenommen' and st_old = 'offen' and tid_new is not null and public.razom_offer_ok(o ->> 'id', o ->> 'team_parent_id', tid_new, null))
        or (st_new = 'offen' and st_old = 'angenommen' and ps_old not in (select unnest(paid)))
        or (st_new in ('bezahlt', 'abgeschlossen') and st_old in ('angenommen', 'bezahlt', 'abgeschlossen') and (ps_old = any (paid) or ps_new = 'paid_out'))
        or (st_new = 'abgeschlossen' and st_old in ('angenommen', 'bezahlt') and coalesce(price_new, 0) = 0)) then
        fix := fix || jsonb_build_object('status', o -> 'status'); blocked := blocked || 'status'::text;
      end if;
    end if;
  end if;

  if fix <> '{}'::jsonb then
    new := jsonb_populate_record(new, fix);
    perform public.razom_sec_log('tamper_blocked', 'high', 'orders', coalesce(n ->> 'id', ''),
      jsonb_build_object('op', lower(tg_op), 'fields', to_jsonb(blocked), 'role', case when is_tr then 'translator' else 'client' end));
  end if;
  return new;
end $$;
revoke all on function public.orders_a82_money_guard() from public, anon, authenticated;
do $$ begin
  if to_regclass('public.orders') is not null then
    drop trigger if exists orders_a82_money_guard on public.orders;
    create trigger orders_a82_money_guard before insert or update on public.orders for each row execute function public.orders_a82_money_guard();
  end if;
end $$;

-- Rollen-/Rechte-Versuch am eigenen Profil protokollieren (der Wächter aus Teil 48/75 setzt bereits zurück)
create or replace function public.profiles_a82_escalation_log() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'UPDATE' and (new.role is distinct from old.role or coalesce(new.is_verified, false) <> coalesce(old.is_verified, false)) then
    perform public.razom_sec_log('privilege_escalation_attempt', 'high', 'profiles', new.id::text,
      jsonb_build_object('role_wanted', new.role, 'verify_wanted', new.is_verified));
  elsif tg_op = 'INSERT' and coalesce(new.role, 'client') not in ('client', 'translator') then
    perform public.razom_sec_log('privilege_escalation_attempt', 'high', 'profiles', new.id::text, jsonb_build_object('role_wanted', new.role));
  end if;
  return new;
end $$;
revoke all on function public.profiles_a82_escalation_log() from public, anon, authenticated;
drop trigger if exists profiles_a82_escalation_log on public.profiles;
create trigger profiles_a82_escalation_log before insert or update on public.profiles
  for each row execute function public.profiles_a82_escalation_log();

-- ---------- 4. Geburtstagsgutschein: Missbrauchsschutz ----------
alter table public.clients add column if not exists birth_date_set_at timestamptz;
create or replace function public.clients_a82_birth_stamp() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.birth_date is not null and (tg_op = 'INSERT' or old.birth_date is distinct from new.birth_date) then
    -- vom Kunden selbst eingetragen → Zeitstempel; vom Admin/Import → gilt sofort
    new.birth_date_set_at := case when auth.uid() is not null and not public.razom_is_admin() and not public.razom_trusted() then now() else null end;
  end if;
  return new;
end $$;
revoke all on function public.clients_a82_birth_stamp() from public, anon, authenticated;
drop trigger if exists clients_a82_birth_stamp on public.clients;
create trigger clients_a82_birth_stamp before insert or update of birth_date on public.clients
  for each row execute function public.clients_a82_birth_stamp();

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
      if c.birth_date_set_at is not null and c.birth_date_set_at > now() - interval '30 days' then
        n_skip := n_skip + 1;
        perform public.razom_sec_log('birthday_coupon_skipped', 'warn', 'clients', c.id::text, jsonb_build_object('reason', 'birth_date_recent'));
        continue;
      end if;
      insert into public.client_coupons (client_id, kind, title, amount_eur, expires_at, created_by)
      values (c.id, 'birthday', 'Geburtstagsgutschein', amt, d + days, null);
      perform set_config('razom.sync', '1', true);
      update public.clients set birthday_coupon_year = y where id = c.id;
      perform set_config('razom.sync', '', true);
      res := res || jsonb_build_array(jsonb_build_object('id', c.profile_id, 'client_id', c.id, 'name', c.first_name, 'amount', amt, 'until', d + days));
    end loop;
  end if;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('date', d, 'granted', res, 'expired', n_exp, 'skipped_recent', n_skip);
end $$;
revoke all on function public.razom_birthday_run() from public, anon, authenticated;
grant execute on function public.razom_birthday_run() to service_role;

-- ---------- 5. DSGVO: Auskunft und Datenübertragbarkeit (Art. 15, 20) ----------
alter table public.profiles add column if not exists erased_at timestamptz;
alter table public.clients add column if not exists erased_at timestamptz;

-- Zeilen einer Tabelle als JSON-Liste (fehlt Tabelle/Spalte → leere Liste), ohne die genannten Spalten
create or replace function public.razom_rows(p_table text, p_where text, p_arg text, p_drop text[] default '{}')
  returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if to_regclass('public.' || p_table) is null then return '[]'::jsonb; end if;
  execute format('select coalesce(jsonb_agg(to_jsonb(t) - $2), ''[]''::jsonb) from (select * from public.%I where %s limit 5000) t', p_table, p_where)
    into r using p_arg, p_drop;
  return coalesce(r, '[]'::jsonb);
exception when undefined_column or undefined_function then return '[]'::jsonb;
end $$;
revoke all on function public.razom_rows(text, text, text, text[]) from public, anon, authenticated;

create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); s text; cid uuid; tg bigint;
  prof jsonb; card jsonb; ords jsonb; msgs jsonb; files jsonb := '[]'::jsonb; res jsonb; sm jsonb;
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not public.razom_rate_hit('db:export:' || me::text, 5, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  s := me::text;
  select id into cid from public.clients where profile_id = me;
  select telegram_id into tg from public.telegram_links where user_id = me;
  prof := (select to_jsonb(p) - 'avatar_base64' from public.profiles p where p.id = me);
  card := (select to_jsonb(c) - array['admin_note', 'appsheet_hash', 'appsheet_at'] from public.clients c where c.id = cid);
  ords := public.razom_rows('orders', 'client_id::text = $1', s,
            array['pay_token', 'translator_data', 'source_doc_base64', 'translated_doc_base64', 'stripe_session_id', 'appsheet_at']);
  msgs := public.razom_rows('messages', 'order_id::text in (select id::text from public.orders where client_id::text = $1)', s);
  if to_regclass('storage.objects') is not null then
    begin
      select coalesce(jsonb_agg(jsonb_build_object('bucket', bucket_id, 'path', name, 'created_at', created_at)), '[]'::jsonb) into files
        from storage.objects where (storage.foldername(name))[1] = s;
    exception when others then files := '[]'::jsonb;
    end;
  end if;
  res := jsonb_build_object(
    'profile', prof,
    'telegram', (select to_jsonb(l) from public.telegram_links l where l.user_id = me),
    'client_card', card,
    'orders', ords,
    'messages', msgs,
    'coupons', case when cid is null then '[]'::jsonb else public.razom_rows('client_coupons', 'client_id::text = $1', cid::text, array['created_by']) end,
    'balance_log', public.razom_rows('client_balance_log', 'profile_id::text = $1', s, array['created_by']),
    'usage_logs', case when cid is null then '[]'::jsonb else public.razom_rows('client_usage_logs', 'client_id::text = $1', cid::text, array['created_by']) end,
    'change_requests', public.razom_rows('profile_change_requests', 'profile_id::text = $1', s, array['admin_msgs', 'decided_by']),
    'reminders_sent', public.razom_rows('order_reminders', 'recipient = $1', s),
    'withdrawals', public.razom_rows('withdrawals', 'user_id::text = $1', s),
    'invoices', public.razom_rows('invoices', 'buyer_id::text = $1', s, array['render', 'app_meta', 'prev_sha256', 'chain_sha256', 'content_sha256']),
    'hour_packages', public.razom_rows('hour_packages', 'owner_id::text = $1', s),
    'files', files);
  sm := jsonb_build_object(
    'de', 'Auskunft nach Art. 15 DSGVO und Datenkopie nach Art. 20 DSGVO. Enthalten: Profil, Kundenkarte, '
          || jsonb_array_length(ords) || ' Aufträge, ' || jsonb_array_length(msgs) || ' Nachrichten, '
          || jsonb_array_length(res -> 'coupons') || ' Gutscheine, ' || jsonb_array_length(res -> 'invoices') || ' Rechnungen, '
          || jsonb_array_length(files) || ' Dateien (Pfade). Zwecke: Vermittlung und Durchführung von Dolmetscheraufträgen '
          || '(Art. 6 Abs. 1 lit. b), gesetzliche Aufbewahrung von Rechnungen (lit. c, § 147 AO), Sicherheit (lit. f). '
          || 'Empfänger: zugewiesene Dolmetscher (nur ihre Aufträge), Supabase (Frankfurt), Stripe (Zahlungen), Telegram (Login/Benachrichtigungen). '
          || 'Löschung jederzeit: „Meine Daten löschen“ in der App oder info@razomhilfe.de.',
    'ru', 'Копия ваших данных (ст. 15 и 20 DSGVO): профиль, карточка клиента, заявки, сообщения, купоны, счета и файлы.',
    'ua', 'Копія ваших даних (ст. 15 і 20 DSGVO): профіль, картка клієнта, заявки, повідомлення, купони, рахунки та файли.',
    'counts', jsonb_build_object('orders', jsonb_array_length(ords), 'messages', jsonb_array_length(msgs),
                                 'coupons', jsonb_array_length(res -> 'coupons'), 'invoices', jsonb_array_length(res -> 'invoices'),
                                 'files', jsonb_array_length(files)));
  perform public.razom_sec_log('gdpr_export', 'info', 'profiles', s, sm -> 'counts');
  return jsonb_build_object('ok', true, 'format', 'razom-dsgvo-export/1',
    'generated_at', now(), 'controller', jsonb_build_object('name', 'Razom Hilfe, Inh. Mykola Fedorinskyi',
      'address', 'Solitudestraße 59, 71638 Ludwigsburg', 'email', 'info@razomhilfe.de'),
    'summary', sm, 'data', res);
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;

-- ---------- 6. DSGVO: Löschung auf Wunsch des Kunden (Art. 17) ----------
-- Löscht bzw. anonymisiert alle personenbezogenen Daten des angemeldeten Kontos. Bleibt erhalten (Art. 17 Abs. 3 lit. b/e):
--   * Rechnungen (invoices, invoice_lines …) unverändert – § 147 AO, § 14b UStG (8/10 Jahre);
--   * Betrags-/Steuerfelder der Aufträge (ohne Name, Telefon, Adresse, Beschreibung) – Buchungsbelege;
--   * Widerrufserklärungen (§ 356a BGB, Nachweis) und das Sicherheitsprotokoll (nur pseudonyme ID).
-- Dateien im Storage löscht die App vorher über die Storage-API (eigener Ordner); verbleibende Pfade
-- werden zurückgegeben und von der nächtlichen Aufbewahrungsroutine entfernt.
-- Spalten einer Zeile leeren: NULL, bei NOT-NULL-Textspalten '' (fehlende Spalten werden übersprungen)
create or replace function public.razom_wipe_cols(p_table text, p_id_col text, p_id text, p_cols text[])
  returns void language plpgsql security definer set search_path = public as $$
declare r record; setl text := '';
begin
  for r in select column_name, is_nullable, data_type, is_generated from information_schema.columns
            where table_schema = 'public' and table_name = p_table and column_name = any (p_cols) loop
    if r.is_generated = 'ALWAYS' then continue; end if;
    if r.is_nullable = 'YES' then setl := setl || format('%I = null, ', r.column_name);
    elsif r.data_type in ('text', 'character varying') then setl := setl || format('%I = '''', ', r.column_name);
    end if;
  end loop;
  if setl = '' then return; end if;
  execute format('update public.%I set %s where %I::text = $1', p_table, left(setl, length(setl) - 2), p_id_col) using p_id;
end $$;
revoke all on function public.razom_wipe_cols(text, text, text, text[]) from public, anon, authenticated;

create or replace function public.razom_erase_profile(p_uid uuid, p_reason text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  s text := p_uid::text; cid uuid; tg bigint; n_buyer integer := 0; n_refs integer := 0; n_ord integer := 0; n_msg integer := 0; n_inv integer := 0; n_cpn integer := 0;
  wipe text[] := array['client_name', 'client_email', 'client_phone', 'contact_phone', 'event_address', 'address', 'description', 'notes',
                       'delivery_address', 'case_number', 'cost_center', 'review_text', 'ai_transcript', 'source_doc_base64', 'source_doc_name',
                       'event_title', 'cancel_note', 'dispute_note', 'translator_data'];
  setl text := ''; c text; files jsonb := '[]'::jsonb; r record; auth_deleted boolean := false;
begin
  if p_uid is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if exists (select 1 from public.profiles where id = p_uid and role = 'admin') or exists (select 1 from public.admin_telegram where profile_id = p_uid) then
    return jsonb_build_object('ok', false, 'reason', 'admin_profile');
  end if;
  perform set_config('razom.trusted', '1', true);
  perform set_config('razom.sync', '1', true);
  select id into cid from public.clients where profile_id = p_uid;
  select telegram_id into tg from public.telegram_links where user_id = p_uid;

  -- Aufträge: offene künftige Termine stornieren, Personendaten leeren, Beträge bleiben
  if to_regclass('public.orders') is not null then
    for r in select column_name, is_nullable, data_type from information_schema.columns
              where table_schema = 'public' and table_name = 'orders' and column_name = any (wipe) and is_generated <> 'ALWAYS' loop
      if r.is_nullable = 'YES' then setl := setl || format('%I = null, ', r.column_name);
      elsif r.data_type in ('text', 'character varying') then setl := setl || format('%I = '''', ', r.column_name);
      end if;
    end loop;
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'orders' and column_name = 'estimate_breakdown') then
      setl := setl || 'estimate_breakdown = case when estimate_breakdown is null then null else (estimate_breakdown::jsonb - ''files'' - ''address'' - ''summary'')::jsonb end, ';
    end if;
    execute format('update public.orders set %s status = case when status in (''offen'', ''angenommen'') and coalesce(payment_status, '''') not in (''escrow_held'', ''paid_out'', ''invoice_open'', ''invoice_paid'') then ''storniert'' else status end where client_id::text = $1',
                   setl) using s;
    get diagnostics n_ord = row_count;
  end if;
  -- Nachrichten des Kunden: Inhalt entfernen
  if to_regclass('public.messages') is not null then
    for c in select column_name from information_schema.columns where table_schema = 'public' and table_name = 'messages' and column_name in ('content', 'text') loop
      execute format('update public.messages set %I = ''[gelöscht / deleted]'' where sender_id::text = $1', c) using s;
      get diagnostics n_msg = row_count;
    end loop;
  end if;
  -- Gutscheine: unbenutzte löschen, benutzte (Beleg zum Auftrag) bleiben ohne Personendaten
  if cid is not null then
    delete from public.client_coupons where client_id = cid and not coalesce(is_used, false);
    get diagnostics n_cpn = row_count;
    delete from public.client_admin_notes where profile_id = p_uid;
    perform public.razom_wipe_cols('clients', 'id', cid::text, array['phone', 'email', 'telegram_username', 'street', 'house_number',
      'postal_code', 'city', 'birth_date', 'birth_date_set_at', 'extra_contacts', 'admin_note', 'referred_by_name', 'legacy_crm_id', 'appsheet_hash']);
    update public.clients set full_name = 'Gelöscht', gdpr_consent = false, gdpr_consent_source = '', is_blocked = true,
           sub_status = case when sub_status = 'active' then 'canceled' else sub_status end, erased_at = now()
     where id = cid;
  end if;
  delete from public.profile_change_requests where profile_id = p_uid;
  delete from public.order_reminders where recipient = s;
  delete from public.rate_limits where k like '%' || s || '%';
  if tg is not null then
    delete from public.tg_web_logins where telegram_id = tg;
    if to_regclass('public.bot_ai_chats') is not null then execute 'delete from public.bot_ai_chats where telegram_id = $1' using tg; end if;
  end if;
  delete from public.telegram_links where user_id = p_uid;
  -- Rechnungen an diese Person? Dann bleibt der (anonymisierte) Profil-Datensatz als Bezug bestehen
  for r in select cl.relname as tbl, a.attname as col from pg_constraint k
             join pg_class cl on cl.oid = k.conrelid join pg_namespace ns on ns.oid = cl.relnamespace and ns.nspname = 'public'
             join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
            where k.contype = 'f' and array_length(k.conkey, 1) = 1 and k.confrelid in ('public.profiles'::regclass, 'auth.users'::regclass)
              and cl.relname like '%invoice%' loop
    execute format('select count(*) from public.%I where %I = $1', r.tbl, r.col) into c using p_uid;
    n_inv := n_inv + c::int;
  end loop;
  -- Rechnungen, in denen die Person Käufer ist (kein Fremdschlüssel): bleiben unverändert, nur gezählt
  if to_regclass('public.invoices') is not null then
    begin execute 'select count(*) from public.invoices where buyer_id::text = $1' into c using s; n_buyer := c::int;
    exception when undefined_column then n_buyer := 0; end;
  end if;
  perform public.razom_wipe_cols('profiles', 'id', s, array['email', 'phone', 'address', 'city', 'postal_code', 'avatar_base64', 'birth_date',
    'iban', 'telegram_id', 'telegram_username', 'company_name', 'bio_de', 'bio_ua', 'bio_ru', 'street', 'house_number', 'billing_address',
    'contact_phone', 'referral_code', 'admin_note', 'stripe_customer_id', 'bic', 'account_holder', 'tax_number', 'vat_id']);
  update public.profiles set full_name = 'Gelöscht', gdpr_consent = false, erased_at = now() where id = p_uid;
  if cid is not null then update public.clients set profile_id = case when n_inv = 0 then null else profile_id end where id = cid; end if;
  if to_regclass('storage.objects') is not null then
    begin select coalesce(jsonb_agg(name), '[]'::jsonb) into files from storage.objects where (storage.foldername(name))[1] = s;
    exception when others then files := '[]'::jsonb; end;
  end if;
  perform public.razom_sec_log('gdpr_erase', 'high', 'profiles', s,
    jsonb_build_object('reason', left(coalesce(p_reason, ''), 40), 'orders', n_ord, 'messages', n_msg, 'coupons_deleted', n_cpn,
                       'invoices_kept', n_inv + n_buyer, 'files_left', jsonb_array_length(files)));
  -- Anmeldekonto: ohne Rechnungsbezug vollständig löschen (Profil folgt per Fremdschlüssel bzw. explizit), sonst sperren
  -- Aufträge behalten ihren Bezug (Buchungsbelege): Gibt es welche, bleibt das anonymisierte Profil bestehen –
  -- sonst könnte ein Fremdschlüssel mit ON DELETE CASCADE die Belege mitlöschen.
  if to_regclass('public.orders') is not null then
    execute 'select count(*) from public.orders where client_id::text = $1 or translator_id::text = $1' into c using s;
    n_refs := c::int;
  end if;
  if n_inv = 0 and n_refs = 0 then
    begin
      delete from public.profiles where id = p_uid;
      execute 'delete from auth.users where id = $1' using p_uid;
      auth_deleted := true;
    exception when others then raise notice 'RAZOM erase auth.users: %', sqlerrm;
    end;
  end if;
  if not auth_deleted then
    begin
      execute 'update auth.users set email = null, phone = null, raw_user_meta_data = ''{}''::jsonb, banned_until = ''infinity'' where id = $1' using p_uid;
    exception when others then raise notice 'RAZOM erase auth.users (sperren): %', sqlerrm;
    end;
  end if;
  perform set_config('razom.sync', '', true);
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'orders_anonymised', n_ord, 'messages_cleared', n_msg, 'invoices_kept', n_inv + n_buyer,
                            'account_deleted', auth_deleted, 'files', files);
end $$;
revoke all on function public.razom_erase_profile(uuid, text) from public, anon, authenticated;
grant execute on function public.razom_erase_profile(uuid, text) to service_role;

create or replace function public.razom_my_account_erase(p_confirm text) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if upper(btrim(coalesce(p_confirm, ''))) not in ('LÖSCHEN', 'LOESCHEN', 'DELETE', 'УДАЛИТЬ', 'ВИДАЛИТИ') then
    return jsonb_build_object('ok', false, 'reason', 'confirm');
  end if;
  if not public.razom_rate_hit('db:erase:' || auth.uid()::text, 3, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  return public.razom_erase_profile(auth.uid(), 'self');
end $$;
revoke all on function public.razom_my_account_erase(text) from public, anon;
grant execute on function public.razom_my_account_erase(text) to authenticated;

-- Admin: Löschung im Auftrag des Kunden (z. B. Anfrage per E-Mail)
create or replace function public.razom_admin_erase(p_profile uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_profile = auth.uid() then return jsonb_build_object('ok', false, 'reason', 'self'); end if;
  return public.razom_erase_profile(p_profile, 'admin');
end $$;
revoke all on function public.razom_admin_erase(uuid) from public, anon;
grant execute on function public.razom_admin_erase(uuid) to authenticated;

-- ---------- 7. Aufbewahrung: abgelaufene Daten löschen (Art. 5 Abs. 1 lit. e DSGVO) ----------
-- Fristen: Rate-Limit-Zähler, Web-Logins 1 Tag; Bot-KI-Chats 1 Tag; Telegram-Bridge-Logs 90 Tage; Erinnerungsprotokoll 180 Tage;
-- erledigte Änderungsanträge 1 Jahr; Sicherheitsprotokoll und App-Protokoll (audit_logs) 1 Jahr.
-- Anhänge (Storage order-files) 180 Tage: werden hier nur aufgelistet; telegram-bot ?cron=retention löscht sie über die Storage-API.
create or replace function public.razom_retention_run() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare res jsonb := '{}'::jsonb; n integer; files jsonb := '[]'::jsonb;
  procedure_ok boolean := auth.uid() is null or public.razom_is_admin();
begin
  if not procedure_ok then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  delete from public.rate_limits where win < now() - interval '1 day'; get diagnostics n = row_count; res := res || jsonb_build_object('rate_limits', n);
  delete from public.tg_web_logins where created_at < now() - interval '1 day'; get diagnostics n = row_count; res := res || jsonb_build_object('tg_web_logins', n);
  if to_regclass('public.bot_ai_chats') is not null then
    execute 'delete from public.bot_ai_chats where updated_at < now() - interval ''1 day'''; get diagnostics n = row_count; res := res || jsonb_build_object('bot_ai_chats', n);
  end if;
  if to_regclass('public.telegram_bridge_logs') is not null then
    begin execute 'delete from public.telegram_bridge_logs where created_at < now() - interval ''90 days'''; get diagnostics n = row_count; res := res || jsonb_build_object('telegram_bridge_logs', n);
    exception when undefined_column then null; end;
  end if;
  if to_regclass('public.audit_logs') is not null then
    begin execute 'delete from public.audit_logs where created_at < now() - interval ''365 days'''; get diagnostics n = row_count; res := res || jsonb_build_object('audit_logs', n);
    exception when undefined_column then null; end;
  end if;
  delete from public.order_reminders where sent_at < now() - interval '180 days'; get diagnostics n = row_count; res := res || jsonb_build_object('order_reminders', n);
  delete from public.profile_change_requests where status <> 'pending' and coalesce(decided_at, created_at) < now() - interval '365 days';
  get diagnostics n = row_count; res := res || jsonb_build_object('profile_change_requests', n);
  if to_regclass('public.group_requests') is not null then
    delete from public.group_requests where created_at < now() - interval '30 days'; get diagnostics n = row_count; res := res || jsonb_build_object('group_requests', n);
  end if;
  perform set_config('razom.retention', '1', true);
  delete from public.security_audit_logs where created_at < now() - interval '365 days'; get diagnostics n = row_count; res := res || jsonb_build_object('security_audit_logs', n);
  perform set_config('razom.retention', '', true);
  if to_regclass('storage.objects') is not null then
    begin
    select coalesce(jsonb_agg(jsonb_build_object('bucket', bucket_id, 'name', name)), '[]'::jsonb) into files
      from (select bucket_id, name from storage.objects where bucket_id = 'order-files' and created_at < now() - interval '180 days' limit 500) x;
    -- Dateien gelöschter Konten (kein Profil mehr zum Ordner)
    files := files || coalesce((select jsonb_agg(jsonb_build_object('bucket', bucket_id, 'name', name)) from (
      select o.bucket_id, o.name from storage.objects o
       where o.bucket_id = 'order-files'
         and not exists (select 1 from public.profiles p where p.id::text = (storage.foldername(o.name))[1] and p.erased_at is null)
       limit 500) y), '[]'::jsonb);
    exception when others then files := '[]'::jsonb;
    end;
  end if;
  perform public.razom_sec_log('retention_run', 'info', '', '', res || jsonb_build_object('files_listed', jsonb_array_length(files)));
  return jsonb_build_object('ok', true, 'deleted', res, 'storage', files);
end $$;
revoke all on function public.razom_retention_run() from public, anon;
grant execute on function public.razom_retention_run() to authenticated, service_role;

-- Zeitplan: über telegram-bot ?cron=retention (Datenbank + Storage-Dateien); ohne pg_net nur der Datenbank-Teil
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'razom-retention';
    if exists (select 1 from pg_extension where extname = 'pg_net') then
      perform cron.schedule('razom-retention', '15 3 * * *', $job$
        select net.http_post(
          url := c.url || '?cron=retention',
          headers := jsonb_build_object('Content-Type', 'application/json', 'x-razom-cron', c.secret),
          body := '{}'::jsonb)
        from public.razom_cron_cfg c where c.id = 1 and coalesce(c.url, '') like 'https://%';
      $job$);
    else
      perform cron.schedule('razom-retention', '15 3 * * *', $job$ select public.razom_retention_run(); $job$);
    end if;
  end if;
exception when others then raise notice 'RAZOM Teil 82: pg_cron (%).', sqlerrm;
end $$;
-- Prüfen: select jobname, schedule, active from cron.job where jobname = 'razom-retention';

-- ---------- 8. Sicherung für den Admin (Backup-Export) ----------
-- Vollständige strukturierte Kopie der Geschäftsdaten (ohne Geheimnisse, Zahlungs-Tokens, große Base64-Dateien).
-- Die App verschlüsselt die Datei sofort im Browser (AES-GCM, Schlüssel aus Passwort, PBKDF2) – auf dem Server
-- bleibt keine Kopie. Höchstens 10 Sicherungen je Tag, jede wird im Sicherheitsprotokoll vermerkt.
create or replace function public.razom_admin_backup() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare res jsonb; cnt jsonb := '{}'::jsonb; k text;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if not public.razom_rate_hit('db:backup:' || auth.uid()::text, 10, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  res := jsonb_build_object(
    'clients', public.razom_rows('clients', 'true', ''),
    'profiles', public.razom_rows('profiles', 'true', '', array['avatar_base64', 'iban']),
    'orders', public.razom_rows('orders', 'true', '', array['pay_token', 'source_doc_base64', 'translated_doc_base64', 'translator_data']),
    'saved_addresses', public.razom_rows('saved_addresses', 'true', ''),
    'client_coupons', public.razom_rows('client_coupons', 'true', ''),
    'client_tariffs', public.razom_rows('client_tariffs', 'true', ''),
    'client_usage_logs', public.razom_rows('client_usage_logs', 'true', ''),
    'client_balance_log', public.razom_rows('client_balance_log', 'true', ''),
    'client_admin_notes', public.razom_rows('client_admin_notes', 'true', ''),
    'price_list', public.razom_rows('price_list', 'true', ''),
    'client_sub_plans', public.razom_rows('client_sub_plans', 'true', ''),
    'platform_settings', public.razom_rows('platform_settings', 'true', ''),
    'withdrawals', public.razom_rows('withdrawals', 'true', ''),
    'invoices', public.razom_rows('invoices', 'true', '', array['render']));
  for k in select jsonb_object_keys(res) loop cnt := cnt || jsonb_build_object(k, jsonb_array_length(res -> k)); end loop;
  perform public.razom_sec_log('backup_export', 'high', '', '', cnt);
  return jsonb_build_object('ok', true, 'format', 'razom-backup/1', 'generated_at', now(), 'counts', cnt, 'data', res);
end $$;
revoke all on function public.razom_admin_backup() from public, anon;
grant execute on function public.razom_admin_backup() to authenticated;

-- Sicherheitsprotokoll für die Admin-Ansicht (nur Super-Admin)
create or replace function public.razom_security_log_list(p_limit integer default 200, p_kind text default null) returns jsonb
  language sql stable security definer set search_path = public as $$
  select case when not public.razom_is_superadmin() then jsonb_build_object('ok', false, 'reason', 'superadmin')
    else jsonb_build_object('ok', true, 'rows', coalesce((select jsonb_agg(to_jsonb(l) order by l.created_at desc) from (
      select * from public.security_audit_logs where p_kind is null or kind = p_kind
       order by created_at desc limit least(greatest(coalesce(p_limit, 200), 1), 1000)) l), '[]'::jsonb)) end;
$$;
revoke all on function public.razom_security_log_list(integer, text) from public, anon;
grant execute on function public.razom_security_log_list(integer, text) to authenticated;

-- ---------- 9. Prüfbericht (Selbsttest) ----------
create or replace function public.razom_security_selfcheck() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  allow_fn text[] := array['pilot_status', 'pilot_invite_check', 'razom_pilot_ok', 'razom_pilot_on', 'razom_tr_public', 'razom_doc_shared',
                           'razom_is_admin', 'razom_public_translators'];
  allow_read text[] := array['platform_settings', 'price_list', 'ai_faq', 'client_sub_plans', 'translator_documents'];
  r jsonb := '{}'::jsonb;
begin
  if not (auth.uid() is null or public.razom_is_admin()) then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  r := r || jsonb_build_object('tables_without_rls', coalesce((select jsonb_agg(c.relname order by c.relname) from pg_class c join pg_namespace s on s.oid = c.relnamespace
          where s.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity), '[]'::jsonb));
  r := r || jsonb_build_object('anon_write', coalesce((select jsonb_agg(c.relname order by c.relname) from pg_class c join pg_namespace s on s.oid = c.relnamespace
          where s.nspname = 'public' and c.relkind in ('r', 'p', 'v') and c.relname <> 'withdrawals'
            and (has_table_privilege('anon', c.oid, 'INSERT') or has_table_privilege('anon', c.oid, 'UPDATE') or has_table_privilege('anon', c.oid, 'DELETE'))), '[]'::jsonb));
  r := r || jsonb_build_object('anon_read_unexpected', coalesce((select jsonb_agg(c.relname order by c.relname) from pg_class c join pg_namespace s on s.oid = c.relnamespace
          where s.nspname = 'public' and c.relkind in ('r', 'p', 'v', 'm') and has_table_privilege('anon', c.oid, 'SELECT')
            and not (c.relname = any (allow_read))), '[]'::jsonb));
  r := r || jsonb_build_object('anon_functions_unexpected', coalesce((select jsonb_agg(distinct p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.prokind = 'f' and p.prorettype <> 'trigger'::regtype
            and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
            and has_function_privilege('anon', p.oid, 'EXECUTE') and not (p.proname = any (allow_fn))), '[]'::jsonb));
  r := r || jsonb_build_object('definer_without_search_path', coalesce((select jsonb_agg(p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
          where n.nspname = 'public' and p.prosecdef and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')), '[]'::jsonb));
  r := r || jsonb_build_object('open_policies', coalesce((select jsonb_agg(tablename || '.' || policyname) from pg_policies
          where schemaname = 'public' and roles && array['public', 'anon']::name[] and cmd <> 'SELECT'
            and (coalesce(qual, '') = 'true' or coalesce(with_check, '') = 'true') and tablename || '.' || policyname <> 'withdrawals.withdrawals_insert'), '[]'::jsonb));
  r := r || jsonb_build_object('public_buckets', case when to_regclass('storage.buckets') is null then '[]'::jsonb
          else coalesce((select jsonb_agg(id) from storage.buckets where public), '[]'::jsonb) end);
  r := r || jsonb_build_object('admins', (select count(*) from public.profiles where role = 'admin'),
          'superadmin_pinned', exists (select 1 from public.admin_bootstrap where pinned_tg_id is not null),
          'security_events_24h', (select count(*) from public.security_audit_logs where created_at > now() - interval '1 day'),
          'tamper_blocked_7d', (select count(*) from public.security_audit_logs where kind = 'tamper_blocked' and created_at > now() - interval '7 days'));
  return jsonb_build_object('ok', (r -> 'tables_without_rls') = '[]'::jsonb and (r -> 'anon_write') = '[]'::jsonb
                                  and (r -> 'open_policies') = '[]'::jsonb and (r -> 'public_buckets') = '[]'::jsonb
                                  and (r -> 'definer_without_search_path') = '[]'::jsonb,
                            'checked_at', now(), 'report', r);
end $$;
revoke all on function public.razom_security_selfcheck() from public, anon;
grant execute on function public.razom_security_selfcheck() to authenticated, service_role;

-- Ergebnis des Selbsttests im Log der GitHub Action (nur Strukturdaten)
do $$ declare j jsonb; begin
  j := public.razom_security_selfcheck();
  raise notice 'RAZOM-AUDIT Teil 82 Selbsttest: %', j;
exception when others then raise notice 'RAZOM-AUDIT Teil 82 Selbsttest nicht möglich: %', sqlerrm;
end $$;
