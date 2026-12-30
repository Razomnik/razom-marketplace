-- RAZOM · Teil 190: Offene Rechnungen („Дебиторка“) – persönlicher Link https://app.razomhilfe.de/pay/<token>, auch für Kunden ohne Konto
--   client_open_items   offene Rechnungen, die außerhalb der App ausgestellt wurden: nur Nummer, Datum, Frist und Betrag (kein zweites Rechnungssystem)
--   pay_links           je Kundenkarte ein geheimer Link; der Admin kann ihn erneuern, dann gilt der alte nicht mehr
--   pay_link_claims     Konto, in dem diese offenen Rechnungen angezeigt werden (siehe razom_pay_claim)
--   pay_link_plans      „Ich überweise“ / „Ich zahle bar“ mit Tag, Uhrzeit, Ort und Kommentar
--   debt_payments       Online-Zahlungen (Stripe) zu offenen Rechnungen
-- Was offen ist, wird immer frisch berechnet (razom_debt_all), nur Forderungen von RAZOM selbst, nie die anderer Dolmetscher.
-- Der Link zeigt nur Nummer, Datum, Frist und Betrag: keinen Namen, keine Leistung, keinen Ort. Er wird nie von selbst verschickt.
-- Tabellen: lesen nur Admin, schreiben nur Funktionen. Idempotent.

alter table public.platform_settings add column if not exists cash_place text not null default 'Ludwigsburg Bahnhof';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'platform_settings_cash_place_ck') then
    alter table public.platform_settings add constraint platform_settings_cash_place_ck check (char_length(btrim(cash_place)) between 2 and 120 and cash_place !~ '[<>]');
  end if;
end $$;

-- ---------- 1. Tabellen ----------
create table if not exists public.client_open_items (
  id          uuid primary key default gen_random_uuid(),
  client_id   uuid not null references public.clients (id) on delete cascade,
  number      text not null default '' check (char_length(number) <= 40),
  issued_on   date not null,
  due_on      date,
  amount      numeric(10, 2) not null check (amount > 0 and amount <= 100000),
  paid_sum    numeric(10, 2) not null default 0 check (paid_sum >= 0 and paid_sum <= amount),
  status      text not null default 'open' check (status in ('open', 'paid', 'cancelled')),
  closed_at   timestamptz,
  created_at  timestamptz not null default now()
);
create index if not exists client_open_items_open on public.client_open_items (client_id) where status = 'open';
create unique index if not exists client_open_items_number on public.client_open_items (client_id, lower(number)) where number <> '' and status <> 'cancelled';

create table if not exists public.pay_links (
  client_id   uuid primary key references public.clients (id) on delete cascade,
  token       text not null unique check (token ~ '^[A-Za-z0-9_-]{24,64}$'),
  created_at  timestamptz not null default now(),
  opened_at   timestamptz
);

create table if not exists public.pay_link_claims (
  client_id   uuid not null references public.clients (id) on delete cascade,
  profile_id  uuid not null references public.profiles (id) on delete cascade,
  verified    boolean not null default false,              -- Telefon (Telegram) oder E-Mail (Google) stimmt mit der Karte überein
  created_at  timestamptz not null default now(),
  primary key (client_id, profile_id)
);
create unique index if not exists pay_link_claims_one on public.pay_link_claims (client_id) where not verified;   -- nur über den Link: höchstens ein Konto
create index if not exists pay_link_claims_profile on public.pay_link_claims (profile_id);

create table if not exists public.pay_link_plans (
  id           uuid primary key default gen_random_uuid(),
  client_id    uuid not null references public.clients (id) on delete cascade,
  kind         text not null check (kind in ('transfer', 'cash')),
  planned_on   date not null,
  planned_time text not null default '' check (planned_time ~ '^(([01]\d|2[0-3]):[0-5]\d)?$'),
  place        text not null default '' check (char_length(place) <= 120),
  note         text not null default '' check (char_length(note) <= 300),
  amount       numeric(10, 2) not null,
  status       text not null default 'open' check (status in ('open', 'done', 'replaced')),
  created_at   timestamptz not null default now(),
  notified_at  timestamptz
);
create unique index if not exists pay_link_plans_open on public.pay_link_plans (client_id) where status = 'open';

