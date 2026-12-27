-- =====================================================================================================
-- RAZOM · Teil 147: Leistungen nach Kategorien, eigene Preise je Dolmetscher, Einnahmen nach Kategorien
--   price_list          bleibt die einzige Quelle; neu: item_type, category, title_de (Name auf dem Beleg)
--                       Preise und alles, was Kunden sehen, bleiben unverändert. Neue Positionen sind für Kunden unsichtbar.
--   translator_prices   eigener Preis eines Dolmetschers zu einer Position; ohne Eintrag gilt die Preisliste
--   services_catalog    Sicht für den Arbeitsbereich: Position, Kategorie, Einheit und der eigene Preis
--   order_items         merkt sich Art und Kategorie; Rabatt-Positionen haben eine negative Summe
--   razom_income_cat    Einnahmen nach Kategorien je Monat, Quartal oder Jahr (Trinkgeld immer getrennt)
-- Baut auf Teil 139, 143 und 145 auf. Kann mehrmals ausgeführt werden.
-- =====================================================================================================

-- ---------- 1. Preisliste: Art, Kategorie, Einheiten ----------
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'price_list' and column_name = 'item_type') then
    alter table public.price_list add column item_type text not null default 'service';
    alter table public.price_list add column category text not null default 'translation';
    alter table public.price_list add column title_de text not null default '';
    -- nur beim ersten Lauf: Bestand nach Gruppe einordnen (auch selbst angelegte Positionen)
    update public.price_list set
      item_type = case when key in ('mahngebuehr', 'ausfallgebuehr') then 'fee' when grp in ('zuschlag', 'extra') and key <> 'scannen' then 'surcharge' else 'service' end,
      category  = case when key in ('mahngebuehr', 'ausfallgebuehr') then 'fees' when key = 'scannen' then 'forms_docs' when grp in ('zuschlag', 'extra') then 'surcharges'
                       when grp in ('formular', 'beratung') then 'forms_docs' when grp = 'termin' then 'appointments' else 'translation' end;
  end if;
end $$;
alter table public.price_list drop constraint if exists price_list_title_de_ck;
alter table public.price_list add constraint price_list_title_de_ck check (char_length(title_de) <= 120);
alter table public.price_list drop constraint if exists price_list_type_ck;
alter table public.price_list add constraint price_list_type_ck check ((item_type = 'service' and category in ('translation', 'forms_docs', 'appointments'))
  or (item_type, category) in (('surcharge', 'surcharges'), ('fee', 'fees'), ('discount', 'discounts')));
alter table public.price_list drop constraint if exists price_list_unit_check;
alter table public.price_list add constraint price_list_unit_check check (unit in ('hour', 'minute', 'quarter', 'page', 'piece', 'km', 'trip', 'fixed', 'percent'));
-- Der Kundenrechner kennt weder Rabatt-Positionen noch die neuen Einheiten
alter table public.price_list drop constraint if exists price_list_client_ck;
alter table public.price_list add constraint price_list_client_ck check (not client_visible or (item_type <> 'discount' and unit not in ('quarter', 'trip', 'percent')));
alter table public.price_list drop constraint if exists price_list_percent_ck;
alter table public.price_list add constraint price_list_percent_ck check (unit <> 'percent' or price <= 100);

-- ---------- 2. Positionen aus der Preisliste von Nik ----------
-- Namen wie auf seinen Belegen; der Name, den Kunden sehen (name_de), bleibt
update public.price_list p set title_de = v.t from (values
  ('senioren', 'Alltagshilfe (Seniorentarif)'), ('telefon', 'Telefonische Hilfe'),
  ('formular_einfach', 'Formulare ausfüllen'), ('wba', 'Formulare ausfüllen (WBA)'), ('ha', 'Formulare ausfüllen (HA)'), ('wohngeld', 'Formulare ausfüllen (Wohngeld)'), ('kinderzuschlag', 'Formulare ausfüllen (Kinderzuschlag)'),
  ('brief', 'Brief-Vorbereitung (Standard)'), ('scannen', 'Scannen & Digitalisierung (PDF)'), ('beratung_kurz', 'Kurzberatung / Informationsrecherche'), ('termin', 'Terminvereinbarung'),
  ('fahrt_km', 'Fahrtkosten (pro An- / Abfahrt)'), ('ausfallgebuehr', 'Ausfallgebühr (Terminversäumnis / Nichterscheinen)')) v(k, t)
 where p.key = v.k and p.title_de = '';

