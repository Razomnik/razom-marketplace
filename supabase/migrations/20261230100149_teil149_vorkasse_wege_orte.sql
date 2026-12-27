-- RAZOM · Teil 149: Annahme nur mit Anzahlung, Weg zum Termin, Dauer je Ort, Rückgabe an die Börse
-- Läuft beim Merge automatisch (supabase-migrate.yml). Mehrfach ausführbar. Baut auf Teil 139, 144 und 145 auf.
--   1. profiles.requires_prepayment: „Annehmen“ führt zu orders.status = 'awaiting_prepayment'. Der Kunde zahlt online oder lehnt ab;
--      ohne Antwort endet die Frist nach 24 Stunden (spätestens 2 Stunden vor dem Termin). Danach steht die Anfrage wieder in der Börse.
--      Solange die Anzahlung fehlt, ist orders.translator_id leer: Name und Telefon des Kunden bleiben verborgen.
--   2. order_prepayments ist eine Zahlung zu EINEM Auftrag, nie Guthaben des Kunden (Teil 145). Alle Schritte laufen über den Server.
--      Geht der Auftrag zurück oder wird rechtzeitig abgesagt, wird die Anzahlung in voller Höhe auf demselben Weg erstattet.
--   3. translator_start: Startadresse, nur für den Inhaber lesbar (auch nicht für den Admin).
--   4. geo_plz: Mittelpunkte der Postleitzahlen (GeoNames, CC BY 4.0). Entfernung und Fahrzeit sind eine Schätzung ohne fremden Dienst.
--   5. orders.place_key + visit_minutes → place_stats: Dauer je Ort. Sichtbar nur als Durchschnitt ab 3 Terminen von mindestens 2 Kunden
--      oder ab 2 eigenen Terminen, damit niemand auf einen einzelnen Besuch schließen kann.
--   6. razom_order_return: Dolmetscher gibt einen bevorstehenden Termin zurück.
--   7. order_notices: Postausgang für Nachrichten (Telegram / E-Mail), den der Bot leert.

-- ---------- 1. Spalten ----------
alter table public.profiles add column if not exists requires_prepayment boolean not null default false;
alter table public.profiles add column if not exists prepay_kind text not null default 'percent';
alter table public.profiles add column if not exists prepay_value numeric(8, 2) not null default 30;
alter table public.profiles drop constraint if exists profiles_prepay_ok;
alter table public.profiles add constraint profiles_prepay_ok check ((prepay_kind = 'percent' and prepay_value between 10 and 100) or (prepay_kind = 'fixed' and prepay_value between 5 and 1000));

alter table public.orders add column if not exists prepay_translator_id uuid;
alter table public.orders add column if not exists prepay_until timestamptz;
alter table public.orders add column if not exists prepay_amount numeric(12, 2);
alter table public.orders add column if not exists prepaid_eur numeric(12, 2) not null default 0;
alter table public.orders add column if not exists place_key text;
alter table public.orders add column if not exists visit_minutes integer;
create index if not exists orders_place_key_idx on public.orders (place_key) where place_key is not null;
create index if not exists orders_prepay_tr_idx on public.orders (prepay_translator_id) where prepay_translator_id is not null;
comment on column public.orders.prepay_translator_id is 'Teil 149: übernimmt den Auftrag, sobald die Anzahlung eingegangen ist (setzt nur der Server)';
comment on column public.orders.prepaid_eur is 'Teil 149: eingegangene Anzahlung zu diesem Auftrag, kein Kundenguthaben (setzt nur der Server)';
comment on column public.orders.visit_minutes is 'Teil 149: tatsächliche Dauer des Termins in Minuten';

-- orders stammt aus der Zeit vor den Migrationen: eine vorhandene Liste erlaubter Status wird um den neuen ergänzt
do $$
declare c record;
begin
  for c in select conname, pg_get_constraintdef(oid) as def from pg_constraint
            where conrelid = 'public.orders'::regclass and contype = 'c' and pg_get_constraintdef(oid) ~ '\mstatus\M' and pg_get_constraintdef(oid) like '%''offen''%'
              and pg_get_constraintdef(oid) like '%''angenommen''%' and pg_get_constraintdef(oid) not like '%awaiting_prepayment%' loop
    execute format('alter table public.orders drop constraint %I', c.conname);
    execute format('alter table public.orders add constraint %I %s', c.conname, regexp_replace(c.def, '(''offen''(::[a-z ]+)?)', '\1, ''awaiting_prepayment''\2'));
  end loop;
end $$;

create table if not exists public.order_prepayments (
  id                uuid primary key default gen_random_uuid(),
  order_id          text not null,
  translator_id     uuid not null references auth.users (id) on delete cascade,
  client_id         uuid references auth.users (id) on delete set null,
  amount            numeric(12, 2) not null check (amount >= 1),
  total             numeric(12, 2) not null check (total >= amount),   -- Gesamtpreis bei der Anfrage, sieht der Kunde vor dem Zahlen
  status            text not null default 'requested' check (status in ('requested', 'paid', 'declined', 'expired', 'cancelled', 'refund_due', 'refunded', 'review')),
  created_at        timestamptz not null default now(),
  expires_at        timestamptz not null,
  closed_at         timestamptz,
  paid_at           timestamptz,
  payment_id        uuid references public.order_payments (id),
  consent           jsonb,
  stripe_session_id text,
  stripe_payment_intent_id text,
  stripe_refund_id  text,
  refunded_at       timestamptz,
  refund_error      text,
  refund_tries      integer not null default 0
);
comment on column public.order_prepayments.status is 'review = Kunde hat weniger als 24 Stunden vorher abgesagt, über die Erstattung entscheidet RAZOM';
create unique index if not exists order_prepayments_one on public.order_prepayments (order_id) where status in ('requested', 'paid');
create index if not exists order_prepayments_open on public.order_prepayments (status, expires_at) where status in ('requested', 'refund_due');
alter table public.order_prepayments enable row level security;
drop policy if exists order_prepayments_read on public.order_prepayments;
create policy order_prepayments_read on public.order_prepayments for select to authenticated
  using (client_id = auth.uid() or translator_id = auth.uid() or public.razom_is_admin());
revoke all on public.order_prepayments from public, anon, authenticated;
grant select (id, order_id, translator_id, client_id, amount, total, status, created_at, expires_at, closed_at, paid_at, refunded_at) on public.order_prepayments to authenticated;
grant all on public.order_prepayments to service_role;

create table if not exists public.order_notices (
  id         bigint generated always as identity primary key,
  order_id   text not null,
  user_id    uuid not null references auth.users (id) on delete cascade,
  event      text not null check (event in ('prepay_ask', 'prepay_ok', 'prepay_paid', 'prepay_no', 'prepay_late', 'prepay_refund', 'returned')),
  data       jsonb not null default '{}',
  created_at timestamptz not null default now(),
  sent_at    timestamptz,
  tries      integer not null default 0
);
create index if not exists order_notices_open on public.order_notices (id) where sent_at is null;
alter table public.order_notices enable row level security;   -- keine Policy: nur der Server
revoke all on public.order_notices from public, anon, authenticated;
grant all on public.order_notices to service_role;

