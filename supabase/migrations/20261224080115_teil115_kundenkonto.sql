-- =====================================================================================
-- RAZOM · Teil 115: Kundenkonto – Guthaben und Euro-Gutscheine in einem Kontostand mit Verlauf
--   client_coupons.spent_eur:  ein Euro-Gutschein kann in Teilen verbraucht werden (Rest bleibt auf dem Konto).
--   client_coupons.expired_at: Verfall als Buchung (razom_coupons_expire, stündlich).
--   client_balance_log:        jede Bewegung eines Euro-Gutscheins (Geschenk, Geburtstag, Code, Abzug, Storno, Verfall).
--   crm_order_credit:          Admin bucht für einen Auftrag vom Kundenkonto ab (p_dry = nur Höchstbetrag ansehen).
--   platform_settings.credit_max_percent: höchstens so viel Prozent eines Auftrags dürfen Geschenke/Gutscheine decken.
--                              100 = keine Grenze (Standard, damit der Geburtstagsgutschein einen Termin ganz decken kann).
--                              Eigenes Geld des Kunden (Überzahlung) ist davon nie betroffen.
-- Keine neue Tabelle → keine neuen RLS-Politiken nötig. Mehrfach ausführbar (idempotent).
-- =====================================================================================
alter table public.client_coupons add column if not exists spent_eur numeric(10, 2) not null default 0;
alter table public.client_coupons add column if not exists expired_at timestamptz;
do $$ begin
  alter table public.client_coupons add constraint client_coupons_spent_chk check (spent_eur >= 0 and spent_eur <= amount_eur);
exception when duplicate_object then null; end $$;
alter table public.orders add column if not exists credit_parts jsonb not null default '[]'::jsonb;   -- [{"c": Gutschein-ID, "eur": Betrag}]
alter table public.platform_settings add column if not exists credit_max_percent integer not null default 100;
do $$ begin
  alter table public.platform_settings add constraint platform_settings_credit_max_chk check (credit_max_percent between 1 and 100);
exception when duplicate_object then null; end $$;

alter table public.client_balance_log add column if not exists coupon_id uuid;
create index if not exists client_balance_log_coupon on public.client_balance_log (coupon_id) where coupon_id is not null;
alter table public.client_balance_log drop constraint if exists client_balance_log_kind_check;
alter table public.client_balance_log add constraint client_balance_log_kind_check
  check (kind in ('admin', 'order_credit', 'order_refund', 'birthday', 'birthday_expired', 'referral', 'system', 'crm_transfer', 'gift', 'promo', 'coupon', 'coupon_expired'));

-- ---------- 1. Bestand nachtragen (jeder Euro-Gutschein nur einmal, mit den echten Zeitpunkten) ----------
drop trigger if exists client_coupons_zz115_ledger on public.client_coupons;
do $$
declare k record; tday date := (now() at time zone 'Europe/Berlin')::date;
begin
  for k in select x.*, c.profile_id from public.client_coupons x join public.clients c on c.id = x.client_id
            where x.amount_eur > 0 and not exists (select 1 from public.client_balance_log l where l.coupon_id = x.id) loop
    insert into public.client_balance_log (profile_id, client_id, coupon_id, delta_coupon, kind, note, created_at, created_by)
    values (k.profile_id, k.client_id, k.id, k.amount_eur, case when k.kind in ('birthday', 'gift') then k.kind when k.parent_id is not null then 'promo' else 'coupon' end, k.title, k.created_at, k.created_by);
    if k.is_used then
      insert into public.client_balance_log (profile_id, client_id, coupon_id, delta_coupon, kind, order_id, note, created_at, created_by)
      values (k.profile_id, k.client_id, k.id, -k.amount_eur, 'order_credit', coalesce(k.used_order_id, ''), k.title, coalesce(k.used_at, k.created_at), null);
    elsif k.expires_at < tday then
      insert into public.client_balance_log (profile_id, client_id, coupon_id, delta_coupon, kind, note, created_at, created_by)
      values (k.profile_id, k.client_id, k.id, -k.amount_eur, 'coupon_expired', k.title, (k.expires_at + 1)::timestamp at time zone 'Europe/Berlin', null);
      update public.client_coupons set expired_at = now() where id = k.id;
    end if;
  end loop;
end $$;

