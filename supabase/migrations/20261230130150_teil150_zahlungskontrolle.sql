-- RAZOM · Teil 150: „Zahlungen“ – Erinnerungen und Mahnungen zustellen (E-Mail, in der App, Brief über RAZOM)
--   reminder_deliveries  je Zustellung eines Belegs MA-… eine Zeile: Weg, Stand, Empfänger, Preis des Briefs
--   platform_settings.postal_letter_price  Preis für Druck, Umschlag, Porto und Aufgabe eines Briefs (leer = Dienst aus)
-- Die Rechnung RE-… und die Belege MA-… bleiben unverändert; hier steht nur, was wohin gegangen ist.
-- Den Brief bezahlt der Aussteller an RAZOM. Er steht nie auf dem Beleg des Kunden.
-- Idempotent: darf mehrfach laufen.

-- ---------- 1. Preis des Briefdienstes ----------
alter table public.platform_settings add column if not exists postal_letter_price numeric(6, 2);
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'platform_settings_postal_ck') then
    alter table public.platform_settings add constraint platform_settings_postal_ck check (postal_letter_price between 0 and 50);
  end if;
end $$;

-- ---------- 2. Zustellungen ----------
create table if not exists public.reminder_deliveries (
  id           uuid primary key default gen_random_uuid(),
  owner_id     uuid not null references auth.users (id) on delete cascade,
  order_id     text not null,
  document_id  uuid not null references public.documents (id),        -- der Beleg MA-…
  channel      text not null check (channel in ('email', 'app', 'post')),
  status       text not null check (status in ('pending', 'sending', 'sent', 'failed', 'open', 'printed', 'cancelled')),
  recipient    jsonb not null default '{}',                            -- E-Mail: {email}; Brief: {name, address}
  price_eur    numeric(6, 2) not null default 0 check (price_eur between 0 and 50),
  paid_at      timestamptz,                                            -- Brief: Aussteller hat RAZOM bezahlt
  error        text not null default '',
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  sent_at      timestamptz,
  constraint reminder_deliveries_state_ck check (case when channel = 'post' then status in ('open', 'printed', 'sent', 'cancelled') else status in ('pending', 'sending', 'sent', 'failed') end)
);
create index if not exists reminder_deliveries_doc_idx on public.reminder_deliveries (document_id);
create index if not exists reminder_deliveries_order_idx on public.reminder_deliveries (order_id);
-- je Beleg höchstens ein Brief
create unique index if not exists reminder_deliveries_post_uq on public.reminder_deliveries (document_id) where channel = 'post' and status <> 'cancelled';

alter table public.reminder_deliveries enable row level security;
drop policy if exists reminder_deliveries_t150_read on public.reminder_deliveries;
create policy reminder_deliveries_t150_read on public.reminder_deliveries for select to authenticated using (owner_id = auth.uid() or public.razom_is_admin());
revoke all on public.reminder_deliveries from public, anon, authenticated;
grant select on public.reminder_deliveries to authenticated;
grant select, update on public.reminder_deliveries to service_role;   -- telegram-bot trägt das Ergebnis ein

-- DSGVO-Löschung leert den Namen im Auftrag: dann auch die Empfänger der Zustellungen
create or replace function public.orders_zz150_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if coalesce(old.client_name, '') <> '' and coalesce(new.client_name, '') = '' then
    update public.reminder_deliveries set recipient = '{}' where order_id = new.id::text;
  end if;
  return null;
end $$;
revoke all on function public.orders_zz150_erase() from public, anon, authenticated;
drop trigger if exists orders_zz150_erase on public.orders;
create trigger orders_zz150_erase after update of client_name on public.orders for each row execute function public.orders_zz150_erase();

-- Empfänger höchstens 90 Tage nach dem Abschluss behalten (Zusage in den Bedingungen für Dolmetscher)
create or replace function public.razom_deliveries_cleanup() returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update public.reminder_deliveries set recipient = '{}'
   where recipient <> '{}'::jsonb and status in ('sent', 'failed', 'cancelled') and updated_at < now() - interval '90 days';
  get diagnostics n = row_count; return n;
