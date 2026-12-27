-- =====================================================================================================
-- RAZOM · Teil 148: Profil per KI einrichten (Leistungen, Preise, Belegnummern, Zahlungsdaten, Zeitplan)
--   translator_services    eigene Leistungen eines Dolmetschers; nur er selbst sieht und ändert sie
--   services_catalog       zeigt zusätzlich die eigenen Leistungen (id „own:<uuid>“); die Spalten aus Teil 147 bleiben
--   razom_setup_apply      übernimmt den geprüften Vorschlag für das eigene Konto: alles oder nichts
--   razom_ai_setup_take    zählt KI-Anfragen: je Dolmetscher und Tag, für alle zusammen je Monat (nur service_role)
--   platform_settings      ai_setup_day_limit (10), ai_setup_month_limit (300), im Admin-Bereich änderbar
-- Der Vorschlag kommt aus der Edge Function ai-onboarding-parse. Text und Bild werden nicht gespeichert.
-- Die gemeinsame Preisliste (price_list) wird hier nie geändert, auch nicht vom Admin.
-- Baut auf Teil 140, 144, 146 und 147 auf. Kann mehrmals ausgeführt werden.
-- =====================================================================================================

-- ---------- 1. Eigene Leistungen ----------
create table if not exists public.translator_services (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title       text not null check (char_length(btrim(title)) between 1 and 120),
  item_type   text not null default 'service',
  category    text not null default 'translation',
  unit        text not null default 'hour' check (unit in ('hour', 'minute', 'quarter', 'page', 'piece', 'km', 'trip', 'fixed', 'percent')),
  price       numeric(8, 2) not null check (price between 0 and 10000),
  active      boolean not null default true,
  sort_order  integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint translator_services_type_ck check ((item_type = 'service' and category in ('translation', 'forms_docs', 'appointments'))
    or (item_type, category) in (('surcharge', 'surcharges'), ('fee', 'fees'), ('discount', 'discounts'))),
  constraint translator_services_percent_ck check (unit <> 'percent' or price <= 100)
);
create index if not exists translator_services_owner_idx on public.translator_services (owner_id, sort_order);
alter table public.translator_services enable row level security;
drop policy if exists translator_services_t148_read on public.translator_services;
create policy translator_services_t148_read on public.translator_services for select to authenticated using (owner_id = auth.uid());
drop policy if exists translator_services_t148_write on public.translator_services;
create policy translator_services_t148_write on public.translator_services for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid() and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('translator', 'admin')));
revoke all on public.translator_services from public, anon, authenticated;
grant select, insert, update, delete on public.translator_services to authenticated;

-- ---------- 2. Leistungskatalog ----------
drop view if exists public.services_catalog;
create view public.services_catalog with (security_invoker = true) as
  select p.key as id, p.key as code, coalesce(nullif(p.title_de, ''), p.name_de) as name_de, p.name_ru, p.name_uk as name_ua, p.item_type, p.category,
         case p.unit when 'fixed' then 'flat' when 'piece' then 'flat' when 'quarter' then 'per_15min' when 'percent' then 'percent' else 'per_' || p.unit end as unit, p.unit as unit_code,
         p.price as base_price, coalesce(x.price, p.price) as price, x.price is not null as own_price, p.min_eur, p.free_qty, p.note_de, p.note_ru, p.note_uk as note_ua,
         p.active and not coalesce(x.hidden, false) as is_active, p.active, p.sort as sort_order
    from public.price_list p left join public.translator_prices x on x.price_key = p.key and x.owner_id = auth.uid()
  union all
  select 'own:' || s.id, 'own:' || s.id, s.title, s.title, s.title, s.item_type, s.category,
         case s.unit when 'fixed' then 'flat' when 'piece' then 'flat' when 'quarter' then 'per_15min' when 'percent' then 'percent' else 'per_' || s.unit end, s.unit,
         s.price, s.price, true, null, null, '', '', '', s.active, true, 1000 + s.sort_order
    from public.translator_services s where s.owner_id = auth.uid();
revoke all on public.services_catalog from public, anon, authenticated;
grant select on public.services_catalog to authenticated;

