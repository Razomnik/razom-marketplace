// supabase/functions/_shared/bot_i18n.ts
// RAZOM · Teil 215: Nachrichten des Bots an Kunden und Dolmetscher in DE / UA / RU, je Person nur ihre Sprache.
// Sprache = profiles.locale (die Wahl in der App). Ist sie unbekannt (null), kommen wie früher alle drei Fassungen in einer Nachricht.
// Jeder neue Text braucht de, uk und ru (Regel „i18n Sync“ in CLAUDE.md, geprüft von npm run audit:i18n). Meldungen an den Admin bleiben Russisch.
export type Lang3 = "de" | "uk" | "ru";
export type T3 = Record<Lang3, string>;
export const langOfLocale = (v: unknown): Lang3 | null => { const s = String(v ?? "").toLowerCase(); return s === "ua" || s.startsWith("uk") ? "uk" : s.startsWith("ru") ? "ru" : s.startsWith("de") ? "de" : null; };
export const say3 = (L: Lang3 | null, x: T3, sep = "\n\n"): string => L ? x[L] : [x.ru, x.uk, x.de].filter((v, i, a) => v && a.indexOf(v) === i).join(sep);
export const btn3 = (L: Lang3 | null, x: T3): string => L ? x[L] : x.ru === x.de ? x.ru : `${x.ru} / ${x.de.replace(/^[^\p{L}]+/u, "")}`;
const cap = (name: string, rest: string) => name ? `${name}, ${rest}` : rest.charAt(0).toUpperCase() + rest.slice(1);
const pl = (n: number, one: string, few: string, many: string) => { const a = n % 10, b = n % 100; return a === 1 && b !== 11 ? one : a >= 2 && a <= 4 && (b < 12 || b > 14) ? few : many; };

/* ---------- Knöpfe ---------- */
export const BTN = {
  order: { de: "📱 Anfrage öffnen", uk: "📱 Відкрити заявку", ru: "📱 Открыть заявку" },
  direct: { de: "📋 Anfrage öffnen", uk: "📋 Відкрити заявку", ru: "📋 Открыть заявку" },
  market: { de: "📋 Börse öffnen", uk: "📋 Відкрити Біржу", ru: "📋 Открыть Биржу" },
  address: { de: "🏠 Anschrift eintragen", uk: "🏠 Вказати адресу", ru: "🏠 Указать адрес" },
  phone: { de: "📱 Nummer bestätigen", uk: "📱 Підтвердити номер", ru: "📱 Подтвердить номер" },
  card: { de: "🎂 Meine Karte ansehen", uk: "🎂 Моя листівка", ru: "🎂 Моя открытка" },
  app: { de: "🎉 RAZOM öffnen", uk: "🎉 Відкрити RAZOM", ru: "🎉 Открыть RAZOM" },
  bonus: { de: "🎁 Meine Gutscheine", uk: "🎁 Мої бонуси", ru: "🎁 Мои бонусы" },
  abo: { de: "⭐ RAZOM-Abos", uk: "⭐ Підписки RAZOM", ru: "⭐ Подписки RAZOM" },
  docs: { de: "📄 Meine Belege", uk: "📄 Мої рахунки", ru: "📄 Мои счета" },
  bill: { de: "🧾 Öffnen", uk: "🧾 Відкрити", ru: "🧾 Открыть" },
  contact: { de: "💬 Kontakt", uk: "💬 Зв’язатися", ru: "💬 Связаться" },
  chat: { de: "💬 Chat", uk: "💬 Чат", ru: "💬 Чат" },
  route: { de: "🗺 Route", uk: "🗺 Маршрут", ru: "🗺 Маршрут" },
  request: { de: "📝 Anfrage", uk: "📝 Заявка", ru: "📝 Заявка" },
} satisfies Record<string, T3>;