create table if not exists public.debt_payments (
  id                uuid primary key default gen_random_uuid(),
  client_id         uuid references public.clients (id) on delete set null,
  items             jsonb not null,                         -- [{src, id, number, amount}] zum Zeitpunkt der Zahlung
  amount            numeric(10, 2) not null check (amount > 0),
  extra             numeric(10, 2) not null default 0,       -- war inzwischen schon beglichen: der Admin erstattet
  status            text not null default 'open' check (status in ('open', 'paid', 'closed')),
  stripe_session_id text,
  stripe_intent_id  text,
  created_at        timestamptz not null default now(),
  paid_at           timestamptz,
  notified_at       timestamptz
);
create index if not exists debt_payments_client on public.debt_payments (client_id, created_at desc);

do $$
declare x text;
begin
  foreach x in array array['client_open_items', 'pay_links', 'pay_link_claims', 'pay_link_plans', 'debt_payments'] loop
    execute format('alter table public.%I enable row level security', x);
    execute format('drop policy if exists %I on public.%I', x || '_t190_read', x);
    execute format('create policy %I on public.%I for select to authenticated using (public.razom_is_admin())', x || '_t190_read', x);
    execute format('revoke all on public.%I from public, anon, authenticated', x);
    execute format('grant select on public.%I to authenticated', x);
    execute format('grant select, insert, update, delete on public.%I to service_role', x);
  end loop;
end $$;
-- für die Migrationsprüfung (npm run check:rls) ausdrücklich
alter table public.client_open_items enable row level security;
alter table public.pay_links         enable row level security;
alter table public.pay_link_claims   enable row level security;
alter table public.pay_link_plans    enable row level security;
alter table public.debt_payments     enable row level security;

-- ---------- 2. Was ist offen? ----------
-- Forderungen des Betreibers: eigene Belege des Admins bzw. des Standard-Dolmetschers
create or replace function public.razom_debt_own(p_uid text) returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce(p_uid, '') = '' or p_uid = public.razom_default_tr() or exists (select 1 from public.profiles p where p.id::text = p_uid and p.role = 'admin') $$;

-- src: doc (Rechnung im Arbeitsbereich) · order (Vermerk „Nicht bezahlt“ am Auftrag) · usage (Anrufe, Terminbuchungen) · item (Rechnung außerhalb der App)
-- „offen“ nach denselben Regeln wie razom_client_step (Teil 169)
create or replace function public.razom_debt_all() returns table (client_id uuid, src text, id text, number text, service_on date, due_on date, amount numeric)
  language sql stable security definer set search_path = public as $$
  with o as (
    select x.id::text oid, x.status::text st, to_jsonb(x) j from public.orders x
  ), doc as (
    select o.oid, dc.number, public.razom_date(o.j ->> 'order_date') d, coalesce((select max(t.due_date) from public.tasks t where t.document_id = dc.id), dc.due_date) due, a.remaining_sum amt
      from public.order_accounts a join public.documents dc on dc.id = a.document_id and dc.type = 'RE' join o on o.oid = a.order_id
     where a.remaining_sum > 0 and public.razom_debt_own(a.owner_id::text)
  ), mark as (
    select o.oid, coalesce(o.j ->> 'invoice_number', '') number, public.razom_date(o.j ->> 'order_date') d, null::date due,
           public.razom_t87_amount(o.j) - coalesce(public.razom_num(o.j ->> 'prepaid_eur'), 0) amt
      from o
     where o.st in ('angenommen', 'abgeschlossen') and (o.st = 'abgeschlossen' or public.razom_date(o.j ->> 'order_date') < public.razom_berlin_today())
       and o.j ->> 'team_parent_id' is null and not coalesce((o.j ->> 'is_volunteer')::boolean, false) and coalesce(o.j ->> 'dispute_status', '') <> 'open'
       and public.razom_debt_own(o.j ->> 'translator_id')
       and not exists (select 1 from public.order_accounts a where a.order_id = o.oid and a.document_id is not null)
       and case when coalesce(o.j ->> 'pay_mark', '') <> '' then o.j ->> 'pay_mark' = 'offen'
                when o.j ->> 'paid_at' is not null or o.j ->> 'paid_confirmed_at' is not null or coalesce(o.j ->> 'payment_status', '') in ('escrow_held', 'paid_out', 'refunded', 'invoice_paid')
                  or exists (select 1 from public.client_doc_requests q where q.order_id = o.oid and q.status = 'erledigt' and q.kind in ('quittung', 'zahlung')) then false
                else o.j ->> 'payment_status' = 'invoice_open' or exists (select 1 from public.client_doc_requests q where q.order_id = o.oid and q.status = 'erledigt' and q.kind = 'rechnung') end
  ), r as (
    select public.razom_ws_client(doc.oid) c, 'doc' s, doc.* from doc
    union all select public.razom_ws_client(mark.oid), 'order', mark.* from mark where mark.amt > 0
    union all select k.id, 'usage', k.id::text, '', null, null, k.open_amount_eur from public.clients k where k.open_amount_eur > 0
    union all select i.client_id, 'item', i.id::text, i.number, i.issued_on, i.due_on, i.amount - i.paid_sum from public.client_open_items i where i.status = 'open' and i.amount > i.paid_sum
  )
  select r.c, r.s, r.oid, r.number, r.d, r.due, round(r.amt, 2) from r left join public.clients k on k.id = r.c where r.c is null or k.erased_at is null $$;

