-- RAZOM · Teil 228: eigene Aufträge und eigene Kunden auf allen Geräten, vereinbarter Preis bleibt fest, eigener Zeittakt gilt
--   1. translator_records: von Hand erfasste Aufträge, eigene Kundenkartei und ihre Löschfrist. Liest und schreibt nur der Inhaber (auch der Admin nicht).
--   2. Den vereinbarten Preis ändert der Dolmetscher nur über razom_price_change; er gilt erst nach der Bestätigung des Kunden.
--   3. Abrechnungstakt: eigener Takt aus dem Profil, sonst der Standard der Plattform (mindestens 15 Minuten).
-- Mehrfach ausführbar.

-- ---------- 1. Eigene Aufträge und Kunden ----------
create table if not exists public.translator_records (
  owner_id   uuid not null references auth.users (id) on delete cascade,
  kind       text not null check (kind in ('order', 'client', 'crm')),
  id         text not null check (id ~ '^[A-Za-z0-9_-]{1,60}$'),
  data       jsonb not null default '{}'::jsonb check (jsonb_typeof(data) = 'object' and length(data::text) <= 30000),
  edited_at  timestamptz not null,                  -- Zeit der Änderung auf dem Gerät: die neuere gewinnt
  deleted_at timestamptz,                           -- gelöscht: nur die Kennung bleibt, damit andere Geräte es erfahren
  synced_at  timestamptz not null default now(),
  primary key (owner_id, kind, id)
);
create index if not exists translator_records_synced on public.translator_records (owner_id, synced_at);
alter table public.translator_records enable row level security;
revoke all on public.translator_records from public, anon, authenticated;
grant select on public.translator_records to authenticated;
grant all on public.translator_records to service_role;
drop policy if exists translator_records_own on public.translator_records;
create policy translator_records_own on public.translator_records for select to authenticated using (owner_id = auth.uid());

