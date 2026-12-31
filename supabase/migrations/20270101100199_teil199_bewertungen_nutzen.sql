-- =====================================================================================
-- RAZOM · Teil 199: Bewertungen mit Antwort und Meldung, interne Kundenbewertung, Nutzen-Index
--   1. reviews (Teil 138) erweitert: author_id, target_id, author_role, is_verified_order, status, reply_text, replied_at. Vorhandene Bewertungen bleiben.
--      status: published | flagged (gemeldet oder Text in Prüfung; Sterne bleiben sichtbar) | hidden. Wird aus hidden_at, Meldungen und comment_pending berechnet.
--      Kommentare mit Telefon, Adresse, Gesundheitsangaben oder Werbung stehen in comment_pending und erscheinen erst nach der Prüfung.
--      Ausgeblendet wird nur mit Grund: Spam, Beleidigung oder Rechtsverstoß, unabhängig von der Sternzahl (§ 5b Abs. 3 UWG).
--   2. client_ratings – interne Bewertung des Kunden durch den Dolmetscher. Eigene Tabelle, weil reviews öffentlich lesbar ist.
--      Start: AUS (platform_settings.client_ratings_on), erst nach Freigabe des Datenschutztextes einschalten.
--      Keine Sperre, keine Folge für Anfragen (Art. 22 DSGVO); Dolmetscher sehen nur einen neutralen Hinweis ab 3 Bewertungen von 2 Personen.
--   3. razom_value_eval – Nutzen-Index 0–100 aus vier offenen Teilen (12 Monate). Wird nicht gespeichert, ändert weder Börse noch Reihenfolge.
-- Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
do $$ begin
  if to_regprocedure('public.razom_text_rules()') is null or to_regclass('public.dispute_entries') is null then raise exception 'Teil 199: Teil 160 und 183 fehlen'; end if;
end $$;

-- ---------- 1. Bewertungen ----------
alter table public.reviews add column if not exists author_id uuid generated always as (client_id) stored;
alter table public.reviews add column if not exists target_id uuid generated always as (translator_id) stored;
alter table public.reviews add column if not exists author_role text not null default 'client';
alter table public.reviews add column if not exists is_verified_order boolean not null default true;
alter table public.reviews add column if not exists status text not null default 'published';
alter table public.reviews add column if not exists reply_text text not null default '';
alter table public.reviews add column if not exists replied_at timestamptz;
alter table public.reviews add column if not exists comment_pending text;
do $$ begin
  alter table public.reviews add constraint reviews_t199_ok check (author_role = 'client' and is_verified_order and status in ('published', 'flagged', 'hidden')
    and char_length(reply_text) <= 500 and char_length(coalesce(comment_pending, '')) <= 500);
exception when duplicate_object then null; end $$;
comment on column public.reviews.author_role is 'Immer client. Die Gegenrichtung (translator) steht nicht öffentlich in client_ratings.';
grant select (is_verified_order, reply_text, replied_at) on public.reviews to anon, authenticated;

create table if not exists public.review_flags (
  id          uuid primary key default gen_random_uuid(),
  review_id   uuid not null references public.reviews (id) on delete cascade,
  author_id   uuid references public.profiles (id) on delete set null,
  reason      text not null check (reason in ('spam', 'insult', 'illegal')),
  note        text not null default '' check (char_length(note) <= 500),
  decision    text check (decision in ('keep', 'hide')),
  created_at  timestamptz not null default now(),
  decided_at  timestamptz
);
create unique index if not exists review_flags_open on public.review_flags (review_id, author_id) where decision is null;
alter table public.review_flags enable row level security;
drop policy if exists review_flags_admin on public.review_flags;
create policy review_flags_admin on public.review_flags for select to authenticated using (public.razom_is_admin());
revoke all on public.review_flags from public, anon, authenticated;
grant select on public.review_flags to authenticated;
drop trigger if exists rate199_flags on public.review_flags;
create trigger rate199_flags before insert on public.review_flags for each row execute function public.razom_rate_trg('review_flag', 10, 20);

