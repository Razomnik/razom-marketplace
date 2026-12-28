-- =====================================================================================================
-- RAZOM · Teil 160: Nutzertexte nach festen Regeln prüfen (ohne KI, ohne fremden Dienst, ohne Kosten)
--   Wo: Profil („Über mich“, Werbezeile), Kommentar zum Angebot, Auftrags-Chat bis zur Freigabe (razom_order_unlocked).
--       Nicht geprüft: Anfragen an RAZOM, Chat mit dem Inhaber, Texte des Admins.
--   Eindeutig (Aufforderung zum privaten Kontakt, ausgeschriebene Nummer, Zahlung an RAZOM vorbei): Stelle wird ausgeblendet.
--       Telefon, E-Mail, Links und @Namen blendet weiterhin razom_mask_contacts aus (Teil 51/52).
--   Zweifelhaft (Messenger erwähnt, Barzahlung, IBAN, Werbung): Text bleibt stehen und kommt auf die Liste des Admins.
--   text_reviews enthält nur den Verweis auf den Text, nie den Text selbst. Niemand wird automatisch gesperrt.
-- Muster für „eindeutig“ stehen gleich in L51_RX der App. Kann mehrmals ausgeführt werden.
-- =====================================================================================================

-- ---------- 1. Regeln ----------
create or replace function public.razom_text_rules() returns table (type text, hard boolean, re text)
  language sql immutable parallel safe set search_path = public as $$
  with w as (select '(?:whats\s?app|telegram|viber|instagram|insta|signal|facebook|ватс?апп?\w*|вотс?апп?\w*|вайбер\w*|телеграмм?\w*|телег[уеиі]|инстаграмм?\w*|інстаграм\w*|инст[уе])' as m,
                    '(?:null|eins|zwei|zwo|drei|vier|fünf|sechs|sieben|acht|neun|ноль|нуль|один|два|три|четыре|чотири|пять|п[’''ʼ]ять|шесть|шість|семь|сім|восемь|вісім|девять|дев[’''ʼ]ять|zero|one|two|three|four|five|six|seven|eight|nine)' as d)
  select 'contact_leakage', true, '\m' || d || '(?:[\s,.-]+' || d || '){6,}\M' from w
  union all select 'contact_leakage', true, '\m(?:пиши(?:те)?|напиши(?:те)?|пишіть|напишіть)\s+(?:мне\s+|мені\s+)?(?:в\s+личк\w*|в\s+лс|[ву]\s+приват\w*|в\s+особист\w*)\M'
  union all select 'contact_leakage', true, '\m(?:позвони|звони|зателефонуй|телефонуй)(?:те)?\s+(?:мне\s+|мені\s+)?напряму\w*'
  union all select 'contact_leakage', true, '\m(?:schreib(?:en\s+sie)?\s+mir\s+(?:doch\s+|bitte\s+)?privat|ruf(?:en\s+sie)?\s+mich\s+(?:bitte\s+)?direkt\s+an)\M'
  union all select 'contact_leakage', true, '\m(?:пиши(?:те)?|напиши(?:те)?|пишіть|напишіть|schreib(?:en\s+sie)?|write)\s+(?:мне\s+|мені\s+|mir\s+|me\s+)?(?:bitte\s+)?(?:в|у|на|per|auf|über|on|in)\s+' || m || '\M' from w
  union all select 'off_platform_payment', true, '\m(?:оплат\w*|заплат\w*|плат\w*|рассчита\w*|сплат\w*|розрахує\w*)\s+(?:\w+\s+){0,2}(?:мимо|в\s+обход|поза|повз)\s+(?:платформ\w*|razom|сервис\w*|сервіс\w*|приложени\w*|застосун\w*)'
  union all select 'off_platform_payment', true, '\m(?:an\s+(?:der\s+plattform|razom)\s+vorbei|schwarz)\s+(?:be)?zahl\w*'
  union all select 'contact_leakage', false, '\m' || m || '\M' from w
  union all select 'contact_leakage', false, '\m(?:мой|мій)\s+(?:номер\s+телефон\w*|телефон)\M|\mmeine\s+(?:handy|telefon)nummer\M'
  union all select 'off_platform_payment', false, '\m[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{4}){3,7}(?:\s?[A-Z0-9]{1,3})?\M'
  union all select 'off_platform_payment', false, '\m(?:наличн\w*|готівк\w*|bargeld|in\s+bar|bar\s+(?:be)?zahl\w*|pay\s?pal|пэйпал\w*|пейпал\w*|на\s+карт[уку]\s+пере[вк]\w*|western\s+union|ohne\s+rechnung|без\s+(?:комисси[ий]|комісі[їй])|мимо\s+(?:платформ\w*|сервис\w*))\M'
  union all select 'unsafe_or_spam', false, '\m(?:казино|casino|ставки\s+на\s+спорт|быстр\w+\s+заработ\w*|швидк\w+\s+заробіт\w*|schnell(?:es)?\s+geld|крипт\w*\s+инвест\w*|krypto\s?(?:invest|trading)\w*|кредит\s+без\s+(?:отказ\w*|відмов\w*)|kredit\s+ohne\s+schufa)\M'
