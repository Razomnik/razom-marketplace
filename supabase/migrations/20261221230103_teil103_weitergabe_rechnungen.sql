-- =====================================================================================
-- RAZOM · Teil 103: Anfrage an Kollegen weitergeben, Anschrift erst ab 250 € Pflicht, alle Belege des Kunden
--   1) order_handovers: Nachweis der Weitergabe eines Auftrags an eine Kollegin / einen Kollegen.
--      Die weitergeleitete Nachricht enthält keine Kundendaten; Name, Telefon und Adresse gibt der Bot erst heraus,
--      wenn die Vertraulichkeit bestätigt (terms_at) UND die Weitergabe vom Admin freigegeben ist (decided_at).
--   2) my_client_save / crm_client_billing: „Rechnung nötig“ geht ohne Anschrift (Kleinbetragsrechnung, § 33 UStDV);
--      wird die Anschrift angefangen, muss sie vollständig sein. Ab 250 € prüft weiterhin my_doc_request.
--   3) my_doc_requests: alle Belege (nicht nur 12 Monate). crm_doc_add: Admin legt einen Beleg ohne Kundenwunsch ab.
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================

-- ---------- 1. Weitergabe an Kollegen ----------
create table if not exists public.order_handovers (
  id           uuid primary key default gen_random_uuid(),   -- zugleich Schlüssel im Link t.me/<bot>?start=job_<id>
  order_id     text not null,
  status       text not null default 'offen' check (status in ('offen', 'angefragt', 'freigegeben')),
  taker_tg_id  bigint,
  taker_name   text not null default '' check (char_length(taker_name) <= 160),
  terms_at     timestamptz,
  declined_ids bigint[] not null default '{}',
  decided_at   timestamptz,
  decided_by   uuid,
  created_at   timestamptz not null default now()
);
create unique index if not exists order_handovers_live on public.order_handovers (order_id) where status <> 'freigegeben';
create index if not exists order_handovers_created on public.order_handovers (created_at);
alter table public.order_handovers enable row level security;
drop policy if exists order_handovers_admin on public.order_handovers;
create policy order_handovers_admin on public.order_handovers for select to authenticated using (public.razom_is_admin());
revoke all on public.order_handovers from anon, authenticated;
grant select on public.order_handovers to authenticated;
grant all on public.order_handovers to service_role;
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-handover-cleanup', '40 3 * * *', $job$ delete from public.order_handovers where created_at < now() - interval '180 days'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 103: Zeitplan nicht angelegt (%).', sqlerrm; end $$;

-- ---------- 2. Rechnungsanschrift freiwillig ----------
-- '' = in Ordnung (leer oder vollständig), sonst der Name des fehlenden Feldes
create or replace function public.razom_t103_billing_gap(bs text, bh text, bz text, bc text) returns text
  language sql immutable as $$
  select case when bs = '' and bh = '' and bz = '' and bc = '' then ''
              when char_length(bs) < 2 then 'billing_street'
              when bh !~ '[0-9]' then 'billing_house_number'
              when bz = '' then 'billing_zip'
              when char_length(bc) < 2 then 'billing_city'
              else '' end;
$$;
revoke all on function public.razom_t103_billing_gap(text, text, text, text) from public, anon;

create or replace function public.my_client_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; bd date; em text := lower(trim(coalesce(p->>'email', ''))); rem text[];
        ni boolean; bs text; bh text; bz text; bc text;
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  select * into c from public.clients where profile_id = auth.uid();
  if not found then return jsonb_build_object('ok', false, 'reason', 'no_card'); end if;
  if p ? 'email' and em <> '' and em !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' then return jsonb_build_object('ok', false, 'reason', 'email'); end if;
  if coalesce(p->>'birth_date', '') <> '' then
    begin bd := (p->>'birth_date')::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end;
    if bd < date '1900-01-01' or bd > current_date then return jsonb_build_object('ok', false, 'reason', 'birth_date'); end if;
    if c.birth_date is not null and c.birth_date <> bd then return jsonb_build_object('ok', false, 'reason', 'birth_locked'); end if;
  end if;
  if p ? 'reminder_defaults' then
    select coalesce(array_agg(x), '{}') into rem from jsonb_array_elements_text(p->'reminder_defaults') x where x in ('1w', '24h', '2h', '1h');
  end if;
  -- Rechnungsanschrift (Teil 86)
  ni := case when p ? 'needs_invoice' then coalesce((p->>'needs_invoice')::boolean, false) else c.needs_invoice end;
  bs := case when p ? 'billing_street' then left(regexp_replace(btrim(p->>'billing_street'), '[<>]', '', 'g'), 120) else c.billing_street end;
  bh := case when p ? 'billing_house_number' then left(regexp_replace(btrim(p->>'billing_house_number'), '[<>]', '', 'g'), 12) else c.billing_house_number end;
  bz := case when p ? 'billing_zip' then left(regexp_replace(coalesce(p->>'billing_zip', ''), '\D', '', 'g'), 5) else c.billing_zip end;
  bc := case when p ? 'billing_city' then left(regexp_replace(btrim(p->>'billing_city'), '[<>]', '', 'g'), 80) else c.billing_city end;
  if bz <> '' and (bz !~ '^[0-9]{5}$' or bz = '00000') then return jsonb_build_object('ok', false, 'reason', 'billing_zip'); end if;
  if ni and public.razom_t103_billing_gap(bs, bh, bz, bc) <> '' then   -- Teil 103: leer ist erlaubt, halb ausgefüllt nicht
    return jsonb_build_object('ok', false, 'reason', public.razom_t103_billing_gap(bs, bh, bz, bc));
  end if;
  update public.clients set
         email = case when p ? 'email' then em else email end,
         birth_date = coalesce(birth_date, bd),
         extra_contacts = case when p ? 'extra_contacts' then left(regexp_replace(trim(p->>'extra_contacts'), '[<>]', '', 'g'), 300) else extra_contacts end,
         street = case when p ? 'street' then left(trim(p->>'street'), 160) else street end,
         house_number = case when p ? 'house_number' then left(trim(p->>'house_number'), 20) else house_number end,
         postal_code = case when p ? 'postal_code' then left(trim(p->>'postal_code'), 10) else postal_code end,
         city = case when p ? 'city' then left(trim(p->>'city'), 80) else city end,
         needs_invoice = ni, billing_street = bs, billing_house_number = bh, billing_zip = bz, billing_city = bc
   where id = c.id;                                                                    -- Trigger überträgt ins Profil
  if rem is not null then update public.profiles set reminder_defaults = rem where id = auth.uid(); end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.my_client_save(jsonb) from public, anon;
