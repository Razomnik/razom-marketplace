-- =====================================================================================
-- RAZOM · Teil 198: „Kann nicht / Zurück an die Börse“ mit Grund, dringender Ersatz, Auswahl für den Kunden
--   Baut auf der Rückgabe aus Teil 149 auf (Anzahlung geht weiter automatisch und vollständig zurück) und führt keine zweite daneben ein.
--   1. order_reassignments: Verlauf der Rückgaben (wer, wann, Stunden bis zum Termin, Grund) und zugleich Stand der Ersatzsuche.
--      Grund und Notiz sieht nur der Admin (und der Dolmetscher in seiner Datenauskunft), nie der Kunde und nie eine Nachricht.
--   2. razom_order_giveback(Auftrag, Grund, Notiz): entzieht dem Dolmetscher sofort Adresse, Telefon, Chat und Dateien.
--      razom_order_return(Auftrag) bleibt für ältere App-Fassungen und ruft dasselbe auf.
--   3. Punkte (Teil 138): ab 24 Stunden vorher ohne Folge, 6–24 Stunden kleiner Abzug, unter 6 Stunden größerer Abzug und Prüfung durch den
--      Admin, der den Abzug streichen kann. Keine automatische Sperre (Art. 22 DSGVO).
--   4. Marktplatz an: zurück in die Börse mit Kennzeichen „Dringender Ersatz“, passende Dolmetscher bekommen eine Nachricht.
--      Solo, fehlende Einwilligung in die Weitergabe, unter 24 Stunden oder niemand erreichbar: Aufgabe und Nachricht für den Admin.
--   5. razom_replace_choose: Der Kunde wartet, nimmt das Telefon, verschiebt oder storniert kostenlos.
--   Unabhängig vom Schalter rescue_notify (Teil 184): der betrifft nur unbeantwortete persönliche Anfragen.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
create table if not exists public.order_reassignments (
  id            uuid primary key default gen_random_uuid(),
  order_id      text not null,
  translator_id uuid references auth.users (id) on delete set null,
  client_id     uuid references auth.users (id) on delete set null,
  returned_at   timestamptz not null default now(),
  term_at       timestamptz,
  hours_before  numeric,
  reason        text not null check (reason in ('illness', 'schedule_conflict', 'transport', 'emergency', 'other')),
  comment       text not null default '',
  needs_check   boolean not null default false,
  checked_at    timestamptz,
  excused       boolean not null default false,
  task_at       timestamptz,
  called        integer not null default 0,
  choice        text check (choice in ('wait', 'phone', 'reschedule', 'cancel')),
  choice_at     timestamptz,
  changes       integer not null default 0,
  refund_state  text not null default 'none' check (refund_state in ('none', 'due', 'started')),
  refund_eur    numeric(12, 2),
  refund_intent text,
  outcome       text check (outcome in ('replaced', 'cancelled', 'expired', 'admin')),
  replaced_by   uuid references auth.users (id) on delete set null,
  closed_at     timestamptz
);
comment on column public.order_reassignments.reason is 'Teil 198: Grund des Dolmetschers, nur für den Admin';
create unique index if not exists order_reassignments_t198_open on public.order_reassignments (order_id) where closed_at is null;
create index if not exists order_reassignments_t198_time on public.order_reassignments (returned_at desc);
alter table public.order_reassignments enable row level security;
drop policy if exists order_reassignments_t198_admin on public.order_reassignments;
create policy order_reassignments_t198_admin on public.order_reassignments for select to authenticated using (public.razom_is_admin());
revoke all on public.order_reassignments from public, anon, authenticated;
grant select on public.order_reassignments to authenticated;
grant all on public.order_reassignments to service_role;