-- ---------- 3. Mindestbetrag je Auftrag (Stundensatz und Takt stehen schon im Profil) ----------
alter table public.profiles add column if not exists billing_min_amount numeric(8, 2);
alter table public.profiles drop constraint if exists profiles_t148_min_ck;
alter table public.profiles add constraint profiles_t148_min_ck check (billing_min_amount is null or billing_min_amount between 0 and 1000);
-- Schritt „per KI einrichten“ gesehen oder verschoben: wird nicht noch einmal gezeigt
alter table public.profiles add column if not exists ai_setup_seen_at timestamptz;

-- ---------- 4. Grenzen für KI-Anfragen ----------
alter table public.platform_settings add column if not exists ai_setup_day_limit integer not null default 10;
alter table public.platform_settings add column if not exists ai_setup_month_limit integer not null default 300;
alter table public.platform_settings drop constraint if exists platform_settings_t148_ck;
alter table public.platform_settings add constraint platform_settings_t148_ck check (ai_setup_day_limit between 0 and 100 and ai_setup_month_limit between 0 and 100000);

-- Nur Zähler, keine Inhalte. Zeilen aus älteren Monaten werden gelöscht.
create table if not exists public.ai_setup_usage (
  day      date not null,
  user_id  uuid not null references auth.users (id) on delete cascade,
  n        integer not null default 0 check (n >= 0),
  primary key (day, user_id)
);
alter table public.ai_setup_usage enable row level security;
drop policy if exists ai_setup_usage_t148_admin on public.ai_setup_usage;
create policy ai_setup_usage_t148_admin on public.ai_setup_usage for select to authenticated using (public.razom_is_admin());
revoke all on public.ai_setup_usage from public, anon, authenticated;
grant select on public.ai_setup_usage to authenticated;

-- p_n: 1 = verbrauchen, 0 = nur nachsehen, -1 = zurückbuchen (Anbieter hat nicht geantwortet)
create or replace function public.razom_ai_setup_take(p_user uuid, p_n integer) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Europe/Berlin')::date; ld integer; lm integer; ud integer; um integer; l integer;
begin
  if p_user is null or p_n not in (1, 0, -1) then return jsonb_build_object('ok', false, 'left', 0); end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.ai_setup', 0));   -- gleichzeitige Anfragen zählen nacheinander
  select ai_setup_day_limit, ai_setup_month_limit into ld, lm from public.platform_settings order by (id::text = 'main') desc limit 1;
  ld := coalesce(ld, 10); lm := coalesce(lm, 300);
  delete from public.ai_setup_usage where day < date_trunc('month', d)::date;
  if p_n = -1 then update public.ai_setup_usage set n = greatest(n - 1, 0) where day = d and user_id = p_user; end if;
  select coalesce(sum(n), 0) into um from public.ai_setup_usage;
  select coalesce(max(n), 0) into ud from public.ai_setup_usage where day = d and user_id = p_user;
  l := greatest(least(ld - ud, lm - um), 0);
  if p_n <> 1 then return jsonb_build_object('ok', l > 0, 'left', l); end if;
  if l = 0 then return jsonb_build_object('ok', false, 'left', 0); end if;
  insert into public.ai_setup_usage (day, user_id, n) values (d, p_user, 1) on conflict (day, user_id) do update set n = public.ai_setup_usage.n + 1;
  return jsonb_build_object('ok', true, 'left', l - 1);
end $$;
revoke all on function public.razom_ai_setup_take(uuid, integer) from public, anon, authenticated;
grant execute on function public.razom_ai_setup_take(uuid, integer) to service_role;

