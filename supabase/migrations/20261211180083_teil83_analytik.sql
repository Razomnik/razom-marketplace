-- RAZOM · Teil 83: Super-Analytik der Plattform (Command Center im Admin) – ohne fremde Tracker, Daten in Frankfurt.
--
-- Datenschutz (DSGVO / TDDDG):
--   * Keine personenbezogenen Daten in den Ereignissen: keine Nutzer-ID, keine IP, keine Telegram-ID, keine Freitexte.
--     Eine Sitzung = zufällige ID, die nur im Arbeitsspeicher der geöffneten App existiert (kein Cookie/localStorage →
--     kein Zugriff auf das Endgerät im Sinne von § 25 TDDDG). Rechtsgrundlage: Art. 6 Abs. 1 lit. f DSGVO.
--   * Fehlermeldungen werden in der App und hier noch einmal von E-Mail-Adressen, Telefonnummern und langen Zahlen bereinigt.
--   * Speicherdauer: Ereignisse 180 Tage, Fehler 90 Tage (pg_cron).
--   * Schreiben nur über RPC razom_track (Liste erlaubter Ereignisse, max. 50 je Aufruf, Rate Limit je IP-Hash).
--     Lesen nur der Admin (festgelegte Telegram-ID, razom_is_admin) über razom_analytics.

-- ---------- Tabellen ----------
create table if not exists public.analytics_events (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  sid text not null check (char_length(sid) between 8 and 40),     -- zufällige Sitzungs-ID (nur im Speicher der App)
  name text not null check (name in ('app_open', 'tab_view', 'form_started', 'form_filled', 'photo_ocr_used', 'ai_helper_opened',
                                     'order_submitted', 'feature_click')),
  platform text not null default '' check (char_length(platform) <= 20),   -- tg_ios | tg_android | tg_desktop | pwa | web
  lang text not null default '' check (char_length(lang) <= 4),
  screen text not null default '' check (char_length(screen) <= 30),
  props jsonb not null default '{}'::jsonb check (pg_column_size(props) <= 600)   -- z. B. {"tab":"gesuch"}, {"f":"map"}, {"ms":1200}, {"src":"ref"}
);
create index if not exists analytics_events_created_idx on public.analytics_events (created_at);
create index if not exists analytics_events_name_idx on public.analytics_events (name, created_at);
alter table public.analytics_events enable row level security;
revoke all on public.analytics_events from anon, authenticated;
grant select, delete on public.analytics_events to authenticated;
drop policy if exists analytics_events_admin_read on public.analytics_events;
create policy analytics_events_admin_read on public.analytics_events for select to authenticated using (public.razom_is_admin());
drop policy if exists analytics_events_admin_delete on public.analytics_events;
create policy analytics_events_admin_delete on public.analytics_events for delete to authenticated using (public.razom_is_admin());

create table if not exists public.client_error_logs (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  sid text not null default '' check (char_length(sid) <= 40),
  kind text not null check (kind in ('js', 'net', 'slow')),
  message text not null default '' check (char_length(message) <= 300),
  screen text not null default '' check (char_length(screen) <= 30),
  platform text not null default '' check (char_length(platform) <= 20),
  ms integer,                                                       -- Dauer bei „slow“/„net“
  resolved boolean not null default false
);
create index if not exists client_error_logs_created_idx on public.client_error_logs (created_at);
alter table public.client_error_logs enable row level security;
revoke all on public.client_error_logs from anon, authenticated;
grant select, update, delete on public.client_error_logs to authenticated;
drop policy if exists client_error_logs_admin_read on public.client_error_logs;
create policy client_error_logs_admin_read on public.client_error_logs for select to authenticated using (public.razom_is_admin());
drop policy if exists client_error_logs_admin_update on public.client_error_logs;
create policy client_error_logs_admin_update on public.client_error_logs for update to authenticated using (public.razom_is_admin()) with check (public.razom_is_admin());
drop policy if exists client_error_logs_admin_delete on public.client_error_logs;
create policy client_error_logs_admin_delete on public.client_error_logs for delete to authenticated using (public.razom_is_admin());