-- ---------- Nachrichten ----------
do $$
declare d text;
begin
  select pg_get_constraintdef(oid) into d from pg_constraint where conname = 'order_notices_event_check' and conrelid = 'public.order_notices'::regclass;
  if d is null or position('ARRAY[' in d) = 0 then raise exception 'Teil 198: order_notices_event_check unerwartet'; end if;
  if position('replace_call' in d) = 0 then
    alter table public.order_notices drop constraint order_notices_event_check;
    execute 'alter table public.order_notices add constraint order_notices_event_check ' || regexp_replace(d, 'ARRAY\[', 'ARRAY[''replace_call''::text, ''replace_admin''::text, ''replaced''::text, ');
  end if;
end $$;

-- ---------- Hilfen ----------
create or replace function public.razom_replace_start(o jsonb) returns timestamptz language sql stable set search_path = public as $$
  select case when coalesce(o ->> 'order_date', '') <> '' then public.razom_order_start(o) end $$;

-- Ersatz sucht nur RAZOM: Betriebsart „Solo“ oder der Kunde hat der Weitergabe nicht zugestimmt. Wird jedes Mal neu geprüft.
create or replace function public.razom_replace_held(p_order text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.order_reassignments r join public.orders o on o.id::text = r.order_id
    where r.order_id = p_order and r.closed_at is null and o.status = 'offen' and o.translator_id is null
      and not (coalesce((select bool_or(s.marketplace_enabled) from public.platform_settings s), false) and coalesce(public.razom_market_listed(to_jsonb(o)), false))) $$;
revoke all on function public.razom_replace_start(jsonb), public.razom_replace_held(text) from public, anon, authenticated;
grant execute on function public.razom_replace_held(text) to service_role;

do $$
declare d text; a text;
begin
  -- Sichtbarkeit: Börse, Übernehmen und Angebote fragen razom_wave_ok
  d := pg_get_functiondef('public.razom_wave_ok(text,uuid)'::regprocedure);
  if position('razom_replace_held' in d) = 0 then
    a := 'if o ->> ''p'' = p_translator::text then return true; end if;';
    if position(a in d) = 0 then raise exception 'Teil 198: razom_wave_ok unerwartet'; end if;
    execute replace(d, a, 'if public.razom_replace_held(p_order) then return false; end if;   -- Teil 198' || E'\n  ' || a);
  end if;
  -- Kennzeichen „Dringender Ersatz“
  d := pg_get_functiondef('public.razom_market_orders()'::regprocedure);
  if position('order_reassignments' in d) = 0 then
    a := 'jsonb_build_object(''market_view'', true)';
    if position(a in d) = 0 then raise exception 'Teil 198: razom_market_orders unerwartet'; end if;
    execute replace(d, a, 'jsonb_build_object(''market_view'', true, ''replacement'', exists (select 1 from public.order_reassignments q where q.order_id = r.j ->> ''id'' and q.closed_at is null))');
  end if;
  -- Ein zurückgezogenes Angebot öffnet den Chat nicht mehr
  d := pg_get_functiondef('public.razom_has_offer(text)'::regprocedure);
  if position('zurueckgezogen' in d) = 0 then
    a := 'and f.translator_id::text = $2';
    if position(a in d) = 0 then raise exception 'Teil 198: razom_has_offer unerwartet'; end if;
    execute replace(d, a, a || ' and f.status is distinct from ''''zurueckgezogen''''');
  end if;
  -- Zuverlässigkeit: unter 6 Stunden zählt 3, 6–24 Stunden zählt 1 (vorher einheitlich 2)
  d := pg_get_functiondef('public.razom_priority_calc(uuid)'::regprocedure);
  if position('late_w' in d) = 0 then
    if position('late integer := 0;' in d) = 0 or position('2 * late +' in d) = 0 or position('select count(*) into late from' in d) = 0 then raise exception 'Teil 198: razom_priority_calc unerwartet'; end if;
    d := replace(d, 'late integer := 0;', 'late integer := 0; late_w integer := 0;');
    d := replace(d, 'select count(*) into late from', 'select count(*), coalesce(sum(case when hours_before < 6 then 3 else 1 end), 0) into late, late_w from');
    execute replace(d, '2 * late +', 'late_w +');
  end if;
