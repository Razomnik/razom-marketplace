-- =====================================================================================
-- RAZOM · Teil 138: Bewertungen, Ankunftsstatus, Zahlung bestätigt, Kennzahlen im Katalog,
--                   Prioritätszugang (neue Anfragen in Wellen)
--   1. reviews – eine Bewertung je erledigtem Auftrag. Schreiben: nur der Kunde des Auftrags (RLS). Lesen: alle, auch Gäste,
--      aber nur Sterne, Text und Datum. client_id und order_id sind für niemanden über die Tabelle lesbar (Spaltenrechte).
--      „Erledigt“ heißt in RAZOM abgeschlossen oder bezahlt (der Wert completed wird ebenfalls anerkannt).
--   2. orders.checkin_status / checkin_updated_at – setzt nur der Dolmetscher des Auftrags, die Uhrzeit setzt der Server.
--   3. orders.paid_confirmed_at / paid_method – „Geld erhalten“ durch den Dolmetscher (RPC), nie über Stripe-Zahlungen.
--   4. avg_rating, reviews_count, completed_orders_count, id_checked, b2_checked in razom_public_translators.
--   5. translator_priority (Punkte 0–100) und Wellen: platform_settings.priority_waves (Standard AUS) und priority_window_min.
-- Mehrfach ausführbar. Ändert nichts am Verhalten der laufenden Kunden-App und des Bots, solange priority_waves = false ist.
-- =====================================================================================

do $$ begin
  if to_regprocedure('public.razom_market_orders()') is null then raise exception 'Bitte zuerst die SQL-Datei zu Teil 136 ausführen, dann diese.'; end if;
end $$;

-- ---------- 1. Bewertungen ----------
create table if not exists public.reviews (
  id            uuid primary key default gen_random_uuid(),
  order_id      text not null unique,
  client_id     uuid default auth.uid() references public.profiles(id) on delete set null,
  translator_id uuid not null references public.profiles(id) on delete cascade,
  rating        smallint not null check (rating between 1 and 5),
  comment       text not null default '' check (char_length(comment) <= 500),
  created_at    timestamptz not null default now(),
  hidden_at     timestamptz,                 -- von RAZOM ausgeblendet (unwahr / rechtswidrig, Art. 16 f. DSA)
  hidden_reason text not null default ''
);
create index if not exists reviews_translator_idx on public.reviews (translator_id, created_at desc) where hidden_at is null;
create index if not exists orders_translator_idx on public.orders (translator_id);
alter table public.reviews enable row level security;

-- Beginn des Termins (Europe/Berlin); null ohne gültiges Datum
create or replace function public.razom_order_start(j jsonb) returns timestamptz
  language plpgsql stable set search_path = public as $$
declare d text := left(coalesce(j ->> 'order_date', ''), 10); z text := left(coalesce(j ->> 'event_time', ''), 5);
begin
  if d !~ '^\d{4}-\d{2}-\d{2}$' then return null; end if;
  if z !~ '^\d{2}:\d{2}$' then z := '12:00'; end if;
  return (d || ' ' || z)::timestamp at time zone 'Europe/Berlin';
exception when others then return null;
end $$;
revoke all on function public.razom_order_start(jsonb) from public, anon, authenticated;

create or replace function public.razom_order_done(p_status text) returns boolean
  language sql immutable set search_path = public as $$ select coalesce(p_status, '') in ('abgeschlossen', 'bezahlt', 'completed') $$;
revoke all on function public.razom_order_done(text) from public, anon;
grant execute on function public.razom_order_done(text) to authenticated, service_role;