-- ---------- 2. Journal: jede Wertänderung eines Euro-Gutscheins ----------
create or replace function public.razom_coupon_value(k public.client_coupons) returns numeric
  language sql immutable set search_path = public as $$
  select case when k.client_id is null or k.amount_eur <= 0 or k.is_used or k.expired_at is not null then 0 else k.amount_eur - k.spent_eur end
$$;
revoke all on function public.razom_coupon_value(public.client_coupons) from public, anon, authenticated;

create or replace function public.client_coupons_zz115_ledger() returns trigger
  language plpgsql security definer set search_path = public as $$
declare d numeric; kd text; ord text := '';
begin
  if tg_op = 'INSERT' then
    d := public.razom_coupon_value(new);
    kd := case when new.kind in ('birthday', 'gift') then new.kind when new.parent_id is not null then 'promo' else 'coupon' end;
  else
    d := public.razom_coupon_value(new) - public.razom_coupon_value(old);
    if new.amount_eur is distinct from old.amount_eur then kd := 'system';
    elsif new.expired_at is distinct from old.expired_at then kd := 'coupon_expired';
    else
      kd := case when d < 0 then 'order_credit' else 'order_refund' end;
      ord := coalesce(nullif(current_setting('razom.ledger_order', true), ''), new.used_order_id, old.used_order_id, '');
    end if;
  end if;
  if d <> 0 then
    insert into public.client_balance_log (profile_id, client_id, coupon_id, delta_coupon, kind, order_id, note)
    values ((select c.profile_id from public.clients c where c.id = new.client_id), new.client_id, new.id, d, kd, ord, new.title);
  end if;
  return null;
end $$;
revoke all on function public.client_coupons_zz115_ledger() from public, anon, authenticated;
create trigger client_coupons_zz115_ledger after insert or update of amount_eur, spent_eur, is_used, expired_at on public.client_coupons
  for each row execute function public.client_coupons_zz115_ledger();

-- ---------- 3. Verfall ----------
create or replace function public.razom_coupons_expire() returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update public.client_coupons set expired_at = now()
   where client_id is not null and not is_used and expired_at is null and expires_at < (now() at time zone 'Europe/Berlin')::date;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.razom_coupons_expire() from public, anon, authenticated;
grant execute on function public.razom_coupons_expire() to service_role;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-coupons-expire', '6 * * * *', $job$ select public.razom_coupons_expire(); $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 115: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;