-- ---------- 5. Vorschlag übernehmen ----------
-- p: { services: [{ id?, title, item_type, category, unit, price }], defaults: { hourly_rate, takt, min_amount },
--      numbering: [{ type, … wie razom_ws_numbering_set }], billing: { … }, schedule: { … } }
-- Es wird nur geändert, was in p steht. Ein Fehler in einem Teil macht alles rückgängig.
create or replace function public.razom_setup_apply(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); me public.profiles; x jsonb; r jsonb; pl public.price_list; sid text; pr numeric; nr integer := 0; i integer; done jsonb := '{}'; b public.translator_billing_profiles;
begin
  if uid is null then raise exception 'RAZOM_SETUP:auth'; end if;
  select * into me from public.profiles where id = uid;
  if me.role is null or me.role not in ('translator', 'admin') then raise exception 'RAZOM_SETUP:access'; end if;
  if p is null or jsonb_typeof(p) <> 'object' or length(p::text) > 60000 then raise exception 'RAZOM_SETUP:invalid'; end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.setup:' || uid::text, 0));

  -- Leistungen: bekannte Position → eigener Preis, sonst eigene Leistung
  if jsonb_typeof(p -> 'services') = 'array' and jsonb_array_length(p -> 'services') > 0 then
    if jsonb_array_length(p -> 'services') > 60 then raise exception 'RAZOM_SETUP:services'; end if;
    select coalesce(max(sort_order), 0) into i from public.translator_services where owner_id = uid;
    for x in select value from jsonb_array_elements(p -> 'services') loop
      sid := coalesce(x ->> 'id', '');
      if coalesce(x ->> 'price', '') !~ '^\d{1,5}(\.\d{1,2})?$' then raise exception 'RAZOM_SETUP:price'; end if;
      pr := (x ->> 'price')::numeric;
      pl := null; if sid <> '' and sid not like 'own:%' then select * into pl from public.price_list where key = sid; end if;
      if pl.key is not null and pl.unit = x ->> 'unit' then
        insert into public.translator_prices (owner_id, price_key, price, hidden) values (uid, pl.key, pr, false)
          on conflict (owner_id, price_key) do update set price = excluded.price, hidden = false, updated_at = now();
      elsif sid like 'own:%' then
        update public.translator_services set title = btrim(x ->> 'title'), item_type = x ->> 'item_type', category = x ->> 'category', unit = x ->> 'unit', price = pr, active = true, updated_at = now()
         where owner_id = uid and id::text = substr(sid, 5);
        if not found then raise exception 'RAZOM_SETUP:services'; end if;
      else
        i := i + 1;
        insert into public.translator_services (owner_id, title, item_type, category, unit, price, sort_order)
          values (uid, btrim(coalesce(x ->> 'title', '')), x ->> 'item_type', x ->> 'category', x ->> 'unit', pr, i);
      end if;
      nr := nr + 1;
    end loop;
    if (select count(*) from public.translator_services where owner_id = uid) > 200 then raise exception 'RAZOM_SETUP:services'; end if;
    done := done || jsonb_build_object('services', nr);
  end if;

  if jsonb_typeof(p -> 'defaults') = 'object' and p -> 'defaults' <> '{}' then
    x := p -> 'defaults';
    update public.profiles set hourly_rate = coalesce((x ->> 'hourly_rate')::numeric, hourly_rate), billing_takt = coalesce((x ->> 'takt')::integer, billing_takt),
           billing_min_amount = coalesce((x ->> 'min_amount')::numeric, billing_min_amount) where id = uid;
    done := done || '{"defaults": true}';
  end if;

  if jsonb_typeof(p -> 'numbering') = 'array' and jsonb_array_length(p -> 'numbering') > 0 then
    for x in select value from jsonb_array_elements(p -> 'numbering') loop
      select v into r from jsonb_array_elements(public.razom_ws_numbering()) v where v ->> 'type' = x ->> 'type';
      if r is null then raise exception 'RAZOM_WS:type'; end if;
      perform public.razom_ws_numbering_put(uid, r || x);   -- prüft Muster und Zähler (Teil 146)
    end loop;
    perform public.razom_ws_numbering_uniq(uid);            -- Kürzel erst am Ende vergleichen: Tauschen ist erlaubt
    insert into public.document_numbering_setup (owner_id, answered_at, mode) values (uid, now(), 'manual')
      on conflict (owner_id) do update set answered_at = now(), mode = 'manual', updated_at = now() where document_numbering_setup.answered_at is null;
    done := done || jsonb_build_object('numbering', jsonb_array_length(p -> 'numbering'));
  end if;

  if jsonb_typeof(p -> 'billing') = 'object' and p -> 'billing' <> '{}' then
    x := p -> 'billing';
    -- erste Zeile wie in Teil 140 aus dem Profil, damit § 19 und Steuernummer nicht verloren gehen
    insert into public.translator_billing_profiles (user_id, business_name, address, phone, email, is_small_business_19_ustg, tax_number, vat_id)
      select me.id, left(coalesce(nullif(btrim(me.company_name), ''), me.full_name, ''), 160), left(btrim(regexp_replace(coalesce(me.address, ''), '\s*\n\s*', ', ', 'g')), 400), left(coalesce(me.phone, ''), 40), left(coalesce(me.email, ''), 254),
             me.role <> 'translator' or coalesce(me.is_kleinunternehmer, false),
             case when upper(replace(coalesce(me.tax_number, ''), ' ', '')) ~ '^DE[0-9]{9}$' then '' else left(btrim(coalesce(me.tax_number, '')), 30) end,
             case when upper(replace(coalesce(me.tax_number, ''), ' ', '')) ~ '^DE[0-9]{9}$' then upper(replace(me.tax_number, ' ', '')) else '' end
      on conflict (user_id) do nothing;
    select * into b from public.translator_billing_profiles where user_id = uid;
    b := jsonb_populate_record(b, (select coalesce(jsonb_object_agg(e.key, e.value), '{}') from jsonb_each(x) e
      where e.value <> 'null' and e.key in ('business_name', 'address', 'phone', 'email', 'iban', 'bic', 'bank_name', 'paypal_email', 'tax_number', 'vat_id', 'is_small_business_19_ustg', 'payment_due_days')));
    update public.translator_billing_profiles set business_name = b.business_name, address = b.address, phone = b.phone, email = b.email, iban = b.iban, bic = b.bic, bank_name = b.bank_name,
           paypal_email = b.paypal_email, tax_number = b.tax_number, vat_id = b.vat_id, is_small_business_19_ustg = b.is_small_business_19_ustg, payment_due_days = b.payment_due_days where user_id = uid;
    done := done || '{"billing": true}';
  end if;

  if jsonb_typeof(p -> 'schedule') = 'object' and p -> 'schedule' <> '{}' then
    r := public.razom_schedule_set('{"link": true, "duration": 60, "buffer": 60, "hours": false, "days": [1, 2, 3, 4, 5], "from": "09:00", "to": "18:00"}'::jsonb || coalesce(me.schedule_prefs, '{}') || (p -> 'schedule'));
    if not coalesce((r ->> 'ok')::boolean, false) then raise exception 'RAZOM_SETUP:schedule'; end if;
    done := done || '{"schedule": true}';
  end if;
  update public.profiles set ai_setup_seen_at = coalesce(ai_setup_seen_at, now()) where id = uid;
  return jsonb_build_object('ok', true, 'done', done);
