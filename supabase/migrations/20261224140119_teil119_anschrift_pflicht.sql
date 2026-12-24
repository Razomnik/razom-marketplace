-- =====================================================================================
-- RAZOM · Teil 119: Ab 250 € ist die Anschrift Pflicht (§ 14 Abs. 4 UStG, §§ 33, 34a UStDV)
--   Das Gesetz verlangt Name und Anschrift des Kunden bei mehr als 250 € Gesamtbetrag. RAZOM fragt schon ab genau 250 €.
--   1) razom_t87_amount kennt jetzt auch den vom Admin festgelegten Endbetrag (estimate_breakdown.total). Bisher war der Betrag
--      solcher Anfragen auf dem Server 0 und die Prüfung griff nie. Bereits gezahltes eigenes Guthaben zählt zum Rechnungsbetrag.
--   2) Ohne Anschrift: keine Rechnung oder Quittung ab 250 € anfordern (Kunde) oder ausgeben (Admin, Bot).
--   3) client_address_requests: wann wir den Kunden gefragt haben (automatisch höchstens 3-mal: sofort, nach 3 und nach 7 Tagen).
--   4) razom_addr_from_link: Anschrift über den persönlichen Link (E-Mail, WhatsApp) ohne Anmeldung; nur für die Edge Function.
--   5) Solange eine Rechnung ab 250 € offen ist (90 Tage), kann der Kunde die Anschrift ändern, aber nicht leeren.
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================

create or replace function public.razom_t87_amount(o jsonb) returns numeric
  language sql immutable as $$
  select coalesce(nullif((o ->> 'gross_amount')::numeric, 0), nullif((o ->> 'agreed_price')::numeric, 0),
                  nullif((o ->> 'price')::numeric, 0), nullif((o ->> 'total')::numeric, 0),
                  case when o -> 'estimate_breakdown' ->> 'src' = 'l67' and coalesce(o -> 'estimate_breakdown' ->> 'pending', 'false') <> 'true'
                        and jsonb_typeof(o -> 'estimate_breakdown' -> 'total') = 'number'
                       then nullif((o -> 'estimate_breakdown' ->> 'total')::numeric
                            + case when jsonb_typeof(o -> 'estimate_breakdown' -> 'credit' -> 'own') = 'number' then (o -> 'estimate_breakdown' -> 'credit' ->> 'own')::numeric else 0 end, 0) end);
$$;

create or replace function public.razom_t119_addr_ok(st text, hn text, zip text, city text) returns boolean
  language sql immutable set search_path = public as $$
  select char_length(btrim(coalesce(st, ''))) >= 2 and concat(st, hn) ~ '[0-9]' and coalesce(zip, '') ~ '^[0-9]{5}$' and zip <> '00000' and char_length(btrim(coalesce(city, ''))) >= 2;
$$;
create or replace function public.razom_client_addr_ok(c public.clients) returns boolean
  language sql immutable set search_path = public as $$
  select public.razom_t119_addr_ok(c.billing_street, c.billing_house_number, c.billing_zip, c.billing_city)
      or public.razom_t119_addr_ok(c.street, c.house_number, c.postal_code, c.city);
$$;
revoke all on function public.razom_t119_addr_ok(text, text, text, text) from public, anon, authenticated;
revoke all on function public.razom_client_addr_ok(public.clients) from public, anon, authenticated;

-- Fehlt für den Beleg zu dieser Anfrage die Pflicht-Anschrift?
create or replace function public.razom_doc_addr_missing(p_client uuid, p_order text) returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce((select public.razom_t87_amount(to_jsonb(o)) >= 250 and not public.razom_client_addr_ok(c)
                     from public.orders o, public.clients c where o.id::text = p_order and c.id = p_client), false);
$$;
revoke all on function public.razom_doc_addr_missing(uuid, text) from public, anon, authenticated;
grant execute on function public.razom_doc_addr_missing(uuid, text) to service_role;