-- Basispauschale = Mindestbetrag (20 € = 40 Min., 10 € = 20 Min. bei 30 €/Std.), danach 0,50 € je Minute
-- Gruppe „sonst“: Kundenrechner und „Preis festlegen“ rechnen weiter mit dem Stundenpreis und kennen diese Positionen nicht
insert into public.price_list (key, grp, item_type, category, name_de, name_ru, name_uk, unit, price, note_de, note_ru, note_uk, sort, active, client_visible) values
  ('termin_basis',      'sonst', 'service', 'translation', 'Übersetzung mit Termin (Basispauschale)', 'Перевод с термином (базовая ставка)', 'Переклад з терміном (базова ставка)', 'fixed', 20.00, 'inkl. erste 40 Min.', 'включая первые 40 мин', 'включно з першими 40 хв', 11, true, false),
  ('termin_min',        'sonst', 'service', 'translation', 'Übersetzung mit Termin (ab 41. Min.)', 'Перевод с термином (с 41-й мин.)', 'Переклад з терміном (з 41-ї хв)', 'minute', 0.50, 'jede weitere Minute', 'каждая следующая минута', 'кожна наступна хвилина', 12, true, false),
  ('ohne_termin_basis', 'sonst', 'service', 'translation', 'Übersetzung ohne Termin (Basispauschale)', 'Перевод без термина (базовая ставка)', 'Переклад без терміну (базова ставка)', 'fixed', 20.00, 'inkl. erste 40 Min.', 'включая первые 40 мин', 'включно з першими 40 хв', 13, true, false),
  ('ohne_termin_min',   'sonst', 'service', 'translation', 'Übersetzung ohne Termin (ab 41. Min.)', 'Перевод без термина (с 41-й мин.)', 'Переклад без терміну (з 41-ї хв)', 'minute', 0.50, 'jede weitere Minute', 'каждая следующая минута', 'кожна наступна хвилина', 14, true, false),
  ('alltag_basis',      'sonst', 'service', 'translation', 'Alltagshilfe (Basispauschale)', 'Помощь в быту (базовая ставка)', 'Допомога в побуті (базова ставка)', 'fixed', 10.00, 'inkl. erste 20 Min.', 'включая первые 20 мин', 'включно з першими 20 хв', 21, true, false),
  ('alltag_min',        'sonst', 'service', 'translation', 'Alltagshilfe (ab 21. Min.)', 'Помощь в быту (с 21-й мин.)', 'Допомога в побуті (з 21-ї хв)', 'minute', 0.50, 'jede weitere Minute', 'каждая следующая минута', 'кожна наступна хвилина', 22, true, false),
  ('korrespondenz',     'formular',   'service', 'forms_docs', 'Korrespondenz im Kundenauftrag (digital)', 'Переписка по поручению клиента (онлайн)', 'Листування за дорученням клієнта (онлайн)', 'piece', 10.00, 'je angefangene Konversation', 'за каждую начатую переписку', 'за кожне розпочате листування', 126, true, false),
  -- Preis steht noch nicht fest: Position bleibt aus, bis ein Preis eingetragen ist
  ('terminbestaetigung', 'termin',    'service', 'appointments', 'Terminbestätigung', 'Подтверждение термина', 'Підтвердження терміну', 'piece', 0, '', '', '', 62, false, false),
  ('rabatt_standard',   'sonst',      'discount', 'discounts', 'Rabatt: Razom Standard', 'Скидка: Razom Standard', 'Знижка: Razom Standard', 'fixed', 5.00, 'ab 25 €, mindestens 20 € nach Abzug', 'от 25 €, минимум 20 € после скидки', 'від 25 €, мінімум 20 € після знижки', 400, true, false),
  ('rabatt_freunde',    'sonst',      'discount', 'discounts', 'Rabatt: Razom Freunde', 'Скидка: Razom Freunde', 'Знижка: Razom Freunde', 'fixed', 10.00, 'ab 30 €, darunter Rabatt Standard; mindestens 20 € nach Abzug', 'от 30 €, ниже действует Standard; минимум 20 € после скидки', 'від 30 €, нижче діє Standard; мінімум 20 € після знижки', 410, true, false),
  ('rabatt_familie',    'sonst',      'discount', 'discounts', 'Rabatt: Razom Familie', 'Скидка: Razom Familie', 'Знижка: Razom Familie', 'fixed', 20.00, 'ab 40 €, darunter Rabatt Freunde oder Standard; mindestens 20 € nach Abzug', 'от 40 €, ниже действуют Freunde или Standard; минимум 20 € после скидки', 'від 40 €, нижче діють Freunde або Standard; мінімум 20 € після знижки', 420, true, false)
on conflict (key) do nothing;

