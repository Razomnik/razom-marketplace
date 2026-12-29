-- RAZOM · Teil 169: Nächster Schritt je Kunde (Kundenkarte im Admin-Bereich)
--   razom_client_step(p_client)  liefert Etappe, Ziel und genau EINEN nächsten Schritt mit den Tatsachen dazu.
-- Feste Regeln, keine KI, nichts wird gespeichert oder verschickt. Den Text in der Sprache des Kunden baut die App (l169Step).
-- Nur Tatsachen zum Kunden: keine Daten, Notizen oder Nachweise von Dolmetschern. Rechnungen wie in Teil 165: eigene Belege des angemeldeten Admins.
-- Idempotent: darf mehrfach laufen.

/* Unbeantwortete Nachricht: geht es um Daten löschen / Auskunft, Geld oder eine Beschwerde? Sonst null. Nur ein Hinweis, der Admin entscheidet. */
create or replace function public.razom_client_flag(p text) returns text
  language sql immutable set search_path = public as $$
  select case
    when p ~* '(dsgvo|gdpr|datenschutz|datenauskunft|персональн\w* дан|персональні дан|особист\w* дан|(lösch|entfern)[^.!?\n]{0,40}(daten|konto|profil|account)|(daten|konto|profil|account)[^.!?\n]{0,40}(lösch|entfern)|(удал|стер|сотр)[^.!?\n]{0,40}(данны|акк?аунт|профил|уч[её]тн)|(данны|акк?аунт|профил)[^.!?\n]{0,40}(удал|стер|сотр)|(видал|стер|зітр)[^.!?\n]{0,40}(дані|даних|акк?аунт|профіл|обліков)|(дані|акк?аунт|профіл)[^.!?\n]{0,40}(видал|стер|зітр))' then 'dsgvo'
    when p ~* '(geld zurück|erstatt|rückzahl|(schon|bereits) (be)?zahlt|(rechnung|betrag)[^.!?\n]{0,30}(falsch|stimmt nicht)|falsche rechnung|(верни|вернут|возврат)[^.!?\n]{0,30}(деньг|оплат|средств)|уже (о|за)платил|не буду платить|(сч[её]т|сумм)[^.!?\n]{0,30}(неверн|неправильн|ошиб)|(поверн)[^.!?\n]{0,30}(грош|кошт|оплат)|вже (о|за|с)платил|не буду платити|(рахун|сум)[^.!?\n]{0,30}(невірн|неправильн|помил))' then 'payment'
    when p ~* '(beschwer|reklamation|unzufrieden|anwalt|verbraucherzentrale|жалоб|недовол|возмут|безобраз|адвокат|скарг|незадовол|обурен)' then 'complaint' end
$$;
/* Aus, bis der Inhaber den Abschnitt 10aa der Datenschutzerklärung freigegeben hat: Nachrichten werden bis dahin nicht auf Stichworte geprüft. */
create or replace function public.razom_client_flag_on() returns boolean language sql immutable set search_path = public as $$ select false $$;
revoke all on function public.razom_client_flag(text), public.razom_client_flag_on() from public, anon, authenticated;