create table if not exists public.translator_start (
  user_id      uuid primary key references auth.users (id) on delete cascade,
  home_address text not null check (char_length(home_address) between 5 and 200),
  lat          double precision check (lat between 47 and 56),
  lon          double precision check (lon between 5 and 16),
  updated_at   timestamptz not null default now(),
  check ((lat is null) = (lon is null))
);
alter table public.translator_start enable row level security;
drop policy if exists translator_start_own on public.translator_start;
create policy translator_start_own on public.translator_start for select to authenticated using (user_id = auth.uid());   -- bewusst ohne Admin
revoke all on public.translator_start from public, anon, authenticated;
grant select on public.translator_start to authenticated;

create table if not exists public.geo_plz (
  plz   text primary key check (plz ~ '^\d{5}$'),
  place text not null,
  lat   double precision not null,
  lon   double precision not null
);
create index if not exists geo_plz_place on public.geo_plz (lower(place));
alter table public.geo_plz enable row level security;
revoke all on public.geo_plz from public, anon, authenticated;

create table if not exists public.place_stats (
  place_key   text primary key,
  visits      integer not null check (visits > 0),
  clients     integer not null,
  avg_minutes integer not null,
  updated_at  timestamptz not null default now()
);
alter table public.place_stats enable row level security;   -- keine Policy: Ausgabe nur über razom_order_hints
revoke all on public.place_stats from public, anon, authenticated;

-- ---------- 2. Orte und Entfernung ----------
-- Schlüssel eines Ortes: Straße, Hausnummer und Postleitzahl in einheitlicher Schreibweise, gespeichert nur als Prüfsumme.
-- Ohne Hausnummer oder Postleitzahl kein Schlüssel, damit nicht ganze Straßen oder Städte zusammenfallen.
create or replace function public.razom_place_key(p_address text) returns text
  language plpgsql immutable set search_path = public as $$
declare s text := lower(btrim(coalesce(p_address, ''))); plz text; part text; m text[];
begin
  if s = '' or s ~ '^(remote|nach absprache|online|telefon|video)' then return null; end if;
  plz := (regexp_match(s, '(?:^|[^0-9])(\d{5})(?:[^0-9]|$)'))[1];
  if plz is null then return null; end if;
  s := replace(replace(replace(replace(s, 'ß', 'ss'), 'ä', 'ae'), 'ö', 'oe'), 'ü', 'ue');
  foreach part in array string_to_array(replace(s, chr(10), ','), ',') loop
    part := btrim(regexp_replace(part, '(^|[^0-9])\d{5}([^0-9].*|$)', '\1'));
    m := regexp_match(part, '^(.*[a-z.])\s*(\d{1,4})\s*([a-z]?)(?:[^a-z0-9].*)?$');
    if m is not null then
      part := regexp_replace(regexp_replace(m[1], '(strasse|str\.?)(?=\s|$)', 'str', 'g'), '[^a-z0-9]', '', 'g');
      if length(part) >= 3 then return md5(plz || '|' || part || '|' || m[2] || m[3]); end if;
    end if;
  end loop;
  return null;
end $$;
revoke all on function public.razom_place_key(text) from public, anon, authenticated;

create or replace function public.razom_geo(p_address text) returns double precision[]
  language plpgsql stable security definer set search_path = public as $$
declare s text := btrim(coalesce(p_address, '')); r double precision[]; c text;
begin
  if s = '' or s ~* '^(remote|nach absprache|online|telefon|video)' then return null; end if;
  select array[g.lat, g.lon] into r from public.geo_plz g where g.plz = (regexp_match(s, '(?:^|[^0-9])(\d{5})(?:[^0-9]|$)'))[1];
  if r is not null then return r; end if;
  c := lower(btrim(regexp_replace(s, '^.*,', '')));      -- ohne Postleitzahl: Ort nach dem letzten Komma
  if length(c) < 3 then return null; end if;
  select array[avg(g.lat), avg(g.lon)] into r from public.geo_plz g where lower(g.place) = c having count(*) > 0 and max(g.lat) - min(g.lat) < 0.5;
  return r;
end $$;
revoke all on function public.razom_geo(text) from public, anon, authenticated;

-- Luftlinie × 1,3 als Straßenweg; Fahrzeit: 5 Min. Grundzeit, in der Stadt rund 48 km/h, ab 20 km schneller, auf 5 Min. gerundet
create or replace function public.razom_way(a double precision[], b double precision[]) returns jsonb
  language sql immutable set search_path = public as $$
  select case when a is null or b is null then null else (
    select jsonb_build_object('km', k, 'min', (round((5 + 1.25 * least(k, 20) + 0.85 * greatest(k - 20, 0)) / 5) * 5)::int)
      from (select greatest(2, round(1.3 * 2 * 6371 * asin(least(1, sqrt(power(sin(radians(b[1] - a[1]) / 2), 2)
             + cos(radians(a[1])) * cos(radians(b[1])) * power(sin(radians(b[2] - a[2]) / 2), 2))))))::int as k) q) end;
$$;
revoke all on function public.razom_way(double precision[], double precision[]) from public, anon, authenticated;

create or replace function public.razom_place_refresh(p_key text) returns void
  language plpgsql security definer set search_path = public as $$
declare n integer; c integer; a integer;
begin
  if p_key is null then return; end if;
  select count(*), count(distinct coalesce(o.client_id::text, nullif(o.contact_phone, ''), o.id::text)), round(avg(o.visit_minutes)) into n, c, a
    from public.orders o where o.place_key = p_key and o.visit_minutes is not null and public.razom_order_done(o.status);
  if n = 0 then delete from public.place_stats where place_key = p_key; return; end if;
  insert into public.place_stats as s (place_key, visits, clients, avg_minutes) values (p_key, n, c, a)
  on conflict (place_key) do update set visits = excluded.visits, clients = excluded.clients, avg_minutes = excluded.avg_minutes, updated_at = now();
end $$;
revoke all on function public.razom_place_refresh(text) from public, anon, authenticated;