-- ---------- 3. Eigene Preise je Dolmetscher ----------
create table if not exists public.translator_prices (
  owner_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  price_key   text not null references public.price_list (key) on delete cascade,
  price       numeric(8, 2) check (price between 0 and 10000),   -- leer = Preis aus der Preisliste
  hidden      boolean not null default false,                    -- diese Leistung biete ich nicht an
  updated_at  timestamptz not null default now(),
  primary key (owner_id, price_key)
);
alter table public.translator_prices enable row level security;
drop policy if exists translator_prices_t147_read on public.translator_prices;
create policy translator_prices_t147_read on public.translator_prices for select to authenticated using (owner_id = auth.uid() or public.razom_is_admin());
drop policy if exists translator_prices_t147_write on public.translator_prices;
create policy translator_prices_t147_write on public.translator_prices for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid() and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'translator'));
revoke all on public.translator_prices from public, anon, authenticated;
grant select, insert, update, delete on public.translator_prices to authenticated;

-- ---------- 4. Leistungskatalog (Sicht) ----------
drop view if exists public.services_catalog;
create view public.services_catalog with (security_invoker = true) as
  select p.key as id, p.key as code, coalesce(nullif(p.title_de, ''), p.name_de) as name_de, p.name_ru, p.name_uk as name_ua, p.item_type, p.category,
         case p.unit when 'fixed' then 'flat' when 'piece' then 'flat' when 'quarter' then 'per_15min' when 'percent' then 'percent' else 'per_' || p.unit end as unit, p.unit as unit_code,
         p.price as base_price, coalesce(x.price, p.price) as price, x.price is not null as own_price, p.min_eur, p.free_qty, p.note_de, p.note_ru, p.note_uk as note_ua,
         p.active and not coalesce(x.hidden, false) as is_active, p.active, p.sort as sort_order
    from public.price_list p left join public.translator_prices x on x.price_key = p.key and x.owner_id = auth.uid();
revoke all on public.services_catalog from public, anon, authenticated;
grant select on public.services_catalog to authenticated;

-- ---------- 5. Positionen im Auftrag ----------
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'order_items' and column_name = 'item_type') then
    alter table public.order_items add column item_type text not null default 'service';
    alter table public.order_items add column category text not null default 'translation';
    -- Bestand einordnen; Beträge und ausgestellte Belege bleiben, wie sie sind
    alter table public.order_items disable trigger order_items_t139_guard;
    update public.order_items i set item_type = p.item_type, category = p.category from public.price_list p where p.key = i.service_id and p.item_type <> 'discount';
    alter table public.order_items enable trigger order_items_t139_guard;
  end if;
end $$;
alter table public.order_items drop constraint if exists order_items_type_ck;
alter table public.order_items add constraint order_items_type_ck check ((item_type = 'service' and category in ('translation', 'forms_docs', 'appointments'))
  or (item_type, category) in (('surcharge', 'surcharges'), ('fee', 'fees'), ('discount', 'discounts')));
alter table public.order_items drop constraint if exists order_items_sign_ck;
alter table public.order_items add constraint order_items_sign_ck check (case when item_type = 'discount' then total <= 0 else total >= 0 end);
alter table public.order_items drop constraint if exists order_items_unit_check;
alter table public.order_items add constraint order_items_unit_check check (unit in ('hour', 'minute', 'quarter', 'page', 'piece', 'km', 'trip', 'fixed', 'percent'));