/* ---------- Stand der Anfrage (orderClientNotify) ---------- */
const KIND: Record<string, T3> = {
  beratung: { de: "💬 Beratung", uk: "💬 Консультація", ru: "💬 Консультация" },
  termin: { de: "📅 Termin mit Dolmetscher", uk: "📅 Термін із перекладачем", ru: "📅 Термин с переводчиком" },
  anfrage: { de: "📝 Brief / Formular / Übersetzung", uk: "📝 Лист / формуляр / переклад", ru: "📝 Письмо / формуляр / перевод" },
  unklar: { de: "❓ Die Leistung wählen wir gemeinsam aus", uk: "❓ Послугу підберемо разом", ru: "❓ Услугу подберём вместе" },
};
const CANCEL: Record<string, T3> = {
  "Kein Dolmetscher verfügbar": { de: "kein Dolmetscher verfügbar", uk: "немає вільного перекладача", ru: "нет свободного переводчика" },
  "Termin passt nicht": { de: "der Termin passt nicht", uk: "час не підходить", ru: "время не подходит" },
  "Doppelte Anfrage": { de: "doppelte Anfrage", uk: "повторна заявка", ru: "повторная заявка" },
  "Kunde hat abgesagt": { de: "Sie haben abgesagt", uk: "ви скасували", ru: "вы отменили" },
  "Termin entfällt": { de: "der Termin entfällt", uk: "термін скасовано", ru: "термин отменён" },
  "Sonstiges": { de: "sonstiger Grund", uk: "інше", ru: "другое" },
  "Dolmetscher kann nicht": { de: "der Dolmetscher kann zu dieser Zeit nicht", uk: "перекладач не може в цей час", ru: "переводчик не может в это время" },
};
export type StateD = { event: string; kind: string; when: string; where: string; svc: string; total: string; needAddr: boolean; reason: string; reasonNote: string; note: string };
const HEAD: Record<string, T3> = {
  price: { de: "💶 Preis zu Ihrem Auftrag", uk: "💶 Вартість за вашим замовленням", ru: "💶 Стоимость по вашему заказу" },
  confirmed: { de: "✅ Ihr Termin ist bestätigt", uk: "✅ Термін підтверджено", ru: "✅ Термин подтверждён" },
  passed: { de: "🔄 Wir suchen für Sie einen anderen Dolmetscher", uk: "🔄 Шукаємо для вас іншого перекладача", ru: "🔄 Ищем для вас другого переводчика" },
  cancelled: { de: "ℹ️ Ihre Anfrage wurde abgesagt", uk: "ℹ️ Заявку скасовано", ru: "ℹ️ Заявка отменена" },
};
const FOOT: Record<string, T3> = {
  price: { de: "Fragen? Schreiben Sie uns im Chat zur Anfrage.", uk: "Є запитання? Напишіть у чат заявки.", ru: "Вопросы – напишите в чат заявки." },
  confirmed: { de: "Wir erinnern Sie rechtzeitig an den Termin.", uk: "Ми нагадаємо вам про термін заздалегідь.", ru: "Мы напомним вам о термине заранее." },
  passed: { de: "Ihre Anfrage bleibt bestehen, Sie müssen nichts tun.", uk: "Заявка лишається чинною, нічого робити не потрібно.", ru: "Заявка остаётся в силе, ничего делать не нужно." },
  cancelled: { de: "Bei Bedarf stellen Sie gern eine neue Anfrage in der App.", uk: "За потреби створіть нову заявку в застосунку.", ru: "Если нужно – создайте новую заявку в приложении." },
};
const W = {
  total: { de: "Endbetrag", uk: "Разом", ru: "Итого" }, reason: { de: "Grund", uk: "Причина", ru: "Причина" },
  addr: { de: "🏠 Ab 250 € ist Ihre Anschrift für die Rechnung Pflicht. Bitte tragen Sie sie über den Knopf unten ein, das dauert eine Minute.", uk: "🏠 Сума від 250 €, тому для рахунку обов’язково потрібна ваша адреса. Вкажіть її за кнопкою нижче, це займе хвилину.", ru: "🏠 Сумма от 250 €, поэтому для счёта обязательно нужен ваш адрес. Укажите его по кнопке ниже, это займёт минуту." },
} satisfies Record<string, T3>;
export function stateText(L: Lang3, d: StateD): string {
  const e = HEAD[d.event] ? d.event : "cancelled", x = [HEAD[e][L]];
  if (e === "price" && KIND[d.kind]) x.push(KIND[d.kind][L]);
  if (d.when) x.push(`📅 ${d.when}`);
  if (d.where && (e === "price" || e === "confirmed")) x.push(`📍 ${d.where}`);
  if (e === "price" && d.svc) x.push(`🧾 ${d.svc}`);
  if (d.total && e === "price") x.push(`💶 ${W.total[L]}: ${d.total}`);
  if (d.total && e === "confirmed") x.push(`💶 ${d.total}`);
  if (e === "price" && d.needAddr) x.push("", W.addr[L]);
  if (e === "cancelled" && d.reason) x.push(`${W.reason[L]}: ${CANCEL[d.reason]?.[L] ?? d.reason}${d.reasonNote ? " – " + d.reasonNote : ""}`);
  if (d.note && e === "passed") x.push("", d.note);
  if (d.note && e === "cancelled") x.push(d.note);
  x.push("", FOOT[e][L]);
  return x.join("\n");
}

