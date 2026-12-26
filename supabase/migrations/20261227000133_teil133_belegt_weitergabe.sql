-- =====================================================================================
-- RAZOM · Teil 133: Anfrage ohne Registrierung – Belegung prüfen, annehmen oder an die Dolmetscher-Gruppe geben
--   1) orders: gewünschter Rückweg (WhatsApp / Telegram / Anruf), Telegram-Name, Ergebnis der Belegungsprüfung.
--   2) order_handovers: Aushang in der Gruppe. auto = der Kunde hat der Weitergabe zugestimmt; dann erhält ein Mitglied der
--      Gruppe die Kontaktdaten direkt nach der Bestätigung der Vertraulichkeit, ohne zweite Freigabe durch den Admin.
--   3) razom_web_take(): „Принять“ in Telegram – bestätigt die Anfrage und zieht einen offenen Aushang zurück.
--   4) razom_web_request(): zusätzlich Anschrift, Uhrzeit, „Telefon oder Video“ und Rückweg; alles freiwillig (ältere Formulare laufen
--      weiter, Pflichtfelder prüft das Formular). Sonst unverändert gegenüber Teil 131.
-- Mehrfach ausführbar (idempotent).
-- =====================================================================================
alter table public.orders add column if not exists contact_via text;
alter table public.orders add column if not exists contact_telegram text;
alter table public.orders add column if not exists web_busy text;

alter table public.order_handovers add column if not exists auto boolean not null default false;
alter table public.order_handovers add column if not exists group_chat text;
alter table public.order_handovers add column if not exists group_msg_id bigint;

create or replace function public.razom_web_take(p_order text, p_actor uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare st text; tid uuid; tname text; h record; g jsonb;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'admin') then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select status into st from public.orders where id::text = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'not_found'); end if;
  if coalesce(st, '') <> 'offen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  -- erst den Aushang sperren: wer gleichzeitig „Взять заказ“ drückt, war entweder schneller oder findet nichts mehr
  perform 1 from public.order_handovers where order_id = p_order for update;
  select status, taker_name into h from public.order_handovers where order_id = p_order and status <> 'offen' order by created_at desc limit 1;
  if found then return jsonb_build_object('ok', false, 'reason', h.status, 'name', h.taker_name); end if;
  with d as (delete from public.order_handovers where order_id = p_order and status = 'offen' returning group_chat, group_msg_id)
    select jsonb_build_object('chat', group_chat, 'msg', group_msg_id) into g from d where group_msg_id is not null limit 1;
  select id, full_name into tid, tname from public.profiles
   where id::text = (select default_translator_id::text from public.platform_settings where coalesce(default_translator_id::text, '') <> '' limit 1);
  if tid is null then select id, full_name into tid, tname from public.profiles where id = p_actor; end if;
  perform set_config('razom.trusted', '1', true);
  update public.orders set translator_id = tid, preferred_translator_id = tid, translator_name = coalesce(tname, ''), status = 'angenommen', accepted_at = now()
   where id::text = p_order;
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'group', g);
end $$;
revoke all on function public.razom_web_take(text, uuid) from public, anon, authenticated;
grant execute on function public.razom_web_take(text, uuid) to service_role;