create or replace function public.razom_ws_save(p_order text, p jsonb) returns void
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; l jsonb; i integer := 0; q numeric; pr numeric; disc numeric; sd date; ty text; ca text; un text; tt numeric; base numeric := 0; sid text; pl public.price_list;
begin
  a := public.razom_ws_acc(p_order);
  if a.document_id is not null then raise exception 'RAZOM_WS:locked'; end if;
  if jsonb_typeof(p -> 'items') = 'array' then
    if jsonb_array_length(p -> 'items') > 50 then raise exception 'RAZOM_WS:items'; end if;
    delete from public.order_items where order_id = p_order;
    -- Teil 147: Prozent-Positionen rechnen auf die Summe der Leistungen und Zuschläge
    select coalesce(sum(round(round(public.razom_num(e ->> 'qty'), 3) * round(public.razom_num(e ->> 'unit_price'), 2), 2)), 0) into base from jsonb_array_elements(p -> 'items') e left join public.price_list c on c.key = e ->> 'service_id'
     where coalesce(e ->> 'unit', '') <> 'percent' and coalesce(c.item_type, e ->> 'item_type', 'service') in ('service', 'surcharge');
    for l in select value from jsonb_array_elements(p -> 'items') loop
      i := i + 1; q := round(public.razom_num(l ->> 'qty'), 3); pr := round(public.razom_num(l ->> 'unit_price'), 2);
      if public.razom_ws_txt(l ->> 'title', 200) = '' or q <= 0 or q > 100000 or pr < 0 or pr > 100000 then raise exception 'RAZOM_WS:items'; end if;
      -- Teil 147: Art und Kategorie bestimmt die Preisliste, bei freien Positionen der Aussteller; Rabatte zählen immer mit Minus
      sid := nullif(left(coalesce(l ->> 'service_id', ''), 40), ''); select * into pl from public.price_list where key = sid;
      ty := coalesce(pl.item_type, case when l ->> 'item_type' in ('surcharge', 'fee', 'discount') then l ->> 'item_type' else 'service' end);
      ca := coalesce(pl.category, case ty when 'surcharge' then 'surcharges' when 'fee' then 'fees' when 'discount' then 'discounts' else case when l ->> 'category' in ('forms_docs', 'appointments') then l ->> 'category' else 'translation' end end);
      un := case when l ->> 'unit' in ('hour', 'minute', 'quarter', 'page', 'piece', 'km', 'trip', 'percent') then l ->> 'unit' else 'fixed' end;
      if un = 'percent' then if pr > 100 then raise exception 'RAZOM_WS:items'; end if; q := 1; tt := round(base * pr / 100, 2); else tt := round(q * pr, 2); end if;
      if ty = 'discount' then tt := -tt; end if;
      insert into public.order_items (owner_id, order_id, service_id, title, qty, unit, unit_price, total, sort_order, item_type, category)
      values (auth.uid(), p_order, sid, public.razom_ws_txt(l ->> 'title', 200), q,
              un, pr, tt, i, ty, ca);
    end loop;
    if (select coalesce(sum(total), 0) from public.order_items where order_id = p_order) < 0 then raise exception 'RAZOM_WS:discount'; end if;
  end if;
  disc := case when p ? 'discount' then round(public.razom_num(p ->> 'discount'), 2) else a.discount end;
  if disc < 0 or disc > (select coalesce(sum(total), 0) from public.order_items where order_id = p_order) then
    if p ? 'discount' then raise exception 'RAZOM_WS:discount'; end if;
    disc := 0;   -- Positionen wurden kleiner als der alte Rabatt
  end if;
  -- Teil 145: Der angewendete Gutschein muss zur neuen Summe passen
  if a.coupon_sum > 0 and (p ? 'items' or p ? 'discount') then perform public.razom_ws_coupon_check(p_order, (select coalesce(sum(total), 0) from public.order_items where order_id = p_order) - disc); end if;
  if p ? 'service_date' then
    sd := public.razom_date(p ->> 'service_date'); if sd is null then raise exception 'RAZOM_WS:service_date'; end if;
  end if;
  update public.order_accounts set discount = disc, service_date = coalesce(sd, service_date),
         small_business = case when p ? 'small_business' then (p ->> 'small_business')::boolean else small_business end,
         buyer = case when jsonb_typeof(p -> 'buyer') = 'object' then jsonb_build_object('name', public.razom_ws_txt(p -> 'buyer' ->> 'name', 160), 'address', public.razom_ws_txt(p -> 'buyer' ->> 'address', 300), 'email', public.razom_ws_txt(p -> 'buyer' ->> 'email', 160)) else buyer end
   where order_id = p_order;
  perform public.razom_ws_recalc(p_order);
end $$;

create or replace function public.razom_ws_lines(p_items jsonb, p_discount numeric, p_kl boolean, p_sign integer) returns jsonb
  language plpgsql immutable set search_path = public as $$
declare l jsonb; res jsonb := '[]'; f numeric := case when p_kl then 1 else 1.19 end; net numeric; s numeric := 0; g numeric := 0; i integer := 0; n integer; amt numeric; q numeric;
begin
  if p_discount > 0 then p_items := p_items || jsonb_build_array(jsonb_build_object('title', 'Rabatt / Gutschein', 'qty', -1, 'unit', 'fixed', 'unit_price', p_discount, 'total', -p_discount)); end if;
  n := jsonb_array_length(p_items);
  for l in select value from jsonb_array_elements(p_items) loop
    i := i + 1; amt := (l ->> 'total')::numeric; q := (l ->> 'qty')::numeric; if amt < 0 then q := -abs(q); end if;   -- Teil 147: Rabatt = negative Menge (EN 16931: Preis nie negativ)
    g := g + amt;
    net := case when i = n then round(g / f, 2) - s else round(amt / f, 2) end; s := s + net;
    res := res || jsonb_build_array(jsonb_build_object('line_no', i, 'name', l ->> 'title', 'quantity', q * p_sign,
      'unit_code', case l ->> 'unit' when 'hour' then 'HUR' when 'minute' then 'MIN' when 'km' then 'KMT' when 'piece' then 'H87' else 'C62' end,
      'unit_price', abs(round(net / nullif(q, 0), 4)), 'line_net', net * p_sign));
  end loop;
  return res;