create or replace function public.razom_debt_json(p_client uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('src', d.src, 'id', d.id, 'number', d.number, 'date', d.service_on, 'due', d.due_on, 'amount', d.amount,
           'overdue', coalesce(d.due_on < public.razom_berlin_today(), false)) order by coalesce(d.due_on, d.service_on) nulls last, d.id), '[]'::jsonb)
    from public.razom_debt_all() d where d.client_id = p_client $$;

create or replace function public.razom_pay_token(p_client uuid, p_new boolean default false) returns text
  language plpgsql security definer set search_path = public as $$
declare tk text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''); r text;
begin
  if p_new then
    insert into public.pay_links (client_id, token) values (p_client, tk)
      on conflict (client_id) do update set token = excluded.token, created_at = now(), opened_at = null returning token into r;
    delete from public.pay_link_claims where client_id = p_client and not verified;   -- wer nur den alten Link kannte, sieht nichts mehr
  else
    insert into public.pay_links (client_id, token) values (p_client, tk) on conflict (client_id) do nothing;
    select token into r from public.pay_links where client_id = p_client;
  end if;
  return r;
end $$;

-- ---------- 3. Zahlseite (nur Edge Function create-checkout-session, dort mit Begrenzung je IP) ----------
create or replace function public.razom_pay_client(p_token text) returns public.clients
  language sql stable security definer set search_path = public as $$
  select c.* from public.pay_links l join public.clients c on c.id = l.client_id where l.token = p_token and c.erased_at is null $$;

create or replace function public.razom_pay_info(p_token text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients := public.razom_pay_client(p_token); it jsonb; bank jsonb; pl jsonb; place text;
begin
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'link'); end if;
  update public.pay_links set opened_at = now() where client_id = c.id and opened_at is null;
  it := public.razom_debt_json(c.id);
  select s.cash_place into place from public.platform_settings s order by s.id::text limit 1;
  select jsonb_build_object('holder', coalesce(nullif(b.business_name, ''), p.full_name, ''), 'iban', b.iban, 'bic', b.bic) into bank
    from public.translator_billing_profiles b join public.profiles p on p.id = b.user_id
   where b.iban <> '' and p.erased_at is null and public.razom_debt_own(b.user_id::text) order by (b.user_id::text = public.razom_default_tr()) desc nulls last limit 1;
  select jsonb_build_object('kind', q.kind, 'date', q.planned_on, 'time', q.planned_time, 'place', q.place, 'note', q.note) into pl
    from public.pay_link_plans q where q.client_id = c.id and q.status = 'open' and q.planned_on >= public.razom_berlin_today();
  return jsonb_build_object('ok', true, 'items', it, 'total', coalesce((select sum((x ->> 'amount')::numeric) from jsonb_array_elements(it) x), 0),
    'cash_place', coalesce(place, 'Ludwigsburg Bahnhof'), 'bank', bank, 'plan', pl,
    'paid_at', (select max(y.paid_at) from public.debt_payments y where y.client_id = c.id and y.status = 'paid'));