create or replace function public.razom_web_request(p jsonb, p_ip_hash text default '')
  returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_id text := lower(coalesce(p ->> 'id', ''));
  v_name text := left(btrim(regexp_replace(coalesce(p ->> 'name', ''), '[[:cntrl:]]+', ' ', 'g')), 120);
  v_phone text := coalesce(p ->> 'phone', '');
  v_desc text := left(btrim(coalesce(p ->> 'description', '')), 1200);
  v_lang text := coalesce(p ->> 'language', '');
  v_mail text := lower(btrim(coalesce(p ->> 'email', '')));
  v_key text;                                                                        -- Kontakt für Zähler: Nummer oder E-Mail
  v_format text := coalesce(nullif(p ->> 'format', ''), 'vorort');
  v_city text := left(btrim(regexp_replace(coalesce(p ->> 'city', ''), '[^[:alpha:] .()/-]+', ' ', 'g')), 60);
  v_place text := left(btrim(regexp_replace(coalesce(p ->> 'place', ''), '[[:cntrl:]]+', ' ', 'g')), 100);
  v_other text := btrim(regexp_replace(coalesce(p ->> 'language_other', ''), '[[:space:][:cntrl:]]+', ' ', 'g'));   -- Teil 131
  v_none boolean := coalesce(p -> 'no_appointment', 'false'::jsonb) = 'true'::jsonb;                                -- Teil 131
  v_date date;
  v_time text := coalesce(p ->> 'time', '');                                                                         -- Teil 133
  v_street text := left(btrim(regexp_replace(coalesce(p ->> 'street', ''), '[[:cntrl:],<>]+', ' ', 'g')), 120);     -- Teil 133: Straße und Hausnummer
  v_zip text := case when coalesce(p ->> 'zip', '') ~ '^[0-9]{5}$' then p ->> 'zip' else '' end;                     -- Teil 133
  v_via text := coalesce(p ->> 'contact_via', '');                                                                   -- Teil 133: gewünschter Rückweg
  v_tg text := regexp_replace(btrim(coalesce(p ->> 'contact_telegram', '')), '^@', '');                              -- Teil 133: Telegram-Name (freiwillig)
  r jsonb; cols text;