end $$;

create or replace function public.razom_ws_file(p_uid uuid, p_order text, p_type text, p_number text, p_year integer, p_no integer, p_snap jsonb, p_due date, p_cancels uuid) returns uuid
  language plpgsql security definer set search_path = public as $$
declare s jsonb := p_snap -> 'seller'; b jsonb := p_snap -> 'buyer'; kl boolean := (p_snap ->> 'small_business')::boolean; sg integer := case when p_type = 'ST' then -1 else 1 end;
        tot numeric := (p_snap ->> 'total')::numeric; net numeric := (p_snap ->> 'net')::numeric; r public.invoices; k text; rows jsonb; j jsonb; ref text;
begin
  k := case p_type when 'RE' then 'invoice' when 'QU' then 'receipt' else 'credit_note' end;
  select coalesce(jsonb_agg(jsonb_build_object('name', x ->> 'title', 'sub', '', 'qty', replace(trim_scale((x ->> 'qty')::numeric)::text, '.', ','), 'price', x ->> 'unit_price', 'amount', (x ->> 'total')::numeric)), '[]') into rows
    from jsonb_array_elements(p_snap -> 'items') x;
  ref := p_snap -> 'related' ->> 'number';
  j := jsonb_build_object('nr', p_number, 'doc', case p_type when 'QU' then 'quittung' when 'ST' then 'storno' else 'rechnung' end, 'datum', p_snap ->> 'service_date',
    'desc', p_snap -> 'items' -> 0 ->> 'title', 'kunde', b ->> 'name', 'kaddr', b ->> 'address')
    || case when p_type = 'ST' then jsonb_build_object('stornoOf', ref, 'stornoDate', p_snap -> 'related' ->> 'date') else '{}' end;
  perform set_config('razom.ws', '1', true);
  r := public.invoice_insert_internal(p_uid, jsonb_build_object(
    'client_ref', 'ws:' || p_number, 'order_id', p_order, 'service_date', p_snap ->> 'service_date',
    'seller', jsonb_build_object('name', s ->> 'business_name', 'address_text', s ->> 'address', 'address', public.razom_ws_addr(s ->> 'address'), 'tax_number', s ->> 'tax_number', 'vat_id', s ->> 'vat_id',
                                 'finanzamt', '', 'iban', s ->> 'iban', 'email', s ->> 'email', 'phone', s ->> 'phone', 'kleinunternehmer', kl),
    'buyer', jsonb_build_object('name', b ->> 'name', 'address_text', b ->> 'address', 'address', public.razom_ws_addr(b ->> 'address'), 'email', b ->> 'email'),
    'net_total', sg * net, 'vat_total', sg * (tot - net), 'gross_total', sg * tot, 'payment_status', 'offen',
    'app_meta', jsonb_build_object('ws', 1, 'kunde', b ->> 'name', 'summe', sg * tot, 'due_date', p_due) || case when p_type = 'ST' then jsonb_build_object('stornoOf', ref) else '{}' end,
    'lines', public.razom_ws_lines(p_snap -> 'items', (p_snap ->> 'discount')::numeric, kl, sg)),
    k, p_number, p_year, p_no, public.invoice_berlin_today(), 'app', p_cancels,
    jsonb_build_object('p', jsonb_build_object('name', s ->> 'business_name', 'addr', s ->> 'address', 'tax', coalesce(nullif(s ->> 'vat_id', ''), s ->> 'tax_number'), 'finanzamt', '', 'iban', s ->> 'iban', 'kleinu', kl),
      'j', j, 'c', jsonb_build_object('rows', rows || case when (p_snap ->> 'discount')::numeric > 0 then jsonb_build_array(jsonb_build_object('name', 'Rabatt', 'sub', '', 'qty', '', 'price', '', 'amount', -(p_snap ->> 'discount')::numeric)) else '[]' end,
      'net', net, 'vat', tot - net, 'total', tot), 'date', public.invoice_berlin_today()));
  insert into public.invoice_events (invoice_id, actor, event, data) values (r.id, p_uid, 'issued', jsonb_build_object('number', p_number, 'sha256', r.content_sha256, 'via', 'order'));
  perform set_config('razom.ws', '', true);
  return r.id;
end $$;