end $$;
revoke all on function public.razom_deliveries_cleanup() from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-deliveries-cleanup', '55 3 * * *', $job$ select public.razom_deliveries_cleanup(); $job$);
  end if;
exception when others then raise notice 'pg_cron nicht verfügbar: %', sqlerrm;
end $$;

-- ---------- 3. Aussteller ----------
create or replace function public.razom_ws_delivery_json(x public.reminder_deliveries) returns jsonb
  language sql stable set search_path = public as $$
  select jsonb_build_object('id', x.id, 'document_id', x.document_id, 'channel', x.channel, 'status', x.status, 'price', x.price_eur, 'paid', x.paid_at is not null,
                            'to', coalesce(x.recipient ->> 'email', ''), 'error', x.error, 'at', coalesce(x.sent_at, x.created_at));
$$;

-- Preis für diese Person: Admin zahlt sich selbst nichts; null = Briefdienst aus
create or replace function public.razom_ws_letter_price() returns numeric
  language sql stable security definer set search_path = public as $$
  select case when public.razom_is_admin() then 0 else (select s.postal_letter_price from public.platform_settings s order by s.id::text limit 1) end;
$$;

-- Alles für die Knöpfe an einer Rechnung: Fälligkeit, mögliche Wege, bisherige Schreiben
create or replace function public.razom_ws_reminders(p_document uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare d public.documents; a public.order_accounts; b jsonb; due date;
begin
  select * into d from public.documents where id = p_document and owner_id = auth.uid() and type = 'RE';
  if not found then raise exception 'RAZOM_WS:not_found'; end if;
  select * into a from public.order_accounts where order_id = d.order_id;
  select k.due_date into due from public.tasks k where k.document_id = d.id;
  b := public.razom_ws_buyer(d.order_id, d.snapshot_json -> 'buyer');
  return jsonb_build_object('ok', true, 'today', public.invoice_berlin_today(), 'due_date', due, 'overdue', due < public.invoice_berlin_today(),
    'open', a.document_id = d.id and a.remaining_sum > 0, 'remaining', greatest(a.remaining_sum, 0), 'fees', a.fees_sum,
    'app', exists (select 1 from public.orders o join public.profiles p on p.id::text = o.client_id::text where o.id::text = d.order_id and p.role = 'client'),
    'email', coalesce(b ->> 'email', ''), 'name', coalesce(b ->> 'name', ''), 'address', coalesce(b ->> 'address', ''),
    'letter_price', public.razom_ws_letter_price(),
    'letters', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'number', m.number, 'level', r.level, 'fee', r.fee_amount, 'due_date', r.new_due_date, 'at', r.created_at, 'snapshot', m.snapshot_json,
        'sent', coalesce((select jsonb_agg(public.razom_ws_delivery_json(y) order by y.created_at) from public.reminder_deliveries y where y.document_id = m.id), '[]'::jsonb)) order by r.created_at)
      from public.invoice_reminders r join public.documents m on m.id = r.reminder_document_id where r.document_id = d.id), '[]'::jsonb));
end $$;