end $$;

-- ---------- Passende Dolmetscher rufen: Sprache und Ort (am Telefon nur Sprache), nur wer die Börse öffnen kann ----------
-- Je Stand des Termins (Datum, Uhrzeit, Form) höchstens eine Nachricht pro Person. Inhalt baut der Bot nur aus Ort, Zeit und Sprache.
create or replace function public.razom_replace_call(p_order text) returns integer language plpgsql security definer set search_path = public as $$
declare o public.orders; j jsonb; k text; n integer := 0;
begin
  select * into o from public.orders where id::text = p_order;
  if o.id is null or o.status is distinct from 'offen' or o.translator_id is not null or not public.razom_market_on() or public.razom_replace_held(p_order) then return 0; end if;
  j := to_jsonb(o) - array['source_doc_base64', 'translated_doc_base64', 'ai_transcript'];
  if not coalesce(public.razom_market_listed(j), false) then return 0; end if;
  k := concat_ws('|', o.order_date::text, left(o.event_time::text, 5), o.service_type);
  insert into public.order_notices (order_id, user_id, event, data)
  select p_order, p.id, 'replace_call', jsonb_build_object('key', k) from public.profiles p left join public.translator_priority t on t.translator_id = p.id
   where p.role = 'translator' and p.erased_at is null and not public.razom_own_tr(p.id) and public.razom_wave_fit(j, to_jsonb(p) - 'avatar_base64') and public.razom_wave_ok(p_order, p.id)
     and not exists (select 1 from public.order_notices x where x.order_id = p_order and x.user_id = p.id and x.event = 'replace_call' and x.data ->> 'key' = k)
   order by t.priority_score desc nulls last limit 50;
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.razom_replace_call(text) from public, anon, authenticated;

-- Aufgabe für den Admin (einmal je Rückgabe); p_tell = false, wenn der Admin selbst zurückgegeben hat
create or replace function public.razom_replace_task(p_id uuid, p_tell boolean default true) returns void language plpgsql security definer set search_path = public as $$
declare r public.order_reassignments;
begin
  update public.order_reassignments set task_at = now() where id = p_id and task_at is null and closed_at is null returning * into r;
  if r.id is not null and p_tell then perform public.razom_notice(r.order_id, public.razom_owner_uid(), 'replace_admin', jsonb_build_object('kind', 'task')); end if;
end $$;
revoke all on function public.razom_replace_task(uuid, boolean) from public, anon, authenticated;

