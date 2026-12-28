-- RAZOM · Teil 166: Prüfung von Rabatten, Gutscheinen und Einladungen – feste Regeln, keine KI.
--   * Dieselbe Person mit zweitem Konto: E-Mail und Telefon von Einladendem und Eingeladenem bzw. beider Einlöser werden verglichen.
--   * claim_referral und der Code im Registrierungsformular nutzen dieselbe Prüfung (razom_referral_reason).
--   * apply_client_coupon: nicht auf bezahlte Aufträge, nicht zusätzlich zu einem anderen Rabatt (AGB § 10).
--   * razom_coupon_check: Ergebnis in fester Struktur, ohne etwas zu buchen.
-- Geräte werden bewusst nicht verglichen (§ 25 TDDDG: nur mit Einwilligung). Die Datei darf mehrfach laufen.

-- ---------- 1. Dieselbe Person? ----------
create or replace function public.razom_mail_norm(p text) returns text
  language sql immutable set search_path = public as $$
  select case when position('@' in x) < 2 then ''
              when split_part(x, '@', 2) in ('gmail.com', 'googlemail.com') then replace(split_part(split_part(x, '@', 1), '+', 1), '.', '') || '@gmail.com'
              else split_part(split_part(x, '@', 1), '+', 1) || '@' || split_part(x, '@', 2) end
    from (select lower(trim(coalesce(p, ''))) as x) q;
$$;
revoke all on function public.razom_mail_norm(text) from public, anon, authenticated;

-- Kennzeichen einer Person aus Konto und Karte. p_strong: nur Bestätigtes (Login-Mail, Telegram-Nummer, von RAZOM gepflegte Karte)
create or replace function public.razom_person_keys(p_profile uuid, p_client uuid, p_strong boolean) returns text[]
  language sql stable security definer set search_path = public as $$
  with c as (select * from public.clients where id = p_client or (p_profile is not null and profile_id = p_profile)),
  pid as (select p_profile as id where p_profile is not null union select profile_id from c where profile_id is not null),
  k as (
    select 'm:' || public.razom_mail_norm(u.email) as v from auth.users u join pid on pid.id = u.id
    union select 't:' || public.razom_verified_phone(pid.id) from pid
    union select 't:' || c.phone_norm from c where not p_strong or c.gdpr_consent_source <> 'app'
    union select 'm:' || public.razom_mail_norm(c.email) from c where not p_strong
    union select 't:' || public.razom_phone_norm(c.extras ->> 'phone2') from c where not p_strong
    union select 'm:' || public.razom_mail_norm(p.email) from public.profiles p join pid on pid.id = p.id where not p_strong
    union select 't:' || public.razom_phone_norm(p.phone) from public.profiles p join pid on pid.id = p.id where not p_strong)
  select coalesce(array_agg(distinct v), '{}') from k where length(v) > 2;
$$;
revoke all on function public.razom_person_keys(uuid, uuid, boolean) from public, anon, authenticated;

-- ---------- 2. Einladung ----------
-- Leerer Text = erlaubt. p_mail / p_phone: Angaben eines Profils, das gerade erst angelegt wird
create or replace function public.razom_referral_reason(p_me uuid, p_ref uuid, p_mail text default '', p_phone text default '') returns text
  language plpgsql stable security definer set search_path = public as $$
declare mine text[]; theirs text[]; cur text; n int := 0;
begin
  if p_ref is null or not exists (select 1 from public.profiles where id = p_ref)
     or exists (select 1 from public.clients where profile_id = p_ref and is_blocked) then return 'unknown'; end if;
  if exists (select 1 from public.clients where profile_id = p_me and is_blocked) then return 'blocked'; end if;
  mine := public.razom_person_keys(p_me, null, false) || array_remove(array[
    'm:' || nullif(public.razom_mail_norm(p_mail), ''), 't:' || nullif(public.razom_phone_norm(p_phone), '')], null);
  theirs := public.razom_person_keys(p_ref, null, false);
  if p_me = p_ref or mine && theirs then return 'self'; end if;
  -- Kreis: der Einladende wurde selbst (auch über andere) von mir eingeladen
  cur := p_ref::text;
  while coalesce(cur, '') <> '' and n < 50 loop
    select referred_by into cur from public.profiles where id::text = cur;
    if cur = p_me::text then return 'circle'; end if;
    n := n + 1;
  end loop;
  -- Bestandskunde mit neuem App-Konto ist kein neuer Kunde
  if exists (select 1 from public.clients c where c.orders_count > 0 and c.created_at < now() - interval '1 day' and c.erased_at is null
      and (c.profile_id = p_me or (c.profile_id is null and (('t:' || c.phone_norm) = any(mine) or ('m:' || public.razom_mail_norm(c.email)) = any(mine))))) then
    return 'too_late';
  end if;
  return '';