-- ---------- Text bereinigen (keine personenbezogenen Daten in Fehlermeldungen) ----------
create or replace function public.razom_scrub(p text, n int) returns text
  language sql immutable set search_path = public as $$
  select left(regexp_replace(regexp_replace(regexp_replace(coalesce(p, ''),
    '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '[mail]', 'g'),
    '\+?\d[\d \-/()]{6,}\d', '[nr]', 'g'),
    '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', '[id]', 'gi'), n);
$$;

-- ---------- Schreiben: Ereignisse und Fehler im Paket ----------
create or replace function public.razom_track(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  ev jsonb; n int := 0; e int := 0; ip text; ok boolean := true;
  names text[] := array['app_open', 'tab_view', 'form_started', 'form_filled', 'photo_ocr_used', 'ai_helper_opened', 'order_submitted', 'feature_click'];
begin
  begin
    ip := split_part(coalesce(current_setting('request.headers', true)::json ->> 'x-forwarded-for', ''), ',', 1);
  exception when others then ip := '';
  end;
  begin
    ok := public.razom_rate_hit('trk:' || md5('razom-trk:' || coalesce(ip, '')), 120, 60);   -- 120 Pakete/Minute je IP
  exception when others then ok := true;
  end;
  if not ok then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  for ev in select * from jsonb_array_elements(coalesce(p -> 'events', '[]'::jsonb)) limit 50 loop
    if (ev ->> 'name') = any(names) and char_length(coalesce(ev ->> 'sid', '')) between 8 and 40 then
      insert into public.analytics_events (sid, name, platform, lang, screen, props)
      values (left(ev ->> 'sid', 40), ev ->> 'name', left(coalesce(ev ->> 'platform', ''), 20), left(coalesce(ev ->> 'lang', ''), 4),
              left(coalesce(ev ->> 'screen', ''), 30),
              case when jsonb_typeof(ev -> 'props') = 'object' and pg_column_size(ev -> 'props') <= 600 then
                (select coalesce(jsonb_object_agg(k, case when jsonb_typeof(v) = 'string' then to_jsonb(public.razom_scrub(v #>> '{}', 60)) else v end), '{}'::jsonb)
                   from jsonb_each(ev -> 'props') as x(k, v) where k ~ '^[a-z_]{1,12}$' and jsonb_typeof(v) in ('string', 'number', 'boolean'))
              else '{}'::jsonb end);
      n := n + 1;
    end if;
  end loop;
  for ev in select * from jsonb_array_elements(coalesce(p -> 'errors', '[]'::jsonb)) limit 10 loop
    if (ev ->> 'kind') in ('js', 'net', 'slow') then
      insert into public.client_error_logs (sid, kind, message, screen, platform, ms)
      values (left(coalesce(ev ->> 'sid', ''), 40), ev ->> 'kind', public.razom_scrub(ev ->> 'message', 300), left(coalesce(ev ->> 'screen', ''), 30),
              left(coalesce(ev ->> 'platform', ''), 20), case when (ev ->> 'ms') ~ '^\d{1,7}$' then (ev ->> 'ms')::int end);
      e := e + 1;
    end if;
  end loop;
  return jsonb_build_object('ok', true, 'events', n, 'errors', e);
end $$;
revoke all on function public.razom_track(jsonb) from public;
grant execute on function public.razom_track(jsonb) to anon, authenticated, service_role;

-- ---------- Lesen: ein Bericht für den Zeitraum (inkl. Vorperiode für ±%) ----------
create or replace function public.razom_analytics(p_from timestamptz, p_to timestamptz) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  f timestamptz := coalesce(p_from, '2020-01-01'::timestamptz);
  t timestamptz := coalesce(p_to, now());
  pf timestamptz := f - (t - f);
  r jsonb;
begin
  if not public.razom_is_admin() then raise exception 'Nur für Admins'; end if;
  with
  ev as (select * from public.analytics_events where created_at >= f and created_at < t),
  evp as (select * from public.analytics_events where created_at >= pf and created_at < f),
  od as (select * from public.orders where created_at >= f and created_at < t),
  odp as (select * from public.orders where created_at >= pf and created_at < f),
  -- Umsatz: Bruttobetrag (Stripe) oder vom Admin festgelegter Endbetrag (estimate_min, Teil 78)
  money as (
    select
      coalesce(sum(coalesce(o.gross_amount, o.estimate_min)) filter (where o.created_at >= f and o.created_at < t and o.status not in ('storniert')), 0) as rev,
      count(*) filter (where o.created_at >= f and o.created_at < t and o.status not in ('storniert') and coalesce(o.gross_amount, o.estimate_min) > 0) as rev_n,
      coalesce(sum(coalesce(o.gross_amount, o.estimate_min)) filter (where o.created_at >= pf and o.created_at < f and o.status not in ('storniert')), 0) as rev_p,
      count(*) filter (where o.created_at >= pf and o.created_at < f and o.status not in ('storniert') and coalesce(o.gross_amount, o.estimate_min) > 0) as rev_pn
    from public.orders o where o.created_at >= pf and o.created_at < t
  )
  select jsonb_build_object(
    'from', f, 'to', t,
    'visits', (select count(*) from ev where name = 'app_open'),
    'visits_prev', (select count(*) from evp where name = 'app_open'),
    'active_clients', (select count(*) from auth.users u join public.profiles p on p.id = u.id where p.role = 'client' and u.last_sign_in_at >= f and u.last_sign_in_at < t),
    'clients_ordering', (select count(distinct client_id) from od),
    'clients_ordering_prev', (select count(distinct client_id) from odp),
    'orders', (select count(*) from od),
    'orders_prev', (select count(*) from odp),
    'orders_storno', (select count(*) from od where status = 'storniert'),
    'revenue', (select rev from money), 'revenue_n', (select rev_n from money),
    'revenue_prev', (select rev_p from money), 'revenue_prev_n', (select rev_pn from money),
    'invoices_open_eur', (select coalesce(sum(gross_total), 0) from public.invoices where kind = 'invoice' and payment_status = 'offen' and cancels_invoice_id is null),
    'invoices_open_n', (select count(*) from public.invoices where kind = 'invoice' and payment_status = 'offen' and cancels_invoice_id is null),
    'subs_active', (select count(*) from public.clients where sub_status = 'active' and (sub_until is null or sub_until >= current_date)),
    'coupons_used', (select count(*) from public.client_coupons where is_used and used_at >= f and used_at < t),
    'coupons_used_prev', (select count(*) from public.client_coupons where is_used and used_at >= pf and used_at < f),
    'funnel', jsonb_build_object(
      'open', (select count(distinct sid) from ev where name = 'app_open'),
      'form', (select count(distinct sid) from ev where name = 'form_started' or (name = 'tab_view' and props ->> 'tab' = 'gesuch')),
      'filled', (select count(distinct sid) from ev where name = 'form_filled'),
      'sent', (select count(distinct sid) from ev where name = 'order_submitted')),
    'funnel_extra', jsonb_build_object(
      'photo', (select count(distinct sid) from ev where name = 'photo_ocr_used'),
      'ai', (select count(distinct sid) from ev where name = 'ai_helper_opened')),
    'top_places', (select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb) from (
        select left(btrim(coalesce(nullif(estimate_breakdown ->> 'place', ''), '')), 60) as k, count(*) as n
        from od where coalesce(estimate_breakdown ->> 'place', '') <> '' group by 1 order by 2 desc limit 10) x),
    'top_cities', (select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb) from (
        select coalesce(nullif(btrim(city), ''), postal_code) as k, sum(use_count)::int as n
        from public.saved_addresses where last_used_at >= f and coalesce(nullif(btrim(city), ''), postal_code) <> '' group by 1 order by 2 desc limit 10) x),
    'top_plz', (select coalesce(jsonb_agg(x order by x.n desc), '[]'::jsonb) from (
        select postal_code as k, sum(use_count)::int as n from public.saved_addresses
        where last_used_at >= f and postal_code ~ '^\d{5}$' group by 1 order by 2 desc limit 10) x),
    'langs_orders', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(nullif(language, ''), '–') as k, count(*) as n from od group by 1) x),
    'langs_app', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(nullif(lang, ''), '–') as k, count(*) as n from ev where name = 'app_open' group by 1) x),
    'platforms', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(nullif(platform, ''), '–') as k, count(*) as n from ev where name = 'app_open' group by 1) x),
    'features', (select coalesce(jsonb_object_agg(k, n), '{}'::jsonb) from (select coalesce(props ->> 'f', '–') as k, count(*) as n from ev where name = 'feature_click' group by 1) x),
    'heat_orders', (select coalesce(jsonb_agg(jsonb_build_array(d, h, n)), '[]'::jsonb) from (
        select extract(isodow from created_at at time zone 'Europe/Berlin')::int as d, extract(hour from created_at at time zone 'Europe/Berlin')::int as h, count(*) as n
        from od group by 1, 2) x),
    'heat_visits', (select coalesce(jsonb_agg(jsonb_build_array(d, h, n)), '[]'::jsonb) from (
        select extract(isodow from created_at at time zone 'Europe/Berlin')::int as d, extract(hour from created_at at time zone 'Europe/Berlin')::int as h, count(*) as n
        from ev where name = 'app_open' group by 1, 2) x),
    'sessions', (select count(distinct sid) from ev),
    'sessions_err', (select count(distinct e.sid) from public.client_error_logs e where e.created_at >= f and e.created_at < t and e.kind in ('js', 'net') and e.sid <> ''),
    'load_ms_avg', (select round(avg((props ->> 'ms')::numeric)) from ev where name = 'app_open' and (props ->> 'ms') ~ '^\d{1,6}$'),
    'load_ms_p90', (select percentile_cont(0.9) within group (order by (props ->> 'ms')::numeric) from ev where name = 'app_open' and (props ->> 'ms') ~ '^\d{1,6}$'),
    'errors_n', (select count(*) from public.client_error_logs where created_at >= f and created_at < t),
    'errors', (select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) from (
        select id, created_at, kind, message, screen, platform, ms, resolved from public.client_error_logs
        where not resolved order by created_at desc limit 25) x)
  ) into r;
  return r;
end $$;
revoke all on function public.razom_analytics(timestamptz, timestamptz) from public, anon;
grant execute on function public.razom_analytics(timestamptz, timestamptz) to authenticated, service_role;

create or replace function public.razom_errors_resolve(p_ids bigint[]) returns integer
  language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not public.razom_is_admin() then raise exception 'Nur für Admins'; end if;
  update public.client_error_logs set resolved = true where not resolved and (p_ids is null or id = any(p_ids));
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.razom_errors_resolve(bigint[]) from public, anon;
grant execute on function public.razom_errors_resolve(bigint[]) to authenticated, service_role;

-- ---------- Speicherdauer ----------
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-analytics-retention', '41 3 * * *', $job$
      delete from public.analytics_events where created_at < now() - interval '180 days';
      delete from public.client_error_logs where created_at < now() - interval '90 days'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 83: Zeitplan nicht angelegt (%).', sqlerrm;
end $$;
