-- RAZOM · Teil 217
--   1. Partnerprogramm: Der Server merkt den Bonus nur vor („bereit“). Aufs Provisionskonto kommt er erst, wenn der Dolmetscher ihn selbst
--      übernimmt (razom_referral_claim), höchstens platform_settings.referral_claim_month_limit_eur je Kalendermonat (Berlin). Bezahlen lässt sich damit höchstens referral_fee_share_pct der Provision eines Auftrags.
--      Schon gebuchte Boni gelten als übernommen und werden nicht noch einmal gebucht.
--   2. Kontolöschung: Bestätigung mit pseudonymer Konto-Nummer (erasure_receipts), die Kopie liest nur der Admin.
--      Dazu Reste im Profil, Glossar und Kundenkartei eines gelöschten Dolmetschers leeren. Die Migration selbst löscht nichts.
-- Mehrfach ausführbar.

-- ---------- 1. Partnerprogramm ----------
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'referral_rewards' and column_name = 'claimed_at') then
    alter table public.referral_rewards add column claimed_at timestamptz;
    update public.referral_rewards set claimed_at = created_at where amount_eur > 0;   -- bis hierhin hat der Trigger sofort gebucht
  end if;
end $$;
-- Die eine Stelle für die Grenze: Server und App lesen nur diesen Wert
alter table public.platform_settings add column if not exists referral_claim_month_limit_eur numeric not null default 20;
-- Höchstens dieser Teil der Provision eines Auftrags lässt sich mit dem Bonus bezahlen
alter table public.platform_settings add column if not exists referral_fee_share_pct numeric not null default 50;
alter table public.platform_settings drop constraint if exists platform_settings_t217_chk;
alter table public.platform_settings add constraint platform_settings_t217_chk check (referral_claim_month_limit_eur between 0 and 1000 and referral_fee_share_pct between 0 and 100);

create or replace function public.orders_z216_referral() returns trigger
  language plpgsql security definer set search_path = public as $$
declare v_ref uuid;
begin
  if new.translator_id is null or not public.razom_order_done(new.status) then return null; end if;
  if exists (select 1 from public.referral_rewards where invitee_id::text = new.translator_id::text) or not public.razom_order_settled(to_jsonb(new)) then return null; end if;
  select i.id into v_ref from public.profiles p join public.profiles i on i.id::text = p.referred_by and i.id <> p.id
   where p.id::text = new.translator_id::text and p.role = 'translator' and i.role = 'translator' and i.erased_at is null;
  if v_ref is null then return null; end if;
  begin   -- nur vormerken: gebucht wird beim Übernehmen
    insert into public.referral_rewards (invitee_id, inviter_id, order_id, amount_eur) values (new.translator_id, v_ref, new.id::text, 5) on conflict do nothing;
  exception when others then   -- der Abschluss des Auftrags darf daran nie scheitern; die nächste Änderung versucht es erneut
    raise warning 'RAZOM 217: Bonus nicht vorgemerkt (%)', sqlstate;
  end;
  return null;
end $$;
revoke all on function public.orders_z216_referral() from public, anon, authenticated;

