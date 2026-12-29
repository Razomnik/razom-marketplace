-- Teil 187: Abschlusscode auf dem Server prüfen, freigegebene Nachweise ohne Prüfvermerk zeigen
--   1. order_codes: der Code liegt getrennt vom Auftrag; orders.completion_code bleibt leer.
--   2. razom_my_codes() für den Kunden, razom_complete_check() für den Dolmetscher (höchstens 5 Versuche).
--   3. orders_zz180_guard: ein bezahlter Auftrag gilt auch mit geprüftem Code als bestätigt.
--   4. razom_shared_docs(): freigegebene Nachweise mit festen Spalten statt Tabellenzugriff.
-- Vorhandene Codes werden verschoben, nichts geht verloren. Mehrfach ausführbar.
create table if not exists public.order_codes (
  order_id    text primary key,
  code        text not null,
  tries       int not null default 0,
  verified_at timestamptz,
  updated_at  timestamptz not null default now()
);
alter table public.order_codes enable row level security;   -- ohne Politik: nur über die Funktionen unten
revoke all on public.order_codes from public, anon, authenticated;
grant select, insert, update, delete on public.order_codes to service_role;

insert into public.order_codes (order_id, code)
select o.id::text, btrim(o.completion_code::text) from public.orders o where btrim(coalesce(o.completion_code::text, '')) <> ''
on conflict (order_id) do update set code = excluded.code;
alter table public.orders disable trigger user;
update public.orders set completion_code = null where completion_code is not null;
alter table public.orders enable trigger user;

create or replace function public.orders_zz187_code() returns trigger
  language plpgsql security definer set search_path = public as $$
declare c text; priv boolean := auth.uid() is null or public.razom_trusted() or public.razom_is_admin();
begin
  if tg_op = 'DELETE' then delete from public.order_codes where order_id = old.id::text; return null; end if;
  c := btrim(coalesce(new.completion_code::text, '')); new.completion_code := null;
  if c <> '' and (priv or auth.uid()::text = new.client_id::text) then
    insert into public.order_codes (order_id, code) values (new.id::text, left(c, 12))
    on conflict (order_id) do update set code = excluded.code, tries = 0, verified_at = null, updated_at = now() where order_codes.code <> excluded.code;
  elsif tg_op = 'UPDATE' and (new.status = 'offen' or new.translator_id is distinct from old.translator_id) then
    delete from public.order_codes where order_id = new.id::text;
  end if;
  return new;
end $$;
revoke all on function public.orders_zz187_code() from public, anon, authenticated;
drop trigger if exists orders_zz187_code on public.orders;
create trigger orders_zz187_code before insert or update on public.orders for each row execute function public.orders_zz187_code();
drop trigger if exists orders_zz187_code_del on public.orders;
create trigger orders_zz187_code_del after delete on public.orders for each row execute function public.orders_zz187_code();

-- Kunde: Codes der eigenen angenommenen Aufträge
create or replace function public.razom_my_codes() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(c.order_id, c.code), '{}'::jsonb) from public.orders o join public.order_codes c on c.order_id = o.id::text
   where auth.uid() is not null and o.client_id::text = auth.uid()::text and o.translator_id::text is distinct from auth.uid()::text and o.status = 'angenommen'
$$;
revoke all on function public.razom_my_codes() from public, anon;
grant execute on function public.razom_my_codes() to authenticated;

