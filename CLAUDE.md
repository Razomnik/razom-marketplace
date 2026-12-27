# CLAUDE.md — RAZOM (razomhilfe.de · @RazomApp)

Постоянная инструкция для всех сессий и субагентов Claude Code в этом репозитории.
Задачи от Nik приходят короткими сообщениями в 1–2 предложения: контекст бери отсюда, из `ROADMAP.md`
и из project memory, а не спрашивай заново.

## 1. Бизнес и реквизиты (публичны в Impressum)

- Оператор: **Razom, Inh. Mykola Fedorinskyi** (Einzelunternehmen, без записи в Handelsregister; до 22.12.2026 — «Razom Hilfe», старые счета не менять).
- Адрес: Solitudestraße 59, 71638 Ludwigsburg. Телефон: `+4917626819653`. E-Mail: info@razomhilfe.de.
- USt-IdNr.: `DE455689406`. Надзор: Regierungspräsidium Stuttgart; жалобы по DSGVO: LfDI Baden-Württemberg.
- Бренд в приложении и боте — просто **RAZOM** (без «Hilfe»); юридическое имя оператора — «Razom, Inh. Mykola Fedorinskyi» (Impressum, счета, AGB). Волонтёрская помощь «Razom Hilfe» (Teil 98) на паузе и нигде не видна (`L98.paused = true`, `hilfe_public = false`, Teil 111); включать только по просьбе Nik.
- Бот / Mini App: `@RazomApp`. Суперадмин в Telegram: `@razom_hilfe`.
  Права админа даёт только закреплённый числовой Telegram-ID (`admin_bootstrap.pinned_tg_id`), никогда не username.
- Немецкое право строго: DSGVO, Impressum (§ 5 DDG, § 18 MStV), AGB, счета по § 14/§ 19 UStG, Widerruf § 356a BGB.
- Реальные персональные данные клиентов в git не коммитить (seed лежит только в project files).

## 2. Жёсткое разделение контуров

- **`/`** — минималистичное клиентское Telegram Mini App. Строго 3 вкладки: **«Заявки», «Новый», «Моя карточка»**
  (DE: Anfragen / Neue Anfrage / Meine Karte). Никакого технического шума, отладочных текстов и лишних меню.
- **`/hub`** (также `#/hub`, через `404.html`) — изолированный контур переводчика и админки (CRM, биржа, тарифы).
  Вход и регистрация по e-mail — страница `#login` / `#register` (Teil 128, `l128*`): новые аккаунты только клиентские, регистрация переводчиков закрыта; EN есть только на этой странице; письмо — `email-templates/confirm-signup.html` (вставляется в Supabase вручную); старая стартовая маркетплейса (`loginHTML`) видна только при `marketplace_public = true`.
  Разработка `/hub` не должна менять поведение и вид `/`. Маркетплейс скрыт, пока `platform_settings.marketplace_public = false`.
