-- RAZOM · Teil 99: Öffentliche Anfrage auf der Website ohne Registrierung (razomhilfe.de/#anfrage).
-- Ablauf: Browser → Edge Function telegram-bot?web=request → RPC razom_web_request (nur service_role) → orders (client_id leer).
-- anon erhält KEINE Rechte auf orders oder auf die RPC. Der Spamschutz liegt hier in der Datenbank:
--   je IP (gehasht) 5/Stunde und 10/Tag, je Telefonnummer 3/Tag, insgesamt 60/Stunde. Zähler: rate_limits (Löschung nach 1 Tag).
-- Aufbewahrung: nicht beauftragte Web-Anfragen (offen/storniert, ohne Kundenkonto) werden nach 180 Tagen gelöscht.

alter table public.orders add column if not exists web_request boolean not null default false;
alter table public.orders add column if not exists web_consent_at timestamptz;          -- Einwilligung Art. 6 Abs. 1 lit. a DSGVO
alter table public.orders add column if not exists web_consent_version text;
alter table public.orders add column if not exists contact_phone text;
create index if not exists orders_web_request_idx on public.orders (created_at) where web_request;

-- Anfrage ohne Konto und ohne Wunschtermin: diese Spalten dürfen leer sein
do $$
declare c text;
begin
  foreach c in array array['client_id', 'order_date', 'event_time', 'client_email'] loop
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'orders' and column_name = c and is_nullable = 'NO') then
      execute format('alter table public.orders alter column %I drop not null', c);
    end if;
  end loop;
end $$;

create or replace function public.razom_web_request(p jsonb, p_ip_hash text default '')
  returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id text := lower(coalesce(p ->> 'id', ''));
  v_name text := left(btrim(regexp_replace(coalesce(p ->> 'name', ''), '[[:cntrl:]]+', ' ', 'g')), 120);
  v_phone text := coalesce(p ->> 'phone', '');
  v_desc text := left(btrim(coalesce(p ->> 'description', '')), 1200);
  v_lang text := coalesce(p ->> 'language', '');
  v_date date;
  r jsonb; cols text;
begin
  if v_id !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('ok', false, 'reason', 'id'); end if;
  if length(v_name) < 2 or v_name ~* '(https?:|www\.|@)' then return jsonb_build_object('ok', false, 'reason', 'name'); end if;
  if v_phone !~ '^\+[1-9][0-9]{7,14}$' then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;
  if length(v_desc) < 10 then return jsonb_build_object('ok', false, 'reason', 'description'); end if;
  if v_lang not in ('Ukrainisch', 'Russisch') then return jsonb_build_object('ok', false, 'reason', 'language'); end if;
  if (p -> 'consent') is distinct from 'true'::jsonb then return jsonb_build_object('ok', false, 'reason', 'consent'); end if;
  if coalesce(p ->> 'date', '') <> '' then
    begin v_date := (p ->> 'date')::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'date'); end;
    if v_date < (now() at time zone 'Europe/Berlin')::date or v_date > current_date + 730 then return jsonb_build_object('ok', false, 'reason', 'date'); end if;
  end if;

  -- gleiche ID erneut (Doppeltipp, Netz-Wiederholung): kein zweiter Auftrag
  if exists (select 1 from public.orders where id::text = v_id) then return jsonb_build_object('ok', true, 'duplicate', true); end if;

  if coalesce(p_ip_hash, '') <> '' and (not public.razom_rate_hit('web:ip:h:' || p_ip_hash, 5, 3600) or not public.razom_rate_hit('web:ip:d:' || p_ip_hash, 10, 86400)) then
    return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'ip');
  end if;
  if not public.razom_rate_hit('web:tel:' || md5('razom-web:' || v_phone), 3, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'phone'); end if;
  if not public.razom_rate_hit('web:all', 60, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'all'); end if;

  r := jsonb_build_object(
    'id', v_id, 'created_at', now(), 'status', 'offen', 'client_name', v_name, 'contact_phone', v_phone, 'language', v_lang,
    'description', v_desc, 'event_address', 'Nach Absprache (persönlich)', 'order_date', v_date, 'service_type', 'oral_onsite',
    'privacy_strict', true, 'web_request', true, 'web_consent_at', now(), 'web_consent_version', left(coalesce(p ->> 'consent_version', ''), 20),
    'health_consent_at', case when (p -> 'health') = 'true'::jsonb then now() end,
    'estimate_breakdown', jsonb_build_object('src', 'l67', 'pending', true, 'kind', 'unklar', 'web', true, 'items', '[]'::jsonb, 'min', 20, 'at', now()));
  -- nur vorhandene Spalten; Typen (uuid/text, date/text) übernimmt jsonb_populate_record
  select string_agg(quote_ident(column_name), ', ') into cols from information_schema.columns
    where table_schema = 'public' and table_name = 'orders' and r ? column_name;
  execute format('insert into public.orders (%1$s) select %1$s from jsonb_populate_record(null::public.orders, $1)', cols) using r;
  return jsonb_build_object('ok', true, 'id', v_id);
exception when unique_violation then return jsonb_build_object('ok', true, 'duplicate', true);
end $$;
revoke all on function public.razom_web_request(jsonb, text) from public, anon, authenticated;
grant execute on function public.razom_web_request(jsonb, text) to service_role;

create or replace function public.razom_web_request_cleanup()
  returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  delete from public.orders where web_request and client_id is null and status in ('offen', 'storniert') and created_at < now() - interval '180 days';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.razom_web_request_cleanup() from public, anon, authenticated;
grant execute on function public.razom_web_request_cleanup() to service_role;