-- ---------- Rückgabe ----------
create or replace function public.razom_order_giveback(p_order text, p_reason text, p_comment text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o jsonb; tid text; own boolean; st timestamptz; hrs numeric; pre boolean; full_pay boolean; rid uuid; n integer; held boolean;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p_reason, '') not in ('illness', 'schedule_conflict', 'transport', 'emergency', 'other') then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order for update;
  tid := coalesce(o ->> 'translator_id', '');
  if o is null or tid = '' or not (tid = auth.uid()::text or (public.razom_is_admin() and public.razom_own_tr(tid::uuid))) then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if o ->> 'status' <> 'angenommen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if coalesce(o ->> 'team_parent_id', '') <> '' or coalesce((o ->> 'required_translators_count')::int, 1) > 1 then return jsonb_build_object('ok', false, 'reason', 'team'); end if;
  st := public.razom_replace_start(o); hrs := round((extract(epoch from st - now()) / 3600)::numeric, 1); own := public.razom_own_tr(tid::uuid);
  if st <= now() or coalesce(o ->> 'checkin_status', '') <> '' or coalesce(o ->> 'timer_started_at', '') <> '' or coalesce(o ->> 'service_done_at', '') <> '' then
    return jsonb_build_object('ok', false, 'reason', 'started');
  end if;
  pre := exists (select 1 from public.order_prepayments where order_id = p_order and status = 'paid');
  full_pay := coalesce(o ->> 'payment_status', '') = 'escrow_held' and not exists (select 1 from public.order_prepayments q where q.order_id = p_order and q.status = 'paid' and q.stripe_payment_intent_id = o ->> 'stripe_payment_intent_id');
  -- ausgezahlt, auf Rechnung, Beleg ausgestellt oder bar kassiert: erst klärt RAZOM das Geld
  if coalesce(o ->> 'payment_status', '') in ('paid_out', 'invoice_open', 'invoice_paid') or (full_pay and coalesce(o ->> 'stripe_payment_intent_id', '') = '') then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;
  if exists (select 1 from public.order_accounts a where a.order_id = p_order and a.document_id is not null) then return jsonb_build_object('ok', false, 'reason', 'document'); end if;
  if exists (select 1 from public.order_payments y where y.order_id = p_order and y.deleted_at is null and y.method <> 'Guthaben'
              and not exists (select 1 from public.order_prepayments q where q.payment_id = y.id)) then return jsonb_build_object('ok', false, 'reason', 'paid'); end if;

  perform set_config('razom.trusted', '1', true);
  update public.orders set status = 'offen', translator_id = null, translator_name = '', preferred_translator_id = null, direct_request = false, passed_on_at = now(),
         accepted_at = null, completion_code = null, group_forwarded_at = null,
         agreed_price = case when billing_snapshot is not null or full_pay then null else agreed_price end,      -- Preis aus dem Angebot dieses Dolmetschers
         declined_by = (case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) || to_jsonb(tid)
   where id::text = p_order;
  if full_pay then   -- online voll bezahlt: Zahlung vom Auftrag lösen, Erstattung vormerken (der Admin löst sie aus)
    update public.orders set payment_status = null, payout_status = null, stripe_session_id = null, stripe_payment_intent_id = null where id::text = p_order;
  end if;
  update public.offers set status = 'zurueckgezogen' where order_id::text = p_order and translator_id::text = tid;
  -- Verteilerlisten älterer Fassungen: sonst bliebe der Auftrag für ihn lesbar
  if o ? 'dispatched_to_ids' then execute 'update public.orders x set dispatched_to_ids = (jsonb_populate_record(x, jsonb_build_object(''dispatched_to_ids'', null))).dispatched_to_ids where x.id::text = $1 and position($2 in coalesce(x.dispatched_to_ids::text, '''')) > 0' using p_order, tid; end if;
  if o ? 'assigned_translators' then execute 'update public.orders x set assigned_translators = (jsonb_populate_record(x, jsonb_build_object(''assigned_translators'', null))).assigned_translators where x.id::text = $1 and position($2 in coalesce(x.assigned_translators::text, '''')) > 0' using p_order, tid; end if;
  perform set_config('razom.trusted', '', true);
  -- begonnene Abrechnung ohne Beleg: Name und Anschrift des Kunden entfernen
  update public.order_accounts set buyer = '{}' where order_id = p_order and document_id is null and owner_id::text = tid;

  insert into public.order_reassignments (order_id, translator_id, client_id, term_at, hours_before, reason, comment, needs_check, refund_state, refund_eur, refund_intent)
  values (p_order, tid::uuid, nullif(o ->> 'client_id', '')::uuid, st, hrs, p_reason, left(btrim(coalesce(p_comment, '')), 300), coalesce(hrs < 6, false) and not own,
          case when full_pay then 'due' else 'none' end, case when full_pay then public.razom_num(o ->> 'agreed_price') end, case when full_pay then o ->> 'stripe_payment_intent_id' end) returning id into rid;
  perform public.razom_notice(p_order, nullif(o ->> 'client_id', '')::uuid, 'returned', jsonb_build_object('refund', pre or full_pay, 'options', true));   -- zuerst der Kunde
  held := public.razom_replace_held(p_order);
  n := public.razom_replace_call(p_order);
  update public.order_reassignments set called = n where id = rid;
  if held or n = 0 or hrs < 24 or full_pay or coalesce(o ->> 'client_id', '') = '' then perform public.razom_replace_task(rid, not public.razom_is_admin()); end if;
  return jsonb_build_object('ok', true, 'refund', pre or full_pay, 'client', coalesce(o ->> 'client_id', '') <> '', 'held', held, 'hours', hrs);   -- client = false: ohne Konto, RAZOM meldet sich