-- ---------- 3. Wächter am Auftrag ----------
-- Name nach orders_b144_direct: Status und Dolmetscher stehen dann fest
create or replace function public.orders_b149_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin(); v text;
begin
  if tg_op = 'INSERT' then
    if not priv then
      new.prepay_translator_id := null; new.prepay_until := null; new.prepay_amount := null; new.visit_minutes := null;
      if new.status = 'awaiting_prepayment' then new.status := 'offen'; end if;
    end if;
    if not priv then new.prepaid_eur := 0; end if;
  else
    if not priv then
      new.prepay_translator_id := old.prepay_translator_id; new.prepay_until := old.prepay_until; new.prepay_amount := old.prepay_amount;
      new.prepaid_eur := old.prepaid_eur; new.visit_minutes := old.visit_minutes;
      -- in den Wartezustand und wieder heraus führt nur der Server; der Kunde darf die Anfrage jederzeit stornieren
      if old.status = 'awaiting_prepayment' and new.status is distinct from old.status and not (new.status = 'storniert' and old.client_id = auth.uid()) then
        new.status := old.status; new.translator_id := old.translator_id;
      elsif new.status = 'awaiting_prepayment' and old.status is distinct from new.status then
        new.status := old.status;
      end if;
      if old.status = 'awaiting_prepayment' then new.translator_id := old.translator_id; end if;
    end if;
    if new.status is distinct from 'awaiting_prepayment' then new.prepay_translator_id := null; new.prepay_until := null; new.prepay_amount := null; end if;
  end if;
  new.place_key := case when coalesce(new.service_type, '') <> 'written_doc' then public.razom_place_key(new.event_address) end;
  -- tatsächliche Dauer aus der Zeiterfassung, falls vorhanden
  if new.visit_minutes is null and public.razom_order_done(new.status) then
    v := to_jsonb(new) ->> 'actual_duration_minutes';
    if v ~ '^\d{1,4}(\.\d+)?$' and v::numeric between 5 and 1440 then new.visit_minutes := round(v::numeric); end if;
  end if;
  return new;
end $$;
revoke all on function public.orders_b149_guard() from public, anon, authenticated;
drop trigger if exists orders_b149_guard on public.orders;
create trigger orders_b149_guard before insert or update on public.orders for each row execute function public.orders_b149_guard();

create or replace function public.orders_zz149_place() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  begin
    if tg_op <> 'INSERT' and old.visit_minutes is not null then perform public.razom_place_refresh(old.place_key); end if;
    if tg_op <> 'DELETE' and new.visit_minutes is not null then perform public.razom_place_refresh(new.place_key); end if;
  exception when others then raise warning 'Teil 149 Orte: %', sqlerrm;   -- Statistik blockiert nie einen Auftrag
  end;
  return null;
end $$;
revoke all on function public.orders_zz149_place() from public, anon, authenticated;
drop trigger if exists orders_zz149_place on public.orders;
create trigger orders_zz149_place after insert or update or delete on public.orders for each row execute function public.orders_zz149_place();

-- Adressen, die schon da sind (keine anderen Spalten berührt; Dauer nur, wo sie gemessen wurde)
update public.orders set place_key = public.razom_place_key(event_address)
 where place_key is null and public.razom_place_key(event_address) is not null and coalesce(service_type, '') <> 'written_doc';

-- ---------- 4. Anzahlung ----------
create or replace function public.razom_notice(p_order text, p_user uuid, p_event text, p_data jsonb default '{}') returns void
  language sql security definer set search_path = public as $$
  insert into public.order_notices (order_id, user_id, event, data) select p_order, p_user, p_event, coalesce(p_data, '{}') where p_user is not null $$;
revoke all on function public.razom_notice(text, uuid, text, jsonb) from public, anon, authenticated;

-- Wer für den Dolmetscher benachrichtigt wird: beim Standard-Konto der Inhaber (Super-Admin)
create or replace function public.razom_owner_uid() returns uuid
  language sql stable security definer set search_path = public as $$
  select coalesce((select a.profile_id::text from public.admin_bootstrap b join public.admin_telegram a on a.telegram_id = b.pinned_tg_id where b.pinned_tg_id is not null limit 1),
                  (select p.id::text from public.profiles p where p.role = 'admin' order by p.created_at limit 1))::uuid $$;
revoke all on function public.razom_owner_uid() from public, anon, authenticated;