end $$;
revoke all on function public.razom_referral_reason(uuid, uuid, text, text) from public, anon, authenticated;

create or replace function public.claim_referral(p_code text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me public.profiles; v uuid; why text; c text := upper(trim(coalesce(p_code, '')));
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not public.razom_rate_hit('db:ref:' || auth.uid()::text, 10, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  select * into me from public.profiles where id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'profile'); end if;
  if coalesce(me.referred_by, '') <> '' then return jsonb_build_object('ok', false, 'reason', 'already'); end if;
  if coalesce(me.orders_count, 0) > 0 and me.created_at < now() - interval '1 day' then return jsonb_build_object('ok', false, 'reason', 'too_late'); end if;
  select id into v from public.profiles where referral_code = c and id <> auth.uid();
  why := public.razom_referral_reason(auth.uid(), v);
  if why <> '' then
    if why in ('self', 'circle') then perform public.razom_sec_log('referral_blocked', 'warn', 'profiles', auth.uid()::text, jsonb_build_object('reason', why, 'referrer', v)); end if;
    return jsonb_build_object('ok', false, 'reason', why);
  end if;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set referred_by = v::text, referred_by_code = c where id = auth.uid();
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.claim_referral(text) from public, anon;
grant execute on function public.claim_referral(text) to authenticated;

-- Zweiter Weg: Code aus dem Registrierungsformular. Läuft nach profiles_teil62_guard, der referred_by daraus setzt
create or replace function public.profiles_zz166_referral() returns trigger
  language plpgsql security definer set search_path = public as $$
declare why text;
begin
  if coalesce(new.referred_by, '') = '' or auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  why := public.razom_referral_reason(new.id, (select id from public.profiles where id::text = new.referred_by), new.email, new.phone);
  if why <> '' then
    if why in ('self', 'circle') then perform public.razom_sec_log('referral_blocked', 'warn', 'profiles', new.id::text, jsonb_build_object('reason', why, 'referrer', new.referred_by)); end if;
    new.referred_by := '';
  end if;
  return new;
end $$;
revoke all on function public.profiles_zz166_referral() from public, anon, authenticated;
drop trigger if exists profiles_zz166_referral on public.profiles;
create trigger profiles_zz166_referral before insert on public.profiles for each row execute function public.profiles_zz166_referral();

-- ---------- 3. Promo-Code: eine Person, ein Mal ----------
-- high = bestätigte Angaben stimmen überein, medium = nur unbestätigte, low = nichts gefunden
create or replace function public.razom_promo_risk(p_client uuid, p_parent uuid) returns text
  language plpgsql stable security definer set search_path = public as $$
declare o uuid; s text[]; w text[]; r text := 'low';
begin
  if p_parent is null then return r; end if;
  s := public.razom_person_keys(null, p_client, true); w := public.razom_person_keys(null, p_client, false);
  for o in select distinct client_id from public.client_coupons where parent_id = p_parent and client_id is not null and client_id <> p_client loop
    if s && public.razom_person_keys(null, o, true) then return 'high'; end if;
    if w && public.razom_person_keys(null, o, false) then r := 'medium'; end if;
  end loop;
  return r;
end $$;
revoke all on function public.razom_promo_risk(uuid, uuid) from public, anon, authenticated;

create or replace function public.redeem_promo_code(p_code text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; pr public.client_coupons; nid uuid; risk text; k text := upper(regexp_replace(coalesce(p_code, ''), '\s', '', 'g'));
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not public.razom_rate_hit('db:promo:' || auth.uid()::text, 10, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  if length(k) > 40 then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  select * into pr from public.client_coupons where kind = 'promo' and code = k for update;
  if not found or (pr.expires_at is not null and pr.expires_at < (now() at time zone 'Europe/Berlin')::date) then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if exists (select 1 from public.client_coupons where client_id = c.id and parent_id = pr.id) then return jsonb_build_object('ok', false, 'reason', 'already'); end if;
  if pr.max_uses is not null and pr.uses_count >= pr.max_uses then return jsonb_build_object('ok', false, 'reason', 'exhausted'); end if;
  risk := public.razom_promo_risk(c.id, pr.id);
  if risk <> 'low' then perform public.razom_sec_log(case when risk = 'high' then 'promo_blocked' else 'promo_suspicious' end, 'warn', 'client_coupons', pr.id::text, jsonb_build_object('client_id', c.id, 'risk', risk)); end if;
  if risk = 'high' then return jsonb_build_object('ok', false, 'reason', 'already'); end if;
  insert into public.client_coupons (client_id, parent_id, kind, code, title, amount_eur, discount_percent, min_order_amount, expires_at, activated_at, created_by)
  values (c.id, pr.id, 'personal', pr.code, pr.title, pr.amount_eur, pr.discount_percent, pr.min_order_amount, pr.expires_at, now(), auth.uid()) returning id into nid;
  update public.client_coupons set uses_count = uses_count + 1 where id = pr.id;
  return jsonb_build_object('ok', true, 'id', nid, 'title', pr.title);
end $$;
revoke all on function public.redeem_promo_code(text) from public, anon;
grant execute on function public.redeem_promo_code(text) to authenticated;

-- ---------- 4. Gutschein auf einen Auftrag: eine Regelstelle für Prüfung und Einlösung ----------
create or replace function public.razom_coupon_eval(p_order text, p_coupon uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare o public.orders; k public.client_coupons; c public.clients; adm boolean := public.razom_is_admin(); d jsonb;
  why text := ''; eur numeric := 0; price numeric; mn numeric := 20; th numeric := 25; risk text := 'low'; sub text;
begin
  select * into o from public.orders where id::text = p_order;
  if not found or (not adm and o.client_id is distinct from auth.uid()) then why := 'order'; end if;
  if why = '' then
    select * into k from public.client_coupons where id = p_coupon and client_id is not null;
    if found then select * into c from public.clients where id = k.client_id; end if;
    if c.id is null or not coalesce(c.profile_id = o.client_id or c.id = o.credit_client_id
        or (adm and o.client_id is null and c.phone_norm <> '' and c.phone_norm = public.razom_phone_norm(o.contact_phone)), false) then why := 'coupon'; k := null; end if;
  end if;
  if why = '' then
    begin select coalesce(min_total_eur, 20), coalesce(welcome_from_eur, 25) into mn, th from public.platform_settings limit 1; exception when others then null; end;
    if k.kind in ('birthday', 'gift') then mn := 0; th := 0; end if;   -- Teil 69: Geschenk deckt den Termin ganz
    th := greatest(th, k.min_order_amount);
    price := nullif(coalesce(o.estimate_max, 0), 0);
    risk := public.razom_promo_risk(c.id, k.parent_id);
    begin d := (o.estimate_breakdown::jsonb) -> 'discount'; exception when others then d := null; end;
    why := case
      when c.is_blocked then 'blocked'
      when (not adm and coalesce(o.status, '') <> 'offen') or coalesce(o.status, '') = 'storniert' or o.coupon_id is not null then 'state'
      when o.paid_at is not null or o.paid_confirmed_at is not null or coalesce(o.pay_mark, '') = 'bezahlt' or coalesce(o.prepaid_eur, 0) > 0
        or exists (select 1 from public.order_accounts a where a.order_id = p_order and a.paid_sum > 0)
        or exists (select 1 from public.order_prepayments v where v.order_id = p_order and v.status in ('requested', 'paid', 'review')) then 'paid'
      when exists (select 1 from public.order_accounts a where a.order_id = p_order and a.document_id is not null) then 'doc_locked'
      when k.is_used then 'coupon'
      when k.expired_at is not null or k.expires_at < (now() at time zone 'Europe/Berlin')::date then 'expired'
      when coalesce(o.credit_coupon_eur, 0) > 0 or (jsonb_typeof(d) = 'object' and coalesce(d ->> 'kind', '') <> 'coupon') then 'stack'
      when price < th then 'threshold'
      else '' end;
  end if;
  if why = '' then
    if k.amount_eur > 0 then eur := case when price is not null then least(k.amount_eur - k.spent_eur, greatest(0, price - mn)) else k.amount_eur - k.spent_eur end;   -- Teil 115: nur der Rest
    elsif price is not null then eur := least(round(price * k.discount_percent / 100, 2), greatest(0, price - mn)); end if;
  end if;
  sub := concat_ws(', ', case when th > 0 then 'ab ' || replace(to_char(th, 'FM999990.00'), '.', ',') || ' €' end,
                         case when k.expires_at is not null then 'gültig bis ' || to_char(k.expires_at, 'DD.MM.YYYY') end);
  return jsonb_build_object('allowed', why = '',
    'discount_type', case when why <> '' then 'none' when k.amount_eur > 0 then 'fixed_eur' else 'percent' end,
    'discount_value', case when why <> '' then 0 when k.amount_eur > 0 then eur else k.discount_percent end,
    'discount_eur', eur, 'final_price_eur', price - eur, 'referrer_reward_eur', 0,   -- Prämien für Einladende gibt es noch nicht
    'fraud_risk', risk, 'rejection_reason', nullif(why, ''),
    'card_copy', case when k.id is not null then jsonb_build_object('title', k.title, 'subtitle', sub, 'from_eur', th, 'valid_until', k.expires_at) end);
end $$;
revoke all on function public.razom_coupon_eval(text, uuid) from public, anon, authenticated;

-- Für die App: nur prüfen, nichts buchen. Die Risikostufe sieht nur der Admin
create or replace function public.razom_coupon_check(p_order text, p_coupon uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if auth.uid() is null then return jsonb_build_object('allowed', false, 'rejection_reason', 'auth'); end if;
  r := public.razom_coupon_eval(p_order, p_coupon);
  return case when public.razom_is_admin() then r else r - 'fraud_risk' end;
end $$;
revoke all on function public.razom_coupon_check(text, uuid) from public, anon;
grant execute on function public.razom_coupon_check(text, uuid) to authenticated;

-- Fenster „Preis berechnen“ (Admin): alle offenen Gutscheine des Kunden auf einmal
create or replace function public.razom_coupon_checks(p_order text) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare o public.orders; c uuid;
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  select * into o from public.orders where id::text = p_order;
  select id into c from public.clients where profile_id = o.client_id or id = o.credit_client_id order by (profile_id = o.client_id) desc nulls last limit 1;
  return coalesce((select jsonb_agg(public.razom_coupon_eval(p_order, k.id) || jsonb_build_object('id', k.id, 'rest_eur', greatest(k.amount_eur - k.spent_eur, 0), 'percent', k.discount_percent) order by k.expires_at nulls last, k.created_at)
    from (select * from public.client_coupons where client_id = c and not is_used order by created_at desc limit 20) k), '[]'::jsonb);
end $$;
revoke all on function public.razom_coupon_checks(text) from public, anon;
grant execute on function public.razom_coupon_checks(text) to authenticated;

create or replace function public.apply_client_coupon(p_order text, p_coupon uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; k public.client_coupons; r jsonb; eur numeric;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select id, client_id, status into o from public.orders where id::text = p_order for update;
  if not found or o.client_id is distinct from auth.uid() then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if coalesce(o.status, '') <> 'offen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into k from public.client_coupons where id = p_coupon for update;
  r := public.razom_coupon_eval(p_order, p_coupon);
  if not (r ->> 'allowed')::boolean then return jsonb_build_object('ok', false, 'reason', r ->> 'rejection_reason'); end if;
  eur := (r ->> 'discount_eur')::numeric;
  perform set_config('razom.ledger_order', p_order, true);
  -- Teil 145: nur der gebrauchte Teil, der Rest bleibt dem Kunden
  update public.client_coupons set spent_eur = case when k.amount_eur > 0 then spent_eur + eur else 0 end, is_used = (k.amount_eur <= 0 or spent_eur + eur >= amount_eur), used_order_id = p_order, used_at = now(), activated_at = coalesce(activated_at, now()), seen_at = coalesce(seen_at, now()) where id = k.id;
  perform set_config('razom.ledger_order', '', true);
  perform set_config('razom.trusted', '1', true);
  update public.orders set coupon_id = k.id, coupon_title = k.title, coupon_eur = eur, coupon_percent = case when k.amount_eur > 0 then 0 else k.discount_percent end where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'title', k.title, 'eur', eur, 'percent', k.discount_percent);
end $$;
revoke all on function public.apply_client_coupon(text, uuid) from public, anon;
grant execute on function public.apply_client_coupon(text, uuid) to authenticated;