-- Was darf nicht öffentlich im Text stehen? Codes: contact | address | health | spam
create or replace function public.razom_review_issues(p_text text) returns text[]
  language sql stable security definer set search_path = public as $$
  select array_remove(array[
    case when public.razom_mask_contacts(x) is distinct from x or public.razom_text_clean(x) is distinct from x or x ~ '\m\d{3,5}[ /-]?\d{3,4}[ -]?\d{3,5}\M' then 'contact' end,
    case when x ~* '[[:alpha:]](straße|strasse|str\.|weg|platz|allee|gasse)\s*\d+' or x ~* '\m(straße|strasse|weg|platz|allee)\s+\d+' or x ~* '\m(ул\.|улица|улице|вул\.|вулиця|вулиці|проспект|пр-т)\s*[[:alpha:]]{3,}' or x ~ '\m\d{5}\s+[[:upper:]][[:alpha:]]{2,}' then 'address' end,
    case when public.razom_has_diagnosis(x) then 'health' end,
    case when exists (select 1 from jsonb_array_elements(public.razom_text_hits(x)) h where h ->> 'type' = 'unsafe_or_spam') then 'spam' end], null)
  from (select left(coalesce(p_text, ''), 1000)) v(x);
$$;
revoke all on function public.razom_review_issues(text) from public, anon;
grant execute on function public.razom_review_issues(text) to authenticated;

create or replace function public.reviews_a199_state() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' and btrim(new.comment) <> '' and cardinality(public.razom_review_issues(new.comment)) > 0 then
    new.comment_pending := new.comment; new.comment := '';
  end if;
  new.status := case when new.hidden_at is not null then 'hidden'
    when new.comment_pending is not null or exists (select 1 from public.review_flags f where f.review_id = new.id and f.decision is null) then 'flagged' else 'published' end;
  return new;
end $$;
revoke all on function public.reviews_a199_state() from public, anon, authenticated;
drop trigger if exists reviews_a199_state on public.reviews;
create trigger reviews_a199_state before insert or update on public.reviews for each row execute function public.reviews_a199_state();
update public.reviews set status = 'hidden' where hidden_at is not null and status <> 'hidden';

-- Eigene Bewertungen des Kunden: auch Text in Prüfung, Status und Grund (Art. 17 DSA: der Verfasser erfährt, warum etwas ausgeblendet ist)
create or replace function public.razom_my_reviews() returns jsonb
  language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('order_id', order_id, 'rating', rating, 'comment', coalesce(comment_pending, comment), 'pending', comment_pending is not null, 'created_at', created_at,
      'status', case when hidden_at is not null then 'hidden' else 'published' end, 'reason', case when hidden_at is not null then hidden_reason else '' end, 'reply_text', reply_text) order by created_at desc), '[]'::jsonb)
    from public.reviews where client_id = auth.uid();
$$;
revoke all on function public.razom_my_reviews() from public, anon;
grant execute on function public.razom_my_reviews() to authenticated;

-- Antwort: nur der bewertete Dolmetscher. Leer = Antwort entfernen. Kundendaten in der Antwort werden abgelehnt (Schweigepflicht).
create or replace function public.razom_review_reply(p_id uuid, p_text text) returns jsonb language plpgsql security definer set search_path = public as $$
declare x text := btrim(coalesce(p_text, '')); i text[];
begin
  if auth.uid() is null or not exists (select 1 from public.reviews where id = p_id and translator_id = auth.uid() and hidden_at is null) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if char_length(x) > 500 then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  i := public.razom_review_issues(x);
  if cardinality(i) > 0 then return jsonb_build_object('ok', false, 'reason', 'issues', 'issues', to_jsonb(i)); end if;
  perform public.razom_rate_guard('review_reply:' || auth.uid()::text, 20, 3600);
  update public.reviews set reply_text = x, replied_at = case when x <> '' then now() end where id = p_id;
  return jsonb_build_object('ok', true);
end $$;