-- Stand des Bonuskontos: was bereit ist, was diesen Monat schon übernommen wurde und was jetzt noch unter die Grenze passt
create or replace function public.razom_referral_state(p_uid uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  with lim as (select coalesce((select referral_claim_month_limit_eur from public.platform_settings limit 1), 20) as eur),
  used as (select coalesce(sum(amount_eur), 0) as eur from public.referral_rewards where inviter_id = p_uid and amount_eur > 0
             and date_trunc('month', claimed_at at time zone 'Europe/Berlin') = date_trunc('month', now() at time zone 'Europe/Berlin')),
  rdy as (select invitee_id, amount_eur, sum(amount_eur) over (order by created_at, invitee_id) as run
            from public.referral_rewards where inviter_id = p_uid and amount_eur > 0 and claimed_at is null)
  select jsonb_build_object('limit', lim.eur, 'share', coalesce((select referral_fee_share_pct from public.platform_settings limit 1), 50), 'claimed_month', used.eur,
    'ready', coalesce((select sum(amount_eur) from rdy), 0),
    'claimable', coalesce((select sum(amount_eur) from rdy where run <= lim.eur - used.eur), 0),
    'ids', coalesce((select jsonb_agg(invitee_id) from rdy where run <= lim.eur - used.eur), '[]'::jsonb)) from lim, used
$$;
revoke all on function public.razom_referral_state(uuid) from public, anon, authenticated;

-- Wie viel Bonus auf diese Provision angerechnet werden darf. Die Verrechnung selbst (R-216-1) muss diesen Wert nehmen.
create or replace function public.razom_referral_offset(p_fee numeric, p_bonus numeric) returns numeric
  language sql stable security definer set search_path = public as $$
  select greatest(least(coalesce(p_bonus, 0), trunc(coalesce(p_fee, 0) * coalesce((select referral_fee_share_pct from public.platform_settings limit 1), 50) / 100, 2)), 0)
$$;
revoke all on function public.razom_referral_offset(numeric, numeric) from public, anon, authenticated;

-- „Olena K.“: Vorname und erster Buchstabe des Nachnamens, sonst nichts
create or replace function public.razom_short_name(p text) returns text
  language sql immutable set search_path = public as $$
  select nullif(left(w[1], 40) || case when array_length(w, 1) > 1 then ' ' || upper(left(w[array_length(w, 1)], 1)) || '.' else '' end, '')
    from (select regexp_split_to_array(btrim(regexp_replace(coalesce(p, ''), '[<>@0-9]', '', 'g')), '\s+') as w) x
$$;
revoke all on function public.razom_short_name(text) from public, anon, authenticated;

-- Eigene Zahlen und Liste für „Partnerprogramm“. Kein Auftrag, keine Kontaktdaten, keine Konto-Nummer anderer.
-- Wer nur als Kunde angemeldet ist (keine Bewerbung), erscheint ohne Namen, gelöschte Konten ebenso.
create or replace function public.razom_my_referrals() returns jsonb
  language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then jsonb_build_object('ok', false, 'reason', 'auth') else jsonb_build_object('ok', true,
    'invited', (select count(*) from public.profiles where referred_by = auth.uid()::text),
    'rewarded', (select count(*) from public.referral_rewards where inviter_id = auth.uid() and amount_eur > 0),
    'bonus', coalesce((select bonus_credits from public.profiles where id = auth.uid()), 0),
    'list', coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'gone', x.gone, 'stage', x.stage, 'eur', x.eur) order by x.ord desc) from (
        select case when p.erased_at is null and (p.role = 'translator' or coalesce(p.translator_status, 'none') <> 'none') then public.razom_short_name(p.full_name) end as name,
               p.erased_at is not null as gone, p.created_at as ord, coalesce(r.amount_eur, 0) as eur,
               case when r.invitee_id is null then 'registered' when r.amount_eur = 0 then 'first_order' when r.claimed_at is null then 'ready' else 'credited' end as stage
          from public.profiles p left join public.referral_rewards r on r.invitee_id = p.id and r.inviter_id = auth.uid()
         where p.referred_by = auth.uid()::text order by p.created_at desc limit 200) x), '[]'::jsonb))
    || (public.razom_referral_state(auth.uid()) - 'ids') end
$$;
revoke all on function public.razom_my_referrals() from public, anon;
grant execute on function public.razom_my_referrals() to authenticated;

-- Bereite Boni aufs Provisionskonto übernehmen, die ältesten zuerst, nur bis zur Monatsgrenze
create or replace function public.razom_referral_claim() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); s jsonb; n numeric; was text := coalesce(current_setting('razom.trusted', true), '');
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  perform 1 from public.profiles where id = me and role = 'translator' and erased_at is null for update;   -- zwei Tipps zugleich: der zweite wartet
  if not found then return jsonb_build_object('ok', false, 'reason', 'role'); end if;
  s := public.razom_referral_state(me);
  if (s ->> 'ready')::numeric <= 0 then return public.razom_my_referrals() || jsonb_build_object('ok', false, 'reason', 'none'); end if;
  if (s ->> 'claimable')::numeric <= 0 then return public.razom_my_referrals() || jsonb_build_object('ok', false, 'reason', 'limit'); end if;
  with u as (update public.referral_rewards set claimed_at = now() where inviter_id = me and claimed_at is null and amount_eur > 0
               and invitee_id in (select value::uuid from jsonb_array_elements_text(s -> 'ids')) returning amount_eur)
    select coalesce(sum(amount_eur), 0) into n from u;
  perform set_config('razom.trusted', '1', true);
  update public.profiles set bonus_credits = round(coalesce(bonus_credits, 0)::numeric + n, 2) where id = me;
  perform set_config('razom.trusted', was, true);
  return public.razom_my_referrals() || jsonb_build_object('claimed', n);
end $$;
revoke all on function public.razom_referral_claim() from public, anon;
grant execute on function public.razom_referral_claim() to authenticated;