-- p_items: [{ k: order | client | crm, id, t: Millisekunden, d: {…} } oder { k, id, t, del: true }]. Antwort: was sich seit p_since geändert hat.
create or replace function public.razom_own_sync(p_items jsonb default '[]', p_since timestamptz default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); x jsonb; at timestamptz; n integer; del boolean;
begin
  if me is null or not exists (select 1 from public.profiles where id = me and role in ('translator', 'admin') and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if jsonb_typeof(coalesce(p_items, '[]')) <> 'array' or jsonb_array_length(coalesce(p_items, '[]')) > 300 then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  perform pg_advisory_xact_lock(hashtextextended('razom.own:' || me::text, 0));
  select count(*) into n from public.translator_records where owner_id = me;
  for x in select value from jsonb_array_elements(coalesce(p_items, '[]')) loop
    del := coalesce(x ->> 'del', '') = 'true';
    if coalesce(x ->> 'k', '') not in ('order', 'client', 'crm') or coalesce(x ->> 'id', '') !~ '^[A-Za-z0-9_-]{1,60}$' or coalesce(x ->> 't', '') !~ '^\d{1,14}$'
       or (not del and (jsonb_typeof(x -> 'd') is distinct from 'object' or length((x -> 'd')::text) > 30000)) then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
    if not exists (select 1 from public.translator_records where owner_id = me and kind = x ->> 'k' and id = x ->> 'id') then
      n := n + 1; if n > 10000 then return jsonb_build_object('ok', false, 'reason', 'limit'); end if;
    end if;
    at := least(to_timestamp((x ->> 't')::numeric / 1000), now());
    insert into public.translator_records as r (owner_id, kind, id, data, edited_at, deleted_at, synced_at)
      values (me, x ->> 'k', x ->> 'id', case when del then '{}'::jsonb else x -> 'd' end, at, case when del then now() end, now())
      on conflict (owner_id, kind, id) do update set data = excluded.data, edited_at = excluded.edited_at, deleted_at = excluded.deleted_at, synced_at = excluded.synced_at
      where excluded.edited_at > r.edited_at;
  end loop;
  return jsonb_build_object('ok', true, 'now', now(), 'rows', (select coalesce(jsonb_agg(jsonb_build_object('k', r.kind, 'id', r.id, 't', floor(extract(epoch from r.edited_at) * 1000))
      || case when r.deleted_at is null then jsonb_build_object('d', r.data) else '{"del": true}'::jsonb end order by r.edited_at), '[]'::jsonb)
    from public.translator_records r where r.owner_id = me and (p_since is null or r.synced_at > p_since - interval '2 minutes')));
end $$;
revoke all on function public.razom_own_sync(jsonb, timestamptz) from public, anon;
grant execute on function public.razom_own_sync(jsonb, timestamptz) to authenticated;

create or replace function public.razom_day(p text) returns date language plpgsql immutable set search_path = public as $$
begin return case when p ~ '^\d{4}-\d{2}-\d{2}' then left(p, 10)::date end; exception when others then return null; end $$;
revoke all on function public.razom_day(text) from public, anon, authenticated;

-- Fristen gelten auch, wenn niemand die App öffnet: inaktive Kunden nach der Einstellung des Dolmetschers (Standard 30 Tage), eigene Aufträge 3 Jahre nach dem Termin
create or replace function public.razom_own_purge() returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer; m integer; today date := public.razom_berlin_today();
begin
  with s as (select owner_id, coalesce(data ->> 'auto', 'true') <> 'false' as auto,
                    case when data ->> 'days' ~ '^\d{1,4}$' then greatest(1, (data ->> 'days')::int) else 30 end as days, case when data ->> 'keep' ~ '^\d{1,4}$' then (data ->> 'keep')::int else 0 end as keep
               from public.translator_records where kind = 'crm' and id = 'settings' and deleted_at is null)
  update public.translator_records r set data = '{}'::jsonb, deleted_at = now(), edited_at = now(), synced_at = now()
   where r.kind = 'client' and r.deleted_at is null and coalesce((select auto from s where s.owner_id = r.owner_id), true)
     and greatest(public.razom_day(r.data ->> 'last_order_at'), public.razom_day(r.data ->> 'created_at'), public.razom_day(r.data ->> 'updated_at'))
         < today - greatest(coalesce((select days from s where s.owner_id = r.owner_id), 30), case when r.data ->> 'manual' = 'true' then coalesce((select keep from s where s.owner_id = r.owner_id), 0) else 0 end);
  get diagnostics n = row_count;
  update public.translator_records set data = '{}'::jsonb, deleted_at = now(), edited_at = now(), synced_at = now()
   where kind = 'order' and deleted_at is null and public.razom_day(data ->> 'datum') < today - interval '3 years';
  get diagnostics m = row_count;
  delete from public.translator_clients c using public.translator_records r    -- frühere Ablage derselben Kartei
   where r.kind = 'client' and r.deleted_at is not null and r.id = c.id::text and r.owner_id::text = c.translator_id::text;
  return n + m;
end $$;
revoke all on function public.razom_own_purge() from public, anon, authenticated;

-- Bisher schrieben die Geräte ihre Kartei nur nach translator_clients, gelesen wurde sie nie. Einmal übernehmen; der Stand auf dem Gerät geht vor (Zeit 0).
insert into public.translator_records (owner_id, kind, id, data, edited_at)
  select u.id, 'client', j ->> 'id', jsonb_strip_nulls(jsonb_build_object('id', j ->> 'id', 'name', left(btrim(j ->> 'name'), 120), 'street', coalesce(j ->> 'street', ''), 'house_number', coalesce(j ->> 'house_number', ''),
         'postal_code', coalesce(j ->> 'postal_code', ''), 'city', coalesce(j ->> 'city', ''), 'created_at', coalesce(left(j ->> 'created_at', 10), public.razom_berlin_today()::text), 'updated_at', left(j ->> 'updated_at', 10),
         'last_order_at', coalesce(left(j ->> 'last_order_at', 10), ''), 'order_count', case when j ->> 'order_count' ~ '^\d{1,6}$' then (j ->> 'order_count')::integer else 0 end)), to_timestamp(0)
    from (select to_jsonb(c) as j from public.translator_clients c) x join auth.users u on u.id::text = j ->> 'translator_id'
   where btrim(coalesce(j ->> 'name', '')) <> '' and j ->> 'id' ~ '^[A-Za-z0-9_-]{1,60}$'
  on conflict (owner_id, kind, id) do nothing;

do $$ begin
  if to_regprocedure('public.razom_retention_run_t202()') is null then alter function public.razom_retention_run() rename to razom_retention_run_t202; end if;
  if to_regprocedure('public.razom_settings_export_t227()') is null then alter function public.razom_settings_export() rename to razom_settings_export_t227; end if;
end $$;
create or replace function public.razom_retention_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_retention_run_t202();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{deleted}', coalesce(r -> 'deleted', '{}'::jsonb) || jsonb_build_object('own_records', public.razom_own_purge()));
end $$;
create or replace function public.razom_settings_export() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_settings_export_t227();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,own_records}', public.razom_rows('translator_records', 'owner_id::text = $1 and deleted_at is null', auth.uid()::text));
end $$;
revoke all on function public.razom_retention_run_t202(), public.razom_settings_export_t227() from public, anon, authenticated;
revoke all on function public.razom_retention_run(), public.razom_settings_export() from public, anon;
grant execute on function public.razom_retention_run() to authenticated, service_role;
grant execute on function public.razom_settings_export() to authenticated;