-- ---------- 4. Abbuchen für einen Auftrag (nur Admin) ----------
-- p_total = Preis nach Rabatt der Kategorie, vor der Abbuchung. p_amount = gewünschter Betrag (0 = Abbuchung zurücknehmen).
-- Reihenfolge: Gutscheine (zuerst der bald verfallende), dann eigenes Guthaben. Geburtstag/Geschenk bis 0 €,
-- andere Gutscheine erst ab welcome_from_eur und nur bis auf min_total_eur.
-- Eine erneute Buchung ersetzt die alte; im Verlauf steht nur der Unterschied.
create or replace function public.crm_order_credit(p_order text, p_total numeric, p_amount numeric, p_dry boolean default false) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  o public.orders; c public.clients; p public.profiles; k public.client_coupons;
  tday date := (now() at time zone 'Europe/Berlin')::date;
  tot numeric := round(coalesce(p_total, 0), 2); want numeric := round(coalesce(p_amount, 0), 2);
  mn numeric := 20; th numeric := 25; pct numeric := 100;
  cap numeric; was numeric; free numeric; lim numeric; take numeric; maxg numeric := 0; gift numeric := 0; own_was numeric; own_free numeric; own_max numeric; own numeric;
  parts jsonb := '[]'::jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if tot < 0 or tot > 100000 or want < 0 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  select * into o from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  select * into p from public.profiles where id::text = o.client_id::text for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_client'); end if;
  select * into c from public.clients where profile_id = p.id;
  if coalesce(o.status, '') = 'storniert' or coalesce(o.credit_coupon_eur, 0) > 0 then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  begin select coalesce(min_total_eur, 20), coalesce(welcome_from_eur, 25), coalesce(credit_max_percent, 100) into mn, th, pct from public.platform_settings limit 1; exception when others then null; end;
  mn := coalesce(mn, 20); th := coalesce(th, 25); pct := coalesce(pct, 100);
  cap := floor(tot * pct) / 100;
  if not p_dry then
    perform set_config('razom.trusted', '1', true);
    perform set_config('razom.ledger_order', p_order, true);
  end if;
  for k in select * from public.client_coupons x
            where x.client_id = c.id and x.amount_eur > 0
              and ((not x.is_used and x.expired_at is null and (x.expires_at is null or x.expires_at >= tday))
                   or exists (select 1 from jsonb_array_elements(o.credit_parts) e where e ->> 'c' = x.id::text))
            order by x.expires_at nulls last, x.created_at, x.id for update loop
    was := coalesce((select sum((e ->> 'eur')::numeric) from jsonb_array_elements(o.credit_parts) e where e ->> 'c' = k.id::text), 0);
    free := case when k.expired_at is not null or k.expires_at < tday then was else k.amount_eur - k.spent_eur + was end;   -- verfallener Rest zählt nicht
    lim := case when k.kind in ('birthday', 'gift') then tot - maxg when tot >= th then tot - maxg - mn else 0 end;
    maxg := maxg + greatest(0, least(free, lim, cap - maxg));
    lim := case when k.kind in ('birthday', 'gift') then tot - gift when tot >= th then tot - gift - mn else 0 end;
    take := greatest(0, least(free, lim, cap - gift, want - gift));
    gift := gift + take;
    if take > 0 then parts := parts || jsonb_build_array(jsonb_build_object('c', k.id, 'eur', take)); end if;
    if not p_dry and take <> was then
      update public.client_coupons set spent_eur = spent_eur - was + take, is_used = (spent_eur - was + take >= amount_eur),
             used_order_id = case when take > 0 then p_order end, used_at = case when take > 0 then now() end,
             activated_at = coalesce(activated_at, now()), seen_at = coalesce(seen_at, now())
       where id = k.id;
    end if;
  end loop;
  own_was := coalesce(o.credit_applied_eur, 0) - coalesce((select sum((e ->> 'eur')::numeric) from jsonb_array_elements(o.credit_parts) e), 0);
  own_free := greatest(coalesce(p.balance_eur, 0) + own_was, 0);
  own_max := least(own_free, tot - maxg);
  own := greatest(0, least(own_free, want - gift, tot - gift));
  if p_dry then
    return jsonb_build_object('ok', true, 'max', maxg + own_max, 'gift_max', maxg, 'own_max', own_max, 'applied', coalesce(o.credit_applied_eur, 0), 'percent', pct);
  end if;
  if want > gift + own then raise exception 'RAZOM_LIMIT' using errcode = 'P0115'; end if;
  if own <> own_was then
    perform set_config('razom.ledger_kind', case when own > own_was then 'order_credit' else 'order_refund' end, true);
    update public.profiles set balance_eur = balance_eur + own_was - own where id = p.id;
    perform set_config('razom.ledger_kind', '', true);
  end if;
  update public.orders set credit_applied_eur = gift + own, credit_parts = parts where id::text = p_order;
  perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_order', '', true);
  return jsonb_build_object('ok', true, 'applied', gift + own, 'gift', gift, 'own', own);
exception when sqlstate 'P0115' then
  return jsonb_build_object('ok', false, 'reason', 'limit', 'max', maxg + own_max);      -- alle Teilbuchungen sind zurückgerollt
end $$;
revoke all on function public.crm_order_credit(text, numeric, numeric, boolean) from public, anon;
grant execute on function public.crm_order_credit(text, numeric, numeric, boolean) to authenticated;

-- ---------- 5. Storno: Gutschein-Teile und eigenes Guthaben zurück ----------
create or replace function public.orders_teil62_refund() returns trigger
  language plpgsql security definer set search_path = public as $$
