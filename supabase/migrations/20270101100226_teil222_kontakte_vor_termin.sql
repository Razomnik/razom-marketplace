-- RAZOM · Teil 222: Telefon und E-Mail erst kurz vor dem Termin, „Inkognito“
--   1. platform_settings.contact_reveal_hours (Start 3): so viele Stunden vor Beginn werden die Kontakte sichtbar.
--   2. profiles.contact_incognito: der andere sieht Telefon und E-Mail auch dann nicht.
--   3. order_contacts: Kontakte des Kunden liegen getrennt vom Auftrag, sobald ein anderer als der Betreiber ihn lesen kann
--      (wie order_codes, Teil 187). Ohne Kundenkonto (Website-Anfrage) bleibt alles wie bisher: dort gibt es keinen Chat.
--   4. razom_order_contacts(): was der Angemeldete sehen darf. Ob es so weit ist, entscheidet nur der Server.
-- Vorhandene Angaben werden verschoben, nichts geht verloren. Mehrfach ausführbar.
alter table public.platform_settings add column if not exists contact_reveal_hours integer not null default 3;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'platform_settings_contact_reveal_ck') then
    alter table public.platform_settings add constraint platform_settings_contact_reveal_ck check (contact_reveal_hours between 0 and 168);
  end if;
end $$;
alter table public.profiles add column if not exists contact_incognito boolean not null default false;
comment on column public.platform_settings.contact_reveal_hours is 'Teil 222: Stunden vor Terminbeginn, ab denen Kunde und Dolmetscher Telefon und E-Mail sehen';
comment on column public.profiles.contact_incognito is 'Teil 222: Telefon und E-Mail werden der anderen Seite nie gezeigt';

create table if not exists public.order_contacts (
  order_id   text primary key,
  phone      text not null default '',
  email      text not null default '',
  telegram   text not null default '',
  updated_at timestamptz not null default now()
);
alter table public.order_contacts enable row level security;   -- ohne Politik: nur über die Funktionen unten
revoke all on public.order_contacts from public, anon, authenticated;
grant select, insert, update, delete on public.order_contacts to service_role;

-- Betreiber = Standard-Konto oder Admin: arbeitet mit den Kontakten wie bisher
create or replace function public.razom_contact_own(p_tid text) returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce(p_tid, '') = '' or p_tid = coalesce(public.razom_default_tr(), '') or exists (select 1 from public.profiles p where p.id::text = p_tid and p.role = 'admin');
$$;
revoke all on function public.razom_contact_own(text) from public, anon, authenticated;

-- Liest den Auftrag (RLS) jemand außer Kunde und Betreiber?
create or replace function public.razom_contact_hidden(j jsonb) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare k text; t text;
begin
  if coalesce(j ->> 'client_id', '') = '' or coalesce((j ->> 'is_volunteer')::boolean, false) then return false; end if;   -- Ehrenamt (Teil 98) ruht, unverändert
  if j ->> 'translator_id' is distinct from j ->> 'client_id' and not public.razom_contact_own(j ->> 'translator_id') then return true; end if;
  foreach k in array array['assigned_translators', 'dispatched_to_ids'] loop
    if jsonb_typeof(j -> k) = 'array' then
      for t in select case when jsonb_typeof(value) = 'string' then value #>> '{}' else coalesce(value ->> 'translator_id', value ->> 'translatorId', value ->> 'id', '?') end from jsonb_array_elements(j -> k) loop
        if not public.razom_contact_own(t) then return true; end if;
      end loop;
    end if;
  end loop;
  return false;
end $$;
revoke all on function public.razom_contact_hidden(jsonb) from public, anon, authenticated;

-- Momentaufnahme des Dolmetschers (Angebot, Auftrag) ohne Telefon und E-Mail; Name, Preis und Rechnungsangaben bleiben
create or replace function public.razom_snap_clean(p text) returns text
  language plpgsql immutable set search_path = public as $$
