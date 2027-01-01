-- =====================================================================================
-- RAZOM · Teil 215: „Neuigkeiten der Plattform“ in drei Sprachen (DE / UA / RU)
--   platform_news: title und body sind jsonb mit genau de, uk, ru. Veröffentlicht wird nur, wenn alle drei Sprachen ausgefüllt sind (Regel der Tabelle).
--   Lesen: angemeldete Nutzer nur Veröffentlichtes, der Admin alles. Schreiben nur der Admin über razom_news_save / razom_news_delete.
-- Keine personenbezogenen Daten. Es werden keine Daten gelöscht. Mehrfach ausführbar.
-- =====================================================================================
create or replace function public.razom_news_text_ok(p jsonb, p_max integer, p_full boolean) returns boolean
  language sql immutable set search_path = public as $$
  select coalesce(jsonb_typeof(p) = 'object' and (select count(*) from jsonb_object_keys(p)) = 3
     and (select bool_and(coalesce(jsonb_typeof(p -> l) = 'string' and length(p ->> l) <= p_max and (not p_full or btrim(p ->> l) <> ''), false)) from unnest(array['de', 'uk', 'ru']) l), false)
$$;
create table if not exists public.platform_news (
  id           uuid primary key default gen_random_uuid(),
  news_date    date not null default current_date,
  sort         integer not null default 0,
  tag          text check (tag is null or tag = 'dev'),
  title        jsonb not null,
  body         jsonb not null,
  is_published boolean not null default false,
  updated_at   timestamptz not null default now(),
  constraint platform_news_title check (public.razom_news_text_ok(title, 160, is_published)),
  constraint platform_news_body check (public.razom_news_text_ok(body, 2000, is_published))
);
comment on column public.platform_news.tag is 'dev = „In Entwicklung“';
alter table public.platform_news enable row level security;
revoke all on public.platform_news from public, anon, authenticated;
grant select on public.platform_news to authenticated;
grant all on public.platform_news to service_role;
drop policy if exists platform_news_read on public.platform_news;
create policy platform_news_read on public.platform_news for select to authenticated using (is_published or public.razom_is_admin());

-- ---------- Lesen: p_all nur für den Admin (auch Entwürfe) ----------
create or replace function public.razom_news_list(p_all boolean default false) returns jsonb
  language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then jsonb_build_object('ok', false, 'reason', 'auth') else jsonb_build_object('ok', true, 'items', coalesce((
    select jsonb_agg(jsonb_build_object('id', n.id, 'date', n.news_date, 'tag', n.tag, 'title', n.title, 'body', n.body, 'published', n.is_published) order by n.news_date desc, n.sort desc, n.updated_at desc, n.id)
      from public.platform_news n where n.is_published or (p_all and public.razom_is_admin())), '[]'::jsonb)) end
$$;

-- ---------- Anlegen oder ändern: {id?, date, tag, title, body, published} ----------
create or replace function public.razom_news_save(p jsonb) returns jsonb
  language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_t jsonb; v_b jsonb; v_pub boolean := coalesce((p ->> 'published')::boolean, false); v_date date; v_tag text := nullif(p ->> 'tag', '');
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select jsonb_object_agg(l, btrim(coalesce(p -> 'title' ->> l, ''))), jsonb_object_agg(l, btrim(coalesce(p -> 'body' ->> l, ''))) into v_t, v_b from unnest(array['de', 'uk', 'ru']) l;
  if not public.razom_news_text_ok(v_t, 160, false) or not public.razom_news_text_ok(v_b, 2000, false) then return jsonb_build_object('ok', false, 'reason', 'long'); end if;
  if v_pub and not (public.razom_news_text_ok(v_t, 160, true) and public.razom_news_text_ok(v_b, 2000, true)) then return jsonb_build_object('ok', false, 'reason', 'lang'); end if;
  if v_tag is not null and v_tag <> 'dev' then return jsonb_build_object('ok', false, 'reason', 'tag'); end if;
  begin v_date := coalesce(nullif(p ->> 'date', '')::date, public.razom_berlin_today()); v_id := nullif(p ->> 'id', '')::uuid;
  exception when others then return jsonb_build_object('ok', false, 'reason', 'date'); end;
  if v_id is null then
    insert into public.platform_news (news_date, tag, title, body, is_published) values (v_date, v_tag, v_t, v_b, v_pub) returning id into v_id;
  else
    update public.platform_news set news_date = v_date, tag = v_tag, title = v_t, body = v_b, is_published = v_pub, updated_at = now() where id = v_id;
    if not found then return jsonb_build_object('ok', false, 'reason', 'gone'); end if;
  end if;
  return jsonb_build_object('ok', true, 'id', v_id);
end $$;
create or replace function public.razom_news_delete(p_id uuid) returns jsonb
  language plpgsql security definer set search_path = public as $$
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  delete from public.platform_news where id = p_id;
  return jsonb_build_object('ok', found);
end $$;
revoke all on function public.razom_news_text_ok(jsonb, integer, boolean), public.razom_news_list(boolean), public.razom_news_save(jsonb), public.razom_news_delete(uuid) from public, anon;
grant execute on function public.razom_news_text_ok(jsonb, integer, boolean), public.razom_news_list(boolean), public.razom_news_save(jsonb), public.razom_news_delete(uuid) to authenticated, service_role;