end $$;

create or replace function public.razom_pay_plan(p_token text, p_kind text, p_date text, p_time text, p_place text, p_note text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients := public.razom_pay_client(p_token); d date := public.razom_date(p_date); today date := public.razom_berlin_today(); s numeric; pl text;
begin
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'link'); end if;
  if p_kind is null or p_kind not in ('transfer', 'cash') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if d is null or d < today or d > today + 90 then return jsonb_build_object('ok', false, 'reason', 'date'); end if;
  if coalesce(p_time, '') !~ '^(([01]\d|2[0-3]):[0-5]\d)?$' then return jsonb_build_object('ok', false, 'reason', 'time'); end if;
  perform 1 from public.clients where id = c.id for update;   -- zwei Fenster gleichzeitig
  select sum(x.amount) into s from public.razom_debt_all() x where x.client_id = c.id;
  if coalesce(s, 0) <= 0 then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  if (select count(*) from public.pay_link_plans where client_id = c.id and created_at > now() - interval '24 hours') >= 10 then return jsonb_build_object('ok', false, 'reason', 'too_many'); end if;
  if p_kind = 'cash' then
    pl := public.razom_ws_txt(p_place, 120);
    if pl = '' then select t.cash_place into pl from public.platform_settings t order by t.id::text limit 1; end if;
  end if;
  update public.pay_link_plans set status = 'replaced' where client_id = c.id and status = 'open';
  insert into public.pay_link_plans (client_id, kind, planned_on, planned_time, place, note, amount)
  values (c.id, p_kind, d, case when p_kind = 'cash' then coalesce(p_time, '') else '' end, coalesce(pl, ''), public.razom_ws_txt(p_note, 300), s);
  return jsonb_build_object('ok', true, 'plan', public.razom_pay_info(p_token) -> 'plan');
end $$;

-- Online-Zahlung vorbereiten. Unveränderte offene Sitzung wird wiederverwendet, damit niemand zweimal zahlt; „old“ schließt die Edge Function bei Stripe.
create or replace function public.razom_debt_checkout(p_token text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients := public.razom_pay_client(p_token); it jsonb; s numeric; q public.debt_payments; old jsonb;
begin
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'link'); end if;
  perform 1 from public.clients where id = c.id for update;
  select jsonb_agg(x - 'overdue' - 'due' - 'date'), sum((x ->> 'amount')::numeric) into it, s from jsonb_array_elements(public.razom_debt_json(c.id)) x;
  if coalesce(s, 0) <= 0 then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  select * into q from public.debt_payments y where y.client_id = c.id and y.status = 'open' and y.items = it and y.created_at > now() - interval '20 hours' order by y.created_at desc limit 1;
  select coalesce(jsonb_agg(jsonb_build_object('id', y.id, 'session', y.stripe_session_id)), '[]'::jsonb) into old
    from public.debt_payments y where y.client_id = c.id and y.status = 'open' and y.id is distinct from q.id and y.stripe_session_id is not null;
  if q.id is null then insert into public.debt_payments (client_id, items, amount) values (c.id, it, s) returning * into q; end if;
  return jsonb_build_object('ok', true, 'id', q.id, 'cents', round(q.amount * 100)::integer, 'session', q.stripe_session_id, 'old', old,
    'numbers', coalesce((select string_agg(x ->> 'number', ', ') from jsonb_array_elements(q.items) x where x ->> 'number' <> ''), ''));
end $$;