create or replace function public.razom_client_step(p_client uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  c public.clients; th public.client_chat_threads; today date := public.razom_berlin_today(); loc timestamp := now() at time zone 'Europe/Berlin';
  lang text; src text := 'chat'; wait_at timestamptz; flag text; best jsonb; v_th numeric := 25;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into c from public.clients where id = p_client and erased_at is null;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;

  -- Sprache: zuletzt im Chat benutzt, sonst Einstellung der App, sonst Sprache des letzten Auftrags (nur vermutet), sonst Deutsch
  select * into th from public.client_chat_threads where client_id = c.profile_id;
  if exists (select 1 from public.client_chat m where m.client_id = c.profile_id and m.role = 'client') then lang := th.lang; end if;   -- ohne eigene Nachricht steht dort nur der Vorgabewert
  if lang is null then
    src := 'app'; select case p.locale when 'ua' then 'uk' else p.locale end into lang from public.profiles p where p.id = c.profile_id and p.locale in ('de', 'ru', 'uk', 'ua');
  end if;

  -- Unbeantwortete Nachrichten an den Inhaber (7 Tage)
  select min(m.created_at), case when public.razom_client_flag_on() then public.razom_client_flag(string_agg(m.body, E'\n' order by m.created_at)) end into wait_at, flag
    from public.client_chat m where m.client_id = c.profile_id and m.role = 'client' and m.for_owner
     and m.created_at > greatest(coalesce(th.last_owner_at, '-infinity'), now() - interval '7 days');
  begin select coalesce(welcome_from_eur, 25) into v_th from public.platform_settings limit 1; exception when others then null; end;

  with o as (   -- Aufträge des Kunden, auch ohne App-Konto (wie razom_coupon_eval)
    select x.id::text id, x.status::text st, x.created_at, to_jsonb(x) j, public.razom_date(to_jsonb(x) ->> 'order_date') d,
           case when to_jsonb(x) ->> 'event_time' ~ '^([01]\d|2[0-3]):[0-5]\d' then left(to_jsonb(x) ->> 'event_time', 5) end tm,
           coalesce(to_jsonb(x) ->> 'service_type', '') like 'written%' as written,
           exists (select 1 from public.order_handovers h where h.order_id = x.id::text and h.status = 'freigegeben') as passed
      from public.orders x
     where (x.client_id::text = c.profile_id::text or to_jsonb(x) ->> 'credit_client_id' = c.id::text
            or (x.client_id is null and c.phone_norm <> '' and public.razom_phone_norm(to_jsonb(x) ->> 'contact_phone') = c.phone_norm))
       and to_jsonb(x) ->> 'team_parent_id' is null and not coalesce((to_jsonb(x) ->> 'is_volunteer')::boolean, false)
  ), k as (
    select o.*, d + coalesce(tm, '23:59')::time as due, written or coalesce(j ->> 'description', '') ~* '(so bald wie möglich|как можно скорее|якнайшвидше)' as grace from o
  ), s as (   -- offen | sched | done | miss | off
    select k.*, case
        when st in ('abgeschlossen', 'bezahlt') then 'done'
        when st = 'storniert' then case when j ->> 'cancel_reason' = 'Termin verstrichen, nicht übernommen' then 'miss' else 'off' end
        when st = 'angenommen' or passed then case when not written and due < loc then 'done' else 'sched' end
        when due is null or due >= loc or (grace and d >= today - 7) then 'offen' else 'miss' end as z
      from k
  ), bill as (   -- nur, was belegt ist: eigene Rechnung mit Rest, sonst Vermerk / Status am Auftrag (wie „Rechnungen“ der Karte)
    select s.id, a.remaining_sum amount, dc.number, coalesce((select max(t.due_date) from public.tasks t where t.document_id = dc.id), dc.due_date) due,
           (select max(r.created_at)::date from public.invoice_reminders r where r.document_id = dc.id) reminded
      from s join public.order_accounts a on a.order_id = s.id and a.owner_id = auth.uid() and a.remaining_sum > 0 join public.documents dc on dc.id = a.document_id and dc.type = 'RE'
    union all
    select s.id, nullif((s.j ->> 'price')::numeric, 0), nullif(s.j ->> 'invoice_number', ''), null, null
      from s where s.z = 'done' and not exists (select 1 from public.order_accounts a where a.order_id = s.id and a.document_id is not null) and s.st <> 'bezahlt'
       and case when coalesce(s.j ->> 'pay_mark', '') <> '' then s.j ->> 'pay_mark' = 'offen'
                when s.j ->> 'paid_at' is not null or s.j ->> 'paid_confirmed_at' is not null or coalesce(s.j ->> 'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_paid')
                  or exists (select 1 from public.client_doc_requests q where q.order_id = s.id and q.status = 'erledigt' and q.kind in ('quittung', 'zahlung')) then false
                else s.j ->> 'payment_status' = 'invoice_open' or exists (select 1 from public.client_doc_requests q where q.order_id = s.id and q.status = 'erledigt' and q.kind = 'rechnung') end
    union all select null, c.open_amount_eur, null, null, null where c.open_amount_eur > 0
  ), rate as (
    select r.order_id, r.rating::integer rating, r.created_at at from public.reviews r join s on s.id = r.order_id where r.hidden_at is null
    union all select f.order_id, f.rating::integer, coalesce(f.rated_at, f.asked_at) from public.order_feedback f join s on s.id = f.order_id
  ), step(prio, at, code, stage, goal, button, esc, x) as (
    -- 1. Der Inhaber entscheidet selbst
    select 10, loc, flag, 'at_risk', 'escalate', 'contact_support', true, '{}'::jsonb where flag = 'dsgvo'
    union all select 11, w.received_at at time zone 'Europe/Berlin', 'withdrawal', 'at_risk', 'escalate', 'contact_support', true,
        jsonb_build_object('note', left(w.contract_label, 160), 'date', (w.received_at at time zone 'Europe/Berlin')::date + 14, 'order_id', w.order_id)
      from public.withdrawals w where w.status in ('eingegangen', 'weitergeleitet') and (w.received_at at time zone 'Europe/Berlin')::date + 14 >= today
       and (w.user_id = c.profile_id or (coalesce(c.email, '') <> '' and lower(w.email) = lower(c.email)))
    union all select 12, loc, 'dispute', 'at_risk', 'escalate', 'contact_support', true, jsonb_build_object('order_id', s.id) from s where s.j ->> 'dispute_status' = 'open'
    union all select 13, loc, flag, 'at_risk', 'escalate', 'contact_support', true, '{}'::jsonb where flag in ('payment', 'complaint')
    union all select 14, loc, 'rating', 'at_risk', 'escalate', 'contact_support', true, jsonb_build_object('order_id', r.order_id, 'rating', r.rating) from rate r
      where r.rating <= 2 and r.at > greatest(now() - interval '14 days', coalesce(th.last_owner_at, '-infinity'))
    -- 2. Gesperrt: nichts vorschlagen
    union all select 20, loc, 'blocked', 'at_risk', 'escalate', 'none', false, '{}'::jsonb where c.is_blocked
    -- 3. Der Kunde muss antworten, sonst kommt kein Auftrag zustande
    union all select 30, coalesce(s.due, 'infinity'), 'price', 'waiting_match', 'complete_booking', 'open_order', false, jsonb_build_object('order_id', s.id, 'date', s.d, 'time', s.tm, 'amount', q.total)
      from public.order_price_offers q join s on s.id = q.order_id and s.z in ('offen', 'sched') where q.status = 'sent'
    union all select 31, coalesce(s.due, 'infinity'), 'prepay', 'waiting_match', 'complete_booking', 'open_order', false,
        jsonb_build_object('order_id', s.id, 'amount', q.amount, 'date', (q.expires_at at time zone 'Europe/Berlin')::date, 'time', to_char(q.expires_at at time zone 'Europe/Berlin', 'HH24:MI'))
      from public.order_prepayments q join s on s.id = q.order_id and s.z = 'offen' where q.status = 'requested' and q.expires_at > now()
    -- 4. Termin in höchstens 48 Stunden, dann überfällige Rechnung
    union all select 40, s.due, case when s.z = 'offen' then 'open' else 'meet' end, case when s.z = 'offen' then 'waiting_match' else 'scheduled' end,
        case when s.z = 'offen' then 'complete_booking' else 'confirm_time' end, 'open_order', false, jsonb_build_object('order_id', s.id, 'date', s.d, 'time', s.tm, 'soon', true)
      from s where s.z in ('offen', 'sched') and not s.written and s.due between loc and loc + interval '48 hours'
    union all select 50, b.due::timestamp, 'overdue', 'unpaid_invoice', 'collect_payment', 'pay_invoice', false,
        jsonb_build_object('order_id', b.id, 'number', b.number, 'amount', b.amount, 'date', b.due, 'days', today - b.due, 'reminded', b.reminded) from bill b where b.due < today
    -- 5. Offene Anfragen
    union all select 60, s.created_at at time zone 'Europe/Berlin', 'details', 'waiting_match', 'confirm_time', 'open_order', false, jsonb_build_object('order_id', s.id) from s where s.z = 'offen' and not s.grace and s.d is null
    union all select 61, coalesce(s.due, 'infinity'), case when s.written then 'written' else 'open' end, 'waiting_match', 'complete_booking', 'open_order', false, jsonb_build_object('order_id', s.id, 'date', s.d, 'time', s.tm)
      from s where s.z = 'offen' and (s.grace or s.d is not null)
    -- 6. Offene, noch nicht fällige Rechnung; bestätigte Termine
    union all select 70, coalesce(b.due, today)::timestamp, 'bill', 'unpaid_invoice', 'collect_payment', 'pay_invoice', false,
        jsonb_build_object('order_id', b.id, 'number', b.number, 'amount', b.amount, 'date', b.due) from bill b where b.due is null or b.due >= today
    union all select 71, coalesce(s.due, 'infinity'), case when s.written then 'running' else 'meet' end, 'scheduled', 'confirm_time', 'open_order', false, jsonb_build_object('order_id', s.id, 'date', s.d, 'time', s.tm) from s where s.z = 'sched'
    -- 7. Anfrage ist verstrichen und es gibt keine neuere
    union all select 80, -extract(epoch from s.created_at) * interval '1 second' + 'epoch'::timestamp, 'missed', 'at_risk', 'complete_booking', 'create_order', false, jsonb_build_object('order_id', s.id, 'date', s.d)
      from s where s.z = 'miss' and coalesce(s.d, s.created_at::date) >= today - 14 and not exists (select 1 from s y where y.created_at > s.created_at)
    -- 8. Nach dem Termin: um Rückmeldung bitten, aber nur einmal (der Bot fragt selbst über Telegram, Teil 95)
    union all select 90, -extract(epoch from coalesce(s.due, s.created_at::timestamp)) * interval '1 second' + 'epoch'::timestamp, 'feedback', 'post_service', 'ask_feedback', 'leave_review', false, jsonb_build_object('order_id', s.id, 'date', s.d)
      from s where s.z = 'done' and coalesce(s.d, (s.j ->> 'completed_at')::timestamptz::date, s.created_at::date) between today - 14 and today and not exists (select 1 from rate r where r.order_id = s.id)
    -- 8b. Wartet auf Freischaltung als Dolmetscher (Teil 168) und hat als Kunde nichts Offenes: weder begrüßen noch werben
    union all select 95, loc, 'applicant', 'new', 'complete_booking', 'none', false, '{}'::jsonb where exists (select 1 from public.profiles p where p.id = c.profile_id and p.translator_status = 'pending')
    -- 9. Vorhandener Gutschein, letzter Auftrag vor über 30 Tagen (es wird nichts Neues versprochen)
    union all select 100, coalesce(g.expires_at, 'infinity'::date)::timestamp, 'coupon', case when exists (select 1 from s where s.z = 'done') or c.orders_count > 0 then 'post_service' else 'new' end, 'offer_referral_or_coupon', 'create_order', false,
        jsonb_build_object('amount', public.razom_coupon_value(g), 'date', g.expires_at, 'from', case when g.kind in ('birthday', 'gift') then g.min_order_amount else greatest(v_th, g.min_order_amount) end)
      from public.client_coupons g where g.client_id = c.id and public.razom_coupon_value(g) > 0 and (g.expires_at is null or g.expires_at >= today) and not exists (select 1 from s where s.created_at > now() - interval '30 days')
    -- 10. Noch nie bestellt
    union all select 110, loc, 'welcome', 'new', 'complete_booking', 'create_order', false, '{}'::jsonb where not exists (select 1 from s) and coalesce(c.orders_count, 0) = 0
    union all select 999, loc, 'idle', 'post_service', 'complete_booking', 'none', false, '{}'::jsonb
  )
  select jsonb_build_object('code', code, 'stage', stage, 'goal', goal, 'button', button, 'escalate', esc, 'x', jsonb_strip_nulls(x)) into best
    from step order by prio, at, x ->> 'order_id' limit 1;

  if lang is null then
    src := 'guess';
    select case when z.l ~* '^(ukr|укр|uk$|ua$)' then 'uk' when z.l ~* '^(rus|рус|рос|ru$)' then 'ru' end into lang
      from (select coalesce(to_jsonb(x) ->> 'language', '') l from public.orders x where x.client_id::text = c.profile_id::text or (x.client_id is null and c.phone_norm <> '' and public.razom_phone_norm(to_jsonb(x) ->> 'contact_phone') = c.phone_norm) order by x.created_at desc limit 1) z;
    lang := coalesce(lang, 'de');
  end if;
  return best || jsonb_build_object('ok', true, 'lang', lang, 'lang_src', src, 'waiting_since', wait_at, 'app', c.profile_id is not null);
end $$;
revoke all on function public.razom_client_step(uuid) from public, anon;
grant execute on function public.razom_client_step(uuid) to authenticated;

notify pgrst, 'reload schema';
