-- RAZOM · Teil 229: Kunde / Profil löschen in der Verwaltung, ohne Abbruch durch Fremdschlüssel
--   * Nichts Aufbewahrungspflichtiges vorhanden: Anfragen mit allem, was daran hängt, Kundenkarte, Profil und Anmeldung (auth.users) werden ganz gelöscht.
--   * Rechnungen, Zahlungen, erledigte oder von anderen übernommene Aufträge, Widerruf, Beschwerde: DSGVO-Anonymisierung wie in Teil 82.
--     Belege und Auftragshistorie bleiben, Name, Kontaktdaten, Telegram und Anmeldung sind weg.
--   * In beiden Fällen sind E-Mail und Telefonnummer für eine neue Registrierung frei (auch in auth.identities).
-- Die Migration selbst löscht nichts. Mehrfach ausführbar.

-- ---------- 1. Anmeldung auflösen ----------
-- Die Zeile in auth.users bleibt nur als leere Hülle, wenn Belege darauf verweisen: ohne E-Mail, Telefon, Passwort, Google-Verknüpfung und Sitzung.
-- Festes Datum statt 'infinity': der Anmeldedienst kann 'infinity' nicht lesen.
create or replace function public.razom_auth_release(p_uid uuid) returns boolean
  language plpgsql security definer set search_path = public as $$