-- Zustellung zu einem vorhandenen Beleg MA-… anlegen. E-Mail und Telegram verschickt danach der Bot (reminderSend) und trägt das echte Ergebnis ein.
create or replace function public.razom_ws_deliver(p_reminder uuid, p_channel text, p jsonb default '{}') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare m public.documents; re public.documents; a public.order_accounts; x public.reminder_deliveries; r jsonb := '{}'; st text; price numeric := 0; nm text; ad text; em text;
begin
  if auth.uid() is null then raise exception 'RAZOM_WS:auth'; end if;
  select * into m from public.documents where id = p_reminder and owner_id = auth.uid() and type = 'MA';
  if not found then raise exception 'RAZOM_WS:not_found'; end if;
  perform pg_advisory_xact_lock(hashtext('razom-deliver:' || auth.uid()::text));
  select * into re from public.documents where id = m.related_document_id;
  select * into a from public.order_accounts where order_id = m.order_id;
  if a.document_id is distinct from re.id then raise exception 'RAZOM_WS:cancelled'; end if;
  if a.remaining_sum <= 0 then raise exception 'RAZOM_WS:paid'; end if;
  if (select count(*) from public.reminder_deliveries y where y.owner_id = auth.uid() and y.created_at > now() - interval '24 hours') >= 30
     or (select count(*) from public.reminder_deliveries y where y.document_id = m.id and y.channel = p_channel and y.created_at > now() - interval '24 hours') >= 3 then raise exception 'RAZOM_WS:too_many'; end if;
  if p_channel = 'email' then
    em := lower(public.razom_ws_txt(coalesce(nullif(p ->> 'email', ''), m.snapshot_json -> 'buyer' ->> 'email'), 160));
    if coalesce(em, '') !~ '^[^@\s,;]+@[^@\s,;]+\.[a-z]{2,}$' or em ~ '\.invalid$' then raise exception 'RAZOM_WS:email'; end if;
    r := jsonb_build_object('email', em); st := 'pending';
  elsif p_channel = 'app' then
    if not exists (select 1 from public.orders o join public.profiles q on q.id::text = o.client_id::text where o.id::text = m.order_id and q.role = 'client') then raise exception 'RAZOM_WS:no_app'; end if;
    st := 'sent';
  elsif p_channel = 'post' then
    if m.snapshot_json ->> 'level' = 'reminder' then raise exception 'RAZOM_WS:level'; end if;   -- Brief nur für Mahnungen
    price := public.razom_ws_letter_price();
    if price is null then raise exception 'RAZOM_WS:letter_off'; end if;
    if p ->> 'ack' is distinct from 'true' then raise exception 'RAZOM_WS:letter_ack'; end if;    -- Auftrag und Preis bestätigt
    if price > 0 and coalesce(public.razom_num(p ->> 'price'), -1) <> price then raise exception 'RAZOM_WS:letter_price'; end if;
    nm := public.razom_ws_txt(coalesce(nullif(p ->> 'name', ''), m.snapshot_json -> 'buyer' ->> 'name'), 160);
    ad := public.razom_ws_txt(coalesce(nullif(p ->> 'address', ''), m.snapshot_json -> 'buyer' ->> 'address'), 300);
    if coalesce(nm, '') = '' or coalesce(ad, '') !~ '\S+.*\m\d{5}\M\s+\S+' then raise exception 'RAZOM_WS:letter_address'; end if;
    if exists (select 1 from public.reminder_deliveries y where y.document_id = m.id and y.channel = 'post' and y.status <> 'cancelled') then raise exception 'RAZOM_WS:letter_twice'; end if;
    r := jsonb_build_object('name', nm, 'address', ad); st := 'open';
  else raise exception 'RAZOM_WS:channel'; end if;
  insert into public.reminder_deliveries (owner_id, order_id, document_id, channel, status, recipient, price_eur, sent_at)
  values (auth.uid(), m.order_id, m.id, p_channel, st, r, price, case when st = 'sent' then now() end) returning * into x;
  return public.razom_ws_delivery_json(x);
end $$;

-- Ein Tipp: Beleg MA-… ausstellen und zustellen. Schlägt die Prüfung des Weges fehl, entsteht auch kein Beleg.
create or replace function public.razom_ws_remind_send(p_document uuid, p_level text, p_fee numeric, p_due date, p_channel text, p jsonb default '{}') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare d jsonb;
begin
  d := public.razom_ws_remind(p_document, p_level, p_fee, p_due);
  return jsonb_build_object('document', d, 'delivery', public.razom_ws_deliver((d ->> 'id')::uuid, p_channel, p));
end $$;

