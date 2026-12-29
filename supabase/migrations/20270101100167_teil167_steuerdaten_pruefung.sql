-- =====================================================================================
-- RAZOM · Teil 167: Angaben und Nachweise der Dolmetscher prüfen (PStTG / DAC7, DSGVO, AO, UStG)
--   - translator_tax_data: Pflichtangaben nach §§ 14, 17 PStTG. Nur Inhaber und Admin, Schreiben nur über razom_tax_set.
--   - translator_tax_log: Anforderung, Erinnerungen, Maßnahmen mit Zeitpunkt (§ 24 Abs. 1 Nr. 5 PStTG).
--   - razom_compliance_eval: feste Regeln, keine KI. Ergebnis ist ein Vorschlag; sperren, einbehalten, löschen tut nur der Admin.
--   - razom_payout_held: release-payout überweist nicht, solange der Admin Auszahlungen einbehält.
-- Rechtsstand 29.12.2026:
--   § 23 PStTG: nach der Anforderung ZWEI Erinnerungen, Maßnahme nach Ablauf von 60 Tagen (ab Tag 61) und spätestens am 180. Tag nach der ersten Anforderung;
--     sie endet, sobald die Angaben da sind. § 24 Abs. 3: 10 Jahre ab Ende des Kalenderjahres, danach löschen.
--   § 6 Abs. 4: Steueridentifikationsnummer = W-IdNr., sonst Steuer-ID (§ 139b AO), Steuernummer nur, wenn beide fehlen.
--   § 14 Abs. 2 Nr. 3: ohne Steueridentifikationsnummer den Geburtsort. § 4 Abs. 1: der Plattformbetreiber selbst ist kein Nutzer.
--   § 4 Abs. 5 Nr. 4: die Grenze 30 Fälle / 2.000 € gilt nur für den Verkauf von Waren, nicht für Dienstleistungen.
--   Der Ausweis ist keine Pflicht aus dem PStTG, sondern eine eigene Regel von RAZOM (Teil 138), ohne Kopie.
--   Darf mehrfach laufen.
-- =====================================================================================