declare t text; setl text; n integer; v_left integer := 0;
begin
  if p_uid is null then return false; end if;
  foreach t in array array['identities', 'sessions', 'refresh_tokens', 'mfa_factors', 'one_time_tokens'] loop
    if to_regclass('auth.' || t) is null then continue; end if;
    begin execute format('delete from auth.%I where user_id::text = $1', t) using p_uid::text;
    exception when others then raise notice 'RAZOM 229 auth.%: %', t, sqlerrm; end;
  end loop;
  select string_agg(format('%I = %s', a.attname, v.val), ', ') into setl
    from (values ('email', 'null'), ('phone', 'null'), ('encrypted_password', ''''''), ('email_change', ''''''), ('phone_change', ''''''),
                 ('raw_user_meta_data', '''{}''::jsonb'), ('banned_until', '''2999-12-31''::timestamptz')) as v(col, val)
    join pg_attribute a on a.attrelid = 'auth.users'::regclass and a.attname = v.col and not a.attisdropped;
  begin
    execute 'update auth.users set ' || setl || ' where id = $1' using p_uid;
    select count(*) into v_left from auth.users where id = p_uid and (email is not null or phone is not null);
    if to_regclass('auth.identities') is not null then
      execute 'select count(*) from auth.identities where user_id::text = $1' into n using p_uid::text; v_left := v_left + n;
    end if;
  exception when others then raise notice 'RAZOM 229 auth.users: %', sqlerrm; return false; end;
  return v_left = 0;
end $$;
revoke all on function public.razom_auth_release(uuid) from public, anon, authenticated;

-- ---------- 2. Was muss bleiben? ----------
-- Leer = alles darf weg. Im Zweifel behalten: auch dann verschwinden Name, Kontaktdaten und Anmeldung.
create or replace function public.razom_erase_keep(p_uid uuid, p_card uuid) returns text[]
  language plpgsql stable security definer set search_path = public as $$
declare k text[] := '{}'; s text := p_uid::text; ids text[]; op text := public.razom_default_tr();
begin
  select coalesce(array_agg(id::text), '{}') into ids from public.orders where client_id::text = s or translator_id::text = s;
  if exists (select 1 from public.invoices i where i.issuer_id::text = s or i.buyer_id::text = s or i.order_id = any (ids))
     or exists (select 1 from public.documents d where d.owner_id::text = s or d.order_id = any (ids))
     or exists (select 1 from public.fee_statements f where f.translator_id::text = s or f.order_id = any (ids))
     or exists (select 1 from public.client_doc_requests d where d.status = 'erledigt' and d.kind in ('rechnung', 'quittung') and (d.client_id = p_card or d.profile_id = p_uid or d.order_id = any (ids)))
  then k := k || 'invoices'::text; end if;
  if exists (select 1 from public.order_payments p where p.owner_id::text = s or p.order_id = any (ids))
     or exists (select 1 from public.order_prepayments p where p.status in ('paid', 'refund_due', 'refunded', 'review') and (p.translator_id::text = s or p.client_id::text = s or p.order_id = any (ids)))
     or exists (select 1 from public.stripe_fees f where f.order_id = any (ids))
     or exists (select 1 from public.expenses e where e.user_id::text = s)
     or exists (select 1 from public.client_hour_packages h where h.price_eur > 0 and (h.client_id = p_card or h.profile_id = p_uid))
     or exists (select 1 from public.client_balance_log b where b.kind like 'prepay%' and (b.client_id = p_card or b.profile_id = p_uid))
     or exists (select 1 from public.clients c where c.id = p_card and coalesce(c.stripe_subscription_id, '') <> '')
     or exists (select 1 from public.orders o, lateral to_jsonb(o) j where o.id::text = any (ids) and (o.status = 'bezahlt' or j ->> 'pay_mark' = 'bezahlt' or j ->> 'paid_confirmed_at' is not null
          or coalesce(j ->> 'payment_status', '') in ('escrow_held', 'paid_out', 'invoice_open', 'invoice_paid', 'refunded')))
  then k := k || 'payments'::text; end if;
  -- Erledigt, oder ein anderer Mensch ist als Dolmetscher (bzw. Kunde) daran beteiligt
  if exists (select 1 from public.orders o where o.id::text = any (ids) and (public.razom_order_done(o.status) or o.translator_id::text = s or (o.translator_id is not null and o.translator_id::text is distinct from op)))
  then k := k || 'orders'::text; end if;
  if exists (select 1 from public.withdrawals w where w.user_id::text = s or w.order_id = any (ids)) then k := k || 'withdrawal'::text; end if;
  if exists (select 1 from public.disputes d where s in (d.opened_by::text, d.against_id::text) or d.order_id = any (ids)) then k := k || 'dispute'::text; end if;
  return k;
end $$;
revoke all on function public.razom_erase_keep(uuid, uuid) from public, anon, authenticated;

-- ---------- 3. Kundenkarte anonymisieren (bisher Teil von razom_erase_profile) ----------
create or replace function public.razom_erase_card(p_card uuid) returns integer
  language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  delete from public.client_coupons where client_id = p_card and not coalesce(is_used, false);
  get diagnostics n = row_count;
  perform public.razom_wipe_cols('clients', 'id', p_card::text, array['phone', 'email', 'telegram_username', 'street', 'house_number',
    'postal_code', 'city', 'birth_date', 'birth_date_set_at', 'extra_contacts', 'admin_note', 'referred_by_name', 'legacy_crm_id', 'appsheet_hash']);
  update public.clients set full_name = 'Gelöscht', gdpr_consent = false, gdpr_consent_source = '', is_blocked = true,
         sub_status = case when sub_status = 'active' then 'canceled' else sub_status end, erased_at = coalesce(erased_at, now())
   where id = p_card;
  return n;
end $$;
revoke all on function public.razom_erase_card(uuid) from public, anon, authenticated;

-- ---------- 4. Anonymisierung (Teil 82) ----------
-- Neu: Zahlungen, Widerruf und Beschwerde halten das leere Profil ebenfalls, und die Anmeldung gibt E-Mail und Nummer wirklich frei.
create or replace function public.razom_erase_profile(p_uid uuid, p_reason text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare
  s text := p_uid::text; cid uuid; tg bigint; n_buyer integer := 0; n_refs integer := 0; n_ord integer := 0; n_msg integer := 0; n_inv integer := 0; n_cpn integer := 0;
  wipe text[] := array['client_name', 'client_email', 'client_phone', 'contact_phone', 'event_address', 'address', 'description', 'notes',
                       'delivery_address', 'case_number', 'cost_center', 'review_text', 'ai_transcript', 'source_doc_base64', 'source_doc_name',
                       'event_title', 'cancel_note', 'dispute_note', 'translator_data'];
  setl text := ''; c text; files jsonb := '[]'::jsonb; r record; auth_deleted boolean := false; v_login boolean := true; v_keep text[] := '{}';
begin
  if p_uid is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if exists (select 1 from public.profiles where id = p_uid and role = 'admin') or exists (select 1 from public.admin_telegram where profile_id = p_uid) then
    return jsonb_build_object('ok', false, 'reason', 'admin_profile');
  end if;
  perform set_config('razom.trusted', '1', true);
  perform set_config('razom.sync', '1', true);
  select id into cid from public.clients where profile_id = p_uid;
  v_keep := public.razom_erase_keep(p_uid, cid);
  select telegram_id into tg from public.telegram_links where user_id = p_uid;

  -- Aufträge: offene künftige Termine stornieren, Personendaten leeren, Beträge bleiben
  if to_regclass('public.orders') is not null then
    for r in select column_name, is_nullable, data_type from information_schema.columns
              where table_schema = 'public' and table_name = 'orders' and column_name = any (wipe) and is_generated <> 'ALWAYS' loop
      if r.is_nullable = 'YES' then setl := setl || format('%I = null, ', r.column_name);
      elsif r.data_type in ('text', 'character varying') then setl := setl || format('%I = '''', ', r.column_name);
      end if;
    end loop;
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'orders' and column_name = 'estimate_breakdown') then
      setl := setl || 'estimate_breakdown = case when estimate_breakdown is null then null else (estimate_breakdown::jsonb - ''files'' - ''address'' - ''summary'')::jsonb end, ';
    end if;
    execute format('update public.orders set %s status = case when status in (''offen'', ''angenommen'') and coalesce(payment_status, '''') not in (''escrow_held'', ''paid_out'', ''invoice_open'', ''invoice_paid'') then ''storniert'' else status end where client_id::text = $1',
                   setl) using s;
    get diagnostics n_ord = row_count;
  end if;
  -- Nachrichten des Kunden: Inhalt entfernen
  if to_regclass('public.messages') is not null then
    for c in select column_name from information_schema.columns where table_schema = 'public' and table_name = 'messages' and column_name in ('content', 'text') loop
      execute format('update public.messages set %I = ''[gelöscht / deleted]'' where sender_id::text = $1', c) using s;
      get diagnostics n_msg = row_count;
    end loop;
  end if;
  -- Gutscheine: unbenutzte löschen, benutzte (Beleg zum Auftrag) bleiben ohne Personendaten
  if cid is not null then
    n_cpn := public.razom_erase_card(cid);
    delete from public.client_admin_notes where profile_id = p_uid;
  end if;
  delete from public.profile_change_requests where profile_id = p_uid;
  delete from public.order_reminders where recipient = s;
  delete from public.rate_limits where k like '%' || s || '%';
  if tg is not null then
    delete from public.tg_web_logins where telegram_id = tg;
    if to_regclass('public.bot_ai_chats') is not null then execute 'delete from public.bot_ai_chats where telegram_id = $1' using tg; end if;
  end if;
  delete from public.telegram_links where user_id = p_uid;
  delete from public.tg_accounts where user_id = p_uid;   -- Teil 229
  -- Rechnungen an diese Person? Dann bleibt der (anonymisierte) Profil-Datensatz als Bezug bestehen
  for r in select cl.relname as tbl, a.attname as col from pg_constraint k
             join pg_class cl on cl.oid = k.conrelid join pg_namespace ns on ns.oid = cl.relnamespace and ns.nspname = 'public'
             join pg_attribute a on a.attrelid = k.conrelid and a.attnum = k.conkey[1]
            where k.contype = 'f' and array_length(k.conkey, 1) = 1 and k.confrelid in ('public.profiles'::regclass, 'auth.users'::regclass)
              and cl.relname like '%invoice%' loop
    execute format('select count(*) from public.%I where %I = $1', r.tbl, r.col) into c using p_uid;
    n_inv := n_inv + c::int;
  end loop;
  -- Rechnungen, in denen die Person Käufer ist (kein Fremdschlüssel): bleiben unverändert, nur gezählt
  if to_regclass('public.invoices') is not null then
    begin execute 'select count(*) from public.invoices where buyer_id::text = $1' into c using s; n_buyer := c::int;
    exception when undefined_column then n_buyer := 0; end;
  end if;
  perform public.razom_wipe_cols('profiles', 'id', s, array['email', 'phone', 'address', 'city', 'postal_code', 'avatar_base64', 'birth_date',
    'iban', 'telegram_id', 'telegram_username', 'company_name', 'bio_de', 'bio_ua', 'bio_ru', 'street', 'house_number', 'billing_address',
    'contact_phone', 'referral_code', 'admin_note', 'stripe_customer_id', 'bic', 'account_holder', 'tax_number', 'vat_id']);
  update public.profiles set full_name = 'Gelöscht', gdpr_consent = false, erased_at = now() where id = p_uid;
  if cid is not null then update public.clients set profile_id = case when n_inv = 0 then null else profile_id end where id = cid; end if;
  if to_regclass('storage.objects') is not null then
    begin select coalesce(jsonb_agg(name), '[]'::jsonb) into files from storage.objects where (storage.foldername(name))[1] = s;
    exception when others then files := '[]'::jsonb; end;
  end if;
  perform public.razom_sec_log('gdpr_erase', 'high', 'profiles', s,
    jsonb_build_object('reason', left(coalesce(p_reason, ''), 40), 'orders', n_ord, 'messages', n_msg, 'coupons_deleted', n_cpn,
                       'invoices_kept', n_inv + n_buyer, 'files_left', jsonb_array_length(files)));
  -- Anmeldekonto: ohne Rechnungsbezug vollständig löschen (Profil folgt per Fremdschlüssel bzw. explizit), sonst sperren
  -- Aufträge behalten ihren Bezug (Buchungsbelege): Gibt es welche, bleibt das anonymisierte Profil bestehen –
  -- sonst könnte ein Fremdschlüssel mit ON DELETE CASCADE die Belege mitlöschen.
  if to_regclass('public.orders') is not null then
    execute 'select count(*) from public.orders where client_id::text = $1 or translator_id::text = $1' into c using s;
    n_refs := c::int;
  end if;
  if n_inv = 0 and n_refs = 0 and cardinality(v_keep) = 0 then
    begin
      delete from public.profiles where id = p_uid;
      execute 'delete from auth.users where id = $1' using p_uid;
      auth_deleted := true;
    exception when others then raise notice 'RAZOM erase auth.users: %', sqlerrm;
    end;
  end if;
  if not auth_deleted then v_login := public.razom_auth_release(p_uid); end if;
  perform set_config('razom.sync', '', true);
  perform set_config('razom.trusted', '', true);
  return jsonb_build_object('ok', true, 'orders_anonymised', n_ord, 'messages_cleared', n_msg, 'invoices_kept', n_inv + n_buyer,
                            'account_deleted', auth_deleted, 'login_removed', v_login, 'files', files);
end $$;
revoke all on function public.razom_erase_profile(uuid, text) from public, anon, authenticated;
grant execute on function public.razom_erase_profile(uuid, text) to service_role;

-- ---------- 5. Löschen in der Verwaltung ----------
create or replace function public.razom_client_remove(p_uid uuid, p_card uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare pr public.profiles; cid uuid := p_card; k text[]; ids text[] := '{}'; r record; res jsonb; n integer; n_ord integer := 0; was text := coalesce(current_setting('razom.trusted', true), '');
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_uid is not null then
    if p_uid = auth.uid() then return jsonb_build_object('ok', false, 'reason', 'self'); end if;
    select * into pr from public.profiles where id = p_uid for update;
    if pr.id is null and p_card is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
    if pr.role = 'admin' or p_uid::text = public.razom_default_tr() or exists (select 1 from public.admin_telegram where profile_id = p_uid) then
      return jsonb_build_object('ok', false, 'reason', 'admin_profile');
    end if;
    if cid is null then select id into cid from public.clients where profile_id = p_uid; end if;
    -- Erst klären, sonst verliert jemand Geld oder einen zugesagten Termin
    if exists (select 1 from public.orders o where o.translator_id = p_uid and o.status in ('angenommen', 'awaiting_prepayment')) then return jsonb_build_object('ok', false, 'reason', 'open_work'); end if;
    if exists (select 1 from public.orders o where p_uid in (o.client_id, o.translator_id) and to_jsonb(o) ->> 'payment_status' = 'escrow_held')
       or exists (select 1 from public.order_prepayments p join public.orders o on o.id::text = p.order_id where p_uid in (o.client_id, p.translator_id)
                    and (p.status in ('refund_due', 'review') or (p.status = 'paid' and not public.razom_order_done(o.status) and o.status <> 'storniert'))) then
      return jsonb_build_object('ok', false, 'reason', 'open_money');
    end if;
  end if;
  if exists (select 1 from public.clients where id = cid and sub_status = 'active' and sub_source = 'stripe') then return jsonb_build_object('ok', false, 'reason', 'open_sub'); end if;

  k := public.razom_erase_keep(p_uid, cid);
  perform set_config('razom.trusted', '1', true);

  if cardinality(k) = 0 then
    begin   -- alles oder nichts: klemmt doch noch ein Verweis, wird unten anonymisiert
      if pr.id is not null then
        select coalesce(array_agg(id::text), '{}') into ids from public.orders where client_id = p_uid;
        for r in select c.relname as tbl from pg_attribute a join pg_class c on c.oid = a.attrelid and c.relkind in ('r', 'p') and c.relnamespace = 'public'::regnamespace
                  where a.attname = 'order_id' and not a.attisdropped loop
          execute format('delete from public.%I where order_id::text = any ($1)', r.tbl) using ids;
        end loop;
        delete from public.orders where id::text = any (ids);
        get diagnostics n_ord = row_count;
        -- Übrige Verweise ohne eigene Löschregel: Protokolle und fremde Zeilen verlieren nur den Bezug, eigene Zeilen gehen mit
        for r in select c.relname as tbl, a.attname as col, not a.attnotnull as nullable from pg_constraint f
                   join pg_class c on c.oid = f.conrelid and c.relnamespace = 'public'::regnamespace join pg_attribute a on a.attrelid = f.conrelid and a.attnum = f.conkey[1]
                  where f.contype = 'f' and array_length(f.conkey, 1) = 1 and f.confdeltype in ('a', 'r') and f.confrelid in ('public.profiles'::regclass, 'auth.users'::regclass)
                    and c.relname <> 'profiles' loop
          if r.nullable and (r.tbl in ('orders', 'clients') or r.tbl like '%log%' or r.col like '%\_by') then
            execute format('update public.%I set %I = null where %I::text = $1', r.tbl, r.col, r.col) using p_uid::text;
          else
            execute format('delete from public.%I where %I::text = $1', r.tbl, r.col) using p_uid::text;
          end if;
        end loop;
        res := public.razom_erase_with_receipt(p_uid, 'admin');
        if coalesce((res ->> 'account_deleted')::boolean, false) is not true then raise exception 'RAZOM 229: Profil noch verknüpft'; end if;
        if n_ord > 0 then
          update public.erasure_receipts set deleted = deleted || jsonb_build_object('k', 'requests', 'n', n_ord)
           where account_code = public.razom_account_code(p_uid) and source = 'admin' and not deleted @> '[{"k": "requests"}]';
        end if;
      end if;
      delete from public.client_hour_packages where client_id = cid;
      delete from public.clients where id = cid;
      perform set_config('razom.trusted', was, true);
      return jsonb_build_object('ok', true, 'mode', 'deleted', 'profile', pr.id is not null, 'orders', n_ord, 'login_removed', true);
    exception when others then
      raise warning 'RAZOM 229: vollständig löschen nicht möglich (% %)', sqlstate, sqlerrm;
      k := array['linked']; res := null; n_ord := 0;
      perform set_config('razom.trusted', '1', true);
    end;
  end if;

  if pr.id is not null then
    res := public.razom_erase_with_receipt(p_uid, 'admin');
    if coalesce((res ->> 'ok')::boolean, false) is not true then perform set_config('razom.trusted', was, true); return res; end if;
  end if;
  if exists (select 1 from public.clients where id = cid and erased_at is null) then perform public.razom_erase_card(cid); end if;
  perform set_config('razom.trusted', was, true);
  select count(*) into n from public.orders where client_id = p_uid or translator_id = p_uid;
  return jsonb_build_object('ok', true, 'mode', 'anonymised', 'kept', to_jsonb(k), 'profile', pr.id is not null, 'orders', n, 'login_removed', coalesce((res ->> 'login_removed')::boolean, true));
end $$;
revoke all on function public.razom_client_remove(uuid, uuid) from public, anon, authenticated;

-- Bisherige Namen bleiben: auch eine noch offene ältere App löscht damit richtig
create or replace function public.crm_client_delete(p_client uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare c record;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select id, profile_id into c from public.clients where id = p_client;
  if c.id is null then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  return public.razom_client_remove(c.profile_id, c.id) || jsonb_build_object('uid', c.profile_id);
end $$;
revoke all on function public.crm_client_delete(uuid) from public, anon;
grant execute on function public.crm_client_delete(uuid) to authenticated;

create or replace function public.admin_delete_profile(p_id uuid, p_into uuid default null) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_id is null or p_id = auth.uid() then return jsonb_build_object('ok', false, 'reason', 'self'); end if;
  if not exists (select 1 from public.profiles where id = p_id) then return jsonb_build_object('ok', false, 'reason', 'missing'); end if;
  if p_into is not null then
    if p_into = p_id or not exists (select 1 from public.profiles where id = p_into) then return jsonb_build_object('ok', false, 'reason', 'target'); end if;
    return public.razom_merge_profile(p_id, p_into);
  end if;
  return public.razom_client_remove(p_id, null) || jsonb_build_object('uid', p_id);
end $$;
revoke all on function public.admin_delete_profile(uuid, uuid) from public, anon;
grant execute on function public.admin_delete_profile(uuid, uuid) to authenticated;