end $$;
revoke all on function public.razom_setup_apply(jsonb) from public, anon, authenticated;
grant execute on function public.razom_setup_apply(jsonb) to authenticated;

-- ---------- 6. Konto gelöscht: eigene Leistungen und Preise gehen mit ----------
create or replace function public.profiles_zz148_erased() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then
    delete from public.translator_services where owner_id = new.id;
    delete from public.translator_prices where owner_id = new.id;
    delete from public.ai_setup_usage where user_id = new.id;
  end if;
  return null;
end $$;
revoke all on function public.profiles_zz148_erased() from public, anon, authenticated;
drop trigger if exists profiles_zz148_erased on public.profiles;
create trigger profiles_zz148_erased after update on public.profiles for each row execute function public.profiles_zz148_erased();

-- ---------- 7. Datenkopie (Art. 15 DSGVO) mit eigenen Leistungen und Preisen, sonst wie Teil 140 ----------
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
    'own_services', public.razom_rows('translator_services', 'owner_id::text = $1', s),   -- Teil 148
    'own_prices', public.razom_rows('translator_prices', 'owner_id::text = $1', s),
    'offers', public.razom_rows('offers', 'translator_id::text = $1', s),
    'translator_documents', public.razom_rows('translator_documents', 'translator_id::text = $1', s, array['reviewed_by']),
    'invoices_issued', public.razom_rows('invoices', 'issuer_id::text = $1', s, array['render', 'app_meta', 'prev_sha256', 'chain_sha256', 'content_sha256'])));
end $$;
revoke all on function public.razom_settings_export() from public, anon;
grant execute on function public.razom_settings_export() to authenticated;

notify pgrst, 'reload schema';