end $$;
revoke all on function public.razom_order_giveback(text, text, text) from public, anon;
grant execute on function public.razom_order_giveback(text, text, text) to authenticated;

create or replace function public.razom_order_return(p_order text) returns jsonb language sql security definer set search_path = public as $$ select public.razom_order_giveback(p_order, 'other', '') $$;
revoke all on function public.razom_order_return(text) from public, anon;
grant execute on function public.razom_order_return(text) to authenticated;

-- Ein bestätigter Kundentermin geht nur über die Funktion zurück, sonst fehlten Verlauf und Nachricht
create or replace function public.orders_b198_guard() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if old.status = 'angenommen' and old.translator_id::text = auth.uid()::text and old.client_id is not null and old.client_id::text <> auth.uid()::text
     and (new.status = 'offen' or new.translator_id is distinct from old.translator_id) then raise exception 'RAZOM_RETURN: use razom_order_giveback'; end if;
  return new;
end $$;
revoke all on function public.orders_b198_guard() from public, anon, authenticated;
drop trigger if exists orders_b198_guard on public.orders;
create trigger orders_b198_guard before update of status, translator_id on public.orders for each row execute function public.orders_b198_guard();

-- ---------- Wie es ausgeht ----------
create or replace function public.orders_zz198_replace() returns trigger language plpgsql security definer set search_path = public as $$
declare r public.order_reassignments; res text;
begin
  if new.status in ('offen', 'awaiting_prepayment') and new.translator_id is null then return null; end if;
  select * into r from public.order_reassignments where order_id = new.id::text and closed_at is null for update;
  if r.id is null then return null; end if;
  res := case when new.status = 'storniert' then case when new.cancel_reason = 'Termin verstrichen, nicht übernommen' then 'expired' else 'cancelled' end when new.translator_id is not null then 'replaced' else 'admin' end;
  update public.order_reassignments set closed_at = now(), outcome = res, replaced_by = case when res = 'replaced' then new.translator_id::text::uuid end where id = r.id;
  -- Bestätigung kommt schon mit der Anzahlung (Teil 149) oder dem bestätigten Preis (Teil 156)
  if res = 'replaced' and new.client_id is not null and old.status = 'offen' and new.price_confirmed_at is null then perform public.razom_notice(r.order_id, new.client_id::text::uuid, 'replaced', '{}'); end if;
  return null;
end $$;
revoke all on function public.orders_zz198_replace() from public, anon, authenticated;
drop trigger if exists orders_zz198_replace on public.orders;
create trigger orders_zz198_replace after update of status, translator_id on public.orders for each row execute function public.orders_zz198_replace();

-- Noch 24 Stunden und niemand gefunden: Aufgabe für den Admin. Verstrichene Termine schließen.
create or replace function public.razom_replace_sweep() returns integer language plpgsql security definer set search_path = public as $$
declare r record; n integer := 0;
begin
  update public.order_reassignments x set closed_at = now(), outcome = case when o.id is null then 'cancelled' else 'expired' end from public.order_reassignments y left join public.orders o on o.id::text = y.order_id
   where x.id = y.id and x.closed_at is null and (o.id is null or x.term_at < now());
  for r in select id from public.order_reassignments where closed_at is null and task_at is null and term_at < now() + interval '24 hours' loop perform public.razom_replace_task(r.id); n := n + 1; end loop;
  return n;