-- ---------- Die sechs bisherigen Neuigkeiten, nur beim ersten Mal (gelöschte kommen nicht zurück) ----------
insert into public.platform_news (id, news_date, sort, tag, title, body, is_published)
select v.id::uuid, v.news_date::date, v.sort, v.tag::text, v.title, v.body, v.is_published from (values
  ('00000000-0000-4000-8000-000000215001', '2026-12-31', 6, 'dev', '{"de": "Ausgaben selbst eintragen", "uk": "Додавання витрат вручну", "ru": "Ручное добавление расходов"}'::jsonb,
   '{"de": "Wir bereiten vor, dass Sie eigene Ausgaben von Hand eintragen können. Unter „Einnahmen“ sehen Sie schon jetzt, was hereingekommen ist und was einbehalten wurde.", "uk": "Ми готуємо можливість додавати власні витрати вручну. У розділі «Доходи» вже зараз видно, скільки надійшло та скільки утримано.", "ru": "Мы готовим возможность добавлять свои расходы вручную. В разделе «Доходы» уже сейчас видно, сколько поступило и сколько удержано."}'::jsonb, true),
  ('00000000-0000-4000-8000-000000215002', '2026-12-31', 5, 'dev', '{"de": "In Planung: smarter Timer mit GPS", "uk": "У планах: розумний таймер за геолокацією (GPS)", "ru": "В планах: умный таймер по геолокации (GPS)"}'::jsonb,
   '{"de": "Wir arbeiten an einer automatischen Erinnerung an Beginn und Ende des Termins, sobald Sie an der Adresse ankommen (für die künftige mobile App). Nutzen Sie bis dahin den einfachen Timer unter „Aufträge“: Er ist immer verfügbar und funktioniert, ohne Ihren Standort zu übertragen.", "uk": "Ми працюємо над функцією автоматичного нагадування про початок і завершення терміну після прибуття на адресу (для майбутньої мобільної версії застосунку). Поки що користуйтеся зручним ручним таймером у розділі «Замовлення» – він завжди доступний і працює без передачі вашої геопозиції.", "ru": "Мы работаем над функцией автоматического напоминания о старте и завершении термина по прибытии на адрес (для будущей мобильной версии приложения). Пока используйте удобный ручной таймер в разделе «Заказы» – он всегда доступен и работает без передачи вашей геопозиции."}'::jsonb, true),
  ('00000000-0000-4000-8000-000000215003', '2026-11-20', 4, null, '{"de": "Kundenstamm (CRM) und Rechnungs-Konstruktor", "uk": "База клієнтів (CRM) і конструктор рахунків", "ru": "База клиентов (CRM) и конструктор счетов"}'::jsonb,
   '{"de": "Gespeicherte Kunden mit Autovervollständigung, Positionen, Rabatt, Zahlungsart und Storno-Rechnung. Inaktive Kundendaten löschen Sie nach DSGVO automatisch.", "uk": "Збережені клієнти з автодоповненням, позиції, знижка, спосіб оплати та сторно-рахунок. Дані неактивних клієнтів видаляються автоматично відповідно до DSGVO.", "ru": "Сохранённые клиенты с автодополнением, позиции, скидка, способ оплаты и сторно-счёт. Данные неактивных клиентов удаляются автоматически по DSGVO."}'::jsonb, true),
  ('00000000-0000-4000-8000-000000215004', '2026-11-18', 3, null, '{"de": "Erweiterte Filter in der Auftragsbörse", "uk": "Розширені фільтри на біржі замовлень", "ru": "Расширенные фильтры на бирже заказов"}'::jsonb,
   '{"de": "Filtern Sie nach Ort und Radius, Auftragsart, Sprache und beeidigten Aufträgen und sortieren Sie nach Entfernung oder Honorar.", "uk": "Фільтруйте за містом і радіусом, типом замовлення, мовою та присяжними замовленнями; сортуйте за відстанню чи гонораром.", "ru": "Фильтруйте по городу и радиусу, типу заказа, языку и присяжным заказам; сортируйте по расстоянию или гонорару."}'::jsonb, true),
  ('00000000-0000-4000-8000-000000215005', '2026-11-15', 2, null, '{"de": "Dringend-Radar und KI-Vorprüfung", "uk": "Терміновий радар і попередня перевірка ШІ", "ru": "Срочный радар и предварительная проверка ИИ"}'::jsonb,
   '{"de": "Dringende Aufträge erreichen die nächsten freien Dolmetscher in Minuten. Diplome und Beglaubigungen werden automatisch vorgeprüft.", "uk": "Термінові замовлення за кілька хвилин доходять до найближчих вільних перекладачів. Дипломи й засвідчення перевіряються автоматично.", "ru": "Срочные заказы за считанные минуты доходят до ближайших свободных переводчиков. Дипломы и заверения проверяются автоматически."}'::jsonb, true),
  ('00000000-0000-4000-8000-000000215006', '2026-11-01', 1, null, '{"de": "Hilfe-Center für alle Fragen", "uk": "Центр допомоги для будь-яких питань", "ru": "Центр помощи для любых вопросов"}'::jsonb,
   '{"de": "Über das ?-Symbol erreichen Sie den Support auch bei App-Fehlern, Ideen sowie Fragen zu Konto, Dokumenten und Tarifen.", "uk": "Через значок «?» ви можете звернутися до підтримки також із помилками застосунку, ідеями та питаннями щодо акаунта, документів і тарифів.", "ru": "Через значок «?» можно обратиться в поддержку и с ошибками приложения, идеями, а также вопросами по аккаунту, документам и тарифам."}'::jsonb, true)
) v(id, news_date, sort, tag, title, body, is_published) where not exists (select 1 from public.platform_news);
