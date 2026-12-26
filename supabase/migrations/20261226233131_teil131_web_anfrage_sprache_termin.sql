-- Teil 131: Anfrage ohne Registrierung – Name der Sprache bei „Andere Sprache“ (language_other) und Kennzeichen „noch kein Termin“
--           (no_appointment). Beide Felder sind freiwillig; sonst unverändert gegenüber Teil 130 (Website).
--           Rollen: Kunde / Dolmetscher = profiles.role (client / translator), seit Teil 75 gegen Selbständerung geschützt.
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
  if v_format not in ('vorort', 'telefon', 'video') then return jsonb_build_object('ok', false, 'reason', 'format'); end if;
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
    'event_address', case v_format when 'telefon' then 'Remote / Telefon' when 'video' then 'Remote / Video'
      else 'Nach Absprache (persönlich)' || case when v_city <> '' then ', ' || v_city else '' end end,
    'order_date', v_date, 'service_type', case v_format when 'telefon' then 'oral_phone' when 'video' then 'oral_video' else 'oral_onsite' end,
    'privacy_strict', true, 'web_request', true, 'web_consent_at', now(), 'web_consent_version', left(coalesce(p ->> 'consent_version', ''), 20),
    'health_consent_at', case when (p -> 'health') = 'true'::jsonb then now() end,
    'estimate_breakdown', jsonb_build_object('src', 'l67', 'pending', true, 'kind', 'unklar', 'web', true, 'items', '[]'::jsonb, 'min', 20, 'at', now()) || case when v_place <> '' then jsonb_build_object('place', v_place) else '{}'::jsonb end
      || case when v_none and v_date is null then jsonb_build_object('no_termin', true) else '{}'::jsonb end);
  -- nur vorhandene Spalten; Typen (uuid/text, date/text) übernimmt jsonb_populate_record
  select string_agg(quote_ident(column_name), ', ') into cols from information_schema.columns
    where table_schema = 'public' and table_name = 'orders' and r ? column_name;
  execute format('insert into public.orders (%1$s) select %1$s from jsonb_populate_record(null::public.orders, $1)', cols) using r;
  return jsonb_build_object('ok', true, 'id', v_id);
exception when unique_violation then return jsonb_build_object('ok', true, 'duplicate', true);
end $$;
revoke all on function public.razom_web_request(jsonb, text) from public, anon, authenticated;
grant execute on function public.razom_web_request(jsonb, text) to service_role;