/* ---------- Dolmetscher ---------- */
export const DIRECT: T3 = { de: "👤 Ein Kunde hat Sie ausgewählt: persönliche Anfrage. Bitte antworten Sie in der App: annehmen oder ablehnen.", uk: "👤 Вас обрав клієнт: особиста заявка. Дайте відповідь у застосунку: прийняти чи відмовитися.", ru: "👤 Вас выбрал клиент: личная заявка. Ответьте в приложении: принять или отказаться." };
export const supportAnswer = (no: string): T3 => ({ de: `💬 RAZOM hat auf Ihre Anfrage ${no} geantwortet. Sie finden die Antwort in der App unter „Support und Meldungen“.`, uk: `💬 RAZOM відповів на ваше звернення ${no}. Відповідь у застосунку, розділ «Підтримка та звернення».`, ru: `💬 RAZOM ответил на ваше обращение ${no}. Ответ в приложении, раздел «Поддержка и обращения».` });
export const URGENT: T3 = { de: "🚨 Dringender Ersatz: Dolmetscher gesucht", uk: "🚨 Термінова заміна: потрібен перекладач", ru: "🚨 Срочная замена: нужен переводчик" };
export const URGENT_FOOT: T3 = { de: "Den Auftrag können Sie in der App unter „Börse“ übernehmen.", uk: "Узяти замовлення можна на Біржі в застосунку.", ru: "Взять заказ можно на Бирже в приложении." };
export const priceYes = (sum: string, prepay: boolean, plain: boolean): T3 => ({
  de: `✅ Der Kunde hat den Preis ${sum} bestätigt. ${prepay ? "Wir warten auf die Anzahlung, danach steht der Termin von selbst fest." : "Der Auftrag gehört Ihnen."}${plain ? " Eine Online-Anzahlung ist gerade nicht möglich, bezahlt wird wie üblich." : ""}`,
  uk: `✅ Клієнт підтвердив вартість ${sum}. ${prepay ? "Чекаємо на передоплату, після неї термін закріпиться сам." : "Замовлення закріплено за вами."}${plain ? " Передоплата онлайн зараз неможлива, оплата як зазвичай." : ""}`,
  ru: `✅ Клиент подтвердил стоимость ${sum}. ${prepay ? "Ждём предоплату, после неё термин закрепится сам." : "Заказ закреплён за вами."}${plain ? " Предоплата онлайн сейчас невозможна, оплата как обычно." : ""}`,
});
export const priceNo = (sum: string, kept: string): T3 => kept ? {
  de: `ℹ️ Der Kunde ist mit dem neuen Preis ${sum} nicht einverstanden. Es gilt weiter: ${kept}. Der Auftrag bleibt bei Ihnen.`,
  uk: `ℹ️ Клієнт не погодився з новою вартістю ${sum}. Діє попередня: ${kept}, замовлення залишається у вас.`,
  ru: `ℹ️ Клиент не согласен с новой стоимостью ${sum}. Действует прежняя: ${kept}, заказ остаётся у вас.`,
} : {
  de: `ℹ️ Der Kunde hat den Preis ${sum} abgelehnt und wartet auf ein anderes Angebot. Die Anfrage ist wieder in der Börse.`,
  uk: `ℹ️ Клієнт відмовився від вартості ${sum} і чекає на інший варіант. Заявка знову відкрита на Біржі.`,
  ru: `ℹ️ Клиент отказался от стоимости ${sum} и ждёт другой вариант. Заявка снова открыта на Бирже.`,
};