create or replace function public.profiles_t228_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin delete from public.translator_records where owner_id = new.id; return null; end $$;
revoke all on function public.profiles_t228_erase() from public, anon, authenticated;
drop trigger if exists profiles_t228_erase on public.profiles;
create trigger profiles_t228_erase after update of erased_at on public.profiles for each row
  when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t228_erase();

-- ---------- 2. Vereinbarter Preis ----------
-- Läuft vor den übrigen Wächtern: Honorar und Provision werden danach aus dem festen Preis gerechnet
create or replace function public.orders_a228_price() returns trigger
  language plpgsql security definer set search_path = public as $$
declare hit boolean := false;
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if coalesce(old.translator_id::text, '') <> auth.uid()::text or coalesce(old.client_id::text, '') in ('', auth.uid()::text) then return new; end if;
  if new.agreed_price is distinct from old.agreed_price and not coalesce(old.is_volunteer, false) then new.agreed_price := old.agreed_price; hit := true; end if;
  if (old.price_confirmed_at is not null or old.billing_snapshot is not null)
     and jsonb_build_array(new.estimate_breakdown, new.estimate_min, new.estimate_max) is distinct from jsonb_build_array(old.estimate_breakdown, old.estimate_min, old.estimate_max) then
    new.estimate_breakdown := old.estimate_breakdown; new.estimate_min := old.estimate_min; new.estimate_max := old.estimate_max; hit := true;
  end if;
  if hit then perform public.razom_sec_log('tamper_blocked', 'warn', 'orders', old.id::text, jsonb_build_object('op', 'update', 'fields', '["agreed_price"]'::jsonb, 'role', 'translator')); end if;
  return new;
end $$;
revoke all on function public.orders_a228_price() from public, anon, authenticated;
drop trigger if exists orders_a228_price on public.orders;
create trigger orders_a228_price before update on public.orders for each row execute function public.orders_a228_price();

-- Angenommenes Angebot: Preis und Positionen bleiben, wie der Kunde sie angenommen hat
create or replace function public.offers_b228_fixed() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() or old.status is distinct from 'angenommen' then return new; end if;
  return jsonb_populate_record(new, (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(to_jsonb(old)) e where e.key in ('price', 'translator_data', 'note')));
end $$;
revoke all on function public.offers_b228_fixed() from public, anon, authenticated;
drop trigger if exists offers_b228_fixed on public.offers;
create trigger offers_b228_fixed before update on public.offers for each row execute function public.offers_b228_fixed();

drop policy if exists order_price_offers_mine on public.order_price_offers;
create policy order_price_offers_mine on public.order_price_offers for select to authenticated using (translator_id = auth.uid());

