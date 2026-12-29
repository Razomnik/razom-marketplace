-- =====================================================================================
-- RAZOM · Teil 170: nächster Schritt je Dolmetscher und Nachrichtenentwurf für den Admin
--   razom_translator_hint(p_profile): Phase, fehlende Punkte, empfohlener Schwerpunkt, Entwurf in der Sprache des Dolmetschers, Notiz.
--   Feste Regeln, keine KI. Nichts wird gespeichert, verschickt, freigeschaltet oder gesperrt; nur der Admin liest das.
--   Pflichtangaben kommen aus Teil 163 (razom_tier_eval), Steuerangaben und Fristen aus Teil 167 (razom_compliance_eval), hier keine zweite Liste.
--   Der Entwurf ersetzt keine Anforderung nach § 23 PStTG: Die Frist läuft nur über razom_compliance_step.
--   Der Entwurf sagt nie zu, dass ein Konto freigeschaltet, eine Beeidigung anerkannt oder eine Steuerangabe richtig ist.
--   recommended_focus und message_to_translator sind null, wenn der Dolmetscher selbst nichts tun muss.
--   Bewerber (Teil 168: Rolle client, translator_status = pending) bekommen denselben Hinweis aus ihrer Bewerbung.
--   Darf mehrfach laufen.
-- =====================================================================================

-- Sprache: Einstellung des Kontos, sonst eindeutige Buchstaben im Namen, sonst Deutsch (language_known = false, der Admin wählt selbst)
create or replace function public.razom_person_lang(p jsonb) returns text
  language sql immutable set search_path = public as $$
  select case when p ->> 'locale' in ('ua', 'uk') then 'uk' when p ->> 'locale' in ('ru', 'de') then p ->> 'locale'
              when p ->> 'full_name' ~ '[іїєґІЇЄҐ]' then 'uk' when p ->> 'full_name' ~ '[ыэъёЫЭЪЁ]' then 'ru' end;
$$;
revoke all on function public.razom_person_lang(jsonb) from public, anon, authenticated;

create or replace function public.razom_translator_hint(p_profile uuid) returns jsonb
  language plpgsql stable security definer set search_path = public as $$
declare
  p jsonb; app public.translator_applications; ap boolean := false; tr jsonb; cr jsonb; lng text; known boolean; nm text; today date := public.razom_berlin_today();
  base text[] := '{}'; docs text[] := '{}'; tax text[] := '{}'; items text[]; listed text[] := '{}';
  act boolean; sus boolean; vac boolean; held text; step text; pend integer; sworn_pend boolean;
  done integer; last_done timestamptz; ahead boolean; nxt timestamptz; nxt_time boolean; waiting integer; med numeric; med_n integer; seen timestamptz; reg integer; late integer; open_market boolean;
  stage text; focus text; kind text; notes text[] := '{}'; msg jsonb := '{}'; alert jsonb := '{}'; l text; s text; txt text; dt text; line text; k text; n integer;