/* ---------- Bewertung nach dem Termin ---------- */
export const FB = {
  ask: (when: string): T3 => ({ de: `🙏 Wie war Ihr Termin${when ? " am " + when : ""}?\nBitte bewerten Sie unsere Arbeit, das dauert nur eine Sekunde.`, uk: `🙏 Як пройшов ваш термін${when ? " " + when : ""}?\nОцініть, будь ласка, нашу роботу – це займе 1 секунду.`, ru: `🙏 Как прошёл ваш термин${when ? " " + when : ""}?\nОцените, пожалуйста, нашу работу – это займёт 1 секунду.` }),
  gone: { de: "Anfrage nicht gefunden", uk: "Заявку не знайдено", ru: "Заявка не найдена" } as T3,
  thanks: { de: "Danke!", uk: "Дякуємо!", ru: "Спасибо!" } as T3,
  mine: { de: "Ihre Bewertung", uk: "Ваша оцінка", ru: "Ваша оценка" } as T3,
  bad: { de: "Das tut uns leid 😔 Was ist schiefgelaufen? Antworten Sie einfach auf diese Nachricht, wir lesen sie persönlich.", uk: "Нам прикро 😔 Що пішло не так? Дайте відповідь на це повідомлення – ми прочитаємо особисто.", ru: "Нам жаль 😔 Что пошло не так? Ответьте на это сообщение – мы прочитаем лично." } as T3,
  good: { de: "Danke! 💛 Wenn Sie mögen, antworten Sie auf diese Nachricht mit ein paar Worten: Was hat Ihnen gefallen?", uk: "Дякуємо! 💛 Якщо хочете, дайте відповідь на це повідомлення кількома словами – що сподобалося?", ru: "Спасибо! 💛 Если хотите, ответьте на это сообщение парой слов – что понравилось?" } as T3,
  hint: { de: "Ihr Feedback", uk: "Ваш відгук", ru: "Ваш отзыв" } as T3,
  sent: { de: "✅ Danke, Ihr Feedback ist angekommen!", uk: "✅ Дякуємо, відгук передано!", ru: "✅ Спасибо, отзыв передан!" } as T3,
};

/* ---------- Änderung der Kontodaten ---------- */
export const phoneAsk = (p: string): T3 => ({ de: `📱 Sie ändern Ihre Nummer auf ${p}. Gehört sie zu diesem Telegram, tippen Sie unten, dann gilt sie sofort. Sonst prüft RAZOM sie von Hand.`, uk: `📱 Ви змінюєте номер на ${p}. Якщо це номер цього Telegram, натисніть кнопку нижче, і він зміниться одразу. Якщо ні, RAZOM перевірить вручну.`, ru: `📱 Вы меняете номер на ${p}. Если это номер этого Telegram, нажмите кнопку ниже, и он сменится сразу. Если нет, RAZOM проверит вручную.` });
const FIELD: Record<string, T3> = { phone: { de: "Telefonnummer", uk: "номер телефону", ru: "номер телефона" }, birth_date: { de: "Geburtsdatum", uk: "дата народження", ru: "дата рождения" }, name: { de: "Name", uk: "ім’я", ru: "имя" } };
export function changeText(field: string, value: string, ok: boolean): T3 {
  const f = FIELD[field] ?? FIELD.name;
  return ok ? { de: `✅ Ihr Antrag wurde bestätigt: ${f.de} ist jetzt „${value}“.`, uk: `✅ Ваш запит схвалено: ${f.uk} тепер «${value}».`, ru: `✅ Ваш запрос одобрен: ${f.ru} теперь «${value}».` }
    : { de: `❌ Ihr Änderungsantrag (${f.de}) wurde abgelehnt. Ist das ein Fehler, schreiben Sie uns bitte.`, uk: `❌ Запит на зміну (${f.uk}) відхилено. Якщо це помилка – напишіть нам.`, ru: `❌ Запрос на изменение (${f.ru}) отклонён. Если это ошибка – напишите нам.` };
}