- Вход в браузере и установленном приложении (Teil 131, `l131*`): стартовая `#start` = Google, Telegram, «Заявка без регистрации», внизу ссылка на e-mail с паролем (`#login` / `#register`) и «Установить приложение» (скрыта в standalone). Код по e-mail без пароля — `#email` (ссылка на `#login`). Выключенный в Supabase способ показывает сообщение. Только бесплатные способы: Apple и SMS не добавлять, пока Nik сам не попросит. Внутри Telegram стартовая остаётся минимальной (Teil 88). Письма: `email-templates/magic-link.html` и `confirm-signup.html` (вставляются в Supabase вручную). Роль = `profiles.role` (`client` / `translator`), после входа — `homeFor()`.
- Переводчики (Teil 129, `l129*`): анкета в 2 шага. Шаг 1 — `#dolmetscher` (обязательны только имя, город, язык, вход и галочка условий; открыта при `marketplace_public = true`, админ видит просмотр), Шаг 2 — карточка в кабинете (`l129S2*`). Условия — `/partner-terms` (`#partner-terms`, тексты `L129_DOC` на DE/EN/UK/RU; при изменении текста поднять `L129_VERSION`). Минимальная цена звонка — `platform_settings.remote_min_price`. Место в списке предложений не продаётся (тариф на порядок не влияет).
- Два режима админа (Teil 136, `l136*`): переключатель в шапке только при `role = admin` (выбор в `razom.l136.mode`), одна кнопка (Teil 141). Цвета – только `--accent`, `--accent-soft`, `--accent-ink` по `:root[data-role]`: `admin` оранжевый, `work` и `translator` голубой, клиент бирюзовый. «Рабочее пространство» = `#l136ord`, `#l139task`, `#l139cli` (`#l136cal`, `#l136time`, `#l136svc` – по ссылкам); «Админ-пространство» = `#l73ord`, `#crm`, `#l73set`. Участники и заказы меняются только через `admin_member_set` / `admin_order_set`; роль admin из интерфейса не выдаётся. Правила платформы – столбцы `platform_settings` (`commission_flat_pct`, `show_full_address`, `unverified_*`, `payment_methods`, `time_step_min`, `market_*`, `support_*`). Биржу переводчик читает только через `razom_market_orders()` без контактов.
- Подтверждение цены (Teil 137, `l137*`): `orders.price_confirmed_at`, `agb_accepted_at`, `billing_snapshot` пишет только триггер `orders_b137_terms` из отклика; после подтверждения не менять. Кнопку «Zahlungspflichtig bestellen» (§ 312j BGB) не переименовывать. Галочка ст. 9 – только через `l137Health`; скрытая галочка всегда снята.
- Отзывы, статусы и приоритет (Teil 138, `l138*`): «завершён» = `abgeschlossen` или `bezahlt`. Отзыв (`reviews`) пишет только клиент заказа, один раз, без правки; гостям – только публичные столбцы. Новые экраны заказов видны только в режиме маркетплейса (`!l77On()`), `/` в режиме консьержа не менять. Отметка оплаты – только RPC `razom_order_paid`. Волны (`priority_waves`, по умолчанию выключены): кто видит новую заявку, решает только `razom_wave_ok` / `razom_wave_fit`; при изменении правил ранжирования обновить `/partner-terms` и `L129_VERSION`. Сводка – не счёт и не квитанция, пометку `L138_NOTE` не убирать.
- Настройки (Teil 140, `l140*`): `#einstellungen`, открыть раздел – `l140Open("card"|"vac"|"billing"|"look"|"data")`. Реквизиты для документов читать только через `l140Billing()` / `translator_billing_profiles` (владелец и admin). Фото, описание и отпуск – старые столбцы (`avatar_base64`, `bio_*`, `availability = 'away'`, `away_until`), дублей не заводить. `translator_type = sworn` ставит только подтверждённый документ, `volunteer` скрыт, пока Razom Hilfe на паузе. Отпуск проверяет `razom_wave_ok`. Удаление аккаунта – только `razom_account_delete` (блокируется открытыми заказами и счетами).
- Внешний вид (Teil 142, `l142*`): фон, шрифт, размер, цвет иконок и подсветка – атрибуты `data-ui-*` на `:root`, хранение в `profiles.appearance` и `razom.ui`. `--accent*` задаёт только роль (Teil 141), подсветка использует `--hl*`, иконки `--icon`. Новый цвет или фон – только с контрастом от 4,5 (цикл в `tests/e2e/settings.mjs`). Шрифты встроены в файл, Google Fonts не подключать.
- Счета, оплаты, задачи (Teil 139, `l139*`): окно заказа `l139Open(id)`; запись только через RPC `razom_ws_*` (ошибки `RAZOM_WS:<код>`), таблицы `documents`, `order_items`, `order_payments`, `order_accounts`, `tasks`, `invoice_reminders`. Вторую систему счетов не заводить: архив – `invoices` (Teil 44); `services_catalog` – представление над `price_list`. Выданный документ печатается только из `snapshot_json`, меняется только через Storno. Zahlungserinnerung всегда бесплатна.
- Нумерация документов (Teil 143, `l143*`): Настройки → `l140Open("numbers")`, таблица `document_numbering` (свой шаблон и счётчик на владельца и тип RE/QU/REQ/ST/MA), запись через `razom_ws_numbering_set`. Любой номер выдаёт только `razom_ws_number`, и для старого пути `issue_invoice`, и для счёта за комиссию; `invoice_series` / `document_series` – только начальные значения. Без года в номере сброса в январе нет (§ 14 UStG), назад за выданный номер нельзя.
- Биржа и личные заявки (Teil 144, `l144*`): меню рабочего пространства – `#l136ord` «Мои заказы», `#l144mkt` «Биржа», `#l139task`, `#l139cli`. Личная заявка = `orders.direct_request` (клиент сам выбрал переводчика), её видит только он; всё остальное открытое – Биржа. Кто видит и берёт заявку, решает только `razom_wave_ok`; ответы – RPC `razom_request_accept` / `_decline` / `_release`. Переданная заявка со здоровьем показывается без описания и улицы. График – `profiles.schedule_prefs` через `razom_schedule_set`; клиент получает из `razom_busy_check` только `busy` / `off` / `free`, без деталей чужих терминов, и кнопку отправки это никогда не блокирует. «← Назад» на вложенных экранах – общая `#l144-back`, своих не добавлять.
- Предоплата, купоны, чаевые (Teil 145, `l145*`): три разных понятия, не смешивать. Деньги клиента – одна колонка `profiles.balance_eur` (без аккаунта `clients.balance_eur`), вторую не заводить; наружу `credit_balance` через `razom_client_account`. История – представление `client_balance_transactions` над журналом `client_balance_log`. Что списано на заказ, хранит только `orders` (`credit_applied_eur`, `credit_parts`); `order_accounts.coupon_sum` и оплату `Guthaben` ведёт триггер (`razom_ws_pull`). Купон = скидка в документе, после выставления заперт до Storno; `Guthaben` = оплата. Чаевые (`order_payments.tip_amount`) никогда не попадают в баланс и в документы. Доход по дню поступления денег – `razom_income`. Баланс и купоны проводит только admin.
- Помощник нумерации (Teil 146, `l146*`): текст разбирает только `l146Read` (правила, без ИИ; тесты `tests/unit/nummern.test.mjs`), запись через `razom_ws_numbering_setup` / `razom_ws_numbering_year`. Без ответа счёт идёт с 001, ничего не блокировать. Месяц в номере (`with_month`) и сброс каждый месяц (`monthly_reset`) – только вместе с годом; `invoices.series_no` тогда = месяц·1000000 + номер. Переход на простой формат (15–31 декабря) срабатывает в `razom_ws_numbering_seed` в новом году.
- Название AppSheet в видимых текстах (приложение, бот) не писать: «таблица» или «ваша система учёта»; внутренние имена в коде и базе остаются.
- Категории услуг и доходы (Teil 147, `l147*`): `price_list.item_type` / `category` / `title_de` (имя в документе), вид `services_catalog` отдаёт их рабочему пространству вместе со своей ценой переводчика (`translator_prices`; Настройки → `l140Open("svc")`). Скидка хранится с положительной ценой, минус ставит сервер (`razom_ws_save`) и `l147Amt`; единицы `quarter` / `trip` / `percent` и скидки клиенту не показываются. Доходы – `#l147fin`, только из `razom_income_cat`; чаевые никогда не входят в выручку. Новую позицию прайса сразу относить к категории.
- Настройка через ИИ (Teil 148, `l148*`): окно `l148Open("all"|"services"|"numbering"|"billing"|"schedule")`, функция `ai-onboarding-parse` (Mistral, ЕС; секрет `MISTRAL_API_KEY`; единственный разрешённый платный ИИ). ИИ только предлагает: каждое поле проверяет `_shared/ai_setup.ts`, номера разбирает код, сохраняет лишь `razom_setup_apply` после «Применить» и только владельцу. Текст и фото не хранить и не писать в журнал. Свои услуги переводчика – `translator_services` (id `own:<uuid>` в `services_catalog`), `price_list` отсюда не менять. Лимиты – `ai_setup_day_limit` / `ai_setup_month_limit`; без ключа кнопки показывают «Скоро будет доступно».
- Предоплата, расстояние, места, возврат (Teil 149, `l149*`): в Бирже и личных заявках у карточки только «Беру заказ», «Определить услугу и цену», «Чат» (`l149Tidy`); документы, оплата и выбор документа – только после принятия, пересылка / группа / таблица / блокировка – только в админ-пространстве. Режим «только по предоплате» – `profiles.requires_prepayment` через `razom_prepay_set`; статус `awaiting_prepayment` ставит только сервер, `translator_id` пуст до оплаты, деньги предоплаты – только `order_prepayments` (не баланс клиента). Срок клиента 24 ч, не позднее 2 ч до термина; при возврате термина (`razom_order_return`) предоплата возвращается полностью; отмена клиентом позже 24 ч – решает admin. Если предоплата невозможна (`prepay_*`), всегда предлагать `razom_take_plain`. Домашний адрес – `translator_start`, виден только владельцу, даже не admin. Расстояние – оценка по индексам (`geo_plz`, GeoNames CC BY 4.0), в цену не входит. Статистика мест – только итоги (`place_stats`), чужим от 3 терминов и 2 клиентов. Сообщения клиенту – через `order_notices` и метод бота `orderNotices`; не писать, что новый переводчик уже найден.
- Финансовый учёт (оплаты, квитанции, счета клиентов) пока ведётся в AppSheet: новые функции кормят AppSheet
  (очередь выгрузки TSV/CSV, сводки в Telegram), а не заменяют его.