begin
  if v_id !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('ok', false, 'reason', 'id'); end if;
  if length(v_name) < 2 or v_name ~* '(https?:|www\.|@)' then return jsonb_build_object('ok', false, 'reason', 'name'); end if;
  if v_phone = '' and v_mail <> '' then                                              -- Teil 130: Rückmeldung per E-Mail
    if length(v_mail) > 254 or v_mail !~ '^[^[:space:]@<>(),;:"\[\]\\]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$' then return jsonb_build_object('ok', false, 'reason', 'email'); end if;
    v_phone := null; v_key := v_mail;
  else
    if v_phone !~ '^\+[1-9][0-9]{7,14}$' then return jsonb_build_object('ok', false, 'reason', 'phone'); end if;
    v_mail := null; v_key := v_phone;
  end if;
  if v_format not in ('vorort', 'telefon', 'video', 'remote') then return jsonb_build_object('ok', false, 'reason', 'format'); end if;
  if v_street <> '' and (length(v_street) < 3 or public.razom_junk(v_street) or v_street ~* '(https?:|www\.|t\.me/)') then return jsonb_build_object('ok', false, 'reason', 'street'); end if;
  if v_time !~ '^(([01][0-9]|2[0-3]):[0-5][0-9])?$' then return jsonb_build_object('ok', false, 'reason', 'time'); end if;
  if v_via not in ('', 'whatsapp', 'telegram', 'anruf') then return jsonb_build_object('ok', false, 'reason', 'contact_via'); end if;
  if v_via <> 'telegram' then v_tg := ''; end if;
  if v_tg !~ '^([A-Za-z0-9_]{5,32})?$' then return jsonb_build_object('ok', false, 'reason', 'telegram'); end if;
  if length(v_desc) < 10 then return jsonb_build_object('ok', false, 'reason', 'description'); end if;
  if public.razom_junk(v_desc, true) or public.razom_junk(v_place) or v_place ~* '(https?:|www\.|t\.me/)' then return jsonb_build_object('ok', false, 'reason', 'junk'); end if;   -- Teil 111
  if v_lang not in ('Ukrainisch', 'Russisch', 'Deutsch', 'Andere Sprache') then return jsonb_build_object('ok', false, 'reason', 'language'); end if;
  if v_lang = 'Andere Sprache' and v_other <> '' then   -- Teil 131: Name der Sprache, damit er überall (Karte, Bot, Weitergabe) lesbar ist
    if length(v_other) not between 2 and 40 or v_other ~ '[0-9<>@:/\\.,;_#*]' or public.razom_junk(v_other) then return jsonb_build_object('ok', false, 'reason', 'language_other'); end if;
    v_lang := v_other;
  end if;
  if (p -> 'consent') is distinct from 'true'::jsonb then return jsonb_build_object('ok', false, 'reason', 'consent'); end if;
  if coalesce(p ->> 'date', '') <> '' then
    begin v_date := (p ->> 'date')::date; exception when others then return jsonb_build_object('ok', false, 'reason', 'date'); end;
    if v_date < (now() at time zone 'Europe/Berlin')::date or v_date > current_date + 730 then return jsonb_build_object('ok', false, 'reason', 'date'); end if;
  end if;

  -- gleiche ID erneut (Doppeltipp, Netz-Wiederholung): kein zweiter Auftrag
  if exists (select 1 from public.orders where id::text = v_id) then return jsonb_build_object('ok', true, 'duplicate', true); end if;

  -- Teil 111: gesperrte Nummer → gleiche Antwort wie bei zu vielen Anfragen (verrät die Sperre nicht)
  if exists (select 1 from public.spam_blocks s where s.phone = v_phone)
     or exists (select 1 from public.clients c where c.phone_norm = v_phone and c.is_blocked) then
    return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'blocked');
  end if;
  -- Teil 111: gleicher Text derselben Nummer, noch offen → kein zweiter Auftrag, keine zweite Meldung
  if exists (select 1 from public.orders o where o.web_request and (o.contact_phone = v_phone or lower(o.client_email) = v_mail) and o.status = 'offen'
             and lower(o.description) = lower(v_desc) and o.created_at > now() - interval '7 days') then
    return jsonb_build_object('ok', true, 'duplicate', true);
  end if;

  if coalesce(p_ip_hash, '') <> '' and (not public.razom_rate_hit('web:ip:h:' || p_ip_hash, 5, 3600) or not public.razom_rate_hit('web:ip:d:' || p_ip_hash, 10, 86400)) then
    return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'ip');
  end if;
  if not public.razom_rate_hit('web:tel:' || md5('razom-web:' || v_key), 3, 86400) then return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'phone'); end if;
  if not public.razom_rate_hit('web:all', 30, 3600) then return jsonb_build_object('ok', false, 'reason', 'rate', 'scope', 'all'); end if;

  r := jsonb_build_object(
    'id', v_id, 'created_at', now(), 'status', 'offen', 'client_name', v_name, 'contact_phone', v_phone, 'client_email', v_mail, 'language', v_lang,
    'description', v_desc, 
    'event_address', case v_format when 'telefon' then 'Remote / Telefon' when 'video' then 'Remote / Video' when 'remote' then 'Remote / Telefon oder Video'
      else case when v_street <> '' and v_city <> '' then v_street || ', ' || btrim(v_zip || ' ' || v_city) else 'Nach Absprache (persönlich)' || case when v_city <> '' then ', ' || v_city else '' end end end,
    'order_date', v_date, 'event_time', case when v_date is not null then nullif(v_time, '') end, 'contact_via', nullif(v_via, ''), 'contact_telegram', nullif(v_tg, ''), 'service_type', case v_format when 'telefon' then 'oral_phone' when 'remote' then 'oral_phone' when 'video' then 'oral_video' else 'oral_onsite' end,
    'privacy_strict', true, 'web_request', true, 'web_consent_at', now(), 'web_consent_version', left(coalesce(p ->> 'consent_version', ''), 20),
    'health_consent_at', case when (p -> 'health') = 'true'::jsonb then now() end,
    'estimate_breakdown', jsonb_build_object('src', 'l67', 'pending', true, 'kind', 'unklar', 'web', true, 'items', '[]'::jsonb, 'min', 20, 'at', now()) || case when v_place <> '' then jsonb_build_object('place', v_place) else '{}'::jsonb end
      || case when v_none and v_date is null then jsonb_build_object('no_termin', true) else '{}'::jsonb end
      || case when v_format = 'vorort' and v_city <> '' then jsonb_build_object('city', v_city) else '{}'::jsonb end);
  -- nur vorhandene Spalten; Typen (uuid/text, date/text) übernimmt jsonb_populate_record
  select string_agg(quote_ident(column_name), ', ') into cols from information_schema.columns
    where table_schema = 'public' and table_name = 'orders' and r ? column_name;
  execute format('insert into public.orders (%1$s) select %1$s from jsonb_populate_record(null::public.orders, $1)', cols) using r;
  return jsonb_build_object('ok', true, 'id', v_id);
exception when unique_violation then return jsonb_build_object('ok', true, 'duplicate', true);
end $$;
revoke all on function public.razom_web_request(jsonb, text) from public, anon, authenticated;
grant execute on function public.razom_web_request(jsonb, text) to service_role;