/* ---------- Geschenke, Geburtstag, Abo ---------- */
export const birthday = (name: string, amount: string, until: string, min: string): T3 => ({
  ru: `🎉 ${cap(name, "с днём рождения!")} Команда RAZOM желает вам здоровья, радости и лёгких встреч без языковых барьеров.\n🎁 Ваш подарок: +${amount} на балансе${until ? `, действует до ${until}` : ""}. В приложении вас ждёт открытка. RAZOM спишет сумму со следующей заявки. Минимальный заказ ${min}.`,
  uk: `🎉 ${cap(name, "з днем народження!")} Команда RAZOM бажає вам здоров’я, радості та легких зустрічей без мовних бар’єрів.\n🎁 Ваш подарунок: +${amount} на балансі${until ? `, діє до ${until}` : ""}. У застосунку на вас чекає листівка. RAZOM спише суму з наступної заявки. Мінімальне замовлення ${min}.`,
  de: `🎉 Alles Gute zum Geburtstag${name ? ", " + name : ""}! Das Team von RAZOM wünscht Ihnen Gesundheit, Freude und Termine ohne Sprachbarrieren.\n🎁 Ihr Geschenk: +${amount} auf Ihrem Konto${until ? `, gültig bis ${until}` : ""}. In der App wartet eine Karte auf Sie. RAZOM zieht den Betrag bei der nächsten Anfrage ab. Der Mindestauftrag beträgt ${min}.`,
});
export const giftText = (name: string, val: string, until: string, min: string): T3 => ({
  ru: `🎉 ${cap(name, "вам начислено")} ${val}! Сумма уже на вашем балансе, RAZOM спишет её со следующей заявки${until ? ` (до ${until})` : ""}. Минимальный заказ ${min}.\nОткройте RAZOM – там вас ждёт сюрприз 🎊`,
  uk: `🎉 ${cap(name, "вам нараховано")} ${val}! Сума вже на вашому балансі, RAZOM спише її з наступної заявки${until ? ` (до ${until})` : ""}. Мінімальне замовлення ${min}.\nВідкрийте RAZOM – там на вас чекає сюрприз 🎊`,
  de: `🎉 ${name ? name + ", Ihnen" : "Ihnen"} wurden ${val} gutgeschrieben! Der Betrag steht auf Ihrem Konto, RAZOM zieht ihn bei der nächsten Anfrage ab${until ? ` (bis ${until})` : ""}. Der Mindestauftrag beträgt ${min}.\nÖffnen Sie RAZOM, dort wartet eine Überraschung 🎊`,
});
export const couponText = (name: string, title: string, val: string, until: string, money: boolean): T3 => ({
  ru: `🎁 ${cap(name, "для вас подарок от RAZOM:")} «${title}» – ${val}${until ? `, действует до ${until}` : ""}.\n${money ? "Сумма уже на вашем балансе – откройте «Моя карточка»." : "Купон уже в разделе «Моя карточка» – напишите нам о нём при следующей заявке."}`,
  uk: `🎁 ${cap(name, "для вас подарунок від RAZOM:")} «${title}» – ${val}${until ? `, діє до ${until}` : ""}.\n${money ? "Сума вже на вашому балансі – відкрийте «Моя картка»." : "Купон уже в розділі «Моя картка» – напишіть нам про нього під час наступної заявки."}`,
  de: `🎁 ${name ? name + ", ein" : "Ein"} Geschenk von RAZOM für Sie: „${title}“ – ${val}${until ? `, gültig bis ${until}` : ""}.\n${money ? "Der Betrag steht schon auf Ihrem Konto, siehe „Meine Karte“." : "Der Gutschein liegt in „Meine Karte“. Nennen Sie ihn uns bei der nächsten Anfrage."}`,
});
export const aboText = (name: string, n: number, open: string): T3 => ({
  ru: `👋 ${cap(name, "вы")} в этом месяце уже использовали ${n} ${pl(n, "звонок / запись", "звонка / записи", "звонков / записей")} на термины${open ? ` (накоплено ${open})` : ""}.\n⭐ Подключите подписку RAZOM, чтобы дальше мы брали для вас термины и звонили без отдельных счетов.`,
  uk: `👋 ${cap(name, "ви")} цього місяця вже використали ${n} ${pl(n, "дзвінок / запис", "дзвінки / записи", "дзвінків / записів")} на терміни${open ? ` (накопичено ${open})` : ""}.\n⭐ Підключіть підписку RAZOM, щоб далі ми брали для вас терміни й телефонували без окремих рахунків.`,
  de: `👋 ${name ? name + ", Sie" : "Sie"} haben diesen Monat schon ${n}× Anrufe / Terminbuchungen genutzt${open ? ` (offen: ${open})` : ""}.\n⭐ Mit dem RAZOM-Abo buchen wir Termine und telefonieren für Sie ohne einzelne Rechnungen.`,
});

