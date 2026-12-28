-- =====================================================================================
-- RAZOM · Teil 163: Stufe eines Dolmetschers aus dem Profil vorschlagen
--   starter → verified → pro, dazu sworn (nur mit bestätigter Urkunde).
--   - razom_tier_eval: feste Regeln über Profilfelder, Nachweise, Aufträge und Bewertungen. Keine KI, Freitext wird nicht gelesen.
--   - razom_tier_check: Vorschlag lesen (Admin für alle, Dolmetscher nur für sich).
--   - razom_tier_set: die Stufe vergibt nur der Admin (Art. 22 DSGVO: keine automatische Entscheidung).
--   Die Stufe schaltet niemanden frei und ändert weder Börse noch Reihenfolge oder Preise.
--   Darf mehrfach laufen.
-- =====================================================================================

create table if not exists public.translator_tiers (
  translator_id uuid primary key references public.profiles (id) on delete cascade,
  tier          text not null default 'starter' check (tier in ('starter', 'verified', 'pro', 'sworn')),
  badges        text[] not null default '{}' check (badges <@ array['fast_responder', 'jobcenter_specialist']),
  decided_by    uuid,
  decided_at    timestamptz not null default now()
);
alter table public.translator_tiers enable row level security;
drop policy if exists translator_tiers_read on public.translator_tiers;
create policy translator_tiers_read on public.translator_tiers for select to authenticated using (translator_id = auth.uid() or public.razom_is_admin());
revoke all on public.translator_tiers from public, anon, authenticated;
grant select on public.translator_tiers to authenticated;   -- Schreiben nur über razom_tier_set

-- ---------- 1. Texte je fehlendem Punkt ----------
create or replace function public.razom_tier_text(p_code text) returns jsonb
  language sql immutable set search_path = public as $$
  select case p_code
    when 'steuernummer' then jsonb_build_object('de', 'Steuernummer eintragen', 'uk', 'вказати податковий номер (Steuernummer)', 'ru', 'указать налоговый номер (Steuernummer)')
    when 'id_verification' then jsonb_build_object('de', 'Ausweis zeigen (persönlich oder per Video, keine Kopie nötig)', 'uk', 'показати документ, що посвідчує особу (особисто або по відео, копія не потрібна)', 'ru', 'показать удостоверение личности (лично или по видео, копия не нужна)')
    when 'phone' then jsonb_build_object('de', 'Telefonnummer eintragen', 'uk', 'вказати номер телефону', 'ru', 'указать номер телефона')
    when 'address' then jsonb_build_object('de', 'Anschrift eintragen', 'uk', 'вказати адресу', 'ru', 'указать адрес')
    when 'languages' then jsonb_build_object('de', 'Sprachen auswählen', 'uk', 'вибрати мови', 'ru', 'выбрать языки')
    when 'partner_terms' then jsonb_build_object('de', 'Bedingungen für Dolmetscher akzeptieren', 'uk', 'прийняти умови для перекладачів', 'ru', 'принять условия для переводчиков')
    when 'sworn_certificate' then jsonb_build_object('de', 'Urkunde über die Beeidigung oder Ermächtigung hochladen, RAZOM prüft sie', 'uk', 'завантажити документ про присягу (Beeidigung / Ermächtigung), RAZOM його перевірить', 'ru', 'загрузить документ о присяге (Beeidigung / Ermächtigung), RAZOM его проверит')
    when 'b2_certificate' then jsonb_build_object('de', 'Nachweis Deutsch B2 oder höher hochladen', 'uk', 'завантажити підтвердження німецької B2 або вище', 'ru', 'загрузить подтверждение немецкого B2 или выше')
    when 'completed_orders' then jsonb_build_object('de', 'mindestens 10 erledigte Aufträge', 'uk', 'щонайменше 10 виконаних замовлень', 'ru', 'не менее 10 выполненных заказов')
    when 'client_reviews' then jsonb_build_object('de', 'mindestens 3 Bewertungen mit Durchschnitt ab 4,5', 'uk', 'щонайменше 3 відгуки із середньою оцінкою від 4,5', 'ru', 'не менее 3 отзывов со средней оценкой от 4,5')
    when 'late_returns' then jsonb_build_object('de', 'höchstens eine kurzfristige Rückgabe in 180 Tagen', 'uk', 'не більше однієї пізньої відмови за 180 днів', 'ru', 'не более одного позднего отказа за 180 дней')
  end;
