-- Teil 180: Härtung der Rechte
--   1. tg_accounts: welche Konten der Bot für welche Telegram-ID angelegt hat (nur Server); razom_tg_account() liest sie.
--   2. offers: Zuordnung eines Angebots ist fest; der Kunde ändert nur den Status.
--   3. razom_order_party: Nachrichten eines Auftrags liest nur, wer daran beteiligt ist (Angefragte erst nach der Übernahme).
--   4. orders: offener Streitfall und Abschluss bezahlter Aufträge.
--   5. translator_documents: ein freigegebener Nachweis, der sichtbarer oder umbenannt wird, geht zurück in die Prüfung.
--   6. Einmalige Zählung für den Admin im Sicherheitsprotokoll (nur Zahlen).
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.

-- ---------- 1. Telegram-Konten ----------
create table if not exists public.tg_accounts (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  telegram_id bigint not null,
  created_at  timestamptz not null default now()
);
create index if not exists tg_accounts_tg_idx on public.tg_accounts (telegram_id, created_at desc);
alter table public.tg_accounts enable row level security;   -- ohne Politik: nur der Server
revoke all on public.tg_accounts from public, anon, authenticated;
grant select, insert, update, delete on public.tg_accounts to service_role;

-- Bestand: Der Server hat Verknüpfung bzw. Zustimmung im selben Aufruf wie das Konto gespeichert.
-- Alles andere bleibt unverändert, wird aber nicht als Bot-Konto geführt.
insert into public.tg_accounts (user_id, telegram_id, created_at)
select u.id, substring(u.email from '^tg-(\d{1,15})@')::bigint, u.created_at
  from auth.users u join public.profiles p on p.id = u.id left join public.telegram_links l on l.user_id = u.id
 where u.email ~ '^tg-\d{1,15}@telegram\.razom\.invalid$'
   and (l.user_id is null or l.telegram_id::text = substring(u.email from '^tg-(\d{1,15})@'))
   and p.is_tg_guest
   and (p.guest_consent_at between u.created_at - interval '5 minutes' and u.created_at + interval '10 seconds'
        or l.linked_at between u.created_at - interval '5 minutes' and u.created_at + interval '10 seconds')
on conflict (user_id) do nothing;

create or replace function public.razom_tg_account(p_tg bigint) returns uuid
  language sql stable security definer set search_path = public as $$
  select a.user_id from public.tg_accounts a left join public.profiles p on p.id = a.user_id
   where a.telegram_id = p_tg and to_jsonb(p) ->> 'erased_at' is null
     and not exists (select 1 from public.telegram_links l where l.user_id = a.user_id and l.telegram_id <> p_tg)
   order by a.created_at desc limit 1
$$;
revoke all on function public.razom_tg_account(bigint) from public, anon, authenticated;
grant execute on function public.razom_tg_account(bigint) to service_role;

-- ---------- 2. Angebote ----------
create or replace function public.offers_a180_guard() returns trigger
  language plpgsql security definer set search_path = public as $$
declare me text := auth.uid()::text;
begin
  if me is null or public.razom_trusted() or public.razom_is_admin() then return new; end if;
  if old.translator_id::text = me then
    new.id := old.id; new.order_id := old.order_id; new.translator_id := old.translator_id; new.created_at := old.created_at;
  else
    -- Kunde des Auftrags: nur annehmen oder zurücklegen, der Rest gehört dem Dolmetscher
    new := jsonb_populate_record(old, jsonb_build_object('status', case when new.status in ('angenommen', 'zurueckgezogen') then new.status else old.status end));
  end if;
  return new;
end $$;
drop trigger if exists offers_a180_guard on public.offers;
create trigger offers_a180_guard before update on public.offers for each row execute function public.offers_a180_guard();

-- ---------- 3. Nachrichten ----------
create or replace function public.razom_order_party(p_order text) returns boolean
  language plpgsql stable security definer set search_path = public as $$