/* ---------- Belege, Anschrift, offene Rechnung ---------- */
const DOC: Record<string, T3> = { rechnung: { ru: "счёт", uk: "рахунок", de: "Rechnung" }, quittung: { ru: "квитанция", uk: "квитанція", de: "Quittung" }, zahlung: { ru: "подтверждение оплаты", uk: "підтвердження оплати", de: "Zahlungsbestätigung" } };
const docOf = (k: string): T3 => DOC[k] ?? { ru: "документ", uk: "документ", de: "Beleg" };
export function docReady(kind: string, name: string, fixed: boolean): T3 {
  const d = docOf(kind);
  return {
    ru: `📄 ${fixed ? `${cap(name, "исправленный документ:")} ${d.ru}. Он действует вместо прежнего.` : `${cap(name, "ваш документ готов:")} ${d.ru}.`}\nОн также сохранён в приложении: «Моя карточка» → «Мои счета и записи».`,
    uk: `📄 ${fixed ? `${cap(name, "виправлений документ:")} ${d.uk}. Він діє замість попереднього.` : `${cap(name, "ваш документ готовий:")} ${d.uk}.`}\nВін також збережений у застосунку: «Моя картка» → «Мої рахунки та записи».`,
    de: `📄 ${fixed ? `${name ? name + ", hier ist der korrigierte" : "Korrigierter"} Beleg: ${d.de}. Er gilt anstelle des früheren.` : `${name ? name + ", Ihr" : "Ihr"} Beleg ist fertig: ${d.de}.`}\nSie finden ihn auch in der App unter „Meine Karte“.`,
  };
}
export function docNo(kind: string): T3 {
  const d = docOf(kind);
  return { ru: `ℹ️ Запрос (${d.ru}) не может быть выполнен. Напишите нам, если есть вопросы.`, uk: `ℹ️ Запит (${d.uk}) не може бути виконано. Напишіть нам, якщо є запитання.`, de: `ℹ️ Ihre Anforderung (${d.de}) wurde nicht ausgeführt. Bei Fragen schreiben Sie uns.` };
}
export const addrText = (day: string): T3 => ({
  ru: `🏠 Для счёта${day ? " за заявку от " + day : ""} нужен ваш адрес. При сумме от 250 € он обязателен, без него мы не можем выписать счёт.`,
  uk: `🏠 Для рахунку${day ? " за заявку від " + day : ""} потрібна ваша адреса. Від 250 € вона обов’язкова, без неї ми не можемо виписати рахунок.`,
  de: `🏠 Für die Rechnung${day ? " zu Ihrer Anfrage vom " + day : ""} brauchen wir Ihre Anschrift. Ab 250 € ist sie Pflicht, ohne sie können wir keine Rechnung ausstellen.`,
});
export const ADDR_SUBJ: T3 = { de: "RAZOM: Anschrift für Ihre Rechnung", uk: "RAZOM: адреса для рахунку", ru: "RAZOM: адрес для счёта" };
export const ADDR_LINK: T3 = { de: "Der Link ist persönlich und 14 Tage gültig.", uk: "Посилання особисте й діє 14 днів.", ru: "Ссылка личная, действует 14 дней." };
export const billText = (no: string, sum: string, day: string): T3 => ({
  ru: `Счёт ${no}: к оплате ${sum} до ${day}. Реквизиты есть в приложении. Если вы уже оплатили, ничего делать не нужно.`,
  uk: `Рахунок ${no}: до сплати ${sum} до ${day}. Реквізити є в застосунку. Якщо ви вже сплатили, нічого робити не потрібно.`,
  de: `Rechnung ${no}: zu zahlen ${sum} bis ${day}. Die Bankdaten finden Sie in der App. Haben Sie schon gezahlt, müssen Sie nichts tun.`,
});