begin
  if not public.razom_is_admin() then return jsonb_build_object('ok', false, 'reason', 'admin'); end if;
  select to_jsonb(x) into p from public.profiles x where x.id = p_profile and (x.role = 'translator' or x.role = 'client' and x.translator_status = 'pending');
  if p is null then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
  if p ->> 'erased_at' is not null then return jsonb_build_object('ok', false, 'reason', 'erased'); end if;
  if public.razom_tax_operator(p_profile) then return jsonb_build_object('ok', false, 'reason', 'operator'); end if;   -- das eigene Konto braucht keine Erinnerung

  if p ->> 'role' = 'client' then
    select * into app from public.translator_applications a where a.user_id = p_profile and a.status = 'pending';
    if not found then return jsonb_build_object('ok', false, 'reason', 'not_translator'); end if;
    -- bis zur Freigabe gelten die Angaben der Bewerbung, nicht das Kundenkonto; gezählt wird ab dem Absenden
    ap := true; p := p || jsonb_build_object('full_name', coalesce(nullif(app.data ->> 'full_name', ''), p ->> 'full_name'), 'phone', coalesce(nullif(app.data ->> 'phone', ''), p ->> 'phone'), 'created_at', app.submitted_at);
  end if;

  tr := public.razom_tier_eval(p_profile); cr := public.razom_compliance_eval(p_profile);
  lng := public.razom_person_lang(p); known := lng is not null; lng := coalesce(lng, 'de');
  sus := coalesce((p ->> 'suspended')::boolean, false); act := coalesce((tr ->> 'active')::boolean, false); vac := public.razom_on_vacation(p_profile);
  held := cr #>> '{case,measure}'; step := cr #>> '{case,step}'; reg := greatest(today - ((p ->> 'created_at')::timestamptz at time zone 'Europe/Berlin')::date, 0);

  -- ---------- Was fehlt ----------
  select count(*), coalesce(bool_or(d.kind = 'sworn'), false) into pend, sworn_pend from public.translator_documents d where d.translator_id = p_profile and d.status = 'pending';
  if ap then   -- was razom_application_decide für die Freigabe braucht; Ausweis und Steuermeldung folgen danach
    if btrim(coalesce(p ->> 'phone', '')) = '' then base := base || 'phone'::text; end if;
    if btrim(coalesce(app.data ->> 'languages', '')) = '' then base := base || 'languages'::text; end if;
    if coalesce(app.data ->> 'tax_number', '') = '' then base := base || 'steuernummer'::text; end if;
    if coalesce(app.data ->> 'partner_terms_version', '') = '' then base := base || 'partner_terms'::text; end if;
    if coalesce((app.data ->> 'is_sworn')::boolean, false) and not exists (select 1 from public.translator_documents d where d.translator_id = p_profile and d.kind = 'sworn' and d.status <> 'rejected') then docs := docs || 'sworn_certificate'::text; end if;
  elsif tr ->> 'recommended_tier' = 'starter' then
    select coalesce(array_agg(v order by i), '{}') into base from jsonb_array_elements_text(tr -> 'missing_requirements') with ordinality u(v, i) where v not in ('id_verification', 'sworn_certificate');
  end if;
  if not ap and not coalesce((p ->> 'id_checked')::boolean, false) then docs := docs || 'id_verification'::text; end if;
  -- schon hochgeladen und noch ungeprüft: dann ist der Admin dran, nicht der Dolmetscher
  if not ap and tr -> 'missing_requirements' ? 'sworn_certificate' and not sworn_pend then docs := docs || 'sworn_certificate'::text; end if;
  select coalesce(array_agg(v), '{}') into tax from (select jsonb_array_elements_text(cr #> '{psttg_check,missing_fields}') v union all select jsonb_array_elements_text(cr #> '{psttg_check,invalid_or_placeholder_fields}')) q;
  items := base || docs || (select coalesce(array_agg('tax:' || x order by i), '{}') from unnest(tax) with ordinality u(x, i));   -- „tax:“ = Angaben für die Steuermeldung (Teil 167)

  -- ---------- Aufträge und Aktivität ----------
  select count(*) filter (where o.d), max(coalesce(o.st, o.fin)) filter (where o.d and coalesce(o.st, o.fin) <= now()), coalesce(bool_or(o.st > now()), false),
         min(o.st) filter (where o.st > now() and o.st <= now() + interval '48 hours' and o.j ->> 'checkin_status' is null)
    into done, last_done, ahead, nxt
    from (select to_jsonb(x) j, public.razom_order_start(to_jsonb(x)) st, coalesce(x.completed_at, x.accepted_at, x.created_at) fin,
                 public.razom_order_done(x.status) and coalesce(public.razom_order_start(to_jsonb(x)) <= now(), true) d
            from public.orders x where x.translator_id::text = p_profile::text and x.status not in ('offen', 'storniert', 'cancelled', 'awaiting_prepayment')) o;
  if nxt is not null then
    select bool_and(coalesce(x.event_time, '') ~ '^\d{2}:\d{2}') into nxt_time from public.orders x where x.translator_id::text = p_profile::text and x.status not in ('offen', 'storniert', 'cancelled', 'awaiting_prepayment')
       and public.razom_order_start(to_jsonb(x)) = nxt;
  end if;
  select count(*) into waiting from public.orders x where x.status = 'offen' and x.direct_request and x.translator_id is null and to_jsonb(x) ->> 'preferred_translator_id' = p_profile::text
     and x.created_at < now() - interval '24 hours' and coalesce(public.razom_order_start(to_jsonb(x)) > now(), true);
  -- Antwortzeit wie beim Abzeichen in Teil 163: Angebote und angenommene persönliche Anfragen, 180 Tage
  select count(*), percentile_cont(0.5) within group (order by m) into med_n, med from (
    select extract(epoch from f.created_at - o.created_at) / 60 as m from public.offers f join public.orders o on o.id::text = f.order_id::text
     where f.translator_id::text = p_profile::text and f.created_at > now() - interval '180 days' and f.created_at >= o.created_at
    union all
    select extract(epoch from o.accepted_at - o.created_at) / 60 from public.orders o
     where o.translator_id::text = p_profile::text and o.direct_request and o.accepted_at > now() - interval '180 days' and o.accepted_at >= o.created_at
       and not exists (select 1 from public.offers f where f.order_id::text = o.id::text and f.translator_id::text = p_profile::text)) q;
  select greatest((p ->> 'created_at')::timestamptz, (p ->> 'availability_at')::timestamptz, last_done,
      (select u.last_sign_in_at from auth.users u where u.id = p_profile),
      (select max(f.created_at) from public.offers f where f.translator_id::text = p_profile::text),
      (select max(m.created_at) from public.messages m where m.sender_id::text = p_profile::text),
      (select max(o.accepted_at) from public.orders o where o.translator_id::text = p_profile::text),
      (select max(d.created_at) from public.translator_documents d where d.translator_id = p_profile),
      (select max(g.created_at) from public.translator_tax_log g where g.translator_id = p_profile and g.kind in ('data', 'received'))) into seen;
  late := (tr #>> '{facts,late_returns}')::integer;
  select coalesce(bool_or(x.marketplace_public), false) into open_market from public.platform_settings x;

  -- ---------- Phase ----------
  stage := case when held is not null then 'restricted_psttg' when sus then 'inactive'
    when not act and cardinality(base) > 0 then 'onboarding' when not act then 'pending_docs'
    when ahead or last_done > now() - interval '60 days' then 'active_regular'
    when seen < now() - interval '60 days' then 'inactive' else 'active_no_orders' end;

  -- ---------- Schwerpunkt: genau einer, nach Dringlichkeit ----------
  if held is not null then if cardinality(tax) > 0 then focus := 'complete_psttg_data'; kind := 'held'; end if;
  elsif sus then null;
  elsif nxt is not null then focus := 'confirm_upcoming_job'; kind := 'job';
  elsif act and waiting > 0 then focus := 'improve_response_time'; kind := 'waiting';
  elsif not act and cardinality(base) > 0 then focus := 'finish_profile'; kind := 'profile';
  elsif not act and cardinality(docs) > 0 then focus := 'upload_documents'; kind := 'docs';
  elsif cardinality(tax) > 0 then focus := 'complete_psttg_data'; kind := 'tax';
  elsif not act then kind := 'review';
  elsif vac then null;                                        -- im Urlaub nur Termine, offene Anfragen und Steuerangaben
  elsif cardinality(base) > 0 then focus := 'finish_profile'; kind := 'profile';
  elsif cardinality(docs) > 0 then focus := 'upload_documents'; kind := 'docs';
  elsif med_n >= 5 and med > 180 then focus := 'improve_response_time'; kind := 'slow';
  elsif stage = 'inactive' then focus := 'update_availability'; kind := 'away';
  elsif stage = 'active_no_orders' then focus := 'update_availability'; kind := case when done = 0 then 'no_orders' else 'quiet' end;
  elsif p ->> 'schedule_prefs' is null then focus := 'update_availability'; kind := 'schedule';
  end if;
  if ap and cardinality(items) > 0 and not sus then kind := 'application'; end if;
  listed := case when kind = 'application' then items when kind in ('held', 'tax') then tax when kind = 'profile' then base when kind = 'docs' then docs else '{}'::text[] end;

  -- ---------- Notiz an den Admin: höchstens zwei Punkte ----------
  if sus and held is null then notes := notes || 'suspended'::text; end if;
  if step = 'lift' then notes := notes || 'lift'::text; elsif step = 'measure' then notes := notes || 'measure'::text; end if;
  if waiting > 0 then notes := notes || 'waiting'::text; end if;
  if coalesce((cr ->> 'needs_manual_legal_review')::boolean, false) then notes := notes || 'review'::text; end if;
  if pend > 0 then notes := notes || 'documents'::text; end if;
  if not sus and not act and cardinality(items) = 0 and pend = 0 then notes := notes || 'decide'::text; end if;
  if not sus and not act and cardinality(items) > 0 and reg >= 14 then notes := notes || 'stuck'::text; end if;
  if step = 'reminder' then notes := notes || 'reminder'::text; elsif step = 'request' and act then notes := notes || 'request'::text; end if;
  if act and late > 1 then notes := notes || 'late'::text; end if;
  if kind = 'slow' then notes := notes || 'slow'::text; end if;
  if stage = 'inactive' and not sus and not vac then notes := notes || 'inactive'::text; end if;
  if stage = 'active_no_orders' and not open_market then notes := notes || 'closed'::text; end if;
  if vac and act then notes := notes || 'vacation'::text; end if;
  notes := notes[1:2];

  -- ---------- Texte ----------
  nm := case when public.razom_blank(p ->> 'full_name') then '' else ', ' || btrim(p ->> 'full_name') end;
  foreach l in array array['de', 'uk', 'ru'] loop
    select string_agg(public.razom_tax_text(x) ->> l, '; ' order by i) into txt from unnest(listed) with ordinality u(x, i);
    dt := case when nxt is null then '' else to_char(nxt at time zone 'Europe/Berlin', 'DD.MM.') || case when nxt_time then case l when 'de' then ' um ' when 'uk' then ' о ' else ' в ' end || to_char(nxt at time zone 'Europe/Berlin', 'HH24:MI') else '' end end;
    s := case kind
      when 'held' then case l
        when 'de' then format('Ihr Konto ist zurzeit eingeschränkt, weil Angaben für die Steuermeldung fehlen: %s. Bitte ergänzen Sie sie in der App: Einstellungen → Zahlungsdaten und Steuer → Angaben für die Steuermeldung. Sobald alles da ist, prüfen wir es.', txt)
        when 'uk' then format('Ваш акаунт зараз обмежено, бо бракує даних для податкової звітності: %s. Внесіть їх, будь ласка, в застосунку: Налаштування → Реквізити та податки → Дані для податкової звітності. Щойно все надійде, ми це перевіримо.', txt)
        else format('Ваш аккаунт сейчас ограничен, потому что не хватает данных для налоговой отчётности: %s. Внесите их, пожалуйста, в приложении: Настройки → Реквизиты и налоги → Данные для налоговой отчётности. Как только всё поступит, мы это проверим.', txt) end
      when 'job' then case l
        when 'de' then format('Am %s haben Sie einen Auftrag über RAZOM. Bitte schreiben Sie uns kurz, ob alles dabei bleibt. Falls sich etwas geändert hat, geben Sie bitte gleich Bescheid.', dt)
        when 'uk' then format('%s у вас замовлення через RAZOM. Напишіть, будь ласка, коротко, чи все в силі. Якщо щось змінилося, повідомте нас одразу.', dt)
        else format('%s у вас заказ через RAZOM. Напишите, пожалуйста, коротко, всё ли в силе. Если что-то изменилось, сообщите нам сразу.', dt) end
      when 'waiting' then case l
        when 'de' then format('Persönliche Anfragen, die seit über einem Tag auf Ihre Antwort warten: %s. Bitte sehen Sie in der App unter „Aufträge“ nach. Wenn es zeitlich nicht passt, lehnen Sie einfach ab.', waiting)
        when 'uk' then format('Особисті заявки, які понад добу чекають на вашу відповідь: %s. Подивіться, будь ласка, в застосунку в розділі «Замовлення». Якщо час не підходить, просто відхиліть.', waiting)
        else format('Личные заявки, которые больше суток ждут вашего ответа: %s. Посмотрите, пожалуйста, в приложении в разделе «Заказы». Если время не подходит, просто отклоните.', waiting) end
      when 'application' then case l
        when 'de' then format('In Ihrer Bewerbung bei RAZOM ist noch offen: %s. Sie können sie in der App jederzeit ergänzen. Wenn etwas unklar ist, schreiben Sie uns, wir helfen gern.', txt)
        when 'uk' then format('У вашій заявці перекладача в RAZOM ще залишилося: %s. Доповнити її можна в застосунку будь-коли. Якщо щось незрозуміло, напишіть нам, ми допоможемо.', txt)
        else format('В вашей заявке переводчика в RAZOM ещё осталось: %s. Дополнить её можно в приложении в любое время. Если что-то непонятно, напишите нам, мы поможем.', txt) end
      when 'profile' then case l
        when 'de' then format('In Ihrem Profil bei RAZOM ist noch offen: %s. Das geht in der App und dauert nur ein paar Minuten. Wenn etwas unklar ist, schreiben Sie uns, wir helfen gern.', txt)
        when 'uk' then format('У вашому профілі RAZOM ще залишилося: %s. Це можна зробити в застосунку за кілька хвилин. Якщо щось незрозуміло, напишіть нам, ми допоможемо.', txt)
        else format('В вашем профиле RAZOM ещё осталось: %s. Это можно сделать в приложении за несколько минут. Если что-то непонятно, напишите нам, мы поможем.', txt) end
      when 'docs' then case l
        when 'de' then format('Für Ihr Konto bei RAZOM ist noch offen: %s. Schreiben Sie uns, wann es Ihnen passt oder wenn Sie Fragen haben.', txt)
        when 'uk' then format('Для вашого акаунта в RAZOM ще залишилося: %s. Напишіть нам, коли вам зручно або якщо є запитання.', txt)
        else format('Для вашего аккаунта в RAZOM ещё осталось: %s. Напишите нам, когда вам удобно или если есть вопросы.', txt) end
      when 'tax' then case l
        when 'de' then format('Für die gesetzliche Steuermeldung der Plattform (PStTG) fehlt noch: %s. Bitte tragen Sie das in der App ein: Einstellungen → Zahlungsdaten und Steuer → Angaben für die Steuermeldung. Bei Fragen schreiben Sie uns gern.', txt)
        when 'uk' then format('Для податкової звітності платформи за законом (PStTG) ще бракує: %s. Внесіть це, будь ласка, в застосунку: Налаштування → Реквізити та податки → Дані для податкової звітності. Якщо є запитання, напишіть нам.', txt)
        else format('Для налоговой отчётности платформы по закону (PStTG) ещё не хватает: %s. Внесите это, пожалуйста, в приложении: Настройки → Реквизиты и налоги → Данные для налоговой отчётности. Если есть вопросы, напишите нам.', txt) end
      when 'review' then case l
        when 'de' then 'Danke, Ihre Angaben sind bei uns angekommen. Wir sehen sie uns an und melden uns bei Ihnen. Im Moment müssen Sie nichts weiter tun.'
        when 'uk' then 'Дякуємо, ваші дані надійшли до нас. Ми їх переглянемо й напишемо вам. Зараз від вас більше нічого не потрібно.'
        else 'Спасибо, ваши данные поступили к нам. Мы их посмотрим и напишем вам. Сейчас от вас больше ничего не требуется.' end
      when 'slow' then case l
        when 'de' then 'Kunden entscheiden sich oft für die erste Antwort, bei Ihnen dauert sie meist über drei Stunden. Wenn es passt, sehen Sie öfter kurz in die App. An Tagen, an denen Sie nicht arbeiten, hilft Ihr Zeitplan unter Einstellungen → Zeitplan und Urlaub.'
        when 'uk' then 'Клієнти часто обирають того, хто відповів першим, а ваша відповідь зазвичай займає понад три години. Якщо є можливість, заглядайте в застосунок частіше. Для днів, коли ви не працюєте, є графік: Налаштування → Графік і відпустка.'
        else 'Клиенты часто выбирают того, кто ответил первым, а ваш ответ обычно занимает больше трёх часов. Если есть возможность, заглядывайте в приложение чаще. Для дней, когда вы не работаете, есть график: Настройки → График и отпуск.' end
      when 'away' then case l
        when 'de' then 'Wir haben länger nichts von Ihnen gehört. Möchten Sie weiter Aufträge über RAZOM annehmen? Wenn ja, sehen Sie bitte kurz nach, ob Ihr Zeitplan noch stimmt: Einstellungen → Zeitplan und Urlaub.'
        when 'uk' then 'Ми давно не мали від вас звістки. Чи хочете ви й далі брати замовлення через RAZOM? Якщо так, перевірте, будь ласка, чи актуальний ваш графік: Налаштування → Графік і відпустка.'
        else 'Мы давно не получали от вас вестей. Хотите ли вы и дальше брать заказы через RAZOM? Если да, проверьте, пожалуйста, актуален ли ваш график: Настройки → График и отпуск.' end
      when 'no_orders' then case l
        when 'de' then 'Über RAZOM hatten Sie bisher noch keinen Auftrag. Bitte sehen Sie nach, ob Arbeitstage und Zeiten stimmen: Einstellungen → Zeitplan und Urlaub. Wenn Sie Fragen zum Ablauf haben, schreiben Sie uns gern.'
        when 'uk' then 'Через RAZOM у вас поки що не було замовлень. Перевірте, будь ласка, чи правильно вказані робочі дні та години: Налаштування → Графік і відпустка. Якщо є запитання, як усе працює, напишіть нам.'
        else 'Через RAZOM у вас пока не было заказов. Проверьте, пожалуйста, верно ли указаны рабочие дни и часы: Настройки → График и отпуск. Если есть вопросы, как всё устроено, напишите нам.' end
      when 'quiet' then case l
        when 'de' then 'In letzter Zeit hatten Sie keine Aufträge über RAZOM. Bitte sehen Sie nach, ob Arbeitstage und Zeiten noch stimmen: Einstellungen → Zeitplan und Urlaub.'
        when 'uk' then 'Останнім часом у вас не було замовлень через RAZOM. Перевірте, будь ласка, чи актуальні робочі дні та години: Налаштування → Графік і відпустка.'
        else 'В последнее время у вас не было заказов через RAZOM. Проверьте, пожалуйста, актуальны ли рабочие дни и часы: Настройки → График и отпуск.' end
      when 'schedule' then case l
        when 'de' then 'Bitte tragen Sie Ihre Arbeitstage und Zeiten ein: Einstellungen → Zeitplan und Urlaub. Dann sehen Kunden gleich, wann Sie frei sind.'
        when 'uk' then 'Вкажіть, будь ласка, свої робочі дні та години: Налаштування → Графік і відпустка. Тоді клієнти одразу бачитимуть, коли ви вільні.'
        else 'Укажите, пожалуйста, свои рабочие дни и часы: Настройки → График и отпуск. Тогда клиенты сразу увидят, когда вы свободны.' end
      end;
    msg := msg || jsonb_build_object(l, case when s is not null then case l when 'de' then 'Guten Tag' when 'uk' then 'Добрий день' else 'Здравствуйте' end || nm || '! ' || s end);

    line := null;
    foreach k in array notes loop
      n := case k when 'waiting' then waiting when 'documents' then pend when 'stuck' then reg when 'late' then late end;
      dt := case when k = 'inactive' then to_char(seen at time zone 'Europe/Berlin', 'DD.MM.YYYY') when k in ('measure', 'lift') then to_char((cr #>> '{case,measure_until}')::date, 'DD.MM.YYYY') end;
      line := concat_ws(' ', line, case k
        when 'suspended' then case l when 'de' then 'Zugang gesperrt, deshalb kein Entwurf.' when 'uk' then 'Доступ закрито, тому чернетки немає.' else 'Доступ закрыт, поэтому черновика нет.' end
        when 'lift' then case l when 'de' then 'Steuerangaben sind da: Einschränkung prüfen und aufheben.' when 'uk' then 'Податкові дані надійшли: перевірте та зніміть обмеження.' else 'Налоговые данные поступили: проверьте и снимите ограничение.' end
        when 'measure' then case l when 'de' then format('Frist nach § 23 PStTG: bis %s über Einbehalt oder Sperre entscheiden.', dt) when 'uk' then format('Строк за § 23 PStTG: до %s вирішіть, утримувати виплати чи закрити доступ.', dt) else format('Срок по § 23 PStTG: до %s решите, удерживать выплаты или закрыть доступ.', dt) end
        when 'waiting' then case l when 'de' then format('Persönliche Anfragen ohne Antwort seit über 24 Stunden: %s.', n) when 'uk' then format('Особисті заявки без відповіді понад добу: %s.', n) else format('Личные заявки без ответа больше суток: %s.', n) end
        when 'review' then case l when 'de' then 'Bei den Steuerangaben oder Nachweisen bitte selbst hinsehen.' when 'uk' then 'Податкові дані або документи перегляньте самі.' else 'Налоговые данные или документы посмотрите сами.' end
        when 'documents' then case l when 'de' then format('Nachweise warten auf Ihre Prüfung: %s.', n) when 'uk' then format('Документи чекають на вашу перевірку: %s.', n) else format('Документы ждут вашей проверки: %s.', n) end
        when 'decide' then case l when 'de' then 'Alle Angaben sind da, über die Freischaltung entscheiden Sie.' when 'uk' then 'Усі дані є, рішення про доступ за вами.' else 'Все данные есть, решение о доступе за вами.' end
        when 'stuck' then case l when 'de' then format('%s: %s Tage her, es fehlen noch Angaben.', case when ap then 'Bewerbung' else 'Anmeldung' end, n) when 'uk' then format('Від %s минуло днів: %s, даних досі бракує.', case when ap then 'подання заявки' else 'реєстрації' end, n) else format('%s прошло дней: %s, данных всё ещё не хватает.', case when ap then 'С подачи заявки' else 'С регистрации' end, n) end
        when 'reminder' then case l when 'de' then 'Die nächste Erinnerung zu den Steuerangaben ist fällig (Abschnitt „Steuerangaben und Nachweise“).' when 'uk' then 'Час для наступного нагадування про податкові дані (розділ про податкові дані на цій картці).' else 'Пора отправить следующее напоминание о налоговых данных (раздел о налоговых данных на этой карточке).' end
        when 'request' then case l when 'de' then 'Steuerangaben noch nicht angefordert (Abschnitt „Steuerangaben und Nachweise“).' when 'uk' then 'Податкові дані ще не запитували (розділ про податкові дані на цій картці).' else 'Налоговые данные ещё не запрашивали (раздел о налоговых данных на этой карточке).' end
        when 'late' then case l when 'de' then format('Kurzfristige Rückgaben in 180 Tagen: %s.', n) when 'uk' then format('Пізні відмови за 180 днів: %s.', n) else format('Поздние отказы за 180 дней: %s.', n) end
        when 'slow' then case l when 'de' then 'Antwortet meist erst nach über 3 Stunden.' when 'uk' then 'Зазвичай відповідає довше ніж за 3 години.' else 'Обычно отвечает дольше чем через 3 часа.' end
        when 'inactive' then case l when 'de' then format('Keine Aktivität seit %s.', dt) when 'uk' then format('Немає активності з %s.', dt) else format('Нет активности с %s.', dt) end
        when 'closed' then case l when 'de' then 'Die Börse ist für Dolmetscher noch geschlossen, Aufträge kommen nur direkt.' when 'uk' then 'Біржа для перекладачів ще закрита, замовлення надходять лише напряму.' else 'Биржа для переводчиков ещё закрыта, заказы приходят только напрямую.' end
        when 'vacation' then case l when 'de' then 'Zurzeit im Urlaub.' when 'uk' then 'Зараз у відпустці.' else 'Сейчас в отпуске.' end end);
    end loop;
    alert := alert || jsonb_build_object(l, line);
  end loop;

  return jsonb_build_object('ok', true, 'detected_language', lng, 'partner_stage', stage, 'missing_items', to_jsonb(items), 'recommended_focus', focus,
    'message_to_translator', msg ->> lng, 'admin_alert', case when cardinality(notes) > 0 then alert end,
    -- Ergänzungen für die Anzeige: Entwurf in allen drei Sprachen, Texte der fehlenden Punkte, Tatsachen
    'language_known', known, 'applicant', ap, 'phone', coalesce(p ->> 'phone', ''), 'messages', msg, 'alert_codes', to_jsonb(notes),
    'missing', (select coalesce(jsonb_agg(public.razom_tax_text(replace(x, 'tax:', '')) || jsonb_build_object('code', x) order by i), '[]'::jsonb) from unnest(items) with ordinality u(x, i)),
    'facts', jsonb_build_object('orders', done, 'last_order', last_done, 'next_order', nxt, 'waiting', waiting, 'last_seen', seen, 'registered_days', reg, 'on_vacation', vac));
end $$;
revoke all on function public.razom_translator_hint(uuid) from public, anon;
grant execute on function public.razom_translator_hint(uuid) to authenticated;

notify pgrst, 'reload schema';