## 3. Прайс и скидки

- Минимальный заказ всегда **20,00 €**, персональная скидка ниже не опускает. Подарок ко дню рождения **10 €** (с 24.12.2026, раньше 20 €; `birthday_coupon_amount`) и подарочный купон вычитаются из цены заказа.
- Проезд **0,30 €/км** туда и обратно, первые **10 км бесплатно**.
- Запись на термин **5 €**.
- Адрес клиента обязателен только от **250 €** (Kleinbetragsrechnung, § 33 UStDV / § 14 UStG).
- **Seniorentarif** скрыт от клиентов (`price_list.client_visible = false`), назначается только админом.
- Источник цен — таблица `price_list`; JS-запасной вариант `L67_DEF` держать в синхроне с seed-миграцией.

## 4. Интеграции

- **Stripe live** (`razomhilfe.de`): счета/оплата заказов и ежемесячные подписки клиентов
  (`create-checkout-session` kind `client_sub`, минуты пополняются только по `invoice.paid` в `stripe-webhook`).
- Учёт звонков / терминов / минут в 1 тап (`crm_usage_add`, отмена 24 ч).
- Очередь выгрузки для AppSheet: `crm_appsheet_queue` / `crm_appsheet_mark` (TSV/CSV).
- Telegram-бот: `supabase/functions/telegram-bot` (напоминания, дни рождения, модерация групп).
- Чат клиента один (`l101Open`, Teil 101): `telegram-bot` dmSend/dmTick → чат бота с Nik, ответ реплаем → приложение; вне рабочего времени отвечает ассистент с готовыми вопросами в приложении (Teil 108, без платного ИИ). Nik отвечает также из админки: Клиенты → Чаты (Teil 120, `dmOwner`); вне пн–пт 09:00–17:00 клиент видит метку и кнопку «Срочный вопрос». Второе окно чата не заводить.
- Открытка ко дню рождения и подарок по ссылке (Teil 122): `l122*`, `gift_invites`; имя приглашённого на сервер не отправлять, отзыв (`client_opinions`) никогда не условие подарка, показывать публично только при `publish_ok`.
- Карточка клиента (Teil 125, `l125*`): разделы Быстро / Данные / Доступ / Счета / Цифры; правка полей только через `crm_client_set` (журнал `client_change_log`), блокировка через `crm_client_block`, выданный документ не перезаписывать, а исправлять через `crm_doc_correct`. «Последний визит» не добавлять: аналитика Teil 83 псевдонимна.
- Заявка без регистрации (Teil 133, `#anfrage`, `l99*`/`l133*`): бот проверяет занятость Nik в Google Таблице (секрет `GOOGLE_SHEET_CHECK_URL`, скрипт `docs/google-sheet-belegt.gs`, наружу идут только дата и время). Свободен → Nik с кнопками «Принять» / «Передать коллегам» (`wr:*`); занят → в группу переводчиков без имени и телефона. При изменении текста согласия поднять `L99_CONSENT_VERSION`; автопередача только с версии `WEB_HANDOVER_CONSENT`.
- Передача заказа (Teil 103/135, `ho*` в telegram-bot, `order_handovers`): в пересылке коллеге и в группе виден полный адрес, имя и телефон – только после «Взять заказ» по ссылке `?start=job_<id>`. Взять может любой пользователь Telegram без аккаунта RAZOM: первый получает данные сразу, Nik получает сообщение кто; от 5 заказов за 24 ч решает Nik. ID группы заказов – `platform_settings.orders_group_id`; если группа стала супергруппой, бот сам сохраняет новый ID.
- Спам (Teil 111): правила на сервере (`orders_teil111_spam`, `razom_dm_guard`, `razom_web_request`), блокировка `razom_spam_block` (кнопка в Telegram и на карточке заявки, список в Настройки → Чат).