-- ---------- 1. Tabellen ----------
create table if not exists public.translator_tax_data (
  translator_id   uuid primary key references public.profiles (id) on delete restrict,   -- Aufbewahrungspflicht: nie nebenbei mitlöschen
  entity_type     text not null check (entity_type in ('individual', 'legal_entity')),     -- Einzelunternehmer sind natürliche Personen
  first_name      text not null default '' check (char_length(first_name) <= 80),
  last_name       text not null default '' check (char_length(last_name) <= 80),
  company_name    text not null default '' check (char_length(company_name) <= 160),
  street          text not null default '' check (char_length(street) <= 160),
  postal_code     text not null default '' check (char_length(postal_code) <= 12),
  city            text not null default '' check (char_length(city) <= 80),
  country         text not null default 'DE' check (country ~ '^[A-Z]{2}$'),
  birth_date      date,
  birth_place     text not null default '' check (char_length(birth_place) <= 80),
  tax_id_type     text not null default 'steuer_id' check (tax_id_type in ('steuer_id', 'w_idnr', 'steuernummer', 'foreign', 'none')),
  tax_id          text not null default '' check (char_length(tax_id) <= 30),
  tax_id_country  text not null default 'DE' check (tax_id_country ~ '^[A-Z]{2}$'),
  vat_id          text not null default '' check (char_length(vat_id) <= 16),
  no_vat_id       boolean not null default false,
  register_number text not null default '' check (char_length(register_number) <= 60),
  no_register     boolean not null default false,
  keep_until_year integer,                                                                  -- gesetzt, wenn das Konto gelöscht ist
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create table if not exists public.translator_tax_log (
  id            bigint generated always as identity primary key,
  translator_id uuid not null references public.profiles (id) on delete restrict,
  kind          text not null check (kind in ('data', 'request', 'reminder', 'received', 'hold', 'block', 'lift')),
  missing       text[] not null default '{}',
  created_by    uuid,
  created_at    timestamptz not null default now()
);
create index if not exists translator_tax_log_tr_idx on public.translator_tax_log (translator_id, created_at);
alter table public.translator_tax_data enable row level security;
alter table public.translator_tax_log enable row level security;
drop policy if exists translator_tax_data_read on public.translator_tax_data;
create policy translator_tax_data_read on public.translator_tax_data for select to authenticated using (translator_id = auth.uid() or public.razom_is_admin());
drop policy if exists translator_tax_log_read on public.translator_tax_log;
create policy translator_tax_log_read on public.translator_tax_log for select to authenticated using (public.razom_is_admin());
revoke all on public.translator_tax_data, public.translator_tax_log from public, anon, authenticated;
grant select on public.translator_tax_data, public.translator_tax_log to authenticated;
grant all on public.translator_tax_data, public.translator_tax_log to service_role;

-- ---------- 2. Kleine Prüfungen ----------
-- leer oder Platzhalter („-“, „n/a“, „Gelöscht …“)
create or replace function public.razom_blank(p text) returns boolean
  language sql immutable set search_path = public as $$
  select btrim(coalesce(p, '')) !~ '[[:alnum:]]' or lower(btrim(p)) ~ '^(n/?a|none|null|unknown|unbekannt|keine?|test|xxx+|gelöscht.*|gelöschter nutzer.*|deleted.*|нет|немає)$';
$$;
-- Steuer-ID (§ 139b AO): 11 Ziffern, nicht mit 0, Prüfziffer nach ISO 7064 Mod 11,10
create or replace function public.razom_steuer_id_ok(p text) returns boolean
  language plpgsql immutable set search_path = public as $$
declare v integer := 10; s integer; i integer;
begin
  if coalesce(p, '') !~ '^[1-9][0-9]{10}$' then return false; end if;
  for i in 1..10 loop
    s := (substr(p, i, 1)::integer + v) % 10; if s = 0 then s := 10; end if;
    v := (s * 2) % 11;
  end loop;
  return (11 - v) % 10 = substr(p, 11, 1)::integer;
end $$;
revoke all on function public.razom_blank(text) from public, anon, authenticated;
revoke all on function public.razom_steuer_id_ok(text) from public, anon, authenticated;

-- fehlende und unbrauchbare Felder eines Datensatzes (gleiche Regeln beim Speichern und beim Prüfen)
create or replace function public.razom_tax_fields(d public.translator_tax_data) returns jsonb
  language plpgsql stable set search_path = public as $$
declare m text[] := '{}'; b text[] := '{}'; tax_ok boolean; today date := (now() at time zone 'Europe/Berlin')::date;
begin
  if d.translator_id is null then
    return jsonb_build_object('missing', to_jsonb(array['full_name', 'address', 'date_of_birth', 'tax_id_or_steuernummer', 'ust_id_if_applicable']), 'invalid', '[]'::jsonb);
  end if;
  if d.entity_type = 'individual' then
    if d.first_name = '' or d.last_name = '' then m := m || 'full_name'::text; elsif public.razom_blank(d.first_name) or public.razom_blank(d.last_name) then b := b || 'full_name'::text; end if;
    if d.birth_date is null then m := m || 'date_of_birth'::text; elsif d.birth_date < date '1900-01-01' or d.birth_date > today - interval '14 years' then b := b || 'date_of_birth'::text; end if;
  else
    if d.company_name = '' then m := m || 'company_name'::text; elsif public.razom_blank(d.company_name) then b := b || 'company_name'::text; end if;
    if d.register_number = '' and not d.no_register then m := m || 'register_number'::text; elsif d.register_number <> '' and public.razom_blank(d.register_number) then b := b || 'register_number'::text; end if;
  end if;
  if d.street = '' or d.postal_code = '' or d.city = '' then m := m || 'address'::text;
  elsif public.razom_blank(d.street) or public.razom_blank(d.city) or d.street !~ '[0-9]' or (d.country = 'DE' and d.postal_code !~ '^[0-9]{5}$') then b := b || 'address'::text; end if;
  tax_ok := (d.tax_id_type = 'steuer_id' and d.entity_type = 'individual' and public.razom_steuer_id_ok(d.tax_id))
    or (d.tax_id_type = 'w_idnr' and d.tax_id ~ '^DE[0-9]{9}(-[0-9]{5})?$')
    or (d.tax_id_type = 'steuernummer' and length(regexp_replace(d.tax_id, '[^0-9]', '', 'g')) between 10 and 13 and d.tax_id ~ '^[0-9/ ]+$')
    or (d.tax_id_type = 'foreign' and d.tax_id_country <> 'DE' and length(d.tax_id) >= 5 and not public.razom_blank(d.tax_id));
  if d.tax_id_type = 'none' then
    if d.entity_type = 'legal_entity' then m := m || 'tax_id_or_steuernummer'::text;
    elsif d.birth_place = '' then m := m || 'birth_place'::text; elsif public.razom_blank(d.birth_place) then b := b || 'birth_place'::text; end if;
  elsif d.tax_id = '' then m := m || 'tax_id_or_steuernummer'::text;
  elsif not tax_ok then b := b || 'tax_id_or_steuernummer'::text; end if;
  if d.vat_id = '' and not d.no_vat_id then m := m || 'ust_id_if_applicable'::text;
  elsif d.vat_id <> '' and d.vat_id !~ '^(DE[0-9]{9}|(?!DE)[A-Z]{2}[A-Z0-9]{2,13})$' then b := b || 'ust_id_if_applicable'::text; end if;
  return jsonb_build_object('missing', to_jsonb(m), 'invalid', to_jsonb(b));
end $$;
revoke all on function public.razom_tax_fields(public.translator_tax_data) from public, anon, authenticated;

create or replace function public.razom_tax_text(p_code text) returns jsonb
  language sql stable set search_path = public as $$
  select case p_code
    when 'full_name' then jsonb_build_object('de', 'Vor- und Nachname wie im Ausweis', 'uk', 'ім’я та прізвище, як у документі', 'ru', 'имя и фамилия, как в документе')
    when 'company_name' then jsonb_build_object('de', 'eingetragener Name der Firma', 'uk', 'зареєстрована назва фірми', 'ru', 'зарегистрированное название фирмы')
    when 'register_number' then jsonb_build_object('de', 'Handelsregisternummer', 'uk', 'номер у торговому реєстрі (Handelsregister)', 'ru', 'номер в торговом реестре (Handelsregister)')
    when 'address' then jsonb_build_object('de', 'vollständige Anschrift (Straße, Hausnummer, PLZ, Ort)', 'uk', 'повна адреса (вулиця, будинок, індекс, місто)', 'ru', 'полный адрес (улица, дом, индекс, город)')
    when 'date_of_birth' then jsonb_build_object('de', 'Geburtsdatum', 'uk', 'дата народження', 'ru', 'дата рождения')
    when 'birth_place' then jsonb_build_object('de', 'Geburtsort (weil keine Steuer-ID vorliegt)', 'uk', 'місце народження (бо немає Steuer-ID)', 'ru', 'место рождения (так как нет Steuer-ID)')
    when 'tax_id_or_steuernummer' then jsonb_build_object('de', 'Steuer-ID (11 Ziffern) oder Wirtschafts-Identifikationsnummer', 'uk', 'Steuer-ID (11 цифр) або Wirtschafts-Identifikationsnummer', 'ru', 'Steuer-ID (11 цифр) или Wirtschafts-Identifikationsnummer')
    when 'ust_id_if_applicable' then jsonb_build_object('de', 'USt-IdNr. oder Hinweis, dass Sie keine haben', 'uk', 'USt-IdNr. або позначка, що її немає', 'ru', 'USt-IdNr. или отметка, что её нет')
    else public.razom_tier_text(p_code) end;   -- Teil 163: Ausweis, Bedingungen, Urkunde
$$;
revoke all on function public.razom_tax_text(text) from public, anon, authenticated;

-- Betreiber = Admin und sein Standard-Dolmetscherkonto
create or replace function public.razom_tax_operator(p_id uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p where p.id = p_id and p.role = 'admin')
      or exists (select 1 from public.platform_settings s where s.default_translator_id::text = p_id::text);
$$;
revoke all on function public.razom_tax_operator(uuid) from public, anon, authenticated;

-- Tätigkeit gegen Entgelt über die Plattform, je Jahr
create or replace function public.razom_tax_activity(p_id uuid) returns table (yr integer, n integer, total numeric)
  language sql stable security definer set search_path = public as $$
  select q.y, count(*)::integer, round(sum(q.amt), 2) from (
    select coalesce(substring(o.j ->> 'order_date' from '^([0-9]{4})-')::integer, extract(year from (o.j ->> 'created_at')::timestamptz at time zone 'Europe/Berlin')::integer) as y,
           coalesce(nullif(o.j ->> 'agreed_price', '')::numeric, 0) as amt
      from (select to_jsonb(x) as j from public.orders x where x.translator_id::text = p_id::text and public.razom_order_done(x.status)) o
     where not coalesce((o.j ->> 'is_volunteer')::boolean, false)) q
   where q.y is not null group by q.y;
$$;
revoke all on function public.razom_tax_activity(uuid) from public, anon, authenticated;

-- offener Vorgang: erste Anforderung nach dem letzten vollständigen Eingang, Erinnerungen, laufende Maßnahme
create or replace function public.razom_tax_case(p_id uuid) returns jsonb
  language sql stable security definer set search_path = public as $$
  with l as (select * from public.translator_tax_log where translator_id = p_id),
       a as (select coalesce(max(id), 0) as from_id from l where kind = 'received'),
       r as (select min(created_at) as at from l, a where kind = 'request' and l.id > a.from_id)
  select jsonb_build_object('requested_at', r.at,
    'day', (now() at time zone 'Europe/Berlin')::date - (r.at at time zone 'Europe/Berlin')::date,
    'reminders', (select count(*) from l, a where kind = 'reminder' and l.id > a.from_id),
    'last_at', (select max(created_at) from l, a where kind in ('request', 'reminder') and l.id > a.from_id),
    'measure', (select case when kind = 'lift' then null else kind end from l where kind in ('hold', 'block', 'lift') order by id desc limit 1)) from r;
$$;
revoke all on function public.razom_tax_case(uuid) from public, anon, authenticated;

create or replace function public.razom_payout_held(p_translator uuid) returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce(public.razom_tax_case(p_translator) ->> 'measure' = 'hold', false);
$$;
revoke all on function public.razom_payout_held(uuid) from public, anon, authenticated;
grant execute on function public.razom_payout_held(uuid) to service_role;

-- ---------- 3. Regeln ----------
create or replace function public.razom_compliance_eval(p_id uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  p jsonb; d public.translator_tax_data; c jsonb; f jsonb; miss text[]; bad text[]; extra text[] := '{}'; ask text[]; rev text[] := '{}';
  erased boolean; op boolean; sus boolean; act boolean; idc boolean; claim boolean; sworn boolean; terms boolean; held text; req timestamptz; dy integer; rem integer;
  y integer := extract(year from now() at time zone 'Europe/Berlin')::integer; mon integer := extract(month from now() at time zone 'Europe/Berlin')::integer;
  yrs jsonb; last_y integer; keep integer := 0; report boolean; refs integer; n integer;
  dipl text; work text; step text; due date; ast text; cst text; dl text; rec text; l text; msg jsonb := '{}'; summ jsonb := '{}'; nm text; s text; txt text;
begin
  select to_jsonb(x) into p from public.profiles x where x.id = p_id and x.role in ('translator', 'admin');
  if p is null then return null; end if;
  op := public.razom_tax_operator(p_id); if p ->> 'role' = 'admin' then return null; end if;
  select * into d from public.translator_tax_data where translator_id = p_id;
  erased := p ->> 'erased_at' is not null; sus := coalesce((p ->> 'suspended')::boolean, false); act := coalesce((p ->> 'is_verified')::boolean, false) and not sus;
  idc := coalesce((p ->> 'id_checked')::boolean, false); claim := coalesce((p ->> 'is_sworn')::boolean, false); sworn := public.razom_tier_sworn(p);
  terms := p ->> 'partner_terms_accepted_at' is not null;
  c := public.razom_tax_case(p_id); req := (c ->> 'requested_at')::timestamptz; dy := (c ->> 'day')::integer; rem := (c ->> 'reminders')::integer; held := c ->> 'measure';

  -- Pflichtangaben. Der Betreiber selbst ist kein Nutzer im Sinne des Gesetzes, gelöschte Konten fragt niemand mehr an.
  f := public.razom_tax_fields(d);
  select coalesce(array_agg(x), '{}') into miss from jsonb_array_elements_text(f -> 'missing') x;
  select coalesce(array_agg(x), '{}') into bad from jsonb_array_elements_text(f -> 'invalid') x;
  if op or erased then miss := '{}'; bad := '{}'; end if;
  ask := miss || bad;

  -- Tätigkeit, Meldung, Aufbewahrung
  select coalesce(jsonb_object_agg(a.yr, jsonb_build_object('orders', a.n, 'sum', a.total)), '{}'::jsonb), max(a.yr) into yrs, last_y from public.razom_tax_activity(p_id) a;
  report := not op and (yrs ? y::text or (mon = 1 and yrs ? (y - 1)::text));
  -- Aufzeichnung zur Meldung entsteht bis 31.01. des Folgejahres, die 10 Jahre zählen ab dem Ende jenes Jahres
  if d.keep_until_year is not null then keep := d.keep_until_year; elsif last_y is not null and not op then keep := last_y + 11; end if;
  select count(*) into refs from public.orders o where o.translator_id::text = p_id::text or o.client_id::text = p_id::text;
  select count(*) into n from public.invoices i where to_jsonb(i) ->> 'issuer_id' = p_id::text or to_jsonb(i) ->> 'buyer_id' = p_id::text; refs := refs + n;

  -- Nachweise
  select case when bool_or(status = 'approved' and (valid_until is null or valid_until >= current_date)) or coalesce((p ->> 'b2_checked')::boolean, false) or coalesce((p ->> 'verified_diploma')::boolean, false) then 'verified'
              when bool_or(status = 'pending') then 'pending' when bool_or(status = 'rejected') then 'rejected' else 'missing' end
    into dipl from public.translator_documents where translator_id = p_id and kind in ('diploma', 'certificate', 'bdue', 'sworn');
  -- Gewerbeschein oder Arbeitserlaubnis verlangt RAZOM nicht (Übersetzer sind meist Freiberufler); nur anzeigen, wenn jemand ihn selbst hochlädt
  select case when bool_or(status = 'approved' and (valid_until is null or valid_until >= current_date)) then 'verified' when bool_or(status = 'pending') then 'pending' when count(*) > 0 then 'missing' else 'not_provided' end
    into work from public.translator_documents where translator_id = p_id and kind = 'other' and title ~* '(gewerbe|arbeitserlaubnis|aufenthalt)';

  if not erased then
    if not idc and not op then extra := extra || 'id_verification'::text; end if;
    if not terms and not op then extra := extra || 'partner_terms'::text; end if;
    if claim and not sworn then extra := extra || 'sworn_certificate'::text; end if;
    -- Zweifelsfälle entscheidet ein Mensch
    if claim and not sworn and exists (select 1 from public.translator_documents t where t.translator_id = p_id and t.kind = 'sworn' and (t.status = 'rejected' or t.valid_until < current_date)) then rev := rev || 'sworn_doc'::text; end if;
    if d.translator_id is not null and not op then
      if d.tax_id <> '' and exists (select 1 from public.translator_tax_data o where o.translator_id <> p_id and o.tax_id = d.tax_id and o.tax_id_country = d.tax_id_country) then rev := rev || 'duplicate_tax_id'::text; end if;
      if d.tax_id_type = 'none' then rev := rev || 'no_tax_id'::text; end if;
      if d.tax_id_type = 'steuernummer' and d.entity_type = 'individual' then rev := rev || 'steuernummer_only'::text; end if;
      if d.birth_date > current_date - interval '18 years' then rev := rev || 'under_age'::text; end if;
      if d.country <> all (array['AT','BE','BG','CY','CZ','DE','DK','EE','ES','FI','FR','GR','HR','HU','IE','IT','LT','LU','LV','MT','NL','PL','PT','RO','SE','SI','SK']) then rev := rev || 'non_eu'::text; end if;
      if d.entity_type = 'individual' and d.last_name <> '' and concat(d.last_name, p ->> 'full_name') !~ '[Ѐ-ӿ]' and position(lower(d.last_name) in lower(coalesce(p ->> 'full_name', ''))) = 0 then rev := rev || 'name_mismatch'::text; end if;
    end if;
  end if;

  -- nächster Schritt nach § 23 PStTG; Erinnerungen nach 3 und 6 Wochen sind ein Vorschlag von RAZOM, 60 und 180 Tage stehen im Gesetz
  if op or erased then step := 'none';
  elsif cardinality(ask) = 0 then step := case when held is not null then 'lift' else 'none' end;
  elsif held is not null then step := 'held';
  elsif req is null then step := 'request';
  elsif rem < 2 then step := case when dy >= 21 * (rem + 1) then 'reminder' else 'wait' end; due := (req at time zone 'Europe/Berlin')::date + 21 * (rem + 1);
  else step := case when dy > 60 then 'measure' else 'wait' end; due := (req at time zone 'Europe/Berlin')::date + 61; end if;
  dl := case when op or erased or cardinality(ask) = 0 then 'none' when step in ('held', 'measure') then 'restrict_account_or_payouts' when step = 'request' then 'request_missing_data' else 'warn_60_to_180_days' end;

  ast := case when erased then 'deleted_dsgvo' when sus then 'blocked' when act then 'active' when cardinality(ask) > 0 or cardinality(extra) > 0 then 'incomplete' else 'pending_verification' end;
  cst := case when erased then 'archived_dsgvo' when held = 'hold' then 'blocked_for_payouts' when cardinality(rev) > 0 then 'manual_review'
              when cardinality(ask) > 0 or cardinality(extra) > 0 or dipl = 'pending' or work = 'pending' or not act then 'action_required' else 'compliant' end;
  rec := case when erased then case when refs = 0 and d.translator_id is null then 'hard_delete_reset' else 'archive_only' end
              when step in ('measure', 'held') then case when held = 'block' or (held is null and coalesce(p ->> 'stripe_account_id', '') = '') then 'block' else 'restrict_payouts' end
              when cardinality(ask) > 0 or cardinality(rev) > 0 or 'partner_terms' = any (extra) or 'sworn_certificate' = any (extra) then 'request_clarification'
              when not idc and not op then 'verify_identity_video' else 'approve' end;

  -- Nachricht: nur, was der Dolmetscher selbst tun muss
  nm := case when public.razom_blank(p ->> 'full_name') then '' else ' ' || btrim(p ->> 'full_name') end;
  foreach l in array array['de', 'uk', 'ru'] loop
    if erased or op or cardinality(ask || extra) = 0 then msg := msg || jsonb_build_object(l, null);
    else
      s := '';
      if cardinality(ask) > 0 then
        select string_agg('• ' || (public.razom_tax_text(x.k) ->> l), e'\n' order by x.i) into txt from unnest(ask) with ordinality x(k, i);
        s := s || e'\n\n' || case l when 'de' then 'Nach dem Plattformen-Steuertransparenzgesetz (§ 17 PStTG) brauchen wir von Ihnen noch:' when 'uk' then 'За законом про податкову прозорість платформ (§ 17 PStTG) нам ще потрібні від вас:' else 'По закону о налоговой прозрачности платформ (§ 17 PStTG) нам ещё нужны от вас:' end
          || e'\n' || txt || e'\n' || case l when 'de' then 'Bitte tragen Sie das in der App ein: Einstellungen → Zahlungsdaten und Steuer → Angaben für die Steuermeldung.' when 'uk' then 'Внесіть це, будь ласка, в застосунку: Налаштування → Реквізити та податки → Дані для податкової звітності.' else 'Внесите это, пожалуйста, в приложении: Настройки → Реквизиты и налоги → Данные для налоговой отчётности.' end;
        if req is not null then
          s := s || e'\n\n' || case l
            when 'de' then format('Erste Anforderung: %s. Fehlen die Angaben 60 Tage danach weiterhin, müssen wir Auszahlungen einbehalten oder den Zugang sperren (§ 23 PStTG). Sobald alles da ist, heben wir das auf.', to_char(req at time zone 'Europe/Berlin', 'DD.MM.YYYY'))
            when 'uk' then format('Перший запит: %s. Якщо через 60 днів після нього даних не буде, ми зобов’язані утримувати виплати або закрити доступ (§ 23 PStTG). Щойно все надійде, ми це скасуємо.', to_char(req at time zone 'Europe/Berlin', 'DD.MM.YYYY'))
            else format('Первый запрос: %s. Если через 60 дней после него данных не будет, мы обязаны удерживать выплаты или закрыть доступ (§ 23 PStTG). Как только всё поступит, мы это отменим.', to_char(req at time zone 'Europe/Berlin', 'DD.MM.YYYY')) end;
        end if;
      end if;
      if cardinality(extra) > 0 then
        select string_agg('• ' || (public.razom_tax_text(x.k) ->> l), e'\n' order by x.i) into txt from unnest(extra) with ordinality x(k, i);
        s := s || e'\n\n' || case l when 'de' then 'Für Ihr Konto bei RAZOM außerdem:' when 'uk' then 'Для вашого акаунта в RAZOM також:' else 'Для вашего аккаунта в RAZOM также:' end || e'\n' || txt;
      end if;
      msg := msg || jsonb_build_object(l, case l when 'de' then 'Guten Tag' when 'uk' then 'Добрий день' else 'Здравствуйте' end || case when nm = '' then '!' else ',' || nm || '!' end || s || e'\n\n'
        || case l when 'de' then 'Bei Fragen schreiben Sie uns gern. Vielen Dank! RAZOM' when 'uk' then 'Якщо є запитання, напишіть нам. Дякуємо! RAZOM' else 'Если есть вопросы, напишите нам. Спасибо! RAZOM' end);
    end if;
    summ := summ || jsonb_build_object(l, case
      when erased then case when rec = 'archive_only' then case l when 'de' then 'Konto gelöscht. Es bleiben nur gesetzlich vorgeschriebene Unterlagen.' when 'uk' then 'Акаунт видалено. Залишаються лише документи, які вимагає зберігати закон.' else 'Аккаунт удалён. Остаются только документы, которые требует хранить закон.' end
        else case l when 'de' then 'Konto gelöscht, es gibt nichts aufzubewahren.' when 'uk' then 'Акаунт видалено, зберігати нічого.' else 'Аккаунт удалён, хранить нечего.' end end
      when op then case l when 'de' then 'Ihr eigenes Konto: Der Betreiber meldet sich nicht selbst (§ 4 Abs. 1 PStTG).' when 'uk' then 'Ваш власний акаунт: оператор не звітує про себе (§ 4 абз. 1 PStTG).' else 'Ваш собственный аккаунт: оператор не отчитывается о себе (§ 4 абз. 1 PStTG).' end
      when cst = 'compliant' then case l when 'de' then 'Alles vollständig, nichts zu tun.' when 'uk' then 'Усе заповнено, робити нічого не треба.' else 'Всё заполнено, делать ничего не нужно.' end
      else concat_ws(' ',
        case when cardinality(ask) > 0 then case l when 'de' then format('Steuerangaben: %s offen.', cardinality(ask)) when 'uk' then format('Податкові дані: бракує %s.', cardinality(ask)) else format('Налоговые данные: не хватает %s.', cardinality(ask)) end
          else case l when 'de' then 'Steuerangaben vollständig.' when 'uk' then 'Податкові дані повні.' else 'Налоговые данные полные.' end end,
        case when not idc then case l when 'de' then 'Ausweis noch nicht geprüft.' when 'uk' then 'Особу ще не перевірено.' else 'Личность ещё не проверена.' end end,
        case when claim and not sworn then case l when 'de' then 'Beeidigung angegeben, aber ohne bestätigte Urkunde.' when 'uk' then 'Присяга вказана, але документ не підтверджено.' else 'Присяга указана, но документ не подтверждён.' end end,
        case when dipl = 'pending' or work = 'pending' then case l when 'de' then 'Nachweise warten auf Ihre Prüfung.' when 'uk' then 'Документи чекають на вашу перевірку.' else 'Документы ждут вашей проверки.' end end,
        case when cardinality(rev) > 0 then case l when 'de' then 'Bitte selbst ansehen.' when 'uk' then 'Перегляньте самі.' else 'Посмотрите сами.' end end,
        case when not act and not sus and cardinality(ask || extra || rev) = 0 then case l when 'de' then 'Bereit zur Freischaltung.' when 'uk' then 'Можна відкрити доступ.' else 'Можно открыть доступ.' end end) end);
  end loop;

  return jsonb_build_object('user_id', p_id, 'account_state', ast, 'compliance_status', cst,
    'psttg_check', jsonb_build_object('entity_type', coalesce(d.entity_type, 'unknown'), 'is_data_complete', case when erased then d.translator_id is not null else cardinality(ask) = 0 end, 'missing_fields', to_jsonb(miss),
      'invalid_or_placeholder_fields', to_jsonb(bad), 'deadline_action', dl, 'include_in_annual_bzst_report', report, 'retention_until_year', keep),
    'documents_check', jsonb_build_object('identity_verified', idc,
      'identity_check_note', case when idc then null else jsonb_build_object('de', 'Ausweis persönlich oder per Video ansehen, keine Kopie.', 'uk', 'Потрібна особиста або відеоперевірка документа, копія не потрібна.', 'ru', 'Нужна очная или видеопроверка паспорта, копия не требуется.') end,
      'sworn_translator_verified', sworn, 'diploma_or_certificate_status', dipl, 'work_authorization_or_gewerbe_status', work, 'terms_accepted', terms),
    'dsgvo_and_retention', jsonb_build_object('is_deleted_by_dsgvo', erased, 'hide_contact_buttons', erased, 'can_hard_delete_auth_user', refs = 0 and keep = 0 and not op,
      'retention_note', jsonb_build_object('de', 'PStTG-Aufzeichnungen 10 Jahre (§ 24 PStTG), Rechnungen 8 Jahre (§ 14b UStG, § 147 AO), Geschäftsbriefe 6 Jahre (§ 147 AO), jeweils ab Ende des Kalenderjahres.',
        'uk', 'Записи за PStTG 10 років (§ 24 PStTG), рахунки 8 років (§ 14b UStG, § 147 AO), ділове листування 6 років (§ 147 AO), щоразу від кінця календарного року.',
        'ru', 'Записи по PStTG 10 лет (§ 24 PStTG), счета 8 лет (§ 14b UStG, § 147 AO), деловая переписка 6 лет (§ 147 AO), каждый срок от конца календарного года.')),
    'needs_manual_legal_review', cardinality(rev) > 0, 'admin_summary', summ, 'recommended_admin_action', rec, 'message_to_translator', msg,
    -- Ergänzungen für die Anzeige
    'ask', (select coalesce(jsonb_agg(public.razom_tax_text(x.k) || jsonb_build_object('code', x.k) order by x.i), '[]'::jsonb) from unnest(ask || extra) with ordinality x(k, i)),
    'review_reasons', to_jsonb(rev), 'operator', op, 'years', yrs,
    'case', c || jsonb_build_object('step', step, 'due', due, 'measure_from', (req at time zone 'Europe/Berlin')::date + 61, 'measure_until', (req at time zone 'Europe/Berlin')::date + 180, 'overdue', coalesce(dy > 180, false) and held is null and cardinality(ask) > 0));
end $$;
revoke all on function public.razom_compliance_eval(uuid) from public, anon, authenticated;

-- ---------- 4. Admin: lesen und Schritte festhalten ----------
create or replace function public.razom_compliance_check(p_profile uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  r := public.razom_compliance_eval(p_profile);
  if r is null then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
  return r || jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_compliance_check(uuid) from public, anon;
grant execute on function public.razom_compliance_check(uuid) to authenticated;

create or replace function public.razom_compliance_list() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return jsonb_build_object('ok', true, 'items', (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'name', q.full_name, 'status', q.r ->> 'compliance_status', 'summary', q.r -> 'admin_summary',
      'step', q.r #>> '{case,step}', 'due', q.r #>> '{case,due}', 'until', q.r #>> '{case,measure_until}', 'overdue', (q.r #>> '{case,overdue}')::boolean, 'report', (q.r #>> '{psttg_check,include_in_annual_bzst_report}')::boolean)
      order by array_position(array['lift', 'measure', 'reminder', 'request'], q.r #>> '{case,step}') nulls last, q.full_name), '[]'::jsonb)
    from (select p.id, p.full_name, public.razom_compliance_eval(p.id) as r from public.profiles p where p.role = 'translator' and p.erased_at is null limit 1000) q
   where q.r is not null and not (q.r ->> 'operator')::boolean));
end $$;
revoke all on function public.razom_compliance_list() from public, anon;
grant execute on function public.razom_compliance_list() to authenticated;

create or replace function public.razom_compliance_step(p_profile uuid, p_kind text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; c jsonb; ask text[]; x jsonb; today date := (now() at time zone 'Europe/Berlin')::date;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_kind is null or p_kind not in ('request', 'reminder', 'hold', 'block', 'lift') then return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  perform 1 from public.profiles where id = p_profile for update;   -- zwei schnelle Tipps nacheinander, nicht gleichzeitig
  r := public.razom_compliance_eval(p_profile);
  if r is null then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
  if (r ->> 'operator')::boolean or r ->> 'account_state' = 'deleted_dsgvo' then return jsonb_build_object('ok', false, 'reason', 'tax_state'); end if;
  c := r -> 'case';
  select coalesce(array_agg(v), '{}') into ask from (select jsonb_array_elements_text(r #> '{psttg_check,missing_fields}') v union all select jsonb_array_elements_text(r #> '{psttg_check,invalid_or_placeholder_fields}')) q;
  if p_kind = 'lift' then
    if c ->> 'measure' is null then return jsonb_build_object('ok', false, 'reason', 'tax_state'); end if;
    if c ->> 'measure' = 'block' then x := public.admin_member_set(p_profile, 'unblock', 'PStTG'); if not (x ->> 'ok')::boolean then return x; end if; end if;
  else
    if cardinality(ask) = 0 then return jsonb_build_object('ok', false, 'reason', 'tax_complete'); end if;
    if c ->> 'measure' is not null then return jsonb_build_object('ok', false, 'reason', 'tax_state'); end if;
    if p_kind = 'request' and c ->> 'requested_at' is not null or p_kind <> 'request' and c ->> 'requested_at' is null then return jsonb_build_object('ok', false, 'reason', 'tax_state'); end if;
    if p_kind = 'reminder' and ((c ->> 'last_at')::timestamptz at time zone 'Europe/Berlin')::date >= today then return jsonb_build_object('ok', false, 'reason', 'tax_today'); end if;
    if p_kind in ('hold', 'block') then
      -- § 23 PStTG: zwei Erinnerungen und 60 volle Tage; das normale Sperren (admin_member_set) bleibt davon unberührt
      if (c ->> 'reminders')::integer < 2 or (c ->> 'day')::integer <= 60 then return jsonb_build_object('ok', false, 'reason', 'tax_early'); end if;
      if p_kind = 'block' then x := public.admin_member_set(p_profile, 'block', 'PStTG'); if not (x ->> 'ok')::boolean then return x; end if; end if;
    end if;
  end if;
  insert into public.translator_tax_log (translator_id, kind, missing, created_by) values (p_profile, p_kind, ask, auth.uid());
  return public.razom_compliance_check(p_profile);
end $$;
revoke all on function public.razom_compliance_step(uuid, text) from public, anon;
grant execute on function public.razom_compliance_step(uuid, text) to authenticated;

-- ---------- 5. Dolmetscher: eigene Angaben ----------
create or replace function public.razom_tax_get() returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); d public.translator_tax_data; f jsonb; c jsonb;
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not exists (select 1 from public.profiles where id = me and role = 'translator' and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
  select * into d from public.translator_tax_data where translator_id = me;
  f := public.razom_tax_fields(d); c := public.razom_tax_case(me);
  return jsonb_build_object('ok', true, 'data', case when d.translator_id is not null then to_jsonb(d) end, 'operator', public.razom_tax_operator(me), 'requested_at', c -> 'requested_at', 'measure', c -> 'measure',
    'missing', (select coalesce(jsonb_agg(public.razom_tax_text(x) || jsonb_build_object('code', x)), '[]'::jsonb) from (select jsonb_array_elements_text(f -> 'missing') x union all select jsonb_array_elements_text(f -> 'invalid')) q));
end $$;
revoke all on function public.razom_tax_get() from public, anon;
grant execute on function public.razom_tax_get() to authenticated;

-- Halbe Angaben darf man speichern, falsche nicht.
create or replace function public.razom_tax_set(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); d public.translator_tax_data; f jsonb; v text; ty text := p ->> 'tax_id_type';
begin
  if me is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not exists (select 1 from public.profiles where id = me and role = 'translator' and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
  if not public.razom_rate_hit('db:tax:' || me::text, 30, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate'); end if;
  d.translator_id := me; d.entity_type := case when p ->> 'entity_type' = 'legal_entity' then 'legal_entity' else 'individual' end;
  d.street := left(btrim(coalesce(p ->> 'street', '')), 160); d.postal_code := left(btrim(coalesce(p ->> 'postal_code', '')), 12); d.city := left(btrim(coalesce(p ->> 'city', '')), 80);
  d.country := upper(btrim(coalesce(nullif(p ->> 'country', ''), 'DE'))); d.tax_id_country := 'DE';
  d.first_name := ''; d.last_name := ''; d.company_name := ''; d.birth_place := ''; d.register_number := ''; d.no_register := false; d.tax_id := '';
  if d.entity_type = 'individual' then
    d.first_name := left(btrim(coalesce(p ->> 'first_name', '')), 80); d.last_name := left(btrim(coalesce(p ->> 'last_name', '')), 80);
    v := btrim(coalesce(p ->> 'birth_date', ''));
    if v <> '' then begin d.birth_date := v::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'tax_fields', 'fields', '["date_of_birth"]'::jsonb); end; end if;
  else
    d.company_name := left(btrim(coalesce(p ->> 'company_name', '')), 160); d.register_number := left(btrim(coalesce(p ->> 'register_number', '')), 60);
    d.no_register := d.register_number = '' and coalesce((p ->> 'no_register')::boolean, false);
  end if;
  d.tax_id_type := case when ty in ('steuer_id', 'w_idnr', 'steuernummer', 'foreign', 'none') then ty else 'steuer_id' end;
  if d.tax_id_type = 'none' then d.birth_place := left(btrim(coalesce(p ->> 'birth_place', '')), 80);   -- Geburtsort nur, wenn das Gesetz ihn verlangt
  else
    d.tax_id := left(upper(btrim(coalesce(p ->> 'tax_id', ''))), 30);
    if d.tax_id_type <> 'steuernummer' then d.tax_id := regexp_replace(d.tax_id, '\s', '', 'g'); end if;
    if d.tax_id_type = 'foreign' then d.tax_id_country := upper(btrim(coalesce(nullif(p ->> 'tax_id_country', ''), d.country))); end if;
  end if;
  d.vat_id := left(upper(regexp_replace(coalesce(p ->> 'vat_id', ''), '\s', '', 'g')), 16); d.no_vat_id := d.vat_id = '' and coalesce((p ->> 'no_vat_id')::boolean, false);
  if d.country !~ '^[A-Z]{2}$' or d.tax_id_country !~ '^[A-Z]{2}$' then return jsonb_build_object('ok', false, 'reason', 'tax_fields', 'fields', '["address"]'::jsonb); end if;
  f := public.razom_tax_fields(d);
  if jsonb_array_length(f -> 'invalid') > 0 then return jsonb_build_object('ok', false, 'reason', 'tax_fields', 'fields', f -> 'invalid'); end if;
  d.created_at := now(); d.updated_at := now();
  insert into public.translator_tax_data select d.*
  on conflict (translator_id) do update set entity_type = excluded.entity_type, first_name = excluded.first_name, last_name = excluded.last_name, company_name = excluded.company_name,
    street = excluded.street, postal_code = excluded.postal_code, city = excluded.city, country = excluded.country, birth_date = excluded.birth_date, birth_place = excluded.birth_place,
    tax_id_type = excluded.tax_id_type, tax_id = excluded.tax_id, tax_id_country = excluded.tax_id_country, vat_id = excluded.vat_id, no_vat_id = excluded.no_vat_id,
    register_number = excluded.register_number, no_register = excluded.no_register, updated_at = now();
  insert into public.translator_tax_log (translator_id, kind, missing, created_by)
    select me, case when jsonb_array_length(f -> 'missing') = 0 and public.razom_tax_case(me) ->> 'requested_at' is not null then 'received' else 'data' end,
           (select coalesce(array_agg(x), '{}') from jsonb_array_elements_text(f -> 'missing') x), me;
  return public.razom_tax_get();
end $$;
revoke all on function public.razom_tax_set(jsonb) from public, anon;
grant execute on function public.razom_tax_set(jsonb) to authenticated;

-- ---------- 6. DSGVO: Löschen, Aufbewahrung, Datenkopie ----------
-- Ohne Tätigkeit gibt es nichts zu melden: alles weg. Sonst bleiben die Aufzeichnungen bis Ende der Frist (Art. 17 Abs. 3 lit. b DSGVO).
create or replace function public.razom_t167_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
declare last_y integer;
begin
  if tg_op = 'UPDATE' and not (new.erased_at is not null and old.erased_at is null) then return new; end if;
  if tg_op = 'DELETE' and old.erased_at is not null and exists (select 1 from public.translator_tax_data where translator_id = old.id and keep_until_year is not null) then return old; end if;
  if not public.razom_tax_operator(old.id) then select max(a.yr) into last_y from public.razom_tax_activity(old.id) a; end if;
  if last_y is null then
    delete from public.translator_tax_log where translator_id = old.id;
    delete from public.translator_tax_data where translator_id = old.id;
  else
    update public.translator_tax_data set keep_until_year = greatest(last_y + 1, extract(year from now() at time zone 'Europe/Berlin')::integer) + 10 where translator_id = old.id;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function public.razom_t167_erase() from public, anon, authenticated;
drop trigger if exists razom_t167_erase on public.profiles;
create trigger razom_t167_erase after update on public.profiles for each row execute function public.razom_t167_erase();
drop trigger if exists razom_t167_delete on public.profiles;
create trigger razom_t167_delete before delete on public.profiles for each row execute function public.razom_t167_erase();

do $$ begin
  if to_regprocedure('public.razom_retention_run_t82()') is null then alter function public.razom_retention_run() rename to razom_retention_run_t82; end if;
  if to_regprocedure('public.razom_settings_export_t164()') is null then alter function public.razom_settings_export() rename to razom_settings_export_t164; end if;
end $$;
revoke all on function public.razom_retention_run_t82() from public, anon, authenticated;
revoke all on function public.razom_settings_export_t164() from public, anon, authenticated;
create or replace function public.razom_retention_run() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_retention_run_t82(); y integer := extract(year from now() at time zone 'Europe/Berlin')::integer; n integer; m integer;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  delete from public.translator_tax_log where extract(year from created_at at time zone 'Europe/Berlin') + 10 < y; get diagnostics n = row_count;
  delete from public.translator_tax_data where keep_until_year < y; get diagnostics m = row_count;
  return jsonb_set(r, '{deleted}', coalesce(r -> 'deleted', '{}'::jsonb) || jsonb_build_object('translator_tax_log', n, 'translator_tax_data', m));
end $$;
revoke all on function public.razom_retention_run() from public, anon;
grant execute on function public.razom_retention_run() to authenticated, service_role;

create or replace function public.razom_settings_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_settings_export_t164();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  r := jsonb_set(r, '{data,tax_data}', public.razom_rows('translator_tax_data', 'translator_id::text = $1', auth.uid()::text));
  return jsonb_set(r, '{data,tax_log}', public.razom_rows('translator_tax_log', 'translator_id::text = $1', auth.uid()::text, array['created_by']));
end $$;
revoke all on function public.razom_settings_export() from public, anon;
grant execute on function public.razom_settings_export() to authenticated;

notify pgrst, 'reload schema';