grant execute on function public.my_client_save(jsonb) to authenticated;

create or replace function public.crm_client_billing(p_client uuid, p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare ni boolean := coalesce((p->>'needs_invoice')::boolean, false);
        bs text := left(regexp_replace(btrim(coalesce(p->>'billing_street', '')), '[<>]', '', 'g'), 120);
        bh text := left(regexp_replace(btrim(coalesce(p->>'billing_house_number', '')), '[<>]', '', 'g'), 12);
        bz text := left(regexp_replace(coalesce(p->>'billing_zip', ''), '\D', '', 'g'), 5);
        bc text := left(regexp_replace(btrim(coalesce(p->>'billing_city', '')), '[<>]', '', 'g'), 80);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if bz <> '' and (bz !~ '^[0-9]{5}$' or bz = '00000') then return jsonb_build_object('ok', false, 'reason', 'billing_zip'); end if;
  if ni and public.razom_t103_billing_gap(bs, bh, bz, bc) <> '' then   -- Teil 103: leer ist erlaubt, halb ausgefüllt nicht
    return jsonb_build_object('ok', false, 'reason', public.razom_t103_billing_gap(bs, bh, bz, bc));
  end if;
  update public.clients set needs_invoice = ni, billing_street = bs, billing_house_number = bh, billing_zip = bz, billing_city = bc
   where id = p_client;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.crm_client_billing(uuid, jsonb) from public, anon;
grant execute on function public.crm_client_billing(uuid, jsonb) to authenticated;

-- ---------- 3. Belege ----------
create or replace function public.my_doc_requests() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'order_id', r.order_id, 'period', r.period, 'note', r.note,
           'status', r.status, 'admin_note', r.admin_note, 'file_path', r.file_path, 'file_name', r.file_name,
           'created_at', r.created_at, 'done_at', r.done_at) order by r.created_at desc), '[]'::jsonb)
    from public.client_doc_requests r
    join public.clients c on c.id = r.client_id
   where c.profile_id = auth.uid();
$$;
revoke all on function public.my_doc_requests() from public, anon;
grant execute on function public.my_doc_requests() to authenticated;

-- Admin: Beleg ohne Kundenwunsch anlegen; danach lädt die App die Datei hoch und setzt crm_doc_request_set auf „erledigt“.
-- Gibt es zur selben Anfrage und Art schon einen offenen Wunsch, wird dieser erfüllt.
create or replace function public.crm_doc_add(p_client uuid, p_kind text, p_order text default null, p_period text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c public.clients; rid uuid; ord text := nullif(trim(coalesce(p_order, '')), ''); per text := left(trim(coalesce(p_period, '')), 60);
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select * into c from public.clients where id = p_client;
  if not found then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  if coalesce(p_kind, '') not in ('rechnung', 'quittung', 'zahlung') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  if ord is null and per = '' then return jsonb_build_object('ok', false, 'reason', 'what'); end if;
  if ord is not null and not exists (select 1 from public.orders o where o.id::text = ord and o.client_id::text = c.profile_id::text) then
    return jsonb_build_object('ok', false, 'reason', 'order');
  end if;
  select id into rid from public.client_doc_requests
   where client_id = c.id and kind = p_kind and status = 'offen' and order_id is not distinct from ord and (ord is not null or period = per)
   order by created_at limit 1;
  if rid is null then
    insert into public.client_doc_requests (client_id, profile_id, kind, order_id, period)
    values (c.id, c.profile_id, p_kind, ord, case when ord is null then per else '' end) returning id into rid;
  end if;
  return jsonb_build_object('ok', true, 'id', rid);
end $$;
revoke all on function public.crm_doc_add(uuid, text, text, text) from public, anon;
grant execute on function public.crm_doc_add(uuid, text, text, text) to authenticated;