## 5. Структура репозитория

| Путь | Что | Как попадает в прод |
|---|---|---|
| `dolmetscherhub_standalone.html` | весь фронтенд (один файл, ~3 МБ, код по «Teil N») | auto-merge → `deploy-pages.yml` (GitHub Pages) |
| `supabase/migrations/**` | SQL, имя `YYYYMMDDHHMMSS_teilNN_*.sql` | auto-merge → `supabase-migrate.yml` |
| `supabase/functions/*` | Edge Functions (Deno, импорты с esm.sh) | auto-merge → `deploy-functions.yml` |
| `scripts/check.mjs` | проверка перед мёржем | локально, `npm run build` |
| `ROADMAP.md` | план и статус по контурам | — |

Сборщика нет: `npm run build` — это **проверка**, а не бандлинг. Зависимостей нет, `npm install` не нужен.

Подводные камни (уже стоили багов):
- `platform_settings.id` — integer. В JS только `psUpsert(row)`, в SQL — `id::text = 'main'` или `limit 1`.
- `profiles.languages` — jsonb (не text, `~*` не работает).
- Edge Function — ES-модуль: два одноимённых `const` на верхнем уровне = BOOT_ERROR всей функции (так упал бот в Teil 67–71).
- Каждая новая таблица: `enable row level security` + политики в той же миграции.
- Teil 75 (аудит безопасности): у `anon` по умолчанию НЕТ прав на новые таблицы и функции в `public` — что нужно
  без входа, выдавать явно (`grant select … to anon`, `grant execute … to anon`). Чужие `profiles` читать нельзя:
  витрина переводчиков только через RPC `razom_public_translators(p_id)`. `orders/messages/offers` видят только
  участники заказа и админ; биржа (`status='offen'`) — только при `marketplace_public = true`.