$$;

/* Eindeutige Stellen ausblenden (p_soft = true: auch die zweifelhaften, wenn der Admin „Ausblenden“ wählt). */
create or replace function public.razom_text_clean(p text, p_soft boolean default false) returns text
  language plpgsql immutable set search_path = public as $$
declare s text := p; r record;
begin
  if coalesce(p, '') = '' then return p; end if;
  for r in select * from public.razom_text_rules() x where x.hard or p_soft loop
    s := regexp_replace(s, r.re, case r.type when 'contact_leakage' then '[Kontakt ausgeblendet]' else '[Text ausgeblendet]' end, 'gi');
  end loop;
  return s;
end $$;

/* Zweifelhafte Stellen: [{type, fragment}] */
create or replace function public.razom_text_hits(p text) returns jsonb
  language sql immutable set search_path = public as $$
  select coalesce(jsonb_agg(distinct jsonb_build_object('type', r.type, 'fragment', left(m.x[1], 80))), '[]'::jsonb)
    from public.razom_text_rules() r cross join lateral regexp_matches(coalesce(p, ''), '(' || r.re || ')', 'gi') m(x) where not r.hard
$$;
revoke all on function public.razom_text_rules(), public.razom_text_clean(text, boolean), public.razom_text_hits(text) from public, anon, authenticated;

-- ---------- 2. Liste für den Admin (nur Verweise) ----------
create table if not exists public.text_reviews (
  id          uuid primary key default gen_random_uuid(),
  source      text not null check (source in ('message', 'offer', 'profile')),
  ref_id      text not null,
  author_id   uuid,
  order_id    text,
  status      text not null default 'open' check (status in ('open', 'ok', 'hidden')),
  created_at  timestamptz not null default now(),
  decided_at  timestamptz,
  decided_by  uuid
);
create unique index if not exists text_reviews_open_uq on public.text_reviews (source, ref_id) where status = 'open';
create index if not exists text_reviews_created_idx on public.text_reviews (created_at desc);
alter table public.text_reviews enable row level security;
drop policy if exists text_reviews_t160_admin on public.text_reviews;
create policy text_reviews_t160_admin on public.text_reviews for select to authenticated using (public.razom_is_admin());
revoke all on public.text_reviews from public, anon, authenticated;
grant select on public.text_reviews to authenticated;

create or replace function public.razom_text_fields(p_source text) returns text[]
  language sql immutable set search_path = public as $$
  select case p_source when 'message' then array['content'] when 'offer' then array['note'] when 'profile' then array['bio_de', 'bio_ua', 'bio_ru', 'promo_tagline'] end
$$;
revoke all on function public.razom_text_fields(text) from public, anon, authenticated;

-- ---------- 3. Auslöser ----------
-- vor dem Speichern: eindeutige Stellen ausblenden
create or replace function public.razom_text160_before() returns trigger
  language plpgsql security definer set search_path = public as $$
declare src text := tg_argv[0]; j jsonb := to_jsonb(new); o jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) else '{}' end; m jsonb := '{}'; k text; c text;
begin
  if auth.uid() is not null and public.razom_is_admin() then return new; end if;
  if src = 'message' and (j ->> 'order_id' is null or public.razom_order_unlocked(j ->> 'order_id')) then return new; end if;
  foreach k in array public.razom_text_fields(src) loop
    if coalesce(j ->> k, '') = '' or j ->> k is not distinct from o ->> k then continue; end if;
    c := public.razom_text_clean(j ->> k);
    if c is distinct from j ->> k then m := m || jsonb_build_object(k, c) || case when src = 'message' then '{"contact_masked": true}'::jsonb else '{}' end; end if;
  end loop;
  if m <> '{}' then new := jsonb_populate_record(new, m); end if;
  return new;
end $$;

-- nach dem Speichern: Zweifelhaftes auf die Liste. Ein Fehler hier darf das Speichern nie verhindern.
create or replace function public.razom_text160_after() returns trigger
  language plpgsql security definer set search_path = public as $$
declare src text := tg_argv[0]; j jsonb := to_jsonb(new); o jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) else '{}' end; k text; hit boolean := false;
begin
  if auth.uid() is not null and public.razom_is_admin() then return null; end if;
  if src = 'profile' and coalesce(j ->> 'role', '') <> 'translator' then return null; end if;
  if src = 'message' and (j ->> 'order_id' is null or public.razom_order_unlocked(j ->> 'order_id')) then return null; end if;
  foreach k in array public.razom_text_fields(src) loop
    if coalesce(j ->> k, '') <> '' and j ->> k is distinct from o ->> k and public.razom_text_hits(j ->> k) <> '[]' then hit := true; end if;
  end loop;
  if hit then
    insert into public.text_reviews (source, ref_id, author_id, order_id)
      values (src, j ->> 'id', coalesce(j ->> 'sender_id', j ->> 'translator_id', case when src = 'profile' then j ->> 'id' end)::uuid, j ->> 'order_id')
      on conflict (source, ref_id) where status = 'open' do nothing;
  end if;
  return null;