declare j jsonb;
begin
  if coalesce(p, '') = '' then return p; end if;
  j := p::jsonb;
  if jsonb_typeof(j) <> 'object' or not (j ?| array['phone', 'email']) then return p; end if;
  return (j - 'phone' - 'email')::text;
exception when others then return p;
end $$;
revoke all on function public.razom_snap_clean(text) from public, anon, authenticated;

create or replace function public.orders_zz222_contacts() returns trigger
  language plpgsql security definer set search_path = public as $$
declare me text := auth.uid()::text; priv boolean; p text; e text; g text; c public.order_contacts;
begin
  if tg_op = 'DELETE' then delete from public.order_contacts where order_id = old.id::text; return null; end if;
  if not public.razom_contact_own(new.translator_id::text) then new.translator_data := public.razom_snap_clean(new.translator_data); end if;
  -- Konto des Kunden gelöscht (Art. 17 DSGVO): auch die getrennte Kopie
  if tg_op = 'UPDATE' and coalesce(old.client_name, '') <> '' and coalesce(new.client_name, '') = '' then
    delete from public.order_contacts where order_id = new.id::text; return new;
  end if;
  if public.razom_contact_hidden(to_jsonb(new)) then
    priv := tg_op = 'INSERT' or me is null or me = new.client_id::text or public.razom_trusted() or public.razom_is_admin();
    if priv then p := new.contact_phone; e := new.client_email; g := new.contact_telegram;
    else p := old.contact_phone; e := old.client_email; g := old.contact_telegram; end if;   -- der Dolmetscher ändert sie nicht
    if coalesce(p, '') || coalesce(e, '') || coalesce(g, '') <> '' then
      insert into public.order_contacts (order_id, phone, email, telegram) values (new.id::text, coalesce(p, ''), coalesce(e, ''), coalesce(g, ''))
      on conflict (order_id) do update set phone = coalesce(nullif(excluded.phone, ''), order_contacts.phone), email = coalesce(nullif(excluded.email, ''), order_contacts.email),
        telegram = coalesce(nullif(excluded.telegram, ''), order_contacts.telegram), updated_at = now();
    end if;
    new.contact_phone := null; new.client_email := null; new.contact_telegram := null;
  elsif tg_op = 'UPDATE' then
    delete from public.order_contacts where order_id = new.id::text returning * into c;
    if c.order_id is not null then
      new.contact_phone := coalesce(nullif(new.contact_phone, ''), nullif(c.phone, '')); new.client_email := coalesce(nullif(new.client_email, ''), nullif(c.email, ''));
      new.contact_telegram := coalesce(nullif(new.contact_telegram, ''), nullif(c.telegram, ''));
    end if;
  end if;
  return new;
end $$;
revoke all on function public.orders_zz222_contacts() from public, anon, authenticated;
drop trigger if exists orders_zz222_contacts on public.orders;
create trigger orders_zz222_contacts before insert or update on public.orders for each row execute function public.orders_zz222_contacts();
drop trigger if exists orders_zz222_contacts_del on public.orders;
create trigger orders_zz222_contacts_del after delete on public.orders for each row execute function public.orders_zz222_contacts();

-- Angebote liest der Kunde schon vor der Bestätigung: dort steht die Telefonnummer nie
create or replace function public.offers_zz222_contacts() returns trigger
  language plpgsql security definer set search_path = public as $$