/* ---------- Terminerinnerung ---------- */
export const SPR: Record<string, T3> = { Ukrainisch: { de: "Ukrainisch", uk: "українська", ru: "украинский" }, Russisch: { de: "Russisch", uk: "російська", ru: "русский" }, Englisch: { de: "Englisch", uk: "англійська", ru: "английский" }, Arabisch: { de: "Arabisch", uk: "арабська", ru: "арабский" }, Türkisch: { de: "Türkisch", uk: "турецька", ru: "турецкий" }, Polnisch: { de: "Polnisch", uk: "польська", ru: "польский" }, Rumänisch: { de: "Rumänisch", uk: "румунська", ru: "румынский" } };
export function leftText(h: number): T3 {
  if (h >= 36) { const d = Math.round(h / 24); return { de: `in ${d} Tagen`, ru: `через ${d} дн.`, uk: `через ${d} дн.` }; }
  if (h >= 1.5) { const x = Math.round(h); return { de: `in ${x} Stunden`, ru: `через ${x} ч`, uk: `через ${x} год` }; }
  const m = Math.max(5, Math.round(h * 60 / 5) * 5); return { de: `in ${m} Minuten`, ru: `через ${m} мин`, uk: `через ${m} хв` };
}
export function remindText(h: number, d: { day: string; time: string; lang: string; addr: string; remote: "" | "video" | "phone"; other: string; client: boolean }): T3 {
  const left = leftText(h), P = { video: { de: "Videoanruf", uk: "відеодзвінок", ru: "видеозвонок" }, phone: { de: "Telefon", uk: "телефон", ru: "телефон" } }, who = d.client ? { de: "Dolmetscher", uk: "Перекладач", ru: "Переводчик" } : { de: "Auftraggeber", uk: "Клієнт", ru: "Клиент" };
  const one = (L: Lang3) => [
    { de: `⏰ Erinnerung: Ihr Termin ist ${left.de}.`, uk: `⏰ Нагадування: ваш термін ${left.uk}.`, ru: `⏰ Напоминание: ваш термин ${left.ru}.` }[L],
    `📅 ${d.day}${d.time ? ", " + d.time + (L === "de" ? " Uhr" : "") : ""}`,
    d.lang ? `🗣 ${{ de: "Deutsch", uk: "німецька", ru: "немецкий" }[L]} ↔ ${SPR[d.lang]?.[L] ?? d.lang}` : "",
    d.addr ? `📍 ${d.remote ? P[d.remote][L] : d.addr}` : "", d.other ? `👤 ${who[L]}: ${d.other}` : "",
  ].filter(Boolean).join("\n");
  return { de: one("de"), uk: one("uk"), ru: one("ru") };
}
export const remindSubj = (h: number): T3 => { const l = leftText(h); return { de: `Erinnerung: Ihr Termin ${l.de} (RAZOM)`, uk: `Нагадування: ваш термін ${l.uk} (RAZOM)`, ru: `Напоминание: ваш термин ${l.ru} (RAZOM)` }; };