-- Zahlung verbuchen (Webhook). Mehrfach aufrufbar. „extra“ = was inzwischen schon beglichen war.
create or replace function public.razom_debt_paid(p_id uuid, p_session text, p_intent text, p_cents integer) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare q public.debt_payments; x jsonb; a public.order_accounts; want numeric; take numeric; done numeric := 0; today date := public.razom_berlin_today();
begin
  select * into q from public.debt_payments where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if q.status = 'paid' then return jsonb_build_object('ok', q.stripe_intent_id is not distinct from p_intent, 'reason', 'double'); end if;
  if round(q.amount * 100)::integer is distinct from p_cents then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  for x in select value from jsonb_array_elements(q.items) loop
    want := (x ->> 'amount')::numeric; take := 0;
    if x ->> 'src' in ('doc', 'order') then
      select * into a from public.order_accounts where order_id = x ->> 'id' for update;
      if found and a.total > 0 then
        take := least(want, greatest(a.remaining_sum, 0));
        if take > 0 then
          insert into public.order_payments (owner_id, order_id, amount, method, paid_at, note) values (a.owner_id, a.order_id, take, 'Kartenzahlung', today, 'Online (Stripe)');
          perform public.razom_ws_recalc(a.order_id, true);
        end if;
      else
        perform set_config('razom.ws', '1', true); perform set_config('razom.trusted', '1', true);
        update public.orders set pay_mark = 'bezahlt', paid_confirmed_at = coalesce(paid_confirmed_at, now()), paid_method = 'karte'
         where id::text = x ->> 'id' and pay_mark is distinct from 'bezahlt' and paid_confirmed_at is null;
        if found then take := want; end if;
        perform set_config('razom.ws', '', true); perform set_config('razom.trusted', '', true);
      end if;
    elsif x ->> 'src' = 'usage' then
      select least(want, greatest(k.open_amount_eur, 0)) into take from public.clients k where k.id::text = x ->> 'id' for update; take := coalesce(take, 0);
      if take > 0 then
        update public.clients set open_amount_eur = open_amount_eur - take where id::text = x ->> 'id';
        insert into public.client_usage_logs (client_id, type, amount_eur, note) values ((x ->> 'id')::uuid, 'payment', -take, 'Online (Stripe)');
      end if;
    elsif x ->> 'src' = 'item' then
      select least(want, i.amount - i.paid_sum) into take from public.client_open_items i where i.id::text = x ->> 'id' and i.status = 'open' for update; take := coalesce(take, 0);
      if take > 0 then
        update public.client_open_items set paid_sum = paid_sum + take, status = case when paid_sum + take >= amount then 'paid' else 'open' end, closed_at = case when paid_sum + take >= amount then now() end where id::text = x ->> 'id';
      end if;
    end if;
    done := done + take;
  end loop;
  update public.debt_payments set status = 'paid', paid_at = now(), stripe_session_id = p_session, stripe_intent_id = p_intent, extra = greatest(q.amount - done, 0) where id = q.id;
  if not exists (select 1 from public.razom_debt_all() d where d.client_id = q.client_id) then update public.pay_link_plans set status = 'done' where client_id = q.client_id and status = 'open'; end if;
  return jsonb_build_object('ok', true, 'extra', greatest(q.amount - done, 0));
end $$;

-- ---------- 4. Konto des Kunden ----------
-- E-Mail, die Google bestätigt hat. Die E-Mail im Konto selbst zählt nicht: solange „Confirm email“ in Supabase aus ist, beweist sie nichts.
create or replace function public.razom_google_mail(p_uid uuid) returns text
  language plpgsql stable security definer set search_path = public as $$
declare r text := '';
begin
  if to_regclass('auth.identities') is null then return ''; end if;
  execute $q$select lower(i.identity_data ->> 'email') from auth.identities i where i.user_id = $1 and i.provider = 'google' and i.identity_data ->> 'email_verified' = 'true' limit 1$q$ into r using p_uid;
  return coalesce(r, '');
end $$;

-- Gehört die Karte nachweislich diesem Konto? (bestätigtes Telefon oder Google-E-Mail, eindeutig in der Kartei)
create or replace function public.razom_card_match(p_client uuid, p_uid uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.clients c, (select coalesce(public.razom_verified_phone(p_uid), '') ph, public.razom_google_mail(p_uid) em) v
    where c.id = p_client and c.erased_at is null and (
      (v.ph <> '' and c.phone_norm = v.ph and not exists (select 1 from public.clients k where k.phone_norm = v.ph and k.id <> c.id and k.erased_at is null and k.profile_id is distinct from p_uid))
      or (v.em <> '' and lower(btrim(c.email)) = v.em and not exists (select 1 from public.clients k where lower(btrim(k.email)) = v.em and k.id <> c.id and k.erased_at is null and k.profile_id is distinct from p_uid)))) $$;