declare v jsonb := to_jsonb(new) -> 'translator_data'; x text;
begin
  if v is null or jsonb_typeof(v) not in ('string', 'object') then return new; end if;
  x := public.razom_snap_clean(case when jsonb_typeof(v) = 'string' then v #>> '{}' else v::text end);
  return jsonb_populate_record(new, jsonb_build_object('translator_data', case when jsonb_typeof(v) = 'string' then to_jsonb(x) else x::jsonb end));
end $$;
revoke all on function public.offers_zz222_contacts() from public, anon, authenticated;
drop trigger if exists offers_zz222_contacts on public.offers;
create trigger offers_zz222_contacts before insert or update on public.offers for each row execute function public.offers_zz222_contacts();

-- ---------- Ab wann ----------
create or replace function public.razom_contact_hours() returns integer
  language sql stable security definer set search_path = public as $$ select coalesce((select contact_reveal_hours from public.platform_settings limit 1), 3) $$;
revoke all on function public.razom_contact_hours() from public, anon, authenticated;

-- Zeitpunkt der Freigabe (deutsche Zeit). Ohne Uhrzeit zählt der Beginn des Tages, ohne Datum gibt es keinen.
create or replace function public.razom_contact_from(j jsonb) returns timestamptz
  language plpgsql stable security definer set search_path = public as $$
declare d text := left(coalesce(j ->> 'order_date', ''), 10); h text := left(coalesce(j ->> 'event_time', ''), 5);
begin
  if d !~ '^\d{4}-\d{2}-\d{2}$' then return null; end if;
  if h !~ '^\d{2}:\d{2}$' then h := '00:00'; end if;
  return ((d || ' ' || h)::timestamp at time zone 'Europe/Berlin') - make_interval(hours => public.razom_contact_hours());
exception when others then return null;
end $$;
revoke all on function public.razom_contact_from(jsonb) from public, anon, authenticated;

-- open | wait (noch nicht so weit) | chat (nur Chat: Inkognito oder kein Termin) | pay (erst nach der Zahlung) | none
create or replace function public.razom_contact_state(j jsonb) returns text
  language plpgsql stable security definer set search_path = public as $$
declare f timestamptz; m jsonb;
begin
  if coalesce(j ->> 'status', '') not in ('angenommen', 'abgeschlossen', 'bezahlt') or coalesce(j ->> 'translator_id', '') = '' then return 'none'; end if;
  if exists (select 1 from public.profiles p where p.id::text in (j ->> 'client_id', j ->> 'translator_id') and (p.contact_incognito or p.erased_at is not null)) then return 'chat'; end if;
  f := public.razom_contact_from(j);
  if f is null then return 'chat'; end if;
  if now() < f then return 'wait'; end if;
  -- Zahlungsschutz nur, wenn es die Online-Zahlung gibt (wie needsPayment in der App)
  select to_jsonb(s) -> 'payment_methods' into m from public.platform_settings s limit 1;
  if (jsonb_typeof(m) is distinct from 'array' or m ? 'stripe') and not public.razom_order_unlocked(j ->> 'id') then return 'pay'; end if;
  return 'open';
end $$;
revoke all on function public.razom_contact_state(jsonb) from public, anon, authenticated;

-- items: Auftrag → { state, from, phone, email, telegram } – die Kontakte des Gegenübers, nur bei state = open.
-- Der Kunde erhält seine eigenen Angaben unter „own“, der Admin alles unter „own“ (er vermittelt).
create or replace function public.razom_order_contacts() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare me text := auth.uid()::text; adm boolean := public.razom_is_admin(); r record; x jsonb; st text; tr record; res jsonb := '{}'; mine jsonb;
begin
  if me is null then return jsonb_build_object('hours', public.razom_contact_hours(), 'items', res); end if;
  for r in select to_jsonb(o) - 'source_doc_base64' - 'translated_doc_base64' as j, c.order_id is not null as has, c.phone, c.email, c.telegram
             from public.orders o left join public.order_contacts c on c.order_id = o.id::text
            where (adm and c.order_id is not null) or o.client_id::text = me or o.translator_id::text = me loop
    if not public.razom_contact_hidden(r.j) then continue; end if;
    st := public.razom_contact_state(r.j);
    x := jsonb_build_object('state', st, 'from', public.razom_contact_from(r.j));
    mine := jsonb_build_object('phone', coalesce(r.phone, ''), 'email', coalesce(r.email, ''), 'telegram', coalesce(r.telegram, ''));
    if adm or r.j ->> 'client_id' = me then x := x || jsonb_build_object('own', mine); end if;
    if st = 'open' then
      if r.j ->> 'translator_id' = me then x := x || mine;
      elsif r.j ->> 'client_id' = me then
        select coalesce(p.phone, '') as phone, coalesce(p.email, '') as email into tr from public.profiles p where p.id::text = r.j ->> 'translator_id';
        x := x || jsonb_build_object('phone', coalesce(tr.phone, ''), 'email', case when coalesce(tr.email, '') ~* '\.invalid$' then '' else coalesce(tr.email, '') end);
      end if;
      if x ->> 'email' ~* '\.invalid$' then x := x || '{"email": ""}'; end if;
    end if;
    res := res || jsonb_build_object(r.j ->> 'id', x);
  end loop;
  return jsonb_build_object('hours', public.razom_contact_hours(), 'items', res);
end $$;
revoke all on function public.razom_order_contacts() from public, anon;
grant execute on function public.razom_order_contacts() to authenticated;

-- ---------- Funktionen der Verwaltung: Kontakt auch aus der getrennten Ablage ----------
create or replace function public.razom_order_phone(p_order text, p_phone text) returns text
  language sql stable security definer set search_path = public as $$
  select coalesce(nullif(p_phone, ''), (select nullif(c.phone, '') from public.order_contacts c where c.order_id = p_order), '') $$;
revoke all on function public.razom_order_phone(text, text) from public, anon, authenticated;

do $$
declare f record; d text; n text;
begin
  for f in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where s.nspname = 'public' and p.proname in ('razom_day_plan', 'crm_appsheet_queue', 'razom_my_data_export_t82', 'razom_admin_backup_t82') loop
    d := pg_get_functiondef(f.oid); n := d;
    if position('Teil 222' in d) > 0 then continue; end if;
    if f.proname = 'razom_day_plan' then n := replace(d, 'coalesce(o.contact_phone, '''')', 'public.razom_order_phone(o.id::text, o.contact_phone) /* Teil 222 */');
    elsif f.proname = 'crm_appsheet_queue' then n := replace(d, '''contact_phone'', o.contact_phone', '''contact_phone'', public.razom_order_phone(o.id::text, o.contact_phone) /* Teil 222 */');
    elsif f.proname = 'razom_my_data_export_t82' then
      n := replace(d, 'msgs := public.razom_rows(''messages''', 'ords := (select coalesce(jsonb_agg(case when k.order_id is null then v else v || jsonb_build_object(''contact_phone'', k.phone, ''client_email'', k.email, ''contact_telegram'', k.telegram) end), ''[]''::jsonb)'
        || ' from jsonb_array_elements(coalesce(ords, ''[]''::jsonb)) v left join public.order_contacts k on k.order_id = v ->> ''id'');   -- Teil 222' || E'\n  msgs := public.razom_rows(''messages''');
    else n := replace(d, '''saved_addresses'', public.razom_rows', '''order_contacts'', public.razom_rows(''order_contacts'', ''true'', ''''), /* Teil 222 */' || E'\n    ''saved_addresses'', public.razom_rows'); end if;
    if n = d then raise exception 'Teil 222: % unerwartet', f.proname; end if;
    execute n;
  end loop;
end $$;

-- ---------- Bestand ----------
do $$ begin
  perform set_config('razom.trusted', '1', true); perform set_config('razom.sync', '1', true);
  update public.orders o set contact_phone = contact_phone
   where o.client_id is not null and (coalesce(o.contact_phone, '') || coalesce(o.client_email, '') || coalesce(o.contact_telegram, '') <> '' or coalesce(o.translator_data, '') <> '')
     and public.razom_contact_hidden(to_jsonb(o));
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'offers' and column_name = 'translator_data') then
    execute $q$ update public.offers set translator_data = translator_data where translator_data::text like '%"phone"%' or translator_data::text like '%"email"%' $q$;
  end if;
  perform set_config('razom.trusted', '', true); perform set_config('razom.sync', '', true);
end $$;

notify pgrst, 'reload schema';