$$;
revoke all on function public.razom_tier_text(text) from public, anon, authenticated;

-- Liste der Punkte als ein Satz je Sprache
create or replace function public.razom_tier_join(p_codes text[], p_lang text) returns text
  language sql immutable set search_path = public as $$
  select string_agg(public.razom_tier_text(c) ->> p_lang, '; ' order by n) from unnest(p_codes) with ordinality as u(c, n);
$$;
revoke all on function public.razom_tier_join(text[], text) from public, anon, authenticated;

-- Beeidigung nur mit Freigabe UND vorliegender Urkunde
create or replace function public.razom_tier_sworn(p jsonb) returns boolean
  language sql stable security definer set search_path = public as $$
  select coalesce((p ->> 'is_sworn')::boolean, false) and p ->> 'sworn_status' = 'approved'
     and (coalesce(p ->> 'sworn_doc_base64', '') <> ''
          or exists (select 1 from public.translator_documents d where d.translator_id = (p ->> 'id')::uuid and d.kind = 'sworn' and d.status = 'approved'
                       and (d.valid_until is null or d.valid_until >= (now() at time zone 'Europe/Berlin')::date)));
$$;
revoke all on function public.razom_tier_sworn(jsonb) from public, anon, authenticated;

-- ---------- 2. Regeln ----------
create or replace function public.razom_tier_eval(p_id uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  p jsonb; base text[] := '{}'; pro text[] := '{}'; miss text[]; badges text[] := '{}'; tier text; act boolean; sworn boolean; claim boolean; b2 boolean;
  done integer; rn integer; ra numeric; late integer; jc integer; fast_n integer; fast_m numeric; claimed integer := 0; checked integer := 0; pend integer;
  nm jsonb := '{"starter":{"de":"Einstieg","uk":"Початковий","ru":"Начальный"},"verified":{"de":"Geprüft","uk":"Перевірений","ru":"Проверенный"},"pro":{"de":"Profi","uk":"Профі","ru":"Профи"},"sworn":{"de":"Beeidigt","uk":"Присяжний","ru":"Присяжный"}}';
  note jsonb := '{}'; nxt jsonb := '{}'; l text; hit jsonb; none jsonb;
begin
  select to_jsonb(x) into p from public.profiles x where x.id = p_id and x.role = 'translator';
  if p is null then return null; end if;
  sworn := public.razom_tier_sworn(p); claim := coalesce((p ->> 'is_sworn')::boolean, false);
  b2 := coalesce((p ->> 'b2_checked')::boolean, false);
  act := coalesce((p ->> 'is_verified')::boolean, false) and not coalesce((p ->> 'suspended')::boolean, false);

  -- Geprüft: Pflichtangaben und Ausweis
  if not coalesce((p ->> 'has_tax_number')::boolean, false) or btrim(coalesce(p ->> 'tax_number', '')) = '' then base := base || 'steuernummer'::text; end if;
  if not coalesce((p ->> 'id_checked')::boolean, false) then base := base || 'id_verification'::text; end if;
  if btrim(coalesce(p ->> 'phone', '')) = '' then base := base || 'phone'::text; end if;
  if btrim(coalesce(p ->> 'city', '')) = '' or (btrim(coalesce(p ->> 'address', '')) = '' and btrim(coalesce(p ->> 'street', '')) = '') then base := base || 'address'::text; end if;
  if btrim(coalesce(p ->> 'languages', '')) in ('', '[]', '{}', '""') then base := base || 'languages'::text; end if;
  if p ->> 'partner_terms_accepted_at' is null then base := base || 'partner_terms'::text; end if;

  -- Profi: Deutsch, Erfahrung, Bewertungen, Zuverlässigkeit
  select count(*), count(*) filter (where concat_ws(' ', o.j -> 'estimate_breakdown' ->> 'place', o.j ->> 'event_address') ~* 'job[ -]?center')
    into done, jc from (select jsonb_build_object('estimate_breakdown', to_jsonb(x) -> 'estimate_breakdown', 'event_address', to_jsonb(x) -> 'event_address') as j
      from public.orders x where x.translator_id::text = p_id::text and public.razom_order_done(x.status)) o;
  select count(*), round(avg(v.rating), 2) into rn, ra from public.reviews v where v.translator_id = p_id and v.hidden_at is null;
  select count(*) into late from public.translator_drops d where d.translator_id = p_id and d.created_at > now() - interval '180 days' and d.hours_before < 24;
  if not (b2 or sworn) then pro := pro || 'b2_certificate'::text; end if;
  if done < 10 then pro := pro || 'completed_orders'::text; end if;
  if rn < 3 or coalesce(ra, 0) < 4.5 then pro := pro || 'client_reviews'::text; end if;
  if late > 1 then pro := pro || 'late_returns'::text; end if;

  tier := case when cardinality(base) > 0 then 'starter' when sworn then 'sworn' when cardinality(pro) > 0 then 'verified' else 'pro' end;
  miss := case tier when 'starter' then base when 'verified' then pro else '{}'::text[] end;
  if claim and not sworn then miss := miss || 'sworn_certificate'::text; end if;

  -- Abzeichen nur aus eigenen Aufträgen der Plattform
  if jc >= 5 then badges := badges || 'jobcenter_specialist'::text; end if;
  select count(*), percentile_cont(0.5) within group (order by m) into fast_n, fast_m from (
    select extract(epoch from f.created_at - o.created_at) / 60 as m from public.offers f join public.orders o on o.id::text = f.order_id::text
     where f.translator_id::text = p_id::text and f.created_at > now() - interval '180 days' and f.created_at >= o.created_at
    union all
    select extract(epoch from o.accepted_at - o.created_at) / 60 from public.orders o
     where o.translator_id::text = p_id::text and o.direct_request and o.accepted_at > now() - interval '180 days' and o.accepted_at >= o.created_at
       and not exists (select 1 from public.offers f where f.order_id::text = o.id::text and f.translator_id::text = p_id::text)) q;
  if fast_n >= 5 and fast_m <= 60 then badges := badges || 'fast_responder'::text; end if;

  -- Sicherheit = Anteil der eigenen Angaben, die RAZOM schon geprüft hat
  if not ('steuernummer' = any (base)) then claimed := claimed + 1; if coalesce((p ->> 'tax_verified')::boolean, false) then checked := checked + 1; end if; end if;
  if claim then claimed := claimed + 1; if sworn then checked := checked + 1; end if; end if;
  select count(*) into pend from public.translator_documents d where d.translator_id = p_id and d.status = 'pending';
  claimed := claimed + pend;

  hit := '{"de":"Vorschlag „%s“: alle Bedingungen dieser Stufe sind erfüllt.","uk":"Пропозиція «%s»: усі умови рівня виконані.","ru":"Предложение «%s»: все условия уровня выполнены."}';
  none := '{"de":"Alles ist da, höhere Stufe nicht nötig.","uk":"Усе є, для вищого рівня нічого не бракує.","ru":"Всё есть, ничего дополнять не нужно."}';
  foreach l in array array['de', 'uk', 'ru'] loop
    nxt := nxt || jsonb_build_object(l, case when cardinality(miss) = 0 then none ->> l else public.razom_tier_join(miss, l) end);
    note := note || jsonb_build_object(l, case when tier = 'starter'
        then case l when 'de' then 'Vorschlag „Einstieg“: es fehlen noch Pflichtangaben.' when 'uk' then 'Пропозиція «Початковий»: ще бракує обов’язкових даних.' else 'Предложение «Начальный»: не хватает обязательных данных.' end
        else format(hit ->> l, nm -> tier ->> l) end
      || case when claim and not sworn then case l when 'de' then ' Beeidigung angegeben, aber ohne bestätigte Urkunde.' when 'uk' then ' Присяга вказана, але документ не підтверджено.' else ' Присяга указана, но документ не подтверждён.' end else '' end
      || case when pend > 0 then case l when 'de' then format(' Ungeprüfte Nachweise: %s.', pend) when 'uk' then format(' Неперевірені документи: %s.', pend) else format(' Непроверенные документы: %s.', pend) end else '' end);
  end loop;

  return jsonb_build_object('recommended_tier', tier, 'confidence', case when claimed = 0 then 1 else round(checked::numeric / claimed, 2) end,
    'ready_for_activation', cardinality(base) = 0 and not coalesce((p ->> 'suspended')::boolean, false), 'missing_requirements', to_jsonb(miss),
    'badges_to_grant', to_jsonb(badges), 'admin_note', note, 'next_step_for_translator', nxt,
    'missing', (select coalesce(jsonb_agg(public.razom_tier_text(c) || jsonb_build_object('code', c) order by n), '[]'::jsonb) from unnest(miss) with ordinality u(c, n)),
    'facts', jsonb_build_object('orders', done, 'reviews', rn, 'rating', ra, 'late_returns', late, 'jobcenter', jc, 'claimed', claimed, 'checked', checked),
    'active', act, 'sworn_proved', sworn);
end $$;
revoke all on function public.razom_tier_eval(uuid) from public, anon, authenticated;

-- ---------- 3. Lesen ----------
create or replace function public.razom_tier_check(p_profile uuid default null) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare tid uuid := coalesce(p_profile, auth.uid()); adm boolean := public.razom_is_admin(); r jsonb; t public.translator_tiers; cur text;
begin
  if auth.uid() is null or (tid is distinct from auth.uid() and not adm) then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  r := public.razom_tier_eval(tid);
  if r is null then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
  select * into t from public.translator_tiers where translator_id = tid;
  -- vergeben gilt nur, solange das Konto freigeschaltet und die Beeidigung belegt ist
  cur := case when t.tier is null or not (r ->> 'active')::boolean then 'starter' when t.tier = 'sworn' and not (r ->> 'sworn_proved')::boolean then 'verified' else t.tier end;
  r := r || jsonb_build_object('ok', true, 'tier', cur, 'badges', case when (r ->> 'active')::boolean then to_jsonb(coalesce(t.badges, '{}')) else '[]'::jsonb end, 'decided_at', t.decided_at);
  return case when adm then r else r - 'admin_note' - 'confidence' end;
end $$;
revoke all on function public.razom_tier_check(uuid) from public, anon;
grant execute on function public.razom_tier_check(uuid) to authenticated;

-- ---------- 4. Vergeben (nur Admin) ----------
create or replace function public.razom_tier_set(p_profile uuid, p_tier text, p_badges text[] default '{}') returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb; b text[];
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  if p_tier is null or p_tier not in ('starter', 'verified', 'pro', 'sworn') or not (coalesce(p_badges, '{}') <@ array['fast_responder', 'jobcenter_specialist']) then
    return jsonb_build_object('ok', false, 'reason', 'invalid'); end if;
  r := public.razom_tier_eval(p_profile);
  if r is null then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
  if not (r ->> 'active')::boolean then return jsonb_build_object('ok', false, 'reason', 'unverified'); end if;
  if p_tier = 'sworn' and not (r ->> 'sworn_proved')::boolean then return jsonb_build_object('ok', false, 'reason', 'no_sworn_doc'); end if;
  select coalesce(array_agg(distinct x order by x), '{}') into b from unnest(coalesce(p_badges, '{}')) x;
  insert into public.translator_tiers as t (translator_id, tier, badges, decided_by, decided_at) values (p_profile, p_tier, b, auth.uid(), now())
  on conflict (translator_id) do update set tier = excluded.tier, badges = excluded.badges, decided_by = excluded.decided_by, decided_at = now();
  return public.razom_tier_check(p_profile);
end $$;
revoke all on function public.razom_tier_set(uuid, text, text[]) from public, anon;
grant execute on function public.razom_tier_set(uuid, text, text[]) to authenticated;

-- ---------- 5. DSGVO: Löschen und Datenkopie ----------
create or replace function public.razom_t163_erase() returns trigger
  language plpgsql security definer set search_path = public as $$
begin
  if new.erased_at is not null and old.erased_at is null then delete from public.translator_tiers where translator_id = new.id; end if;
  return new;
end $$;
revoke all on function public.razom_t163_erase() from public, anon, authenticated;
drop trigger if exists razom_t163_erase on public.profiles;
create trigger razom_t163_erase after update on public.profiles for each row execute function public.razom_t163_erase();

do $$ begin
  if to_regprocedure('public.razom_settings_export_t140()') is null then alter function public.razom_settings_export() rename to razom_settings_export_t140; end if;
end $$;
revoke all on function public.razom_settings_export_t140() from public, anon, authenticated;
create or replace function public.razom_settings_export() returns jsonb
  language plpgsql security definer set search_path = public as $$
declare r jsonb := public.razom_settings_export_t140();
begin
  if not coalesce((r ->> 'ok')::boolean, false) then return r; end if;
  return jsonb_set(r, '{data,translator_tier}', public.razom_rows('translator_tiers', 'translator_id::text = $1', auth.uid()::text, array['decided_by']));
end $$;
revoke all on function public.razom_settings_export() from public, anon;
grant execute on function public.razom_settings_export() to authenticated;