-- Neuen Preis vorschlagen (p_total = null: Vorschlag zurücknehmen). Bis zum „Ja“ des Kunden gilt der bisherige Preis.
-- Der Grund ist eine feste Auswahl, kein freier Text: longer | scope | travel | other
create or replace function public.razom_price_change(p_order text, p_total numeric, p_reason text default 'other') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; cur numeric; oid uuid; tot numeric := round(p_total, 2); tr uuid;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  tr := nullif(o ->> 'translator_id', '')::uuid;
  if o is null or tr is null or not (tr = auth.uid() or public.razom_is_admin()) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if coalesce(o ->> 'client_id', '') in ('', tr::text) then return jsonb_build_object('ok', false, 'reason', 'no_client'); end if;
  if o ->> 'status' <> 'angenommen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  cur := public.razom_num(o ->> 'agreed_price');
  if not coalesce(cur > 0, false) then return jsonb_build_object('ok', false, 'reason', 'price'); end if;      -- Preise aus der Preisliste legt RAZOM fest (razom_price_ask)
  if p_total is null then
    update public.order_price_offers set status = 'cancelled', answered_at = now() where order_id = p_order and status = 'sent';
    perform set_config('razom.trusted', '1', true); update public.orders set price_offer_id = null where id::text = p_order; perform set_config('razom.trusted', '', true);
    delete from public.order_notices where order_id = p_order and event = 'price_ask' and sent_at is null;
    return jsonb_build_object('ok', true, 'state', 'withdrawn');
  end if;
  if tot is null or tot < 1 or tot > 99999 or tot = round(cur, 2) or coalesce(p_reason, '') not in ('longer', 'scope', 'travel', 'other') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if public.razom_price_locked(p_order) or coalesce(public.razom_num(o ->> 'prepaid_eur'), 0) > 0 then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  if not public.razom_rate_hit('db:price:' || p_order, 5, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  update public.order_price_offers set status = 'cancelled', answered_at = now() where order_id = p_order and status = 'sent';
  insert into public.order_price_offers (order_id, translator_id, client_id, total, snapshot)
    values (p_order, tr, (o ->> 'client_id')::uuid, tot, jsonb_build_object('v', 3, 'src', 'change', 'from', round(cur, 2), 'total', tot, 'why', p_reason, 'currency', 'EUR')) returning id into oid;
  perform set_config('razom.trusted', '1', true); update public.orders set price_offer_id = oid where id::text = p_order; perform set_config('razom.trusted', '', true);
  delete from public.order_notices where order_id = p_order and event = 'price_ask' and sent_at is null;
  perform public.razom_notice(p_order, (o ->> 'client_id')::uuid, 'price_ask', jsonb_build_object('offer', oid, 'change', p_reason, 'from', round(cur, 2)));
  return jsonb_build_object('ok', true, 'state', 'sent', 'offer', oid);
end $$;
revoke all on function public.razom_price_change(text, numeric, text) from public, anon;
grant execute on function public.razom_price_change(text, numeric, text) to authenticated;

do $$ begin
  if to_regprocedure('public.razom_price_answer_t156(uuid, boolean, jsonb, uuid)') is null then alter function public.razom_price_answer(uuid, boolean, jsonb, uuid) rename to razom_price_answer_t156; end if;
end $$;
create or replace function public.razom_price_answer(p_offer uuid, p_yes boolean, p_consent jsonb default null, p_client uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare f public.order_price_offers; o jsonb; me uuid := coalesce(auth.uid(), p_client); own uuid; was numeric; st timestamptz; snap jsonb;
begin
  select * into f from public.order_price_offers where id = p_offer and client_id = me;
  if not found or f.snapshot ->> 'src' is distinct from 'change' then return public.razom_price_answer_t156(p_offer, p_yes, p_consent, p_client); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = f.order_id for update;
  select * into f from public.order_price_offers where id = p_offer for update;
  was := public.razom_num(f.snapshot ->> 'from');
  if o is null or f.status <> 'sent' or o ->> 'price_offer_id' is distinct from p_offer::text or o ->> 'status' <> 'angenommen' or o ->> 'client_id' is distinct from me::text
     or round(public.razom_num(o ->> 'agreed_price'), 2) is distinct from was then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  own := public.razom_tr_inbox(f.translator_id);
  if not coalesce(p_yes, false) then
    update public.order_price_offers set status = 'declined', answered_at = now() where id = f.id;
    perform set_config('razom.trusted', '1', true); update public.orders set price_offer_id = null where id::text = f.order_id; perform set_config('razom.trusted', '', true);
    perform public.razom_notice(f.order_id, own, 'price_no', jsonb_build_object('total', f.total, 'kept', was));
    return jsonb_build_object('ok', true, 'state', 'kept', 'total', was);
  end if;
  if auth.uid() is null or coalesce(p_consent ->> 'accepted', '') <> 'true' then return jsonb_build_object('ok', false, 'reason', 'consent'); end if;
  if coalesce(o ->> 'order_date', '') <> '' then st := public.razom_order_start(o); end if;
  if coalesce(p_consent ->> 'consumer', 'true') <> 'false' and coalesce(p_consent ->> 'early', '') <> 'true'
     and (st is null or (st at time zone 'Europe/Berlin')::date <= public.razom_berlin_today() + 14) then return jsonb_build_object('ok', false, 'reason', 'early'); end if;
  if public.razom_price_locked(f.order_id) then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  update public.order_price_offers set status = 'accepted', answered_at = now(), consent = jsonb_build_object('accepted', true, 'consumer', p_consent -> 'consumer', 'early', p_consent -> 'early',
    'terms', left(p_consent ->> 'terms', 40), 'button', left(p_consent ->> 'button', 120)) where id = f.id;
  snap := coalesce(case when jsonb_typeof(o -> 'billing_snapshot') = 'object' then o -> 'billing_snapshot' end, jsonb_build_object('v', 1, 'translator_id', f.translator_id, 'mode', 'fixed', 'currency', 'EUR'))
    || jsonb_build_object('total', f.total, 'change', jsonb_build_object('from', was, 'why', f.snapshot ->> 'why', 'at', now(), 'offer', f.id));
  perform set_config('razom.trusted', '1', true);
  update public.orders set price_offer_id = null, agreed_price = f.total, price_confirmed_at = now(), agb_accepted_at = now(), billing_snapshot = snap where id::text = f.order_id;
  perform set_config('razom.trusted', '', true);
  perform public.razom_ws_recalc(f.order_id, true);
  perform public.razom_notice(f.order_id, own, 'price_yes', jsonb_build_object('total', f.total));
  return jsonb_build_object('ok', true, 'state', 'changed', 'total', f.total);
end $$;
revoke all on function public.razom_price_answer_t156(uuid, boolean, jsonb, uuid) from public, anon, authenticated;
revoke all on function public.razom_price_answer(uuid, boolean, jsonb, uuid) from public, anon;
grant execute on function public.razom_price_answer(uuid, boolean, jsonb, uuid) to authenticated, service_role;

-- ---------- 3. Abrechnungstakt ----------
-- Eigener Takt aus dem Profil, sonst ein ausdrücklich gewählter Zeitschritt des Stundentarifs, sonst null
create or replace function public.razom_own_takt(p_uid uuid) returns integer
  language plpgsql stable security definer set search_path = public as $$
declare p jsonb; s jsonb; n integer;
begin
  select to_jsonb(x) into p from public.profiles x where x.id = p_uid;
  n := case when p ->> 'billing_takt' ~ '^\d{1,3}$' then (p ->> 'billing_takt')::integer end;
  if n is null then
    s := public.razom_rate_step(p -> 'custom_tariffs', 'l43_hour', public.razom_num(p ->> 'hourly_rate'));
    n := case s ->> 'unit' when 'minute' then 1 when 'interval_15' then 15 when 'interval_30' then 30 when 'interval_n' then (s ->> 'ul')::integer end;
  end if;
  return case when n between 1 and 240 then n end;
end $$;
revoke all on function public.razom_own_takt(uuid) from public, anon, authenticated;
create or replace function public.razom_std_takt() returns integer
  language sql stable security definer set search_path = public as $$ select greatest(15, coalesce(max(time_step_min), 15)) from public.platform_settings $$;
revoke all on function public.razom_std_takt() from public, anon, authenticated;

create or replace function public.razom_time_sync(x public.order_times, p_takt integer default null) returns void
  language plpgsql security definer set search_path = public as $$
declare st numeric;
begin
  -- Nach dem Ende gespeicherter Takt bleibt, wenn nur die Zeit berichtigt wird (p_takt leer)
  select coalesce(case when p_takt is null then nullif(to_jsonb(o) ->> 'timer_takt', '')::numeric end, public.razom_own_takt(x.translator_id),
                  greatest(case when p_takt between 1 and 240 then p_takt end, public.razom_std_takt())) into st from public.orders o where o.id::text = x.order_id;
  perform set_config('razom.trusted', '1', true);
  update public.orders set timer_started_at = x.actual_started_at, timer_stopped_at = x.actual_ended_at, actual_duration_minutes = x.duration_minutes,
         timer_takt = case when x.actual_ended_at is not null then st end, billed_minutes = case when x.actual_ended_at is not null then ceil(x.duration_minutes / st) * st end
   where id::text = x.order_id;
  perform set_config('razom.trusted', '', true);
end $$;
revoke all on function public.razom_time_sync(public.order_times, integer) from public, anon, authenticated;

-- laufende Anzeige beim Kunden: derselbe Takt wie am Ende
do $$
declare d text := pg_get_functiondef('public.razom_time_rate(text)'::regprocedure); a text := 'tk := greatest(coalesce((p ->> ''billing_takt'')::integer, 15), coalesce(st, 1));';
begin
  if position('razom_own_takt' in d) = 0 then
    if position(a in d) = 0 then raise exception 'Teil 228: razom_time_rate unerwartet'; end if;
    execute replace(d, a, 'tk := coalesce(public.razom_own_takt(tr), public.razom_std_takt());');
  end if;
end $$;

notify pgrst, 'reload schema';