-- Melden: jeder Angemeldete. Die Bewertung bleibt sichtbar, bis ein Mensch entschieden hat.
create or replace function public.razom_review_flag(p_id uuid, p_reason text, p_note text default '') returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if p_reason is null or p_reason not in ('spam', 'insult', 'illegal') then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if not exists (select 1 from public.reviews where id = p_id and hidden_at is null and client_id is distinct from auth.uid()) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  insert into public.review_flags (review_id, author_id, reason, note) values (p_id, auth.uid(), p_reason, left(btrim(coalesce(p_note, '')), 500)) on conflict (review_id, author_id) where decision is null do nothing;
  if not found then return jsonb_build_object('ok', false, 'reason', 'exists'); end if;
  update public.reviews set status = status where id = p_id;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.razom_review_queue() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'order_id', r.order_id, 'translator', coalesce(p.full_name, ''), 'rating', r.rating, 'comment', r.comment, 'pending', r.comment_pending,
      'issues', case when r.comment_pending is not null then to_jsonb(public.razom_review_issues(r.comment_pending)) end, 'reply_text', r.reply_text, 'created_at', r.created_at,
      'flags', coalesce((select jsonb_agg(jsonb_build_object('reason', f.reason, 'note', f.note, 'by', case when f.author_id = r.translator_id then 'translator' else 'other' end, 'at', f.created_at) order by f.created_at)
        from public.review_flags f where f.review_id = r.id and f.decision is null), '[]'::jsonb)) order by r.created_at desc)
    from public.reviews r left join public.profiles p on p.id = r.translator_id where r.status = 'flagged'), '[]'::jsonb);
end $$;

-- p_action: keep (Meldung unbegründet, sichtbar lassen / wieder zeigen) | hide (mit Grund) | publish / drop (Text in Prüfung zeigen / nur die Sterne lassen)
create or replace function public.razom_review_decide(p_id uuid, p_action text, p_reason text default '') returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_action is null or p_action not in ('keep', 'hide', 'publish', 'drop') then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  if p_action = 'hide' and coalesce(p_reason, '') not in ('spam', 'insult', 'illegal') then return jsonb_build_object('ok', false, 'reason', 'reason'); end if;
  if p_action in ('keep', 'hide') then update public.review_flags set decision = p_action, decided_at = now() where review_id = p_id and decision is null; end if;
  update public.reviews set hidden_at = case p_action when 'hide' then now() when 'keep' then null else hidden_at end,
      hidden_reason = case p_action when 'hide' then p_reason when 'keep' then '' else hidden_reason end,
      comment = case when p_action = 'publish' then coalesce(comment_pending, comment) else comment end,
      comment_pending = case when p_action in ('publish', 'drop') then null else comment_pending end where id = p_id;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.razom_review_reply(uuid, text), public.razom_review_flag(uuid, text, text), public.razom_review_queue(), public.razom_review_decide(uuid, text, text) from public, anon;
grant execute on function public.razom_review_reply(uuid, text), public.razom_review_flag(uuid, text, text), public.razom_review_queue(), public.razom_review_decide(uuid, text, text) to authenticated;