-- Nach der Anmeldung über den Link. Der Link allein beweist nicht, wer man ist (er lässt sich weiterleiten). Darum:
--   bestätigter Kontakt passt → Rechnungen fest zuordnen und, wenn möglich, die ganze Kundenkarte verknüpfen (Teil 87)
--   nur der Link            → das Konto sieht genau diese offenen Rechnungen, sonst nichts aus der Karte; höchstens ein Konto je Link
create or replace function public.razom_pay_claim(p_token text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); c public.clients := public.razom_pay_client(p_token); ok boolean;
begin
  if uid is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not exists (select 1 from public.profiles p where p.id = uid and p.role = 'client' and p.erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'role'); end if;
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'link'); end if;
  perform 1 from public.clients where id = c.id for update;
  if c.profile_id = uid then return jsonb_build_object('ok', true, 'how', 'own'); end if;
  ok := public.razom_card_match(c.id, uid);
  if ok then
    delete from public.pay_link_claims where client_id = c.id and not verified;
    insert into public.pay_link_claims (client_id, profile_id, verified) values (c.id, uid, true) on conflict (client_id, profile_id) do update set verified = true;
    if c.profile_id is null and c.phone_norm <> '' and c.phone_norm = public.razom_verified_phone(uid) then
      begin perform public.razom_client_autolink(uid); exception when others then raise warning 'pay_claim autolink: %', sqlerrm; end;
    end if;
  elsif c.profile_id is not null or exists (select 1 from public.pay_link_claims k where k.client_id = c.id and k.profile_id <> uid) then
    return jsonb_build_object('ok', false, 'reason', 'taken');
  else
    insert into public.pay_link_claims (client_id, profile_id) values (c.id, uid) on conflict (client_id, profile_id) do nothing;
  end if;
  perform public.razom_sec_log('pay_link_claim', 'info', 'clients', c.id::text, jsonb_build_object('verified', ok));
  return jsonb_build_object('ok', true, 'how', case when ok then 'verified' else 'link' end);
end $$;

-- „Meine offenen Rechnungen“: eigene Karte, zugeordnete Karten und Karten mit demselben bestätigten Kontakt
create or replace function public.razom_my_debts() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); r record; g jsonb := '[]'; ph text; em text;
begin
  if uid is null or not exists (select 1 from public.profiles p where p.id = uid and p.role = 'client' and p.erased_at is null) then return jsonb_build_object('ok', false, 'groups', g, 'total', 0); end if;
  ph := coalesce(public.razom_verified_phone(uid), ''); em := public.razom_google_mail(uid);
  for r in select c.id, d.s, d.n, (c.profile_id is not distinct from uid) own
             from (select x.client_id, sum(x.amount) s, count(*) n from public.razom_debt_all() x where x.client_id is not null group by 1) d
             join public.clients c on c.id = d.client_id
            where c.profile_id = uid or exists (select 1 from public.pay_link_claims k where k.client_id = c.id and k.profile_id = uid)
               or (c.profile_id is null and ((ph <> '' and c.phone_norm = ph) or (em <> '' and lower(btrim(c.email)) = em)) and public.razom_card_match(c.id, uid))
            order by own desc, c.created_at loop
    g := g || jsonb_build_object('token', public.razom_pay_token(r.id), 'total', r.s, 'count', r.n);
  end loop;
  return jsonb_build_object('ok', true, 'groups', g, 'total', coalesce((select sum((x ->> 'total')::numeric) from jsonb_array_elements(g) x), 0));
end $$;