create or replace function public.razom_ws_issue(p_order text, p_type text, p_seller jsonb default '{}', p_due date default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare a public.order_accounts; s jsonb; b jsonb; kl boolean; sd date; due date; today date := public.invoice_berlin_today(); net numeric; snap jsonb; num record; inv uuid; d public.documents; o jsonb;
begin
  if p_type is null or p_type not in ('RE', 'QU') then raise exception 'RAZOM_WS:type'; end if;
  a := public.razom_ws_acc(p_order);
  if a.document_id is not null then raise exception 'RAZOM_WS:locked'; end if;
  if a.total <= 0 and a.subtotal > 0 then raise exception 'RAZOM_WS:zero'; end if;   -- Gutschein deckt alles: kein Entgelt, kein Beleg
  if a.total <= 0 then raise exception 'RAZOM_WS:items'; end if;
  if p_type = 'QU' and a.payment_status <> 'paid' then raise exception 'RAZOM_WS:not_paid'; end if;
  -- auch über den alten Rechnungsweg (Teil 44) darf es keine gültige Rechnung zu diesem Auftrag geben
  if exists (select 1 from public.invoices i where i.issuer_id = auth.uid() and i.order_id = p_order and i.kind <> 'credit_note' and coalesce(i.app_meta ->> 'kind', '') <> 'platform_fee'
               and not exists (select 1 from public.invoices c where c.cancels_invoice_id = i.id)) then raise exception 'RAZOM_WS:invoice_exists'; end if;
  select to_jsonb(x) into o from public.orders x where x.id::text = p_order;
  s := public.razom_ws_seller(auth.uid(), p_seller); b := public.razom_ws_buyer(p_order, a.buyer);
  kl := coalesce(a.small_business, (s ->> 'small_business')::boolean);
  sd := coalesce(a.service_date, public.razom_date(o ->> 'order_date'));
  if s ->> 'business_name' = '' or s ->> 'address' = '' or (s ->> 'tax_number' = '' and s ->> 'vat_id' = '') then raise exception 'RAZOM_WS:seller'; end if;
  if b ->> 'name' = '' then raise exception 'RAZOM_WS:buyer'; end if;
  if a.total >= 250 and (length(b ->> 'address') < 8 or b ->> 'address' !~ '\d{4,5}') then raise exception 'RAZOM_WS:buyer_address'; end if;   -- § 14 Abs. 4 UStG, §§ 33, 34a UStDV (wie Teil 119)
  if sd is null then raise exception 'RAZOM_WS:service_date'; end if;
  if p_type = 'RE' then
    due := coalesce(p_due, today + (s ->> 'payment_due_days')::integer);
    if due < today or due > today + 180 then raise exception 'RAZOM_WS:due'; end if;
  end if;
  net := case when kl then a.total else round(a.total / 1.19, 2) end;
  snap := jsonb_build_object('v', 1, 'type', p_type, 'date', today, 'due_date', due, 'service_date', sd, 'seller', s - 'invoice_prefix' - 'payment_due_days', 'buyer', b, 'small_business', kl,
    'items', (select jsonb_agg(jsonb_build_object('title', i.title, 'qty', i.qty, 'unit', i.unit, 'unit_price', i.unit_price, 'total', i.total, 'item_type', i.item_type, 'category', i.category) order by i.sort_order) from public.order_items i where i.order_id = p_order),
    'subtotal', a.subtotal, 'discount', a.discount + a.coupon_sum, 'coupon', a.coupon_sum, 'coupon_title', a.coupon_title, 'total', a.total, 'net', net, 'vat', a.total - net, 'payments', public.razom_ws_payments(p_order), 'paid', a.paid_sum);
  perform pg_advisory_xact_lock(hashtextextended('razom.invoice:' || auth.uid()::text, 0));
  select * into num from public.razom_ws_number(auth.uid(), p_type, s ->> 'invoice_prefix');
  snap := snap || jsonb_build_object('number', num.nr);
  inv := public.razom_ws_file(auth.uid(), p_order, p_type, num.nr, case when p_type = 'RE' then num.y end, case when p_type = 'RE' then num.n end, snap, due, null);
  insert into public.documents (owner_id, order_id, type, number, due_date, subtotal, discount, total, invoice_id, snapshot_json)
  values (auth.uid(), p_order, p_type, num.nr, due, a.subtotal, a.discount + a.coupon_sum, a.total, inv, snap) returning * into d;
  update public.order_accounts set document_id = d.id, service_date = sd, small_business = kl, buyer = b where order_id = p_order;
  if p_type = 'RE' then insert into public.tasks (owner_id, order_id, document_id, title, due_date) values (auth.uid(), p_order, d.id, 'Prüfen: ' || num.nr, due); end if;
  perform public.razom_ws_recalc(p_order, a.paid_sum > 0);
  return to_jsonb(d) - 'owner_id';
end $$;

-- ---------- 6. Einnahmen nach Kategorien ----------
-- p_basis 'ist'  = nach Zahlungseingang: jede Zahlung wird im Verhältnis der Positionen aufgeteilt (auch „Guthaben“, sobald es für einen Auftrag verwendet wird)
-- p_basis 'soll' = nach Belegdatum: Rechnungen und Quittungen, Stornos mindern den Zeitraum ihrer Ausstellung
-- Mahngebühren stehen nicht auf der Rechnung und zählen in beiden Fällen erst, wenn sie bezahlt sind. Trinkgeld ist nie Teil der Erlöse.
-- revenue = Leistungen + Zuschläge + Gebühren − Rabatte · total = revenue + Trinkgeld
create or replace function public.razom_income_cat(p_from date, p_to date, p_group text default 'month', p_basis text default 'ist', p_owner uuid default null, p_detail boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); tid uuid; g text := case when p_group in ('month', 'quarter', 'year') then p_group else 'month' end; soll boolean := coalesce(p_basis, '') = 'soll'; r jsonb;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid and role in ('translator', 'admin')) then raise exception 'RAZOM_WS:access'; end if;
  if p_owner is not null and p_owner <> uid and not public.razom_is_admin() then raise exception 'RAZOM_WS:access'; end if;
  if p_from is null or p_to is null or p_from > p_to or p_to - p_from > 3700 then raise exception 'RAZOM_WS:date'; end if;
  tid := coalesce(p_owner, uid);
  with
  acc as (select a.*, greatest(a.total, 0) as t from public.order_accounts a where a.owner_id = tid),
  -- Bestandteile eines Auftrags; ihre Summe ist der Rechnungsbetrag
  part as (
    select i.order_id, i.item_type, i.category, i.title, i.total as amt from public.order_items i join acc on acc.order_id = i.order_id where i.total <> 0
    union all select order_id, 'discount', 'discounts', 'Rabatt', -discount from acc where discount > 0
    union all select order_id, 'discount', 'discounts', coalesce(nullif(coupon_title, ''), 'Gutschein'), -coupon_sum from acc where coupon_sum > 0
  ),
  parts as (select p.*, row_number() over (partition by order_id order by amt desc, title, category) as rn from part p),
  pay as (
    select y.id, y.order_id, y.paid_at, y.method, y.amount, acc.t,
           coalesce(sum(y.amount) over (partition by y.order_id order by y.paid_at, y.created_at, y.id rows between unbounded preceding and 1 preceding), 0) as c0
      from public.order_payments y join acc on acc.order_id = y.order_id where y.deleted_at is null and y.amount > 0
  ),
  pay2 as (select pay.*, least(c0, t) as a0, least(c0 + amount, t) as a1 from pay),
  shares as (
    select q.id, q.order_id, q.paid_at, q.method, p.item_type, p.category, p.title, p.rn, q.a1 - q.a0 as due,
           round(q.a1 * p.amt / q.t, 2) - round(q.a0 * p.amt / q.t, 2) as s
      from pay2 q join parts p on p.order_id = q.order_id where q.t > 0 and q.a1 > q.a0
  ),
  ist as (   -- der Rundungsrest geht in die größte Position, damit die Summe genau der Zahlung entspricht
    select paid_at as d, order_id, item_type, category, title, method, s + case when rn = 1 then due - sum(s) over (partition by id) else 0 end as amt from shares
  ),
  extra as (   -- was über den Rechnungsbetrag hinaus gezahlt wurde, ist Mahngebühr; Zahlungen ohne Positionen bleiben offen ausgewiesen
    select paid_at as d, order_id, case when t > 0 then 'fee' else 'other' end as item_type, case when t > 0 then 'fees' else 'other' end as category,
           case when t > 0 then 'Mahngebühr' else 'Zahlung ohne Positionen' end as title, method, amount - (a1 - a0) as amt
      from pay2 where amount > a1 - a0
  ),
  doc as (   -- Belege: Positionen aus dem unveränderbaren Snapshot
    select (d.snapshot_json ->> 'date')::date as d, d.order_id, d.number, case when d.type = 'ST' then -1 else 1 end as sg, d.snapshot_json as j
      from public.documents d where d.owner_id = tid and d.type in ('RE', 'QU', 'ST')
  ),
  docl as (
    select doc.d, doc.order_id, coalesce(x ->> 'item_type', i.item_type, 'service') as item_type, coalesce(x ->> 'category', i.category, 'translation') as category, x ->> 'title' as title, doc.number as method, doc.sg * (x ->> 'total')::numeric as amt
      from doc cross join lateral jsonb_array_elements(doc.j -> 'items') x
      left join lateral (select o.item_type, o.category from public.order_items o where o.order_id = doc.order_id and o.title = x ->> 'title' and o.item_type <> 'discount' limit 1) i on true
    union all
    select d, order_id, 'discount', 'discounts', coalesce(nullif(j ->> 'coupon_title', ''), 'Rabatt'), number, -sg * (j ->> 'discount')::numeric from doc where (j ->> 'discount')::numeric > 0
  ),
  tip as (select y.paid_at as d, y.order_id, y.method, y.tip_amount as amt from public.order_payments y where y.owner_id = tid and y.deleted_at is null and y.tip_amount > 0),
  l as (
    select * from (
      select d, order_id, item_type, category, title, method, amt from ist where not soll
      union all select d, order_id, item_type, category, title, method, amt from extra where not soll or item_type = 'fee'
      union all select d, order_id, item_type, category, title, method, amt from docl where soll
      union all select d, order_id, 'tip', 'tips', 'Trinkgeld', method, amt from tip) u
     where amt <> 0 and d between p_from and p_to
  ),
  per as (select distinct public.razom_period(s::date, g) as p from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') s),
  agg as (
    select public.razom_period(l.d, g) as p, l.* from l
  ),
  sums as (
    select per.p, grouping(per.p) as tot,
      coalesce(sum(amt) filter (where category = 'translation'), 0) as translation, coalesce(sum(amt) filter (where category = 'forms_docs'), 0) as forms_docs,
      coalesce(sum(amt) filter (where category = 'appointments'), 0) as appointments, coalesce(sum(amt) filter (where item_type = 'service'), 0) as service,
      coalesce(sum(amt) filter (where item_type = 'surcharge'), 0) as surcharge, coalesce(sum(amt) filter (where item_type = 'fee'), 0) as fee,
      coalesce(sum(amt) filter (where item_type = 'discount'), 0) as discount, coalesce(sum(amt) filter (where item_type = 'other'), 0) as other,
      coalesce(sum(amt) filter (where item_type <> 'tip'), 0) as revenue, coalesce(sum(amt) filter (where item_type = 'tip'), 0) as tips, coalesce(sum(amt), 0) as total,
      coalesce(sum(amt) filter (where method = 'Guthaben'), 0) as from_credit
      from per left join agg on agg.p = per.p group by grouping sets ((per.p), ())
  )
  select jsonb_build_object('ok', true, 'from', p_from, 'to', p_to, 'group', g, 'basis', case when soll then 'soll' else 'ist' end, 'owner', tid,
    'periods', coalesce((select jsonb_agg(to_jsonb(s) - 'tot' order by s.p) from sums s where s.tot = 0), '[]'::jsonb),
    'totals', (select to_jsonb(s) - 'tot' - 'p' from sums s where s.tot = 1),
    -- bezahlt, aber ohne Rechnung oder Quittung: fehlt in der Sicht nach Belegdatum
    'undocumented', case when soll then coalesce((select sum(q.a1 - q.a0) from pay2 q join acc on acc.order_id = q.order_id where acc.document_id is null and q.paid_at between p_from and p_to), 0) else 0 end,
    'detail', case when p_detail then coalesce((select jsonb_agg(jsonb_build_object('d', z.d, 'order_id', z.order_id, 'number', z.number, 'item_type', z.item_type, 'category', z.category, 'title', z.title, 'method', z.method, 'amount', z.amt) order by z.d, z.order_id, z.number, z.amt desc)
        from (select l.d, l.order_id, l.item_type, l.category, l.title, l.amt, case when soll and l.item_type not in ('tip') and l.title <> 'Mahngebühr' then null else l.method end as method,
                     case when soll and l.item_type <> 'tip' and l.title <> 'Mahngebühr' then l.method else (select d.number from public.order_accounts a join public.documents d on d.id = a.document_id where a.order_id = l.order_id) end as number
                from l order by l.d limit 10000) z), '[]'::jsonb) end) into r;
  return r;
end $$;

-- ---------- 7. Rechte ----------
revoke all on function public.razom_income_cat(date, date, text, text, uuid, boolean) from public, anon, authenticated;
grant execute on function public.razom_income_cat(date, date, text, text, uuid, boolean) to authenticated;

notify pgrst, 'reload schema';

-- Prüfen (SQL Editor):
--   select item_type, category, name_de, unit, price, is_active from public.services_catalog order by sort_order;
--   select key, name_de from public.price_list where price = 0;