- Edge Functions: CORS только через `supabase/functions/_shared/cors.ts` (`withCors`); новый домен — в секрет `CORS_ORIGINS`.

## 6. Протокол работы (Autonomous Workflow)

1. **Короткая задача → план.** Координатор сам разбивает задачу на подзадачи для субагентов из `.claude/agents/`:
   - `frontend` — UI в `dolmetscherhub_standalone.html` (контуры `/` и `/hub`, i18n DE/UA/RU);
   - `supabase` — миграции, RLS, RPC, Edge Functions;
   - `qa` — `npm run build`, ревью RLS и проверка, что `/` не сломан.
   Независимые части (frontend и supabase) запускай параллельно; `qa` — в конце. Мелкую правку в одном файле можно сделать без субагентов.
2. **Один писатель HTML.** `dolmetscherhub_standalone.html` одновременно правит только один тред / один субагент.
   Следующий тред с правками HTML начинать только после мёржа предыдущего и зелёной проверки.
3. **Ветки и PR.** Работа в ветке `claude/*` от свежего `origin/main` (после squash-мёржа: `git checkout -B <branch> origin/main`).
   Описание PR, коммиты и комментарии в коде — по-немецки, с номером «Teil NN».
4. **Проверка перед PR (обязательно, без ошибок):**
   ```bash
   npm run build        # = html + ts + rls
   npm run check:html   # node --check всех inline-<script> в HTML
   npm run check:ts     # tsc --noEmit по Edge Functions (TypeScript 5.6.3, как в Deno 2.1)
   npm run check:rls    # каждая таблица с RLS, нет открытых write-политик (true) для anon/public
   ```
   Красная проверка = PR не открывать. Исключения для открытых политик — только в `RLS_OPEN_OK` в `scripts/check.mjs` с правовым основанием.
5. **Мёрж.** PR из `claude/*` (не draft) вливается в `main` автоматически (`auto-merge.yml`), затем сами запускаются миграции,
   деплой функций и Pages. PR, меняющий `.github/workflows/`, автоматически НЕ мёржится — нужен ручной мёрж Nik.
   После мёржа проверь логи workflow (миграции зелёные, бот отвечает `webhook_ok`, нет `BOOT_ERROR`).
6. **Отчёт Nik** — по-русски, коротко, без технических простыней:
   - **Что сделано** — 2–5 пунктов простым языком + ссылка на PR;
   - **Что от меня нужно** — только если нужно, иначе не писать.

## 7. Когда звать Nik

Не спрашивать по очевидным техническим решениям — решать и коммитить. Звать (с уведомлением) только если:
- нужно вручную выполнить SQL (например, seed с персональными данными);
- нужны реальные данные или ключи (Stripe, Telegram, AppSheet, секреты GitHub/Supabase);
- готов крупный этап для ревью или нужен ручной мёрж PR с изменениями workflow.