declare j jsonb; me text := auth.uid()::text;
begin
  if me is null or p_order is null then return false; end if;
  if public.razom_is_admin() then return true; end if;
  select jsonb_build_object('c', o.client_id::text, 't', o.translator_id::text, 'p', to_jsonb(o) ->> 'preferred_translator_id',
           'a', coalesce(to_jsonb(o) -> 'assigned_translators', 'null'::jsonb)::text)
    into j from public.orders o where o.id::text = p_order;
  if j is null then return false; end if;
  return coalesce(j ->> 'c' = me or j ->> 't' = me or position(me in coalesce(j ->> 'a', '')) > 0, false)
      or coalesce(j ->> 'p' = me and public.razom_is_operator(), false)          -- RAZOM selbst; andere Angefragte erst nach der Übernahme
      or (j ->> 't' is null and public.razom_has_offer(p_order));                -- Bieter nur, solange niemand beauftragt ist
end $$;

-- ---------- 4. Aufträge: Streitfall und Abschluss ----------
alter table public.orders add column if not exists online_confirmed_at timestamptz;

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
drop trigger if exists orders_zz180_guard on public.orders;
create trigger orders_zz180_guard before update on public.orders for each row execute function public.orders_zz180_guard();

-- ---------- 5. Nachweise ----------
create or replace function public.translator_documents_review() returns trigger
  language plpgsql security definer set search_path = public as $$
declare lvl constant text[] := array['hidden', 'after_offer', 'public'];
begin
  if auth.uid() is not null and not public.razom_is_admin() then
    new.status := old.status; new.review_note := old.review_note; new.reviewed_by := old.reviewed_by;
    new.reviewed_at := old.reviewed_at; new.kind := old.kind; new.valid_until := old.valid_until;
    if to_regprocedure('public.razom_mask_contacts(text)') is not null then new.title := public.razom_mask_contacts(new.title); end if;
    if old.status = 'approved' and (array_position(lvl, new.visibility) > array_position(lvl, old.visibility)
                                    or (new.title is distinct from old.title and new.visibility <> 'hidden')) then
      new.status := 'pending'; new.reviewed_by := null; new.reviewed_at := null;
    end if;
  elsif new.status is distinct from old.status then
    new.reviewed_by := auth.uid(); new.reviewed_at := now();
  end if;
  new.translator_id := old.translator_id; new.storage_path := old.storage_path;
  new.mime := old.mime; new.size_bytes := old.size_bytes; new.created_at := old.created_at;
  return new;
end $$;

-- Ohne Anmeldung nur die Angaben, die das öffentliche Profil zeigt (keine Prüfnotiz, kein Prüfer)
revoke select on public.translator_documents from anon;
grant select (id, translator_id, kind, title, mime, size_bytes, status, visibility, valid_until, storage_path, created_at) on public.translator_documents to anon;

-- ---------- 6. Zählung für den Admin (nur Zahlen, einmal) ----------
do $$
declare a int; b int; c int; d int := null; g int := null;
begin
  if exists (select 1 from public.security_audit_logs where kind = 'konten_pruefung_180') then return; end if;
  select count(*), count(*) filter (where t.user_id is null), count(*) filter (where t.user_id is null and l.user_id is not null)
    into a, b, c from auth.users u left join public.tg_accounts t on t.user_id = u.id left join public.telegram_links l on l.user_id = u.id
   where u.email ~* '@telegram\.razom\.invalid$';
  begin
    execute $q$ select count(distinct i.user_id) filter (where i.provider = 'email' and u.email !~* '\.invalid$'),
                       count(distinct i.user_id) filter (where i.provider = 'email' and exists (select 1 from auth.identities x where x.user_id = i.user_id and x.provider = 'google' and x.created_at > i.created_at))
                  from auth.identities i join auth.users u on u.id = i.user_id $q$ into d, g;
  exception when others then null; end;
  perform public.razom_sec_log('konten_pruefung_180', case when b > 0 then 'warn' else 'info' end, '', '',
    jsonb_build_object('telegram', a, 'unklar', b, 'unklar_verknuepft', c, 'email', d, 'email_dann_google', g));
end $$;

notify pgrst, 'reload schema';