-- ---------- 2. Bestätigung der Kontolöschung ----------
create table if not exists public.erasure_receipts (
  id           uuid primary key default gen_random_uuid(),
  account_code text not null,                       -- gekürzte Prüfsumme der Konto-ID: kein Name, keine E-Mail
  role         text not null,
  source       text not null check (source in ('self', 'admin')),
  erased_at    timestamptz not null default now(),
  deleted      jsonb not null,                      -- [{"k": "docs", "n": 2}]
  kept         jsonb not null,
  files_due    jsonb not null default '[]'::jsonb   -- Dateien, die das Gerät nicht löschen konnte; der nächtliche Lauf leert die Liste
);
create index if not exists erasure_receipts_at on public.erasure_receipts (erased_at desc);
alter table public.erasure_receipts enable row level security;
revoke all on public.erasure_receipts from anon, authenticated;
grant select (id, account_code, role, source, erased_at, deleted, kept) on public.erasure_receipts to authenticated;
drop policy if exists erasure_receipts_admin on public.erasure_receipts;
create policy erasure_receipts_admin on public.erasure_receipts for select to authenticated using (public.razom_is_admin());

create or replace function public.razom_account_code(p_uid uuid) returns text
  language sql immutable set search_path = public as $$
  select 'K-' || upper(substr(h, 1, 4) || '-' || substr(h, 5, 4) || '-' || substr(h, 9, 4)) from (select encode(sha256(convert_to(p_uid::text, 'UTF8')), 'hex') as h) x
$$;
revoke all on function public.razom_account_code(uuid) from public, anon, authenticated;

-- Reste nach der Löschung: Angaben im Profil ohne Zweck, Glossar, eigene Kundenkartei, Angaben in alten Angeboten
create or replace function public.profiles_t217_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
declare was text := coalesce(current_setting('razom.trusted', true), ''); r record;
begin
  perform set_config('razom.trusted', '1', true);
  delete from public.translator_glossary where translator_id::text = new.id::text;
  delete from public.translator_clients where translator_id::text = new.id::text;
  perform public.razom_wipe_cols('offers', 'translator_id', new.id::text, array['translator_data', 'note']);
  perform public.razom_wipe_cols('profiles', 'id', new.id::text, array['languages', 'services', 'bundesland', 'specializations', 'service_cities', 'custom_tariffs', 'hourly_rate',
    'km_rate', 'page_rate', 'remote_price', 'billing_takt', 'billing_min_amount', 'schedule_prefs', 'appearance', 'favorite_translators', 'sworn_review_note', 'restriction_reason',
    'ai_doc_check_notes', 'theme', 'free_travel_km', 'max_travel_km', 'discount_name', 'sworn_kind', 'tax_checked_at', 'away_until', 'guest_consent_version']);
  for r in select column_name from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and is_nullable = 'NO' and data_type = 'jsonb'
             and column_name = any (array['languages', 'services', 'specializations', 'custom_tariffs', 'favorite_translators']) loop
    execute format('update public.profiles set %I = ''[]''::jsonb where id = $1', r.column_name) using new.id;
  end loop;
  perform set_config('razom.trusted', was, true);
  return null;
end $$;
revoke all on function public.profiles_t217_erase() from public, anon, authenticated;
drop trigger if exists profiles_t217_erase on public.profiles;
create trigger profiles_t217_erase after update of erased_at on public.profiles for each row
  when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t217_erase();