-- ---------- 5. Admin ----------
create or replace function public.razom_debts_admin() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return jsonb_build_object('ok', true, 'cash_place', (select s.cash_place from public.platform_settings s order by s.id::text limit 1),
    'clients', coalesce((select jsonb_agg(q.j order by q.late desc, q.s desc) from (
      select sum(d.amount) s, coalesce(max(public.razom_berlin_today() - d.due_on), 0) late, jsonb_build_object('id', c.id, 'name', c.full_name, 'phone', c.phone, 'app', c.profile_id is not null, 'total', sum(d.amount),
          'late', greatest(coalesce(max(public.razom_berlin_today() - d.due_on), 0), 0), 'items', public.razom_debt_json(c.id),
          'token', (select l.token from public.pay_links l where l.client_id = c.id), 'opened_at', (select l.opened_at from public.pay_links l where l.client_id = c.id),
          'plan', (select to_jsonb(p) - 'client_id' - 'notified_at' from public.pay_link_plans p where p.client_id = c.id and p.status = 'open'),
          'claims', coalesce((select jsonb_agg(jsonb_build_object('id', k.profile_id, 'name', p.full_name, 'verified', k.verified)) from public.pay_link_claims k join public.profiles p on p.id = k.profile_id where k.client_id = c.id), '[]'::jsonb)) j
        from public.razom_debt_all() d join public.clients c on c.id = d.client_id group by c.id) q), '[]'::jsonb),
    -- Auftrag ohne eindeutige Kundenkarte: hier kann noch kein Link entstehen
    'loose', coalesce((select jsonb_agg(jsonb_build_object('order_id', d.id, 'name', coalesce(o.client_name, ''), 'amount', d.amount, 'date', d.service_on, 'number', d.number,
          'why', case when coalesce(public.razom_phone_norm(to_jsonb(o) ->> 'contact_phone'), '') = '' then 'phone' when exists (select 1 from public.clients c where c.phone_norm = public.razom_phone_norm(to_jsonb(o) ->> 'contact_phone') and c.erased_at is null) then 'many' else 'new' end) order by d.service_on)
        from public.razom_debt_all() d join public.orders o on o.id::text = d.id where d.client_id is null), '[]'::jsonb),
    'refunds', coalesce((select jsonb_agg(jsonb_build_object('id', y.id, 'extra', y.extra, 'at', y.paid_at, 'name', c.full_name)) from public.debt_payments y left join public.clients c on c.id = y.client_id where y.extra > 0 and y.paid_at > now() - interval '30 days'), '[]'::jsonb));
end $$;

create or replace function public.razom_debt_link(p_client uuid, p_new boolean default false) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if not exists (select 1 from public.clients where id = p_client and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'client'); end if;
  return jsonb_build_object('ok', true, 'token', public.razom_pay_token(p_client, coalesce(p_new, false)));
end $$;