create or replace function public.razom_own_tr(p_translator uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select p_translator::text = coalesce(public.razom_default_tr(), '') or exists (select 1 from public.profiles where id = p_translator and role = 'admin') $$;
revoke all on function public.razom_own_tr(uuid) from public, anon, authenticated;

-- Gesamtpreis: vereinbarter Preis, sonst der vom Admin festgelegte Endbetrag. Eine bloße Schätzung zählt nicht (§ 312j BGB).
create or replace function public.razom_fixed_total(o jsonb) returns numeric
  language sql immutable set search_path = public as $$
  select case when public.razom_num(o ->> 'agreed_price') > 0 then round(public.razom_num(o ->> 'agreed_price'), 2)
              when o -> 'estimate_breakdown' ->> 'src' = 'l67' and coalesce(o -> 'estimate_breakdown' ->> 'pending', '') not in ('true', '1')
                   then round(public.razom_num(o -> 'estimate_breakdown' ->> 'total'), 2) else 0 end $$;
revoke all on function public.razom_fixed_total(jsonb) from public, anon, authenticated;

-- Ist die Online-Zahlung für diesen Dolmetscher wirklich möglich? Sonst bliebe der Auftrag im Wartezustand hängen.
create or replace function public.razom_prepay_ready(p_translator uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce((select coalesce((to_jsonb(s) ->> 'production_mode')::boolean, false) and not coalesce((to_jsonb(s) ->> 'pilot_mode')::boolean, false)
                      and (jsonb_typeof(to_jsonb(s) -> 'payment_methods') is distinct from 'array' or to_jsonb(s) -> 'payment_methods' ? 'stripe')
                     from public.platform_settings s order by s.id::text limit 1), false)
     and (public.razom_own_tr(p_translator) or exists (select 1 from (select to_jsonb(p) j from public.profiles p where p.id = p_translator) q
           where coalesce(q.j ->> 'stripe_account_id', '') <> '' and coalesce((q.j ->> 'stripe_onboarding_complete')::boolean, false) and coalesce((q.j ->> 'tax_verified')::boolean, true))) $$;
revoke all on function public.razom_prepay_ready(uuid) from public, anon, authenticated;

-- Aus „Annehmen“ aufgerufen: null = normal annehmen, sonst die Antwort an die App
create or replace function public.razom_prepay_begin(p_order text, p_translator uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare p public.profiles; o jsonb; tot numeric; amt numeric; st timestamptz; u timestamptz; pid uuid;
begin
  if coalesce(current_setting('razom.no_prepay', true), '') = '1' then return null; end if;
  select * into p from public.profiles where id = p_translator;
  if not found or not coalesce(p.requires_prepayment, false) then return null; end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  if coalesce((o ->> 'is_volunteer')::boolean, false) or coalesce(o ->> 'b2b_payment_method', '') = 'invoice'
     or coalesce(o ->> 'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid') then return null; end if;
  if coalesce(o ->> 'client_id', '') = '' then return jsonb_build_object('ok', false, 'reason', 'prepay_client'); end if;
  if not public.razom_prepay_ready(p_translator) then return jsonb_build_object('ok', false, 'reason', 'prepay_off'); end if;
  tot := public.razom_fixed_total(o);
  if tot < 1 then return jsonb_build_object('ok', false, 'reason', 'prepay_price'); end if;
  if coalesce(o ->> 'order_date', '') <> '' then st := public.razom_order_start(o); end if;
  if st < now() + interval '1 hour' then return jsonb_build_object('ok', false, 'reason', 'prepay_soon'); end if;
  amt := least(tot, greatest(1, case when p.prepay_kind = 'fixed' then p.prepay_value else round(tot * p.prepay_value / 100, 2) end));
  u := least(greatest(least(now() + interval '24 hours', st - interval '2 hours'), now() + interval '1 hour'), st);
  insert into public.order_prepayments (order_id, translator_id, client_id, amount, total, expires_at)
  values (p_order, p_translator, (o ->> 'client_id')::uuid, amt, tot, u) returning id into pid;
  perform set_config('razom.trusted', '1', true);
  update public.orders set status = 'awaiting_prepayment', prepay_translator_id = p_translator, prepay_until = u, prepay_amount = amt where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  perform public.razom_notice(p_order, (o ->> 'client_id')::uuid, 'prepay_ask', jsonb_build_object('prepay', pid, 'amount', amt, 'total', tot, 'until', u));
  return jsonb_build_object('ok', true, 'state', 'awaiting_prepayment', 'amount', amt, 'total', tot, 'until', u);
end $$;
revoke all on function public.razom_prepay_begin(text, uuid) from public, anon, authenticated;

-- Frist vorbei, abgelehnt oder zurückgezogen: Anfrage wieder für andere öffnen
create or replace function public.razom_prepay_close(p_id uuid, p_status text) returns boolean
  language plpgsql security definer set search_path = public as $$
declare q public.order_prepayments; was text := coalesce(current_setting('razom.trusted', true), '');
begin
  update public.order_prepayments set status = p_status, closed_at = now() where id = p_id and status = 'requested' returning * into q;
  if not found then return false; end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set status = 'offen', preferred_translator_id = null, direct_request = false, passed_on_at = now(), group_forwarded_at = null,
         declined_by = (case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) || to_jsonb(q.translator_id::text)
   where id::text = q.order_id and status = 'awaiting_prepayment' and prepay_translator_id = q.translator_id;
  perform set_config('razom.trusted', was, true);
  return true;
end $$;
revoke all on function public.razom_prepay_close(uuid, text) from public, anon, authenticated;

-- Wer den Dolmetscher einer Anzahlung vertritt: er selbst, beim Standard-Konto der Inhaber
create or replace function public.razom_tr_inbox(p_translator uuid) returns uuid
  language sql stable security definer set search_path = public as $$ select case when public.razom_own_tr(p_translator) then public.razom_owner_uid() else p_translator end $$;
revoke all on function public.razom_tr_inbox(uuid) from public, anon, authenticated;

-- Kunde lehnt ab (App: eigenes Konto; Bot: service_role mit p_client)
create or replace function public.razom_prepay_decline(p_order text, p_client uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare q public.order_prepayments; me uuid := auth.uid();
begin
  if me is null then me := p_client; end if;
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  perform 1 from public.orders where id::text = p_order for update;
  select * into q from public.order_prepayments where order_id = p_order and status = 'requested' and client_id = me;
  if not found then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  perform public.razom_prepay_close(q.id, 'declined');
  perform public.razom_notice(p_order, public.razom_tr_inbox(q.translator_id), 'prepay_no');
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_prepay_decline(text, uuid) from public, anon;
grant execute on function public.razom_prepay_decline(text, uuid) to authenticated, service_role;

-- Dolmetscher während der Wartezeit: 'return' = doch nicht, 'accept' = ohne Anzahlung verbindlich annehmen
create or replace function public.razom_prepay_withdraw(p_order text, p_mode text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare q public.order_prepayments; p public.profiles;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p_mode, '') not in ('return', 'accept') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  perform 1 from public.orders where id::text = p_order for update;
  select * into q from public.order_prepayments where order_id = p_order and status = 'requested';
  if not found or not (q.translator_id = auth.uid() or public.razom_is_admin()) then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if p_mode = 'return' then
    perform public.razom_prepay_close(q.id, 'cancelled');
    perform public.razom_notice(p_order, q.client_id, 'returned');
    return jsonb_build_object('ok', true);
  end if;
  select * into p from public.profiles where id = q.translator_id;
  update public.order_prepayments set status = 'cancelled', closed_at = now() where id = q.id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = p.id, translator_name = coalesce(p.full_name, ''), status = 'angenommen', accepted_at = now(),
         completion_code = coalesce(completion_code, lpad((floor(random() * 10000))::int::text, 4, '0')) where id::text = p_order and status = 'awaiting_prepayment';
  perform set_config('razom.trusted', '', true);
  perform public.razom_notice(p_order, q.client_id, 'prepay_ok');
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_prepay_withdraw(text, text) from public, anon;
grant execute on function public.razom_prepay_withdraw(text, text) to authenticated;

-- ---------- 5. Anzahlung: nur Edge Functions (service_role) ----------
-- Checkout geöffnet: Frist läuft mindestens so lange wie die Zahlungsseite, damit eine laufende Zahlung nicht ins Leere geht
create or replace function public.razom_prepay_checkout(p_id uuid, p_session text, p_consent jsonb) returns timestamptz
  language plpgsql security definer set search_path = public as $$
declare u timestamptz;
begin
  update public.order_prepayments set stripe_session_id = p_session, consent = p_consent, expires_at = greatest(expires_at, now() + interval '40 minutes')
   where id = p_id and status = 'requested' returning expires_at into u;
  if u is not null then update public.orders o set prepay_until = u from public.order_prepayments q where q.id = p_id and o.id::text = q.order_id and o.status = 'awaiting_prepayment'; end if;
  return u;
end $$;

-- Geld ist da. Antwort state: paid | refund (Auftrag inzwischen vergeben, abgelaufen oder storniert) | done (Wiederholung)
create or replace function public.razom_prepay_paid(p_id uuid, p_session text, p_intent text, p_cents bigint) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare q public.order_prepayments; o jsonb; p public.profiles; own uuid; pay uuid; full_pay boolean;
begin
  select * into q from public.order_prepayments where id = p_id;
  if not found then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = q.order_id for update;
  select * into q from public.order_prepayments where id = p_id for update;
  if q.stripe_payment_intent_id is not null then
    return jsonb_build_object('ok', true, 'state', case when q.stripe_payment_intent_id = p_intent then 'done' else 'double' end);
  end if;
  if p_cents is distinct from round(q.amount * 100)::bigint then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  if q.status <> 'requested' or o is null or o ->> 'status' is distinct from 'awaiting_prepayment' or o ->> 'prepay_translator_id' is distinct from q.translator_id::text then
    update public.order_prepayments set status = 'refund_due', paid_at = now(), closed_at = coalesce(closed_at, now()), stripe_session_id = p_session, stripe_payment_intent_id = p_intent where id = p_id;
    return jsonb_build_object('ok', true, 'state', 'refund');
  end if;
  select * into p from public.profiles where id = q.translator_id;
  own := public.razom_tr_inbox(q.translator_id);
  -- volle Anzahlung bei einem Dolmetscher mit eigenem Stripe-Konto = bezahlter Auftrag (Auszahlung nach Bestätigung, Teil 51)
  full_pay := q.amount >= q.total and not public.razom_own_tr(q.translator_id) and public.razom_num(o ->> 'agreed_price') > 0;
  insert into public.order_accounts (order_id, owner_id) values (q.order_id, own) on conflict (order_id) do update set owner_id = excluded.owner_id
   where not exists (select 1 from public.documents d where d.order_id = q.order_id)
     and not exists (select 1 from public.order_payments y where y.order_id = q.order_id and y.deleted_at is null and y.method <> 'Guthaben');
  insert into public.order_payments (owner_id, order_id, amount, method, paid_at, note) values (own, q.order_id, q.amount, 'Kartenzahlung', public.invoice_berlin_today(), 'Online-Anzahlung (Stripe)') returning id into pay;
  update public.order_prepayments set status = 'paid', paid_at = now(), stripe_session_id = p_session, stripe_payment_intent_id = p_intent, payment_id = pay where id = p_id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = p.id, translator_name = coalesce(p.full_name, ''), status = 'angenommen', accepted_at = now(), prepaid_eur = q.amount,
         completion_code = coalesce(completion_code, lpad((floor(random() * 10000))::int::text, 4, '0')) where id::text = q.order_id;
  if full_pay then
    update public.orders set payment_status = 'escrow_held', payout_status = 'held', stripe_session_id = p_session, stripe_payment_intent_id = p_intent where id::text = q.order_id;
  end if;
  perform public.razom_ws_recalc(q.order_id, true);
  perform set_config('razom.trusted', '', true);
  perform public.razom_notice(q.order_id, q.client_id, 'prepay_ok', jsonb_build_object('amount', q.amount));
  perform public.razom_notice(q.order_id, own, 'prepay_paid', jsonb_build_object('amount', q.amount));
  return jsonb_build_object('ok', true, 'state', 'paid', 'full', full_pay);
end $$;

create or replace function public.razom_prepay_refunded(p_id uuid, p_refund text, p_error text default null) returns void
  language plpgsql security definer set search_path = public as $$
declare q public.order_prepayments;
begin
  if p_error is not null then update public.order_prepayments set refund_error = left(p_error, 300), refund_tries = refund_tries + 1 where id = p_id and status = 'refund_due'; return; end if;
  update public.order_prepayments set status = 'refunded', refunded_at = now(), stripe_refund_id = p_refund, refund_error = null where id = p_id and status = 'refund_due' returning * into q;
  if found then perform public.razom_notice(q.order_id, q.client_id, 'prepay_refund', jsonb_build_object('amount', q.amount)); end if;
end $$;

-- alle 10 Minuten über den Bot-Cron
create or replace function public.razom_prepay_expire() returns integer
  language plpgsql security definer set search_path = public as $$
declare q record; n integer := 0;
begin
  for q in select id, order_id, client_id, translator_id from public.order_prepayments where status = 'requested' and expires_at < now() order by expires_at limit 100 loop
    perform 1 from public.orders where id::text = q.order_id for update;
    if exists (select 1 from public.order_prepayments where id = q.id and status = 'requested' and expires_at < now()) and public.razom_prepay_close(q.id, 'expired') then
      n := n + 1;
      perform public.razom_notice(q.order_id, q.client_id, 'prepay_late');
      perform public.razom_notice(q.order_id, public.razom_tr_inbox(q.translator_id), 'prepay_no', '{"late": true}');
    end if;
  end loop;
  delete from public.order_notices where created_at < now() - interval '90 days';
  return n;
end $$;
revoke all on function public.razom_prepay_checkout(uuid, text, jsonb) from public, anon, authenticated;
revoke all on function public.razom_prepay_paid(uuid, text, text, bigint) from public, anon, authenticated;
revoke all on function public.razom_prepay_refunded(uuid, text, text) from public, anon, authenticated;
revoke all on function public.razom_prepay_expire() from public, anon, authenticated;
grant execute on function public.razom_prepay_checkout(uuid, text, jsonb) to service_role;
grant execute on function public.razom_prepay_paid(uuid, text, text, bigint) to service_role;
grant execute on function public.razom_prepay_refunded(uuid, text, text) to service_role;
grant execute on function public.razom_prepay_expire() to service_role;

-- Was mit einer Anzahlung geschieht, wenn sich der Auftrag ändert (App, Bot, Verwaltung – egal auf welchem Weg)
create or replace function public.orders_zz149_prepay() returns trigger
  language plpgsql security definer set search_path = public as $$
declare q public.order_prepayments; st timestamptz; late boolean; was text := coalesce(current_setting('razom.trusted', true), '');
begin
  if old.status = 'awaiting_prepayment' and new.status not in ('awaiting_prepayment', 'angenommen') then
    update public.order_prepayments set status = 'cancelled', closed_at = now() where order_id = new.id::text and status = 'requested';
  end if;
  if old.status = 'angenommen' and (new.status in ('offen', 'storniert') or new.translator_id is distinct from old.translator_id) then
    select * into q from public.order_prepayments where order_id = new.id::text and status = 'paid' for update;
    if not found then return null; end if;
    if coalesce(to_jsonb(old) ->> 'order_date', '') <> '' then st := public.razom_order_start(to_jsonb(old)); end if;
    -- sagt der Kunde weniger als 24 Stunden vorher ab, entscheidet RAZOM nach den AGB; sonst volle Erstattung
    late := new.status = 'storniert' and old.client_id = auth.uid() and coalesce(st < now() + interval '24 hours', false);
    update public.order_prepayments set status = case when late then 'review' else 'refund_due' end, closed_at = now() where id = q.id;
    if not late then
      perform set_config('razom.trusted', '1', true);
      update public.order_payments set deleted_at = now() where id = q.payment_id and deleted_at is null;
      update public.orders set prepaid_eur = 0 where id = new.id and prepaid_eur <> 0;
      update public.orders set payment_status = case when new.status = 'storniert' then 'refunded' end, payout_status = null, stripe_session_id = null, stripe_payment_intent_id = null
       where id = new.id and payment_status = 'escrow_held' and stripe_payment_intent_id = q.stripe_payment_intent_id;
      perform public.razom_ws_recalc(new.id::text, true);
      perform set_config('razom.trusted', was, true);
    end if;
  end if;
  return null;
end $$;
revoke all on function public.orders_zz149_prepay() from public, anon, authenticated;
drop trigger if exists orders_zz149_prepay on public.orders;
create trigger orders_zz149_prepay after update of status, translator_id on public.orders for each row execute function public.orders_zz149_prepay();

-- Späte Absage: Admin erstattet oder behält
create or replace function public.razom_prepay_review(p_order text, p_refund boolean) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare q public.order_prepayments;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into q from public.order_prepayments where order_id = p_order and status = 'review' order by closed_at desc limit 1 for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if not p_refund then update public.order_prepayments set status = 'paid' where id = q.id; return jsonb_build_object('ok', true); end if;
  update public.order_prepayments set status = 'refund_due' where id = q.id;
  update public.order_payments set deleted_at = now() where id = q.payment_id and deleted_at is null;
  update public.orders set prepaid_eur = 0 where id::text = p_order;
  perform public.razom_ws_recalc(p_order, true);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_prepay_review(text, boolean) from public, anon;
grant execute on function public.razom_prepay_review(text, boolean) to authenticated;

-- ---------- 6. Annehmen: Haken für die Anzahlung (sonst wie Teil 66, 136 und 144) ----------
create or replace function public.crm_take_order(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare tid text; tname text; st text; pp jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select status into st from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if coalesce(st, '') <> 'offen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select default_translator_id into tid from public.platform_settings where coalesce(default_translator_id, '') <> '' limit 1;
  if coalesce(tid, '') = '' then return jsonb_build_object('ok', false, 'reason', 'no_default'); end if;
  select full_name into tname from public.profiles where id::text = tid;
  pp := public.razom_prepay_begin(p_order, tid::uuid); if pp is not null then return pp; end if;   -- Teil 149
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = tid::uuid, preferred_translator_id = tid::uuid, translator_name = coalesce(tname, ''), status = 'angenommen', accepted_at = now()
   where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'translator_id', tid, 'translator_name', coalesce(tname, ''));
end $$;
revoke all on function public.crm_take_order(text) from public, anon;
grant execute on function public.crm_take_order(text) to authenticated;

-- razom_market_take: am aktuellen Stand geändert (Teil 138 hat die Prüfung der Wellen auf demselben Weg ergänzt)
do $$
declare d text := pg_get_functiondef('public.razom_market_take(text)'::regprocedure); a constant text := '  perform set_config(''razom.trusted'', ''1'', true);';
begin
  if position('razom_prepay_begin' in d) > 0 then return; end if;
  if position(a in d) = 0 or position('n integer;' in d) = 0 then raise exception 'Teil 149: razom_market_take() hat sich geändert'; end if;
  d := replace(replace(d, 'n integer;', 'n integer; pp jsonb;'), a, '  pp := public.razom_prepay_begin(p_order, p.id); if pp is not null then return pp; end if;   -- Teil 149' || chr(10) || a);
  execute d;
end $$;
revoke all on function public.razom_market_take(text) from public, anon;
grant execute on function public.razom_market_take(text) to authenticated;

create or replace function public.razom_request_accept(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; p public.profiles; n integer; pref text; pp jsonb;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  pref := coalesce(o ->> 'preferred_translator_id', '');
  if o is null or o ->> 'status' <> 'offen' or o ->> 'translator_id' is not null or pref = '' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if public.razom_is_admin() then   -- der Admin übernimmt nur, was an ihn bzw. sein Dolmetscher-Konto gerichtet ist
    if pref not in (auth.uid()::text, coalesce(public.razom_default_tr(), '')) then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
    return public.crm_take_order(p_order);
  end if;
  if pref <> auth.uid()::text or o ->> 'client_id' = auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  select * into p from public.profiles where id = auth.uid();
  if p.role is distinct from 'translator' or coalesce(p.suspended, false)
     or not (coalesce(p.is_verified, false) or coalesce((select bool_or(s.unverified_market_access) from public.platform_settings s), false)) then
    return jsonb_build_object('ok', false, 'reason', 'access');
  end if;
  if o ->> 'service_type' = 'written_doc' or coalesce((o ->> 'required_translators_count')::int, 1) > 1 then return jsonb_build_object('ok', false, 'reason', 'offer_only'); end if;
  if coalesce((o ->> 'requires_sworn')::boolean, false) and not (coalesce(p.is_sworn, false) and coalesce(p.is_verified, false) and coalesce(nullif(to_jsonb(p) ->> 'sworn_status', ''), 'approved') = 'approved') then return jsonb_build_object('ok', false, 'reason', 'sworn'); end if;
  if public.razom_num(o ->> 'agreed_price') > 0 and not public.razom_tax_ok(p.id) then return jsonb_build_object('ok', false, 'reason', 'tax'); end if;
  pp := public.razom_prepay_begin(p_order, p.id); if pp is not null then return pp; end if;   -- Teil 149
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = p.id, translator_name = coalesce(p.full_name, ''), status = 'angenommen', accepted_at = now(),
         completion_code = lpad((floor(random() * 10000))::int::text, 4, '0')
   where id::text = p_order and status = 'offen';
  get diagnostics n = row_count;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', n = 1, 'reason', case when n = 1 then '' else 'state' end);
end $$;
revoke all on function public.razom_request_accept(text) from public, anon;
grant execute on function public.razom_request_accept(text) to authenticated;

-- Annehmen ohne Anzahlung (Online-Zahlung nicht möglich oder dieses eine Mal nicht nötig)
create or replace function public.razom_take_plain(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; direct boolean;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select coalesce(direct_request, false) into direct from public.orders where id::text = p_order;
  perform set_config('razom.no_prepay', '1', true);
  r := case when direct then public.razom_request_accept(p_order) when public.razom_is_admin() then public.crm_take_order(p_order) else public.razom_market_take(p_order) end;
  perform set_config('razom.no_prepay', '', true);
  return r;
end $$;
revoke all on function public.razom_take_plain(text) from public, anon;
grant execute on function public.razom_take_plain(text) to authenticated;

create or replace function public.razom_market_orders() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; o jsonb; addr text; plz text; txt text; w text; hide boolean; full_ok boolean; health boolean;
begin
  if not public.razom_market_access() then return; end if;
  full_ok := coalesce((select bool_and(s.show_full_address) from public.platform_settings s), true);
  for r in select to_jsonb(x) j from public.orders x where (x.status = 'offen' or (x.status = 'awaiting_prepayment' and x.prepay_translator_id = auth.uid())) and x.translator_id is null
            and x.client_id is distinct from auth.uid() order by x.created_at desc nulls last limit 300 loop
    -- Teil 149: eigene Aufträge, die auf die Anzahlung warten, bleiben sichtbar (weiter ohne Kontakte)
    if r.j ->> 'status' = 'offen' and (not public.razom_market_listed(r.j) or not public.razom_wave_ok(r.j ->> 'id', auth.uid())) then continue; end if;
    addr := btrim(coalesce(r.j ->> 'event_address', ''));
    -- Teil 144: weitergegebene persönliche Anfrage mit Angaben zur Gesundheit
    health := r.j ->> 'health_consent_at' is not null and r.j ->> 'passed_on_at' is not null;
    -- Web-Einwilligungen vor dem 28.12.2026 versprachen, die Straße zu verbergen: gilt unabhängig vom Schalter
    hide := not full_ok or health or (coalesce((r.j ->> 'web_request')::boolean, false) and coalesce(r.j ->> 'web_consent_version', '') < '2026-12-28');
    txt := coalesce(r.j ->> 'description', '');
    if health or (coalesce((r.j ->> 'web_request')::boolean, false) and r.j ->> 'health_consent_at' is not null) then txt := ''; end if;   -- Art. 9 DSGVO
    if hide and addr <> '' and addr !~* '^(remote|nach absprache)' then
      if length(split_part(addr, ',', 1)) >= 3 then txt := replace(txt, split_part(addr, ',', 1), '…'); end if;
      plz := substring(addr from '\m\d{5}\s+[^,]+$');
      addr := coalesce(plz, nullif(btrim(coalesce(r.j -> 'estimate_breakdown' ->> 'city', '')), ''), '');
    end if;
    foreach w in array regexp_split_to_array(coalesce(r.j ->> 'client_name', ''), '[^[:alpha:]]+') loop
      if length(w) >= 3 then txt := regexp_replace(txt, w, '…', 'gi'); addr := regexp_replace(addr, w, '…', 'gi'); end if;
    end loop;
    txt := regexp_replace(txt, '[[:alnum:]_.+-]+@[[:alnum:]-]+\.[[:alnum:].]+', '…', 'g');
    txt := regexp_replace(txt, '@[[:alnum:]_]{4,}', '…', 'g');
    txt := regexp_replace(txt, '\+?\d[\d\s()/-]{7,}\d', '…', 'g');
    select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) into o from jsonb_each(r.j) e(k, v)
     where e.k in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'pages_count', 'count_unit', 'requires_sworn',
                   'is_urgent', 'agreed_price', 'duration_minutes', 'estimate_min', 'estimate_max', 'required_translators_count', 'target_languages',
                   'team_parent_id', 'delivery_mode', 'category_key', 'is_pilot', 'is_b2b', 'estimated_chars_count', 'estimated_normzeilen',
                   'prepay_until', 'prepay_amount');
    if health then o := o - 'category_key'; end if;
    return next o || jsonb_build_object('event_address', addr, 'description', txt, 'market_view', true);
  end loop;
end $$;
revoke all on function public.razom_market_orders() from public, anon;
grant execute on function public.razom_market_orders() to authenticated;

-- ---------- 7. Bevorstehenden Termin zurückgeben ----------
create or replace function public.razom_order_return(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; tid text; st timestamptz; pre boolean;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  tid := coalesce(o ->> 'translator_id', '');
  if o is null or tid = '' or not (tid = auth.uid()::text or (public.razom_is_admin() and public.razom_own_tr(tid::uuid))) then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if o ->> 'status' <> 'angenommen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if coalesce(o ->> 'team_parent_id', '') <> '' or coalesce((o ->> 'required_translators_count')::int, 1) > 1 then return jsonb_build_object('ok', false, 'reason', 'team'); end if;
  if coalesce(o ->> 'order_date', '') <> '' then st := public.razom_order_start(o); end if;
  if st <= now() or coalesce(o ->> 'checkin_status', '') <> '' or coalesce(o ->> 'timer_started_at', '') <> '' or coalesce(o ->> 'service_done_at', '') <> '' then
    return jsonb_build_object('ok', false, 'reason', 'started');
  end if;
  -- voll online bezahlt oder schon abgerechnet: erst klärt RAZOM das Geld (nur eine Anzahlung erstattet das System selbst)
  if coalesce(o ->> 'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid')
     and not (o ->> 'payment_status' = 'escrow_held' and exists (select 1 from public.order_prepayments q where q.order_id = p_order and q.status = 'paid' and q.stripe_payment_intent_id = o ->> 'stripe_payment_intent_id')) then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  if exists (select 1 from public.order_accounts a where a.order_id = p_order and a.document_id is not null) then return jsonb_build_object('ok', false, 'reason', 'document'); end if;
  if exists (select 1 from public.order_payments y where y.order_id = p_order and y.deleted_at is null and y.method <> 'Guthaben'
              and not exists (select 1 from public.order_prepayments q where q.payment_id = y.id)) then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  pre := exists (select 1 from public.order_prepayments where order_id = p_order and status = 'paid');
  perform set_config('razom.trusted', '1', true);
  update public.orders set status = 'offen', translator_id = null, translator_name = '', preferred_translator_id = null, direct_request = false, passed_on_at = now(),
         accepted_at = null, completion_code = null, group_forwarded_at = null,
         agreed_price = case when billing_snapshot is not null then null else agreed_price end,      -- Preis aus dem Angebot dieses Dolmetschers
         declined_by = (case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) || to_jsonb(tid)
   where id::text = p_order;
  update public.offers set status = 'zurueckgezogen' where order_id::text = p_order and translator_id::text = tid;
  perform set_config('razom.trusted', '', true);
  perform public.razom_notice(p_order, nullif(o ->> 'client_id', '')::uuid, 'returned', jsonb_build_object('refund', pre));
  return jsonb_build_object('ok', true, 'refund', pre, 'client', coalesce(o ->> 'client_id', '') <> '');   -- client = false: ohne Konto, Dolmetscher informiert selbst
end $$;
revoke all on function public.razom_order_return(text) from public, anon;
grant execute on function public.razom_order_return(text) to authenticated;

-- ---------- 8. Weg und Dauer ----------
create or replace function public.razom_order_hints(p_orders text[]) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); adm boolean := public.razom_is_admin(); acc boolean; r record; prev record; ids text[]; home double precision[]; w jsonb; pl jsonb; res jsonb := '{}'; f text;
        n integer; c integer; a integer; mn integer; ma integer; hid boolean;
begin
  if me is null or not exists (select 1 from public.profiles where id = me and role in ('translator', 'admin')) then return res; end if;
  acc := public.razom_market_access(); ids := array[me::text];
  if adm then ids := ids || coalesce(public.razom_default_tr(), '') || array(select p.id::text from public.profiles p where p.role = 'admin'); end if;
  select case when t.lat is not null then array[t.lat, t.lon] else public.razom_geo(t.home_address) end into home from public.translator_start t where t.user_id = me;
  for r in select x.id::text as id, x.place_key, x.event_address as addr, to_jsonb(x) - array['source_doc_base64', 'translated_doc_base64', 'ai_transcript'] as j
             from public.orders x where x.id::text = any (p_orders[1:150]) loop
    -- nur, was der Angemeldete ohnehin sehen darf
    if not (adm or r.j ->> 'translator_id' = me::text or r.j ->> 'preferred_translator_id' = me::text or r.j ->> 'prepay_translator_id' = me::text
            or (acc and public.razom_market_listed(r.j) and public.razom_wave_ok(r.id, me))) then continue; end if;
    w := null; pl := null; f := null;
    if r.j ->> 'service_type' is distinct from 'written_doc' and public.razom_geo(r.addr) is not null and coalesce(r.j ->> 'order_date', '') <> '' then
      select x.event_address as addr into prev from public.orders x
       where x.translator_id::text = any (ids) and x.id::text <> r.id and (x.status = 'angenommen' or public.razom_order_done(x.status))
         and left(to_jsonb(x) ->> 'order_date', 10) = left(r.j ->> 'order_date', 10) and coalesce(to_jsonb(x) ->> 'event_time', '') ~ '^\d{2}:\d{2}'
         and left(to_jsonb(x) ->> 'event_time', 5) < left(r.j ->> 'event_time', 5) and coalesce(x.service_type, '') <> 'written_doc'
         and coalesce(x.event_address, '') <> '' and x.event_address !~* '^(remote|nach absprache|online|telefon|video)'
       order by to_jsonb(x) ->> 'event_time' desc limit 1;
      if found then f := 'prev'; w := public.razom_way(public.razom_geo(prev.addr), public.razom_geo(r.addr));   -- Ort unbekannt: lieber keine Angabe als eine falsche
      elsif home is not null then f := 'home'; w := public.razom_way(home, public.razom_geo(r.addr)); end if;
    end if;
    hid := r.j ->> 'translator_id' is distinct from me::text and not adm and (r.j ->> 'health_consent_at' is not null);
    if r.place_key is not null and not hid then
      select s.visits, s.clients, s.avg_minutes into n, c, a from public.place_stats s where s.place_key = r.place_key;
      if found and n >= 3 and c >= 2 then pl := jsonb_build_object('n', n, 'avg', round(a / 5.0) * 5);
      else
        select count(*), round(avg(x.visit_minutes)) into mn, ma from public.orders x where x.place_key = r.place_key and x.translator_id::text = any (ids) and x.visit_minutes is not null and public.razom_order_done(x.status);
        if mn >= 2 then pl := jsonb_build_object('n', mn, 'avg', round(ma / 5.0) * 5); end if;
      end if;
    end if;
    if w is not null or pl is not null then
      res := res || jsonb_build_object(r.id, jsonb_strip_nulls(jsonb_build_object('way', case when w is not null then w || jsonb_build_object('from', f) end, 'place', pl)));
    end if;
  end loop;
  return res;
end $$;
revoke all on function public.razom_order_hints(text[]) from public, anon;
grant execute on function public.razom_order_hints(text[]) to authenticated;

-- Wie lange hat der Termin wirklich gedauert? (nach dem Abschluss, ein Tipp)
create or replace function public.razom_visit_minutes(p_order text, p_minutes integer) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if p_minutes is not null and p_minutes not between 5 and 1440 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set visit_minutes = p_minutes where id::text = p_order and public.razom_order_done(status)
     and (translator_id = auth.uid() or (public.razom_is_admin() and (translator_id is null or public.razom_own_tr(translator_id))));
  get diagnostics n = row_count;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', n = 1, 'reason', case when n = 1 then '' else 'state' end);
end $$;
revoke all on function public.razom_visit_minutes(text, integer) from public, anon;
grant execute on function public.razom_visit_minutes(text, integer) to authenticated;

-- ---------- 9. Einstellungen ----------
create or replace function public.razom_prepay_set(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare k text := coalesce(p ->> 'kind', 'percent'); v numeric := round(public.razom_num(p ->> 'value'), 2); onn boolean := coalesce(p ->> 'on', '') = 'true';
begin
  if auth.uid() is null or not exists (select 1 from public.profiles where id = auth.uid() and role in ('translator', 'admin')) then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not ((k = 'percent' and v between 10 and 100) or (k = 'fixed' and v between 5 and 1000)) then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  -- der Admin arbeitet über das Standard-Konto: beide Profile bleiben gleich (wie razom_schedule_set)
  update public.profiles set requires_prepayment = onn, prepay_kind = k, prepay_value = v where id = auth.uid() or (public.razom_is_admin() and id::text = public.razom_default_tr());
  return jsonb_build_object('ok', true, 'ready', public.razom_prepay_ready(auth.uid()));
end $$;
revoke all on function public.razom_prepay_set(jsonb) from public, anon;
grant execute on function public.razom_prepay_set(jsonb) to authenticated;

create or replace function public.razom_home_set(p_address text, p_lat double precision default null, p_lon double precision default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare a text := left(regexp_replace(btrim(coalesce(p_address, '')), '[<>]', '', 'g'), 200); g double precision[]; ok boolean := p_lat between 47 and 56 and p_lon between 5 and 16;
begin
  if auth.uid() is null or not exists (select 1 from public.profiles where id = auth.uid() and role in ('translator', 'admin')) then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if a = '' then delete from public.translator_start where user_id = auth.uid(); return jsonb_build_object('ok', true, 'known', false); end if;
  if length(a) < 5 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  g := public.razom_geo(a);
  if not coalesce(ok, false) and g is null then return jsonb_build_object('ok', false, 'reason', 'plz'); end if;   -- ohne Postleitzahl keine Entfernung
  insert into public.translator_start as t (user_id, home_address, lat, lon) values (auth.uid(), a, case when ok then p_lat end, case when ok then p_lon end)
  on conflict (user_id) do update set home_address = excluded.home_address, lat = excluded.lat, lon = excluded.lon, updated_at = now();
  return jsonb_build_object('ok', true, 'known', true);
end $$;
revoke all on function public.razom_home_set(text, double precision, double precision) from public, anon;
grant execute on function public.razom_home_set(text, double precision, double precision) to authenticated;

create or replace function public.razom_t149_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
declare q record; was text := coalesce(current_setting('razom.trusted', true), '');
begin
  if new.erased_at is not null and old.erased_at is null then
    delete from public.translator_start where user_id = new.id;
    for q in select id from public.order_prepayments where translator_id = new.id and status = 'requested' loop perform public.razom_prepay_close(q.id, 'cancelled'); end loop;
    perform set_config('razom.trusted', '1', true);
    update public.orders set status = 'storniert', cancelled_at = now() where client_id = new.id and status = 'awaiting_prepayment';
    perform set_config('razom.trusted', was, true);
  end if;
  return new;
end $$;
revoke all on function public.razom_t149_erase() from public, anon, authenticated;
drop trigger if exists razom_t149_erase on public.profiles;
create trigger razom_t149_erase after update on public.profiles for each row execute function public.razom_t149_erase();

-- ---------- 10. Zahlungsfenster nach einer Rückgabe (Teil 139/145) ----------
-- Gelöschte Zahlungen und Kundenguthaben des Vorgängers sperren den Auftrag nicht mehr für den nächsten Dolmetscher.
-- Direkt am aktuellen Stand der Funktionen geändert, damit andere Anpassungen daran erhalten bleiben.
do $$
declare fn text; src text; pat constant text := 'from public.order_payments y where y.order_id = p_order)'; neu constant text := 'from public.order_payments y where y.order_id = p_order and y.deleted_at is null and y.method <> ''Guthaben'')';
begin
  foreach fn in array array['public.razom_ws_acc(text)', 'public.razom_ws_order(text, jsonb)'] loop
    src := pg_get_functiondef(fn::regprocedure);
    if position(neu in src) > 0 then continue; end if;
    if position(pat in src) = 0 then raise exception 'Teil 149: % hat sich geändert, bitte die Prüfung der Zahlungen anpassen', fn; end if;
    src := replace(src, pat, neu);
    if fn like '%ws_acc%' then
      src := replace(src, 'delete from public.order_items where order_id = p_order;', 'delete from public.order_items where order_id = p_order;
    update public.order_payments set deleted_at = now() where order_id = p_order and method = ''Guthaben'' and deleted_at is null;   -- bucht razom_ws_pull neu');
    end if;
    execute src;
  end loop;
end $$;

notify pgrst, 'reload schema';