-- ---------- 2. Interne Kundenbewertung (Start: aus) ----------
alter table public.platform_settings add column if not exists client_ratings_on boolean not null default false;
comment on column public.platform_settings.client_ratings_on is 'Teil 199: Dolmetscher bewerten Kunden intern. Erst nach Freigabe des Datenschutztextes einschalten';
create table if not exists public.client_ratings (
  id            uuid primary key default gen_random_uuid(),
  order_id      text not null unique,
  author_id     uuid references public.profiles (id) on delete set null,
  target_id     uuid not null references public.profiles (id) on delete cascade,
  author_role   text not null default 'translator' check (author_role = 'translator'),
  punctuality   smallint not null check (punctuality between 1 and 5),
  communication smallint not null check (communication between 1 and 5),
  payment       smallint not null check (payment between 1 and 5),
  rating        numeric(3, 2) generated always as (round((punctuality + communication + payment) / 3.0, 2)) stored,
  note          text not null default '' check (char_length(note) <= 300),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index if not exists client_ratings_target on public.client_ratings (target_id);
create index if not exists client_ratings_author on public.client_ratings (author_id);
alter table public.client_ratings enable row level security;
drop policy if exists client_ratings_admin on public.client_ratings;
create policy client_ratings_admin on public.client_ratings for select to authenticated using (public.razom_is_admin());
revoke all on public.client_ratings from public, anon, authenticated;
grant select on public.client_ratings to authenticated;

create or replace function public.razom_client_ratings_on() returns boolean language sql stable security definer set search_path = public as $$ select exists (select 1 from public.platform_settings where client_ratings_on) $$;
revoke all on function public.razom_client_ratings_on() from public, anon;
grant execute on function public.razom_client_ratings_on() to authenticated;

create or replace function public.razom_client_rate(p_order text, p_punctuality integer, p_communication integer, p_payment integer, p_note text default '') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare o public.orders; c public.client_ratings; x text := btrim(coalesce(p_note, '')); i text[];
begin
  if auth.uid() is null then return jsonb_build_object('ok', false, 'reason', 'auth'); end if;
  if not public.razom_client_ratings_on() then return jsonb_build_object('ok', false, 'reason', 'off'); end if;
  select * into o from public.orders where id::text = p_order and translator_id::text = auth.uid()::text;
  if o.id is null or o.client_id is null or o.client_id::text = auth.uid()::text then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if not public.razom_order_done(o.status) or public.razom_order_start(to_jsonb(o)) > now() then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if not exists (select 1 from public.profiles where id::text = o.client_id::text and role = 'client' and erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  if not coalesce(p_punctuality between 1 and 5 and p_communication between 1 and 5 and p_payment between 1 and 5, false) or char_length(x) > 300 then return jsonb_build_object('ok', false, 'reason', 'input'); end if;
  i := array_remove(public.razom_review_issues(x), 'spam');
  if cardinality(i) > 0 then return jsonb_build_object('ok', false, 'reason', 'issues', 'issues', to_jsonb(i)); end if;
  select * into c from public.client_ratings where order_id = p_order for update;
  if c.id is not null and (c.author_id is distinct from auth.uid() or c.created_at < now() - interval '14 days') then return jsonb_build_object('ok', false, 'reason', 'locked'); end if;
  insert into public.client_ratings as r (order_id, author_id, target_id, punctuality, communication, payment, note)
    values (p_order, auth.uid(), o.client_id::text::uuid, p_punctuality, p_communication, p_payment, x)
    on conflict (order_id) do update set punctuality = excluded.punctuality, communication = excluded.communication, payment = excluded.payment, note = excluded.note, updated_at = now() where r.author_id = auth.uid();
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.razom_my_client_ratings() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('order_id', order_id, 'punctuality', punctuality, 'communication', communication, 'payment', payment, 'note', note, 'open', created_at > now() - interval '14 days')), '[]'::jsonb)
    from public.client_ratings where author_id = auth.uid() and public.razom_client_ratings_on();
$$;

-- Neutraler Hinweis je Anfrage: { auftrag: 'good' | 'clarify' }. Keine Zahl, kein Name, keine Notiz. Nur für Anfragen, die der Dolmetscher ohnehin sieht.
create or replace function public.razom_client_signals(p_orders text[]) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or not public.razom_client_ratings_on() or not exists (select 1 from public.profiles p where p.id = me and p.role = 'translator' and coalesce(p.is_verified, false) and not coalesce(p.suspended, false) and p.erased_at is null) then return '{}'::jsonb; end if;
  return coalesce((with m as materialized (select x ->> 'id' as id from public.razom_market_orders() x) select jsonb_object_agg(o.id::text, case when s.a >= 3.5 then 'good' else 'clarify' end)
    from public.orders o cross join lateral (select avg(c.rating) a, count(*) n, count(distinct c.author_id) k from public.client_ratings c where c.target_id::text = o.client_id::text and c.created_at > now() - interval '24 months') s
   where o.id::text = any (p_orders[1:100]) and s.n >= 3 and s.k >= 2
     and (o.translator_id::text = me::text or (o.translator_id is null and o.status = 'offen'
       and ((o.direct_request and o.preferred_translator_id::text = me::text) or (not coalesce(o.direct_request, false) and exists (select 1 from m where m.id = o.id::text)))))), '{}'::jsonb);
end $$;