declare cc numeric := coalesce(old.credit_coupon_eur, 0); cb numeric; pt numeric := 0; ok boolean; e jsonb;
begin
  if new.status = 'storniert' and coalesce(old.status, '') <> 'storniert' and coalesce(old.credit_applied_eur, 0) > 0 and new.client_id is not null then
    perform set_config('razom.trusted', '1', true);
    perform set_config('razom.ledger_kind', 'order_refund', true); perform set_config('razom.ledger_order', new.id::text, true);
    for e in select * from jsonb_array_elements(coalesce(old.credit_parts, '[]'::jsonb)) loop
      pt := pt + (e ->> 'eur')::numeric;
      update public.client_coupons set spent_eur = greatest(0, spent_eur - (e ->> 'eur')::numeric), is_used = false, used_order_id = null, used_at = null
       where id = (e ->> 'c')::uuid;
    end loop;
    cb := coalesce(old.credit_applied_eur, 0) - cc - pt;
    if cb <> 0 or cc <> 0 then
      select birthday_coupon_until >= current_date into ok from public.profiles where id::text = new.client_id::text;
      update public.profiles set balance_eur = balance_eur + cb, birthday_coupon_eur = birthday_coupon_eur + case when coalesce(ok, false) then cc else 0 end
        where id::text = new.client_id::text;
    end if;
    perform set_config('razom.trusted', '', true); perform set_config('razom.ledger_kind', '', true); perform set_config('razom.ledger_order', '', true);
    if new.estimate_breakdown is not null and new.estimate_breakdown ? 'credit' then      -- Endbetrag wieder ohne Abzug
      new.estimate_breakdown := (new.estimate_breakdown - 'credit') || jsonb_build_object('total', coalesce((new.estimate_breakdown ->> 'total')::numeric, 0) + old.credit_applied_eur);
    end if;
    new.credit_applied_eur := 0; new.credit_coupon_eur := 0; new.credit_parts := '[]'::jsonb;
  end if;
  return new;
end $$;

-- credit_parts setzt nur die RPC
create or replace function public.orders_teil62_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then new.credit_applied_eur := 0; new.credit_coupon_eur := 0; new.credit_parts := '[]'::jsonb;
  else new.credit_applied_eur := old.credit_applied_eur; new.credit_coupon_eur := old.credit_coupon_eur; new.credit_parts := old.credit_parts; end if;   -- Storno setzt danach orders_teil62_refund zurück
  return new;
end $$;

-- ---------- 6. Bestehende Funktionen kennen den Restwert ----------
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
  if k.amount_eur > 0 then eur := case when coalesce(o.estimate_max, 0) > 0 then least(k.amount_eur - k.spent_eur, greatest(0, o.estimate_max - mn)) else k.amount_eur - k.spent_eur end;   -- Teil 115: nur der Rest
  elsif k.discount_percent > 0 and coalesce(o.estimate_max, 0) > 0 then eur := least(round(o.estimate_max * k.discount_percent / 100, 2), greatest(0, o.estimate_max - mn)); end if;
  update public.client_coupons set is_used = true, used_order_id = p_order, used_at = now(), activated_at = coalesce(activated_at, now()), seen_at = coalesce(seen_at, now()) where id = k.id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set coupon_id = k.id, coupon_title = k.title, coupon_eur = eur, coupon_percent = case when k.amount_eur > 0 then 0 else k.discount_percent end where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'title', k.title, 'eur', eur, 'percent', k.discount_percent);
end $$;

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
                         'expires_at', k.expires_at, 'is_used', k.is_used, 'used_at', k.used_at, 'activated_at', k.activated_at, 'rest_eur', greatest(k.amount_eur - k.spent_eur, 0), 'seen_at', k.seen_at,
                         'valid', not k.is_used and (k.expires_at is null or k.expires_at >= today)) order by k.is_used, k.expires_at nulls last, k.created_at desc)
                         from public.client_coupons k where k.client_id = c.id and (not k.is_used or k.used_at > now() - interval '90 days')), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'field', r.field_name, 'new_value', r.new_value, 'status', r.status, 'created_at', r.created_at, 'decided_at', r.decided_at) order by r.created_at desc)
                          from public.profile_change_requests r where r.client_id = c.id and (r.status = 'pending' or r.decided_at > now() - interval '14 days')), '[]'::jsonb));
end $$;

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
                          'billing_zip', c.billing_zip, 'billing_city', c.billing_city, 'billing_updated_at', c.billing_updated_at) order by c.is_blocked, lower(c.full_name))
    from public.clients c left join public.profiles p on p.id = c.profile_id), '[]'::jsonb);
end $$;

-- Prüfen:
--   select created_at, kind, delta_balance, delta_coupon, note, order_id from public.client_balance_log order by created_at desc limit 20;