-- ---------- 2. Belege ----------
-- wie Teil 106; neu: die Anschrift ist ab 250 € auch für die Quittung Pflicht (sie rechnet die Leistung genauso ab)
create or replace function public.my_doc_request(p_kind text, p_order text default null, p_period text default '', p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; rid uuid; knd text; ord text := nullif(trim(coalesce(p_order, '')), '');
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'blocked'); end if;
  if ord is null then return jsonb_build_object('ok', false, 'reason', 'what'); end if;
  if not exists (select 1 from public.orders where id::text = ord and client_id::text = auth.uid()::text) then return jsonb_build_object('ok', false, 'reason', 'order'); end if;
  if public.razom_doc_addr_missing(c.id, ord) then return jsonb_build_object('ok', false, 'reason', 'billing'); end if;
  knd := public.razom_order_doc_kind(ord);
  -- dieselbe offene Anforderung nicht doppelt
  select id into rid from public.client_doc_requests where client_id = c.id and order_id = ord and kind = knd and status = 'offen' limit 1;
  if rid is not null then return jsonb_build_object('ok', true, 'id', rid, 'kind', knd, 'dup', true); end if;
  if (select count(*) from public.client_doc_requests where client_id = c.id and status = 'offen') >= 10 then
    return jsonb_build_object('ok', false, 'reason', 'too_many');
  end if;
  insert into public.client_doc_requests (client_id, profile_id, kind, order_id, note)
  values (c.id, auth.uid(), knd, ord, left(trim(coalesce(p_note, '')), 500))
  returning id into rid;
  return jsonb_build_object('ok', true, 'id', rid, 'kind', knd);
end $$;
revoke all on function public.my_doc_request(text, text, text, text) from public, anon;
grant execute on function public.my_doc_request(text, text, text, text) to authenticated;