-- Kundenkarte aus einem Auftrag ohne Konto (Name und Telefon stehen dort schon)
create or replace function public.razom_debt_card(p_order text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; ph text; r uuid;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  r := public.razom_ws_client(p_order); if r is not null then return jsonb_build_object('ok', true, 'id', r); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  ph := public.razom_phone_norm(coalesce(o ->> 'contact_phone', ''));
  if coalesce(ph, '') = '' or o ->> 'client_id' is not null then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;
  if exists (select 1 from public.clients where phone_norm = ph and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'many'); end if;
  insert into public.clients (full_name, phone) values (coalesce(nullif(public.razom_ws_txt(o ->> 'client_name', 160), ''), 'Kunde'), ph) returning id into r;
  return jsonb_build_object('ok', true, 'id', r);
end $$;

create or replace function public.razom_debt_item_add(p_client uuid, p_number text, p_issued text, p_due text, p_amount numeric) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d date := public.razom_date(p_issued); u date := public.razom_date(p_due); n text := public.razom_ws_txt(p_number, 40); r uuid;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if not exists (select 1 from public.clients where id = p_client and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'client'); end if;
  if d is null or d > public.razom_berlin_today() or d < date '2020-01-01' or (u is not null and u < d) then return jsonb_build_object('ok', false, 'reason', 'date'); end if;
  if p_amount is null or p_amount <= 0 or p_amount > 100000 then return jsonb_build_object('ok', false, 'reason', 'amount'); end if;
  -- dieselbe Nummer ist schon als Beleg der App offen: nicht doppelt fordern
  if n <> '' and (exists (select 1 from public.client_open_items i where i.client_id = p_client and lower(i.number) = lower(n) and i.status <> 'cancelled')
     or exists (select 1 from public.documents x where lower(x.number) = lower(n) and x.type = 'RE' and public.razom_debt_own(x.owner_id::text))) then return jsonb_build_object('ok', false, 'reason', 'number'); end if;
  insert into public.client_open_items (client_id, number, issued_on, due_on, amount) values (p_client, n, d, u, round(p_amount, 2)) returning id into r;
  return jsonb_build_object('ok', true, 'id', r);
end $$;

create or replace function public.razom_debt_item_close(p_id uuid, p_status text) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_status is null or p_status not in ('paid', 'cancelled') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  update public.client_open_items set status = p_status, paid_sum = case when p_status = 'paid' then amount else paid_sum end, closed_at = now() where id = p_id and status = 'open';
  return jsonb_build_object('ok', found);
end $$;

create or replace function public.razom_debt_plan_done(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  update public.pay_link_plans set status = 'done' where id = p_id and status = 'open';
  return jsonb_build_object('ok', found);
end $$;

create or replace function public.razom_debt_unclaim(p_client uuid, p_profile uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  delete from public.pay_link_claims where client_id = p_client and profile_id = p_profile;
  return jsonb_build_object('ok', found, 'token', public.razom_pay_token(p_client, true));   -- alter Link gilt nicht mehr
end $$;

-- ---------- 6. Löschung, Aufbewahrung, Auskunft ----------
create or replace function public.clients_t190_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.pay_links where client_id = new.id; delete from public.pay_link_claims where client_id = new.id; delete from public.pay_link_plans where client_id = new.id;
  return null;
end $$;
drop trigger if exists clients_t190_erase on public.clients;
create trigger clients_t190_erase after update of erased_at on public.clients for each row when (new.erased_at is not null and old.erased_at is null) execute function public.clients_t190_erase();
create or replace function public.profiles_t190_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin delete from public.pay_link_claims where profile_id = new.id; return null; end $$;
drop trigger if exists profiles_t190_erase on public.profiles;
create trigger profiles_t190_erase after update of erased_at on public.profiles for each row when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t190_erase();

-- Termine zur Übergabe höchstens 90 Tage nach dem genannten Tag, unbezahlte Zahlungsversuche 30 Tage
create or replace function public.razom_debt_cleanup() returns void language sql security definer set search_path = public as $$
  delete from public.pay_link_plans where planned_on < public.razom_berlin_today() - 90;
  delete from public.debt_payments where status in ('open', 'closed') and created_at < now() - interval '30 days' $$;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-debt-cleanup', '5 4 * * *', $job$ select public.razom_debt_cleanup(); $job$);
  end if;
exception when others then raise notice 'pg_cron nicht verfügbar: %', sqlerrm;
end $$;

do $$ begin
  if to_regprocedure('public.razom_my_data_export_t189()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t189; end if;
end $$;
create or replace function public.razom_my_data_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t189(); c text;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  select id::text into c from public.clients where profile_id = auth.uid();
  r := jsonb_set(r, '{data,open_invoices}', coalesce(public.razom_debt_json(c::uuid), '[]'::jsonb));
  r := jsonb_set(r, '{data,payment_plans}', coalesce(public.razom_rows('pay_link_plans', 'client_id::text = $1', coalesce(c, '-'), array['notified_at']), '[]'::jsonb));
  return jsonb_set(r, '{data,online_payments}', coalesce(public.razom_rows('debt_payments', 'client_id::text = $1', coalesce(c, '-'), array['notified_at']), '[]'::jsonb));
end $$;

-- ---------- 7. Ausführungsrechte ----------
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('razom_debt_own', 'razom_debt_all', 'razom_debt_json', 'razom_pay_token', 'razom_pay_client', 'razom_pay_info', 'razom_pay_plan', 'razom_debt_checkout', 'razom_debt_paid', 'razom_google_mail',
                              'razom_card_match', 'razom_pay_claim', 'razom_my_debts', 'razom_debts_admin', 'razom_debt_link', 'razom_debt_card', 'razom_debt_item_add', 'razom_debt_item_close', 'razom_debt_plan_done', 'razom_debt_unclaim',
                              'clients_t190_erase', 'profiles_t190_erase', 'razom_debt_cleanup', 'razom_my_data_export', 'razom_my_data_export_t189') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    if f::text ~ '^(public\.)?(razom_pay_info|razom_pay_plan|razom_debt_checkout|razom_debt_paid)\(' then execute format('grant execute on function %s to service_role', f);
    elsif f::text ~ '^(public\.)?(razom_pay_claim|razom_my_debts|razom_debts_admin|razom_debt_link|razom_debt_card|razom_debt_item_add|razom_debt_item_close|razom_debt_plan_done|razom_debt_unclaim|razom_my_data_export)\(' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;

notify pgrst, 'reload schema';