-- Briefauftrag zurückziehen, solange er nicht gedruckt ist
create or replace function public.razom_ws_letter_cancel(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare x public.reminder_deliveries;
begin
  update public.reminder_deliveries set status = 'cancelled', updated_at = now() where id = p_id and owner_id = auth.uid() and channel = 'post' and status = 'open' returning * into x;
  if not found then raise exception 'RAZOM_WS:letter_state'; end if;
  return public.razom_ws_delivery_json(x);
end $$;

-- ---------- 4. Admin: Briefaufträge ----------
create or replace function public.razom_letters_admin(p_done boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then raise exception 'RAZOM_WS:access'; end if;
  return coalesce((select jsonb_agg(to_jsonb(q)) from (
    select y.id, y.status, y.price_eur as price, y.paid_at is not null as paid, y.recipient, y.created_at, y.sent_at, m.number, m.snapshot_json as snapshot,
           coalesce(nullif(to_jsonb(p) ->> 'company_name', ''), p.full_name, '') as owner, y.owner_id = auth.uid() as own,
           greatest(a.remaining_sum, 0) as remaining, a.document_id is distinct from m.related_document_id as cancelled
      from public.reminder_deliveries y join public.documents m on m.id = y.document_id join public.order_accounts a on a.order_id = y.order_id left join public.profiles p on p.id = y.owner_id
     where y.channel = 'post' and (y.status in ('open', 'printed')) = not coalesce(p_done, false)
     order by case when p_done then y.updated_at end desc, y.created_at limit 200) q), '[]'::jsonb);
end $$;

create or replace function public.razom_letter_set(p_id uuid, p_action text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare x public.reminder_deliveries;
begin
  if not public.razom_is_admin() then raise exception 'RAZOM_WS:access'; end if;
  select * into x from public.reminder_deliveries where id = p_id and channel = 'post' for update;
  if not found then raise exception 'RAZOM_WS:not_found'; end if;
  if p_action = 'printed' and x.status = 'open' then x.status := 'printed';
  elsif p_action = 'sent' and x.status in ('open', 'printed') then x.status := 'sent'; x.sent_at := now();
  elsif p_action = 'cancelled' and x.status in ('open', 'printed') then x.status := 'cancelled';
  elsif p_action = 'reopen' and x.status in ('printed', 'sent') then x.status := 'open'; x.sent_at := null;
  elsif p_action = 'paid' then x.paid_at := coalesce(x.paid_at, now());
  elsif p_action = 'unpaid' then x.paid_at := null;
  else raise exception 'RAZOM_WS:letter_state'; end if;
  update public.reminder_deliveries set status = x.status, sent_at = x.sent_at, paid_at = x.paid_at, updated_at = now() where id = x.id;
  return public.razom_ws_delivery_json(x);
end $$;

-- ---------- 5. Kunde: Schreiben, die „in der App“ zugestellt wurden, solange die Rechnung offen ist ----------
create or replace function public.razom_my_reminders() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', q.document_id, 'order_id', q.order_id, 'at', q.sent_at, 'number', q.number, 'snapshot', q.snapshot_json, 'remaining', q.remaining_sum) order by q.sent_at desc), '[]'::jsonb)
    from (select distinct on (m.related_document_id) y.document_id, y.order_id, y.sent_at, m.number, m.snapshot_json, a.remaining_sum      -- je Rechnung nur das letzte Schreiben
            from public.reminder_deliveries y join public.documents m on m.id = y.document_id join public.order_accounts a on a.order_id = y.order_id join public.orders o on o.id::text = y.order_id
           where auth.uid() is not null and y.channel = 'app' and o.client_id::text = auth.uid()::text and a.document_id = m.related_document_id and a.remaining_sum > 0
           order by m.related_document_id, m.issued_at desc) q;
$$;

-- ---------- 6. Ausführungsrechte ----------
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'
            and p.proname in ('razom_ws_delivery_json', 'razom_ws_letter_price', 'razom_ws_reminders', 'razom_ws_deliver', 'razom_ws_remind_send', 'razom_ws_letter_cancel', 'razom_letters_admin', 'razom_letter_set', 'razom_my_reminders') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
    if f::text !~ '^(public\.)?razom_ws_(delivery_json|letter_price)' then execute format('grant execute on function %s to authenticated', f); end if;
  end loop;
end $$;

notify pgrst, 'reload schema';

-- Prüfen (SQL Editor):
--   select status, count(*) from public.reminder_deliveries group by 1;
--   select postal_letter_price from public.platform_settings;