-- Löschen und bestätigen in einem Schritt: gezählt wird, was danach wirklich noch da ist
create or replace function public.razom_erase_with_receipt(p_uid uuid, p_source text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; v_role text; s text := p_uid::text; n_docs integer; n integer; del jsonb := '[]'; kept jsonb := '[]'; files jsonb := '[]'; rec public.erasure_receipts;
begin
  select role into v_role from public.profiles where id = p_uid and erased_at is null for update;
  if v_role is null then return public.razom_erase_profile(p_uid, p_source); end if;
  select count(*) into n_docs from public.translator_documents where translator_id = p_uid;
  r := public.razom_erase_profile(p_uid, p_source);
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;

  del := jsonb_build_array(jsonb_build_object('k', 'profile'), jsonb_build_object('k', 'settings'), jsonb_build_object('k', 'login'));
  if v_role = 'translator' then
    del := del || jsonb_build_array(jsonb_build_object('k', 'bank'), jsonb_build_object('k', 'work'));
    if n_docs > 0 then del := del || jsonb_build_object('k', 'docs', 'n', n_docs); end if;
  end if;
  if (r ->> 'orders_anonymised')::int > 0 then del := del || jsonb_build_object('k', 'requests', 'n', (r ->> 'orders_anonymised')::int); end if;
  if (r ->> 'messages_cleared')::int > 0 then del := del || jsonb_build_object('k', 'messages', 'n', (r ->> 'messages_cleared')::int); end if;

  select count(*) into n from public.orders where client_id::text = s or translator_id::text = s;
  if n > 0 then kept := kept || jsonb_build_object('k', 'orders', 'n', n); end if;
  select (select count(*) from public.invoices i where i.issuer_id::text = s or to_jsonb(i) ->> 'buyer_id' = s)
       + (select count(*) from public.documents d where d.owner_id::text = s or exists (select 1 from public.orders o where o.id::text = to_jsonb(d) ->> 'order_id' and o.client_id::text = s)) into n;
  if n > 0 then kept := kept || jsonb_build_object('k', 'invoices', 'n', n); end if;
  select (select count(*) from public.order_payments p where p.owner_id::text = s or exists (select 1 from public.orders o where o.id::text = to_jsonb(p) ->> 'order_id' and o.client_id::text = s))
       + (select count(*) from public.expenses e where e.user_id::text = s) + (select count(*) from public.client_balance_log b where b.profile_id::text = s) into n;
  if n > 0 then kept := kept || jsonb_build_object('k', 'payments', 'n', n); end if;
  if exists (select 1 from public.translator_tax_data where translator_id = p_uid) then kept := kept || jsonb_build_object('k', 'tax'); end if;
  select count(*) into n from public.disputes where s in (opened_by::text, against_id::text);
  if n > 0 then kept := kept || jsonb_build_object('k', 'disputes', 'n', n); end if;
  kept := kept || jsonb_build_object('k', 'log');

  if to_regclass('storage.objects') is not null then
    begin execute 'select coalesce(jsonb_agg(name), ''[]''::jsonb) from storage.objects where bucket_id = ''translator-docs'' and split_part(name, ''/'', 1) = $1' into files using s;
    exception when others then files := '[]'; end;
  end if;
  insert into public.erasure_receipts (account_code, role, source, deleted, kept, files_due)
    values (public.razom_account_code(p_uid), v_role, p_source, del, kept, files) returning * into rec;
  return r || jsonb_build_object('receipt', jsonb_build_object('account_code', rec.account_code, 'role', rec.role, 'source', rec.source, 'erased_at', rec.erased_at, 'deleted', rec.deleted, 'kept', rec.kept));
end $$;
revoke all on function public.razom_erase_with_receipt(uuid, text) from public, anon, authenticated;

create or replace function public.razom_my_account_erase(p_confirm text) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if upper(btrim(coalesce(p_confirm, ''))) not in ('LÖSCHEN', 'LOESCHEN', 'DELETE', 'УДАЛИТЬ', 'ВИДАЛИТИ') then
    return jsonb_build_object('ok', false, 'reason', 'confirm');
  end if;
  if not public.razom_rate_hit('db:erase:' || auth.uid()::text, 3, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  return public.razom_erase_with_receipt(auth.uid(), 'self');
end $$;
revoke all on function public.razom_my_account_erase(text) from public, anon;
grant execute on function public.razom_my_account_erase(text) to authenticated;

create or replace function public.razom_admin_erase(p_profile uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_profile = auth.uid() then return jsonb_build_object('ok', false, 'reason', 'self'); end if;
  return public.razom_erase_with_receipt(p_profile, 'admin');
end $$;
revoke all on function public.razom_admin_erase(uuid) from public, anon;
grant execute on function public.razom_admin_erase(uuid) to authenticated;

-- Nachweise, die beim Löschen liegen blieben: SQL darf Storage nicht löschen, das macht telegram-bot (retentionSweep). Nur Konten mit Bestätigung.
create or replace function public.razom_erased_files() returns setof text
  language plpgsql security definer set search_path = public as $$
begin
  if to_regclass('storage.objects') is null then return; end if;
  execute $q$ update public.erasure_receipts e set files_due = '[]'::jsonb where e.files_due <> '[]'::jsonb
    and not exists (select 1 from storage.objects o where o.bucket_id = 'translator-docs' and e.files_due ? o.name) $q$;
  return query execute $q$ select o.name::text from storage.objects o where o.bucket_id = 'translator-docs'
    and exists (select 1 from public.erasure_receipts e where e.files_due ? o.name) limit 1000 $q$;
end $$;
revoke all on function public.razom_erased_files() from public, anon, authenticated;
grant execute on function public.razom_erased_files() to service_role;

notify pgrst, 'reload schema';
