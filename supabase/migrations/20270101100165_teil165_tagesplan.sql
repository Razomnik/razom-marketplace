-- RAZOM · Teil 165: „Plan für heute“ im Admin-Bereich
--   razom_day_plan()  liefert Tatsachen und Zahlen für die Übersicht: offene Punkte (jetzt) und Ereignisse der letzten 24 Stunden.
-- Feste Regeln, keine KI, nichts wird gespeichert oder verschickt. Texte und Entwürfe baut die App (l165Plan).
-- Rechnungen: nur eigene Belege des angemeldeten Admins (wie „Zahlungen“, Teil 150); Rechnungen anderer Dolmetscher gehen RAZOM nichts an.
-- Idempotent: darf mehrfach laufen.

create or replace function public.razom_day_plan() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  since timestamptz := now() - interval '24 hours'; today date := public.razom_berlin_today(); loc timestamp := now() at time zone 'Europe/Berlin';
  items jsonb := '[]'; part jsonb; n_new integer; n_ver integer; n_inv integer; n_ref integer; n_auth integer; n_err integer;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;

  -- 1. Aufträge ohne Dolmetscher: Termin in höchstens 72 Stunden, als dringend markiert oder seit über 24 Stunden offen.
  --    Nicht dabei: abgelaufene (Teil 112), Ehrenamt, Teamplätze, schon an Kollegen übergebene (Teil 103).
  with o as (
    select x.id::text id, x.client_id::text client_id, x.created_at, to_jsonb(x) j, public.razom_date(to_jsonb(x) ->> 'order_date') d,
           case when to_jsonb(x) ->> 'event_time' ~ '^([01]\d|2[0-3]):[0-5]\d' then left(to_jsonb(x) ->> 'event_time', 5) end tm
      from public.orders x where x.status = 'offen' and x.translator_id is null
  ), k as (
    select o.*, d + coalesce(tm, '23:59')::time as due, coalesce(j ->> 'service_type', '') like 'written%' as written,
           coalesce(j ->> 'service_type', '') like 'written%' or coalesce(j ->> 'description', '') ~* '(so bald wie möglich|как можно скорее|якнайшвидше)' as grace from o   -- wie razom_orders_expire
     where j ->> 'team_parent_id' is null and not coalesce((j ->> 'is_volunteer')::boolean, false)
       and not exists (select 1 from public.order_handovers h where h.order_id = o.id and h.status = 'freigegeben')
  ), z as (
    select k.*, case when due <= loc + interval '24 hours' then 3
                     when due <= loc + interval '72 hours' or coalesce((j ->> 'is_urgent')::boolean, false) then 2
                     when created_at < since then 1 end lvl
      from k where due is null or due >= loc or (grace and d >= today - 7)
  )
  select coalesce(jsonb_agg(jsonb_build_object('category', 'unmatched_order', 'code', case when written then 'written' else 'open' end, 'level', lvl, 'entity_id', id, 'order_id', id,
           'name', coalesce(j ->> 'client_name', ''), 'date', d, 'time', tm, 'language', coalesce(j ->> 'language', ''), 'client_id', client_id,
           'phone', coalesce(nullif(j ->> 'contact_phone', ''), (select coalesce(nullif(c.phone_norm, ''), c.phone) from public.clients c where c.profile_id::text = z.client_id limit 1), ''),
           'email', coalesce(j ->> 'client_email', ''), 'days', floor(extract(epoch from now() - created_at) / 86400)::integer, 'sort', coalesce(due, '2999-01-01'::timestamp))), '[]') into part
    from z where lvl is not null;
  items := items || part;

  -- 2. Überfällige eigene Rechnungen mit offenem Rest
  with r as (
    select d.id, d.number, d.order_id, d.snapshot_json, a.remaining_sum rest, k.due_date
      from public.tasks k join public.documents d on d.id = k.document_id and d.type = 'RE' join public.order_accounts a on a.order_id = k.order_id and a.document_id = d.id
     where k.owner_id = auth.uid() and a.remaining_sum > 0
  )
  select count(*), coalesce(jsonb_agg(jsonb_build_object('category', 'unpaid_invoice', 'code', 'overdue', 'level', case when today - r.due_date >= 14 then 3 else 2 end, 'entity_id', r.id, 'order_id', r.order_id,
           'number', r.number, 'amount', r.rest, 'days', today - r.due_date, 'name', coalesce(r.snapshot_json -> 'buyer' ->> 'name', ''),
           'client_id', o.client_id, 'phone', coalesce(o.contact_phone, ''), 'email', coalesce(r.snapshot_json -> 'buyer' ->> 'email', ''), 'sort', r.due_date::timestamp)) filter (where r.due_date < today), '[]')
    into n_inv, part from r left join public.orders o on o.id::text = r.order_id;
  items := items || part;

  -- 3. Beschwerden: offene Streitfälle, schlechte Bewertungen der letzten 24 Stunden, Widerrufe innerhalb der Erstattungsfrist (§ 357 BGB)
  select coalesce(jsonb_agg(jsonb_build_object('category', 'dispute', 'code', 'dispute', 'level', 3, 'entity_id', o.id, 'order_id', o.id, 'name', coalesce(o.client_name, ''), 'client_id', o.client_id,
           'phone', coalesce(o.contact_phone, ''), 'email', '', 'note', left(coalesce(o.dispute_note, ''), 160), 'days', greatest(today - (o.dispute_at at time zone 'Europe/Berlin')::date, 0), 'sort', o.dispute_at at time zone 'Europe/Berlin')), '[]')
    into part from public.orders o where o.dispute_status = 'open' and to_jsonb(o) ->> 'team_parent_id' is null;
  items := items || part;
  with f as (   -- je Auftrag eine Zeile, auch wenn Telegram-Umfrage und Bewertung vorliegen
    select distinct on (order_id) * from (
      select r.order_id, r.client_id, r.rating, r.comment, r.created_at at from public.reviews r where r.rating <= 2 and r.created_at >= since and r.hidden_at is null
      union all select q.order_id, q.client_id, q.rating, q.comment, q.rated_at from public.order_feedback q where q.rating <= 2 and q.rated_at >= since) u order by order_id, at desc
  )
  select coalesce(jsonb_agg(jsonb_build_object('category', 'dispute', 'code', 'rating', 'level', 2, 'entity_id', f.order_id, 'order_id', f.order_id, 'name', coalesce(o.client_name, ''), 'client_id', f.client_id,
           'phone', coalesce(o.contact_phone, ''), 'email', '', 'note', left(f.comment, 160), 'rating', f.rating, 'sort', f.at at time zone 'Europe/Berlin')), '[]')
    into part from f left join public.orders o on o.id::text = f.order_id where o.dispute_status is distinct from 'open';
  items := items || part;
  select coalesce(jsonb_agg(jsonb_build_object('category', 'dispute', 'code', 'withdrawal', 'level', 3, 'entity_id', w.id, 'order_id', w.order_id, 'name', w.consumer_name, 'client_id', w.user_id,
           'phone', '', 'email', w.email, 'note', left(w.contract_label, 160), 'date', (w.received_at at time zone 'Europe/Berlin')::date + 14, 'sort', w.received_at at time zone 'Europe/Berlin')), '[]')
    into part from public.withdrawals w where w.status in ('eingegangen', 'weitergeleitet') and (w.received_at at time zone 'Europe/Berlin')::date + 14 >= today;
  items := items || part;

  -- 4. Dolmetscher, die auf eine Prüfung warten: Konto oder Nachweise
  with v as (
    select p.id, p.full_name, p.email, p.phone, p.created_at, p.role, coalesce(p.is_verified, false) ver, coalesce(p.has_tax_number, false) tax, p.sworn_status,
           (select count(*) from public.translator_documents d where d.translator_id = p.id and d.status = 'pending') docs
      from public.profiles p where p.role = 'translator' and not coalesce(p.suspended, false)
  )
  select count(*), coalesce(jsonb_agg(jsonb_build_object('category', 'verification', 'code', case when ver then 'documents' when tax then 'account' else 'no_tax' end, 'level', case when ver or tax then 2 else 1 end,
           'entity_id', id, 'name', coalesce(full_name, ''), 'client_id', null, 'phone', coalesce(phone, ''), 'email', case when email ~ '\.invalid$' then '' else coalesce(email, '') end, 'docs', docs,
           'days', floor(extract(epoch from now() - created_at) / 86400)::integer, 'sort', created_at at time zone 'Europe/Berlin')), '[]')
    into n_ver, part from v where not ver or docs > 0 or sworn_status = 'pending';
  items := items || part;

  -- 5. Anmeldung: abgewiesene Telegram-Anmeldungen (abgelaufene Daten mit Stufe „info“ sind normal) und App-Fehler auf den Anmeldeseiten
  select count(*) into n_auth from public.security_audit_logs s where s.created_at >= since and (s.kind = 'web_login_code_wrong'
     or s.kind in ('auth_failed', 'rate_limited') and s.severity <> 'info' and s.details ->> 'fn' = 'telegram-auth');
  select count(*) into n_err from public.client_error_logs e where e.created_at >= since and not e.resolved and e.kind in ('js', 'net')
     and e.screen in ('start', 'login', 'register', 'email', 'passwort');
  if n_auth >= 3 then items := items || jsonb_build_object('category', 'auth_error', 'code', 'rejected', 'level', case when n_auth >= 10 then 3 else 2 end, 'entity_id', 'telegram-auth', 'count', n_auth, 'sort', now() at time zone 'Europe/Berlin'); end if;
  if n_err > 0 then items := items || jsonb_build_object('category', 'auth_error', 'code', 'app', 'level', case when n_err >= 10 then 3 else 2 end, 'entity_id', 'app-login', 'count', n_err, 'sort', now() at time zone 'Europe/Berlin'); end if;

  -- 6. Zahlen
  select count(*) into n_new from public.orders o where o.created_at >= since and to_jsonb(o) ->> 'team_parent_id' is null;
  select (select count(*) from public.clients c where c.created_at >= since and c.erased_at is null
            and (c.referred_by is not null or c.referred_by_name <> '' or exists (select 1 from public.gift_invites g where g.client_id = c.id)
                 or exists (select 1 from public.profiles p where p.id = c.profile_id and coalesce(p.invited_by, '') <> '')))
       + (select count(*) from public.profiles p where p.role = 'client' and p.created_at >= since and coalesce(p.invited_by, '') <> '' and not exists (select 1 from public.clients c where c.profile_id = p.id)) into n_ref;

  -- Reihenfolge: Stufe, dann Geld und Ruf vor Verwaltung, dann der früheste Termin
  select coalesce(jsonb_agg(y.x - 'sort' order by y.n), '[]') into part from (
    select x, row_number() over (order by (x ->> 'level')::integer desc, array_position(array['unmatched_order', 'dispute', 'unpaid_invoice', 'auth_error', 'verification'], x ->> 'category'), x ->> 'sort', x ->> 'entity_id') n
      from jsonb_array_elements(items) x) y where y.n <= 30;
  return jsonb_build_object('ok', true, 'at', now(), 'total', jsonb_array_length(items), 'urgent', (select count(*) from jsonb_array_elements(items) x where (x ->> 'level')::integer = 3), 'items', part,
    'quick_stats', jsonb_build_object('new_orders', n_new, 'pending_verifications', n_ver, 'open_invoices_count', n_inv, 'referral_signups', n_ref));
end $$;
revoke all on function public.razom_day_plan() from public, anon;
grant execute on function public.razom_day_plan() to authenticated;

notify pgrst, 'reload schema';