-- Dolmetscher: Code prüfen; nach der Online-Bestätigung des Kunden ist keiner nötig
create or replace function public.razom_complete_check(p_order text, p_code text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o record; c public.order_codes;
begin
  select x.translator_id::text as t, x.status, x.online_confirmed_at into o from public.orders x where x.id::text = p_order;
  if auth.uid() is null or not found or o.t is distinct from auth.uid()::text or o.status is distinct from 'angenommen' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if o.online_confirmed_at is not null then return jsonb_build_object('ok', true); end if;
  select * into c from public.order_codes where order_id = p_order for update;
  if not found then return jsonb_build_object('ok', false, 'reason', 'wrong'); end if;
  if c.verified_at is not null then return jsonb_build_object('ok', true); end if;
  if c.tries >= 5 then return jsonb_build_object('ok', false, 'reason', 'tries'); end if;
  if btrim(coalesce(p_code, '')) <> c.code then
    update public.order_codes set tries = tries + 1, updated_at = now() where order_id = p_order;
    return jsonb_build_object('ok', false, 'reason', case when c.tries >= 4 then 'tries' else 'wrong' end);
  end if;
  update public.order_codes set verified_at = now(), updated_at = now() where order_id = p_order;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_complete_check(text, text) from public, anon;
grant execute on function public.razom_complete_check(text, text) to authenticated;

-- Wächter aus Teil 180, ergänzt um den geprüften Code
create or replace function public.orders_zz180_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare me text := auth.uid()::text; o jsonb; n jsonb; fix jsonb := '{}'; log text[] := '{}'; k text;
begin
  if me is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  o := to_jsonb(old); n := to_jsonb(new);

  -- Einen offenen Streitfall entscheidet nur RAZOM
  if o ->> 'dispute_status' = 'open' then
    foreach k in array array['dispute_status', 'dispute_by', 'dispute_at', 'dispute_note'] loop
      if o ? k and (n -> k) is distinct from (o -> k) then fix := fix || jsonb_build_object(k, o -> k); log := log || k; end if;
    end loop;
  end if;

  if me is distinct from o ->> 'client_id' then
    -- Die Online-Bestätigung gibt nur der Kunde (beim Zurücklegen des Auftrags darf sie entfallen)
    if (n -> 'online_confirmed_at') is distinct from (o -> 'online_confirmed_at') and n ->> 'online_confirmed_at' is not null then
      fix := fix || jsonb_build_object('online_confirmed_at', o -> 'online_confirmed_at'); log := log || 'online_confirmed_at'::text;
    end if;
    -- Bezahlter Auftrag ohne Bestätigung des Kunden: die Meldung des Dolmetschers gilt als „Leistung erbracht“
    if o ->> 'payment_status' = 'escrow_held' and o ->> 'completion_confirmed_at' is null and o ->> 'online_confirmed_at' is null
       and not exists (select 1 from public.order_codes c where c.order_id = o ->> 'id' and c.verified_at is not null)
       and (n ->> 'completion_confirmed_at' is not null or n ->> 'payment_status' = 'paid_out' or n ->> 'status' in ('bezahlt', 'abgeschlossen')
            or (n -> 'payout_status') is distinct from (o -> 'payout_status')) then
      foreach k in array array['completion_confirmed_at', 'completed_at', 'paid_at', 'status', 'payment_status', 'payout_status', 'payout_due_at', 'payout_released_at', 'confirmed_by'] loop
        if o ? k then fix := fix || jsonb_build_object(k, o -> k); end if;
      end loop;
      if n ? 'service_done_at' and n ->> 'service_done_at' is null then fix := fix || jsonb_build_object('service_done_at', now()); end if;
      log := log || 'completion'::text;
    end if;
  end if;

  if fix <> '{}'::jsonb then
    new := jsonb_populate_record(new, fix);
    if log <> '{}' then perform public.razom_sec_log('tamper_blocked', 'warn', 'orders', o ->> 'id', jsonb_build_object('op', 'update', 'fields', to_jsonb(log))); end if;
  end if;
  return new;
end $$;

-- ---------- Nachweise ----------
create or replace function public.razom_shared_docs(p_id uuid)
  returns table (id uuid, translator_id uuid, kind text, title text, mime text, size_bytes int, status text, visibility text, valid_until date, storage_path text, created_at timestamptz)
  language sql stable security definer set search_path = public as $$
  select d.id, d.translator_id, d.kind, d.title, d.mime, d.size_bytes, d.status, d.visibility, d.valid_until, d.storage_path, d.created_at
    from public.translator_documents d
   where d.translator_id = p_id and d.status = 'approved'
     and ((d.visibility = 'public' and public.razom_tr_public(p_id)
            and not public.razom_doc_personal(d.title) and public.razom_pref_show(p_id, public.razom_doc_group(d.kind, d.title)))   -- wie Teil 182
          or (d.visibility = 'after_offer' and auth.uid() is not null and public.razom_tr_public(p_id) and public.razom_doc_client_ok(p_id))
          or (d.visibility in ('public', 'after_offer') and auth.uid() is not null and (p_id = auth.uid() or public.razom_is_admin())))
   order by d.created_at desc
$$;
revoke all on function public.razom_shared_docs(uuid) from public;
grant execute on function public.razom_shared_docs(uuid) to anon, authenticated;
drop policy if exists "td public read" on public.translator_documents;
drop policy if exists "td client read" on public.translator_documents;
revoke all on public.translator_documents from anon;
revoke select (id, translator_id, kind, title, mime, size_bytes, status, visibility, valid_until, storage_path, created_at) on public.translator_documents from anon;

notify pgrst, 'reload schema';
