-- =====================================================================================
-- RAZOM · Teil 172: Beschreibung erst nach der Übernahme, Eingangsbestätigung beim Widerruf
-- 1) Börse: Beschreibung nie vor der Übernahme; volle Adresse nur für geprüfte Dolmetscher und nie bei Angaben zur Gesundheit (Art. 9 DSGVO).
-- 2) withdrawals: Versandstand der Eingangsbestätigung (§ 356a Abs. 4 BGB); verschickt withdrawalSweep im telegram-bot.
-- Mehrfach ausführbar.
-- =====================================================================================

-- ---------- 1. Börse ----------
create or replace function public.razom_market_orders() returns setof jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; o jsonb; addr text; plz text; w text; hide boolean; full_ok boolean; health boolean;
begin
  if not public.razom_market_access() then return; end if;
  -- Teil 172: volle Adresse nur für geprüfte Dolmetscher, auch wenn Ungeprüfte die Börse sehen dürfen
  full_ok := coalesce((select bool_and(s.show_full_address) from public.platform_settings s), true)
             and exists (select 1 from public.profiles p where p.id = auth.uid() and coalesce(p.is_verified, false));
  for r in select to_jsonb(x) j from public.orders x where (x.status = 'offen' or (x.status = 'awaiting_prepayment' and x.prepay_translator_id = auth.uid())) and x.translator_id is null
            and x.client_id is distinct from auth.uid() order by x.created_at desc nulls last limit 300 loop
    -- Teil 149: eigene Aufträge, die auf die Anzahlung warten, bleiben sichtbar (weiter ohne Kontakte)
    if r.j ->> 'status' = 'offen' and (not public.razom_market_listed(r.j) or not public.razom_wave_ok(r.j ->> 'id', auth.uid())) then continue; end if;
    addr := btrim(coalesce(r.j ->> 'event_address', ''));
    -- Teil 172: jeder Auftrag mit Angaben zur Gesundheit (Teil 144: nur weitergegebene) – ohne Straße und Kategorie
    health := r.j ->> 'health_consent_at' is not null;
    -- Web-Einwilligungen vor dem 28.12.2026 versprachen, die Straße zu verbergen: gilt unabhängig vom Schalter
    hide := not full_ok or health or (coalesce((r.j ->> 'web_request')::boolean, false) and coalesce(r.j ->> 'web_consent_version', '') < '2026-12-28');
    if hide and addr <> '' and addr !~* '^(remote|nach absprache)' then
      plz := substring(addr from '\m\d{5}\s+[^,]+$');
      addr := coalesce(plz, nullif(btrim(coalesce(r.j -> 'estimate_breakdown' ->> 'city', '')), ''), '');
    end if;
    foreach w in array regexp_split_to_array(coalesce(r.j ->> 'client_name', ''), '[^[:alpha:]]+') loop
      if length(w) >= 3 then addr := regexp_replace(addr, w, '…', 'gi'); end if;
    end loop;
    select coalesce(jsonb_object_agg(e.k, e.v), '{}'::jsonb) into o from jsonb_each(r.j) e(k, v)
     where e.k in ('id', 'created_at', 'status', 'service_type', 'language', 'order_date', 'event_time', 'pages_count', 'count_unit', 'requires_sworn',
                   'is_urgent', 'agreed_price', 'duration_minutes', 'estimate_min', 'estimate_max', 'required_translators_count', 'target_languages',
                   'team_parent_id', 'delivery_mode', 'category_key', 'is_pilot', 'is_b2b', 'estimated_chars_count', 'estimated_normzeilen',
                   'prepay_until', 'prepay_amount');
    if health or r.j ->> 'category_key' = 'arzt' then o := o - 'category_key'; end if;
    return next o || jsonb_build_object('event_address', addr, 'description', '',   -- Teil 172: Beschreibung erst nach der Übernahme
                                              'market_view', true);
  end loop;
end $$;
revoke all on function public.razom_market_orders() from public, anon;
grant execute on function public.razom_market_orders() to authenticated;

-- ---------- 2. Widerruf: Versandstand (nur der Server) ----------
alter table public.withdrawals add column if not exists receipt_sent_at timestamptz;
alter table public.withdrawals add column if not exists receipt_tries integer not null default 0;
alter table public.withdrawals add column if not exists admin_notified_at timestamptz;

create or replace function public.withdrawals_before_insert() returns trigger language plpgsql as $$
begin
  new.client_received_at := new.received_at;
  new.received_at := now();
  new.status := 'eingegangen'; new.handled_at := null; new.handled_note := null;
  new.receipt_sent_at := null; new.receipt_tries := 0; new.admin_notified_at := null;   -- Teil 172
  if auth.uid() is not null then new.user_id := auth.uid(); else new.user_id := null; end if;
  return new;
end $$;

-- ---------- 3. „Взять заказ“ in Telegram: ohne geprüftes Konto entscheidet zuerst der Admin im Bot ----------
-- Der Schalter bleibt im Admin-Bereich änderbar (Teil 136).
alter table public.platform_settings alter column unverified_link_take set default false;
update public.platform_settings set unverified_link_take = false where unverified_link_take;