-- wie Teil 87; neu: „erledigt“ ohne Pflicht-Anschrift nicht möglich
create or replace function public.crm_doc_request_set(p_id uuid, p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r public.client_doc_requests; st text := nullif(p ->> 'status', ''); fp text := p ->> 'file_path';
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into r from public.client_doc_requests where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if st is not null and st not in ('offen', 'erledigt', 'abgelehnt') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if fp is not null and fp <> '' and fp not like r.client_id::text || '/' || r.id::text || '/%' then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if st = 'erledigt' and r.status <> 'erledigt' and r.kind <> 'zahlung' and public.razom_doc_addr_missing(r.client_id, r.order_id) then
    return jsonb_build_object('ok', false, 'reason', 'addr_missing');
  end if;
  update public.client_doc_requests set
    status = coalesce(st, status),
    admin_note = case when p ? 'admin_note' then left(coalesce(p ->> 'admin_note', ''), 500) else admin_note end,
    file_path = case when p ? 'file_path' then nullif(fp, '') else file_path end,
    file_name = case when p ? 'file_name' then left(coalesce(p ->> 'file_name', ''), 160) else file_name end,
    appsheet_at = case when (p ->> 'appsheet')::boolean is true then now() when (p ->> 'appsheet')::boolean is false then null else appsheet_at end,
    done_at = case when coalesce(st, status) = 'offen' then null when st is not null and st <> r.status then now() else done_at end,
    done_by = case when coalesce(st, status) = 'offen' then null when st is not null and st <> r.status then auth.uid() else done_by end
  where id = p_id returning * into r;
  return jsonb_build_object('ok', true, 'id', r.id, 'status', r.status);
end $$;
revoke all on function public.crm_doc_request_set(uuid, jsonb) from public, anon;
grant execute on function public.crm_doc_request_set(uuid, jsonb) to authenticated;

-- crm_doc_add (Teil 103), my_client_save (Teil 117) und my_client_forget (Teil 116) bleiben unverändert, davor steht jetzt eine Prüfung
do $$ begin
  if to_regprocedure('public.crm_doc_add_t118(uuid, text, text, text)') is null then alter function public.crm_doc_add(uuid, text, text, text) rename to crm_doc_add_t118; end if;
  if to_regprocedure('public.my_client_save_t118(jsonb)') is null then alter function public.my_client_save(jsonb) rename to my_client_save_t118; end if;
  if to_regprocedure('public.my_client_forget_t118(text)') is null then alter function public.my_client_forget(text) rename to my_client_forget_t118; end if;
end $$;
revoke all on function public.crm_doc_add_t118(uuid, text, text, text) from public, anon, authenticated;
revoke all on function public.my_client_save_t118(jsonb) from public, anon, authenticated;
revoke all on function public.my_client_forget_t118(text) from public, anon, authenticated;

create or replace function public.crm_doc_add(p_client uuid, p_kind text, p_order text default null, p_period text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if public.razom_is_admin() and p_kind in ('rechnung', 'quittung') and public.razom_doc_addr_missing(p_client, nullif(trim(coalesce(p_order, '')), '')) then
    return jsonb_build_object('ok', false, 'reason', 'addr_missing');
  end if;
  return public.crm_doc_add_t118(p_client, p_kind, p_order, p_period);
end $$;
revoke all on function public.crm_doc_add(uuid, text, text, text) from public, anon;
grant execute on function public.crm_doc_add(uuid, text, text, text) to authenticated;

-- ---------- 5. Anschrift nicht leeren, solange sie für eine Rechnung gebraucht wird (Art. 17 Abs. 3 lit. b DSGVO) ----------
create or replace function public.razom_addr_needed(p_client uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.clients c join public.orders o on o.client_id::text = c.profile_id::text
    where c.id = p_client and o.status in ('angenommen', 'abgeschlossen', 'bezahlt') and o.created_at > now() - interval '90 days'
      and public.razom_t87_amount(to_jsonb(o)) >= 250
      and not exists (select 1 from public.client_doc_requests r where r.order_id = o.id::text and r.kind in ('rechnung', 'quittung') and r.status = 'erledigt'));
$$;
revoke all on function public.razom_addr_needed(uuid) from public, anon, authenticated;

create or replace function public.my_client_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c0 public.clients; c1 public.clients; r jsonb;
begin
  select * into c0 from public.clients where profile_id = auth.uid();
  r := public.my_client_save_t118(p);
  if c0.id is not null and public.razom_client_addr_ok(c0) then
    select * into c1 from public.clients where id = c0.id;
    if not public.razom_client_addr_ok(c1) and public.razom_addr_needed(c0.id) then raise exception 'addr_needed' using errcode = 'RZ119'; end if;
  end if;
  return r;
exception when sqlstate 'RZ119' then return jsonb_build_object('ok', false, 'reason', 'addr_needed');   -- alles aus diesem Block ist zurückgerollt
end $$;
revoke all on function public.my_client_save(jsonb) from public, anon;
grant execute on function public.my_client_save(jsonb) to authenticated;

create or replace function public.my_client_forget(p_field text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c0 public.clients; c1 public.clients; r jsonb;
begin
  select * into c0 from public.clients where profile_id = auth.uid();
  r := public.my_client_forget_t118(p_field);
  if c0.id is not null and public.razom_client_addr_ok(c0) then
    select * into c1 from public.clients where id = c0.id;
    if not public.razom_client_addr_ok(c1) and public.razom_addr_needed(c0.id) then raise exception 'addr_needed' using errcode = 'RZ119'; end if;
  end if;
  return r;
exception when sqlstate 'RZ119' then return jsonb_build_object('ok', false, 'reason', 'addr_needed');
end $$;
revoke all on function public.my_client_forget(text) from public, anon;
grant execute on function public.my_client_forget(text) to authenticated;

-- ---------- 3. Wann wurde gefragt? ----------
create table if not exists public.client_address_requests (
  client_id uuid primary key references public.clients(id) on delete cascade,
  order_id text not null default '',
  asked integer not null default 0,          -- automatische Nachfragen (höchstens 3)
  last_at timestamptz,                       -- letzte Nachfrage, automatisch oder durch den Admin
  done_at timestamptz,                       -- Anschrift ist da
  told_at timestamptz,                       -- Admin darüber informiert
  created_at timestamptz not null default now()
);
alter table public.client_address_requests enable row level security;
drop policy if exists "client_address_requests admin read" on public.client_address_requests;
create policy "client_address_requests admin read" on public.client_address_requests for select to authenticated using (public.razom_is_admin());
revoke all on public.client_address_requests from anon, authenticated;
grant select on public.client_address_requests to authenticated;
grant all on public.client_address_requests to service_role;

create or replace function public.clients_t119_addr_done() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null then
    delete from public.client_address_requests where client_id = new.id;
  elsif public.razom_client_addr_ok(new) and not public.razom_client_addr_ok(old) then
    update public.client_address_requests set done_at = now(), told_at = null where client_id = new.id and done_at is null;
  end if;
  return null;
end $$;
revoke all on function public.clients_t119_addr_done() from public, anon, authenticated;
drop trigger if exists clients_t119_addr_done on public.clients;
create trigger clients_t119_addr_done after update on public.clients for each row execute function public.clients_t119_addr_done();

-- Wen fragt der Bot jetzt? Nur Anfragen ab Einführung (alte Kunden bekommen keine unerwartete Nachricht; dort fragt der Admin per Knopf)
create or replace function public.razom_addr_due() returns table (client_id uuid, order_id text)
  language sql stable security definer set search_path = public as $$
  select distinct on (c.id) c.id, o.id::text
    from public.orders o
    join public.clients c on c.profile_id::text = o.client_id::text
    left join public.client_address_requests q on q.client_id = c.id
   where o.created_at >= greatest(timestamptz '2026-12-24 00:00+01', now() - interval '90 days') and o.status in ('angenommen', 'abgeschlossen', 'bezahlt')
     and public.razom_t87_amount(to_jsonb(o)) >= 250
     and not exists (select 1 from public.client_doc_requests r where r.order_id = o.id::text and r.kind in ('rechnung', 'quittung') and r.status = 'erledigt')
     and not c.is_blocked and c.erased_at is null and not public.razom_client_addr_ok(c)
     and (q.client_id is null or (q.done_at is not null and q.order_id <> o.id::text)
          or (q.asked < 3 and (q.last_at is null or q.last_at < now() - case when q.asked <= 1 then interval '3 days' else interval '7 days' end)))
   order by c.id, o.created_at desc limit 100;
$$;
revoke all on function public.razom_addr_due() from public, anon, authenticated;
grant execute on function public.razom_addr_due() to service_role;

-- Nachfrage vormerken, bevor sie gesendet wird (kein Doppelversand). Liefert die laufende Nummer der automatischen Nachfrage.
create or replace function public.razom_addr_mark(p_client uuid, p_order text, p_auto boolean) returns integer
  language sql security definer set search_path = public as $$
  insert into public.client_address_requests as q (client_id, order_id, asked, last_at) values (p_client, coalesce(p_order, ''), case when p_auto then 1 else 0 end, now())
  on conflict (client_id) do update set order_id = excluded.order_id, last_at = now(), told_at = null, done_at = null,
    asked = case when q.done_at is not null then excluded.asked else q.asked + excluded.asked end
  returning asked;
$$;
revoke all on function public.razom_addr_mark(uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.razom_addr_mark(uuid, text, boolean) to service_role;

-- ---------- 4. Anschrift über den persönlichen Link (Signatur und Ablauf prüft die Edge Function) ----------
-- Gibt nie gespeicherte Daten zurück und überschreibt eine vorhandene Anschrift nicht.
create or replace function public.razom_addr_from_link(p_client uuid, p jsonb default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; gap text;
        s text := left(regexp_replace(btrim(coalesce(p ->> 'street', '')), '[<>]', '', 'g'), 120);
        h text := left(regexp_replace(btrim(coalesce(p ->> 'house_number', '')), '[<>]', '', 'g'), 12);
        z text := btrim(coalesce(p ->> 'postal_code', ''));
        o text := left(regexp_replace(btrim(coalesce(p ->> 'city', '')), '[<>]', '', 'g'), 80);
begin
  select * into c from public.clients where id = p_client for update;
  if not found or c.erased_at is not null or c.is_blocked then return jsonb_build_object('ok', false, 'reason', 'link'); end if;
  if public.razom_client_addr_ok(c) then return jsonb_build_object('ok', true, 'have', true); end if;
  if p is null then return jsonb_build_object('ok', true, 'have', false); end if;
  gap := case when char_length(s) < 2 then 'street' when h !~ '[0-9]' then 'house_number' when z !~ '^[0-9]{5}$' or z = '00000' then 'postal_code' when char_length(o) < 2 then 'city' else '' end;
  if gap <> '' then return jsonb_build_object('ok', false, 'reason', gap); end if;
  if c.needs_invoice then
    update public.clients set billing_street = s, billing_house_number = h, billing_zip = z, billing_city = o where id = c.id;
  else
    update public.clients set street = s, house_number = h, postal_code = z, city = o where id = c.id;
  end if;
  return jsonb_build_object('ok', true, 'have', true, 'saved', true);
end $$;
revoke all on function public.razom_addr_from_link(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.razom_addr_from_link(uuid, jsonb) to service_role;

-- Prüfen:
--   select * from public.razom_addr_due();
--   select * from public.client_address_requests order by last_at desc limit 20;