exception when others then raise warning 'Teil 160: %', sqlerrm; return null;
end $$;
revoke all on function public.razom_text160_before(), public.razom_text160_after() from public, anon, authenticated;

do $$ declare x text[]; begin
  foreach x slice 1 in array array[['messages', 'message'], ['offers', 'offer'], ['profiles', 'profile']] loop
    if to_regclass('public.' || x[1]) is null then continue; end if;
    execute format('drop trigger if exists %I on public.%I', x[1] || '_zz160_before', x[1]);
    execute format('create trigger %I before insert or update on public.%I for each row execute function public.razom_text160_before(%L)', x[1] || '_zz160_before', x[1], x[2]);
    execute format('drop trigger if exists %I on public.%I', x[1] || '_zz160_after', x[1]);
    execute format('create trigger %I after insert or update on public.%I for each row execute function public.razom_text160_after(%L)', x[1] || '_zz160_after', x[1], x[2]);
  end loop;
end $$;

-- ---------- 4. Admin: ansehen und entscheiden ----------
create or replace function public.razom_text_row(p_source text, p_ref text) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare j jsonb;
begin
  if p_source = 'message' then select to_jsonb(x) into j from public.messages x where x.id::text = p_ref;
  elsif p_source = 'offer' then select to_jsonb(x) into j from public.offers x where x.id::text = p_ref;
  else select to_jsonb(x) into j from public.profiles x where x.id::text = p_ref; end if;
  return j;
end $$;
revoke all on function public.razom_text_row(text, text) from public, anon, authenticated;

create or replace function public.razom_text_reviews(p_done boolean default false) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare r record; j jsonb; txt text; h jsonb; res jsonb := '[]';
begin
  if not public.razom_is_admin() then raise exception 'RAZOM_TEXT:access'; end if;
  for r in select t.*, p.full_name, p.role from public.text_reviews t left join public.profiles p on p.id = t.author_id
            where (t.status = 'open') <> p_done order by t.created_at desc limit 100 loop
    j := public.razom_text_row(r.source, r.ref_id);
    select string_agg(distinct j ->> k, E'\n') into txt from unnest(public.razom_text_fields(r.source)) k where coalesce(j ->> k, '') <> '';
    h := public.razom_text_hits(txt);
    if not p_done and h = '[]' then continue; end if;   -- inzwischen vom Nutzer geändert oder gelöscht
    res := res || jsonb_build_object('id', r.id, 'source', r.source, 'status', r.status, 'created_at', r.created_at, 'decided_at', r.decided_at, 'order_id', r.order_id,
      'author', coalesce(r.full_name, ''), 'role', r.role, 'text', left(coalesce(txt, ''), 1500), 'hits', h);
  end loop;
  return res;
end $$;

create or replace function public.razom_text_review_set(p_id uuid, p_action text) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r public.text_reviews; j jsonb; k text; c text; tab text;
begin
  if not public.razom_is_admin() then raise exception 'RAZOM_TEXT:access'; end if;
  if p_action is null or p_action not in ('ok', 'hide') then raise exception 'RAZOM_TEXT:action'; end if;
  select * into r from public.text_reviews where id = p_id for update;
  if r.id is null or r.status <> 'open' then return jsonb_build_object('ok', false, 'reason', 'state'); end if;
  if p_action = 'hide' then
    j := public.razom_text_row(r.source, r.ref_id);
    tab := case r.source when 'message' then 'messages' when 'offer' then 'offers' else 'profiles' end;
    foreach k in array public.razom_text_fields(r.source) loop
      c := public.razom_text_clean(j ->> k, true);
      if c is distinct from j ->> k then execute format('update public.%I set %I = $1 where id::text = $2', tab, k) using c, r.ref_id; end if;
    end loop;
  end if;
  update public.text_reviews set status = case p_action when 'ok' then 'ok' else 'hidden' end, decided_at = now(), decided_by = auth.uid() where id = p_id;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.razom_text_reviews(boolean), public.razom_text_review_set(uuid, text) from public, anon;
grant execute on function public.razom_text_reviews(boolean), public.razom_text_review_set(uuid, text) to authenticated;

-- ---------- 5. Löschung: Konto gelöscht oder nach 90 Tagen ----------
create or replace function public.profiles_zz160_erased() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then delete from public.text_reviews where author_id = new.id; end if;
  return null;
end $$;
revoke all on function public.profiles_zz160_erased() from public, anon, authenticated;
drop trigger if exists profiles_zz160_erased on public.profiles;
create trigger profiles_zz160_erased after update on public.profiles for each row execute function public.profiles_zz160_erased();

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('razom-text-reviews-cleanup', '50 3 * * *', $job$ delete from public.text_reviews where created_at < now() - interval '90 days'; $job$);
  end if;
exception when others then raise notice 'RAZOM Teil 160: Zeitplan nicht angelegt (%).', sqlerrm; end $$;

notify pgrst, 'reload schema';