-- Darf der Angemeldete diesen Auftrag bewerten? Eigener, erledigter Auftrag mit genau diesem Dolmetscher, Termin hat begonnen.
create or replace function public.razom_review_ok(p_order text, p_translator uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and p_translator is not null and p_translator <> auth.uid() and exists (
    select 1 from public.orders o
     where o.id::text = p_order and o.client_id::text = auth.uid()::text and o.translator_id::text = p_translator::text
       and public.razom_order_done(o.status) and coalesce(public.razom_order_start(to_jsonb(o)) <= now(), true));
$$;
revoke all on function public.razom_review_ok(text, uuid) from public, anon;
grant execute on function public.razom_review_ok(text, uuid) to authenticated;

drop policy if exists reviews_read on public.reviews;
create policy reviews_read on public.reviews for select to anon, authenticated using (hidden_at is null);
drop policy if exists reviews_client_insert on public.reviews;
create policy reviews_client_insert on public.reviews for insert to authenticated
  with check (client_id = auth.uid() and hidden_at is null and public.razom_review_ok(order_id, translator_id));
revoke all on public.reviews from anon, authenticated;
grant select (id, translator_id, rating, comment, created_at) on public.reviews to anon, authenticated;
grant insert (order_id, translator_id, rating, comment) on public.reviews to authenticated;
drop trigger if exists rate138_reviews on public.reviews;
create trigger rate138_reviews before insert on public.reviews for each row execute function public.razom_rate_trg('review', 10, 30);

-- Eigene Bewertungen des Kunden mit Auftragsnummer („schon bewertet“)
create or replace function public.razom_my_reviews() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('order_id', order_id, 'rating', rating, 'comment', comment, 'created_at', created_at) order by created_at desc), '[]'::jsonb)
    from public.reviews where client_id = auth.uid();
$$;
revoke all on function public.razom_my_reviews() from public, anon;
grant execute on function public.razom_my_reviews() to authenticated;

-- Verwaltung: alle Bewertungen eines Dolmetschers, ausblenden / wieder einblenden
create or replace function public.razom_reviews_admin(p_translator uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'order_id', order_id, 'rating', rating, 'comment', comment,
           'created_at', created_at, 'hidden_at', hidden_at, 'hidden_reason', hidden_reason) order by created_at desc)
      from public.reviews where translator_id = p_translator), '[]'::jsonb);
end $$;
revoke all on function public.razom_reviews_admin(uuid) from public, anon;
grant execute on function public.razom_reviews_admin(uuid) to authenticated;