end $$;
revoke all on function public.razom_replace_sweep() from public, anon, authenticated;
grant execute on function public.razom_replace_sweep() to service_role;

-- ---------- Kunde ----------
create or replace function public.razom_my_replacements() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('order_id', r.order_id, 'choice', r.choice, 'held', public.razom_replace_held(r.order_id), 'refund', r.refund_state <> 'none')), '[]'::jsonb)
    from public.order_reassignments r join public.orders o on o.id::text = r.order_id
   where auth.uid() is not null and o.client_id::text = auth.uid()::text and o.status = 'offen' and o.translator_id is null and r.closed_at is null $$;

create or replace function public.razom_replace_choose(p_order text, p_choice text, p_date text default '', p_time text default '') returns jsonb language plpgsql security definer set search_path = public as $$
declare o public.orders; r public.order_reassignments; d date; st timestamptz; bd jsonb; n integer; was text := coalesce(current_setting('razom.trusted', true), '');
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if coalesce(p_choice, '') not in ('wait', 'phone', 'reschedule', 'cancel') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  select * into o from public.orders where id::text = p_order and client_id::text = auth.uid()::text for update;
  select * into r from public.order_reassignments where order_id = p_order and closed_at is null for update;
  if o.id is null or r.id is null or o.status <> 'offen' or o.translator_id is not null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;

  if p_choice = 'cancel' then
    -- ein inzwischen abgelaufener Gutschein kommt mit neuer Frist zurück: Der Ausfall liegt nicht beim Kunden
    update public.client_coupons c set expires_at = public.razom_berlin_today() + 30 where c.expires_at < public.razom_berlin_today()
       and (c.id::text = o.coupon_id::text or c.id::text in (select e ->> 'c' from jsonb_array_elements(case when jsonb_typeof(o.credit_parts) = 'array' then o.credit_parts else '[]'::jsonb end) e));
    update public.order_reassignments set choice = 'cancel', choice_at = now() where id = r.id;
    perform set_config('razom.trusted', '1', true);
    update public.orders set status = 'storniert', cancelled_at = now(), cancel_reason = 'Dolmetscher ausgefallen, kostenlos storniert' where id::text = p_order;
    perform set_config('razom.trusted', was, true);
    if r.task_at is not null then perform public.razom_notice(p_order, public.razom_owner_uid(), 'replace_admin', jsonb_build_object('kind', 'cancel')); end if;
    return jsonb_build_object('ok', true, 'choice', 'cancel', 'refund', r.refund_state <> 'none' or exists (select 1 from public.order_prepayments q where q.order_id = p_order and q.status in ('refund_due', 'refunded')));
  end if;
  if p_choice <> 'wait' and r.changes >= 5 then return jsonb_build_object('ok', false, 'reason', 'state'); end if;

  if p_choice = 'phone' then
    if o.service_type is distinct from 'oral_onsite' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
    perform public.razom_credit_release(p_order);      -- der Preis wird neu genannt, Gutschein und Guthaben sind wieder frei
    bd := coalesce(to_jsonb(o) -> 'estimate_breakdown', '{}'); if jsonb_typeof(bd) <> 'object' then bd := '{}'; end if;
    perform set_config('razom.trusted', '1', true);
    update public.orders set service_type = 'oral_phone', event_address = 'Remote / Telefon', estimate_min = null, estimate_max = null, agreed_price = null,
      estimate_breakdown = jsonb_build_object('src', bd ->> 'src', 'pending', true) || case when bd ? 'files' then jsonb_build_object('files', bd -> 'files') else '{}' end where id::text = p_order;
    perform public.razom_ws_recalc(p_order, true);
    perform set_config('razom.trusted', was, true);
  elsif p_choice = 'reschedule' then
    if coalesce(p_date, '') !~ '^\d{4}-\d{2}-\d{2}$' or coalesce(p_time, '') !~ '^([01]\d|2[0-3]):[0-5]\d$' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    begin d := p_date::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'invalid'); end;
    st := (p_date || ' ' || p_time)::timestamp at time zone 'Europe/Berlin';
    if st <= now() or d > public.razom_berlin_today() + 730 then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
    o := jsonb_populate_record(o, jsonb_build_object('order_date', d, 'event_time', p_time));
    perform set_config('razom.trusted', '1', true);   -- zur neuen Zeit darf auch der bisherige Dolmetscher wieder zusagen
    update public.orders set order_date = o.order_date, event_time = o.event_time,
      declined_by = coalesce((select jsonb_agg(e) from jsonb_array_elements(case when jsonb_typeof(declined_by) = 'array' then declined_by else '[]'::jsonb end) e where e #>> '{}' is distinct from r.translator_id::text), '[]') where id::text = p_order;
    perform set_config('razom.trusted', was, true);
  end if;
  update public.order_reassignments set choice = p_choice, choice_at = now(), changes = changes + (p_choice <> 'wait')::int, term_at = coalesce(st, term_at) where id = r.id;
  n := 0;
  if p_choice <> 'wait' then
    n := public.razom_replace_call(p_order); update public.order_reassignments set called = called + n where id = r.id;
    if r.task_at is not null then perform public.razom_notice(p_order, public.razom_owner_uid(), 'replace_admin', jsonb_build_object('kind', p_choice)); elsif n = 0 then perform public.razom_replace_task(r.id); end if;
  end if;
  return jsonb_build_object('ok', true, 'choice', p_choice);
end $$;

-- ---------- Admin: Rückgaben und Absagen bestätigter Termine der letzten 90 Tage ----------
create or replace function public.razom_replace_list() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  perform public.razom_replace_sweep();
  return jsonb_build_object('ok', true, 'items', coalesce((select jsonb_agg(z.j order by z.open desc, z.k) from (
    select r.closed_at is null as open, case when r.closed_at is null then coalesce(extract(epoch from r.term_at), 0) else -extract(epoch from r.returned_at) end k,
      jsonb_build_object('id', r.id, 'order_id', r.order_id, 'state', case when r.closed_at is not null then r.outcome when public.razom_replace_held(r.order_id) then 'team' else 'search' end,
        'task', r.closed_at is null and r.task_at is not null, 'reason', r.reason, 'comment', r.comment, 'hours', r.hours_before, 'returned_at', r.returned_at, 'choice', r.choice, 'called', r.called,
        'check', r.needs_check and r.checked_at is null, 'excused', r.excused, 'refund_state', r.refund_state, 'refund_eur', r.refund_eur, 'who', coalesce(p.full_name, ''), 'new', coalesce(n.full_name, ''),
        'date', o.order_date, 'time', left(o.event_time::text, 5), 'language', o.language, 'client', coalesce(o.client_name, ''), 'account', o.client_id is not null) j
      from public.order_reassignments r left join public.orders o on o.id::text = r.order_id left join public.profiles p on p.id = r.translator_id left join public.profiles n on n.id = r.replaced_by
     where r.returned_at > now() - interval '90 days' or r.refund_state = 'due' or (r.needs_check and r.checked_at is null)
    union all
    select false, -extract(epoch from o.cancelled_at), jsonb_build_object('order_id', o.id, 'state', 'cancelled', 'task', false, 'reason', 'client', 'comment', coalesce(o.cancel_reason, ''), 'check', false, 'refund_state', 'none', 'returned_at', o.cancelled_at,
        'hours', round((extract(epoch from public.razom_replace_start(to_jsonb(o)) - o.cancelled_at) / 3600)::numeric, 1), 'who', coalesce(o.translator_name, ''), 'date', o.order_date, 'time', left(o.event_time::text, 5), 'language', o.language, 'client', coalesce(o.client_name, ''), 'account', o.client_id is not null)
      from public.orders o where o.status = 'storniert' and o.translator_id is not null and o.cancelled_at > now() - interval '90 days'
    limit 300) z), '[]'::jsonb));
end $$;

-- checked = geprüft, Punkte bleiben | excuse = geprüft, kein Abzug | refund = volle Erstattung über Stripe auslösen | done = Aufgabe erledigt
create or replace function public.razom_replace_admin(p_id uuid, p_act text) returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.order_reassignments; q uuid;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into r from public.order_reassignments where id = p_id for update;
  if r.id is null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if p_act in ('checked', 'excuse') then
    if p_act = 'excuse' then
      update public.translator_drops set hours_before = null where order_id = r.order_id and translator_id = r.translator_id and created_at between r.returned_at - interval '1 minute' and r.returned_at + interval '1 minute';
      if r.translator_id is not null then perform public.razom_priority_refresh(r.translator_id); end if;
    end if;
    update public.order_reassignments set checked_at = now(), excused = (p_act = 'excuse') where id = p_id;
  elsif p_act = 'refund' then
    if r.refund_state <> 'due' or coalesce(r.refund_intent, '') = '' or r.translator_id is null then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
    insert into public.order_prepayments (order_id, translator_id, client_id, amount, total, status, expires_at, closed_at, paid_at, stripe_payment_intent_id)
    values (r.order_id, r.translator_id, r.client_id, greatest(1, coalesce(r.refund_eur, 1)), greatest(1, coalesce(r.refund_eur, 1)), 'refund_due', r.returned_at, now(), r.returned_at, r.refund_intent) returning id into q;
    update public.order_reassignments set refund_state = 'started' where id = p_id;
  elsif p_act = 'done' then
    update public.order_reassignments set closed_at = now(), outcome = 'admin' where id = p_id and closed_at is null and not public.razom_replace_held(order_id);
    if not found then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  else return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_my_replacements(), public.razom_replace_choose(text, text, text, text), public.razom_replace_list(), public.razom_replace_admin(uuid, text) from public, anon;
grant execute on function public.razom_my_replacements(), public.razom_replace_choose(text, text, text, text), public.razom_replace_list(), public.razom_replace_admin(uuid, text) to authenticated;

-- ---------- Auskunft, Löschung, Aufbewahrung ----------
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t197()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t197; end if;
end $$;
create or replace function public.razom_my_data_export() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t197(); s text := auth.uid()::text;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  r := jsonb_set(r, '{data,order_returns}', public.razom_rows('order_reassignments', 'translator_id::text = $1', s, array['client_id', 'choice', 'choice_at', 'replaced_by', 'refund_intent', 'refund_eur', 'refund_state', 'called']));
  return jsonb_set(r, '{data,order_replacements}', public.razom_rows('order_reassignments', 'client_id::text = $1', s, array['translator_id', 'replaced_by', 'reason', 'comment', 'needs_check', 'checked_at', 'excused', 'called']));
end $$;
revoke all on function public.razom_my_data_export(), public.razom_my_data_export_t197() from public, anon, authenticated;
grant execute on function public.razom_my_data_export() to authenticated;

create or replace function public.profiles_t198_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.order_reassignments set comment = '', reason = 'other', translator_id = case when refund_state = 'due' then translator_id end where translator_id = new.id;
  update public.order_reassignments set client_id = null where client_id = new.id and refund_state <> 'due';
  return null;
end $$;
revoke all on function public.profiles_t198_erase() from public, anon, authenticated;
drop trigger if exists profiles_t198_erase on public.profiles;
create trigger profiles_t198_erase after update of erased_at on public.profiles for each row when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t198_erase();

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-replace-sweep', '*/5 * * * *', $job$ select public.razom_replace_sweep(); $job$);
    perform cron.schedule('razom-replace-cleanup', '57 3 * * *', $job$ delete from public.order_reassignments where returned_at < now() - interval '12 months' and closed_at is not null and refund_state <> 'due'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 198: Zeitplan nicht angelegt (%).', sqlerrm; end $$;

notify pgrst, 'reload schema';
