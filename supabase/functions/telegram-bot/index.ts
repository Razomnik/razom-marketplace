// supabase/functions/telegram-bot/index.ts
// RAZOM · Teil 48 + Teil 54: Telegram-Bot (Webhook) und serverseitiger Proxy für die Bot API
//
// 1) Webhook (Teil 54): Telegram ruft diese Funktion bei neuen Nachrichten auf (Header X-Telegram-Bot-Api-Secret-Token).
//    /start, /anfrage, /hilfe → Antwort mit Knopf zum Öffnen der RAZOM Mini App (Anfrage in 3 Schritten ohne Registrierung).
//    Die Funktion trägt ihren Webhook selbst ein (setWebhook auf die eigene URL):
//      * beim ersten Aufruf nach jedem Kaltstart (idempotent: nur wenn die URL bei Telegram abweicht) und
//      * per GET …/functions/v1/telegram-bot?setup=1 (ruft deploy-functions.yml nach jedem Deploy auf).
//    Das Webhook-Geheimnis wird aus dem Bot-Token abgeleitet – ein neuer Token ergibt automatisch ein neues Geheimnis.
// 3) Erinnerungen (Teil 56, Teil 63: Auswahl 1 Woche / 24 Std. / 2 Std. / 1 Std. durch den Auftraggeber): POST ?cron=reminders mit Header x-razom-cron (Geheimnis aus public.razom_cron_cfg, ruft pg_cron
//    alle 10 Minuten über pg_net auf). Auftraggeber und Dolmetscher erhalten 24 Std. und 2 Std. vor dem Termin eine Nachricht
//    per Telegram (verknüpftes Konto) und – wenn RESEND_API_KEY und RESEND_FROM gesetzt sind – per E-Mail. Jede Erinnerung
//    wird in public.order_reminders vermerkt und nur einmal gesendet.
// 4) Geburtstag (Teil 64): POST ?cron=birthday (pg_cron täglich 07:00 UTC) – Gutschein + Glückwunsch.
// 2) Admin-Proxy (Teil 48): angemeldete Admins (profiles.role = 'admin') rufen freigegebene Bot-API-Methoden auf.
//    Der Bot-Token liegt nur als Secret TELEGRAM_BOT_TOKEN in Supabase – nie im Browser.
//
// Adresse der Mini App (erste gefundene): Secret MINI_APP_URL → platform_settings.telegram_webapp_url (speichert die
// Administration automatisch) → Secret SITE_URL → Link t.me/<bot>/<app> (platform_settings.telegram_bot_username/_app_name).
//
// Deploy: supabase functions deploy telegram-bot --no-verify-jwt   (Prüfung erfolgt hier im Code; automatisch per GitHub Action)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const BOT = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const SB_URL = (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/+$/, "");
const SELF_URL = `${SB_URL}/functions/v1/telegram-bot`;
const admin = createClient(SB_URL, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const cors = { "Access-Control-Allow-Origin": Deno.env.get("SITE_URL") ?? "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "GET, POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const ALLOWED = new Set(["getMe", "getUpdates", "sendMessage", "getChat", "getWebhookInfo", "setChatMenuButton", "getChatMenuButton"]);
const UPDATES = ["message", "callback_query"];

async function tg(method: string, payload: Record<string, unknown> = {}) {
  const r = await fetch(`https://api.telegram.org/bot${BOT}/${method}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(payload) });
  const j = await r.json().catch(() => ({ ok: false, description: "Keine gültige Antwort von Telegram" }));
  if (j && typeof j.description === "string") j.description = j.description.split(BOT).join("***");
  return j as { ok: boolean; result?: any; description?: string };
}

// Webhook-Geheimnis: SHA-256 über den Bot-Token (erlaubt sind A–Z, a–z, 0–9, _ und -)
let secretP: Promise<string> | null = null;
function webhookSecret() {
  secretP ??= crypto.subtle.digest("SHA-256", new TextEncoder().encode("razom-webhook:" + BOT))
    .then((b) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("").slice(0, 48));
  return secretP;
}
function safeEq(a: string, b: string) { if (a.length !== b.length) return false; let r = 0; for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i); return r === 0; }

// ---------- Adresse der Mini App ----------
type AppTarget = { web: string; tme: string };
let appCache: { at: number; v: AppTarget } | null = null;
const httpsUrl = (u: unknown) => { const s = String(u ?? "").trim().split("#")[0]; return /^https:\/\/[^\s]+$/i.test(s) ? s : ""; };
async function appTarget(): Promise<AppTarget> {
  if (appCache && Date.now() - appCache.at < 5 * 60_000) return appCache.v;
  let web = httpsUrl(Deno.env.get("MINI_APP_URL")), tme = "";
  try {
    const { data } = await admin.from("platform_settings").select("*").limit(5);
    for (const s of data ?? []) {
      if (!web) web = httpsUrl((s as any).telegram_webapp_url);
      const bot = String((s as any).telegram_bot_username ?? "").replace(/^@/, "").trim(), app = String((s as any).telegram_app_name ?? "").trim();
      if (!tme && /^[A-Za-z0-9_]{5,64}$/.test(bot) && /^[A-Za-z0-9_]{3,64}$/.test(app)) tme = `https://t.me/${bot}/${app}`;
    }
  } catch { /* Tabelle fehlt: nur Secrets */ }
  if (!web) web = httpsUrl(Deno.env.get("SITE_URL"));
  const v = { web, tme };
  appCache = { at: Date.now(), v };
  return v;
}
const withParam = (url: string, key: string, val: string) => url + (url.includes("?") ? "&" : "?") + key + "=" + encodeURIComponent(val);

// ---------- Webhook eintragen (idempotent) ----------
let ensured: Promise<Record<string, unknown>> | null = null;
async function ensureWebhook(force = false): Promise<Record<string, unknown>> {
  if (!BOT) return { webhook_ok: false, error: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" };
  if (!SB_URL) return { webhook_ok: false, error: "SUPABASE_URL fehlt" };
  const secret = await webhookSecret();
  const info = await tg("getWebhookInfo");
  const cur = info.ok ? info.result ?? {} : {};
  const authErr = /40[13]|unauthori|forbidden|secret/i.test(String(cur.last_error_message ?? ""));
  let changed = false;
  if (force || cur.url !== SELF_URL || authErr) {
    const r = await tg("setWebhook", { url: SELF_URL, secret_token: secret, allowed_updates: UPDATES, max_connections: 20 });
    if (!r.ok) return { webhook_ok: false, error: r.description ?? "setWebhook fehlgeschlagen" };
    changed = true;
    // Befehle in drei Sprachen (einmal je Eintragung)
    const cmds: Record<string, [string, string][]> = {
      de: [["start", "RAZOM öffnen"], ["anfrage", "Dolmetscher anfragen (3 Schritte)"], ["hilfe", "Hilfe und Datenschutz"]],
      uk: [["start", "Відкрити RAZOM"], ["anfrage", "Замовити перекладача (3 кроки)"], ["hilfe", "Допомога і захист даних"]],
      ru: [["start", "Открыть RAZOM"], ["anfrage", "Заказать переводчика (3 шага)"], ["hilfe", "Помощь и защита данных"]],
    };
    await tg("setMyCommands", { commands: cmds.de.map(([command, description]) => ({ command, description })) });
    for (const lc of ["uk", "ru"]) await tg("setMyCommands", { language_code: lc, commands: cmds[lc].map(([command, description]) => ({ command, description })) });
  }
  // Teil 56: eigene URL für den Erinnerungs-Cron (pg_cron → pg_net) hinterlegen
  try { await admin.from("razom_cron_cfg").update({ url: SELF_URL, updated_at: new Date().toISOString() }).eq("id", 1); } catch { /* Migration Teil 56 fehlt */ }
  // Teil 60: Benutzername des Bots (getMe) und Mini-App-Adresse in platform_settings übernehmen, falls dort etwas anderes steht
  let botName = "";
  try {
    const me = await tg("getMe");
    botName = me.ok ? String(me.result?.username ?? "") : "";
    if (botName) {
      const { data } = await admin.from("platform_settings").select("*").limit(5);
      for (const row of data ?? []) {
        const r = row as Record<string, unknown>, patch: Record<string, unknown> = {};
        if (String(r.telegram_bot_username ?? "").replace(/^@/, "") !== botName) patch.telegram_bot_username = botName;
        const envApp = httpsUrl(Deno.env.get("MINI_APP_URL"));
        if (envApp && httpsUrl(r.telegram_webapp_url) !== envApp) patch.telegram_webapp_url = envApp;
        if (Object.keys(patch).length) { await admin.from("platform_settings").update({ ...patch, updated_at: new Date().toISOString() }).eq("id", r.id); appCache = null; }
      }
    }
  } catch { /* optional */ }
  // Menü-Knopf neben dem Eingabefeld öffnet die Mini App – neu setzen, sobald sich die Adresse geändert hat
  const app = await appTarget();
  let menu = "";
  if (app.web) {
    const cm = await tg("getChatMenuButton");
    const curUrl = cm.ok ? String(cm.result?.web_app?.url ?? "") : "";
    if (changed || force || curUrl !== app.web) {
      const r = await tg("setChatMenuButton", { menu_button: { type: "web_app", text: "RAZOM", web_app: { url: app.web } } });
      menu = r.ok ? "gesetzt" : String(r.description ?? "Fehler");
    } else menu = "aktuell";
  }
  return { webhook_ok: true, changed, url: SELF_URL, bot: botName, mini_app: app.web ? "web_app" : app.tme ? "t.me" : "fehlt", mini_app_url: app.web, menu_button: menu, pending_update_count: cur.pending_update_count ?? 0, last_error: changed ? "" : String(cur.last_error_message ?? "") };
}
function ensureOnce() {
  ensured ??= ensureWebhook().catch((e) => { ensured = null; return { webhook_ok: false, error: String(e?.message ?? e) }; });
  return ensured;
}

// ---------- Antworten des Bots ----------
type Lang = "de" | "uk" | "ru";
const TXT: Record<Lang, Record<string, string>> = {
  de: {
    hello: "Willkommen bei RAZOM – geprüfte Dolmetscher in Stuttgart und im Landkreis Ludwigsburg (Ukrainisch, Russisch und weitere Sprachen).\n\nAnfrage in 3 Schritten, ohne Registrierung: Wo und wann? → Worum geht es? → Preis und Absenden.\n\nBitte schreiben Sie keine Diagnosen oder Gesundheitsdaten in die Anfrage.",
    req: "📝 Dolmetscher anfragen (3 Schritte)", open: "RAZOM öffnen",
    help: "RAZOM vermittelt Dolmetscher. In der Mini App stellen Sie eine Anfrage in 3 Schritten; Dolmetscher antworten mit Preis, Sie wählen aus.\n\nDatenschutz: Wir speichern nur Ihre Telegram-ID, Ihren Vornamen und die Angaben Ihrer Anfrage – erst nach Ihrer Zustimmung in der Mini App. Löschen können Sie Ihr Konto jederzeit unter „Mehr“ in der App.",
    nourl: "Die Mini App ist noch nicht eingerichtet. Bitte versuchen Sie es später erneut.",
    other: "Bitte nutzen Sie den Knopf unten – dort stellen Sie Ihre Anfrage in 3 Schritten.",
  },
  uk: {
    hello: "Ласкаво просимо до RAZOM – перевірені перекладачі в Штутгарті та окрузі Людвігсбург (українська, російська та інші мови).\n\nЗаявка у 3 кроки без реєстрації: Де і коли? → Про що йдеться? → Ціна та надсилання.\n\nБудь ласка, не вказуйте діагнозів чи даних про здоров’я.",
    req: "📝 Замовити перекладача (3 кроки)", open: "Відкрити RAZOM",
    help: "RAZOM допомагає знайти перекладача. У Mini App ви подаєте заявку у 3 кроки; перекладачі надсилають ціну, ви обираєте.\n\nЗахист даних: ми зберігаємо лише ваш Telegram-ID, ім’я та дані заявки – і лише після вашої згоди в Mini App. Видалити акаунт можна будь-коли в розділі «Більше».",
    nourl: "Mini App ще не налаштовано. Спробуйте, будь ласка, пізніше.",
    other: "Скористайтеся кнопкою нижче – там можна подати заявку у 3 кроки.",
  },
  ru: {
    hello: "Добро пожаловать в RAZOM – проверенные переводчики в Штутгарте и округе Людвигсбург (украинский, русский и другие языки).\n\nЗаявка в 3 шага без регистрации: Где и когда? → О чём речь? → Цена и отправка.\n\nПожалуйста, не указывайте диагнозы и данные о здоровье.",
    req: "📝 Заказать переводчика (3 шага)", open: "Открыть RAZOM",
    help: "RAZOM помогает найти переводчика. В Mini App вы подаёте заявку в 3 шага; переводчики присылают цену, вы выбираете.\n\nЗащита данных: мы храним только ваш Telegram-ID, имя и данные заявки – и только после вашего согласия в Mini App. Удалить аккаунт можно в любой момент в разделе «Ещё».",
    nourl: "Mini App ещё не настроено. Пожалуйста, попробуйте позже.",
    other: "Воспользуйтесь кнопкой ниже – там можно подать заявку в 3 шага.",
  },
};
const langOf = (lc: unknown): Lang => { const s = String(lc ?? "").toLowerCase(); return s.startsWith("uk") ? "uk" : s.startsWith("ru") ? "ru" : "de"; };

async function keyboard(L: Record<string, string>, param: string) {
  const app = await appTarget();
  const btn = (text: string, p: string) => app.web
    ? { text, web_app: { url: withParam(app.web, "startapp", p) } }
    : app.tme ? { text, url: withParam(app.tme, "startapp", p) } : null;
  const rows = [[btn(L.req, param || "anfrage")], [btn(L.open, "start")]].filter((r) => r[0]);
  return rows.length ? { inline_keyboard: rows } : null;
}

async function handleUpdate(u: any) {
  const m = u?.message;
  if (!m || m.chat?.type !== "private" || typeof m.text !== "string") return;
  const L = TXT[langOf(m.from?.language_code)];
  const [cmd0, arg0] = m.text.trim().split(/\s+/, 2);
  const cmd = cmd0.toLowerCase().replace(/@.*$/, "");
  // Deep-Link t.me/<bot>?start=<param>: nur harmlose Zeichen weitergeben (Einladungscode oder Bereich)
  const arg = /^[A-Za-z0-9_-]{1,64}$/.test(arg0 ?? "") ? arg0 : "";
  const kb = await keyboard(L, arg);
  const text = cmd === "/hilfe" || cmd === "/help" ? L.help : cmd === "/start" || cmd === "/anfrage" ? L.hello : L.other;
  await tg("sendMessage", { chat_id: m.chat.id, text: kb ? text : text + "\n\n" + L.nourl, ...(kb ? { reply_markup: kb } : {}), disable_web_page_preview: true });
}

// ---------- Teil 56: Erinnerungen 24 Std. / 2 Std. vor dem Termin ----------
// Europe/Berlin-Wandzeit → UTC (zwei Durchläufe für die Sommerzeit-Umstellung)
const berlinFmt = new Intl.DateTimeFormat("en-US", { timeZone: "Europe/Berlin", hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit" });
function berlinOffset(ts: number) {
  const p: Record<string, number> = {};
  for (const x of berlinFmt.formatToParts(new Date(ts))) if (x.type !== "literal") p[x.type] = Number(x.value);
  return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute, p.second) - ts;
}
function berlinToUtc(day: string, time: string) {
  const d = /^(\d{4})-(\d{2})-(\d{2})/.exec(day); if (!d) return NaN;
  const tm = /^(\d{1,2}):(\d{2})/.exec(time || "") ?? [, "9", "00"];
  const wall = Date.UTC(+d[1], +d[2] - 1, +d[3], +tm[1]!, +tm[2]!);
  let ts = wall - berlinOffset(wall); ts = wall - berlinOffset(ts);
  return ts;
}
const deDay = (iso: string) => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(iso); return m ? `${m[3]}.${m[2]}.${m[1]}` : iso; };
const placeShort = (a: unknown) => { const s = String(a ?? "").trim(); if (/remote|telefon|video/i.test(s)) return s; const parts = s.split(",").map((x) => x.trim()).filter(Boolean); return parts[parts.length - 1] ?? ""; };

async function sendMail(to: string, subject: string, text: string) {
  const key = Deno.env.get("RESEND_API_KEY") ?? "", from = Deno.env.get("RESEND_FROM") ?? "";
  if (!key || !from || !/^[^@\s]+@[^@\s]+\.[a-z]{2,}$/i.test(to) || /\.invalid$/i.test(to)) return false;
  const r = await fetch("https://api.resend.com/emails", { method: "POST", headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" }, body: JSON.stringify({ from, to: [to], subject, text }) }).catch(() => null);
  return !!r && r.ok;
}

// Teil 63: Auftraggeber wählen selbst (orders.reminder_offsets: 1w, 24h, 2h, 1h); Dolmetscher: 24h + 2h.
// Pro Lauf wird je Empfänger höchstens die kleinste fällige Erinnerung gesendet (keine Doppelnachrichten bei kurzfristigen Buchungen).
const OFFSET_H: Record<string, number> = { "1w": 168, "24h": 24, "2h": 2, "1h": 1 };
const SLACK_H = 0.25;   // Cron läuft alle 10 Minuten
function dueKind(offsets: string[], h: number) {
  const ks = offsets.filter((k) => OFFSET_H[k] && h > 0 && h <= OFFSET_H[k] + SLACK_H).sort((a, b) => OFFSET_H[a] - OFFSET_H[b]);
  return ks[0] ?? "";
}
function leftText(h: number) {
  if (h >= 36) { const d = Math.round(h / 24); return { de: `in ${d} Tagen`, ru: `через ${d} дн.`, uk: `через ${d} дн.` }; }
  if (h >= 1.5) { const x = Math.round(h); return { de: `in ${x} Stunden`, ru: `через ${x} ч`, uk: `через ${x} год` }; }
  const m = Math.max(5, Math.round(h * 60 / 5) * 5); return { de: `in ${m} Minuten`, ru: `через ${m} мин`, uk: `через ${m} хв` };
}
const LANG_RU: Record<string, string> = { Ukrainisch: "украинский", Russisch: "русский", Deutsch: "немецкий" };
const isRemoteAddr = (a: unknown) => /remote|telefon|video/i.test(String(a ?? ""));

async function reminderSweep() {
  const now = Date.now(), today = new Date(now - 864e5).toISOString().slice(0, 10), until = new Date(now + 8 * 864e5).toISOString().slice(0, 10);
  const { data: orders, error } = await admin.from("orders").select("*").eq("status", "angenommen").gte("order_date", today).lte("order_date", until).limit(1000);
  if (error) return { ok: false, error: error.message };
  const out = { checked: orders?.length ?? 0, telegram: 0, email: 0, skipped: 0 };
  const app = await appTarget();
  for (const o of orders ?? []) {
    if (String(o.service_type ?? "") === "written_doc") continue;           // Übersetzungen haben eine Frist, keinen Termin
    const start = berlinToUtc(String(o.order_date ?? ""), String(o.event_time ?? ""));
    if (!Number.isFinite(start)) continue;
    const h = (start - now) / 3600e3;
    if (h <= 0) continue;
    const chosen = Array.isArray(o.reminder_offsets) ? (o.reminder_offsets as string[]).filter((k) => OFFSET_H[k]) : ["24h", "2h"];
    for (const [uid, role] of [[o.client_id, "client"], [o.translator_id, "translator"]] as [string, string][]) {
      if (!uid) continue;
      const kind = dueKind(role === "client" ? chosen : ["24h", "2h"], h);
      if (!kind) continue;
      const { data: ins } = await admin.from("order_reminders").upsert({ order_id: String(o.id), kind, recipient: String(uid), sent_at: new Date().toISOString() }, { onConflict: "order_id,kind,recipient", ignoreDuplicates: true }).select("order_id");
      if (!ins || !ins.length) { out.skipped++; continue; }                    // schon gesendet
      const left = leftText(h), time = o.event_time ? String(o.event_time).slice(0, 5) : "";
      const lang = String(o.language ?? ""), addr = String(o.event_address ?? "").trim(), remote = isRemoteAddr(addr);
      const other = role === "client" ? (o.translator_name ? o.translator_name : "") : (o.client_name ? o.client_name : "");
      const text = [
        `⏰ Erinnerung: Ihr Termin ist ${left.de}.`,
        `📅 ${deDay(String(o.order_date))}${time ? ", " + time + " Uhr" : ""}`,
        lang ? `🗣 Deutsch ↔ ${lang}` : "",
        addr ? `📍 ${remote ? (/video/i.test(addr) ? "Videoanruf" : "Telefon") : addr}` : "",
        other ? (role === "client" ? `👤 Dolmetscher: ${other}` : `👤 Auftraggeber: ${other}`) : "",
        "",
        `⏰ Напоминание: ваша встреча ${left.ru}${lang && LANG_RU[lang] ? " · " + LANG_RU[lang] : ""}.`,
        `⏰ Нагадування: ваша зустріч ${left.uk}.`,
      ].filter((x, i) => x || i === 5).join("\n");
      const rows: unknown[][] = [];
      if (app.web) rows.push([{ text: role === "client" ? "💬 Связаться / Kontakt" : "💬 Chat", web_app: { url: withParam(app.web, "startapp", role === "client" ? "anfragen" : "meine") } }]);
      if (addr && !remote) rows.push([{ text: "🗺 Route", url: "https://www.google.com/maps/search/?api=1&query=" + encodeURIComponent(addr) }]);
      const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", uid).maybeSingle();
      if (link?.telegram_id && BOT) {
        const r = await tg("sendMessage", { chat_id: link.telegram_id, text, ...(rows.length ? { reply_markup: { inline_keyboard: rows } } : {}), disable_web_page_preview: true });
        if (r.ok) out.telegram++;
      }
      const { data: u } = await admin.auth.admin.getUserById(String(uid)).catch(() => ({ data: null as any }));
      const mail = u?.user?.email ?? "";
      if (mail && await sendMail(mail, `Erinnerung: Ihr Termin ${left.de} (RAZOM)`, text + (app.web ? `\n\n${app.web}` : ""))) out.email++;
    }
  }
  return { ok: true, ...out };
}

// ---------- Teil 64: Geburtstag – Gutschein (SQL razom_birthday_run) und Glückwunsch per Telegram ----------
const eur = (n: unknown) => new Intl.NumberFormat("de-DE", { style: "currency", currency: "EUR" }).format(Number(n) || 0);
async function birthdaySweep() {
  const { data, error } = await admin.rpc("razom_birthday_run");
  if (error) return { ok: false, error: error.message };
  const out = { ok: true, date: data?.date, granted: (data?.granted ?? []).length, expired: data?.expired ?? 0, telegram: 0 };
  const app = await appTarget();
  for (const g of data?.granted ?? []) {
    const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", g.id).maybeSingle();
    if (!link?.telegram_id || !BOT) continue;
    const name = String(g.name ?? "").trim(), until = deDay(String(g.until ?? "")), amount = eur(g.amount);
    const text = [
      `🎉 ${name ? name + ", с" : "С"} днём рождения! Команда RAZOM желает вам здоровья, радости и лёгких встреч без языковых барьеров.`,
      `🎁 Ваш подарок: купон на ${amount} – действует до ${until} и автоматически применяется к следующей заявке.`,
      "",
      `🎉 ${name ? name + ", з" : "З"} днем народження! Ваш подарунок: купон на ${amount} до ${until}.`,
      `🎉 Alles Gute zum Geburtstag${name ? ", " + name : ""}! Ihr Geschenk: Gutschein über ${amount}, gültig bis ${until}.`,
    ].join("\n");
    const kb = app.web ? { inline_keyboard: [[{ text: "🎁 Купон / Gutschein", web_app: { url: withParam(app.web, "startapp", "kabinett") } }], [{ text: "📝 Заявка / Anfrage", web_app: { url: withParam(app.web, "startapp", "anfrage") } }]] } : undefined;
    const r = await tg("sendMessage", { chat_id: link.telegram_id, text, ...(kb ? { reply_markup: kb } : {}), disable_web_page_preview: true });
    if (r.ok) out.telegram++;
  }
  return out;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const url = new URL(req.url);

  // Einrichtung: GET ?setup=1 (öffentlich, idempotent – trägt nur die eigene URL ein, gibt kein Geheimnis preis)
  if (req.method === "GET") {
    if (url.searchParams.has("setup")) { ensured = null; const r = await ensureOnce(); return json({ ok: r.webhook_ok === true, ...r }); }
    return json({ ok: true, service: "razom-telegram-bot" });
  }
  if (req.method !== "POST") return json({ ok: false, description: "Nur POST" }, 405);

  // Teil 56: Erinnerungs-Cron
  if (url.searchParams.get("cron") === "reminders") {
    const sec = req.headers.get("x-razom-cron") ?? "";
    const { data: cfg } = await admin.from("razom_cron_cfg").select("secret").eq("id", 1).maybeSingle();
    if (!cfg?.secret || !sec || !safeEq(sec, String(cfg.secret))) return json({ ok: false }, 403);
    return json(await reminderSweep());
  }
  if (url.searchParams.get("cron") === "birthday") {   // Teil 64
    const sec = req.headers.get("x-razom-cron") ?? "";
    const { data: cfg } = await admin.from("razom_cron_cfg").select("secret").eq("id", 1).maybeSingle();
    if (!cfg?.secret || !sec || !safeEq(sec, String(cfg.secret))) return json({ ok: false }, 403);
    return json(await birthdaySweep());
  }

  // Telegram-Webhook
  const hdr = req.headers.get("x-telegram-bot-api-secret-token");
  if (hdr !== null) {
    if (!BOT || !safeEq(hdr, await webhookSecret())) return new Response("forbidden", { status: 403 });
    try { await handleUpdate(await req.json()); } catch (e) { console.error("telegram update", e); }
    return new Response("ok");   // immer 200, sonst wiederholt Telegram die Zustellung
  }

  // Erster Aufruf nach Kaltstart: Webhook sicherstellen (wartet nicht)
  if (BOT) ensureOnce();

  // Admin-Proxy
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data } = jwt && !jwt.startsWith("sb_") ? await admin.auth.getUser(jwt) : { data: null };
  const user = data?.user;
  if (!user) return json({ ok: false, description: "Nicht angemeldet" }, 401);
  const { data: p } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
  if (p?.role !== "admin") return json({ ok: false, description: "Nur für Administratoren" }, 403);
  let b: { method?: string; payload?: Record<string, unknown> };
  try { b = await req.json(); } catch { return json({ ok: false, description: "Ungültige Anfrage" }, 400); }
  const method = String(b?.method ?? "");
  if (method === "ping") return json({ ok: true, result: { configured: !!BOT } });
  if (!BOT) return json({ ok: false, description: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" }, 500);
  if (method === "reminderSweep") return json({ ok: true, result: await reminderSweep() });   // Teil 56: Admin-Testlauf
  if (method === "birthdaySweep") return json({ ok: true, result: await birthdaySweep() });   // Teil 64: Admin-Testlauf
  if (method === "setupWebhook") { appCache = null; ensured = null; return json({ ok: true, result: await ensureWebhook(true) }); }
  if (!ALLOWED.has(method)) return json({ ok: false, description: "Methode nicht erlaubt" }, 400);
  try { return json(await tg(method, b?.payload ?? {}), 200); }
  catch { return json({ ok: false, description: "Telegram ist nicht erreichbar" }, 502); }
});