create or replace function public.razom_client_ratings_admin(p_client uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return (select jsonb_build_object('ok', true, 'n', count(*), 'avg', round(avg(c.rating), 2), 'punctuality', round(avg(c.punctuality), 2), 'communication', round(avg(c.communication), 2), 'payment', round(avg(c.payment), 2),
      'items', coalesce(jsonb_agg(jsonb_build_object('order_id', c.order_id, 'by', coalesce(p.full_name, ''), 'rating', c.rating, 'punctuality', c.punctuality, 'communication', c.communication, 'payment', c.payment, 'note', c.note, 'created_at', c.created_at) order by c.created_at desc), '[]'::jsonb))
    from public.client_ratings c left join public.profiles p on p.id = c.author_id where c.target_id = p_client);
end $$;

-- Widerspruch oder Berichtigung (Art. 16, 17, 21 DSGVO): der Admin entfernt eine Bewertung
create or replace function public.razom_client_rating_delete(p_order text) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  delete from public.client_ratings where order_id = p_order; return jsonb_build_object('ok', found);
end $$;
revoke all on function public.razom_client_rate(text, integer, integer, integer, text), public.razom_my_client_ratings(), public.razom_client_signals(text[]), public.razom_client_ratings_admin(uuid), public.razom_client_rating_delete(text) from public, anon;
grant execute on function public.razom_client_rate(text, integer, integer, integer, text), public.razom_my_client_ratings(), public.razom_client_signals(text[]), public.razom_client_ratings_admin(uuid), public.razom_client_rating_delete(text) to authenticated;

-- ---------- 3. Nutzen-Index: letzte 12 Monate, 100 Punkte ----------
--   Aufträge   30: 1 Punkt je erledigtem Auftrag
--   Provision  30: 1 Punkt je 10 € Provision aus erledigten, nicht erstatteten Aufträgen
--   Bewertung  20: Durchschnitt 1–5 → 0–20; bis zur 3. Bewertung 10 (Mitte)
--   Disziplin  20: Anteil rechtzeitig abgeschlossener Aufträge (10) + 10 minus Rückgaben (je 2, unter 24 Std. je 4) und bestätigte Beschwerden (je 5)
create or replace function public.razom_value_eval(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r record; j jsonb; fin timestamptz; done integer := 0; ontime integer := 0; checked integer := 0; fee numeric := 0; rn integer; ra numeric; ret integer; late integer; comp integer;
  a numeric; b numeric; c numeric; d numeric; since timestamptz := now() - interval '12 months';
begin
  for r in select to_jsonb(o) - array['source_doc_base64', 'translated_doc_base64', 'ai_transcript'] as j, public.razom_order_start(jsonb_build_object('order_date', o.order_date, 'event_time', o.event_time)) as st, o.created_at
             from public.orders o where o.translator_id::text = p_id::text loop
    j := r.j; continue when coalesce(r.st, r.created_at) < since or coalesce(r.st, r.created_at) > now();
    fin := r.st + make_interval(mins => case when coalesce(j ->> 'duration_minutes', '') ~ '^\d+(\.\d+)?$' then (j ->> 'duration_minutes')::numeric::integer else 60 end) + interval '24 hours';
    if public.razom_order_done(j ->> 'status') then
      done := done + 1;
      if coalesce(j ->> 'payment_status', '') <> 'refunded' then fee := fee + greatest(coalesce(public.razom_num(j ->> 'platform_fee'), 0), 0); end if;
      if fin is not null and nullif(j ->> 'completed_at', '') is not null then checked := checked + 1; if (j ->> 'completed_at')::timestamptz <= fin then ontime := ontime + 1; end if; end if;
    elsif j ->> 'status' = 'angenommen' and fin < now() then checked := checked + 1; end if;   -- nie abgeschlossen
  end loop;
  select count(*), round(avg(v.rating), 2) into rn, ra from public.reviews v where v.translator_id = p_id and v.hidden_at is null;
  select count(*), count(*) filter (where t.hours_before < 24) into ret, late from public.translator_drops t where t.translator_id = p_id and t.created_at > since and t.hours_before is not null;   -- null = entschuldigt (Teil 198)
  select count(distinct e.dispute_id) into comp from public.dispute_entries e where e.to_user = p_id and e.kind in ('warning', 'restrict', 'block') and e.created_at > since;   -- nur von RAZOM bestätigte
  a := least(done, 30); b := least(floor(fee / 10), 30); c := case when rn < 3 then 10 else round((ra - 1) * 5) end;
  d := round(case when checked = 0 then 10 else 10.0 * ontime / checked end) + greatest(0, 10 - 2 * (ret - late) - 4 * late - 5 * comp);
  return jsonb_build_object('score', (a + b + c + d)::integer, 'points', jsonb_build_object('orders', a, 'commission', b, 'rating', c, 'discipline', d), 'max', '{"orders": 30, "commission": 30, "rating": 20, "discipline": 20}'::jsonb,
    'orders', done, 'commission', round(fee, 2), 'rating', ra, 'reviews', rn, 'on_time', ontime, 'checked', checked, 'returns', ret, 'late_returns', late, 'complaints', comp);
end $$;
revoke all on function public.razom_value_eval(uuid) from public, anon, authenticated;

create or replace function public.razom_my_value() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'translator' and p.erased_at is null) then return jsonb_build_object('ok', false, 'reason', 'access'); end if;
  return public.razom_value_eval(auth.uid()) || jsonb_build_object('ok', true, 'fee_zero', exists (select 1 from public.platform_settings where commission_flat_pct = 0));
end $$;

create or replace function public.razom_value_table() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  return jsonb_build_object('ok', true, 'fee_zero', exists (select 1 from public.platform_settings where commission_flat_pct = 0), 'items', coalesce((select jsonb_agg(public.razom_value_eval(p.id) || jsonb_build_object('id', p.id, 'name', coalesce(p.full_name, '')))
    from public.profiles p where p.role = 'translator' and coalesce(p.is_verified, false) and p.erased_at is null), '[]'::jsonb));
end $$;
revoke all on function public.razom_my_value(), public.razom_value_table() from public, anon;
grant execute on function public.razom_my_value(), public.razom_value_table() to authenticated;

-- ---------- 4. Auskunft, Löschung, Fristen ----------
do $$ begin
  if to_regprocedure('public.razom_my_data_export_t198()') is null then alter function public.razom_my_data_export() rename to razom_my_data_export_t198; end if;
  if to_regprocedure('public.razom_retention_run_t198()') is null then alter function public.razom_retention_run() rename to razom_retention_run_t198; end if;
end $$;
create or replace function public.razom_my_data_export() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_my_data_export_t198(); s text := auth.uid()::text;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  r := jsonb_set(r, '{data,client_ratings}', public.razom_rows('client_ratings', 'target_id::text = $1 or author_id::text = $1', s, array['author_id', 'target_id']));
  r := jsonb_set(r, '{data,review_flags}', public.razom_rows('review_flags', 'author_id::text = $1', s));
  if exists (select 1 from public.profiles where id = auth.uid() and role = 'translator') then r := jsonb_set(r, '{data,platform_value}', public.razom_value_eval(auth.uid())); end if;
  return r;
end $$;
create or replace function public.razom_retention_run() returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_retention_run_t198(); n integer; m integer;
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  delete from public.client_ratings where created_at < now() - interval '24 months'; get diagnostics n = row_count;
  delete from public.review_flags where decided_at < now() - interval '12 months'; get diagnostics m = row_count;
  return jsonb_set(r, '{deleted}', coalesce(r -> 'deleted', '{}'::jsonb) || jsonb_build_object('client_ratings', n, 'review_flags', m));
end $$;
revoke all on function public.razom_my_data_export_t198(), public.razom_retention_run_t198() from public, anon, authenticated;
revoke all on function public.razom_my_data_export(), public.razom_retention_run() from public, anon;
grant execute on function public.razom_my_data_export() to authenticated;
grant execute on function public.razom_retention_run() to authenticated, service_role;

-- läuft vor razom_t138_erase (Name), das danach den Bezug zum Kunden löst
create or replace function public.profiles_t199_erase() returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.reviews set comment_pending = null, reply_text = '', replied_at = null where client_id = new.id;
  delete from public.client_ratings where target_id = new.id;
  update public.client_ratings set author_id = null, note = '' where author_id = new.id;
  update public.review_flags set author_id = null, note = '' where author_id = new.id;
  return null;
end $$;
revoke all on function public.profiles_t199_erase() from public, anon, authenticated;
drop trigger if exists profiles_t199_erase on public.profiles;
create trigger profiles_t199_erase after update of erased_at on public.profiles for each row when (new.erased_at is not null and old.erased_at is null) execute function public.profiles_t199_erase();

notify pgrst, 'reload schema';