/* ---------- E-Mail-Betreff der Mitteilungen ---------- */
export const SUBJ = {
  priceAsk: { de: "RAZOM: Angebot für Ihren Termin", uk: "RAZOM: пропозиція для вашого терміну", ru: "RAZOM: предложение для вашего термина" },
  priceOk: { de: "RAZOM: Auftragsbestätigung", uk: "RAZOM: підтвердження замовлення", ru: "RAZOM: подтверждение заказа" },
  priceRe: { de: "RAZOM: Antwort des Kunden", uk: "RAZOM: відповідь клієнта", ru: "RAZOM: ответ клиента" },
  time: { de: "RAZOM: Stimmt die Endzeit Ihres Termins?", uk: "RAZOM: чи правильний час завершення терміну?", ru: "RAZOM: верно ли время окончания термина?" },
  prepay: { de: "RAZOM: Anzahlung für Ihren Termin", uk: "RAZOM: передоплата за ваш термін", ru: "RAZOM: предоплата за ваш термин" },
  term: { de: "RAZOM: Ihr Termin", uk: "RAZOM: ваш термін", ru: "RAZOM: ваш термин" },
  urgent: { de: "RAZOM: Dringender Ersatz gesucht", uk: "RAZOM: потрібна термінова заміна", ru: "RAZOM: нужна срочная замена" },
} satisfies Record<string, T3>;
/* Kurze Antworten auf Knöpfe im Gruppen-Aushang: Sprache der Person in Telegram */
export const TAKE = { gone: { de: "Bereits vergeben", uk: "Замовлення вже взято", ru: "Заказ уже взят" }, ok: { de: "Danke! RAZOM meldet sich bei Ihnen.", uk: "Дякуємо! RAZOM зв’яжеться з вами.", ru: "Спасибо! RAZOM свяжется с вами." } } satisfies Record<string, T3>;
/* Personen-Fassung der Auftragszeilen (bis zur Übernahme nur Ort, Zeit, Sprache) */
const PLACE: Record<string, T3> = { behoerde: { de: "Behörde", uk: "Відомство", ru: "Ведомство" }, schule: { de: "Schule", uk: "Школа", ru: "Школа" }, gericht: { de: "Gericht / Notar", uk: "Суд / нотаріус", ru: "Суд / нотариус" }, bank: { de: "Bank / Versicherung", uk: "Банк / страхова", ru: "Банк / страховая" } };
const FMT: Record<string, T3> = { phone: { de: "am Telefon", uk: "телефоном", ru: "по телефону" }, video: { de: "per Video", uk: "відео", ru: "видео" }, person: { de: "persönlich", uk: "особисто", ru: "лично" }, site: { de: "vor Ort", uk: "на місці", ru: "на месте" } };
export function personOrder(L: Lang3, d: { when: string; place: string; city: string; lang: string; fmt: string; rate: string; contact: string }): string {
  const loc = [PLACE[d.place]?.[L] ?? "", d.city].filter(Boolean).join(", "), w = { de: ["Datum folgt", "Sprache", "Vergütung", "Kontakt über mich"], uk: ["дата уточнюється", "Мова", "Оплата", "Контакт через мене"], ru: ["дата уточняется", "Язык", "Оплата", "Контакт через меня"] }[L];
  const rate = d.rate.replace(/час(?:а|ов)?$/u, { de: "Std.", uk: "год", ru: "час" }[L]);
  return [`📅 ${d.when || w[0]}${loc ? " — " + loc : ""}`, `🗣 ${w[1]}: ${SPR[d.lang]?.[L] ?? (d.lang || "–")} (${(FMT[d.fmt] ?? FMT.site)[L]})`, `💶 ${w[2]}: ${rate === "30€" ? { de: "30 €/Std.", uk: "30 €/год", ru: "30€/час" }[L] : rate}`, `📩 ${w[3]}: ${d.contact}`].join("\n");
}