create or replace function public.razom_review_hide(p_id uuid, p_hide boolean, p_reason text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  update public.reviews set hidden_at = case when p_hide then now() end, hidden_reason = case when p_hide then left(coalesce(p_reason, ''), 300) else '' end
   where id = p_id;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.razom_review_hide(uuid, boolean, text) from public, anon;
grant execute on function public.razom_review_hide(uuid, boolean, text) to authenticated;

-- Kontolöschung (Art. 17 DSGVO): Text und Bezug zum Kunden weg, Sterne bleiben anonym; Bewertungen über einen gelöschten Dolmetscher weg
create or replace function public.razom_t138_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then
    update public.reviews set comment = '', client_id = null where client_id = new.id;
    delete from public.reviews where translator_id = new.id;
    delete from public.translator_drops where translator_id = new.id;
    delete from public.translator_priority where translator_id = new.id;
  end if;
  return new;
end $$;
revoke all on function public.razom_t138_erase() from public, anon, authenticated;

-- Datenkopie (Art. 15 / 20 DSGVO) um die eigenen Bewertungen (Kunde) und die eigene Priorität (Dolmetscher) ergänzen
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t137()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t137; end if;
end $$;
revoke all on function public.razom_my_data_export_t137() from public, anon, authenticated;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t137(); s text := auth.uid()::text;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  r := jsonb_set(r, '{data,reviews}', public.razom_rows('reviews', 'client_id::text = $1', s));
  r := jsonb_set(r, '{data,translator_priority}', public.razom_rows('translator_priority', 'translator_id::text = $1', s));
  return jsonb_set(r, '{data,translator_drops}', public.razom_rows('translator_drops', 'translator_id::text = $1', s));
end $$;
revoke all on function public.razom_my_data_export() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;

-- ---------- 2. Ankunftsstatus, Zahlung bestätigt ----------
alter table public.orders add column if not exists checkin_status text;
alter table public.orders add column if not exists checkin_updated_at timestamptz;
alter table public.orders add column if not exists checkin_first_at timestamptz;      -- erster Status, zählt für die Priorität
alter table public.orders add column if not exists paid_confirmed_at timestamptz;     -- Dolmetscher: „Geld erhalten“
alter table public.orders add column if not exists paid_method text;
alter table public.orders add column if not exists wave_sent_at timestamptz;          -- Telegram-Nachricht an die erste Welle (nur Server)
do $$ begin
  alter table public.orders add constraint orders_checkin_ok check (checkin_status is null or checkin_status in ('on_the_way', 'arrived', 'waiting', 'late_10'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.orders add constraint orders_paid_method_ok check (paid_method is null or paid_method in ('bar', 'ueberweisung', 'karte'));
exception when duplicate_object then null; end $$;

create or replace function public.orders_zz138_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin();
begin
  if tg_op = 'INSERT' then
    if not priv then
      new.checkin_status := null; new.checkin_updated_at := null; new.checkin_first_at := null;
      new.paid_confirmed_at := null; new.paid_method := null; new.wave_sent_at := null;
    end if;
    return new;
  end if;
  if not priv and coalesce(current_setting('razom.paid138', true), '') <> '1' then
    new.paid_confirmed_at := old.paid_confirmed_at; new.paid_method := old.paid_method;
  end if;
  if not priv then new.wave_sent_at := old.wave_sent_at; end if;
  -- anderer Dolmetscher oder wieder offen: der alte Status gilt nicht mehr
  if new.translator_id is distinct from old.translator_id or new.status = 'offen' then
    new.checkin_status := null; new.checkin_updated_at := null; new.checkin_first_at := null;
    return new;
  end if;
  if new.checkin_status is distinct from old.checkin_status then
    if not priv and (old.translator_id::text is distinct from auth.uid()::text or old.status is distinct from 'angenommen') then
      new.checkin_status := old.checkin_status;
    end if;
  end if;
  if new.checkin_status is distinct from old.checkin_status then
    new.checkin_updated_at := now();
    new.checkin_first_at := coalesce(old.checkin_first_at, now());
  else
    new.checkin_updated_at := old.checkin_updated_at; new.checkin_first_at := old.checkin_first_at;
  end if;
  return new;
end $$;
revoke all on function public.orders_zz138_guard() from public, anon, authenticated;
drop trigger if exists orders_zz138_guard on public.orders;
create trigger orders_zz138_guard before insert or update on public.orders for each row execute function public.orders_zz138_guard();

-- Dolmetscher bestätigt den Erhalt des Geldes (bar, Überweisung, Karte). p_method leer = zurücknehmen.
create or replace function public.razom_order_paid(p_order text, p_method text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; m text := nullif(btrim(coalesce(p_method, '')), '');
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if m is not null and m not in ('bar', 'ueberweisung', 'karte') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select id, translator_id, status, to_jsonb(x) ->> 'payment_status' as ps into o from public.orders x where x.id::text = p_order for update;
  if not found or o.translator_id::text is distinct from auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if not public.razom_order_done(o.status) then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if coalesce(o.ps, '') in ('escrow_held', 'paid_out', 'refunded') then return jsonb_build_object('ok', false, 'reason', 'online'); end if;
  perform set_config('razom.paid138', '1', true);
  update public.orders set paid_confirmed_at = case when m is not null then now() end, paid_method = m where id::text = p_order;
  perform set_config('razom.paid138', '', true);
  return jsonb_build_object('ok', true, 'method', m, 'at', case when m is not null then now() end);
end $$;
revoke all on function public.razom_order_paid(text, text) from public, anon;
grant execute on function public.razom_order_paid(text, text) to authenticated;

-- ---------- 3. Geprüft: Ausweis (ID) und Deutsch B2 – setzt nur die Verwaltung ----------
alter table public.profiles add column if not exists id_checked boolean not null default false;
alter table public.profiles add column if not exists b2_checked boolean not null default false;
create or replace function public.profiles_zz138_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if tg_op = 'INSERT' then new.id_checked := false; new.b2_checked := false;
  else new.id_checked := old.id_checked; new.b2_checked := old.b2_checked; end if;
  return new;
end $$;
revoke all on function public.profiles_zz138_guard() from public, anon, authenticated;
drop trigger if exists profiles_zz138_guard on public.profiles;
create trigger profiles_zz138_guard before insert or update on public.profiles for each row execute function public.profiles_zz138_guard();

-- ---------- 4. Kennzahlen ----------
create or replace function public.razom_translator_stats(p_ids uuid[] default null)
  returns table (translator_id uuid, avg_rating numeric, reviews_count integer, completed_orders_count integer)
  language sql stable security definer set search_path = public as $$
  with p as (
    select x.id from public.profiles x
     where x.role in ('translator', 'admin') and (p_ids is null or x.id = any (p_ids))
       and ((x.role = 'translator' and coalesce(x.is_verified, false) and not coalesce((to_jsonb(x) ->> 'suspended')::boolean, false))
            or x.id = auth.uid() or public.razom_is_admin()
            or exists (select 1 from public.orders o where o.translator_id::text = x.id::text and o.client_id::text = auth.uid()::text)))
  select p.id, r.a, coalesce(r.n, 0)::integer, coalesce(d.n, 0)::integer
    from p
    left join (select v.translator_id as tid, round(avg(v.rating), 2) as a, count(*) as n from public.reviews v where v.hidden_at is null group by 1) r on r.tid = p.id
    left join (select o.translator_id::text as tid, count(*) as n from public.orders o where o.translator_id is not null and public.razom_order_done(o.status) group by 1) d on d.tid = p.id::text;
$$;
revoke all on function public.razom_translator_stats(uuid[]) from public;
grant execute on function public.razom_translator_stats(uuid[]) to anon, authenticated, service_role;

-- Katalog wie Teil 129, dazu Prüfzeichen und Kennzahlen
create or replace function public.razom_public_translators(p_id uuid default null) returns setof jsonb
  language sql stable security definer set search_path = public as $$
  select (select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) from jsonb_each(to_jsonb(p)) as e(k, v)
           where e.k in ('id', 'role', 'full_name', 'is_sworn', 'sworn_court', 'is_verified', 'has_tax_number', 'verified_diploma',
                         'avatar_base64', 'languages', 'services', 'city', 'subscription_plan', 'postal_code', 'bundesland',
                         'free_travel_km', 'max_travel_km', 'online_only', 'specializations', 'service_cities', 'custom_tariffs',
                         'is_kleinunternehmer', 'bdue_member', 'bdue_verified', 'hourly_rate', 'km_rate', 'page_rate', 'billing_takt',
                         'availability', 'away_until', 'availability_note', 'sworn_kind', 'sworn_status', 'verified_docs',
                         'bio_de', 'bio_ua', 'bio_ru', 'promo_tagline', 'is_online_radar', 'radar_since', 'suspended',
                         'accepts_urgent', 'remote_available', 'remote_price', 'id_checked', 'b2_checked'))
         || jsonb_build_object('avg_rating', s.avg_rating, 'reviews_count', coalesce(s.reviews_count, 0), 'completed_orders_count', coalesce(s.completed_orders_count, 0))
    from public.profiles p
    left join public.razom_translator_stats(case when p_id is null then null else array[p_id] end) s on s.translator_id = p.id
   where p.role = 'translator' and coalesce(p.is_verified, false)
     and not coalesce((to_jsonb(p) ->> 'suspended')::boolean, false)
     and (p_id is null or p.id = p_id)
   order by p.created_at nulls last
   limit 500;
$$;
revoke all on function public.razom_public_translators(uuid) from public;
grant execute on function public.razom_public_translators(uuid) to anon, authenticated, service_role;

-- ---------- 5. Priorität und Wellen ----------
alter table public.platform_settings add column if not exists priority_waves boolean not null default false;
alter table public.platform_settings add column if not exists priority_window_min integer not null default 15;
alter table public.platform_settings add column if not exists priority_since timestamptz not null default now();   -- ab hier zählen die Ankunftsstatus
do $$ begin
  alter table public.platform_settings add constraint platform_settings_window_ok check (priority_window_min between 5 and 60);
exception when duplicate_object then null; end $$;

create table if not exists public.translator_priority (
  translator_id  uuid primary key references public.profiles(id) on delete cascade,
  priority_score integer not null default 0 check (priority_score between 0 and 100),
  parts          jsonb not null default '{}'::jsonb,
  updated_at     timestamptz not null default now()
);
alter table public.translator_priority enable row level security;
drop policy if exists translator_priority_read on public.translator_priority;
create policy translator_priority_read on public.translator_priority for select to authenticated using (translator_id = auth.uid() or public.razom_is_admin());
revoke all on public.translator_priority from anon, authenticated;
grant select on public.translator_priority to authenticated;

-- Rückgaben durch den Dolmetscher selbst (Absage des Kunden oder Umbuchung durch RAZOM zählt nicht)
create table if not exists public.translator_drops (
  id            uuid primary key default gen_random_uuid(),
  translator_id uuid not null references public.profiles(id) on delete cascade,
  order_id      text not null,
  hours_before  numeric,
  created_at    timestamptz not null default now()
);
create index if not exists translator_drops_idx on public.translator_drops (translator_id, created_at desc);
alter table public.translator_drops enable row level security;
drop policy if exists translator_drops_read on public.translator_drops;
create policy translator_drops_read on public.translator_drops for select to authenticated using (translator_id = auth.uid() or public.razom_is_admin());
revoke all on public.translator_drops from anon, authenticated;
grant select on public.translator_drops to authenticated;
drop trigger if exists razom_t138_erase on public.profiles;
create trigger razom_t138_erase after update on public.profiles for each row execute function public.razom_t138_erase();

-- Punkte 0–100 aus den letzten 180 Tagen: Aufträge 30, Bewertung 25, Zuverlässigkeit 25, Status und Abschluss rechtzeitig 20.
-- Neue Dolmetscher starten in der Mitte (rund 57), „hoch“ ab 70.
create or replace function public.razom_priority_calc(p_id uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  r record; j jsonb; st timestamptz; fin timestamptz; since timestamptz; dur numeric;
  done integer := 0; stuck integer := 0; late integer := 0; ok integer := 0; cnt integer := 0; rn integer := 0; rs numeric := 0;
  a numeric; b numeric; c numeric; d numeric;
begin
  select min(priority_since) into since from public.platform_settings;
  for r in select to_jsonb(o) - array['source_doc_base64', 'translated_doc_base64', 'ai_transcript'] as j from public.orders o
            where o.translator_id::text = p_id::text and o.created_at > now() - interval '210 days' loop
    j := r.j; st := public.razom_order_start(j);
    if st is null or st < now() - interval '180 days' then continue; end if;
    dur := case when coalesce(j ->> 'duration_minutes', '') ~ '^\d+(\.\d+)?$' then (j ->> 'duration_minutes')::numeric else 60 end;
    fin := st + make_interval(mins => dur::integer) + interval '24 hours';
    if public.razom_order_done(j ->> 'status') then done := done + 1;
    elsif j ->> 'status' = 'angenommen' and fin < now() then stuck := stuck + 1;
    else continue; end if;
    if since is null or st < since then continue; end if;
    cnt := cnt + 1;
    if public.razom_order_done(j ->> 'status') and coalesce(nullif(j ->> 'completed_at', '')::timestamptz <= fin, false) then ok := ok + 1; end if;
    if coalesce(j ->> 'service_type', 'oral_onsite') = 'oral_onsite' then
      cnt := cnt + 1;
      if coalesce(nullif(j ->> 'checkin_first_at', '')::timestamptz <= st + interval '10 minutes', false) then ok := ok + 1; end if;
    end if;
  end loop;
  select count(*) into late from public.translator_drops where translator_id = p_id and created_at > now() - interval '180 days' and hours_before < 24;
  select count(*), coalesce(sum(rating), 0) into rn, rs from public.reviews where translator_id = p_id and hidden_at is null;
  a := 30.0 * least(done, 15) / 15;
  b := 25.0 * ((rs + 3 * 4.5) / (rn + 3) - 1) / 4;
  c := 25.0 * (done + 2) / (done + 2 + 2 * late + stuck);
  d := 20.0 * (ok + 1) / (cnt + 2);
  return jsonb_build_object('score', least(100, greatest(0, round(a + b + c + d)))::integer, 'done', done, 'late_drops', late, 'stuck', stuck,
    'on_time', ok, 'checked', cnt, 'reviews', rn, 'points', jsonb_build_object('orders', round(a), 'rating', round(b), 'reliability', round(c), 'discipline', round(d)));
end $$;
revoke all on function public.razom_priority_calc(uuid) from public, anon, authenticated;
grant execute on function public.razom_priority_calc(uuid) to service_role;

create or replace function public.razom_priority_refresh(p_id uuid default null) returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  insert into public.translator_priority as t (translator_id, priority_score, parts, updated_at)
  select x.id, (x.v ->> 'score')::integer, x.v, now()
    from (select p.id, public.razom_priority_calc(p.id) as v from public.profiles p
           where p.role = 'translator' and coalesce(p.is_verified, false) and (p_id is null or p.id = p_id)) x
  on conflict (translator_id) do update set priority_score = excluded.priority_score, parts = excluded.parts, updated_at = now();
  get diagnostics n = row_count;
  if p_id is null then delete from public.translator_drops where created_at < now() - interval '12 months'; end if;
  return n;
end $$;
revoke all on function public.razom_priority_refresh(uuid) from public, anon, authenticated;
grant execute on function public.razom_priority_refresh(uuid) to service_role;

-- Rückgabe merken und Punkte nach Abschluss / Rückgabe / Bewertung neu berechnen; ein Fehler hier darf den Auftrag nie blockieren
create or replace function public.orders_zz138_priority() returns trigger
  language plpgsql security definer set search_path = public as $$
declare st timestamptz;
begin
  if old.translator_id is null then return null; end if;
  begin
    if old.status = 'angenommen' and old.translator_id::text = auth.uid()::text
       and (new.translator_id is distinct from old.translator_id or new.status in ('offen', 'storniert')) then
      st := public.razom_order_start(to_jsonb(old));
      insert into public.translator_drops (translator_id, order_id, hours_before)
      values (old.translator_id::text::uuid, old.id::text, round((extract(epoch from st - now()) / 3600)::numeric, 1));
    end if;
    if new.status is distinct from old.status or new.translator_id is distinct from old.translator_id then
      perform public.razom_priority_refresh(old.translator_id::text::uuid);
    end if;
  exception when others then raise warning 'Teil 138 Priorität: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.orders_zz138_priority() from public, anon, authenticated;
drop trigger if exists orders_zz138_priority on public.orders;
create trigger orders_zz138_priority after update of status, translator_id on public.orders for each row execute function public.orders_zz138_priority();

create or replace function public.reviews_zz138_priority() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  begin perform public.razom_priority_refresh(new.translator_id); exception when others then raise warning 'Teil 138 Priorität: %', sqlerrm; end;
  return null;
end $$;
revoke all on function public.reviews_zz138_priority() from public, anon, authenticated;
drop trigger if exists reviews_zz138_priority on public.reviews;
create trigger reviews_zz138_priority after insert or update on public.reviews for each row execute function public.reviews_zz138_priority();

-- Passt der Dolmetscher zur Anfrage? Sprache und, bei Terminen vor Ort, Stadt (eigene oder weitere Einsatzstadt)
create or replace function public.razom_wave_fit(p_order jsonb, p_profile jsonb) returns boolean
  language sql immutable set search_path = public as $$
  select coalesce(p_profile ->> 'role', '') = 'translator' and coalesce((p_profile ->> 'is_verified')::boolean, false)
     and not coalesce((p_profile ->> 'suspended')::boolean, false)
     and coalesce(p_profile ->> 'id', '') <> coalesce(p_order ->> 'client_id', '')
     and (not coalesce((p_order ->> 'requires_sworn')::boolean, false) or coalesce((p_profile ->> 'is_sworn')::boolean, false))
     and (coalesce(p_profile ->> 'languages', '') in ('', '[]') or position(lower(coalesce(p_order ->> 'language', '')) in lower(p_profile ->> 'languages')) > 0)
     and (coalesce(p_order ->> 'service_type', 'oral_onsite') <> 'oral_onsite'
          or (not coalesce((p_profile ->> 'online_only')::boolean, false) and exists (
                select 1 from unnest(string_to_array(regexp_replace(lower(coalesce(p_profile ->> 'city', '') || ',' || coalesce(p_profile ->> 'service_cities', '')), '["\[\]]', '', 'g'), ',')) c
                 where length(btrim(c)) > 2 and position(btrim(c) in lower(coalesce(p_order ->> 'event_address', ''))) > 0)));
$$;
revoke all on function public.razom_wave_fit(jsonb, jsonb) from public, anon, authenticated;

-- Ende der ersten Welle; null = keine Welle (aus, dringend, nicht offen, Zeit vorbei oder niemand mit hoher Priorität passt)
create or replace function public.razom_wave_until(p_order text) returns timestamptz
  language plpgsql stable security definer set search_path = public as $$
declare w integer; j jsonb; u timestamptz;
begin
  select max(priority_window_min) into w from public.platform_settings where priority_waves;
  if w is null then return null; end if;
  select to_jsonb(o) - array['source_doc_base64', 'translated_doc_base64', 'ai_transcript'] into j from public.orders o where o.id::text = p_order;
  if j is null or j ->> 'status' is distinct from 'offen' or coalesce((j ->> 'is_urgent')::boolean, false) then return null; end if;
  u := (j ->> 'created_at')::timestamptz + make_interval(mins => w);
  if u is null or u <= now() then return null; end if;
  if not exists (select 1 from public.translator_priority t join public.profiles p on p.id = t.translator_id
                  where t.priority_score >= 70 and public.razom_wave_fit(j, to_jsonb(p) - 'avatar_base64')) then return null; end if;
  return u;
end $$;
revoke all on function public.razom_wave_until(text) from public, anon, authenticated;
grant execute on function public.razom_wave_until(text) to service_role;

-- Darf dieser Dolmetscher die Anfrage jetzt sehen? Ausgeschaltet immer ja.
create or replace function public.razom_wave_ok(p_order text, p_translator uuid) returns boolean
  language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from public.platform_settings where priority_waves) then return true; end if;
  if exists (select 1 from public.translator_priority where translator_id = p_translator and priority_score >= 70) then return true; end if;
  if exists (select 1 from public.orders o where o.id::text = p_order and to_jsonb(o) ->> 'preferred_translator_id' = p_translator::text) then return true; end if;
  return public.razom_wave_until(p_order) is null;
end $$;
revoke all on function public.razom_wave_ok(text, uuid) from public, anon;
grant execute on function public.razom_wave_ok(text, uuid) to authenticated, service_role;

-- Angebote während der ersten Welle nur von Dolmetschern dieser Welle
drop policy if exists offers_teil138_wave on public.offers;
create policy offers_teil138_wave on public.offers as restrictive for insert to authenticated
  with check (public.razom_is_admin() or public.razom_wave_ok(order_id::text, auth.uid()));

-- Börse (Teil 136): Anfragen der ersten Welle fehlen bei allen anderen, bis das Zeitfenster vorbei ist
do $$
declare d text; a text := 'if not public.razom_market_listed(r.j) then continue; end if;';
begin
  d := pg_get_functiondef('public.razom_market_orders()'::regprocedure);
  if position('razom_wave_ok' in d) = 0 then
    if position(a in d) = 0 then raise exception 'Teil 138: razom_market_orders() hat sich geändert'; end if;
    execute replace(d, a, a || E'\n    if not public.razom_wave_ok(r.j ->> ''id'', auth.uid()) then continue; end if;');
  end if;
  a := 'if o ->> ''service_type'' = ''written_doc''';
  d := pg_get_functiondef('public.razom_market_take(text)'::regprocedure);
  if position('razom_wave_ok' in d) = 0 then
    if position(a in d) = 0 then raise exception 'Teil 138: razom_market_take() hat sich geändert'; end if;
    execute replace(d, a, 'if not public.razom_wave_ok(p_order, auth.uid()) then return jsonb_build_object(''ok'', false, ''reason'', ''wave''); end if;' || E'\n  ' || a);
  end if;
end $$;

-- Für den Bot: Ende der Welle und Telegram-IDs der ersten Welle
create or replace function public.razom_wave_targets(p_order text) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare u timestamptz := public.razom_wave_until(p_order); j jsonb;
begin
  if u is null then return jsonb_build_object('active', false); end if;
  select to_jsonb(o) - array['source_doc_base64', 'translated_doc_base64', 'ai_transcript'] into j from public.orders o where o.id::text = p_order;
  return jsonb_build_object('active', true, 'until', u, 'telegram_ids', coalesce((
    select jsonb_agg(distinct l.telegram_id) from public.translator_priority t join public.profiles p on p.id = t.translator_id
      join public.telegram_links l on l.user_id = p.id
     where t.priority_score >= 70 and public.razom_wave_fit(j, to_jsonb(p) - 'avatar_base64')), '[]'::jsonb));
end $$;
revoke all on function public.razom_wave_targets(text) from public, anon, authenticated;
grant execute on function public.razom_wave_targets(text) to service_role;

-- Hinweis im Kabinett des Dolmetschers
create or replace function public.razom_my_priority() returns jsonb
  language sql stable security definer set search_path = public as $$
  select jsonb_build_object('ok', p.id is not null, 'score', coalesce(t.priority_score, 0), 'level', case when coalesce(t.priority_score, 0) >= 70 then 'high' else 'normal' end,
           'parts', coalesce(t.parts, '{}'::jsonb), 'waves', coalesce((select bool_or(priority_waves) from public.platform_settings), false),
           'window_min', (select max(priority_window_min) from public.platform_settings))
    from (select auth.uid() as id) me
    left join public.profiles p on p.id = me.id and p.role = 'translator'
    left join public.translator_priority t on t.translator_id = me.id;
$$;
revoke all on function public.razom_my_priority() from public, anon;
grant execute on function public.razom_my_priority() to authenticated;

select public.razom_priority_refresh();
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-priority', '*/30 * * * *', $job$ select public.razom_priority_refresh(); $job$);
  end if;
exception when others then raise notice 'Teil 138: pg_cron nicht verfügbar (%)', sqlerrm;
end $$;
