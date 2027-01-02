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
// 5) Gruppen (Teil 65): Nachrichten in platform_settings.news_group_id werden klassifiziert; Übersetzungsanfragen werden gelöscht,
//    anonymisiert in translators_group_id angekündigt (Knopf „Übernehmen“), der Autor bekommt einen Hinweis. /chatid nennt die Gruppen-ID.
// 4) Geburtstag (Teil 64): POST ?cron=birthday (pg_cron täglich 07:00 UTC) – Gutschein + Glückwunsch.
// 6) Teil 66: /start bietet „📱 Telefonnummer teilen“ (request_contact) – der geteilte EIGENE Kontakt wird normalisiert in
//    telegram_phone_verifications vermerkt, die Mini App meldet den Kunden damit an (telegram-auth mode "phone").
//    Änderungsanträge (Name/Telefon): Admins bekommen eine Nachricht mit „✅ Bestätigen“ / „❌ Ablehnen“ (callback pcr:ok|no:<id>).
//    Gutschein-Geschenk: Proxy-Methode couponNotify schickt dem Kunden die Nachricht über @RazomApp.
// 7) Teil 71: subOffer (Admin) – Abo-Vorschlag mit Monatsstatistik und Knopf (startapp=abo); subRequest (Kunde) – Abo-Wunsch an die Admins.
// 8) Teil 73: Jede neue Anfrage aus der App erscheint automatisch in der Auftragsgruppe (platform_settings.orders_group_id, saubere Vorlage
//    ohne Kundendaten, Knopf „Übernehmen“) – sofort per orderNotify und als Nachhol-Lauf im Erinnerungs-Cron. groupForward {force} = erneut senden.
// 9) Teil 95: Nach dem Termin fragt der Bot nach 1–5 Sternen (+ Kommentar als Antwort), Admins erfahren es sofort;
//    groupInvite (Admin) postet die Einladung in die App in die Kundengruppe (optional angeheftet).
// 10) Teil 96: Telegram Business – Antwortentwürfe für Kundennachrichten im persönlichen Telegram des Inhabers (nur pinned_tg_id).
// 11) Teil 101: Ein Chat in der App – dmSend/dmTick: Kundennachricht → Bot-Chat des Inhabers (Antwort auf diese Nachricht erscheint in der App),
//     außerhalb der Zeiten bzw. nach der Wartezeit Hinweis + KI-Assistent im selben Chat.
//     Teil 120: dmOwner (Admin) antwortet aus der App; dmSend {urgent} = dringende Frage außerhalb der Arbeitszeit.
// 12) Teil 133: Anfrage ohne Registrierung – Belegung laut Google Tabelle (Secret GOOGLE_SHEET_CHECK_URL). Frei → Meldung an den Inhaber mit
//     „Принять“ / „Передать коллегам“; belegt → anonymer Aushang in der Dolmetscher-Gruppe mit „Взять заказ“ (Name und Telefon erst danach, privat).
//     Optional: ADMIN_CHAT_ID und TRANSLATORS_CHAT_ID (sonst Admin-Chats bzw. translators_group_id / orders_group_id aus den Einstellungen).
// 2) Admin-Proxy (Teil 48): angemeldete Admins (profiles.role = 'admin') rufen freigegebene Bot-API-Methoden auf.
//    Der Bot-Token liegt nur als Secret TELEGRAM_BOT_TOKEN in Supabase – nie im Browser.
//
// Adresse der Mini App (erste gefundene): Secret MINI_APP_URL → platform_settings.telegram_webapp_url (speichert die
// Administration automatisch) → Secret SITE_URL → Link t.me/<bot>/<app> (platform_settings.telegram_bot_username/_app_name).
//
// Deploy: supabase functions deploy telegram-bot --no-verify-jwt   (Prüfung erfolgt hier im Code; automatisch per GitHub Action)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";
import { withCors } from "../_shared/cors.ts";
import { aiBizDraft, aiChat, aiIntake } from "../_shared/ai_intake.ts";   // Teil 80/81/96
import { clientIp, hashKey, ipRateOk, rateOk, securityLog } from "../_shared/security.ts";   // Teil 82: securityLog
import { nameVerdict } from "../_shared/pcr_rules.ts";   // Teil 118
import { cleanJsonBody, str } from "../_shared/validate.ts";   // Teil 99
import { addrToken, addrTokenClient } from "../_shared/address_link.ts";   // Teil 119
import { refundSweep } from "../_shared/prepay.ts";   // Teil 149
import { feeSweep } from "../_shared/stripe_fee.ts";   // Teil 202
import { type Busy, sheetBusy } from "../_shared/availability.ts";   // Teil 133
import { REMINDER_TITLE, reminderMail } from "../_shared/reminder_mail.ts";   // Teil 150
import { withdrawalAt, withdrawalMail } from "../_shared/withdrawal_mail.ts";   // Teil 172
import { healthHint, mailReason, type MailLang, receiptMail, SUPPORT_MAIL } from "../_shared/receipt_mail.ts";   // Teil 230
import { receiptName, receiptOf, receiptPdf } from "../_shared/receipt_pdf.ts";   // Teil 230
import { APP_BASE_URL, APP_URL, appUrl } from "../_shared/app_url.ts";   // Teil 174
import { aboText, ADDR_LINK, ADDR_SUBJ, addrText, billText, birthday, BTN, btn3, changeText, couponText, DIRECT, docNo, docReady, FB, giftText, langOfLocale, personOrder, phoneAsk, priceNo, priceYes, supportAnswer, remindSubj, remindText, say3, stateText, SUBJ, TAKE, URGENT, URGENT_FOOT } from "../_shared/bot_i18n.ts";   // Teil 215

const BOT = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const SB_URL = (Deno.env.get("SUPABASE_URL") ?? "").replace(/\/+$/, "");
const SELF_URL = `${SB_URL}/functions/v1/telegram-bot`;
const admin = createClient(SB_URL, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const cors = { "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "GET, POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const ALLOWED = new Set(["getMe", "getUpdates", "sendMessage", "getChat", "getWebhookInfo", "setChatMenuButton", "getChatMenuButton"]);
const UPDATES = ["message", "callback_query", "business_connection", "business_message"];   // Teil 96: Telegram Business

type TgResult = { ok: boolean; result?: any; description?: string; parameters?: { migrate_to_chat_id?: number } };
async function tgRaw(method: string, payload: Record<string, unknown>): Promise<TgResult> {
  const r = await fetch(`https://api.telegram.org/bot${BOT}/${method}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(payload) });
  const j = await r.json().catch(() => ({ ok: false, description: "Keine gültige Antwort von Telegram" }));
  if (j && typeof j.description === "string") j.description = j.description.split(BOT).join("***");
  return j;
}
// Teil 135: Wird eine Gruppe zur Supergruppe, bekommt sie eine neue ID. Telegram nennt sie in parameters.migrate_to_chat_id:
// neue ID merken, speichern und denselben Aufruf einmal wiederholen.
const movedChats = new Map<string, string>();
async function tg(method: string, payload: Record<string, unknown> = {}): Promise<TgResult> {
  const from = String(payload.chat_id ?? ""), known = movedChats.get(from);
  const j = await tgRaw(method, known ? { ...payload, chat_id: known } : payload);
  const to = String(j?.parameters?.migrate_to_chat_id ?? "");
  if (j?.ok || !from || !/^-\d+$/.test(to) || to === from) return j;
  await chatMoved(from, to);
  return await tgRaw(method, { ...payload, chat_id: to });
}
async function chatMoved(from: string, to: string) {
  if (movedChats.get(from) === to) return;
  movedChats.set(from, to);
  console.warn(`Telegram-Gruppe ${from} ist jetzt ${to}`);
  const fields: string[] = [], envs = ["TRANSLATORS_CHAT_ID", "ADMIN_CHAT_ID"].filter((k) => (Deno.env.get(k) ?? "").trim() === from);
  try {
    const { data } = await admin.from("platform_settings").select("*").limit(5);
    for (const row of (data ?? []) as Record<string, unknown>[]) {
      const hit = ["orders_group_id", "translators_group_id", "news_group_id"].filter((k) => String(row[k] ?? "").trim() === from);
      if (!hit.length) continue;
      const { error } = await admin.from("platform_settings").update({ ...Object.fromEntries(hit.map((k) => [k, to])), updated_at: new Date().toISOString() }).eq("id", row.id);
      if (error) console.error("chatMoved", error.message); else fields.push(...hit);
    }
    grpCache = null;
    if (!fields.length && !envs.length) return;
    const text = `ℹ️ Telegram изменил ID группы (она стала супергруппой).\nСтарый: ${from}\nНовый: ${to}\n` + (fields.length ? `\n✅ Новый ID сохранён в настройках (${fields.join(", ")}), делать ничего не нужно.` : "")
      + (envs.length ? `\n❗ Обновите секрет ${envs.join(" и ")} в Supabase → Edge Functions → Secrets. До этого бот сам подставляет новый ID.` : "");
    for (const c of await adminChats()) await tgRaw("sendMessage", { chat_id: c, text });
  } catch (e) { console.error("chatMoved", e); }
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
const httpsUrl = (u: unknown) => { const s = appUrl(u).split("#")[0]; return /^https:\/\/[^\s]+$/i.test(s) ? s : ""; };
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
  const updOk = Array.isArray(cur.allowed_updates) && UPDATES.every((x) => (cur.allowed_updates as string[]).includes(x));   // Teil 96
  if (force || cur.url !== SELF_URL || authErr || !updOk) {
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
        const savedApp = String(r.telegram_webapp_url ?? "").trim(), wantApp = envApp || httpsUrl(savedApp);   // Teil 174: alte Adresse auch in den Einstellungen ersetzen
        if (wantApp && savedApp !== wantApp) patch.telegram_webapp_url = wantApp;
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
    hello: "Willkommen bei RAZOM – geprüfte Dolmetscher und Übersetzer in Stuttgart und dem Landkreis Ludwigsburg: Deutsch ↔ Ukrainisch / Russisch.\n\nAnfrage in 3 Schritten, ohne Registrierung: Wo und wann? → Worum geht es? → Preis und Absenden.\n\nBitte schreiben Sie keine Diagnosen oder Gesundheitsdaten in die Anfrage.",
    req: "📝 Dolmetscher anfragen (3 Schritte)", open: "RAZOM öffnen",
    help: "RAZOM vermittelt Dolmetscher. In der Mini App stellen Sie eine Anfrage in 3 Schritten; Dolmetscher antworten mit Preis, Sie wählen aus.\n\nDatenschutz: Wir speichern nur Ihre Telegram-ID, Ihren Vornamen und die Angaben Ihrer Anfrage – erst nach Ihrer Zustimmung in der Mini App. Löschen können Sie Ihr Konto jederzeit unter „Mehr“ in der App.",
    nourl: "Die Mini App ist noch nicht eingerichtet. Bitte versuchen Sie es später erneut.",
    other: "Bitte nutzen Sie den Knopf unten – dort stellen Sie Ihre Anfrage in 3 Schritten.",
  },
  uk: {
    hello: "Ласкаво просимо до RAZOM — перевірені усні та письмові перекладачі у Штутгарті та окрузі Людвігсбург: переклад з німецької на українську та російську мови (і навпаки).\n\nЗаявка у 3 кроки без реєстрації: Де і коли? → Про що йдеться? → Ціна та надсилання.\n\nБудь ласка, не вказуйте діагнозів чи даних про здоров’я.",
    req: "📝 Замовити перекладача (3 кроки)", open: "Відкрити RAZOM",
    help: "RAZOM допомагає знайти перекладача. У Mini App ви подаєте заявку у 3 кроки; перекладачі надсилають ціну, ви обираєте.\n\nЗахист даних: ми зберігаємо лише ваш Telegram-ID, ім’я та дані заявки – і лише після вашої згоди в Mini App. Видалити акаунт можна будь-коли в розділі «Більше».",
    nourl: "Mini App ще не налаштовано. Спробуйте, будь ласка, пізніше.",
    other: "Скористайтеся кнопкою нижче – там можна подати заявку у 3 кроки.",
  },
  ru: {
    hello: "Добро пожаловать в RAZOM — проверенные устные и письменные переводчики в Штутгарте и округе Людвигсбург: перевод с немецкого на украинский и русский языки (и наоборот).\n\nЗаявка в 3 шага без регистрации: Где и когда? → О чём речь? → Цена и отправка.\n\nПожалуйста, не указывайте диагнозы и данные о здоровье.",
    req: "📝 Заказать переводчика (3 шага)", open: "Открыть RAZOM",
    help: "RAZOM помогает найти переводчика. В Mini App вы подаёте заявку в 3 шага; переводчики присылают цену, вы выбираете.\n\nЗащита данных: мы храним только ваш Telegram-ID, имя и данные заявки – и только после вашего согласия в Mini App. Удалить аккаунт можно в любой момент в разделе «Ещё».",
    nourl: "Mini App ещё не настроено. Пожалуйста, попробуйте позже.",
    other: "Воспользуйтесь кнопкой ниже – там можно подать заявку в 3 шага.",
  },
};
const langOf = (lc: unknown): Lang => { const s = String(lc ?? "").toLowerCase(); return s.startsWith("uk") ? "uk" : s.startsWith("ru") ? "ru" : "de"; };

// Teil 215: Sprache der Person = ihre Wahl in der App (profiles.locale); null = unbekannt
async function userLang(uid: unknown): Promise<Lang | null> {
  if (!uid) return null;
  try { const { data } = await admin.from("profiles").select("locale").eq("id", String(uid)).maybeSingle(); return langOfLocale((data as any)?.locale); } catch { return null; }
}

async function keyboard(L: Record<string, string>, param: string) {
  const app = await appTarget();
  const btn = (text: string, p: string) => app.web
    ? { text, web_app: { url: withParam(app.web, "startapp", p) } }
    : app.tme ? { text, url: withParam(app.tme, "startapp", p) } : null;
  const rows = [[btn(L.req, param || "anfrage")], [btn(L.open, "start")]].filter((r) => r[0]);
  return rows.length ? { inline_keyboard: rows } : null;
}

// ---------- Teil 65: Nachrichtengruppe moderieren, Anfragen an die Dolmetscher-Gruppe weitergeben ----------
type GroupCfg = { news: string; tr: string; defTid: string; bot: string; contact: string; orders: string; auto: boolean; freeTake: boolean; market: boolean };
let grpCache: { at: number; v: GroupCfg } | null = null;
// Teil 189: Betriebsart „Solo“ – der Inhaber arbeitet allein, nichts geht an Kollegen (weder automatisch noch per Knopf in alten Nachrichten)
const SOLO_TEXT = "Режим «Работаю сам»: передача коллегам выключена. Включить: Настройки → Платформа → «Маркетплейс».";
const isMarket = async () => (await groupCfg()).market;
async function groupCfg(): Promise<GroupCfg> {
  if (grpCache && Date.now() - grpCache.at < 60_000) return grpCache.v;
  const v: GroupCfg = { news: "", tr: "", defTid: "", bot: "", contact: "", orders: "", auto: true, freeTake: true, market: false };
  try {
    const { data, error } = await admin.from("platform_settings").select("*").limit(5);
    for (const r of (data ?? []) as Record<string, unknown>[]) {
      v.news ||= String(r.news_group_id ?? "").trim(); v.tr ||= String(r.translators_group_id ?? "").trim();
      v.defTid ||= String(r.default_translator_id ?? "").trim(); v.bot ||= String(r.telegram_bot_username ?? "").replace(/^@/, "").trim();
      v.contact ||= String(r.group_contact ?? "").trim();   // Teil 67
      v.orders ||= String(r.orders_group_id ?? "").trim(); if (r.orders_group_auto === false) v.auto = false;   // Teil 73
      if (r.marketplace_enabled !== false) v.market = true;   // Teil 189: Spalte fehlt noch = wie bisher
      if (r.unverified_link_take === false) v.freeTake = false;   // Teil 136: Plattform-Einstellungen im Admin-Bereich
    }
    if (error) v.market = grpCache?.v.market ?? false;
    if (error) v.freeTake = grpCache?.v.freeTake ?? false;   // im Zweifel die strengere Seite
    v.contact ||= "@razom_hilfe";
  } catch { /* Migration fehlt */ }
  grpCache = { at: Date.now(), v };
  return v;
}
const sameChat = (cfgId: string, chat: any) => !!cfgId && (String(chat?.id) === cfgId || (!!chat?.username && "@" + String(chat.username).toLowerCase() === cfgId.toLowerCase()));

// Klassifikator (Heuristik DE/UA/RU, läuft in Millisekunden): Dolmetsch-/Übersetzungsbezug + Bitte/Termin
const RX_TR = /(перевод|переклад|толмач|dolmetsch|übersetz|uebersetz|translator|interpreter|сопровод|супровод|begleit)/i;
const RX_NEED = /(нуж(ен|на|но|ны)|ищу|ищем|шукаю|шукаємо|потр[іi]бен|потр[іi]бна|потр[іi]бно|требуется|кто\s+может|хто\s+може|помогите|допоможіть|подскажите\s+переводчика|порекомендуйте|suche|brauche|benötige|gesucht|wer\s+kann|kann\s+jemand)/i;
const RX_WHEN = /(\b\d{1,2}[.:]\d{2}\b|\b\d{1,2}\.\d{1,2}\.?(\d{2,4})?\b|завтра|сегодня|сьогодні|післязавтра|послезавтра|morgen|heute|понед|вівтор|вторник|сред|серед|четвер|пятниц|п.ятниц|субот|неділ|воскрес|montag|dienstag|mittwoch|donnerstag|freitag)/i;
const RX_PLACE = /(врач|л[іi]кар|арцт|arzt|klinik|krankenhaus|больниц|л[іi]карн|jobcenter|джобцентр|ausländerbehörde|ауслендер|behörde|амт|amt\b|termin|термин|школ|schule|kita|садик|суд|gericht|нотар|notar|bank|банк|versicherung|страхов)/i;
const RX_NEWS_Q = /^(а\s+)?(правда|когда|почему|зачем|чому|коли|wann|warum|stimmt)/i;
function classify(text: string) {
  const s = text.slice(0, 1500); let score = 0;
  if (RX_TR.test(s)) score += 2;
  if (RX_NEED.test(s)) score += 1;
  if (RX_WHEN.test(s)) score += 1;
  if (RX_PLACE.test(s)) score += 1;
  if (RX_NEWS_Q.test(s.trim())) score -= 1;
  return { isRequest: RX_TR.test(s) && score >= 3, score };
}
const LANG_GUESS: [RegExp, string][] = [[/украин|україн|ukrain|укр\b/i, "Ukrainisch"], [/русск|рос[іi]йськ|russisch|рус\b/i, "Russisch"]];
const CAT_GUESS: [RegExp, string][] = [[/врач|л[іi]кар|arzt|klinik|krankenhaus|больниц|л[іi]карн|стоматолог|zahnarzt/i, "Arzt / Krankenhaus"], [/jobcenter|джобцентр|ausländerbehörde|ауслендер|behörde|амт|amt\b|rathaus|бюргерамт|bürgeramt|familienkasse/i, "Behörde"], [/школ|schule|kita|садик|детсад/i, "Schule / Kita"], [/суд|gericht|нотар|notar/i, "Gericht / Notar"], [/bank|банк|versicherung|страхов/i, "Bank / Versicherung"]];
const TOWNS = ["Stuttgart", "Ludwigsburg", "Esslingen", "Waiblingen", "Böblingen", "Sindelfingen", "Leonberg", "Fellbach", "Kornwestheim", "Bietigheim-Bissingen", "Bietigheim", "Asperg", "Marbach", "Remseck", "Ditzingen", "Gerlingen", "Kirchheim", "Heilbronn", "Backnang", "Schorndorf", "Göppingen", "Tübingen", "Reutlingen", "Pforzheim", "Karlsruhe"];
function parseRequest(text: string) {
  const out: Record<string, string> = {};
  for (const [re, v] of LANG_GUESS) if (re.test(text)) { out.lang = v; break; }
  for (const [re, v] of CAT_GUESS) if (re.test(text)) { out.cat = v; break; }
  const town = TOWNS.find((x) => new RegExp(x.replace("ö", "(ö|oe|o)"), "i").test(text)) || (/штутгарт/i.test(text) ? "Stuttgart" : /людвигсбург|людвігсбург/i.test(text) ? "Ludwigsburg" : "");
  if (town) out.city = town;
  const plz = /\b(7\d{4})\b/.exec(text); if (plz) out.plz = plz[1];
  const date = /\b(\d{1,2})\.(\d{1,2})(?:\.(\d{2,4}))?\b/.exec(text); if (date) out.date = `${date[1].padStart(2, "0")}.${date[2].padStart(2, "0")}${date[3] ? "." + date[3] : ""}`;
  else { const rel = /(завтра|послезавтра|післязавтра|сегодня|сьогодні|morgen|übermorgen|heute)/i.exec(text); if (rel) out.date = rel[1]; }
  const rest = date ? text.replace(date[0], " ") : text;
  const time = /\b([01]?\d|2[0-3]):([0-5]\d)\b/.exec(rest) ?? /\b([01]?\d|2[0-3])\.([0-5]\d)\b(?!\.\d)/.exec(rest); if (time) out.time = `${time[1].padStart(2, "0")}:${time[2]}`;
  if (/онлайн|online|видео|відео|video|zoom|телефон|telefon/i.test(text)) out.format = "Telefon / Video";
  if (/присяжн|присяжн|beeidigt|beglaubigt|заверен|завірен/i.test(text)) out.sworn = "1";
  return out;
}
function announceText(p: Record<string, string>, head: string) {
  return [
    head,
    p.cat ? `📂 ${p.cat}` : "",
    `🗣 Deutsch ↔ ${p.lang ?? "Ukrainisch / Russisch"}`,
    `📅 ${p.date ?? "Termin nach Absprache"}${p.time ? ", " + p.time + " Uhr" : ""}`,
    `📍 ${p.format || [p.plz, p.city].filter(Boolean).join(" ") || "Region Stuttgart / Ludwigsburg"}`,
    p.dur ? `⏱ ca. ${p.dur}` : "",
    p.sworn ? "⚖️ Beeidigt / beglaubigt gewünscht" : "",
    p.price ? `💶 Richtwert: ${p.price}` : "",
    "",
    "Kontaktdaten des Kunden gibt RAZOM nach der Zusage weiter. / Контакты клиента RAZOM передаст после отклика.",
  ].filter((x, i, a) => x || (i > 0 && a[i - 1])).join("\n");
}
const takeKb = (id: string) => ({ inline_keyboard: [[{ text: "✋ Übernehmen / Беру заказ", callback_data: "gtake:" + id }]] });
function later(p: Promise<unknown>) { const er = (globalThis as any).EdgeRuntime; if (er?.waitUntil) er.waitUntil(p); else p.catch(() => {}); }
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const NOTE: Record<Lang, string> = {
  ru: "✅ Заявка передана переводчикам! Зарегистрируйтесь в приложении RAZOM, чтобы удобно выставлять заказы, получать напоминания и бонусы.",
  uk: "✅ Заявку передано перекладачам! Зареєструйтеся в застосунку RAZOM, щоб зручно створювати замовлення, отримувати нагадування та бонуси.",
  de: "✅ Ihre Anfrage wurde an unsere Dolmetscher weitergegeben! Registrieren Sie sich in der RAZOM-App für Anfragen, Erinnerungen und Boni.",
};
async function adminChats(extraUid = ""): Promise<number[]> {
  const ids = new Set<number>();
  try {
    const { data: admins } = await admin.from("profiles").select("id").eq("role", "admin");
    const uids = [...(admins ?? []).map((a: any) => String(a.id)), ...(extraUid ? [extraUid] : [])];
    if (uids.length) { const { data } = await admin.from("telegram_links").select("telegram_id").in("user_id", uids); for (const r of data ?? []) if (r.telegram_id) ids.add(Number(r.telegram_id)); }
    const { data: at } = await admin.from("admin_telegram").select("telegram_id");   // Teil 66
    for (const r of at ?? []) if (r.telegram_id) ids.add(Number(r.telegram_id));
  } catch { /* optional */ }
  return [...ids];
}

async function handleNewsMessage(m: any, cfg: GroupCfg) {
  const text = String(m.text ?? m.caption ?? "").trim();
  if (!text || m.from?.is_bot || text.startsWith("/")) return;
  if (!classify(text).isRequest) return;                                    // normale Kommentare bleiben unberührt
  const parsed = parseRequest(text);
  const L = langOf(m.from?.language_code ?? (/[іїєґ]/i.test(text) ? "uk" : /[а-яё]/i.test(text) ? "ru" : "de"));
  const del = await tg("deleteMessage", { chat_id: m.chat.id, message_id: m.message_id });
  const { data: row } = await admin.from("group_requests").insert({
    source: "news", source_chat: String(m.chat.id), author_tg_id: m.from?.id ?? null, author_name: [m.from?.first_name, m.from?.last_name].filter(Boolean).join(" ").slice(0, 120),
    author_username: String(m.from?.username ?? ""), original_text: text.slice(0, 4000), parsed, announce_chat: cfg.tr,
  }).select("id").single();
  const id = String(row?.id ?? "");
  if (cfg.tr && id) {
    const a = await tg("sendMessage", { chat_id: cfg.tr, text: announceText(parsed, "🆕 Neue Anfrage aus der Nachrichtengruppe / Новая заявка"), reply_markup: takeKb(id), disable_web_page_preview: true });
    if (a.ok) await admin.from("group_requests").update({ announce_msg_id: a.result?.message_id ?? null }).eq("id", id);
  }
  // Hinweis an den Autor: privat (wenn er den Bot schon gestartet hat), sonst 15 Sekunden in der Gruppe
  const bot = cfg.bot || "RazomApp", app = await appTarget();
  const privKb = app.web ? { inline_keyboard: [[{ text: "📱 RAZOM", web_app: { url: withParam(app.web, "startapp", "anfrage") } }]] } : { inline_keyboard: [[{ text: "📱 @" + bot, url: `https://t.me/${bot}?start=anfrage` }]] };
  let how = "failed";
  if (m.from?.id) { const p = await tg("sendMessage", { chat_id: m.from.id, text: NOTE[L], reply_markup: privKb }); if (p.ok) how = "private"; }
  if (how !== "private") {
    const who = m.from?.username ? "@" + m.from.username : String(m.from?.first_name ?? "").slice(0, 40);
    const g = await tg("sendMessage", { chat_id: m.chat.id, text: (who ? who + ", " : "") + NOTE[L], reply_markup: { inline_keyboard: [[{ text: "📱 @" + bot, url: `https://t.me/${bot}?start=anfrage` }]] }, disable_notification: true });
    if (g.ok) { how = "group"; later(sleep(15_000).then(() => tg("deleteMessage", { chat_id: m.chat.id, message_id: g.result?.message_id }))); }
  }
  if (id) await admin.from("group_requests").update({ author_notified: how }).eq("id", id);
  if (!del.ok) console.warn("deleteMessage", del.description);
}

async function handleTake(cq: any) {
  const id = String(cq.data ?? "").slice(6);
  const who = cq.from?.username ? "@" + cq.from.username : [cq.from?.first_name, cq.from?.last_name].filter(Boolean).join(" ");
  if (!/^[0-9a-f-]{36}$/i.test(id)) return tg("answerCallbackQuery", { callback_query_id: cq.id });
  // Teil 135: ältere Aushänge von Aufträgen aus der App führen ebenfalls zum Bot („Взять заказ“)
  const { data: gr } = await admin.from("group_requests").select("source,order_id,taken_at").eq("id", id).maybeSingle();
  if (gr?.source === "app" && !gr.taken_at && gr.order_id) {
    const { data: o } = await admin.from("orders").select("*").eq("id", gr.order_id).maybeSingle();
    const { data: gone } = await admin.from("order_handovers").select("id").eq("order_id", gr.order_id).eq("status", "freigegeben").limit(1);
    const h = hoLive(o) && !gone?.length ? await hoLiveRow(String(gr.order_id)) : null;
    return tg("answerCallbackQuery", h?.status === "offen" ? { callback_query_id: cq.id, url: await hoUrl(h.id) } : { callback_query_id: cq.id, text: TAKE.gone[langOf(cq.from?.language_code)], show_alert: true });
  }
  const { data: upd } = await admin.from("group_requests").update({ taken_by_tg_id: cq.from?.id ?? null, taken_by_name: who.slice(0, 120), taken_at: new Date().toISOString() })
    .eq("id", id).is("taken_at", null).select("*").maybeSingle();
  if (!upd) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: TAKE.gone[langOf(cq.from?.language_code)], show_alert: true });
  await tg("answerCallbackQuery", { callback_query_id: cq.id, text: TAKE.ok[langOf(cq.from?.language_code)], show_alert: true });
  if (cq.message) await tg("editMessageText", { chat_id: cq.message.chat.id, message_id: cq.message.message_id, text: String(cq.message.text ?? "") + `\n\n✅ Übernommen von / Взял: ${who}`, disable_web_page_preview: true });
  const cfg = await groupCfg();
  const src = `Original (Nachrichtengruppe) von ${upd.author_name}${upd.author_username ? " @" + upd.author_username : ""}${upd.author_tg_id ? " (tg://user?id=" + upd.author_tg_id + ")" : ""}:\n${upd.original_text}`;
  const msg = `✋ ${who} übernimmt die Anfrage / берёт заявку${cq.from?.id ? " (tg://user?id=" + cq.from.id + ")" : ""}.\n\n${src}`.slice(0, 4000);
  for (const chat of await adminChats(cfg.defTid)) await tg("sendMessage", { chat_id: chat, text: msg, disable_web_page_preview: true });
}

// Teil 67: Arbeitsvorlage – ohne Telefonnummer und Namen des Kunden, seit Teil 181 nur mit dem Ort:
//   📅 {Datum} {Zeit} — {Art des Termins}, {Stadt}
//   🗣 Язык: {Sprache} ({Format})
//   💶 Оплата: {Satz laut Preisliste}
//   📩 Контакт через меня: @razom_hilfe
const LANG_RU: Record<string, string> = { Ukrainisch: "Украинский", Russisch: "Русский", Englisch: "Английский", Arabisch: "Арабский", "Türkisch": "Турецкий", Polnisch: "Польский", "Rumänisch": "Румынский", Persisch: "Персидский" };
// „arzt“ fehlt absichtlich: Hinweis auf die Gesundheit (Teil 172)
const CAT_RU: Record<string, string> = { behoerde: "Ведомство", schule: "Школа", gericht: "Суд / нотариус", bank: "Банк / страховая" };
function razomGroupText(o: any, contact: string) {
  const bd = (o?.estimate_breakdown && typeof o.estimate_breakdown === "object") ? o.estimate_breakdown : {};
  const addr = String(o?.event_address ?? ""), remote = isRemoteAddr(addr) || /^nach absprache/i.test(addr);
  const where = remote ? "" : hoPlace(o);
  const place = o?.health_consent_at ? "" : CAT_RU[String(o?.category_key ?? "")] || "";   // bd.place nicht: kann Praxis oder Behörde mit Adresse nennen
  const fmt = String(o?.service_type) === "oral_phone" ? "по телефону" : String(o?.service_type) === "oral_video" ? "видео" : (bd.svc === "formular" || bd.svc === "beratung") ? "лично" : "на месте";
  const head = [o?.order_date ? deDay(String(o.order_date)) : "дата уточняется", o?.event_time ? String(o.event_time).slice(0, 5) : ""].filter(Boolean).join(" ");
  const loc = [place, where].filter(Boolean).join(", ");
  const rate = String(bd.rate ?? "").trim().slice(0, 40) || "30€/час";
  return [`📅 ${head}${loc ? " — " + loc : ""}`, `🗣 Язык: ${LANG_RU[String(o?.language ?? "")] ?? String(o?.language ?? "–")} (${fmt})`, `💶 Оплата: ${rate}`, `📩 Контакт через меня: ${contact || "@razom_hilfe"}`].join("\n");
}

// Teil 215: dieselben Zeilen in der Sprache einer einzelnen Person. In Gruppen bleibt die gemeinsame russische Vorlage.
function orderText(L: Lang, o: any, contact: string) {
  if (L === "ru") return razomGroupText(o, contact);
  const bd = o?.estimate_breakdown && typeof o.estimate_breakdown === "object" ? o.estimate_breakdown : {}, addr = String(o?.event_address ?? ""), remote = isRemoteAddr(addr) || /^nach absprache/i.test(addr);
  return personOrder(L, { when: [o?.order_date ? deDay(String(o.order_date)) : "", o?.event_time ? String(o.event_time).slice(0, 5) : ""].filter(Boolean).join(" "), place: o?.health_consent_at ? "" : String(o?.category_key ?? ""),
    city: remote ? "" : hoCity(o), lang: String(o?.language ?? ""), fmt: String(o?.service_type) === "oral_phone" ? "phone" : String(o?.service_type) === "oral_video" ? "video" : bd.svc === "formular" || bd.svc === "beratung" ? "person" : "site", rate: String(bd.rate ?? "").trim().slice(0, 40) || "30€", contact: contact || "@razom_hilfe" });
}

// Auftrag aus der App an die Dolmetscher-Gruppe (Knopf „Передать заказ в группу переводчиков“)
const DE_CAT: Record<string, string> = { arzt: "Arzt / Krankenhaus", behoerde: "Behörde", schule: "Schule / Kita", gericht: "Gericht / Notar", bank: "Bank / Versicherung", sonst: "Sonstiges" };
// Teil 73: Ziel ist die Auftragsgruppe (orders_group_id), sonst wie bisher die Dolmetscher-Gruppe.
//          force = „Erneut in die Gruppe senden“ (nur Admin), auto = automatische Veröffentlichung einer neuen Anfrage.
async function groupForward(uid: string, role: string, orderId: string, opt: { force?: boolean; auto?: boolean } = {}) {
  const cfg = await groupCfg();
  const target = cfg.orders || cfg.tr;
  if (!cfg.market) return { ok: false, description: SOLO_TEXT };
  if (!target) return { ok: false, description: "Keine Telegram-Gruppe für Aufträge eingetragen (Admin → Einstellungen)." };
  const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
  if (!o) return { ok: false, description: "Auftrag nicht gefunden." };
  const allowed = role === "admin" || uid === String(o.preferred_translator_id ?? "") || uid === String(o.translator_id ?? "") || (uid === cfg.defTid && !!cfg.defTid);
  if (!allowed) return { ok: false, description: "Nur Admin oder der zuständige Dolmetscher." };
  if (!hoLive(o)) return { ok: false, description: "Заявка закрыта, отменена или дата уже прошла." };
  if (o.group_forwarded_at && !(opt.force && role === "admin")) return { ok: true, result: { forwarded: false, already: true } };
  if (opt.auto) {   // gegen doppelte Veröffentlichung (App-Aufruf und Cron gleichzeitig)
    const { data: lock } = await admin.from("orders").update({ group_forwarded_at: new Date().toISOString() }).eq("id", orderId).is("group_forwarded_at", null).select("id");
    if (!lock?.length) return { ok: true, result: { forwarded: false, already: true } };
  }
  const undo = async () => { if (opt.auto) await admin.from("orders").update({ group_forwarded_at: null }).eq("id", orderId); };
  // Teil 135: Knopf führt zum Bot (Details → Vertraulichkeit → Kontaktdaten), wie bei „Переслать коллеге“
  const h = await hoLiveRow(orderId);
  if (!h) { await undo(); return { ok: false, description: "Speichern fehlgeschlagen" }; }
  if (h.status !== "offen") { await undo(); return { ok: false, description: `Сначала ответьте ${h.taker_name || "коллеге"}: передать данные или отказать.` }; }
  const a = await tg("sendMessage", { chat_id: target, text: razomGroupText(o, cfg.contact) + "\n" + HO_HIDDEN, reply_markup: { inline_keyboard: [[{ text: "✅ Взять заказ", url: await hoUrl(h.id) }]] }, disable_web_page_preview: true });
  if (!a.ok) { await undo(); return { ok: false, description: a.description ?? "Telegram hat die Nachricht abgelehnt (ist der Bot Mitglied der Gruppe?)." }; }
  await admin.from("order_handovers").update({ group_chat: String(a.result?.chat?.id ?? target), group_msg_id: a.result?.message_id ?? null }).eq("id", h.id);
  await admin.from("orders").update({ group_forwarded_at: new Date().toISOString(), group_post_count: (Number(o.group_post_count) || 0) + 1 }).eq("id", orderId);
  return { ok: true, result: { forwarded: true } };
}
// Teil 73: neue Anfrage automatisch in die Auftragsgruppe (nur wenn orders_group_id eingetragen und Automatik an)
// Teil 138: erste Welle – nur bei eingeschalteten Wellen (razom_wave_targets). Dolmetscher mit hoher Priorität bekommen eine Nachricht,
// die Gruppe folgt nach Ende des Zeitfensters (Nachhol-Lauf alle 10 Min.). Fehlt die Migration oder schlägt etwas fehl: wie bisher sofort in die Gruppe.
async function waveHold(orderId: string): Promise<boolean> {
  const { data: w, error } = await admin.rpc("razom_wave_targets", { p_order: orderId });
  if (error || !w?.active) return false;
  const { data: lock } = await admin.from("orders").update({ wave_sent_at: new Date().toISOString() }).eq("id", orderId).is("wave_sent_at", null).select("id");
  if (!lock?.length) return true;   // Nachrichten sind schon raus
  const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
  const h = o && hoLive(o) ? await hoLiveRow(orderId) : null;
  if (!h || h.status !== "offen") return true;
  const cfg = await groupCfg(), url = await hoUrl(h.id), until = new Date(w.until).toLocaleTimeString("de-DE", { timeZone: "Europe/Berlin", hour: "2-digit", minute: "2-digit" });
  const text = `⚡ Приоритетная заявка: до ${until} её видят только переводчики с высоким приоритетом\n\n${razomGroupText(o, cfg.contact)}\n${HO_HIDDEN}`;
  let sent = 0;
  for (const id of (w.telegram_ids ?? []) as number[]) { const x = await tg("sendMessage", { chat_id: id, text, reply_markup: { inline_keyboard: [[{ text: "✅ Взять заказ", url }]] }, disable_web_page_preview: true }); if (x.ok) sent++; }
  return sent > 0;   // niemand erreichbar: sofort in die Gruppe
}
async function autoGroupPost(orderId: string) {
  const cfg = await groupCfg();
  if (!cfg.market || !cfg.orders || !cfg.auto) return { ok: true, result: { forwarded: false, reason: "off" } };
  // Teil 144: persönliche Anfrage – nur der gewählte Dolmetscher, bis er sie weitergibt
  const { data: d } = await admin.from("orders").select("direct_request").eq("id", orderId).maybeSingle();
  if (d?.direct_request) return { ok: true, result: { forwarded: false, reason: "direct" } };
  if ((await admin.rpc("razom_replace_held", { p_order: orderId })).data === true) return { ok: true, result: { forwarded: false, reason: "held" } };   // Teil 198: Ersatz sucht nur RAZOM
  if (await waveHold(orderId)) return { ok: true, result: { forwarded: false, reason: "wave" } };   // Teil 138
  return groupForward("", "admin", orderId, { auto: true });
}
// Nachhol-Lauf (Cron alle 10 Min.): neue offene Anfragen der letzten 6 Std., die noch nicht veröffentlicht sind
async function autoGroupSweep() {
  const cfg = await groupCfg();
  if (!cfg.market || !cfg.orders || !cfg.auto) return { posted: 0 };
  const since = new Date(Date.now() - 6 * 3600e3).toISOString();
  const { data } = await admin.from("orders").select("*").eq("status", "offen").is("group_forwarded_at", null).gte("created_at", since).order("created_at").limit(20);
  let posted = 0;
  // Teil 98: Razom-Hilfe-Anfragen (kostenlos, Ehrenamt) nicht in die Gruppe der bezahlten Dolmetscher
  for (const r of (data ?? []).filter((x: any) => !x.is_volunteer && !x.web_request && !x.direct_request))   /* Teil 99: Web-Anfragen prüft zuerst der Admin */ { const x: any = await autoGroupPost(String(r.id)); if (x?.result?.forwarded) posted++; }
  return { posted };
}

// Teil 68: Zusammenfassung jeder neuen Anfrage an den Admin (für AppSheet) mit Knopf „In die Dolmetscher-Gruppe“
const SVC_RU: Record<string, string> = { vorort: "Личный перевод", telefon: "Телефонный звонок", termin: "Запись на термин", formular: "Формуляр / письмо", beratung: "Консультация" };
// Teil 178: Der Kunde hat selbst jemanden gewählt – Nachricht an diese Person, nur der Ort (wie in der Gruppe). Gibt den Namen zurück.
async function directNotify(o: any): Promise<string> {
  const tid = String(o.preferred_translator_id ?? "");
  if (!o.direct_request || !tid || String(o.status ?? "") !== "offen") return "";
  const { data: p } = await admin.from("profiles").select("full_name,role,suspended,erased_at").eq("id", tid).maybeSingle();
  if (!p || p.role !== "translator" || p.suspended || p.erased_at) return "";
  const cfg = await groupCfg();
  if (tid !== cfg.defTid) {   // Standard-Konto: der Admin bekommt ohnehin die eigene Nachricht
    const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", tid).maybeSingle();
    if (link?.telegram_id) {
      const app = await appTarget(), url = app.web ? withParam(app.web, "startapp", "meine") : "", L = await userLang(tid);
      await tg("sendMessage", { chat_id: link.telegram_id, text: `${say3(L, DIRECT, "\n")}\n\n${orderText(L ?? "ru", o, cfg.contact)}`,
        ...(url ? { reply_markup: { inline_keyboard: [[{ text: btn3(L, BTN.direct), web_app: { url } }]] } } : {}), disable_web_page_preview: true });
    }
  }
  return String(p.full_name ?? "");
}
async function orderNotify(uid: string, role: string, orderId: string) {
  const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
  if (!o) return { ok: false, description: "Auftrag nicht gefunden." };
  if (role !== "admin" && String(o.client_id ?? "") !== uid) return { ok: false, description: "Keine Berechtigung." };
  if (o.admin_notified_at) return { ok: true, result: { sent: 0 } };
  const { data: lock } = await admin.from("orders").update({ admin_notified_at: new Date().toISOString() }).eq("id", orderId).is("admin_notified_at", null).select("id");
  if (!lock?.length) return { ok: true, result: { sent: 0 } };
  if (String(o.status ?? "") === "offen" && !o.is_volunteer && !o.web_request) later(autoGroupPost(String(o.id)).catch((e) => console.error("autoGroupPost", e)));   // Teil 73
  // Teil 103: nur, was für den Termin nötig ist – ohne Geburtsdatum, Tarif und Endbetrag (steht alles in der App)
  let phone = String(o.contact_phone ?? "");
  if (!phone && o.client_id) {
    const { data: c } = await admin.from("clients").select("phone_norm,phone").eq("profile_id", o.client_id).maybeSingle();
    phone = String(c?.phone_norm || c?.phone || "");
  }
  const picked = await directNotify(o).catch((e) => { console.error("directNotify", e); return ""; });
  const bd = (o.estimate_breakdown && typeof o.estimate_breakdown === "object") ? o.estimate_breakdown : {};
  const text = [
    "🆕 Новая заявка",
    o.web_request ? (phone ? "🌐 С сайта, без регистрации – номер телефона не проверен, ответить можно только звонком/SMS/WhatsApp" : "🌐 С сайта, без регистрации – ответить можно только письмом, адрес не проверен") : "",
    WEB_BUSY_RU[String(o.web_busy ?? "")] ?? "",   // Teil 133
    o.is_volunteer ? "🤝 Razom Hilfe – бесплатно, ищем волонтёра (цену не ставить)" : o.hilfe_converted_at ? "💼 Из Razom Hilfe → платно через RAZOM (волонтёр не нашёлся)" : "",
    `👤 ${String(o.client_name ?? "–")}`,
    phone || !o.client_email ? `📞 ${phone || "–"}` : `✉️ ${String(o.client_email)}`,   // Teil 130: Website-Anfrage mit E-Mail
    viaLine(o),   // Teil 133
    picked ? `⭐ Клиент выбрал переводчика: ${picked}. Заявку видит только он, пока не ответит.` : "",   // Teil 178
    ...hoLines(o, `${String(o.event_address ?? "") || "–"}${bd.place ? " (" + String(bd.place).slice(0, 100) + ")" : ""}`, String(o.description ?? "")),
  ].filter(Boolean).join("\n").slice(0, 3900);
  const app = await appTarget();                                                     // Teil 69: „Открыть в Админке“ (Warteschlange AppSheet)
  const open = app.web ? { text: "🛠 Открыть в Админке", web_app: { url: withParam(app.web, "startapp", "appsheet") } } : app.tme ? { text: "🛠 Открыть в Админке", url: withParam(app.tme, "startapp", "appsheet") } : null;
  if (o.web_request) return await webNotify(o, text, open);   // Teil 133
  const market = await isMarket();
  const kb = { inline_keyboard: [
    ...(o.is_volunteer || !market ? [] : [[{ text: "👥 Переслать коллеге", callback_data: "ho:new:" + o.id }]]),
    ...(market ? [[{ text: "📤 Отправить в группу заказов", callback_data: "gfwd:" + o.id }]] : []), ...(open ? [[open]] : []),
    [{ text: "🚫 Заблокировать", callback_data: "sb:ask:o:" + o.id }]] };   // Teil 111
  let sent = 0;
  for (const chat of await adminChats()) { const x = await tg("sendMessage", { chat_id: chat, text, reply_markup: kb, disable_web_page_preview: true }); if (x.ok) sent++; }
  return { ok: true, result: { sent } };
}
async function handleFwdButton(cq: any) {
  const id = String(cq.data ?? "").slice(5);
  const actor = await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? ""));
  if (!actor) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: "Nur für Administratoren", show_alert: true });
  if (!/^[0-9a-f-]{36}$/i.test(id)) return tg("answerCallbackQuery", { callback_query_id: cq.id });
  const { data: o } = await admin.from("orders").select("group_forwarded_at").eq("id", id).maybeSingle();
  if (o?.group_forwarded_at) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: "Уже отправлено в группу / bereits weitergegeben", show_alert: true });
  const r: any = await groupForward(actor, "admin", id);
  if (!r?.ok) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: String(r?.description ?? "Fehler").slice(0, 190), show_alert: true });
  await tg("answerCallbackQuery", { callback_query_id: cq.id, text: "📤 Отправлено в группу" });
  if (cq.message) await tg("editMessageText", { chat_id: cq.message.chat.id, message_id: cq.message.message_id, text: String(cq.message.text ?? "") + "\n\n📤 Отправлено в группу заказов", disable_web_page_preview: true,
    reply_markup: { inline_keyboard: (cq.message.reply_markup?.inline_keyboard ?? []).filter((row: any[]) => !row.some((b) => String(b?.callback_data ?? "").startsWith("gfwd:"))) } });
}

// ---------- Teil 103: Anfrage an eine Kollegin / einen Kollegen weitergeben ----------
//   1) Admin: „👥 Переслать коллеге“ → Nachricht mit dem Ort (Teil 172, 181), OHNE Straße, Beschreibung, Name, Telefon und Betrag, zum Weiterleiten in Telegram.
//   2) Kollege (auch ohne Konto bei RAZOM): Link t.me/<bot>?start=job_<id> → Details, Vertraulichkeit bestätigen („Беру заказ“).
//   3) Der Erste erhält sofort Name und Telefon, der Admin eine Meldung, wer übernommen hat. Ab HO_DAILY Aufträgen in 24 Std. je Person
//      gibt der Admin frei („✅ Передать данные“) – Schutz davor, dass jemand über gesammelte Links Kundendaten abgreift.
//   Nachweis (wer, wann bestätigt, wann freigegeben): public.order_handovers, 180 Tage.
const HO: Record<Lang, Record<string, string>> = {
  ru: { terms: "🔒 Условия передачи данных\nДанные клиента вы получаете только для этого термина:\n• никому их не передавать и хранить в тайне всё, что услышите;\n• не использовать для других целей;\n• удалить после выполнения заказа.\nRAZOM сохранит ваше имя в Telegram и время согласия на 180 дней (подтверждение передачи данных по DSGVO).",
    take: "✅ Согласен(на), беру заказ", wait: "✅ Спасибо! RAZOM подтвердит заказ и пришлёт сюда имя и телефон клиента.", gone: "Этот заказ уже занят или больше не актуален.", no: "По этому заказу выбран другой переводчик. Спасибо за готовность помочь!",
    head: "✅ Заказ ваш. Данные клиента:", foot: "🔒 Только для этого термина. После выполнения удалите это сообщение." },
  uk: { terms: "🔒 Умови передачі даних\nДані клієнта ви отримуєте лише для цього терміну:\n• нікому їх не передавати й зберігати в таємниці все, що почуєте;\n• не використовувати для інших цілей;\n• видалити після виконання замовлення.\nRAZOM збереже ваше ім’я в Telegram і час згоди на 180 днів (підтвердження передачі даних за DSGVO).",
    take: "✅ Погоджуюся, беру замовлення", wait: "✅ Дякуємо! RAZOM підтвердить замовлення й надішле сюди ім’я і телефон клієнта.", gone: "Це замовлення вже зайняте або більше не актуальне.", no: "Для цього замовлення обрано іншого перекладача. Дякуємо за готовність допомогти!",
    head: "✅ Замовлення ваше. Дані клієнта:", foot: "🔒 Лише для цього терміну. Після виконання видаліть це повідомлення." },
  de: { terms: "🔒 Bedingungen der Datenweitergabe\nSie erhalten die Kundendaten nur für diesen Termin:\n• nicht weitergeben und über alles Gehörte Stillschweigen bewahren;\n• nicht für andere Zwecke nutzen;\n• nach dem Auftrag löschen.\nRAZOM speichert Ihren Telegram-Namen und den Zeitpunkt der Zustimmung 180 Tage (Nachweis der Weitergabe nach DSGVO).",
    take: "✅ Einverstanden, ich übernehme", wait: "✅ Danke! RAZOM bestätigt den Auftrag und schickt Name und Telefon hierher.", gone: "Dieser Auftrag ist schon vergeben oder nicht mehr aktuell.", no: "Für diesen Auftrag wurde jemand anderes ausgewählt. Danke für Ihre Bereitschaft!",
    head: "✅ Der Auftrag gehört Ihnen. Kundendaten:", foot: "🔒 Nur für diesen Termin. Bitte danach diese Nachricht löschen." },
};
const HO_RE = /^job_([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i;
// gemeinsame Zeilen (Admin-Meldung und Weitergabe): Ort, Zeit, Sprache, Leistung, Kommentar
function hoLines(o: any, place: string, comment: string): string[] {
  const bd = (o?.estimate_breakdown && typeof o.estimate_breakdown === "object") ? o.estimate_breakdown : {};
  const items = Array.isArray(bd.items) ? bd.items : [];
  const svc = !bd.pending && bd.src === "l67" ? [SVC_RU[String(bd.svc)] ?? "", String(items[0]?.name ?? "")].filter(Boolean).join(" – ") : o.web_request && bd.kind === "unklar" ? "" : KIND_RU[String(bd.kind ?? "")] ?? "";
  return [
    `📍 ${place}`,
    `📅 ${o.order_date ? deDay(String(o.order_date)) : bd.no_termin ? "записи ещё нет" : "–"}${o.event_time ? " " + String(o.event_time).slice(0, 5) : ""}`,
    `🗣 ${LANG_RU[String(o.language ?? "")] ?? String(o.language ?? "–")}`,
    svc ? `🧾 ${svc}` : "",
    comment.trim() ? `📝 ${comment.trim().slice(0, 600)}` : "",
  ];
}
// Teil 172: Straße, Name der Einrichtung und Beschreibung (oft Angaben zur Gesundheit, Art. 9 DSGVO) sieht nur, wer den Termin übernommen hat.
// Gilt für alle Aufträge und alle Wege (Gruppe, Link job_…, Weiterleiten, erste Welle) – unabhängig vom Schalter „Adresse vor der Übernahme“.
const HO_HIDDEN = "🔒 Полный адрес, имя, телефон и подробности – после «Взять заказ»";
function hoCity(o: any): string {   // nur der Ort, ohne PLZ und Straße
  const addr = String(o.event_address ?? "").trim(), m = /(?:^|[\s,])\d{5}\s+([^,\d]+)(?:,|$)/.exec(addr);
  return m ? m[1].trim() : String(o.estimate_breakdown?.city ?? "").trim().replace(/^\d{5}\s*/, "");
}
function hoPlace(o: any): string {   // Teil 181: nur der Ort, ohne PLZ
  const addr = String(o.event_address ?? "").trim();
  if (isRemoteAddr(addr)) return /telefon oder video/i.test(addr) ? "Телефон или видео" : /video/i.test(addr) ? "Видео" : "По телефону";
  const place = hoCity(o);
  if (!addr || /^nach absprache/i.test(addr)) return [place, "адрес уточняется"].filter(Boolean).join(", ");
  return place || "адрес после «Взять заказ»";
}
// ohne Beschreibung und ohne die einzelne Position der Preisliste
const hoPublic = (o: any) => hoLines({ ...o, estimate_breakdown: { ...(o.estimate_breakdown ?? {}), items: [] } }, hoPlace(o), "").filter(Boolean).join("\n");
// offene Weitergabe des Auftrags holen oder anlegen (gleichzeitiger Klick: eindeutiger Index)
async function hoLiveRow(orderId: string): Promise<any> {
  const live = async () => (await admin.from("order_handovers").select("*").eq("order_id", orderId).neq("status", "freigegeben").maybeSingle()).data;
  const h = await live(); if (h) return h;
  await admin.from("order_handovers").insert({ order_id: orderId });
  return await live();
}
const hoUrl = async (id: string) => `https://t.me/${(await groupCfg()).bot || "RazomApp"}?start=job_${id}`;
const HO_DAILY = 5;
async function hoTooMany(tgId: number): Promise<boolean> {
  const { data, error } = await admin.from("order_handovers").select("id").eq("taker_tg_id", tgId).eq("status", "freigegeben").gte("terms_at", new Date(Date.now() - 24 * 3600e3).toISOString()).limit(HO_DAILY);
  return !!error || (data?.length ?? 0) >= HO_DAILY;
}
// Teil 136: gesperrte Konten nie sofort; ohne geprüftes Konto nur, solange der Admin das erlaubt
async function hoMayTake(tgId: number): Promise<boolean> {
  const free = (await groupCfg()).freeTake;
  const { data: l } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tgId).maybeSingle();
  if (!l?.user_id) return free;
  const { data: p } = await admin.from("profiles").select("role,is_verified,suspended").eq("id", l.user_id).maybeSingle();
  return !p?.suspended && (free || p?.role === "admin" || (p?.role === "translator" && p.is_verified === true));
}
const hoLive = (o: any) => !!o && ["offen", "angenommen"].includes(String(o.status ?? "")) && !o.is_volunteer
  && (!o.order_date || String(o.order_date).slice(0, 10) >= new Date().toLocaleDateString("en-CA", { timeZone: "Europe/Berlin" }));
async function hoLoad(id: string): Promise<{ h: any; o: any }> {
  const { data: h } = await admin.from("order_handovers").select("*").eq("id", id).maybeSingle();
  const { data: o } = h ? await admin.from("orders").select("*").eq("id", h.order_id).maybeSingle() : { data: null };
  return { h, o };
}
// Schritt 1: Nachricht zum Weiterleiten in den Chat des Admins (chats leer = alle Admin-Chats)
async function hoCreate(orderId: string, chats: number[]) {
  if (!(await isMarket())) return { ok: false, description: SOLO_TEXT };
  const { data: o } = UUID36.test(orderId) ? await admin.from("orders").select("*").eq("id", orderId).maybeSingle() : { data: null };
  if (!hoLive(o)) return { ok: false, description: "Заявка закрыта, отменена или дата уже прошла." };
  const h = await hoLiveRow(orderId);
  if (!h) return { ok: false, description: "Не удалось создать ссылку, попробуйте ещё раз." };
  if (h.status === "angefragt") return { ok: false, description: `Сначала ответьте ${h.taker_name || "коллеге"}: передать данные или отказать.` };
  const url = await hoUrl(h.id);
  const text = `📋 Заказ для переводчика · RAZOM\n${hoPublic(o)}\n\n👉 Взять заказ: ${url}\n${HO_HIDDEN}`;
  let sent = 0, why = "";
  for (const chat of chats.length ? chats : await adminChats()) {
    const x = await tg("sendMessage", { chat_id: chat, text, disable_web_page_preview: true, reply_markup: { inline_keyboard: [[{ text: "✅ Взять заказ", url }]] } });
    if (x.ok) sent++; else why = x.description ?? "";
  }
  return sent ? { ok: true, result: { sent } } : { ok: false, description: why || "Telegram не принял сообщение." };
}
// Schritt 2: Kollege öffnet den Link
async function hoStart(m: any, id: string) {
  const T = HO[langOf(m.from?.language_code)], { h, o } = await hoLoad(id);
  if (!h || h.status !== "offen" || !hoLive(o) || (h.declined_ids ?? []).map(Number).includes(Number(m.from.id))) { await tg("sendMessage", { chat_id: m.chat.id, text: T.gone }); return; }
  await tg("sendMessage", { chat_id: m.chat.id, text: `📋 RAZOM\n${hoPublic(o)}\n${HO_HIDDEN}\n\n${T.terms}`, reply_markup: { inline_keyboard: [[{ text: T.take, callback_data: "ho:take:" + id }]] } });
}
// Kontaktdaten an die Person senden, die den Termin übernimmt; ohne Zustellung gilt nichts als freigegeben
async function hoRelease(id: string, o: any, to: number, actor: string | null): Promise<{ ok: boolean; gone?: boolean; description?: string }> {
  const { data: upd } = await admin.from("order_handovers").update({ status: "freigegeben", decided_at: new Date().toISOString(), decided_by: actor }).eq("id", id).eq("status", "angefragt").select("id");
  if (!upd?.length) return { ok: false, gone: true };
  let phone = String(o.contact_phone ?? "");
  if (!phone && o.client_id) { const { data: c } = await admin.from("clients").select("phone_norm,phone").eq("profile_id", o.client_id).maybeSingle(); phone = String(c?.phone_norm || c?.phone || ""); }
  const full = [HO.ru.head, `👤 ${o.client_name ?? "–"}`, phone || !o.client_email ? `📞 ${phone || "–"}` : `✉️ ${o.client_email}`, viaLine(o), ...hoLines(o, String(o.event_address ?? "") || "–", String(o.description ?? "")), "\n" + HO.ru.foot, HO.de.foot].filter(Boolean).join("\n");
  const kb = viaKb(o);
  const x = await tg("sendMessage", { chat_id: to, text: full.slice(0, 3900), disable_web_page_preview: true, ...(kb.length ? { reply_markup: { inline_keyboard: [kb] } } : {}) });
  if (x.ok) return { ok: true };
  await admin.from("order_handovers").update({ status: "angefragt", decided_at: null, decided_by: null }).eq("id", id);
  return { ok: false, description: x.description };
}

// ---------- Teil 133: Anfrage ohne Registrierung – frei: Inhaber entscheidet, belegt: Aushang in der Dolmetscher-Gruppe ----------
const WEB_HANDOVER_CONSENT = "2026-12-27";   // ab dieser Fassung der Einwilligung (L99_CONSENT_VERSION) ist die Weitergabe an Kollegen genannt
const WEB_BUSY_RU: Record<string, string> = {
  frei: "🟢 По таблице вы свободны", belegt: "🔴 По таблице вы заняты на это время", unklar: "⚠️ Таблица не ответила – проверьте занятость сами",
};
const VIA_RU: Record<string, string> = { whatsapp: "WhatsApp", telegram: "Telegram", anruf: "звонок" };
const viaTg = (o: any) => /^[A-Za-z0-9_]{5,32}$/.test(String(o?.contact_telegram ?? "")) ? String(o.contact_telegram) : "";
function viaLine(o: any) { const v = VIA_RU[String(o?.contact_via ?? "")]; return v ? `💬 Удобно: ${v}${viaTg(o) ? " @" + viaTg(o) : ""}` : ""; }
function viaKb(o: any): { text: string; url: string }[] {   // Link zum gewünschten Rückweg
  const ph = String(o?.contact_phone ?? "").replace(/\D/g, "");
  if (o?.contact_via === "whatsapp" && ph) return [{ text: "💬 WhatsApp", url: "https://wa.me/" + ph }];
  if (o?.contact_via === "telegram" && (viaTg(o) || ph)) return [{ text: "💬 Telegram", url: "https://t.me/" + (viaTg(o) || "+" + ph) }];
  return [];
}
const chatIdOf = (v: unknown) => { const s = String(v ?? "").trim(); return /^(-?\d{4,20}|@\w{5,64})$/.test(s) ? s : ""; };
async function webAdminChats(): Promise<(number | string)[]> { const c = chatIdOf(Deno.env.get("ADMIN_CHAT_ID")); return c ? [c] : await adminChats(); }
const webCanHandOver = (o: any) => { const v = String(o?.web_consent_version ?? ""); return /^\d{4}-\d{2}-\d{2}$/.test(v) && v >= WEB_HANDOVER_CONSENT; };

// Anonymer Aushang in der Dolmetscher-Gruppe; mehrfach aufrufbar (eine Anfrage = ein Aushang)
async function hoGroupPost(orderId: string): Promise<{ ok: boolean; already?: boolean; description?: string }> {
  const cfg = await groupCfg(), target = chatIdOf(Deno.env.get("TRANSLATORS_CHAT_ID")) || cfg.tr || cfg.orders;
  if (!cfg.market) return { ok: false, description: SOLO_TEXT };
  if (!target) return { ok: false, description: "группа переводчиков не настроена" };
  const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
  if (!hoLive(o)) return { ok: false, description: "заявка закрыта, отменена или дата уже прошла" };
  const h = await hoLiveRow(orderId);
  if (!h) return { ok: false, description: "не удалось сохранить" };
  if (h.group_msg_id) return { ok: true, already: true };
  if (h.status !== "offen") return { ok: false, description: `сначала ответьте ${h.taker_name || "коллеге"}` };
  const url = await hoUrl(h.id);
  const x = await tg("sendMessage", { chat_id: target, text: `🆕 Заказ для переводчика · RAZOM\n${hoPublic(o)}\n\n${HO_HIDDEN}`, disable_web_page_preview: true, reply_markup: { inline_keyboard: [[{ text: "✅ Взять заказ", url }]] } });
  if (!x.ok) return { ok: false, description: x.description ?? "Telegram не принял сообщение" };
  await admin.from("order_handovers").update({ group_chat: String(x.result?.chat?.id ?? target), group_msg_id: x.result?.message_id ?? null }).eq("id", h.id);
  await admin.from("orders").update({ group_forwarded_at: new Date().toISOString() }).eq("id", orderId);
  return { ok: true };
}
async function hoGroupClose(h: any, o: any, mark: string) {
  if (h?.group_chat && h.group_msg_id) await tg("editMessageText", { chat_id: h.group_chat, message_id: h.group_msg_id, text: `📋 RAZOM\n${hoPublic(o)}\n\n${mark}` });
}
// Meldung an den Inhaber; bei „belegt“ geht zuerst der Aushang in die Gruppe
async function webNotify(o: any, text: string, open: any) {
  const id = String(o.id), row = (t: string, d: string) => [{ text: t, callback_data: d + id }];
  const market = await isMarket();
  let head: any[][] = [row("✅ Принять", "wr:ok:"), ...(market ? [row("👥 Передать коллегам", "wr:team:")] : [])], note = "";
  if (market && o.web_busy === "belegt" && webCanHandOver(o)) {
    const p = await hoGroupPost(id);
    note = p.ok ? "\n\n📤 Клиенту сказано, что вы заняты. Заявка отправлена в группу переводчиков." : `\n\n❗ Клиенту сказано, что вы заняты, но в группу заявка не попала: ${p.description}. Перешлите её коллеге сами.`;
    head = p.ok ? [row("✅ Всё-таки беру сам", "wr:ok:")] : [row("👥 Переслать коллеге", "ho:new:"), row("✅ Всё-таки беру сам", "wr:ok:")];
  }
  const kb = viaKb(o), rows = [...head, ...(kb.length ? [kb] : []), ...(open ? [[open]] : []), row("🚫 Заблокировать", "sb:ask:o:")];
  let sent = 0;
  for (const chat of await webAdminChats()) { const x = await tg("sendMessage", { chat_id: chat, text: text.slice(0, 3600) + note, reply_markup: { inline_keyboard: rows }, disable_web_page_preview: true }); if (x.ok) sent++; }
  return { ok: true, result: { sent } };
}
async function handleWebButton(cq: any) {
  const [, act, id] = String(cq.data ?? "").split(":"), msg = cq.message;
  const done = (text = "", show_alert = false) => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text: text.slice(0, 190), show_alert } : {}) });
  if (!UUID36.test(id ?? "") || !msg?.chat?.id) return done();
  const actor = await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? ""));
  if (!actor) return done("Только для администратора", true);
  const rows = (msg.reply_markup?.inline_keyboard ?? []) as any[][];
  const mark = (line: string, drop: RegExp) => tg("editMessageText", { chat_id: msg.chat.id, message_id: msg.message_id, text: String(msg.text ?? "") + "\n\n" + line, disable_web_page_preview: true,
    reply_markup: { inline_keyboard: rows.filter((r) => !r.some((b) => drop.test(String(b?.callback_data ?? "")))) } });
  if (act === "ok") {
    const { data: r, error } = await admin.rpc("razom_web_take", { p_order: id, p_actor: actor });
    if (error) { console.error("razom_web_take", error.message); return done("Не удалось сохранить, попробуйте ещё раз.", true); }
    if (!r?.ok) return done(r?.reason === "freigegeben" ? `Заказ уже взял(а) ${r.name || "коллега"}.` : r?.reason === "angefragt" ? `Сначала ответьте ${r.name || "коллеге"}: передать данные или отказать.` : "Заявка уже принята или закрыта.", true);
    if (r.group?.msg) { const { data: o } = await admin.from("orders").select("*").eq("id", id).maybeSingle(); if (o) await hoGroupClose({ group_chat: r.group.chat, group_msg_id: r.group.msg }, o, "☑️ Заказ больше не актуален"); }
    await done("✅ Принято");
    return mark("✅ Вы приняли заявку. Свяжитесь с клиентом: сам он этого не увидит.", /^(wr|ho):/);
  }
  if (!(await isMarket())) return done(SOLO_TEXT, true);
  const p = await hoGroupPost(id);
  if (p.ok) { await done(p.already ? "Уже отправлено в группу" : "📤 Отправлено в группу"); return p.already ? undefined : mark("📤 Отправлено в группу переводчиков", /^wr:team:/); }
  const r: any = await hoCreate(id, [msg.chat.id]);   // ohne Gruppe: Nachricht zum Weiterleiten
  return r.ok ? done(`В группу не отправлено: ${p.description}. 👇 Перешлите новое сообщение коллеге.`, true) : done(String(r.description), true);
}

async function handleHoButton(cq: any) {
  const [, act, id] = String(cq.data ?? "").split(":"), L = langOf(cq.from?.language_code), chat = cq.message?.chat?.id;
  const done = (text = "", show_alert = false) => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text: text.slice(0, 190), show_alert } : {}) });
  if (!UUID36.test(id ?? "") || !chat) return done();
  if (act === "take") {
    const { h, o } = await hoLoad(id);
    if (!h || !hoLive(o) || (h.declined_ids ?? []).map(Number).includes(Number(cq.from.id))) return done(HO[L].gone, true);
    const name = [[cq.from.first_name, cq.from.last_name].filter(Boolean).join(" "), cq.from.username ? "@" + cq.from.username : ""].filter(Boolean).join(" · ").slice(0, 160);
    const { data: upd } = await admin.from("order_handovers").update({ status: "angefragt", taker_tg_id: cq.from.id, taker_name: name, terms_at: new Date().toISOString() }).eq("id", id).eq("status", "offen").select("id");
    if (!upd?.length) return done(HO[L].gone, true);
    // Teil 135: Daten sofort, auch ohne Konto. Der Admin entscheidet nur bei auffällig vielen Aufträgen und bei alten Web-Anfragen ohne Einwilligung in die Weitergabe.
    const many = await hoTooMany(Number(cq.from.id)), may = await hoMayTake(Number(cq.from.id));
    if (!many && may && (!o.web_request || webCanHandOver(o))) {
      const x = await hoRelease(h.id, o, Number(cq.from.id), null);
      if (!x.ok) { await admin.from("order_handovers").update({ status: "offen", taker_tg_id: null, taker_name: "", terms_at: null }).eq("id", id).eq("status", "angefragt"); return done("Telegram: " + (x.description ?? ""), true); }
      await done();
      await tg("editMessageReplyMarkup", { chat_id: chat, message_id: cq.message.message_id, reply_markup: { inline_keyboard: [] } });
      await hoGroupClose(h, o, "✅ Заказ уже взят");
      for (const c of await webAdminChats()) await tg("sendMessage", { chat_id: c, text: `✅ ${name} взял(а) заказ (tg://user?id=${cq.from.id})\n👤 ${o.client_name ?? "–"}\n📅 ${o.order_date ? deDay(String(o.order_date)) : "–"}${o.event_time ? " " + String(o.event_time).slice(0, 5) : ""}\n📍 ${o.event_address ?? "–"}\n\nУсловия конфиденциальности подтверждены, имя и телефон клиента переданы. Не знаете этого человека? Свяжитесь с клиентом и передайте заказ другому.`,
        reply_markup: { inline_keyboard: [[{ text: "👥 Передать другому", callback_data: "ho:new:" + o.id }]] } });
      return;
    }
    await done();
    await tg("editMessageText", { chat_id: chat, message_id: cq.message.message_id, text: `📋 RAZOM\n${hoPublic(o)}\n\n${HO[L].wait}` });
    const text = `✋ ${name} хочет взять заказ. ${many ? `За сутки это уже больше ${HO_DAILY} заказов` : !may ? "Этот человек не проверен в RAZOM или заблокирован" : "Клиент не давал согласия на передачу коллегам"}, поэтому решаете вы.\n👤 ${o.client_name ?? "–"}\n📅 ${o.order_date ? deDay(String(o.order_date)) : "–"}${o.event_time ? " " + String(o.event_time).slice(0, 5) : ""}\n📍 ${o.event_address ?? "–"}\n\nУсловия конфиденциальности подтверждены. Передать имя, телефон и адрес клиента?`;
    for (const c of await adminChats()) await tg("sendMessage", { chat_id: c, text, reply_markup: { inline_keyboard: [[{ text: "✅ Передать данные", callback_data: "ho:ok:" + id }, { text: "❌ Отказать", callback_data: "ho:no:" + id }]] } });
    return;
  }
  // ab hier nur Admin
  const actor = await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? ""));
  if (!actor) return done("Только для администратора", true);
  if (act === "new") { const r: any = await hoCreate(id, [chat]); return r.ok ? done("👇 Перешлите новое сообщение коллеге") : done(String(r.description), true); }
  const { h, o } = await hoLoad(id);
  if (!h || h.status !== "angefragt") return done("Уже обработано", true);
  const edit = (mark: string) => tg("editMessageText", { chat_id: chat, message_id: cq.message.message_id, text: String(cq.message.text ?? "") + "\n\n" + mark });
  const now = new Date().toISOString();
  if (act === "no") {   // Link bleibt für andere gültig
    const { data: upd } = await admin.from("order_handovers").update({ status: "offen", declined_ids: [...(h.declined_ids ?? []), h.taker_tg_id], taker_tg_id: null, taker_name: "", terms_at: null }).eq("id", id).eq("status", "angefragt").select("id");
    if (!upd?.length) return done("Уже обработано", true);
    await done(); await tg("sendMessage", { chat_id: h.taker_tg_id, text: HO.ru.no + "\n\n" + HO.de.no });
    return edit("❌ Отказано. Ссылка снова свободна для других.");
  }
  if (act !== "ok") return done();
  if (!hoLive(o)) return done("Заявка закрыта, отменена или дата уже прошла.", true);
  const x = await hoRelease(id, o, Number(h.taker_tg_id), actor);
  if (!x.ok) return done(x.gone ? "Уже обработано" : "Telegram не доставил сообщение коллеге: " + (x.description ?? ""), true);
  await hoGroupClose(h, o, "✅ Заказ уже взят");   // Teil 133
  await done("✅ Данные переданы");
  return edit(`✅ Данные переданы ${deDay(now)}, ${berlinTime(now)}`);
}

// ---------- Teil 93: Kunde erfährt per Telegram, was mit seiner Anfrage passiert (nur auf Knopfdruck des Admins) ----------
//   event "price"     – Leistung und Endbetrag festgelegt
//   event "confirmed" – Termin bestätigt (Dolmetscher steht fest; Name des Dolmetschers wird NICHT genannt)
//   event "cancelled" – Anfrage abgesagt (mit Grund)
//   event "passed"    – Teil 144: persönliche Anfrage an die Auftragsbörse weitergegeben (note = Nachricht des Dolmetschers)
const KIND_RU: Record<string, string> = { beratung: "💬 Консультация", termin: "📅 Термин с переводчиком", anfrage: "📝 Письмо / формуляр / перевод", unklar: "❓ Клиент не знает, какая услуга – подобрать" };
async function orderClientNotify(orderId: string, event: string, note: string) {
  if (!["price", "confirmed", "cancelled", "passed"].includes(event)) return { ok: false, description: "Ungültiges Ereignis." };
  const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
  if (!o) return { ok: false, description: "Auftrag nicht gefunden." };
  if (!o.client_id) return { ok: true, result: { sent: false, reason: "no_client" } };
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", o.client_id).maybeSingle();
  if (!link?.telegram_id) return { ok: true, result: { sent: false, reason: "no_telegram" } };
  const bd = (o.estimate_breakdown && typeof o.estimate_breakdown === "object") ? o.estimate_breakdown : {};
  const when = [o.order_date ? deDay(String(o.order_date)) : "", o.event_time ? String(o.event_time).slice(0, 5) : ""].filter(Boolean).join(" ");
  const where = String(o.event_address ?? "").slice(0, 160);
  const items = Array.isArray(bd.items) ? bd.items : [];
  const svc = String(items[0]?.name ?? "").slice(0, 120);
  const total = Number(bd.total) > 0 ? eur(bd.total) : Number(o.estimate_min) > 0 ? eur(o.estimate_min) : "";
  let needAddr = "";
  if (event === "price") {
    // Teil 156: die Frage „Passt dieser Preis?“ kommt über order_notices (price_ask); hier nur der Endbetrag nach dem Termin
    // Teil 119: ab 250 € ist die Anschrift Pflicht (§ 14 UStG, § 33 UStDV)
    const { data: c } = await admin.from("clients").select("id").eq("profile_id", o.client_id).maybeSingle();
    if (c && (await admin.rpc("razom_doc_addr_missing", { p_client: c.id, p_order: orderId })).data === true) needAddr = String(c.id);
  }
  const L = await userLang(o.client_id), d = { event, kind: String(bd.kind ?? ""), when, where, svc, total, needAddr: !!needAddr, reason: String(o.cancel_reason ?? ""), reasonNote: String(o.cancel_note ?? "").slice(0, 200), note: String(note || "").slice(0, event === "passed" ? 500 : 300) };
  const text = say3(L, { de: stateText("de", d), uk: stateText("uk", d), ru: stateText("ru", d) }, "\n\n———\n");
  const kb = needAddr ? await appKb(btn3(L, BTN.address), "adresse") : await appKb(btn3(L, BTN.order), "anfragen");
  const x = await tg("sendMessage", { chat_id: link.telegram_id, text: text.slice(0, 3900), disable_web_page_preview: true, ...(kb ? { reply_markup: kb } : {}) });
  if (needAddr && x.ok) await admin.rpc("razom_addr_mark", { p_client: needAddr, p_order: orderId, p_auto: true });
  return { ok: true, result: { sent: !!x.ok } };
}

// ---------- Teil 149: Anzahlung und Rückgabe an die Börse ----------
// Die Datenbank legt Nachrichten in order_notices ab, hier werden sie zugestellt: Telegram, sonst E-Mail. Sprache = Sprache des Termins
// (Ukrainisch, Russisch), dahinter immer Deutsch. Nie behaupten, ein neuer Dolmetscher sei schon gefunden.
type PpD = { amount: string; total: string; until: string; refund: boolean; late: boolean; options: boolean };
const PP: Record<Lang, { pay: string; no: string; sure: string; yes: string; keep: string; gone: string; done: string; open: string; T: Record<string, (d: PpD) => string> }> = {
  ru: { pay: "💳 Согласен – оплатить предоплату", no: "Отказаться", sure: "Отказаться от этого переводчика? Заявка останется, мы поищем другого.", yes: "Да, отказаться", keep: "← Назад", gone: "Предложение уже неактуально.", done: "Вы отказались от предоплаты. Заявка остаётся в силе, ищем другого переводчика.", open: "📱 Открыть заявку", T: {
    prepay_ask: (d) => `✅ Переводчик готов взять ваш термин. Он работает по предоплате.\n\n💶 Общая цена: ${d.total}\n💳 Предоплата: ${d.amount} (входит в общую цену)\n⏳ Ответьте, пожалуйста, до ${d.until}\n\nЕсли переводчик не сможет прийти, предоплата вернётся полностью.`,
    prepay_ok: (d) => (d.amount ? `✅ Предоплата ${d.amount} получена, термин подтверждён.` : "✅ Термин подтверждён, предоплата не нужна.") + " Мы напомним о нём заранее.",
    prepay_late: () => "⏳ Время для предоплаты истекло. Заявка остаётся в силе, ищем другого переводчика. Ничего делать не нужно.",
    prepay_refund: (d) => `💶 Предоплата ${d.amount} возвращена тем же способом, которым вы платили. Деньги обычно приходят за 5–10 дней.`,
    returned: (d) => d.options ? "🔄 Переводчик, к сожалению, не сможет провести ваш термин. Заявка остаётся в силе, мы ищем замену.\n\nВ приложении можно выбрать:\n• подождать нового переводчика\n• перейти на звонок по телефону\n• перенести время\n• отменить бесплатно\n\nСообщим, как только новый переводчик подтвердит термин." + (d.refund ? " Оплату возвращаем полностью." : "") : "🔄 Мы передаём ваш термин другому переводчику. Заявка остаётся в силе, ничего делать не нужно. Сообщим, как только новый переводчик подтвердит термин." + (d.refund ? " Предоплату возвращаем полностью." : ""),
    rescue_ask: () => "⏳ Выбранный переводчик пока не взял вашу заявку. Откройте приложение и выберите: спросить всех подходящих переводчиков, сменить время или попросить RAZOM подобрать. Заявка остаётся в силе.",   // Teil 184
    replaced: () => "✅ Новый переводчик подтвердил ваш термин. Ничего делать не нужно.",   // Teil 198
    prepay_paid: (d) => `💳 Клиент внёс предоплату ${d.amount}. Заказ ваш, контакты – в «Моих заказах».`,
    prepay_no: (d) => d.late ? "⏳ Клиент не внёс предоплату вовремя. Заказ снова на Бирже." : "ℹ️ Клиент отказался от предоплаты. Заказ снова на Бирже." } },
  uk: { pay: "💳 Згоден – сплатити передоплату", no: "Відмовитися", sure: "Відмовитися від цього перекладача? Заявка залишиться, ми пошукаємо іншого.", yes: "Так, відмовитися", keep: "← Назад", gone: "Пропозиція вже неактуальна.", done: "Ви відмовилися від передоплати. Заявка лишається чинною, шукаємо іншого перекладача.", open: "📱 Відкрити заявку", T: {
    prepay_ask: (d) => `✅ Перекладач готовий узяти ваш термін. Він працює за передоплатою.\n\n💶 Загальна ціна: ${d.total}\n💳 Передоплата: ${d.amount} (входить у загальну ціну)\n⏳ Дайте, будь ласка, відповідь до ${d.until}\n\nЯкщо перекладач не зможе прийти, передоплата повернеться повністю.`,
    prepay_ok: (d) => (d.amount ? `✅ Передоплату ${d.amount} отримано, термін підтверджено.` : "✅ Термін підтверджено, передоплата не потрібна.") + " Ми нагадаємо про нього заздалегідь.",
    prepay_late: () => "⏳ Час для передоплати минув. Заявка лишається чинною, шукаємо іншого перекладача. Нічого робити не потрібно.",
    prepay_refund: (d) => `💶 Передоплату ${d.amount} повернуто тим самим способом, яким ви платили. Гроші зазвичай надходять за 5–10 днів.`,
    returned: (d) => d.options ? "🔄 Перекладач, на жаль, не зможе провести ваш термін. Заявка лишається чинною, ми шукаємо заміну.\n\nУ застосунку можна вибрати:\n• зачекати на нового перекладача\n• перейти на дзвінок телефоном\n• перенести час\n• скасувати безкоштовно\n\nПовідомимо, щойно новий перекладач підтвердить термін." + (d.refund ? " Оплату повертаємо повністю." : "") : "🔄 Ми передаємо ваш термін іншому перекладачеві. Заявка лишається чинною, нічого робити не потрібно. Повідомимо, щойно новий перекладач підтвердить термін." + (d.refund ? " Передоплату повертаємо повністю." : ""),
    rescue_ask: () => "⏳ Обраний перекладач поки не взяв вашу заявку. Відкрийте застосунок і виберіть: запитати всіх відповідних перекладачів, змінити час або попросити RAZOM підібрати. Заявка залишається чинною.",   // Teil 184
    replaced: () => "✅ Новий перекладач підтвердив ваш термін. Нічого робити не потрібно.",   // Teil 198
    prepay_paid: (d) => `💳 Клієнт вніс передоплату ${d.amount}. Замовлення ваше, контакти – у «Моїх замовленнях».`,
    prepay_no: (d) => d.late ? "⏳ Клієнт не вніс передоплату вчасно. Замовлення знову на Біржі." : "ℹ️ Клієнт відмовився від передоплати. Замовлення знову на Біржі." } },
  de: { pay: "💳 Einverstanden – Anzahlung zahlen", no: "Ablehnen", sure: "Diesen Dolmetscher ablehnen? Ihre Anfrage bleibt bestehen, wir suchen weiter.", yes: "Ja, ablehnen", keep: "← Zurück", gone: "Das Angebot ist nicht mehr aktuell.", done: "Sie haben die Anzahlung abgelehnt. Ihre Anfrage bleibt bestehen, wir suchen einen anderen Dolmetscher.", open: "📱 Anfrage öffnen", T: {
    prepay_ask: (d) => `✅ Ein Dolmetscher kann Ihren Termin übernehmen. Er arbeitet mit Anzahlung.\n\n💶 Gesamtpreis: ${d.total}\n💳 Anzahlung: ${d.amount} (im Gesamtpreis enthalten)\n⏳ Bitte antworten Sie bis ${d.until}\n\nFällt der Dolmetscher aus, erhalten Sie die Anzahlung vollständig zurück.`,
    prepay_ok: (d) => (d.amount ? `✅ Anzahlung ${d.amount} erhalten, Ihr Termin ist bestätigt.` : "✅ Ihr Termin ist bestätigt, eine Anzahlung ist nicht nötig.") + " Wir erinnern Sie rechtzeitig.",
    prepay_late: () => "⏳ Die Frist für die Anzahlung ist abgelaufen. Ihre Anfrage bleibt bestehen, wir suchen einen anderen Dolmetscher. Sie müssen nichts tun.",
    prepay_refund: (d) => `💶 Die Anzahlung ${d.amount} wurde auf demselben Zahlungsweg erstattet. Die Gutschrift dauert meist 5–10 Tage.`,
    returned: (d) => d.options ? "🔄 Der Dolmetscher kann Ihren Termin leider nicht wahrnehmen. Ihre Anfrage bleibt bestehen, wir suchen Ersatz.\n\nIn der App können Sie wählen:\n• auf einen neuen Dolmetscher warten\n• am Telefon dolmetschen lassen\n• den Termin verschieben\n• kostenlos stornieren\n\nWir melden uns, sobald ein neuer Dolmetscher bestätigt." + (d.refund ? " Ihre Zahlung erhalten Sie vollständig zurück." : "") : "🔄 Wir geben Ihren Termin an einen anderen Dolmetscher weiter. Ihre Anfrage bleibt bestehen, Sie müssen nichts tun. Wir melden uns, sobald ein neuer Dolmetscher bestätigt." + (d.refund ? " Ihre Anzahlung erhalten Sie vollständig zurück." : ""),
    rescue_ask: () => "⏳ Der gewählte Dolmetscher hat Ihre Anfrage bisher nicht übernommen. Bitte öffnen Sie die App und wählen Sie: alle passenden Dolmetscher fragen, die Zeit ändern oder RAZOM suchen lassen. Ihre Anfrage bleibt bestehen.",   // Teil 184
    replaced: () => "✅ Ein neuer Dolmetscher hat Ihren Termin bestätigt. Sie müssen nichts tun.",   // Teil 198
    prepay_paid: (d) => `💳 Der Kunde hat ${d.amount} angezahlt. Der Auftrag gehört Ihnen, die Kontaktdaten stehen unter „Meine Aufträge“.`,
    prepay_no: (d) => d.late ? "⏳ Der Kunde hat nicht rechtzeitig angezahlt. Der Auftrag ist wieder in der Börse." : "ℹ️ Der Kunde hat die Anzahlung abgelehnt. Der Auftrag ist wieder in der Börse." } },
};
const ppLang = (o: any): Lang => /ukrain/i.test(String(o?.language ?? "")) ? "uk" : /russ/i.test(String(o?.language ?? "")) ? "ru" : "de";
const PP_OWN = new Set(["prepay_paid", "prepay_no", "price_yes", "price_no"]);   // an den Dolmetscher

// ---------- Teil 156: Preis bestätigen oder auf ein anderes Angebot warten ----------
// „Ja“ öffnet die Bestellübersicht in der App: Verbindlich wird es erst dort mit „Zahlungspflichtig bestellen“ (§ 312j Abs. 3 BGB). „Nein“ geht direkt hier.
type PaD = { when: string; where: string; svc: string; dur: string; total: string };
// leere Angaben fallen weg, "-" ist eine Leerzeile
const paTxt = (x: string[]) => x.filter(Boolean).map((y) => y === "-" ? "" : y).join("\n");
const PA: Record<Lang, { yes: string; no: string; chat: string; addr: string; sure: string; sureYes: string; keep: string; gone: string; done: string; kept: (t: string) => string; paid: string; ask: (d: PaD) => string; ok: (d: PaD, web: string) => string }> = {
  ru: { yes: "✅ Да, подтверждаю", no: "Нет, подожду другой вариант", chat: "💬 Чат / Вопрос", addr: "🏠 Для счёта от 250 € нужен ваш адрес. Укажите его, пожалуйста, по кнопке ниже.",
    sure: "Отклонить этот расчёт? Заявка останется открытой, и другой переводчик сможет предложить свою цену.", sureYes: "Да, отклонить расчёт", keep: "← Назад", gone: "Этот расчёт уже неактуален.",
    done: "Вы отклонили расчёт. Заявка остаётся открытой, ждём другое предложение.", kept: (t) => `Новая стоимость отклонена. Действует прежняя: ${t}. Термин остаётся в силе.`, paid: "По этому заказу уже есть оплата. Напишите нам, пожалуйста, в чат.",
    ask: (d) => paTxt(["Переводчик подготовил расчёт по вашей заявке:", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, (d.svc || d.dur) && `🧾 ${[d.svc, d.dur].filter(Boolean).join(", ")}`, `💶 Предварительная стоимость: ${d.total}`, "-", "Вам подходит эта стоимость? Подтвердите, пожалуйста, ниже, чтобы закрепить заказ."]),
    ok: (d, web) => paTxt(["✅ Спасибо! Стоимость подтверждена, термин закреплён.", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, d.svc && `🧾 ${d.svc}`, `💶 ${d.total}`, "-", "Мы напомним вам о термине заранее.", `Условия (AGB) и право на отзыв договора: внизу страницы ${web}`]) },
  uk: { yes: "✅ Так, підтверджую", no: "Ні, зачекаю на інший варіант", chat: "💬 Чат / Питання", addr: "🏠 Для рахунку від 250 € потрібна ваша адреса. Вкажіть її, будь ласка, за кнопкою нижче.",
    sure: "Відхилити цей розрахунок? Заявка залишиться відкритою, й інший перекладач зможе запропонувати свою ціну.", sureYes: "Так, відхилити розрахунок", keep: "← Назад", gone: "Цей розрахунок уже неактуальний.",
    done: "Ви відхилили розрахунок. Заявка лишається відкритою, чекаємо на іншу пропозицію.", kept: (t) => `Нову вартість відхилено. Діє попередня: ${t}. Термін лишається чинним.`, paid: "За цим замовленням уже є оплата. Напишіть нам, будь ласка, у чат.",
    ask: (d) => paTxt(["Перекладач підготував розрахунок за вашою заявкою:", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, (d.svc || d.dur) && `🧾 ${[d.svc, d.dur].filter(Boolean).join(", ")}`, `💶 Попередня вартість: ${d.total}`, "-", "Вам підходить ця вартість? Підтвердьте, будь ласка, нижче, щоб закріпити замовлення."]),
    ok: (d, web) => paTxt(["✅ Дякуємо! Вартість підтверджено, термін закріплено.", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, d.svc && `🧾 ${d.svc}`, `💶 ${d.total}`, "-", "Ми нагадаємо вам про термін заздалегідь.", `Умови (AGB) і право на відкликання договору: унизу сторінки ${web}`]) },
  de: { yes: "✅ Ja, bestätigen", no: "Nein, auf anderes Angebot warten", chat: "💬 Chat / Frage", addr: "🏠 Für die Rechnung ab 250 € brauchen wir Ihre Anschrift. Bitte über den Knopf unten eintragen.",
    sure: "Dieses Angebot ablehnen? Ihre Anfrage bleibt offen, und ein anderer Dolmetscher kann einen Preis nennen.", sureYes: "Ja, Angebot ablehnen", keep: "← Zurück", gone: "Dieses Angebot ist nicht mehr aktuell.",
    done: "Sie haben das Angebot abgelehnt. Ihre Anfrage bleibt offen, wir warten auf ein anderes Angebot.", kept: (t) => `Der neue Preis ist abgelehnt. Es gilt weiter: ${t}. Ihr Termin bleibt bestehen.`, paid: "Zu diesem Auftrag gibt es schon eine Zahlung. Bitte schreiben Sie uns im Chat.",
    ask: (d) => paTxt(["Ein Dolmetscher hat ein Angebot für Ihre Anfrage vorbereitet:", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, (d.svc || d.dur) && `🧾 ${[d.svc, d.dur].filter(Boolean).join(", ")}`, `💶 Voraussichtlicher Preis: ${d.total}`, "-", "Passt dieser Preis für Sie? Bitte bestätigen Sie unten, um den Auftrag zu fixieren."]),
    ok: (d, web) => paTxt(["✅ Danke! Der Preis ist bestätigt, Ihr Termin steht fest.", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, d.svc && `🧾 ${d.svc}`, `💶 ${d.total}`, "-", `Vertragspartner: Razom, Inh. Mykola Fedorinskyi. AGB und Widerrufsbelehrung finden Sie unten auf ${web}`, "Wir erinnern Sie rechtzeitig an den Termin."]) },
};
// Teil 228: neuer Preis zu einem schon vereinbarten Auftrag. „Nein“ heißt hier: der bisherige Preis gilt weiter.
const PC: Record<Lang, { yes: string; no: string; sure: string; sureYes: string; why: Record<string, string>; ask: (d: PaD, from: string, why: string) => string }> = {
  ru: { yes: "📱 Посмотреть новую цену", no: "Нет, оставить прежнюю цену", sure: "Отклонить новую цену? Заказ останется в силе по прежней цене.", sureYes: "Да, оставить прежнюю",
    why: { longer: "встреча длится дольше, чем договаривались", scope: "работы больше, чем договаривались", travel: "дополнительная поездка или ожидание", other: "другая причина, подробности в чате" },
    ask: (d, from, why) => paTxt(["Переводчик предлагает новую цену за ваш заказ:", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, `💶 Новая цена: ${d.total}`, `Сейчас договорено: ${from}`, `Причина: ${why}`, "-", "Новая цена начнёт действовать только после вашего согласия. Без него остаётся прежняя."]) },
  uk: { yes: "📱 Переглянути нову ціну", no: "Ні, залишити попередню ціну", sure: "Відхилити нову ціну? Замовлення лишиться чинним за попередньою ціною.", sureYes: "Так, залишити попередню",
    why: { longer: "зустріч триває довше, ніж домовлялися", scope: "роботи більше, ніж домовлялися", travel: "додаткова поїздка або очікування", other: "інша причина, подробиці в чаті" },
    ask: (d, from, why) => paTxt(["Перекладач пропонує нову ціну за ваше замовлення:", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, `💶 Нова ціна: ${d.total}`, `Зараз домовлено: ${from}`, `Причина: ${why}`, "-", "Нова ціна почне діяти лише після вашої згоди. Без неї лишається попередня."]) },
  de: { yes: "📱 Neuen Preis ansehen", no: "Nein, beim bisherigen Preis bleiben", sure: "Den neuen Preis ablehnen? Ihr Auftrag bleibt zum bisherigen Preis bestehen.", sureYes: "Ja, beim bisherigen bleiben",
    why: { longer: "der Termin dauert länger als vereinbart", scope: "mehr Leistung als vereinbart", travel: "zusätzliche Fahrt oder Wartezeit", other: "anderer Grund, Näheres im Chat" },
    ask: (d, from, why) => paTxt(["Der Dolmetscher schlägt für Ihren Auftrag einen neuen Preis vor:", d.when && `📅 ${d.when}`, d.where && `📍 ${d.where}`, `💶 Neuer Preis: ${d.total}`, `Bisher vereinbart: ${from}`, `Grund: ${why}`, "-", "Der neue Preis gilt erst, wenn Sie zustimmen. Sonst bleibt es beim bisherigen."]) },
};
const paKeys = async (L: Lang, orderId: string, offer: string, addr: boolean, chg = false) => {
  const app = async (text: string, param: string) => (await appKb(text, param))?.inline_keyboard ?? [], id = /^[A-Za-z0-9-]{1,60}$/.test(orderId) ? orderId : "";
  return [...(addr ? await app(BTN.address[L], "adresse") : []), ...await app((chg ? PC : PA)[L].yes, id ? "pr_" + id : "anfragen"), [{ text: (chg ? PC : PA)[L].no, callback_data: "po:no:" + offer }], ...await app(PA[L].chat, id ? "ch_" + id : "chat")];
};
async function priceNotice(n: any, o: any, d0: any): Promise<"ok" | "skip" | "retry"> {
  const when = [o.order_date ? deDay(String(o.order_date)) : "", o.event_time ? String(o.event_time).slice(0, 5) : ""].filter(Boolean).join(" ");
  const ul = await userLang(n.user_id), L = ul ?? ppLang(o), ev = String(n.event), ask = ev === "price_ask", bd = o.estimate_breakdown && typeof o.estimate_breakdown === "object" ? o.estimate_breakdown : {};
  const web = (await appTarget()).web.split(/[?#]/)[0];
  let text = "", rows: any[][] = [], addrOf = "";
  if (PP_OWN.has(ev)) {   // an den Dolmetscher
    const sum = eur(d0.total), kept = d0.kept !== undefined && d0.kept !== null;
    const own = say3(ul, ev === "price_yes" ? priceYes(sum, !!d0.prepay, !!d0.plain) : priceNo(sum, kept ? eur(d0.kept) : ""));
    text = paTxt([when && `📅 ${when}`, o.client_name ? `👤 ${String(o.client_name).slice(0, 80)}` : "", own]);
    rows = (await appKb(PP[ul ?? "ru"].open, "auftraege"))?.inline_keyboard ?? [];
  } else {
    if (ask && (!o.price_offer_id || String(o.price_offer_id) !== String(d0.offer ?? ""))) return "skip";   // inzwischen neu berechnet, beantwortet oder vergeben
    const { data: f } = ask ? await admin.from("order_price_offers").select("total,status").eq("id", String(d0.offer)).maybeSingle() : { data: { total: d0.total, status: "sent" } };
    if (!f || f.status !== "sent") return "skip";
    const it = Array.isArray(bd.items) ? bd.items[0] : null;
    const { data: pl } = it?.key ? await admin.from("price_list").select("name_de,name_ru,name_uk").eq("key", String(it.key)).maybeSingle() : { data: null };
    const min = Math.round(Number(bd.dur) || 0);
    const view = (l: Lang): PaD => ({ when, where: String(o.event_address ?? "").slice(0, 160), svc: String((pl as any)?.["name_" + l] || it?.name || "").slice(0, 120), dur: min ? `~${min} ${l === "de" ? "Min." : l === "uk" ? "хв" : "мин"}` : "", total: eur(f.total) });
    const chg = ask && !!d0.change;
    const one = (l: Lang) => chg ? PC[l].ask(view(l), eur(d0.from), PC[l].why[String(d0.change)] ?? PC[l].why.other) : ask ? PA[l].ask(view(l)) : PA[l].ok(view(l), web);
    if (ask) {   // Teil 119: ab 250 € ist die Anschrift Pflicht
      const { data: c } = await admin.from("clients").select("id").eq("profile_id", String(n.user_id)).maybeSingle();
      if (c && (await admin.rpc("razom_doc_addr_missing", { p_client: c.id, p_order: String(o.id) })).data === true) addrOf = String(c.id);
      rows = await paKeys(L, String(o.id), String(d0.offer), !!addrOf, chg);
    } else rows = (await appKb(PP[L].open, "anfragen"))?.inline_keyboard ?? [];
    text = (L === "de" ? ["de"] : [L, "de"]).map((l) => one(l as Lang) + (addrOf ? "\n\n" + PA[l as Lang].addr : "")).join("\n\n———\n");
  }
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", String(n.user_id)).maybeSingle();
  let tid = Number(link?.telegram_id) || 0;
  if (!tid && PP_OWN.has(ev)) { const { data: a } = await admin.from("admin_telegram").select("telegram_id").eq("profile_id", String(n.user_id)).maybeSingle(); tid = Number(a?.telegram_id) || 0; }
  if (BOT && tid) {
    const x = await tg("sendMessage", { chat_id: tid, text: text.slice(0, 3900), disable_web_page_preview: true, ...(PP_OWN.has(ev) ? await quiet(String(n.user_id)) : {}), ...(rows.length ? { reply_markup: { inline_keyboard: rows } } : {}) });
    if (x.ok) { if (addrOf) await admin.rpc("razom_addr_mark", { p_client: addrOf, p_order: String(o.id), p_auto: true }); return "ok"; }
    if (![400, 403].includes(Number((x as any).error_code))) return "retry";
  }
  const { data: p } = await admin.from("profiles").select("email").eq("id", String(n.user_id)).maybeSingle();
  if (!p?.email) return "skip";
  return await sendMail(String(p.email), (ask ? SUBJ.priceAsk : ev === "price_ok" ? SUBJ.priceOk : SUBJ.priceRe)[ul ?? "de"], text + (web ? `\n\n${web}${ask ? "#preis=" + encodeURIComponent(String(o.id)) : ""}` : "")) ? "ok" : "skip";
}
async function handlePriceButton(cq: any) {
  const [, act, id] = String(cq.data ?? "").split(":"), chat = cq.message?.chat?.id, mid = cq.message?.message_id;
  const say = (text = "", show_alert = false) => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text: text.slice(0, 190), show_alert } : {}) });
  if (!UUID_RE.test(id ?? "") || !chat) return say();
  const { data: f } = await admin.from("order_price_offers").select("id,order_id,client_id,status,snapshot").eq("id", id).maybeSingle();
  const { data: me } = await admin.from("telegram_links").select("user_id").eq("telegram_id", cq.from.id).maybeSingle();
  if (!f || !me?.user_id || String(me.user_id) !== String(f.client_id)) return say(PA[langOf(cq.from?.language_code)].gone, true);
  const { data: o } = await admin.from("orders").select("*").eq("id", f.order_id).maybeSingle();
  const L = await userLang(me.user_id) ?? ppLang(o), S = PA[L], kb = async (rows: any[][]) => { await tg("editMessageReplyMarkup", { chat_id: chat, message_id: mid, reply_markup: { inline_keyboard: rows } }); };
  const chg = (f as any).snapshot?.src === "change", C = chg ? PC[L] : S;
  if (f.status !== "sent") { await kb([]); return say(S.gone, true); }
  if (act === "no") { await kb([[{ text: C.sureYes, callback_data: "po:sure:" + id }], [{ text: S.keep, callback_data: "po:keep:" + id }]]); return say(C.sure, true); }
  if (act === "keep") { await kb(await paKeys(L, String(f.order_id), id, false, chg)); return say(); }
  const { data: r } = await admin.rpc("razom_price_answer", { p_offer: id, p_yes: false, p_consent: null, p_client: f.client_id });
  if (!r?.ok) { if (r?.reason !== "paid") await kb([]); return say(r?.reason === "paid" ? S.paid : S.gone, true); }
  await kb([]); await say();
  await tg("sendMessage", { chat_id: chat, text: r.state === "kept" ? S.kept(eur(r.total)) : S.done });
  await noticeSweep();
}
// ---------- Teil 195: „Ihr Termin endete um HH:MM – stimmt das?“ ----------
// „Ja“ geht direkt im Chat, „Andere Uhrzeit“ öffnet die App. Keine Antwort hat keine Folgen.
const berlinHM = (x: unknown) => new Date(String(x)).toLocaleTimeString("de-DE", { timeZone: "Europe/Berlin", hour: "2-digit", minute: "2-digit" });
const TA: Record<Lang, { ask: (h: string, m: number) => string; yes: string; other: string; done: string; gone: string; changed: (h: string) => string }> = {
  ru: { ask: (h, m) => `🕒 Ваш термин завершился в ${h} (длительность ${m} мин). Всё верно?`, yes: "✅ Да, подтверждаю", other: "Указать другое время", done: "Спасибо, время подтверждено.", gone: "Ответ уже получен.", changed: (h) => `Время исправлено: ${h}. Проверьте, пожалуйста, ещё раз.` },
  uk: { ask: (h, m) => `🕒 Ваш термін завершився о ${h} (тривалість ${m} хв). Усе правильно?`, yes: "✅ Так, підтверджую", other: "Вказати інший час", done: "Дякуємо, час підтверджено.", gone: "Відповідь уже отримано.", changed: (h) => `Час виправлено: ${h}. Перевірте, будь ласка, ще раз.` },
  de: { ask: (h, m) => `🕒 Ihr Termin endete um ${h} Uhr (Dauer ${m} Min.). Stimmt das?`, yes: "✅ Ja, bestätigen", other: "Andere Uhrzeit angeben", done: "Danke, die Zeit ist bestätigt.", gone: "Die Antwort liegt schon vor.", changed: (h) => `Die Uhrzeit wurde korrigiert: ${h} Uhr. Bitte prüfen Sie noch einmal.` },
};
const timeText = (L: Lang, x: any) => (L === "de" ? ["de"] : [L, "de"]).map((l) => TA[l as Lang].ask(berlinHM(x.actual_ended_at), Number(x.duration_minutes) || 0)).join("\n\n———\n");
const timeKeys = async (L: Lang, orderId: string, ended: string) => {
  const safe = /^[A-Za-z0-9-]{1,40}$/.test(orderId), sec = Math.round(Date.parse(ended) / 1000);
  return [...(safe ? [[{ text: TA[L].yes, callback_data: `ti:${orderId}:${sec}` }]] : []), ...((await appKb(safe ? TA[L].other : PP[L].open, safe ? "ti_" + orderId : "anfragen"))?.inline_keyboard ?? [])];
};
async function timeNotice(n: any, o: any): Promise<"ok" | "skip" | "retry"> {
  const { data: x } = await admin.from("order_times").select("client_id,client_state,actual_ended_at,duration_minutes").eq("order_id", String(n.order_id)).maybeSingle();
  if (!x || x.client_state !== "asked" || String(x.client_id) !== String(n.user_id)) return "skip";
  const ul = await userLang(n.user_id), L = ul ?? ppLang(o), when = o.order_date ? "📅 " + deDay(String(o.order_date)) + "\n\n" : "", text = when + timeText(L, x);
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", String(n.user_id)).maybeSingle();
  if (BOT && Number(link?.telegram_id)) {
    const r = await tg("sendMessage", { chat_id: Number(link!.telegram_id), text, reply_markup: { inline_keyboard: await timeKeys(L, String(n.order_id), x.actual_ended_at) } });
    if (r.ok) return "ok";
    if (![400, 403].includes(Number((r as any).error_code))) return "retry";
  }
  const { data: p } = await admin.from("profiles").select("email").eq("id", String(n.user_id)).maybeSingle();
  if (!p?.email) return "skip";
  const web = (await appTarget()).web.split(/[?#]/)[0];
  return await sendMail(String(p.email), SUBJ.time[ul ?? "de"], text + (web ? `\n\n${web}#zeit=${encodeURIComponent(String(n.order_id))}` : "")) ? "ok" : "skip";
}
async function handleTimeButton(cq: any) {
  const [, id, sec] = String(cq.data ?? "").split(":"), chat = cq.message?.chat?.id, mid = cq.message?.message_id;
  const say = (text = "") => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text: text.slice(0, 190), show_alert: true } : {}) });
  const { data: me } = await admin.from("telegram_links").select("user_id").eq("telegram_id", cq.from.id).maybeSingle();
  if (!chat || !me?.user_id) return say(TA[langOf(cq.from?.language_code)].gone);
  const { data: o } = await admin.from("orders").select("language").eq("id", id).maybeSingle(), L = await userLang(me.user_id) ?? ppLang(o);
  const { data: r } = await admin.rpc("razom_time_answer", { p_order: id, p_seen: new Date(Number(sec) * 1000).toISOString(), p_yes: true, p_client: me.user_id });
  if (r?.reason === "changed" && r.time?.actual_ended_at) {
    await tg("editMessageText", { chat_id: chat, message_id: mid, text: timeText(L, r.time), reply_markup: { inline_keyboard: await timeKeys(L, id, r.time.actual_ended_at) } });
    return say(TA[L].changed(berlinHM(r.time.actual_ended_at)));
  }
  if (r?.ok || r?.reason === "answered" || r?.reason === "access") await tg("editMessageReplyMarkup", { chat_id: chat, message_id: mid, reply_markup: { inline_keyboard: [] } });
  return say(r?.ok ? TA[L].done : TA[L].gone);
}
// Teil 182: Ruhezeit des Dolmetschers – zugestellt wird trotzdem, nur ohne Ton
const quiet = async (uid: string) => { try { return (await admin.rpc("razom_quiet_now", { p_uid: uid })).data === true ? { disable_notification: true } : {}; } catch { return {}; } };
// ---------- Teil 198: dringender Ersatz ----------
// An passende Dolmetscher: nur Ort, Zeit und Sprache wie in der Gruppe. An den Admin: was zu tun ist; der Grund der Rückgabe steht nur in der App.
const RA: Record<string, string> = { task: "🚨 Нужна срочная замена: переводчик вернул заказ, нового пока нет.", cancel: "ℹ️ Клиент отменил заказ бесплатно, замена больше не нужна.", phone: "📞 Клиент согласен на звонок по телефону. Замена всё ещё нужна.", reschedule: "📅 Клиент перенёс время. Замена всё ещё нужна." };
async function replaceNotice(n: any, o: any, d0: any): Promise<"ok" | "skip" | "retry"> {
  const uid = String(n.user_id), call = n.event === "replace_call", open = o.status === "offen" && !o.translator_id;
  let text = "", kb: any, subject = "";
  const L = call ? await userLang(uid) : null;
  if (call) {
    const key = [o.order_date, String(o.event_time ?? "").slice(0, 5), o.service_type].map((x) => String(x ?? "")).join("|");
    if (!open || String(d0.key ?? "") !== key || (await admin.rpc("razom_replace_held", { p_order: String(o.id) })).data === true) return "skip";   // vergeben, abgesagt oder inzwischen geändert
    text = `${say3(L, URGENT, "\n")}\n\n${orderText(L ?? "ru", o, (await groupCfg()).contact)}\n\n${say3(L, URGENT_FOOT, "\n")}`;
    kb = await appKb(btn3(L, BTN.market), "boerse"); subject = SUBJ.urgent[L ?? "de"];
  } else {
    const kind = String(d0.kind ?? "task"); if (!RA[kind] || (kind !== "cancel" && !open)) return "skip";
    const when = [o.order_date ? deDay(String(o.order_date)) : "", o.event_time ? String(o.event_time).slice(0, 5) : ""].filter(Boolean).join(" ");
    text = [RA[kind], "", when && `📅 ${when}`, o.language && `🗣 ${LANG_RU[String(o.language)] ?? o.language}`, o.client_name && `👤 ${String(o.client_name).slice(0, 80)}`, !o.client_id && kind === "task" ? "⚠️ У клиента нет аккаунта: сообщите ему сами." : "",
      kind === "cancel" ? "" : "\nСписок: Заказы → «Срочные замены и отмены»."].filter((x, i) => x || i === 1).join("\n");
    kb = await appKb("📱 Открыть заказы", "auftraege"); subject = "RAZOM: Dringender Ersatz nötig";
  }
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", uid).maybeSingle();
  let tid = Number(link?.telegram_id) || 0;
  if (!tid && !call) { const { data: a } = await admin.from("admin_telegram").select("telegram_id").eq("profile_id", uid).maybeSingle(); tid = Number(a?.telegram_id) || 0; }
  if (BOT && tid) {
    const x = await tg("sendMessage", { chat_id: tid, text: text.slice(0, 3900), disable_web_page_preview: true, ...(call ? await quiet(uid) : {}), ...(kb ? { reply_markup: kb } : {}) });
    if (x.ok) return "ok";
    if (![400, 403].includes(Number((x as any).error_code))) return "retry";
  }
  const { data: p } = await admin.from("profiles").select("email").eq("id", uid).maybeSingle(), web = (await appTarget()).web.split(/[?#]/)[0];
  return p?.email && await sendMail(String(p.email), subject, text + (web ? `\n\n${web}${call ? "#boerse" : ""}` : "")) ? "ok" : "skip";
}
async function noticeSend(n: any): Promise<"ok" | "skip" | "retry"> {
  const { data: o } = await admin.from("orders").select("*").eq("id", String(n.order_id)).maybeSingle();
  if (!o) return "skip";
  const d0 = n.data && typeof n.data === "object" ? n.data : {}, ask = n.event === "prepay_ask", own = PP_OWN.has(n.event);
  if (String(n.event).startsWith("price_")) return await priceNotice(n, o, d0);   // Teil 156
  if (n.event === "time_ask") return await timeNotice(n, o);   // Teil 195
  if (n.event === "replace_call" || n.event === "replace_admin") return await replaceNotice(n, o, d0);   // Teil 198
  if (n.event === "replaced" && !o.translator_id) return "skip";
  if (ask) {
    const { data: q } = await admin.from("order_prepayments").select("status").eq("id", String(d0.prepay ?? "")).maybeSingle();
    if (q?.status !== "requested") return "skip";
  }
  if (n.event === "rescue_ask") {   // Teil 184: inzwischen entschieden oder vergeben
    const { data: r } = await admin.from("order_rescues").select("choice,closed_at").eq("order_id", String(n.order_id)).maybeSingle();
    if (!r || r.choice || r.closed_at || o.status !== "offen" || o.translator_id) return "skip";
  }
  const until = d0.until ? new Date(d0.until).toLocaleString("de-DE", { timeZone: "Europe/Berlin", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" }).replace(",", "") : "";
  const d: PpD = { amount: d0.amount ? eur(d0.amount) : "", total: d0.total ? eur(d0.total) : "", until, refund: d0.refund === true, late: d0.late === true, options: d0.options === true };
  const ul = await userLang(n.user_id), L = ul ?? (own ? "ru" : ppLang(o)), first = PP[L].T[n.event], de = PP.de.T[n.event];
  if (!first) return "skip";
  const where = String(o.event_address ?? "").slice(0, 160), when = [o.order_date ? deDay(String(o.order_date)) : "", o.event_time ? String(o.event_time).slice(0, 5) : ""].filter(Boolean).join(" ");
  const text = [[when ? "📅 " + when : "", where ? "📍 " + where : ""].filter(Boolean).join("\n"), first(d), L === "de" || (ul && !ask) ? "" : "———\n" + de(d)].filter(Boolean).join("\n\n").slice(0, 3900);
  const param = ask && /^[A-Za-z0-9-]{1,60}$/.test(String(o.id)) ? "pp_" + o.id : own ? "auftraege" : "anfragen";
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", String(n.user_id)).maybeSingle();
  let tid = Number(link?.telegram_id) || 0;
  if (!tid && own) { const { data: a } = await admin.from("admin_telegram").select("telegram_id").eq("profile_id", String(n.user_id)).maybeSingle(); tid = Number(a?.telegram_id) || 0; }
  if (BOT && tid) {
    const kb = await appKb(ask ? PP[L].pay : PP[L].open, param), rows = [...(kb?.inline_keyboard ?? []), ...(ask ? [[{ text: PP[L].no, callback_data: "pp:no:" + d0.prepay }]] : [])];
    const x = await tg("sendMessage", { chat_id: tid, text, disable_web_page_preview: true, ...(PP_OWN.has(String(n.event)) ? await quiet(String(n.user_id)) : {}), ...(rows.length ? { reply_markup: { inline_keyboard: rows } } : {}) });
    if (x.ok) return "ok";
    if (![400, 403].includes(Number((x as any).error_code))) return "retry";
  }
  const { data: p } = await admin.from("profiles").select("email").eq("id", String(n.user_id)).maybeSingle();
  if (!p?.email) return "skip";
  const web = (await appTarget()).web.split(/[?#]/)[0];
  return await sendMail(String(p.email), (ask ? SUBJ.prepay : SUBJ.term)[ul ?? "de"], text + (web ? `\n\n${web}${ask ? "#anzahlung=" + encodeURIComponent(String(o.id)) : ""}` : "")) ? "ok" : "skip";
}
async function noticeSweep(limit = 60) {
  const { data } = await admin.from("order_notices").select("id,order_id,user_id,event,data,tries").is("sent_at", null).lt("tries", 5).order("id").limit(limit);
  let sent = 0;
  for (const n of (data ?? []) as any[]) {
    const { data: mine } = await admin.from("order_notices").update({ sent_at: new Date().toISOString() }).eq("id", n.id).is("sent_at", null).select("id");   // App-Aufruf und Cron gleichzeitig
    if (!mine?.length) continue;
    let r = "retry"; try { r = await noticeSend(n); } catch (e) { console.error("order_notices", n.id, e); }
    if (r === "retry") await admin.from("order_notices").update({ sent_at: null, tries: (Number(n.tries) || 0) + 1 }).eq("id", n.id);
    else if (r === "ok") sent++;
    // wieder offen: in die Auftragsgruppe, wenn die Automatik an ist (Teil 73)
    if (r !== "retry" && BOT && (n.event === "returned" || n.event === "prepay_no" || n.event === "price_no")) {
      const { data: o } = await admin.from("orders").select("*").eq("id", String(n.order_id)).maybeSingle();
      if (o && o.status === "offen" && !o.is_volunteer && !o.web_request && !o.group_forwarded_at) { try { await autoGroupPost(String(o.id)); } catch (e) { console.error("autoGroupPost", e); } }
    }
  }
  return sent;
}
async function prepaySweep() {
  const { data: n, error } = await admin.rpc("razom_prepay_expire");
  if (error) return { prepay: "off" };   // Migration Teil 149 fehlt
  const refunded = await refundSweep(admin, Deno.env.get("STRIPE_SECRET_KEY") ?? "");
  return { prepay_expired: Number(n) || 0, prepay_refunded: refunded, notices_sent: await noticeSweep() };
}
async function handlePrepayButton(cq: any) {
  const [, act, id] = String(cq.data ?? "").split(":"), chat = cq.message?.chat?.id, mid = cq.message?.message_id;
  const say = (text = "", show_alert = false) => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text: text.slice(0, 190), show_alert } : {}) });
  if (!UUID_RE.test(id ?? "") || !chat) return say();
  const { data: q } = await admin.from("order_prepayments").select("id,order_id,client_id,status").eq("id", id).maybeSingle();
  const { data: me } = await admin.from("telegram_links").select("user_id").eq("telegram_id", cq.from.id).maybeSingle();
  const { data: o } = q ? await admin.from("orders").select("*").eq("id", q.order_id).maybeSingle() : { data: null };
  const S = PP[await userLang(me?.user_id) ?? ppLang(o)];
  if (!q || !me?.user_id || String(me.user_id) !== String(q.client_id)) return say(PP[langOf(cq.from?.language_code)].gone, true);
  const kb = async (rows: any[][]) => { await tg("editMessageReplyMarkup", { chat_id: chat, message_id: mid, reply_markup: { inline_keyboard: rows } }); };
  if (q.status !== "requested") { await kb([]); return say(S.gone, true); }
  if (act === "no") { await kb([[{ text: S.yes, callback_data: "pp:yes:" + id }], [{ text: S.keep, callback_data: "pp:keep:" + id }]]); return say(S.sure, true); }
  if (act === "keep") { await kb([...((await appKb(S.pay, "pp_" + q.order_id))?.inline_keyboard ?? []), [{ text: S.no, callback_data: "pp:no:" + id }]]); return say(); }
  const { data: r } = await admin.rpc("razom_prepay_decline", { p_order: q.order_id, p_client: q.client_id });
  await kb([]);
  if (!r?.ok) return say(S.gone, true);
  await say();
  await tg("sendMessage", { chat_id: chat, text: S.done });
  await noticeSweep();
}

// ---------- Teil 172: Widerruf – Eingangsbestätigung per E-Mail (§ 356a Abs. 4 BGB) und Meldung an den Admin ----------
// Läuft im Erinnerungs-Cron (alle 10 Min.). Ohne RESEND_API_KEY / RESEND_FROM bleibt die Bestätigung offen und geht nach dem Einrichten von
// selbst hinaus (höchstens 30 Tage rückwirkend); bis dahin bekommt der Admin den fertigen Text zum Verschicken von Hand.
const WD_TRIES = 5;
async function withdrawalSweep() {
  const { data, error } = await admin.from("withdrawals").select("id,received_at,consumer_name,email,contract_label,contract_note,counterparty,lang,receipt_sent_at,receipt_tries,admin_notified_at")
    .gte("received_at", new Date(Date.now() - 30 * 864e5).toISOString()).or("receipt_sent_at.is.null,admin_notified_at.is.null").order("received_at").limit(20);
  if (error) return { withdrawals: "off" };   // Migration Teil 172 fehlt
  let mailed = 0;
  for (const w of (data ?? []) as any[]) {
    const x = withdrawalMail(w), to = String(w.email ?? "").trim();
    let tries = Number(w.receipt_tries) || 0, ok = !!w.receipt_sent_at;
    // höchstens 3 Bestätigungen am Tag an dieselbe Adresse (Formular ohne Anmeldung)
    if (!ok && mailOn() && tries < WD_TRIES && await rateOk(admin, `wdmail:${to.toLowerCase()}`, 3, 86400)) {
      const { data: mine } = await admin.from("withdrawals").update({ receipt_tries: tries + 1 }).eq("id", w.id).eq("receipt_tries", tries).is("receipt_sent_at", null).select("id");   // zwei Läufe gleichzeitig: nur einer verschickt
      if (!mine?.length) continue;
      tries++;
      ok = await sendMail(to, x.subject, x.text, x.replyTo);
      if (ok) { mailed++; const { error: e } = await admin.from("withdrawals").update({ receipt_sent_at: new Date().toISOString() }).eq("id", w.id); if (e) console.error("withdrawalSweep", e.message); }
    }
    const failed = !ok && tries >= WD_TRIES;
    if (!BOT || w.admin_notified_at || (!ok && mailOn() && !failed)) continue;   // erst melden, wenn das Ergebnis feststeht
    const { day, time } = withdrawalAt(w.received_at);
    const text = [`↩️ Клиент отказался от договора (Widerruf) ${day} в ${time}`, "",
      ok ? `✅ Подтверждение отправлено на ${to}.`
        : failed ? `❗ Письмо с подтверждением на ${to} не ушло. Отправьте клиенту текст ниже сами, это требование закона.`
        : `❗ Почта в приложении ещё не подключена. Отправьте текст ниже на ${to} сами, это требование закона.`,
      "Деньги, если клиент платил, нужно вернуть в течение 14 дней.", "", "— — —", x.text].join("\n");
    let told = false;
    for (const c of await adminChats()) { const t = await tg("sendMessage", { chat_id: c, text: text.slice(0, 4000), disable_web_page_preview: true }); if (t.ok) told = true; }
    if (told) await admin.from("withdrawals").update({ admin_notified_at: new Date().toISOString() }).eq("id", w.id);
  }
  return { withdrawals_mailed: mailed };
}

// ---------- Teil 95: Bewertung nach dem Termin + Einladung in die Kundengruppe ----------
// Teil 219: Support-Anfragen. Nur Anzahl und Nummer, nie der Text; gemerkt wird es in razom_support_due().
async function supportSweep() {
  if (!BOT) return 0;
  const { data, error } = await admin.rpc("razom_support_due"); if (error || !data) return 0;
  const d = data as any, n = Number(d.fresh) || 0; let sent = 0;
  if (n > 0) for (const c of await adminChats()) { const r = await tg("sendMessage", { chat_id: c, text: `💬 Поддержка: новых обращений ${n}. Ответить можно в приложении: «Заказы» → «Поддержка».` }); if (r.ok) sent++; }
  for (const a of (Array.isArray(d.answers) ? d.answers : []) as any[]) {
    const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", String(a.user_id)).maybeSingle(); const tid = Number(link?.telegram_id) || 0; if (!tid) continue;
    const r = await tg("sendMessage", { chat_id: tid, text: say3(await userLang(a.user_id), supportAnswer(String(a.number))), ...(await quiet(String(a.user_id))) }); if (r.ok) sent++;
  }
  return sent;
}

// feedbackSweep (im Erinnerungs-Cron, alle 10 Min.): durchgeführte Termine (status 'abgeschlossen', completed_at vor
// 20 Min. bis 3 Tage) → einmal pro Auftrag 5 Sterne-Knöpfe an den Kunden (fb:<orderId>:<1-5>). Höchstens eine Frage
// pro Kunde in 20 Std. (weitere Aufträge sind in der App bewertbar). Nach dem Stern: Bitte um kurzen Kommentar als
// Antwort (force_reply). Sterne und Kommentar gehen sofort an die Admins; ≤ 3 Sterne mit ⚠️.
const FB_STARS = (n: number) => "⭐".repeat(Math.max(0, Math.min(5, n)));
async function feedbackSweep() {
  const now = Date.now(), from = new Date(now - 3 * 864e5).toISOString(), to = new Date(now - 20 * 60e3).toISOString();
  const { data: orders, error } = await admin.from("orders").select("id, client_id, order_date, event_time, completed_at").eq("status", "abgeschlossen")
    .gte("completed_at", from).lte("completed_at", to).not("client_id", "is", null).limit(200);
  if (error) return { ok: false, error: error.message };
  const ids = (orders ?? []).map((o: any) => String(o.id));
  if (!ids.length) return { ok: true, asked: 0 };
  const { data: had } = await admin.from("order_feedback").select("order_id").in("order_id", ids);
  const done = new Set((had ?? []).map((r: any) => String(r.order_id)));
  let asked = 0;
  for (const o of orders ?? []) {
    if (done.has(String(o.id))) continue;
    const { data: recent } = await admin.from("order_feedback").select("order_id").eq("client_id", o.client_id).not("ask_msg", "is", null)
      .gte("asked_at", new Date(now - 20 * 3600e3).toISOString()).limit(1);
    const { data: ins } = await admin.from("order_feedback").upsert({ order_id: String(o.id), client_id: o.client_id }, { onConflict: "order_id", ignoreDuplicates: true }).select("order_id");
    if (!ins || !ins.length || (recent && recent.length)) continue;           // schon gefragt / heute schon eine Frage
    const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", o.client_id).maybeSingle();
    if (!link?.telegram_id) continue;                                         // ohne Telegram: nur in der App
    const when = [o.order_date ? deDay(String(o.order_date)) : "", o.event_time ? String(o.event_time).slice(0, 5) : ""].filter(Boolean).join(" ");
    const text = say3(await userLang(o.client_id), FB.ask(when));
    const kb = { inline_keyboard: [[1, 2, 3, 4, 5].map((n) => ({ text: n + "⭐", callback_data: `fb:${o.id}:${n}` }))] };
    const r = await tg("sendMessage", { chat_id: link.telegram_id, text, reply_markup: kb });
    if (r.ok) { asked++; await admin.from("order_feedback").update({ ask_chat: link.telegram_id, ask_msg: r.result?.message_id ?? null, asked_at: new Date().toISOString() }).eq("order_id", String(o.id)); }
  }
  return { ok: true, asked };
}
async function feedbackAdmins(orderId: string) {
  const { data: f } = await admin.from("order_feedback").select("*").eq("order_id", orderId).maybeSingle();
  if (!f || !f.rating) return { ok: true, result: { sent: 0 } };
  const newStars = f.notified_rating !== f.rating, newComment = !!f.comment && f.comment !== f.notified_comment;
  if (!newStars && !newComment) return { ok: true, result: { sent: 0 } };
  const { data: o } = await admin.from("orders").select("client_name, order_date, event_time, estimate_breakdown").eq("id", orderId).maybeSingle();
  const kind = KIND_RU[String((o?.estimate_breakdown as any)?.kind ?? "")] ?? "";
  const lines = [
    `${Number(f.rating) <= 3 ? "⚠️ " : ""}${FB_STARS(Number(f.rating))} Отзыв клиента${f.via === "app" ? " (в приложении)" : ""}`,
    `👤 ${String(o?.client_name ?? "–").slice(0, 120)}`,
    o?.order_date ? `📅 ${deDay(String(o.order_date))}${o.event_time ? " " + String(o.event_time).slice(0, 5) : ""}` : "",
    kind,
    f.comment ? `💬 «${String(f.comment).slice(0, 900)}»` : "",
    Number(f.rating) <= 3 && !f.comment ? "Клиента попросили написать, что пошло не так." : "",
  ].filter(Boolean);
  const kb = await appKb("🛠 Открыть заявки", "appsheet");
  let sent = 0;
  for (const chat of await adminChats()) { const r = await tg("sendMessage", { chat_id: chat, text: lines.join("\n"), ...(kb ? { reply_markup: kb } : {}) }); if (r.ok) sent++; }
  await admin.from("order_feedback").update({ notified_rating: f.rating, notified_comment: f.comment ?? "" }).eq("order_id", orderId);
  return { ok: true, result: { sent } };
}
async function handleFeedbackButton(cq: any) {
  const m = /^fb:([A-Za-z0-9-]{1,64}):([1-5])$/.exec(String(cq.data ?? ""));
  const answer = (text = "") => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text } : {}) });
  if (!m || !cq.from?.id) return answer();
  const [, orderId, n] = m, rating = Number(n);
  const { data: f } = await admin.from("order_feedback").select("client_id").eq("order_id", orderId).maybeSingle();
  const tl = langOf(cq.from.language_code);
  if (!f) return answer(FB.gone[tl]);
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", cq.from.id).maybeSingle();
  if (!link || String(link.user_id) !== String(f.client_id)) return answer("⛔");   // nur der Kunde selbst
  await admin.from("order_feedback").update({ rating, via: "telegram", rated_at: new Date().toISOString() }).eq("order_id", orderId);
  const L = await userLang(f.client_id) ?? tl;
  await answer(FB.thanks[L]);
  if (cq.message?.chat?.id) await tg("editMessageText", { chat_id: cq.message.chat.id, message_id: cq.message.message_id, text: `${String(cq.message.text ?? "").split("\n")[0]}\n\n${FB.mine[L]}: ${FB_STARS(rating)}` });
  const q = await tg("sendMessage", { chat_id: cq.from.id, text: (rating <= 3 ? FB.bad : FB.good)[L], reply_markup: { force_reply: true, input_field_placeholder: FB.hint[L] } });
  if (q.ok) await admin.from("order_feedback").update({ reply_msg: q.result?.message_id ?? null }).eq("order_id", orderId);
  await feedbackAdmins(orderId);
}
async function handleFeedbackReply(m: any): Promise<boolean> {
  const rep = m.reply_to_message?.message_id;
  if (!rep || !m.from?.id || typeof m.text !== "string") return false;
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", m.from.id).maybeSingle();
  if (!link) return false;
  const { data: f } = await admin.from("order_feedback").select("order_id").eq("client_id", link.user_id).eq("reply_msg", rep).maybeSingle();
  if (!f) return false;
  await admin.from("order_feedback").update({ comment: m.text.trim().slice(0, 1000) }).eq("order_id", f.order_id);
  await tg("sendMessage", { chat_id: m.chat.id, text: FB.sent[await userLang(link.user_id) ?? langOf(m.from.language_code)] });
  await feedbackAdmins(String(f.order_id));
  return true;
}
// Einladung in die Kundengruppe (Admin, aus der Kundenkartei): Nachricht mit Knopf zum Bot (Gruppen erlauben keine web_app-Knöpfe)
async function groupInvite(text: string, pin: boolean) {
  const cfg = await groupCfg();
  if (!cfg.news) return { ok: false, description: "Keine Kundengruppe eingestellt (news_group_id)." };
  const bot = cfg.bot || "RazomApp";
  const body = String(text ?? "").trim().slice(0, 3500) || [
    "📱 RAZOM теперь в приложении!",
    "Заявки, напоминания о терминах, ваш баланс и скидка – всё в одном месте. Войдите по своему номеру телефона – ваши данные уже там.",
    "",
    "📱 RAZOM тепер у застосунку! Заявки, нагадування, баланс і знижка – в одному місці.",
    "",
    "📱 RAZOM gibt es jetzt als App: Anfragen, Erinnerungen, Guthaben und Rabatt an einem Ort.",
  ].join("\n");
  const r = await tg("sendMessage", { chat_id: cfg.news, text: body, reply_markup: { inline_keyboard: [[{ text: "📱 Открыть RAZOM / App öffnen", url: `https://t.me/${bot}?start=kabinett` }]] }, disable_web_page_preview: true });
  if (r.ok && pin) await tg("pinChatMessage", { chat_id: cfg.news, message_id: r.result?.message_id, disable_notification: true });
  return { ok: !!r.ok, description: r.ok ? "" : String(r.description ?? ""), result: { sent: !!r.ok } };
}

// ---------- Teil 96: KI-Assistent im persönlichen Telegram des Inhabers (Telegram Business, nur Entwürfe) ----------
// Verbindung nur für die festgelegte Superadmin-ID (admin_bootstrap.pinned_tg_id). Kundennachricht im privaten Chat des Inhabers →
// Entwurf (aiBizDraft) → Nachricht an den Inhaber im Bot-Chat mit bz:ok|ed|no|mute:<draftId>. Gesendet wird nur nach seinem Tipp,
// über sendMessage mit business_connection_id (erscheint beim Kunden als Nachricht des Inhabers).
// Antwortet der Inhaber selbst im Kundenchat, werden offene Entwürfe für diesen Chat als „selbst beantwortet“ markiert.
async function superTg(): Promise<number> {
  const { data } = await admin.from("admin_bootstrap").select("pinned_tg_id").not("pinned_tg_id", "is", null).limit(1).maybeSingle();
  return Number(data?.pinned_tg_id ?? 0) || 0;
}
type BizMsg = { role: "user" | "assistant"; content: string };
async function bizHistory(conn: string, chat: number) {
  const { data } = await admin.from("biz_chats").select("messages, muted").eq("connection_id", conn).eq("chat_id", chat).maybeSingle();
  return { messages: (Array.isArray(data?.messages) ? data!.messages : []) as BizMsg[], muted: data?.muted === true };
}
async function bizPush(conn: string, chat: number, role: BizMsg["role"], content: string) {
  const h = await bizHistory(conn, chat);
  const list = h.messages.slice();
  const text = content.trim().slice(0, 1000);
  if (!text) return list;
  if (list.length && list[list.length - 1].role === role) list[list.length - 1] = { role, content: (list[list.length - 1].content + "\n" + text).slice(-1500) };
  else list.push({ role, content: text });
  const keep = list.slice(-12);
  await admin.from("biz_chats").upsert({ connection_id: conn, chat_id: chat, messages: keep, updated_at: new Date().toISOString() }, { onConflict: "connection_id,chat_id" });
  return keep;
}
const BZ_KB = (id: string) => ({ inline_keyboard: [
  [{ text: "✅ Отправить", callback_data: "bz:ok:" + id }, { text: "✏ Изменить", callback_data: "bz:ed:" + id }],
  [{ text: "❌ Не отвечать", callback_data: "bz:no:" + id }, { text: "🔕 Не для этого чата", callback_data: "bz:mute:" + id }],
] });
async function bizNotifyEdit(d: any, suffix: string) {
  const { data: c } = await admin.from("biz_connections").select("user_chat_id").eq("id", d.connection_id).maybeSingle();
  if (!c?.user_chat_id || !d.notify_msg_id) return;
  await tg("editMessageText", { chat_id: c.user_chat_id, message_id: d.notify_msg_id, text: bizCard(d) + "\n\n" + suffix });
}
const bizCard = (d: any) => `💬 ${d.client_name || "Клиент"} пишет:\n«${String(d.incoming).slice(0, 1200)}»\n\n🤖 Черновик ответа:\n${String(d.draft).slice(0, 1500)}`;

async function handleBizConnection(bc: any) {
  const owner = Number(bc?.user?.id ?? 0), pinned = await superTg();
  const canReply = bc?.rights ? bc.rights.can_reply === true : bc?.can_reply === true;
  if (!pinned || owner !== pinned) {
    await securityLog(admin, null, "biz_connect_foreign", "warn", { telegram_id: owner });
    if (bc?.user_chat_id && bc?.is_enabled) await tg("sendMessage", { chat_id: bc.user_chat_id, text: "Этот бот подключается только к аккаунту RAZOM. / Dieser Bot ist nur für das RAZOM-Konto." });
    return;
  }
  await admin.from("biz_connections").upsert({ id: String(bc.id), owner_tg: owner, user_chat_id: Number(bc.user_chat_id), enabled: bc.is_enabled === true, can_reply: canReply, updated_at: new Date().toISOString() }, { onConflict: "id" });
  const text = bc.is_enabled !== true ? "⏸ ИИ-помощник в личном Telegram отключён."
    : ["✅ ИИ-помощник подключён (режим черновика).", "Когда клиент пишет тебе лично, я пришлю сюда готовый ответ. Клиенту ничего не уходит, пока ты не нажмёшь «✅ Отправить».",
      canReply ? "" : "⚠️ Включи у бота право «Отвечать на сообщения» (Telegram Business → Чат-боты → RazomApp), иначе отправить ответ не получится.",
      "Совет: в настройках чат-бота выбери, к каким чатам у него доступ (например, без семьи и друзей). Для отдельного чата можно нажать «🔕 Не для этого чата»."].filter(Boolean).join("\n\n");
  await tg("sendMessage", { chat_id: bc.user_chat_id, text });
}
async function handleBizMessage(m: any) {
  const connId = String(m?.business_connection_id ?? "");
  if (!connId || m.chat?.type !== "private") return;
  const { data: conn } = await admin.from("biz_connections").select("*").eq("id", connId).maybeSingle();
  if (!conn || !conn.enabled) return;
  const chat = Number(m.chat.id), text = String(m.text ?? m.caption ?? "").trim();
  if (Number(m.from?.id) === Number(conn.owner_tg)) {   // Inhaber (oder Bot in seinem Namen)
    if (m.sender_business_bot) return;
    if (text) await bizPush(connId, chat, "assistant", text);
    const { data: open } = await admin.from("biz_drafts").select("*").eq("connection_id", connId).eq("chat_id", chat).in("status", ["pending", "edit"]);
    for (const d of open ?? []) { await admin.from("biz_drafts").update({ status: "manual", decided_at: new Date().toISOString() }).eq("id", d.id); await bizNotifyEdit(d, "✍️ Ты ответил сам."); }
    return;
  }
  if (m.from?.is_bot || !text) return;
  const h = await bizHistory(connId, chat);
  if (h.muted) return;
  if (/^\s*(ohne\s+ki|без\s+(ии|ші|шi))\s*[.!]?\s*$/i.test(text)) {   // Widerspruch Art. 21 DSGVO (Datenschutz 10d)
    await admin.from("biz_chats").upsert({ connection_id: connId, chat_id: chat, muted: true, messages: [], updated_at: new Date().toISOString() }, { onConflict: "connection_id,chat_id" });
    await tg("sendMessage", { chat_id: conn.user_chat_id, text: `🔕 ${[m.from?.first_name, m.from?.last_name].filter(Boolean).join(" ")} написал(а) «без ИИ» – черновиков для этого чата больше не будет. Ответь сам.` });
    return;
  }
  if (!(await rateOk(admin, `biz:chat:${chat}`, 20, 3600))) return;
  const hist = await bizPush(connId, chat, "user", text);
  const name = [m.from?.first_name, m.from?.last_name].filter(Boolean).join(" ").slice(0, 80) + (m.from?.username ? ` (@${m.from.username})` : "");
  const bot = (await groupCfg()).bot || "RazomApp";
  const ai = await aiBizDraft(admin, hist, `https://t.me/${bot}?start=kabinett`);
  if (!ai.ok) {
    return;
  }
  if (ai.skip) return;
  // ältere offene Entwürfe für diesen Chat ersetzen (Kunde schreibt mehrere Nachrichten hintereinander)
  const { data: old } = await admin.from("biz_drafts").select("*").eq("connection_id", connId).eq("chat_id", chat).in("status", ["pending", "edit"]);
  for (const d of old ?? []) { await admin.from("biz_drafts").update({ status: "replaced", decided_at: new Date().toISOString() }).eq("id", d.id); await bizNotifyEdit(d, "⤵️ Заменён новым черновиком ниже."); }
  const incoming = hist.filter((x) => x.role === "user").slice(-1)[0]?.content ?? text;
  const { data: d } = await admin.from("biz_drafts").insert({ connection_id: connId, chat_id: chat, client_name: name, incoming, draft: ai.reply }).select("*").single();
  if (!d) return;
  const r = await tg("sendMessage", { chat_id: conn.user_chat_id, text: (ai.isRequest ? "🆕 Похоже на заявку\n" : "") + bizCard(d), reply_markup: BZ_KB(String(d.id)) });
  if (r.ok) await admin.from("biz_drafts").update({ notify_msg_id: r.result?.message_id ?? null }).eq("id", d.id);
}
async function bizSend(d: any, text: string) {
  const r = await tg("sendMessage", { business_connection_id: d.connection_id, chat_id: d.chat_id, text: text.slice(0, 4000) });
  if (!r.ok) return { ok: false, description: String(r.description ?? "") };
  await admin.from("biz_drafts").update({ status: "sent", draft: text.slice(0, 4000), decided_at: new Date().toISOString() }).eq("id", d.id);
  await bizPush(d.connection_id, Number(d.chat_id), "assistant", text);
  return { ok: true, description: "" };
}
async function handleBizButton(cq: any) {
  const m = /^bz:(ok|ed|no|mute):([0-9a-f-]{36})$/i.exec(String(cq.data ?? ""));
  const answer = (text = "", alert = false) => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text, show_alert: alert } : {}) });
  if (!m || Number(cq.from?.id) !== (await superTg())) return answer("⛔");
  const [, act, id] = m;
  const { data: d } = await admin.from("biz_drafts").select("*").eq("id", id).maybeSingle();
  if (!d) return answer("Черновик устарел");
  if (act === "mute") {
    await admin.from("biz_chats").upsert({ connection_id: d.connection_id, chat_id: d.chat_id, muted: true, messages: [], updated_at: new Date().toISOString() }, { onConflict: "connection_id,chat_id" });
    await admin.from("biz_drafts").update({ status: "skipped", decided_at: new Date().toISOString() }).eq("connection_id", d.connection_id).eq("chat_id", d.chat_id).in("status", ["pending", "edit"]);
    await answer("🔕");
    return bizNotifyEdit(d, "🔕 Для этого чата черновиков больше не будет.");
  }
  if (!["pending", "edit"].includes(d.status)) return answer("Уже обработано");
  if (act === "no") {
    await admin.from("biz_drafts").update({ status: "skipped", decided_at: new Date().toISOString() }).eq("id", id);
    await answer("❌");
    return bizNotifyEdit(d, "❌ Без ответа.");
  }
  if (act === "ed") {
    const q = await tg("sendMessage", { chat_id: cq.from.id, text: `✏ Напиши свой ответ для ${d.client_name || "клиента"} – отправлю его от твоего имени.`, reply_markup: { force_reply: true, input_field_placeholder: "Твой ответ" } });
    await admin.from("biz_drafts").update({ status: "edit", edit_prompt_msg: q.result?.message_id ?? null }).eq("id", id);
    return answer();
  }
  const r = await bizSend(d, String(d.draft));
  if (!r.ok) return answer("Не отправлено: " + r.description.slice(0, 150), true);
  await answer("✅");
  return bizNotifyEdit(d, "✅ Отправлено.");
}
async function handleBizEditReply(m: any): Promise<boolean> {
  const rep = m.reply_to_message?.message_id;
  if (!rep || typeof m.text !== "string" || Number(m.from?.id) !== (await superTg())) return false;
  const { data: d } = await admin.from("biz_drafts").select("*").eq("edit_prompt_msg", rep).eq("status", "edit").maybeSingle();
  if (!d) return false;
  const r = await bizSend(d, m.text.trim());
  await tg("sendMessage", { chat_id: m.chat.id, text: r.ok ? "✅ Отправлено." : "Не отправлено: " + r.description.slice(0, 200) });
  if (r.ok) await bizNotifyEdit({ ...d, draft: m.text.trim() }, "✅ Отправлено (твой вариант).");
  return true;
}

// ---------- Teil 101: Ein Chat in der App – direkt mit dem Inhaber, sonst KI-Assistent ----------
// Kundennachricht (App: dmSend, Telegram: Antwort im Bot) → client_chat → Bot-Chat der Admins. Antwortet der Inhaber dort auf die
// weitergeleitete Nachricht (Wischen oder „✍️ Ответить“), steht die Antwort sofort in der App; ist sie zu, kommt sie per Telegram.
// Wann die KI übernimmt, entscheidet die Datenbank (razom_dm_client_msg, razom_dm_due).
const DM: Record<Lang, Record<string, string>> = {
  ru: { off: "Сейчас наше нерабочее время, поэтому мы обработаем ваш запрос, как только освободимся. А прямо сейчас вы можете кратко проконсультироваться, уточнить детали или сразу записаться с нашим ИИ-ассистентом!\n\n🚨 Экстренный случай? Вне рабочего времени отвечаем только в приложении RAZOM: откройте чат и нажмите «Срочный вопрос».",
        late: "Сейчас мы заняты, поэтому обработаем ваш запрос, как только освободимся. А прямо сейчас вы можете кратко проконсультироваться, уточнить детали или сразу записаться с нашим ИИ-ассистентом!",
        inapp: "💬 RAZOM ответил вам в приложении. Откройте чат, чтобы прочитать ответ.", open: "💬 Открыть чат", ai: "🤖 ИИ-ассистент", draft: "📝 Черновик заявки готов. Откройте чат и нажмите «Отправить заявку»." },
  uk: { off: "Зараз наш неробочий час, тому ми опрацюємо ваш запит, щойно звільнимося. А просто зараз ви можете коротко проконсультуватися, уточнити деталі або одразу записатися з нашим ШІ-асистентом!\n\n🚨 Екстрений випадок? У неробочий час відповідаємо лише в застосунку RAZOM: відкрийте чат і натисніть «Термінове питання».",
        late: "Зараз ми зайняті, тому опрацюємо ваш запит, щойно звільнимося. А просто зараз ви можете коротко проконсультуватися, уточнити деталі або одразу записатися з нашим ШІ-асистентом!",
        inapp: "💬 RAZOM відповів вам у застосунку. Відкрийте чат, щоб прочитати відповідь.", open: "💬 Відкрити чат", ai: "🤖 ШІ-асистент", draft: "📝 Чернетка заявки готова. Відкрийте чат і натисніть «Надіслати заявку»." },
  de: { off: "Wir sind gerade außerhalb unserer Arbeitszeit und bearbeiten Ihre Nachricht, sobald wir wieder da sind. Schon jetzt können Sie sich kurz beraten lassen, Details klären oder direkt mit unserem KI-Assistenten eine Anfrage stellen!\n\n🚨 Dringender Fall? Außerhalb der Arbeitszeit antworten wir nur in der RAZOM-App: Öffnen Sie den Chat und tippen Sie auf „Dringende Frage“.",
        late: "Wir sind gerade beschäftigt und bearbeiten Ihre Nachricht, sobald wir frei sind. Schon jetzt können Sie sich kurz beraten lassen, Details klären oder direkt mit unserem KI-Assistenten eine Anfrage stellen!",
        inapp: "💬 RAZOM hat Ihnen in der App geantwortet. Öffnen Sie den Chat, um die Antwort zu lesen.", open: "💬 Chat öffnen", ai: "🤖 KI-Assistent", draft: "📝 Der Entwurf Ihrer Anfrage ist fertig. Öffnen Sie den Chat und tippen Sie auf „Anfrage senden“." },
};
// Teil 108: ohne KI-Schlüssel antwortet der Assistent mit festen Fragen in der App – dann nicht „KI“ nennen
const dmNotice = (lang: Lang, kind: string) => { const s = DM[lang][kind === "off" ? "off" : "late"]; return Deno.env.get("ANTHROPIC_API_KEY") ? s : s.replace(/(?:ИИ|ШІ)-/g, "").replace("KI-Assistent", "Assistent"); };
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const dmLang = (l: unknown): Lang => (l === "de" || l === "uk" ? l : "ru");
async function dmOrder(uid: string, id: string) {
  if (!id) return null;
  const { data: o } = await admin.from("orders").select("id,client_id,order_date,event_time,event_address,status").eq("id", id).maybeSingle();
  return o && String(o.client_id ?? "") === uid ? o : null;
}
const dmOrderLine = (o: any) => [o.order_date ? deDay(String(o.order_date)) : "", o.event_time ? String(o.event_time).slice(0, 5) : "", String(o.event_address ?? "").slice(0, 120)].filter(Boolean).join(" · ");
async function dmRef(chat: number, msg: unknown, uid: string, orderId: string | null) {
  if (msg) await admin.from("client_chat_refs").upsert({ tg_chat: chat, tg_msg: Number(msg), client_id: uid, order_id: orderId }, { onConflict: "tg_chat,tg_msg" });
}
// Nachricht des Kunden an alle Admins; relayed_at bleibt leer, wenn sie niemanden erreicht (Cron versucht es erneut)
// ai (Teil 107) = Antwort, die der Assistent schon gegeben hat
async function dmRelay(row: any, kind: string | null, ai = "") {
  const uid = String(row.client_id);
  await admin.from("client_chat").update({ for_owner: true }).eq("id", String(row.id));   // Teil 120: zählt in der Administration als ungelesen
  if (!BOT) return;
  const { data: p } = await admin.from("profiles").select("full_name,company_name,phone").eq("id", uid).maybeSingle();
  const o = await dmOrder(uid, String(row.order_id ?? ""));
  const text = [row.urgent ? "🚨 СРОЧНО (нерабочее время) · сообщение из приложения" : "💬 Сообщение из приложения", `👤 ${p?.full_name || p?.company_name || "Клиент"}${p?.phone ? " · " + p.phone : ""}`, o ? "📅 По заявке: " + dmOrderLine(o) : "", "",
    `«${row.body}»`, "", ai ? "🤖 ИИ уже ответил: " + ai.slice(0, 1200) + "\n" : "", "↩️ Чтобы ответить именно этому клиенту, нажми «Ответить» под этим сообщением."].filter((x, i) => x || i === 3 || i === 5).join("\n").slice(0, 3900);
  const app = (await appKb("📱 Открыть чат в приложении", "achat_" + uid))?.inline_keyboard ?? [];   // Teil 120
  let sent = 0;
  for (const chat of await adminChats()) {
    const r = await tg("sendMessage", { chat_id: chat, text, disable_web_page_preview: true, disable_notification: kind === "off", reply_markup: { inline_keyboard: [[{ text: "✍️ Ответить", callback_data: "dm:re" }, { text: "🚫 Заблокировать", callback_data: "sb:ask:c:" + uid }], ...app] } });
    if (r.ok) { sent++; await dmRef(chat, r.result?.message_id, uid, row.order_id ?? null); }
  }
  if (sent) await dmSettled(String(row.id));
}
// Teil 107: nichts (mehr) weiterzuleiten – auch dmSweep fasst die Nachricht nicht mehr an
const dmSettled = (id: string) => admin.from("client_chat").update({ relayed_at: new Date().toISOString() }).eq("id", id);
// Teil 107: Kunde will ausdrücklich einen Menschen – gilt auch, wenn die KI ausgefallen ist
const WANTS_OWNER = /(?:позвони|набери|напиши)те\s+(?:мне|нам)|перезвони|зателефонуйте|передзвон|оператор|жив(?:ой|ым|ого|ому)\s+человек|жив(?:а|ою|ої)\s+людин|жалоб|скарг|отмените|отменить\s+(?:мо|за|тер)|скасуйте|скасувати\s+(?:мо|за|тер)|rufen\s+sie\s+(?:mich|uns)|rückruf|beschwer|(?:termin|anfrage)\s+(?:absagen|stornier|verschieb)/iu;
async function aiState(state: string) {
  try { await admin.from("razom_cron_cfg").update({ ai_state: state, ai_state_at: new Date().toISOString() }).eq("id", 1); } catch { /* Migration Teil 107 fehlt */ }
}
// Kunde hat den Chat nicht offen → Nachricht zusätzlich per Telegram
async function dmPushClient(uid: string, lang: Lang, text: string): Promise<boolean> {
  if (!BOT) return false;
  const { data: l } = await admin.from("telegram_links").select("telegram_id").eq("user_id", uid).maybeSingle();
  if (!l?.telegram_id) return false;
  const kb = await appKb(DM[lang].open, "chat");
  const r = await tg("sendMessage", { chat_id: l.telegram_id, text: text.slice(0, 4000), disable_web_page_preview: true, ...(kb ? { reply_markup: kb } : {}) });
  if (r.ok) await dmRef(Number(l.telegram_id), r.result?.message_id, uid, null);
  return !!r.ok;
}
// Teil 120: Antwort des Inhabers (Bot oder Administration). Außerhalb der Arbeitszeit steht sie nur in der App, Telegram meldet nur, dass sie da ist.
async function dmOwnerSend(uid: string, text: string, order: string | null, id: string | null) {
  const { data: r, error } = await admin.rpc("razom_dm_owner_msg", { p_client: uid, p_body: text.slice(0, 4000), p_order: order, ...(id ? { p_id: id } : {}) });
  if (error || !r?.ok) return { ok: false, reason: String(error?.message ?? r?.reason ?? "server"), watching: false, pushed: false };
  if (r.duplicate) return { ok: true, reason: "", watching: true, pushed: false };
  const lang = dmLang(r.lang), push = () => dmPushClient(uid, lang, r.open === false ? DM[lang].inapp : "💬 RAZOM: " + text);
  if (r.watching) later(dmIfUnseen(uid, push));   // Teil 123
  return { ok: true, reason: "", watching: r.watching === true, pushed: !r.watching && (await push()) };
}
// Teil 123: „Chat offen“ heißt nur: in den letzten 30 s abgefragt. Hat der Kunde ihn gerade geschlossen, ginge die Meldung verloren –
// deshalb nach 10 s nachsehen, ob die App die Antwort wirklich geholt hat (sie fragt alle 4 s), sonst doch per Telegram melden.
async function dmIfUnseen(uid: string, push: () => Promise<boolean>) {
  const get = async () => (await admin.from("client_chat_threads").select("seen_at,last_owner_at").eq("client_id", uid).maybeSingle()).data;
  const sent = Date.parse(String((await get())?.last_owner_at ?? ""));
  await new Promise((ok) => setTimeout(ok, 10000));
  const seen = Date.parse(String((await get())?.seen_at ?? ""));
  if (!(seen > sent)) await push();
}
// Teil 123: Name und letzte Ziffern der Nummer – gleiche Namen bleiben unterscheidbar
async function dmWho(uid: string): Promise<string> {
  const { data: p } = await admin.from("profiles").select("full_name,company_name,phone").eq("id", uid).maybeSingle();
  const d = String(p?.phone ?? "").replace(/\D/g, "");
  return String(p?.full_name || p?.company_name || "клиент").slice(0, 60) + (d.length > 5 ? " · …" + d.slice(-4) : "");
}
const dmSentTxt = (who: string, r: { watching: boolean; pushed: boolean }) => `✅ Отправлено: ${who}` + (r.watching || r.pushed ? "" : "\nВ Telegram клиенту написать не удалось, он увидит ответ, когда откроет приложение.");
// Teil 123: Inhaber schreibt dem Bot ohne „Ответить“ → nicht raten, sondern fragen, wem die Nachricht gehört.
// Der Text bleibt in seiner eigenen Nachricht (die Frage antwortet darauf), gesendet wird erst mit dem Knopf.
async function dmAskWhom(m: any): Promise<boolean> {
  if (!(await adminByTg(Number(m.from?.id), String(m.from?.username ?? "")))) return false;
  const { data: rows } = await admin.from("client_chat").select("client_id").eq("for_owner", true)
    .gt("created_at", new Date(Date.now() - 7 * 86400000).toISOString()).order("created_at", { ascending: false }).limit(100);
  const ids = [...new Set<string>((rows ?? []).map((x: any) => String(x.client_id)))].slice(0, 6);
  if (!ids.length) return false;
  const kb = await Promise.all(ids.map(async (id) => [{ text: "👤 " + (await dmWho(id)), callback_data: "dm:to:" + id }]));
  await tg("sendMessage", { chat_id: m.chat.id, text: "Кому отправить это сообщение? Пока оно никому не ушло.", reply_to_message_id: m.message_id,
    reply_markup: { inline_keyboard: [...kb, [{ text: "✖️ Никому", callback_data: "dm:to:no" }]] } });
  return true;
}
async function handleDmTo(cq: any) {
  const done = (text = "") => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text, show_alert: true } : {}) });
  if (!cq.message || !(await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? "")))) return done("⛔");
  const chat = Number(cq.message.chat.id), uid = String(cq.data).slice(6), src = cq.message.reply_to_message, text = String(src?.text ?? "").trim();
  const edit = (t: string) => tg("editMessageText", { chat_id: chat, message_id: cq.message.message_id, text: t });
  if (uid === "no") { await done(); return edit("Не отправлено."); }
  if (!UUID_RE.test(uid) || !text) return done("Сообщение удалено или устарело. Напиши его ещё раз.");
  // feste ID je Nachricht: ein Doppeltipp sendet nicht zweimal, ein zweiter Knopf nicht an einen anderen Kunden
  const h = [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`dm:${chat}:${src.message_id}`)))].map((b) => b.toString(16).padStart(2, "0")).join("");
  const id = `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
  const r = await dmOwnerSend(uid, text, null, id);
  if (!r.ok) return done(r.reason === "id" ? "Это сообщение уже отправлено другому клиенту." : "Не отправлено. Попробуй ещё раз.");
  await done(); await dmRef(chat, src.message_id, uid, null); await dmRef(chat, cq.message.message_id, uid, null);
  return edit(dmSentTxt(await dmWho(uid), r));
}
// Hinweis (falls neu) und Antwort der KI speichern. fallback = kein Schlüssel oder Fehler → die App fragt mit festen Fragen weiter
// intake (Teil 106) = Chat „Neue Anfrage“: gezielt nach den Angaben für die Anfrage fragen
async function dmAi(uid: string, lang: Lang, notice: string | null, push: boolean, intake = false) {
  const out: string[] = [];
  if (notice) { const body = dmNotice(lang, notice); await admin.from("client_chat").insert({ client_id: uid, role: "notice", body }); out.push(body); }
  // Teil 106: schon gesendete Anfragen nicht noch einmal vorbereiten – das Gespräch beginnt nach der letzten Anfrage neu
  const day = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { data: arch } = await admin.from("order_requests").select("order_id,created_at").eq("client_id", uid).eq("source", "app_ai").gt("created_at", day).order("created_at", { ascending: false }).limit(1);
  const prev = arch?.[0] ?? null;
  const { data: rows } = await admin.from("client_chat").select("role,body,order_id").eq("client_id", uid).neq("role", "notice")
    .gt("created_at", prev ? String(prev.created_at) : day).order("created_at", { ascending: false }).limit(14);
  const hist = (rows ?? []).reverse(), last = hist[hist.length - 1];
  let res: any = null;
  if (last?.role === "client" && (await rateOk(admin, `ai:user:${uid}`, 40, 3600))) {
    const o = await dmOrder(uid, String(last.order_id ?? ""));
    const po = prev && !o ? await dmOrder(uid, String(prev.order_id)) : null;
    const note = (intake ? "Der Kunde hat „Neue Anfrage“ geöffnet: Sammle freundlich die Angaben für die Anfrage. " : "") + "Der Kunde schreibt im Chat der App. Der Inhaber von RAZOM sieht fertige Anfragen und Nachrichten mit needs_owner=true und meldet sich, sobald er frei ist; versprich keine Uhrzeit dafür."
      + (o ? ` Die letzte Nachricht betrifft eine bereits bestehende Anfrage (${dmOrderLine(o)}). Bereite dafür keine zweite Anfrage vor (create=false): Änderungen und Absagen bestätigt RAZOM persönlich.` : "")
      + (po ? ` Kurz zuvor hat der Kunde bereits eine Anfrage gesendet (${dmOrderLine(po)}). Bereite sie nicht noch einmal vor; Änderungen dazu bestätigt RAZOM persönlich. Nur für einen weiteren Termin gilt create=true.` : "");
    const r: any = await aiChat(admin, { messages: hist.map((x: any) => ({ role: x.role === "client" ? "user" : "assistant", content: x.body })) }, note);
    if (r?.ok && !r.result?.fallback && r.result?.reply) res = r.result;
    if (r?.ok) await aiState(String(r.result?.why ?? "ok"));   // Teil 107
  }
  // Der Inhaber hat inzwischen selbst geantwortet → KI schweigt
  const { data: th } = await admin.from("client_chat_threads").select("ai_kind").eq("client_id", uid).maybeSingle();
  if (res && th?.ai_kind) {
    await admin.from("client_chat").insert({ client_id: uid, role: "ai", body: String(res.reply) });
    if (res.create && res.request) await admin.from("client_chat_threads").update({ draft: res.request, updated_at: new Date().toISOString() }).eq("client_id", uid);
    out.push(DM[lang].ai + ": " + res.reply + (res.create && res.request ? "\n\n" + DM[lang].draft : ""));
  }
  if (push && out.length) await dmPushClient(uid, lang, out.join("\n\n"));
  return { fallback: !res && !!th?.ai_kind, reply: res && th?.ai_kind ? String(res.reply) : "", needsOwner: res?.needsOwner === true };
}
async function dmIncoming(uid: string, p: { id: string; text: string; orderId: string; lang: unknown; intake?: boolean; local?: boolean; urgent?: boolean }, viaBot: boolean) {
  const text = p.text.trim().slice(0, 1000), lang = dmLang(p.lang);
  if (!text) return { ok: false, reason: "empty" };
  if (!UUID_RE.test(p.id)) return { ok: false, reason: "invalid" };
  // Teil 111: gesperrt / Müll / Wiederholung, dazu Grenzen je Minute, Stunde und Tag
  const { data: bad } = await admin.rpc("razom_dm_guard", { p_client: uid, p_body: text });
  if (bad) return { ok: false, reason: String(bad) };
  if (!(await rateOk(admin, `dm:min:${uid}`, 12, 60)) || !(await rateOk(admin, `dm:user:${uid}`, 40, 3600)) || !(await rateOk(admin, `dm:day:${uid}`, 120, 86400))) return { ok: false, reason: "rate" };
  try { const { data: hit } = await admin.rpc("razom_has_diagnosis", { p: text }); if (hit === true) return { ok: false, reason: "diag" }; } catch (_e) { /* Prüfung optional */ }
  const o = await dmOrder(uid, p.orderId);
  const { data: r, error } = await admin.rpc("razom_dm_client_msg", { p_client: uid, p_id: p.id, p_body: text, p_order: o ? String(o.id) : null, p_lang: lang });
  if (error || !r?.ok) { console.error("dmIncoming", error?.message ?? r?.reason); return { ok: false, reason: "server" }; }
  if (r.duplicate) return { ok: true, result: { duplicate: true } };
  // Teil 120: „Dringende Frage“ außerhalb der Arbeitszeit → mit Ton an den Inhaber, der Assistent bleibt still
  if (p.urgent && r.open === false) {
    const { data: u } = await admin.rpc("razom_dm_urgent", { p_client: uid, p_id: p.id });
    if (u === true) { await dmRelay({ id: p.id, client_id: uid, body: text, order_id: o ? String(o.id) : null, urgent: true }, null); return { ok: true, result: { ai: false, urgent: true } }; }
  }
  // Teil 106: „Neue Anfrage“ – der Assistent antwortet sofort, außer der Inhaber schreibt gerade selbst mit dem Kunden
  let intake = false;
  if (p.intake && !o) { const { data: x } = await admin.rpc("razom_dm_intake", { p_client: uid }); intake = x === true; }
  const ai = intake || r.ai === true;
  const row = { id: p.id, client_id: uid, body: text, order_id: o ? String(o.id) : null };
  if (!ai) { await dmRelay(row, null); return { ok: true, result: { ai: false } }; }
  // Teil 107: Der Inhaber bekommt die fertige Anfrage (orderNotify), nicht jede Nachricht. Weitergeleitet wird nur, was er selbst
  // beantworten muss: Nachricht zu einer Anfrage, Wunsch nach einem Menschen oder – im normalen Chat – wenn die KI nicht antworten konnte.
  const own = !!o || WANTS_OWNER.test(text);
  // Teil 108: local = die App beantwortet die Nachricht selbst (feste Fragen, Wissensbasis); false = sie konnte es nicht → Inhaber
  if (intake && !own && p.local !== false) await dmSettled(p.id);   // vor der KI, damit der Cron nicht dazwischenkommt
  const a = await dmAi(uid, lang, intake ? null : r.notice ?? null, viaBot, intake);
  if (own || a.needsOwner || (!a.reply && (intake ? p.local === false : p.local !== true))) await dmRelay(row, "off", a.reply);
  else await dmSettled(p.id);
  return { ok: true, result: { ai: true, fallback: a.fallback } };
}
// Wartezeit vorbei (App: nur eigener Chat; Cron: alle) und nicht zugestellte Nachrichten nachholen
async function dmSweep(uid = "") {
  const { data: due } = await admin.rpc("razom_dm_due", { p_client: uid || null });
  let fallback = false;
  for (const d of due ?? []) {
    const { data: th } = await admin.from("client_chat_threads").select("seen_at").eq("client_id", d.client_id).maybeSingle();
    const watching = !!th?.seen_at && Date.now() - new Date(th.seen_at).getTime() < 30000;
    const a = await dmAi(String(d.client_id), dmLang(d.lang), String(d.kind), !watching); fallback = a.fallback;
  }
  if (!uid) {
    const { data: open } = await admin.from("client_chat").select("id,client_id,body,order_id,urgent").eq("role", "client").is("relayed_at", null)
      .lt("created_at", new Date(Date.now() - 60000).toISOString()).gt("created_at", new Date(Date.now() - 86400000).toISOString()).order("created_at").limit(20);
    for (const row of open ?? []) await dmRelay(row, null);
  }
  return { taken: (due ?? []).length, fallback };
}
async function dmRefOf(m: any) {
  const rep = m.reply_to_message?.message_id;
  if (!rep) return null;
  const { data } = await admin.from("client_chat_refs").select("client_id,order_id").eq("tg_chat", Number(m.chat.id)).eq("tg_msg", Number(rep)).maybeSingle();
  return data ?? null;
}
// Antwort auf eine weitergeleitete Nachricht: Inhaber → Kunde bzw. Kunde (im Bot) → Inhaber
async function handleDmReply(m: any): Promise<boolean> {
  const ref = await dmRefOf(m);
  if (!ref) return false;
  const say = (text: string) => tg("sendMessage", { chat_id: m.chat.id, text, reply_to_message_id: m.message_id });
  const uid = String(ref.client_id);
  if (!(await adminByTg(Number(m.from?.id), String(m.from?.username ?? "")))) {
    const { data: l } = await admin.from("telegram_links").select("user_id").eq("telegram_id", Number(m.from?.id)).maybeSingle();
    if (String(l?.user_id ?? "") !== uid || typeof m.text !== "string") return false;
    return await dmFromBot(m, uid);
  }
  const text = String(m.text ?? "").trim();
  if (!text) { await say("⚠️ В чат приложения пока можно отправить только текст. Клиент это не получил."); return true; }
  const r = await dmOwnerSend(uid, text, ref.order_id ?? null, null);
  if (!r.ok) { await say("⚠️ Не отправлено. Попробуй ещё раз: " + r.reason.slice(0, 150)); return true; }
  await dmRef(Number(m.chat.id), m.message_id, uid, ref.order_id ?? null);
  const ok = await say(dmSentTxt(await dmWho(uid), r));   // Teil 123: immer sagen, bei wem die Antwort angekommen ist
  if (ok.ok) await dmRef(Number(m.chat.id), ok.result?.message_id, uid, ref.order_id ?? null);
  return true;
}
async function dmFromBot(m: any, uid: string): Promise<boolean> {
  const lang = langOf(m.from?.language_code);
  const r: any = await dmIncoming(uid, { id: crypto.randomUUID(), text: String(m.text ?? ""), orderId: "", lang }, true);
  if (!r.ok && r.reason === "diag") await tg("sendMessage", { chat_id: m.chat.id, text: AIB[lang].diag });
  return r.ok || ["diag", "blocked", "junk", "repeat", "rate"].includes(String(r.reason));   // Teil 111: Abgewiesenes auch nicht an die KI geben
}
// Kunde schreibt dem Bot ohne „Antworten“, während der Inhaber gerade mit ihm spricht → gleicher Chat, nicht die KI
async function dmActiveClient(m: any): Promise<string> {
  const { data: l } = await admin.from("telegram_links").select("user_id").eq("telegram_id", Number(m.from?.id)).maybeSingle();
  if (!l?.user_id) return "";
  const { data: th } = await admin.from("client_chat_threads").select("last_owner_at").eq("client_id", l.user_id).maybeSingle();
  return th?.last_owner_at && Date.now() - new Date(th.last_owner_at).getTime() < 12 * 3600 * 1000 ? String(l.user_id) : "";
}
async function handleDmButton(cq: any) {
  const done = (text = "") => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text, show_alert: true } : {}) });
  if (!cq.message || !(await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? "")))) return done("⛔");
  const { data: ref } = await admin.from("client_chat_refs").select("client_id,order_id").eq("tg_chat", Number(cq.message.chat.id)).eq("tg_msg", Number(cq.message.message_id)).maybeSingle();
  if (!ref) return done("Сообщение устарело.");
  const who = await dmWho(String(ref.client_id));
  const q = await tg("sendMessage", { chat_id: cq.message.chat.id, text: `✍️ Ответ для: ${who}`, reply_to_message_id: cq.message.message_id, reply_markup: { force_reply: true, input_field_placeholder: ("Ответ для: " + who).slice(0, 64) } });
  if (q.ok) await dmRef(Number(cq.message.chat.id), q.result?.message_id, String(ref.client_id), ref.order_id ?? null);
  return done();
}

// ---------- Teil 111: „🚫 Заблокировать“ an neuer Anfrage und Chat-Nachricht (nur Admin, mit Rückfrage) ----------
//   sb:ask|on|off:o:<Anfrage> bzw. :c:<Kunde>; sb:no = Rückfrage schließen
async function handleSpamButton(cq: any) {
  const [, act, kind, id] = String(cq.data ?? "").split(":"), chat = cq.message?.chat?.id;
  const done = (text = "") => tg("answerCallbackQuery", { callback_query_id: cq.id, ...(text ? { text: text.slice(0, 190), show_alert: true } : {}) });
  if (!chat || !(await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? "")))) return done("Только для администратора");
  if (act === "no") { await done(); return tg("deleteMessage", { chat_id: chat, message_id: cq.message.message_id }); }
  if (!UUID36.test(id ?? "")) return done();
  const { data: r, error } = await admin.rpc("razom_spam_block", { ...(kind === "c" ? { p_client: id } : { p_order: id }), p_on: act === "ask" ? null : act === "on" });
  if (error || !r?.ok) return done(r?.reason === "admin_profile" ? "Это аккаунт администратора, его нельзя заблокировать." : r?.reason === "not_found" ? "Клиент или заявка не найдены." : "Не получилось, попробуй ещё раз.");
  await done();
  const who = String(r.name || "клиент"), ref = `${kind === "c" ? "c" : "o"}:${id}`, free = { inline_keyboard: [[{ text: "↩️ Разблокировать", callback_data: "sb:off:" + ref }]] };
  if (act === "ask") return tg("sendMessage", { chat_id: chat, reply_to_message_id: cq.message.message_id,
    text: r.blocked ? `🚫 ${who}: уже в блокировке.` : `Заблокировать: ${who}?\nНовые заявки и сообщения больше не придут, неподтверждённые заявки отменятся.`,
    reply_markup: r.blocked ? free : { inline_keyboard: [[{ text: "🚫 Да, заблокировать", callback_data: "sb:on:" + ref }, { text: "Нет", callback_data: "sb:no" }]] } });
  return tg("editMessageText", { chat_id: chat, message_id: cq.message.message_id,
    text: act === "on" ? `🚫 ${who}: в блокировке.${r.cancelled ? ` Отменено заявок: ${r.cancelled}.` : ""}` : `✅ ${who}: блокировка снята. Отменённые заявки не восстанавливаются.`, ...(act === "on" ? { reply_markup: free } : {}) });
}

async function handleGroupUpdate(u: any) {
  if (u?.callback_query && String(u.callback_query.data ?? "").startsWith("gtake:")) { await handleTake(u.callback_query); return true; }
  if (u?.callback_query && /^pcr:(ok|no):/.test(String(u.callback_query.data ?? ""))) { await handlePcrButton(u.callback_query); return true; }   // Teil 66
  if (u?.callback_query && String(u.callback_query.data ?? "").startsWith("gfwd:")) { await handleFwdButton(u.callback_query); return true; }   // Teil 68
  if (u?.callback_query && /^cdr:(ok|no):/.test(String(u.callback_query.data ?? ""))) { await handleCdrButton(u.callback_query); return true; }   // Teil 87
  const m = u?.message;
  if (!m || (m.chat?.type !== "group" && m.chat?.type !== "supergroup")) return false;
  if (m.migrate_to_chat_id) { await chatMoved(String(m.chat.id), String(m.migrate_to_chat_id)); return true; }   // Teil 135
  const cmd = String(m.text ?? "").trim().toLowerCase();
  if (/^\/chatid(@\w+)?$/.test(cmd)) { await tg("sendMessage", { chat_id: m.chat.id, text: `ID dieser Gruppe: ${m.chat.id}` }); return true; }
  const cfg = await groupCfg();
  if (sameChat(cfg.news, m.chat)) await handleNewsMessage(m, cfg);
  return true;
}

// ---------- Teil 79: Anmeldung in der installierten App (t.me/<bot>?start=wl_<id>) ----------
const WL: Record<Lang, Record<string, string>> = {
  ru: { okApp: "✅ Вход подтверждён. Закройте Telegram и откройте RAZOM через значок на главном экране – приложение войдёт само. В следующий раз Telegram уже не нужен.", pick: "🔐 Вход в RAZOM на устройстве: {dev}\nЗапрос создан в {time}.\n\nНажмите число, которое сейчас показано в приложении RAZOM.\nЕсли вы сами не нажимали «Войти через Telegram» или вам прислали эту ссылку – нажмите «Нет». Никогда не входите по чужой ссылке.", wrong: "⛔ Неверное число. Вход отменён, никто не получил доступ. Если вы входили сами – начните вход в приложении заново.", ask: "🔐 Вход в RAZOM на устройстве: {dev}\nЗапрос создан в {time}. Это вы?\n\nЕсли вы не нажимали «Войти через Telegram» – нажмите «Нет».", yes: "✅ Да, войти", no: "❌ Нет", ok: "✅ Вход подтверждён. Вернитесь в приложение RAZOM – оно откроется автоматически.", back: "📱 Вернуться в RAZOM", denied: "Вход отклонён. Никто не получил доступ.", gone: "Запрос на вход устарел (5 минут). Нажмите «Войти через Telegram» в приложении ещё раз.", none: "Этот Telegram ещё не связан с аккаунтом RAZOM. Откройте RAZOM здесь в Telegram (кнопка ниже) и войдите один раз – затем повторите вход в приложении." },
  uk: { okApp: "✅ Вхід підтверджено. Закрийте Telegram і відкрийте RAZOM через значок на головному екрані – застосунок увійде сам. Наступного разу Telegram уже не потрібен.", pick: "🔐 Вхід у RAZOM на пристрої: {dev}\nЗапит створено о {time}.\n\nНатисніть число, яке зараз показано в застосунку RAZOM.\nЯкщо ви самі не натискали «Увійти через Telegram» або вам надіслали це посилання – натисніть «Ні». Ніколи не входьте за чужим посиланням.", wrong: "⛔ Неправильне число. Вхід скасовано, ніхто не отримав доступу. Якщо ви входили самі – почніть вхід у застосунку знову.", ask: "🔐 Вхід у RAZOM на пристрої: {dev}\nЗапит створено о {time}. Це ви?\n\nЯкщо ви не натискали «Увійти через Telegram» – натисніть «Ні».", yes: "✅ Так, увійти", no: "❌ Ні", ok: "✅ Вхід підтверджено. Поверніться в застосунок RAZOM – він відкриється автоматично.", back: "📱 Повернутися в RAZOM", denied: "Вхід відхилено. Ніхто не отримав доступу.", gone: "Запит на вхід застарів (5 хвилин). Натисніть «Увійти через Telegram» у застосунку ще раз.", none: "Цей Telegram ще не пов’язаний з акаунтом RAZOM. Відкрийте RAZOM тут у Telegram (кнопка нижче) й увійдіть один раз – потім повторіть вхід у застосунку." },
  de: { okApp: "✅ Anmeldung bestätigt. Schließen Sie Telegram und öffnen Sie RAZOM über das Symbol auf Ihrem Startbildschirm – die App meldet sich selbst an. Beim nächsten Mal brauchen Sie Telegram nicht mehr.", pick: "🔐 Anmeldung bei RAZOM auf dem Gerät: {dev}\nAnfrage von {time} Uhr.\n\nTippen Sie auf die Zahl, die jetzt in der RAZOM-App angezeigt wird.\nWenn Sie nicht selbst „Mit Telegram anmelden“ getippt haben oder Ihnen jemand diesen Link geschickt hat – tippen Sie auf „Nein“. Melden Sie sich nie über fremde Links an.", wrong: "⛔ Falsche Zahl. Die Anmeldung wurde abgebrochen, niemand hat Zugriff erhalten. Wenn Sie sich selbst anmelden wollten, starten Sie die Anmeldung in der App neu.", ask: "🔐 Anmeldung bei RAZOM auf dem Gerät: {dev}\nAnfrage von {time} Uhr. Sind Sie das?\n\nWenn Sie nicht „Mit Telegram anmelden“ getippt haben, tippen Sie auf „Nein“.", yes: "✅ Ja, anmelden", no: "❌ Nein", ok: "✅ Anmeldung bestätigt. Kehren Sie zur RAZOM-App zurück – sie meldet sich automatisch an.", back: "📱 Zurück zu RAZOM", denied: "Anmeldung abgelehnt. Niemand hat Zugriff erhalten.", gone: "Die Anmeldeanfrage ist abgelaufen (5 Minuten). Bitte in der App erneut „Mit Telegram anmelden“ tippen.", none: "Dieses Telegram ist noch nicht mit einem RAZOM-Konto verknüpft. Öffnen Sie RAZOM hier in Telegram (Knopf unten) und melden Sie sich einmal an – danach die Anmeldung in der App wiederholen." },
};
const WL_RE = /^wl_([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i;
const berlinTime = (iso: string) => new Date(iso).toLocaleTimeString("de-DE", { timeZone: "Europe/Berlin", hour: "2-digit", minute: "2-digit" });
async function wlLoad(id: string) {
  const { data: r } = await admin.from("tg_web_logins").select("*").eq("id", id).maybeSingle();
  return r && r.status === "pending" && new Date(r.expires_at).getTime() > Date.now() ? r : null;
}
async function wlStart(m: any, id: string) {
  const W = WL[langOf(m.from?.language_code)];
  const r = await wlLoad(id);
  if (!r) { await tg("sendMessage", { chat_id: m.chat.id, text: W.gone }); return; }
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", m.from.id).maybeSingle();
  if (!link?.user_id) { const kb = await appKb("📱 RAZOM", (r as any).role === "translator" ? "r_translator" : "kabinett"); await tg("sendMessage", { chat_id: m.chat.id, text: W.none, ...(kb ? { reply_markup: kb } : {}) }); return; }
  const code = Number(r.code ?? 0);
  if (code >= 10 && code <= 99) {
    // Teil 90: Zahlenabgleich – richtige Zahl + zwei andere, gemischt; nur wer die App vor sich hat, kennt die richtige
    const opts = wlOptions(code);
    await tg("sendMessage", { chat_id: m.chat.id, text: W.pick.replace("{dev}", String(r.device || "–")).replace("{time}", berlinTime(r.created_at)),
      reply_markup: { inline_keyboard: [opts.map((n) => ({ text: String(n), callback_data: `wl:ok:${id}:${n}` })), [{ text: W.no, callback_data: "wl:no:" + id }]] } });
    return;
  }
  await tg("sendMessage", { chat_id: m.chat.id, text: W.ask.replace("{dev}", String(r.device || "–")).replace("{time}", berlinTime(r.created_at)),
    reply_markup: { inline_keyboard: [[{ text: W.yes, callback_data: "wl:ok:" + id }, { text: W.no, callback_data: "wl:no:" + id }]] } });
}
function wlOptions(code: number): number[] {
  const set = new Set<number>([code]);
  while (set.size < 3) set.add(10 + (crypto.getRandomValues(new Uint32Array(1))[0] % 90));
  const a = [...set];
  for (let i = a.length - 1; i > 0; i--) { const j = crypto.getRandomValues(new Uint32Array(1))[0] % (i + 1); [a[i], a[j]] = [a[j], a[i]]; }
  return a;
}
async function wlDecide(cq: any) {
  const [, act, id, pick] = String(cq.data ?? "").split(":");
  const W = WL[langOf(cq.from?.language_code)];
  const done = async (text: string, kb?: unknown) => {
    await tg("answerCallbackQuery", { callback_query_id: cq.id });
    if (cq.message) await tg("editMessageText", { chat_id: cq.message.chat.id, message_id: cq.message.message_id, text, ...(kb ? { reply_markup: kb } : {}) });
  };
  if (!/^[0-9a-f-]{36}$/i.test(id ?? "")) return done(W.gone);
  const r = await wlLoad(id);
  if (!r) return done(W.gone);
  if (act === "no") { await admin.from("tg_web_logins").update({ status: "denied", decided_at: new Date().toISOString(), telegram_id: cq.from.id }).eq("id", id).eq("status", "pending"); return done(W.denied); }
  // Teil 90: Zahlenabgleich – bei falscher Zahl wird die Anfrage sofort verworfen (kein zweiter Versuch)
  const want = Number(r.code ?? 0);
  if (want >= 10 && want <= 99 && Number(pick) !== want) {
    await admin.from("tg_web_logins").update({ status: "denied", decided_at: new Date().toISOString(), telegram_id: cq.from.id, tries: 1 }).eq("id", id).eq("status", "pending");
    await securityLog(admin, null, "web_login_code_wrong", "warn", { fn: "telegram-bot", telegram_id: cq.from.id, device: String(r.device || "") });
    return done(W.wrong);
  }
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", cq.from.id).maybeSingle();
  if (!link?.user_id) return done(W.none);
  const { data: u } = await admin.auth.admin.getUserById(link.user_id);
  const email = u?.user?.email;
  if (!email || u?.user?.banned_until) return done(W.denied);
  const { data: gl, error: ge } = await admin.auth.admin.generateLink({ type: "magiclink", email });
  const tokenHash = gl?.properties?.hashed_token;
  if (ge || !tokenHash) return done(W.gone);
  const now = new Date().toISOString();
  const { data: upd } = await admin.from("tg_web_logins").update({ status: "ready", token_hash: tokenHash, user_id: link.user_id, telegram_id: cq.from.id, decided_at: now }).eq("id", id).eq("status", "pending").select("id");
  if (!upd?.length) return done(W.gone);
  await admin.from("telegram_links").update({ last_login_at: now }).eq("user_id", link.user_id);
  // Teil 97: installierte App auf dem iPhone – ein Link aus Telegram öffnet Safari (eigener Speicher, nicht angemeldet),
  // deshalb kein Knopf, sondern der Hinweis, das Symbol auf dem Startbildschirm zu öffnen
  if (/iPhone/.test(String(r.device ?? "")) && /\bApp\b/.test(String(r.device ?? ""))) return done(W.okApp);
  const back = httpsUrl(Deno.env.get("WEB_LOGIN_URL")) || APP_URL;   // installierte App (PWA)
  return done(W.ok, back ? { inline_keyboard: [[{ text: W.back, url: withParam(back, "tgweb", id) }]] } : undefined);
}

async function handleUpdate(u: any) {
  // Teil 79: Schutz vor Spam – je Telegram-Nutzer höchstens 30 Nachrichten/Knöpfe pro Minute
  const fromId = u?.message?.from?.id ?? u?.callback_query?.from?.id;
  if (fromId && !(await rateOk(admin, `bot:tg:${fromId}`, 30, 60))) return;
  if (u?.callback_query && /^wl:(ok|no):/.test(String(u.callback_query.data ?? ""))) { await wlDecide(u.callback_query); return; }   // Teil 79
  if (u?.callback_query && /^ai:(ok|no)$/.test(String(u.callback_query.data ?? ""))) { await aiBotDecide(u.callback_query); return; }   // Teil 81
  if (u?.callback_query && /^fb:/.test(String(u.callback_query.data ?? ""))) { await handleFeedbackButton(u.callback_query); return; }   // Teil 95
  if (u?.business_connection) { await handleBizConnection(u.business_connection); return; }   // Teil 96
  if (u?.business_message) { await handleBizMessage(u.business_message); return; }   // Teil 96
  if (u?.callback_query && /^bz:/.test(String(u.callback_query.data ?? ""))) { await handleBizButton(u.callback_query); return; }   // Teil 96
  if (u?.callback_query && String(u.callback_query.data ?? "") === "dm:re") { await handleDmButton(u.callback_query); return; }   // Teil 101
  if (u?.callback_query && /^dm:to:/.test(String(u.callback_query.data ?? ""))) { await handleDmTo(u.callback_query); return; }   // Teil 123
  if (u?.callback_query && /^sb:(?:no$|(?:ask|on|off):)/.test(String(u.callback_query.data ?? ""))) { await handleSpamButton(u.callback_query); return; }   // Teil 111
  if (u?.callback_query && /^ho:(new|take|ok|no):/.test(String(u.callback_query.data ?? ""))) { await handleHoButton(u.callback_query); return; }   // Teil 103
  if (u?.callback_query && /^wr:(ok|team):/.test(String(u.callback_query.data ?? ""))) { await handleWebButton(u.callback_query); return; }   // Teil 133
  if (u?.callback_query && /^ti:[A-Za-z0-9-]{1,40}:\d{9,11}$/.test(String(u.callback_query.data ?? ""))) { await handleTimeButton(u.callback_query); return; }   // Teil 195
  if (u?.callback_query && /^po:(?:no|sure|keep):/.test(String(u.callback_query.data ?? ""))) { await handlePriceButton(u.callback_query); return; }   // Teil 156
  if (u?.callback_query && /^pp:(?:no|yes|keep):/.test(String(u.callback_query.data ?? ""))) { await handlePrepayButton(u.callback_query); return; }   // Teil 149
  if (await handleGroupUpdate(u)) return;
  const m = u?.message;
  if (m && m.chat?.type === "private" && m.contact) { await handleContact(m); return; }   // Teil 66
  if (m && m.chat?.type === "private" && m.reply_to_message && (m.document || m.photo) && (await handleCdrFile(m))) return;   // Teil 87: PDF für den Kunden
  if (m && m.chat?.type === "private" && m.reply_to_message && (await handleDmReply(m))) return;   // Teil 101: Antwort im Kundenchat der App
  if (!m || m.chat?.type !== "private" || typeof m.text !== "string") return;
  if (m.reply_to_message && (await handleBizEditReply(m))) return;   // Teil 96: eigener Text des Inhabers
  if (m.reply_to_message && (await handleFeedbackReply(m))) return;   // Teil 95: Kommentar zur Bewertung
  const L = TXT[langOf(m.from?.language_code)];
  const [cmd0, arg0] = m.text.trim().split(/\s+/, 2);
  const cmd = cmd0.toLowerCase().replace(/@.*$/, "");
  // Deep-Link t.me/<bot>?start=<param>: nur harmlose Zeichen weitergeben (Einladungscode oder Bereich)
  const arg = /^[A-Za-z0-9_-]{1,64}$/.test(arg0 ?? "") ? arg0 : "";
  const wl = cmd === "/start" && m.from?.id ? WL_RE.exec(arg) : null;
  if (wl) { await wlStart(m, wl[1].toLowerCase()); return; }   // Teil 79: Anmeldung in der installierten App
  const job = cmd === "/start" && m.from?.id ? HO_RE.exec(arg) : null;
  if (job) { await hoStart(m, job[1].toLowerCase()); return; }   // Teil 103: Auftrag von RAZOM übernehmen
  if (!cmd.startsWith("/") && (await dmAskWhom(m))) return;   // Teil 123: Inhaber ohne „Ответить“
  if (!cmd.startsWith("/")) { const uid = await dmActiveClient(m); if (uid && (await dmFromBot(m, uid))) return; }   // Teil 101
  if (!cmd.startsWith("/") && (await aiBotText(m))) return;   // Teil 81: normale Nachricht → KI-Assistent (ohne Schlüssel: wie bisher)
  const gift = cmd === "/start" ? GIFT_RE.exec(arg) : null, gf = gift ? await giftHello(gift[1], langOf(m.from?.language_code)) : null;   // Teil 122: Geschenk-Link
  const kb = gf?.ok ? await appKb(gf.btn, arg) : await keyboard(L, gift ? "" : arg);
  const text = gf ? gf.text : cmd === "/hilfe" || cmd === "/help" ? L.help : cmd === "/start" || cmd === "/anfrage" ? L.hello : L.other;
  await tg("sendMessage", { chat_id: m.chat.id, text: kb ? text : text + "\n\n" + L.nourl, ...(kb ? { reply_markup: kb } : {}), disable_web_page_preview: true });
  if (cmd === "/start" && m.from?.id) {   // Teil 66: noch nicht verknüpft → Nummer teilen anbieten
    const { data: had } = await admin.from("telegram_links").select("user_id").eq("telegram_id", m.from.id).maybeSingle();
    if (!had) { const P = PH[langOf(m.from?.language_code)]; await tg("sendMessage", { chat_id: m.chat.id, text: P.ask, reply_markup: { keyboard: [[{ text: P.btn, request_contact: true }]], resize_keyboard: true, one_time_keyboard: true } }); }
  }
}

// ---------- Teil 81: „Schreiben, wie gewohnt“ – KI-Assistent im privaten Chat des Bots ----------
// Normale Nachrichten (kein /Befehl) beantwortet der KI-Assistent (aiChat, Claude API). Kann er eine Anfrage vorbereiten,
// zeigt der Bot sie mit „✅ Anfrage senden“ / „✏ Ändern“. Erst nach dem Knopf wird angelegt:
// - Telegram mit Konto verknüpft → echter Auftrag (orders, Leistung/Preis legt der Admin fest) + Admin-Meldung (orderNotify);
// - ohne Konto → Meldung an die Admins mit Telefonnummer (geteilt über den Knopf) und @Name.
// Gesprächsverlauf: public.bot_ai_chats (nur service_role, nach 24 h gelöscht). Ohne ANTHROPIC_API_KEY bleibt alles wie bisher.
const AIB: Record<Lang, Record<string, string>> = {
  ru: {
    diag: "Пожалуйста, не пишите диагнозы и данные о здоровье. Достаточно написать «приём у врача» и специализацию.",
    send: "✅ Отправить заявку", edit: "✏ Изменить", head: "📝 Ваша заявка:", when: "📅", asap: "как можно скорее", place: "📍",
    sent: "✅ Заявка отправлена! RAZOM свяжется с вами и подтвердит время и цену. Заявку видно в приложении во вкладке «Заявки».",
    guest: "✅ Спасибо! Заявка передана в RAZOM. Мы свяжемся с вами по телефону или здесь, в Telegram.",
    phone: "Чтобы мы могли с вами связаться, поделитесь, пожалуйста, номером телефона (кнопка ниже). После этого заявка уйдёт автоматически.",
    again: "Хорошо. Напишите, что нужно изменить.", gone: "Черновик заявки устарел. Напишите, пожалуйста, ещё раз, что вам нужно.",
  },
  uk: {
    diag: "Будь ласка, не пишіть діагнози та дані про здоров’я. Достатньо написати «прийом у лікаря» і спеціалізацію.",
    send: "✅ Надіслати заявку", edit: "✏ Змінити", head: "📝 Ваша заявка:", when: "📅", asap: "якнайшвидше", place: "📍",
    sent: "✅ Заявку надіслано! RAZOM зв’яжеться з вами й підтвердить час і ціну. Заявку видно в застосунку у вкладці «Заявки».",
    guest: "✅ Дякуємо! Заявку передано в RAZOM. Ми зв’яжемося з вами телефоном або тут, у Telegram.",
    phone: "Щоб ми могли з вами зв’язатися, поділіться, будь ласка, номером телефону (кнопка нижче). Після цього заявка піде автоматично.",
    again: "Добре. Напишіть, що потрібно змінити.", gone: "Чернетка заявки застаріла. Напишіть, будь ласка, ще раз, що вам потрібно.",
  },
  de: {
    diag: "Bitte schreiben Sie keine Diagnosen oder Gesundheitsangaben. „Arzttermin“ und die Fachrichtung genügen.",
    send: "✅ Anfrage senden", edit: "✏ Ändern", head: "📝 Ihre Anfrage:", when: "📅", asap: "so bald wie möglich", place: "📍",
    sent: "✅ Anfrage gesendet! RAZOM meldet sich und bestätigt Uhrzeit und Preis. Sie sehen die Anfrage in der App unter „Anfragen“.",
    guest: "✅ Danke! Ihre Anfrage ist bei RAZOM. Wir melden uns telefonisch oder hier in Telegram.",
    phone: "Damit wir Sie erreichen können, teilen Sie bitte Ihre Telefonnummer (Knopf unten). Danach wird die Anfrage automatisch gesendet.",
    again: "Gut. Schreiben Sie bitte, was geändert werden soll.", gone: "Der Entwurf ist abgelaufen. Bitte schreiben Sie noch einmal, was Sie brauchen.",
  },
};
type AiDraft = { date: string; time: string; place: string; address: string; language: string; summary: string; comment?: string };
const deD = (iso: string) => (/^\d{4}-\d{2}-\d{2}$/.test(iso) ? iso.split("-").reverse().join(".") : "");

async function aiBotText(m: any): Promise<boolean> {
  if (!Deno.env.get("ANTHROPIC_API_KEY") || !m.from?.id) return false;
  const tid = Number(m.from.id), lang = langOf(m.from?.language_code), A = AIB[lang];
  const txt = String(m.text ?? "").trim().slice(0, 1000);
  if (txt.length < 2) return false;
  if (!(await rateOk(admin, `ai:tg:${tid}`, 40, 3600))) return false;
  try { const { data: hit } = await admin.rpc("razom_has_diagnosis", { p: txt }); if (hit === true) { await tg("sendMessage", { chat_id: m.chat.id, text: A.diag }); return true; } } catch (_e) { /* Prüfung optional */ }
  const { data: st } = await admin.from("bot_ai_chats").select("*").eq("telegram_id", tid).maybeSingle();
  const fresh = st && Date.now() - new Date(st.updated_at).getTime() < 6 * 3600 * 1000;
  const msgs = (fresh && Array.isArray(st.messages) ? st.messages : []).concat([{ role: "user", content: txt }]).slice(-14);
  await tg("sendChatAction", { chat_id: m.chat.id, action: "typing" });
  const r: any = await aiChat(admin, { messages: msgs });
  if (!r?.ok || r.result?.fallback) return false;
  const res = r.result;
  msgs.push({ role: "assistant", content: res.reply || "…" });
  const draft = res.create ? res.request : (fresh ? st.draft : null);
  await admin.from("bot_ai_chats").upsert({ telegram_id: tid, messages: msgs.slice(-14), draft, pending: false, updated_at: new Date().toISOString() }, { onConflict: "telegram_id" });
  if (Math.random() < 0.05) later(admin.from("bot_ai_chats").delete().lt("updated_at", new Date(Date.now() - 86400000).toISOString()).then(() => {}));
  if (res.reply) await tg("sendMessage", { chat_id: m.chat.id, text: res.reply, disable_web_page_preview: true });
  if (res.create && res.request) {
    await tg("sendMessage", { chat_id: m.chat.id, text: aiDraftText(res.request, A), reply_markup: { inline_keyboard: [[{ text: A.send, callback_data: "ai:ok" }, { text: A.edit, callback_data: "ai:no" }]] } });
  }
  return true;
}
function aiDraftText(d: AiDraft, A: Record<string, string>) {
  return [A.head, `${A.when} ${d.date ? deD(d.date) + (d.time ? " · " + d.time : "") : A.asap}`, d.place || d.address ? `${A.place} ${[d.place, d.address].filter(Boolean).join(", ")}` : "", d.summary, d.comment ? "✏️ " + d.comment : ""].filter(Boolean).join("\n");
}

async function aiBotDecide(cq: any) {
  const tid = Number(cq.from?.id), lang = langOf(cq.from?.language_code), A = AIB[lang];
  await tg("answerCallbackQuery", { callback_query_id: cq.id });
  const chat = cq.message?.chat?.id ?? tid;
  const drop = async () => { if (cq.message) await tg("editMessageReplyMarkup", { chat_id: cq.message.chat.id, message_id: cq.message.message_id, reply_markup: { inline_keyboard: [] } }); };
  const { data: st } = await admin.from("bot_ai_chats").select("*").eq("telegram_id", tid).maybeSingle();
  const d = st?.draft as AiDraft | null;
  if (!d || !d.summary) { await drop(); await tg("sendMessage", { chat_id: chat, text: A.gone }); return; }
  if (String(cq.data) === "ai:no") { await drop(); await tg("sendMessage", { chat_id: chat, text: A.again }); return; }
  await drop();
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tid).maybeSingle();
  if (link?.user_id && (await aiBotOrder(String(link.user_id), d, lang))) {
    await admin.from("bot_ai_chats").update({ draft: null, pending: false, messages: [], updated_at: new Date().toISOString() }).eq("telegram_id", tid);
    await tg("sendMessage", { chat_id: chat, text: A.sent });
    return;
  }
  const { data: pv } = await admin.from("telegram_phone_verifications").select("phone").eq("telegram_id", tid).maybeSingle();
  if (!pv?.phone) {
    await admin.from("bot_ai_chats").update({ pending: true, updated_at: new Date().toISOString() }).eq("telegram_id", tid);
    const P = PH[lang];
    await tg("sendMessage", { chat_id: chat, text: A.phone, reply_markup: { keyboard: [[{ text: P.btn, request_contact: true }]], resize_keyboard: true, one_time_keyboard: true } });
    return;
  }
  await aiBotGuest(cq.from, String(pv.phone), d);
  await admin.from("bot_ai_chats").update({ draft: null, pending: false, messages: [], updated_at: new Date().toISOString() }).eq("telegram_id", tid);
  await tg("sendMessage", { chat_id: chat, text: A.guest });
}

async function aiBotAfterContact(m: any) {
  const tid = Number(m.from?.id); if (!tid) return;
  const { data: st } = await admin.from("bot_ai_chats").select("*").eq("telegram_id", tid).maybeSingle();
  if (!st?.pending || !st?.draft?.summary) return;
  const lang = langOf(m.from?.language_code);
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tid).maybeSingle();
  const ok = link?.user_id ? await aiBotOrder(String(link.user_id), st.draft, lang) : false;
  if (!ok) {
    const { data: pv } = await admin.from("telegram_phone_verifications").select("phone").eq("telegram_id", tid).maybeSingle();
    await aiBotGuest(m.from, String(pv?.phone ?? ""), st.draft);
  }
  await admin.from("bot_ai_chats").update({ draft: null, pending: false, messages: [], updated_at: new Date().toISOString() }).eq("telegram_id", tid);
  await tg("sendMessage", { chat_id: m.chat.id, text: ok ? AIB[lang].sent : AIB[lang].guest });
}

async function aiBotOrder(uid: string, d: AiDraft, lang: Lang): Promise<boolean> {
  try {
    const { data: p } = await admin.from("profiles").select("full_name,phone,role").eq("id", uid).maybeSingle();
    if (p?.role && p.role !== "client") return false;
    const today = new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Berlin" }).format(new Date());
    const id = crypto.randomUUID(), now = new Date().toISOString();
    const descr = [d.place, d.date ? "" : AIB[lang].asap, d.summary].filter(Boolean).join(" · ").slice(0, 1000) + (d.comment ? "\n✏️ " + d.comment : "");
    const row = {
      id, created_at: now, client_id: uid, client_name: String(p?.full_name || "Telegram"), status: "offen", service_type: "oral_onsite",
      language: d.language || (lang === "uk" ? "Ukrainisch" : "Russisch"), order_date: d.date || today, event_time: d.time || null,
      event_address: d.address || d.place || "Nach Absprache (persönlich)", description: descr, contact_phone: String(p?.phone ?? ""),
      estimate_breakdown: { src: "l67", pending: true, place: d.place, via: "bot_ai", at: now, total: null, items: [], ...(d.comment ? { comment: d.comment } : {}) },
    };
    const { error } = await admin.from("orders").insert(row);
    if (error) { console.error("aiBotOrder", error.message); return false; }
    await orderNotify(uid, "client", id);
    return true;
  } catch (e) { console.error("aiBotOrder", e); return false; }
}

async function aiBotGuest(from: any, phone: string, d: AiDraft) {
  const who = [String(from?.first_name ?? ""), String(from?.last_name ?? "")].join(" ").trim() || "Telegram";
  const text = ["🤖 Заявка из чата бота (без аккаунта в приложении)", `👤 ${who}${from?.username ? " (@" + from.username + ")" : ""}${phone ? " · " + phone : ""}`,
    `📅 ${d.date ? deD(d.date) + (d.time ? " · " + d.time : "") : "как можно скорее"}`, d.place || d.address ? `📍 ${[d.place, d.address].filter(Boolean).join(", ")}` : "",
    d.language ? `🗣 ${d.language}` : "", `📝 ${d.summary}`, d.comment ? `✏️ ${d.comment}` : ""].filter(Boolean).join("\n");
  const kb = from?.id ? { inline_keyboard: [[{ text: "💬 Написать клиенту", url: `tg://user?id=${Number(from.id)}` }]] } : undefined;
  for (const chat of await adminChats()) await tg("sendMessage", { chat_id: chat, text, ...(kb ? { reply_markup: kb } : {}) });
}

// ---------- Teil 66: Telefonnummer teilen, Änderungsanträge, Gutschein-Geschenk ----------
const PH: Record<Lang, Record<string, string>> = {
  ru: { ask: "Чтобы мы узнали вас (тариф, бонусы, купоны), нажмите кнопку ниже и поделитесь номером телефона. E-mail не нужен.", btn: "📱 Поделиться номером телефона",
        ok: "✅ Номер подтверждён. Откройте RAZOM – вход выполнится автоматически.", known: "✅ Номер подтверждён – мы нашли вашу карточку клиента. Откройте RAZOM, чтобы увидеть тариф и купоны.",
        own: "Пожалуйста, поделитесь своим собственным номером (кнопка ниже).", open: "📱 Открыть RAZOM" },
  uk: { ask: "Щоб ми впізнали вас (тариф, бонуси, купони), натисніть кнопку нижче та поділіться номером телефону. E-mail не потрібен.", btn: "📱 Поділитися номером телефону",
        ok: "✅ Номер підтверджено. Відкрийте RAZOM – вхід відбудеться автоматично.", known: "✅ Номер підтверджено – ми знайшли вашу картку клієнта. Відкрийте RAZOM, щоб побачити тариф і купони.",
        own: "Будь ласка, поділіться власним номером (кнопка нижче).", open: "📱 Відкрити RAZOM" },
  de: { ask: "Damit wir Sie erkennen (Tarif, Boni, Gutscheine), tippen Sie unten und teilen Sie Ihre Telefonnummer. Eine E-Mail ist nicht nötig.", btn: "📱 Telefonnummer teilen",
        ok: "✅ Nummer bestätigt. Öffnen Sie RAZOM – die Anmeldung erfolgt automatisch.", known: "✅ Nummer bestätigt – wir haben Ihre Kundenkarte gefunden. Öffnen Sie RAZOM für Tarif und Gutscheine.",
        own: "Bitte teilen Sie Ihre eigene Nummer (Knopf unten).", open: "📱 RAZOM öffnen" },
};
async function appKb(text: string, param: string) {
  const app = await appTarget();
  const b = app.web ? { text, web_app: { url: withParam(app.web, "startapp", param) } } : app.tme ? { text, url: withParam(app.tme, "startapp", param) } : null;
  return b ? { inline_keyboard: [[b]] } : undefined;
}
async function handleContact(m: any) {
  const P = PH[langOf(m.from?.language_code)], c = m.contact;
  if (!m.from?.id || Number(c?.user_id) !== Number(m.from.id) || !c?.phone_number) {
    await tg("sendMessage", { chat_id: m.chat.id, text: P.own, reply_markup: { keyboard: [[{ text: P.btn, request_contact: true }]], resize_keyboard: true, one_time_keyboard: true } });
    return;
  }
  const { data: norm } = await admin.rpc("razom_phone_norm", { p: String(c.phone_number) });
  if (!norm) return;
  await admin.from("telegram_phone_verifications").upsert({ telegram_id: m.from.id, phone: norm, first_name: String(c.first_name ?? "").slice(0, 60), last_name: String(c.last_name ?? "").slice(0, 60), verified_at: new Date().toISOString() }, { onConflict: "telegram_id" });
  try { await pcrPhoneVerified(Number(m.from.id), String(norm)); } catch (e) { console.error("pcrPhoneVerified", e); }   // Teil 118
  const { data: cands } = await admin.rpc("razom_phone_candidates", { p_phone: norm });
  const known = ((cands ?? []) as any[]).some((x) => !x.linked && !x.blocked);
  await tg("sendMessage", { chat_id: m.chat.id, text: known ? P.known : P.ok, reply_markup: { remove_keyboard: true } });
  const kb = await appKb(P.open, "kabinett");
  if (kb) await tg("sendMessage", { chat_id: m.chat.id, text: "👇", reply_markup: kb });
  try { await aiBotAfterContact(m); } catch (e) { console.error("aiBotAfterContact", e); }   // Teil 81: wartende Anfrage aus dem KI-Chat senden
}

const PCR_FIELD: Record<string, string> = { full_name: "Имя / Name", phone: "Телефон / Telefon", birth_date: "Дата рождения / Geburtsdatum" };
const PCR_WHY: Record<string, string> = { unverified: "новый номер не подтверждён через Telegram", phone_taken: "этот номер уже есть у другого клиента", limit: "имя уже дважды менялось за 30 дней", blocked: "клиент заблокирован" };
async function pcrNotify(uid: string, id: string) {
  const { data: r } = await admin.from("profile_change_requests").select("*").eq("id", id).maybeSingle();
  if (!r || String(r.profile_id) !== uid) return { ok: false, description: "Antrag nicht gefunden." };
  if (r.status !== "pending") return { ok: true, result: { sent: 0 } };
  // Teil 118: neuer Wert ersetzt den alten Antrag → alte Nachrichten mit Knöpfen entfernen; derselbe Stand wird nicht doppelt gemeldet
  const ver = Date.parse(r.created_at), old = (r.admin_msgs ?? []) as { chat: number; msg: number; v?: number }[];
  if (old.length && old.every((x) => x.v === ver)) return { ok: true, result: { sent: 0, repeat: true } };
  for (const x of old) {
    const d = await tg("deleteMessage", { chat_id: x.chat, message_id: x.msg });
    if (!d.ok) await tg("editMessageText", { chat_id: x.chat, message_id: x.msg, text: "🔁 Заменено новым запросом / durch neuen Antrag ersetzt" });
  }
  // Sichere Änderungen bestätigt der Bot selbst; an den Admin geht nur der Rest – mit Grund
  let why = r.field_name === "full_name" ? nameVerdict(String(r.old_value ?? ""), String(r.new_value)) : "", ask = false;
  if (!why && r.field_name !== "birth_date") {
    const { data: a } = await admin.rpc("razom_pcr_decide_v", { p_id: r.id, p_ver: ver, p_approve: true, p_actor: null, p_via: "auto" });
    if (a?.ok) return { ok: true, result: { sent: 0, auto: true } };
    if (a?.reason === "decided" || a?.reason === "stale") return { ok: true, result: { sent: 0 } };
    why = PCR_WHY[a?.reason] ?? "автоматическая проверка не сработала";
    if (a?.reason === "unverified") ask = await pcrAskPhone(uid, String(r.new_value));
  }
  const { data: c } = await admin.from("clients").select("full_name,phone,legacy_crm_id,birthday_coupon_at").eq("id", r.client_id).maybeSingle();
  const text = [
    "✏️ Запрос на изменение данных / Änderungsantrag",
    `👤 ${c?.full_name ?? ""}${c?.legacy_crm_id ? " · " + c.legacy_crm_id : ""}`,
    `📝 ${PCR_FIELD[r.field_name] ?? r.field_name}`,
    `было / alt: ${r.old_value || "–"}`,
    `стало / neu: ${r.new_value}`,
    ...(why ? [`🤖 Почему не подтвердил сам: ${why}.`] : []),
    ...(ask ? ["📱 Я попросил клиента подтвердить номер кнопкой в Telegram. Если он это сделает, номер сменится сам."] : []),
    ...(r.field_name === "birth_date" ? [                                               // Teil 117
      ...(r.old_value ? [] : ["ℹ️ Прежнюю дату клиент удалил сам."]),
      `🎂 Последний купон ко дню рождения: ${c?.birthday_coupon_at ? deDay(String(c.birthday_coupon_at)) : "ещё не было"}. Новый – не раньше чем через 11 месяцев после него.`,
      "Если есть сомнения, попросите показать документ. Копию не храните (DSGVO).",
    ] : []),
  ].join("\n");
  const kb = { inline_keyboard: [[{ text: "✅ Подтвердить", callback_data: `pcr:ok:${r.id}:${ver.toString(36)}` }, { text: "❌ Отклонить", callback_data: `pcr:no:${r.id}:${ver.toString(36)}` }]] };
  const msgs: { chat: number; msg: number; v: number }[] = [];
  for (const chat of await adminChats()) { const x = await tg("sendMessage", { chat_id: chat, text, reply_markup: kb }); if (x.ok) msgs.push({ chat, msg: Number(x.result?.message_id), v: ver }); }
  await admin.from("profile_change_requests").update({ admin_msgs: msgs }).eq("id", r.id);
  return { ok: true, result: { sent: msgs.length, ask } };
}
// Teil 118: neue Nummer selbst bestätigen – Telegram liefert nur die eigene Nummer des Kontos
async function pcrAskPhone(uid: string, phone: string) {
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", uid).maybeSingle();
  if (!link?.telegram_id) return false;
  const L = await userLang(uid);
  const x = await tg("sendMessage", { chat_id: link.telegram_id, text: say3(L, phoneAsk(phone)), reply_markup: { keyboard: [[{ text: btn3(L, BTN.phone), request_contact: true }]], resize_keyboard: true, one_time_keyboard: true } });
  return !!x.ok;
}
async function pcrPhoneVerified(tgId: number, phone: string) {
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tgId).maybeSingle();
  if (!link?.user_id) return;
  const { data: r } = await admin.from("profile_change_requests").select("id,created_at").eq("profile_id", link.user_id).eq("field_name", "phone").eq("status", "pending").eq("new_value", phone).maybeSingle();
  if (!r) return;
  const { data: res } = await admin.rpc("razom_pcr_decide_v", { p_id: r.id, p_ver: Date.parse(r.created_at), p_approve: true, p_actor: null, p_via: "auto" });
  if (res?.ok) await pcrAfter(res, "🤖 номер подтверждён через Telegram");
}
async function pcrAfter(res: any, who: string) {
  if (!res?.ok) return;
  const ok = res.status === "approved", mark = ok ? "✅ Подтверждено / bestätigt" : "❌ Отклонено / abgelehnt";
  for (const x of (res.admin_msgs ?? []) as { chat: number; msg: number }[]) {
    await tg("editMessageText", { chat_id: x.chat, message_id: x.msg, text: `✏️ ${res.name}: ${PCR_FIELD[res.field] ?? res.field} → ${res.new_value}\n\n${mark}${who ? " · " + who : ""}` });
  }
  if (res.profile_id) {
    const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", res.profile_id).maybeSingle();
    if (link?.telegram_id) {
      const text = say3(await userLang(res.profile_id), changeText(String(res.field), String(res.new_value ?? ""), ok), "\n");
      await tg("sendMessage", { chat_id: link.telegram_id, text });
    }
  }
}
async function adminByTg(tgId: number, username = "") {
  const { data: at } = await admin.from("admin_telegram").select("profile_id").eq("telegram_id", tgId).maybeSingle();
  const { data: tl } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tgId).maybeSingle();
  for (const pid of [at?.profile_id, tl?.user_id].filter(Boolean)) {
    const { data: p } = await admin.from("profiles").select("role").eq("id", pid).maybeSingle();
    if (p?.role === "admin") return String(pid);
  }
  // Teil 69: Start-Kennung (Benutzername / bestätigte Nummer) nur, solange noch keine Telegram-ID festgelegt ist
  const { data: boot } = await admin.from("admin_bootstrap").select("kind,value").is("pinned_tg_id", null);
  if (!boot?.length) return "";
  const un = String(username ?? "").toLowerCase();
  let hit = !!un && boot.some((r: any) => r.kind === "tg_username" && String(r.value).toLowerCase() === un);
  if (!hit) { const { data: v } = await admin.from("telegram_phone_verifications").select("phone").eq("telegram_id", tgId).maybeSingle(); hit = !!v?.phone && boot.some((r: any) => r.kind === "phone" && r.value === v.phone); }
  if (!hit) return "";
  const { data: ad } = await admin.from("profiles").select("id").eq("role", "admin").order("created_at", { ascending: true, nullsFirst: false }).limit(1).maybeSingle();
  if (!ad?.id) return "";
  await admin.from("admin_telegram").upsert({ telegram_id: tgId, profile_id: ad.id }, { onConflict: "telegram_id" });
  await admin.from("admin_bootstrap").update({ pinned_tg_id: tgId, pinned_at: new Date().toISOString() }).is("pinned_tg_id", null);
  return String(ad.id);
}
async function handlePcrButton(cq: any) {
  const [, act, id, v36] = String(cq.data).split(":");
  const actor = await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? ""));
  if (!actor) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: "Nur für Administratoren", show_alert: true });
  if (!/^[0-9a-f-]{36}$/i.test(id ?? "")) return tg("answerCallbackQuery", { callback_query_id: cq.id });
  const { data: res, error } = await admin.rpc("razom_pcr_decide_v", { p_id: id, p_ver: parseInt(v36 ?? "", 36) || 0, p_approve: act === "ok", p_actor: actor, p_via: "telegram" });
  if (!error && (res?.reason === "decided" || res?.reason === "stale")) {   // Teil 118: Knopf unter einer überholten Nachricht ändert nichts
    await tg("answerCallbackQuery", { callback_query_id: cq.id, text: res.reason === "decided" ? "Уже решено / bereits entschieden" : "Клиент изменил запрос. Смотрите новое сообщение.", show_alert: true });
    if (cq.message?.message_id) await tg("editMessageReplyMarkup", { chat_id: cq.message.chat.id, message_id: cq.message.message_id });
    if (res.reason === "stale" && res.profile_id) await pcrNotify(String(res.profile_id), id);
    return;
  }
  if (error || !res?.ok) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: "Fehler", show_alert: true });
  await tg("answerCallbackQuery", { callback_query_id: cq.id, text: act === "ok" ? "✅" : "❌" });
  await pcrAfter(res, cq.from?.username ? "@" + cq.from.username : String(cq.from?.first_name ?? ""));
}
async function couponNotify(id: string) {
  const { data: k } = await admin.from("client_coupons").select("*").eq("id", id).maybeSingle();
  if (!k?.client_id) return { ok: false, description: "Gutschein nicht gefunden." };
  const { data: c } = await admin.from("clients").select("full_name,profile_id").eq("id", k.client_id).maybeSingle();
  if (!c?.profile_id) return { ok: true, result: { sent: false, reason: "no_app" } };
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", c.profile_id).maybeSingle();
  if (!link?.telegram_id) return { ok: true, result: { sent: false, reason: "no_telegram" } };
  const val = Number(k.amount_eur) > 0 ? eur(k.amount_eur) : `${String(k.discount_percent).replace(".", ",")} %`;
  const until = k.expires_at ? deDay(String(k.expires_at)) : "";
  const name = String(c.full_name ?? "").split(" ")[0];
  const min = k.kind === "gift" || k.kind === "birthday" ? await minOrder() : "";
  const L = await userLang(c.profile_id);
  const text = say3(L, k.kind === "birthday" ? birthday(name, val, until, min) : k.kind === "gift" ? giftText(name, val, until, min) : couponText(name, String(k.title ?? ""), val, until, Number(k.amount_eur) > 0));   // Teil 69: Geschenk mit Konfetti in der App
  const kb = await appKb(btn3(L, k.kind === "birthday" ? BTN.card : k.kind === "gift" ? BTN.app : BTN.bonus), "kabinett");
  const r = await tg("sendMessage", { chat_id: link.telegram_id, text, ...(kb ? { reply_markup: kb } : {}) });
  if (r.ok) await admin.from("client_coupons").update({ notified_at: new Date().toISOString() }).eq("id", id);
  return { ok: true, result: { sent: !!r.ok, reason: r.ok ? "" : (r.description ?? "") } };
}

// ---------- Teil 71: Abo vorschlagen (Admin, 1 Tipp) und Abo-Wunsch des Kunden ----------
async function subOffer(clientId: string) {
  if (!/^[0-9a-f-]{36}$/i.test(clientId)) return { ok: false, description: "Kunde nicht gefunden." };
  const { data: c } = await admin.from("clients").select("id,full_name,profile_id,monthly_calls_count,usage_month,open_amount_eur").eq("id", clientId).maybeSingle();
  if (!c) return { ok: false, description: "Kunde nicht gefunden." };
  if (!c.profile_id) return { ok: true, result: { sent: false, reason: "no_app" } };
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", c.profile_id).maybeSingle();
  if (!link?.telegram_id) return { ok: true, result: { sent: false, reason: "no_telegram" } };
  const m0 = new Date().toLocaleDateString("sv-SE", { timeZone: "Europe/Berlin" }).slice(0, 8) + "01";
  const n = String(c.usage_month ?? "") >= m0 ? Number(c.monthly_calls_count) || 0 : 0;
  const open = Number(c.open_amount_eur) || 0;
  const name = String(c.full_name ?? "").split(" ")[0];
  const L = await userLang(c.profile_id), text = say3(L, aboText(name, n, open > 0 ? eur(open) : ""));
  const kb = await appKb(btn3(L, BTN.abo), "abo");
  const r = await tg("sendMessage", { chat_id: link.telegram_id, text, ...(kb ? { reply_markup: kb } : {}) });
  if (r.ok) await admin.from("clients").update({ sub_offered_at: new Date().toISOString() }).eq("id", c.id);
  return { ok: true, result: { sent: !!r.ok, reason: r.ok ? "" : (r.description ?? "") } };
}
async function subRequest(uid: string, plan: string) {
  const { data: c } = await admin.from("clients").select("id,full_name,phone_norm,phone,monthly_calls_count,open_amount_eur").eq("profile_id", uid).maybeSingle();
  if (!c) return { ok: false, description: "Kundenkarte nicht gefunden." };
  const { data: pl } = await admin.from("client_sub_plans").select("name_de,price_eur,minutes").eq("key", plan).maybeSingle();
  const text = [
    "⭐ Клиент хочет подписку / Abo-Wunsch",
    `👤 ${String(c.full_name ?? "–")}`,
    `📞 ${String(c.phone_norm || c.phone || "–")}`,
    `🏷 ${pl ? `${pl.name_de} – ${eur(pl.price_eur)}/мес., ${pl.minutes} мин.` : "тариф не выбран / ohne Auswahl"}`,
    `📊 Обращений в этом месяце: ${Number(c.monthly_calls_count) || 0}${Number(c.open_amount_eur) > 0 ? ` · накоплено ${eur(c.open_amount_eur)}` : ""}`,
    "Активировать: CRM → карточка → ⚡ Быстрый учёт → Подписка",
  ].join("\n");
  let sent = 0;
  for (const id of await adminChats()) { const r = await tg("sendMessage", { chat_id: id, text }); if (r.ok) sent++; }
  return { ok: true, result: { sent } };
}

// ---------- Teil 87: Belege anfordern (Rechnung / Quittung / Zahlungsbestätigung) ----------
// Kunde fordert in der App an → Meldung an die Admins mit ✅/❌. Admin antwortet auf diese Meldung mit dem PDF
// (aus AppSheet) → der Bot legt es im privaten Bucket client-docs ab, markiert „erledigt“ und schickt es dem Kunden.
const CDR_KIND: Record<string, string> = { rechnung: "🧾 Счёт / Rechnung", quittung: "🧾 Квитанция / Quittung", zahlung: "✅ Подтверждение оплаты / Zahlungsbestätigung" };
const CDR_BUCKET = "client-docs";
const CDR_MIME = new Set(["application/pdf", "image/jpeg", "image/png"]);
const UUID36 = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
async function cdrHead(r: any) {
  const { data: c } = await admin.from("clients").select("full_name,phone,phone_norm,legacy_crm_id,needs_invoice,billing_street,billing_house_number,billing_zip,billing_city,street,house_number,postal_code,city,profile_id").eq("id", r.client_id).maybeSingle();
  let what = r.period ? `🗓 ${r.period}` : "", must = false;
  if (r.order_id) {
    const { data: o } = await admin.from("orders").select("*").eq("id", r.order_id).maybeSingle();
    if (o) {
      const bd = o.estimate_breakdown ?? {};
      const amt = Number(o.gross_amount) || Number(o.agreed_price) || Number(o.price) || Number(o.total) || (bd.src === "l67" && !bd.pending ? Number(bd.total) : 0) || 0;
      must = amt >= 250 && r.kind !== "zahlung";   // Teil 119
      const svc = String(bd.place || String(o.description ?? "").split("\n")[0]).trim().slice(0, 100);   // Teil 114: Uhrzeit und Anliegen
      what = [`📅 ${[deDay(String(o.date ?? o.order_date ?? "")) || "–", String(o.event_time ?? "").slice(0, 5)].filter(Boolean).join(" ")}${amt ? " · " + eur(amt) : ""}${o.invoice_number ? " · № " + o.invoice_number : ""}`,
        svc ? `📝 ${svc}` : ""].filter(Boolean).join("\n");
    }
  }
  // Teil 114: Anschrift für die Rechnung (Straße, Nummer, PLZ, Stadt); ohne eigene Rechnungsanschrift die Wohnadresse
  const adr = (st: unknown, no: unknown, zip: unknown, city: unknown) => [[st, no].filter(Boolean).join(" "), [zip, city].filter(Boolean).join(" ")].filter(Boolean).join(", ");
  const bAdr = adr(c?.billing_street, c?.billing_house_number, c?.billing_zip, c?.billing_city), hAdr = adr(c?.street, c?.house_number, c?.postal_code, c?.city);
  const bill = r.kind === "rechnung" || c?.needs_invoice || must ? `🏠 Адрес для счёта: ${bAdr || (hAdr ? hAdr + " (домашний адрес)" : "не указан")}` : "";
  const lines = [
    "📄 Запрос документа / Beleg angefordert",
    CDR_KIND[r.kind] ?? r.kind,
    `👤 ${c?.full_name ?? "–"}${c?.legacy_crm_id ? " · " + c.legacy_crm_id : ""}`,
    `📞 ${c?.phone_norm || c?.phone || "–"}`,
    what, bill, r.note ? `💬 ${r.note}` : "",
  ].filter(Boolean);
  return { c, text: lines.join("\n") };
}
async function cdrNotify(uid: string, id: string) {
  if (!UUID36.test(id)) return { ok: false, description: "Anforderung nicht gefunden." };
  const { data: r } = await admin.from("client_doc_requests").select("*").eq("id", id).maybeSingle();
  if (!r || String(r.profile_id) !== uid) return { ok: false, description: "Anforderung nicht gefunden." };
  if (r.status !== "offen" || (Array.isArray(r.admin_msgs) && r.admin_msgs.length)) return { ok: true, result: { sent: 0 } };   // nur einmal
  const { text } = await cdrHead(r);
  const kb = { inline_keyboard: [[{ text: "✅ Готово", callback_data: "cdr:ok:" + r.id }, { text: "❌ Отклонить", callback_data: "cdr:no:" + r.id }]] };
  const msgs: { chat: number; msg: number }[] = [];
  const full = text + "\n\n↩️ Ответьте на это сообщение PDF-файлом (или фото) – клиент получит документ автоматически.";
  for (const chat of await adminChats()) { const x = await tg("sendMessage", { chat_id: chat, text: full, reply_markup: kb }); if (x.ok) msgs.push({ chat, msg: Number(x.result?.message_id) }); }
  await admin.from("client_doc_requests").update({ admin_msgs: msgs }).eq("id", r.id);
  return { ok: true, result: { sent: msgs.length } };
}
// Admin-Meldungen aktualisieren und Kunden benachrichtigen (mit Dokument, falls vorhanden)
async function cdrFinish(id: string, who: string, fileId = "") {
  const { data: r } = await admin.from("client_doc_requests").select("*").eq("id", id).maybeSingle();
  if (!r) return { ok: false, description: "Anforderung nicht gefunden." };
  const { c, text } = await cdrHead(r);
  const mark = r.status === "erledigt" ? `✅ Готово / erledigt${r.file_path ? " · 📎 PDF" : ""}` : r.status === "abgelehnt" ? "❌ Отклонено / abgelehnt" : "⏳ снова открыт / wieder offen";
  for (const x of (Array.isArray(r.admin_msgs) ? r.admin_msgs : []) as { chat: number; msg: number }[]) {
    await tg("editMessageText", { chat_id: x.chat, message_id: x.msg, text: `${text}\n\n${mark}${who ? " · " + who : ""}` });
  }
  if (r.status === "offen" || !c?.profile_id) return { ok: true, result: { sent: false, reason: c?.profile_id ? "open" : "no_app" } };
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", c.profile_id).maybeSingle();
  if (!link?.telegram_id) return { ok: true, result: { sent: false, reason: "no_telegram" } };
  const name = String(c.full_name ?? "").split(" ")[0];
  const L = await userLang(c.profile_id);
  let res: { ok: boolean; description?: string };
  if (r.status === "erledigt") {
    // Teil 125: Korrektur ersetzt den früheren Beleg, der alte bleibt gespeichert
    const cap = say3(L, docReady(String(r.kind), name, !!r.corrects_id));
    let doc = fileId;
    if (!doc && r.file_path) { const { data: su } = await admin.storage.from(CDR_BUCKET).createSignedUrl(String(r.file_path), 900); doc = su?.signedUrl ?? ""; }
    res = doc ? await tg("sendDocument", { chat_id: link.telegram_id, document: doc, caption: cap }) : { ok: false };
    if (!res.ok) { const kb = await appKb(btn3(L, BTN.docs), "kabinett"); res = await tg("sendMessage", { chat_id: link.telegram_id, text: cap, ...(kb ? { reply_markup: kb } : {}) }); }
  } else {
    const why = r.admin_note ? `\n💬 ${r.admin_note}` : "";
    res = await tg("sendMessage", { chat_id: link.telegram_id, text: say3(L, docNo(String(r.kind)), "\n") + why });
  }
  if (res.ok) await admin.from("client_doc_requests").update({ notified_at: new Date().toISOString() }).eq("id", r.id);
  return { ok: true, result: { sent: !!res.ok, reason: res.ok ? "" : (res.description ?? "") } };
}
// Teil 119: Rechnung/Quittung ab 250 € geht erst raus, wenn die Anschrift da ist
const CDR_NO_ADDR = "🏠 Сумма от 250 €, а адреса клиента нет. Сначала нажмите «Запросить адрес» в заявке или впишите адрес в карточку клиента.";
async function cdrNoAddr(id: string): Promise<boolean> {
  const { data: r } = await admin.from("client_doc_requests").select("client_id,order_id,kind").eq("id", id).maybeSingle();
  if (!r?.order_id || r.kind === "zahlung") return false;
  return (await admin.rpc("razom_doc_addr_missing", { p_client: r.client_id, p_order: r.order_id })).data === true;
}
async function handleCdrButton(cq: any) {
  const [, act, id] = String(cq.data).split(":");
  const actor = await adminByTg(Number(cq.from?.id), String(cq.from?.username ?? ""));
  if (!actor) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: "Nur für Administratoren", show_alert: true });
  if (!UUID36.test(id ?? "")) return tg("answerCallbackQuery", { callback_query_id: cq.id });
  if (act === "ok" && await cdrNoAddr(id)) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: CDR_NO_ADDR, show_alert: true });   // Teil 119
  const { data: upd } = await admin.from("client_doc_requests").update({ status: act === "ok" ? "erledigt" : "abgelehnt", done_at: new Date().toISOString(), done_by: actor })
    .eq("id", id).eq("status", "offen").select("id");
  if (!upd?.length) return tg("answerCallbackQuery", { callback_query_id: cq.id, text: "Уже обработано / bereits erledigt", show_alert: true });
  await tg("answerCallbackQuery", { callback_query_id: cq.id, text: act === "ok" ? "✅" : "❌" });
  await cdrFinish(id, cq.from?.username ? "@" + cq.from.username : String(cq.from?.first_name ?? ""));
}
// Admin antwortet auf die Meldung mit einer Datei → ablegen, erledigt, an den Kunden
async function handleCdrFile(m: any): Promise<boolean> {
  const rep = m.reply_to_message;
  if (!rep?.message_id || !(m.document || m.photo)) return false;
  const actor = await adminByTg(Number(m.from?.id), String(m.from?.username ?? ""));
  if (!actor) return false;
  const { data: rows } = await admin.from("client_doc_requests").select("id,client_id,status,file_path").contains("admin_msgs", [{ chat: Number(m.chat.id), msg: Number(rep.message_id) }]).limit(1);
  const r = rows?.[0];
  if (!r) return false;
  const ph = Array.isArray(m.photo) && m.photo.length ? m.photo[m.photo.length - 1] : null;
  const f = m.document ?? ph;
  const mime = m.document ? String(m.document.mime_type ?? "") : "image/jpeg";
  const say = (text: string) => tg("sendMessage", { chat_id: m.chat.id, text, reply_to_message_id: m.message_id });
  if (!CDR_MIME.has(mime)) { await say("⚠️ Нужен PDF, JPG или PNG / Bitte PDF, JPG oder PNG senden."); return true; }
  // Teil 125: Ein ausgegebener Beleg wird nicht überschrieben (auch nicht im Speicher), nur korrigiert
  if (r.status === "erledigt" && r.file_path) { await say("📄 Этот документ клиент уже получил, заменить его нельзя. Исправленный загрузите в приложении: Клиенты → карточка клиента → Счета → «Исправить»."); return true; }
  if (Number(f.file_size) > 10 * 1024 * 1024) { await say("⚠️ Файл больше 10 МБ / Datei größer als 10 MB."); return true; }
  if (await cdrNoAddr(r.id)) { await say(CDR_NO_ADDR + " Потом ответьте PDF-файлом ещё раз."); return true; }   // Teil 119
  const gf = await tg("getFile", { file_id: f.file_id });
  if (!gf.ok || !gf.result?.file_path) { await say("⚠️ Telegram не отдал файл, попробуйте ещё раз."); return true; }
  const bin = await fetch(`https://api.telegram.org/file/bot${BOT}/${gf.result.file_path}`);
  if (!bin.ok) { await say("⚠️ Не удалось скачать файл, попробуйте ещё раз."); return true; }
  const ext = mime === "application/pdf" ? "pdf" : mime === "image/png" ? "png" : "jpg";
  const base = String(m.document?.file_name ?? "").replace(/\.[A-Za-z0-9]{1,5}$/, "").replace(/[^A-Za-z0-9._-]+/g, "_").replace(/^_+|_+$/g, "").slice(0, 60) || "Beleg";
  const fname = `${base}.${ext}`, path = `${r.client_id}/${r.id}/${fname}`;
  const up = await admin.storage.from(CDR_BUCKET).upload(path, new Uint8Array(await bin.arrayBuffer()), { contentType: mime, upsert: true });
  if (up.error) { await say("⚠️ Не удалось сохранить файл: " + up.error.message); return true; }
  await admin.from("client_doc_requests").update({ status: "erledigt", file_path: path, file_name: fname, done_at: new Date().toISOString(), done_by: actor }).eq("id", r.id);
  const res = await cdrFinish(r.id, m.from?.username ? "@" + m.from.username : String(m.from?.first_name ?? ""), String(f.file_id));
  await say((res as any)?.result?.sent ? "✅ Документ отправлен клиенту и сохранён в приложении." : "✅ Документ сохранён в приложении (в Telegram клиенту отправить не удалось).");
  return true;
}

// ---------- Teil 119: Anschrift für Rechnungen ab 250 € anfordern ----------
// Wege: Telegram-Knopf in die App; E-Mail mit persönlichem Link (nur mit RESEND_API_KEY); derselbe Link für WhatsApp/SMS/eigenes
// E-Mail-Programm des Admins (addrLink). Das Gesetz schreibt für die Mitteilung der Anschrift keine Form vor.
const ADDR_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const mailFrom = () => Deno.env.get("RESEND_FROM") || "RAZOM <noreply@razomhilfe.de>";   // Teil 230: nur der Schlüssel ist Pflicht
const mailOn = () => !!Deno.env.get("RESEND_API_KEY");
// Adresse der App wie bei den Bot-Knöpfen (razomhilfe.de ohne „app.“ ist die Website, nicht die App)
const addrUrl = async (clientId: string) => ((await appTarget()).web || APP_URL).split(/[?#]/)[0] + "#adresse=" + await addrToken(clientId, ADDR_KEY);
async function addrAsk(clientId: string, orderId: string, auto: boolean) {
  const { data: c } = await admin.from("clients").select("id,full_name,email,profile_id").eq("id", clientId).maybeSingle();
  const { data: o } = await admin.from("orders").select("order_date").eq("id", orderId).maybeSingle();
  if (!c || !o) return { telegram: false, email: false };
  const { data: n, error } = await admin.rpc("razom_addr_mark", { p_client: c.id, p_order: orderId, p_auto: auto });
  if (error) { console.error("addrAsk", error.message); return { telegram: false, email: false }; }   // nie ohne Vermerk senden
  const day = o.order_date ? deDay(String(o.order_date)) : "";
  const L = await userLang(c.profile_id), text = say3(L, addrText(day));
  const out = { telegram: false, email: false };
  if (BOT && c.profile_id) {
    const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", c.profile_id).maybeSingle();
    if (link?.telegram_id) { const kb = await appKb(btn3(L, BTN.address), "adresse"); out.telegram = !!(await tg("sendMessage", { chat_id: link.telegram_id, text, ...(kb ? { reply_markup: kb } : {}) })).ok; }
  }
  if (c.email && mailOn()) out.email = await sendMail(String(c.email), L ? ADDR_SUBJ[L] : `${ADDR_SUBJ.de} / ${ADDR_SUBJ.ru.replace("RAZOM: ", "")}`,
    `${text}\n\n👉 ${await addrUrl(c.id)}\n\n${say3(L, ADDR_LINK, " / ")}\n\nRazom, Inh. Mykola Fedorinskyi · Solitudestraße 59, 71638 Ludwigsburg · info@razomhilfe.de`);
  if (auto && n === 1 && !out.telegram && !out.email && BOT) {
    const kb = await appKb("🛠 Открыть заявки", "appsheet");
    for (const id of await adminChats()) await tg("sendMessage", { chat_id: id, text: `🏠 ${c.full_name || "Клиент"}: сумма от 250 €, а адреса для счёта нет. Автоматически написать не удалось. Нажмите «Запросить адрес» в заявке и отправьте ссылку по WhatsApp, SMS или имейлу.`, ...(kb ? { reply_markup: kb } : {}) });
  }
  return out;
}
async function addrTell() {   // Anschrift ist da → Admin einmal informieren
  if (!BOT) return 0;
  const { data: rows } = await admin.from("client_address_requests").select("client_id,order_id").not("done_at", "is", null).is("told_at", null).limit(50);
  for (const q of rows ?? []) {
    const { data: mine } = await admin.from("client_address_requests").update({ told_at: new Date().toISOString() }).eq("client_id", q.client_id).is("told_at", null).select("client_id");
    if (!mine?.length) continue;
    const { data: c } = await admin.from("clients").select("full_name,needs_invoice,street,house_number,postal_code,city,billing_street,billing_house_number,billing_zip,billing_city").eq("id", q.client_id).maybeSingle();
    if (!c) continue;
    const a = c.billing_street ? [c.billing_street, c.billing_house_number, c.billing_zip, c.billing_city] : [c.street, c.house_number, c.postal_code, c.city];
    for (const id of await adminChats()) await tg("sendMessage", { chat_id: id, text: `✅ ${c.full_name || "Клиент"} указал(а) адрес для счёта:\n${[a[0], a[1]].filter(Boolean).join(" ")}, ${[a[2], a[3]].filter(Boolean).join(" ")}` });
  }
  return rows?.length ?? 0;
}
async function addrSweep() {
  const { data, error } = await admin.rpc("razom_addr_due");
  if (error) { console.error("addrSweep", error.message); return { asked: 0 }; }
  for (const x of data ?? []) await addrAsk(String(x.client_id), String(x.order_id), true);
  await addrTell();
  return { asked: data?.length ?? 0 };
}
// Admin-App: Link und mögliche Wege (addrLink) oder sofort über Bot und E-Mail fragen (addrAsk)
async function addrAdmin(orderId: string, send: boolean) {
  const { data: o } = await admin.from("orders").select("client_id").eq("id", orderId).maybeSingle();
  const { data: c } = o?.client_id ? await admin.from("clients").select("id,email,phone,phone_norm,profile_id").eq("profile_id", o.client_id).maybeSingle() : { data: null };
  if (!c) return { ok: false, description: "Kundenkarte nicht gefunden." };
  if (send) return { ok: true, result: await addrAsk(String(c.id), orderId, false) };
  const { data: l } = await admin.from("telegram_links").select("telegram_id").eq("user_id", c.profile_id).maybeSingle();
  return { ok: true, result: { url: await addrUrl(String(c.id)), telegram: !!BOT && !!l?.telegram_id, mail: !!c.email && mailOn(), email: String(c.email ?? ""), phone: String(c.phone_norm || c.phone || "") } };
}
// Öffentlich (?web=address): Link prüfen und Anschrift speichern
async function webAddress(req: Request) {
  const b0 = await cleanJsonBody(req, 4 * 1024, false);
  if (!b0.ok) return json({ ok: false, reason: "invalid" }, b0.status);
  const b = b0.body as Record<string, unknown>;
  if (!(await ipRateOk(admin, req, "web_addr", 30, 3600))) return json({ ok: false, reason: "rate" }, 429);
  const id = await addrTokenClient(str(b.token, 120), ADDR_KEY);
  if (!id) return json({ ok: false, reason: "link" }, 400);
  const p = b.save === true ? { street: str(b.street, 120), house_number: str(b.house_number, 12), postal_code: str(b.postal_code, 5), city: str(b.city, 80) } : null;
  const { data, error } = await admin.rpc("razom_addr_from_link", { p_client: id, p });
  if (error) { console.error("webAddress", error.message); return json({ ok: false, reason: "server" }, 500); }
  if (data?.saved) later(addrTell().catch((e) => console.error("addrTell", e)));
  return json(data, data?.ok ? 200 : 400);
}

// ---------- Teil 69: privater Kalender (.ics) – nur belegte Zeiten eines Tages, ohne Titel/Details ----------
// Die geheime iCal-Adresse liegt in admin_secrets (nur Admin/Service Role lesbar) und verlässt nie den Server.
let icsCache: { at: number; url: string; text: string } | null = null;
function icsUnfold(t: string) { return t.replace(/\r?\n[ \t]/g, ""); }
function icsTime(v: string): { day: string; min: number; allDay: boolean } | null {
  const m = /^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$/.exec(v.trim()); if (!m) return null;
  if (!m[4]) return { day: `${m[1]}-${m[2]}-${m[3]}`, min: 0, allDay: true };
  if (m[7] !== "Z") return { day: `${m[1]}-${m[2]}-${m[3]}`, min: Number(m[4]) * 60 + Number(m[5]), allDay: false };   // TZID (Google: Europe/Berlin) = Wandzeit
  const p: Record<string, string> = {};
  for (const x of berlinFmt.formatToParts(new Date(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5])))) if (x.type !== "literal") p[x.type] = x.value;
  return { day: `${p.year}-${p.month}-${p.day}`, min: Number(p.hour) * 60 + Number(p.minute), allDay: false };
}
async function calBusy(date: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return { ok: false, description: "Datum ungültig" };
  const { data: sec } = await admin.from("admin_secrets").select("value").eq("key", "calendar_ics_url").maybeSingle();
  const url = String(sec?.value ?? "").trim();
  if (!/^https:\/\/[^\s]+$/i.test(url)) return { ok: true, result: { configured: false, busy: [] } };
  let text = "";
  if (icsCache && icsCache.url === url && Date.now() - icsCache.at < 5 * 60e3) text = icsCache.text;
  else {
    try {
      const r = await fetch(url, { signal: AbortSignal.timeout(8000) });
      if (!r.ok) return { ok: true, result: { configured: true, busy: [], error: "HTTP " + r.status } };
      text = (await r.text()).slice(0, 3_000_000); icsCache = { at: Date.now(), url, text };
    } catch { return { ok: true, result: { configured: true, busy: [], error: "fetch" } }; }
  }
  const busy: { from: string; to: string }[] = [];
  const hm = (n: number) => `${String(Math.floor(n / 60)).padStart(2, "0")}:${String(n % 60).padStart(2, "0")}`;
  for (const ev of icsUnfold(text).split("BEGIN:VEVENT").slice(1)) {
    const body = ev.split("END:VEVENT")[0];
    if (/^STATUS:CANCELLED/m.test(body) || /^TRANSP:TRANSPARENT/m.test(body) || /^RRULE:/m.test(body)) continue;   // Serien: bewusst nicht ausgewertet
    const g = (k: string) => { const m = new RegExp(`^${k}((?:;[^:\\n]*)?):(.*)$`, "m").exec(body); return m ? { params: m[1], v: m[2].trim() } : null; };
    const ds = g("DTSTART"), de = g("DTEND"); if (!ds) continue;
    const a = icsTime(ds.v), e = de ? icsTime(de.v) : null;
    if (!a) continue;
    if (a.allDay) {
      const endDay = e ? e.day : a.day;                                                  // DTEND bei Ganztag exklusiv
      if (date >= a.day && (date < endDay || (date === a.day && endDay === a.day))) busy.push({ from: "00:00", to: "23:59" });
      continue;
    }
    const eDay = e ? e.day : a.day, eMin = e ? e.min : a.min + 60;
    if (date < a.day || date > eDay) continue;
    busy.push({ from: date === a.day ? hm(a.min) : "00:00", to: date === eDay ? hm(eMin) : "23:59" });
    if (busy.length > 60) break;
  }
  return { ok: true, result: { configured: true, busy } };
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

async function sendMail(to: string, subject: string, text: string, replyTo = "") {
  const key = Deno.env.get("RESEND_API_KEY") ?? "", from = mailFrom();
  if (!key || !/^[^@\s]+@[^@\s]+\.[a-z]{2,}$/i.test(to) || /\.invalid$/i.test(to)) return false;
  const r = await fetch("https://api.resend.com/emails", { method: "POST", headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" }, body: JSON.stringify({ from, to: [to], subject, text, ...(replyTo ? { reply_to: replyTo } : {}) }) }).catch(() => null);
  return !!r && r.ok;
}

// ---------- Teil 230: Rechnung / Quittung als PDF, E-Mail mit Anhang, Link ohne Anmeldung ----------
// Wer den Beleg sehen darf, prüft nur razom_receipt_open. Die Datei liegt im geschlossenen Bucket order-receipts und wird
// wiederverwendet; erst wenn sich der Zahlungsstand ändert, entsteht eine neue Fassung mit „Betrag dankend erhalten“.
const RCPT_LAYOUT = "1";   // bei sichtbar anderem PDF-Aufbau erhöhen
const b64 = (u: Uint8Array) => { let s = ""; for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode(...u.subarray(i, i + 0x8000)); return btoa(s); };
async function rcptFile(x: any) {
  const r = receiptOf(x.inv, x.snap), key = `${RCPT_LAYOUT}-${r.paid ? `${r.paidOn}-${r.method}` : "offen"}`.replace(/[^\w-]/g, ""), path = `${x.inv.issuer_id}/${x.inv.id}/${key}.pdf`, box = admin.storage.from("order-receipts");
  if (x.file_key === key && x.file_path) { try { const { data } = await box.download(String(x.file_path)); if (data) return { r, pdf: new Uint8Array(await data.arrayBuffer()) }; } catch { /* neu erstellen */ } }
  const pdf = await receiptPdf(r), { error } = await box.upload(path, pdf, { contentType: "application/pdf", upsert: true });
  if (error) console.error("rcptFile", error.message);
  else await admin.from("order_receipts").upsert({ invoice_id: x.inv.id, order_id: x.inv.order_id, owner_id: x.inv.issuer_id, file_path: path, file_key: key, updated_at: new Date().toISOString() }, { onConflict: "invoice_id" });
  return { r, pdf };
}
async function rcptOpen(id: string, uid: string | null) {
  if (!UUID_RE.test(id)) return null;
  const { data, error } = await admin.rpc("razom_receipt_open", { p_id: id, p_uid: uid }); if (error) console.error("rcptOpen", error.message);
  return data?.ok ? data as any : null;
}
async function rcptGet(uid: string, id: string) {
  const x = await rcptOpen(id, uid); if (!x) return { ok: false, reason: "not_found" };
  const f = await rcptFile(x); return { ok: true, result: { name: receiptName(f.r), pdf: b64(f.pdf) } };
}
// Sprache: im Fenster gewählt, sonst die des Kunden, unbekannt = Deutsch. uid null = Nachhol-Lauf. auto: nur, was die Datenbank beim Ausstellen vorgemerkt hat. to: von Hand eingetragene Adresse.
async function rcptMail(uid: string | null, id: string, to = "", auto = false, lang = "") {
  const x = await rcptOpen(id, uid); if (!x) return { ok: false, reason: "not_found" };
  const c = x.card, addr = (to.trim() || String(x.to ?? "")).toLowerCase(), now = () => new Date().toISOString(), fin = async (v: Record<string, unknown>) => { const { error } = await admin.from("order_receipts").update({ ...v, updated_at: now() }).eq("invoice_id", id); if (error) console.error("rcptMail", error.message); };
  if (auto && c.mail_status !== "queued") return { ok: true, result: { status: c.mail_status, error: c.mail_error } };
  if (c.cancelled) { if (auto) await fin({ mail_status: "none" }); return { ok: false, reason: "cancelled" }; }
  if (!addr) return { ok: false, reason: "no_email" };
  if (addr.length > 160 || !/^[^@\s<>",;]+@[^@\s<>",;]+\.[a-z]{2,}$/.test(addr) || /\.(invalid|local|test|example)$/.test(addr) || /^tg[-_]?\d+/.test(addr)) return { ok: false, reason: "email" };
  if (!auto && (!(await rateOk(admin, `rcpt:doc:${id}`, 5, 86400)) || !(await rateOk(admin, `rcpt:user:${uid}`, 40, 86400)))) return { ok: false, reason: "rate" };
  await admin.from("order_receipts").upsert({ invoice_id: id, order_id: x.inv.order_id, owner_id: x.inv.issuer_id }, { onConflict: "invoice_id", ignoreDuplicates: true });
  // nur einer verschickt: wer den Stand auf „sending“ setzt
  const { data: mine } = await admin.from("order_receipts").update({ mail_status: "sending", mail_error: "", mail_to: addr, mail_at: now(), updated_at: now() }).eq("invoice_id", id).in("mail_status", auto ? ["queued"] : ["none", "no_email", "queued", "sent", "failed"]).select("mail_count");
  if (!mine?.length) return { ok: true, result: { status: "sending", error: "" } };
  let error = "";
  if (!mailOn()) error = "mail_off";
  else {
    try {
      const f = await rcptFile(x), { data: tok } = await admin.rpc("razom_receipt_token", { p_id: id }), L: MailLang = langOfLocale(lang) ?? langOfLocale(c.lang) ?? "de", T = c.translator ?? {};
      const m = receiptMail(f.r, L, { link: `${APP_BASE_URL}#beleg=${tok}`, translator: String(T.name ?? ""), city: String(T.city ?? ""), profile: T.id ? `${APP_BASE_URL}?translator=${encodeURIComponent(T.id)}` : "" });
      const r = await fetch("https://api.resend.com/emails", { method: "POST", headers: { Authorization: `Bearer ${Deno.env.get("RESEND_API_KEY")}`, "Content-Type": "application/json", "Idempotency-Key": `receipt/${id}/${Number(mine[0].mail_count) + 1}/${addr}`.slice(0, 250) },
        body: JSON.stringify({ from: mailFrom(), to: [addr], reply_to: SUPPORT_MAIL, subject: m.subject, html: m.html, text: m.text, ...(healthHint(f.r) ? {} : { attachments: [{ filename: receiptName(f.r), content: b64(f.pdf) }] }) }) });
      if (!r.ok) { const body = (await r.text()).slice(0, 500); error = mailReason(r.status, body); console.error("rcptMail resend", r.status, error); }
    } catch (e) { error = "send"; console.error("rcptMail", (e as Error)?.message); }
  }
  await fin({ mail_status: error ? "failed" : "sent", mail_error: error, mail_at: now(), ...(error ? {} : { mail_count: Number(mine[0].mail_count) + 1 }) });
  return { ok: true, result: { status: error ? "failed" : "sent", error } };
}
// Cron: was die App nach dem Ausstellen nicht selbst angestoßen hat, und Hängengebliebenes
async function rcptSweep() {
  const ago = (min: number) => new Date(Date.now() - min * 60_000).toISOString(); let sent = 0;
  await admin.from("order_receipts").update({ mail_status: "failed", mail_error: "send" }).eq("mail_status", "sending").lt("updated_at", ago(15));
  const { data } = await admin.from("order_receipts").select("invoice_id").eq("mail_status", "queued").lt("created_at", ago(2)).order("created_at").limit(20);
  for (const q of data ?? []) { const r: any = await rcptMail(null, String(q.invoice_id), "", true); if (r.result?.status === "sent") sent++; else if (!r.ok && r.reason !== "cancelled") await admin.from("order_receipts").update({ mail_status: "no_email" }).eq("invoice_id", q.invoice_id).eq("mail_status", "queued"); }
  return sent;
}
// Öffentlich (?web=receipt): Link zum Beleg. Ohne Anmeldung nur die Kurzangaben und die Datei, kein Name und keine Adresse des Kunden außerhalb des PDF.
async function webReceipt(req: Request) {
  const c = await cleanJsonBody(req, 2 * 1024, false); if (!c.ok) return json({ ok: false, reason: "invalid" }, c.status);
  const b = c.body as Record<string, unknown>, token = str(b.token, 80);
  if (!(await ipRateOk(admin, req, "web_rcpt", 60, 3600))) return json({ ok: false, reason: "rate" }, 429);
  if (!/^[0-9a-f]{64}$/.test(token)) return json({ ok: false, reason: "link" }, 400);
  const { data: x, error } = await admin.rpc("razom_receipt_open", { p_id: null, p_uid: null, p_token: token });
  if (error) { console.error("webReceipt", error.message); return json({ ok: false, reason: "server" }, 500); }
  if (!x?.ok) return json({ ok: false, reason: "link" }, 400);
  const k = x.card, card = { number: k.number, kind: k.kind, date: k.date, service_date: k.service_date, total: k.total, paid: k.paid, paid_on: k.paid_on, cancelled: k.cancelled, translator: k.translator, lang: k.lang };
  if (b.file !== true) return json({ ok: true, card });
  const f = await rcptFile(x); return json({ ok: true, card, name: receiptName(f.r), pdf: b64(f.pdf) });
}

// ---------- Teil 150: Zahlungserinnerung und Mahnung zustellen ----------
// Die App legt die Zustellung mit razom_ws_remind_send / razom_ws_deliver an; hier wird verschickt und das echte Ergebnis eingetragen.
async function reminderSend(uid: string, id: string) {
  const { data: d } = await admin.from("reminder_deliveries").select("id,owner_id,order_id,document_id,channel,status,recipient,price_eur,created_at").eq("id", id).maybeSingle();
  if (!d || String(d.owner_id) !== uid) return { ok: false, description: "Nicht gefunden" };
  const { data: m } = await admin.from("documents").select("number,snapshot_json").eq("id", d.document_id).maybeSingle();
  const snap = (m?.snapshot_json ?? {}) as Record<string, any>, now = () => new Date().toISOString();
  if (d.channel === "email") {
    // nur einmal: wer den Stand „pending“ wegnimmt, verschickt
    const { data: mine } = await admin.from("reminder_deliveries").update({ status: "sending", updated_at: now() }).eq("id", id).eq("status", "pending").select("id");
    if (!mine?.length) return { ok: true, result: { status: d.status } };
    const x = reminderMail(snap), on = mailOn(), sent = on && await sendMail(String(d.recipient?.email ?? ""), x.subject, x.text, x.replyTo);
    const error = sent ? "" : on ? "send" : "mail_off";
    const { error: e } = await admin.from("reminder_deliveries").update({ status: sent ? "sent" : "failed", error, sent_at: sent ? now() : null, updated_at: now() }).eq("id", id);
    if (e) console.error("reminderSend", e.message);
    return { ok: true, result: { status: sent ? "sent" : "failed", error } };
  }
  // App und Brief: Der Eintrag steht schon in der Datenbank, hier nur die Nachricht dazu. Nur frische Einträge, damit niemand mehrfach anstößt.
  if (!BOT || Date.now() - Date.parse(String(d.created_at)) > 120_000 || !(await rateOk(admin, `remind:${id}`, 1, 3600))) return { ok: true, result: { status: d.status, telegram: false } };
  if (d.channel === "app") {
    const { data: o } = await admin.from("orders").select("client_id").eq("id", d.order_id).maybeSingle();
    const { data: l } = o?.client_id ? await admin.from("telegram_links").select("telegram_id").eq("user_id", o.client_id).maybeSingle() : { data: null };
    if (!l?.telegram_id) return { ok: true, result: { status: d.status, telegram: false } };
    const no = str(snap.related?.number, 40), sum = eur(snap.total), day = deDay(String(snap.due_date ?? "")), L = await userLang(o!.client_id), kb = await appKb(btn3(L, BTN.bill), "kabinett");
    const text = `🧾 ${REMINDER_TITLE[String(snap.level)] ?? REMINDER_TITLE.reminder}\n\n${say3(L, billText(no, sum, day))}`;   // Name des Schreibens bleibt Deutsch wie im Dokument
    const r = await tg("sendMessage", { chat_id: l.telegram_id, text, ...(kb ? { reply_markup: kb } : {}) });
    return { ok: true, result: { status: d.status, telegram: !!r.ok } };
  }
  if (d.status === "open") {   // ohne Name und Anschrift des Empfängers: die stehen nur in der App
    const kb = await appKb("🛠 Открыть заявки", "appsheet");
    for (const c of await adminChats()) await tg("sendMessage", { chat_id: c, text: `📮 Новое письмо для отправки почтой: ${str(m?.number, 40)}. Адрес и документ для печати: «Админ-пространство» → «Заявки» → «Письма».`, ...(kb ? { reply_markup: kb } : {}) });
  }
  return { ok: true, result: { status: d.status } };
}

// Teil 63: Auftraggeber wählen selbst (orders.reminder_offsets: 1w, 24h, 2h, 1h); Dolmetscher: 24h + 2h.
// Pro Lauf wird je Empfänger höchstens die kleinste fällige Erinnerung gesendet (keine Doppelnachrichten bei kurzfristigen Buchungen).
const OFFSET_H: Record<string, number> = { "1w": 168, "24h": 24, "2h": 2, "1h": 1 };
const SLACK_H = 0.25;   // Cron läuft alle 10 Minuten
function dueKind(offsets: string[], h: number) {
  const ks = offsets.filter((k) => OFFSET_H[k] && h > 0 && h <= OFFSET_H[k] + SLACK_H).sort((a, b) => OFFSET_H[a] - OFFSET_H[b]);
  return ks[0] ?? "";
}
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
      const L = await userLang(uid), time = o.event_time ? String(o.event_time).slice(0, 5) : "";
      const lang = String(o.language ?? ""), addr = String(o.event_address ?? "").trim(), remote = isRemoteAddr(addr);
      const other = role === "client" ? (o.translator_name ? o.translator_name : "") : (o.client_name ? o.client_name : "");
      const text = say3(L, remindText(h, { day: deDay(String(o.order_date)), time, lang, addr, remote: remote ? (/video/i.test(addr) ? "video" : "phone") : "", other, client: role === "client" }));
      const rows: unknown[][] = [];
      if (app.web) rows.push([{ text: btn3(L, role === "client" ? BTN.contact : BTN.chat), web_app: { url: withParam(app.web, "startapp", role === "client" ? "anfragen" : "meine") } }]);
      if (addr && !remote) rows.push([{ text: btn3(L, BTN.route), url: "https://www.google.com/maps/search/?api=1&query=" + encodeURIComponent(addr) }]);
      const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", uid).maybeSingle();
      if (link?.telegram_id && BOT) {
        const r = await tg("sendMessage", { chat_id: link.telegram_id, text, ...(rows.length ? { reply_markup: { inline_keyboard: rows } } : {}), disable_web_page_preview: true });
        if (r.ok) out.telegram++;
      }
      const { data: pn } = await admin.from("profiles").select("notify_email").eq("id", uid).maybeSingle();
      if (pn?.notify_email === false) continue;   // Teil 178: Schalter „Per E-Mail“ in „Meine Karte“
      const { data: u } = await admin.auth.admin.getUserById(String(uid)).catch(() => ({ data: null as any }));
      const mail = u?.user?.email ?? "";
      if (mail && await sendMail(mail, remindSubj(h)[L ?? "de"], text + (app.web ? `\n\n${app.web}` : ""))) out.email++;
    }
  }
  return { ok: true, ...out };
}

// ---------- Teil 64: Geburtstag – Gutschein (SQL razom_birthday_run) und Glückwunsch per Telegram ----------
const eur = (n: unknown) => new Intl.NumberFormat("de-DE", { style: "currency", currency: "EUR" }).format(Number(n) || 0);
async function minOrder() {   // Teil 121: Mindestauftrag in Geschenk-Nachrichten
  const { data } = await admin.from("platform_settings").select("min_total_eur").limit(1).maybeSingle();
  const { data: a } = await admin.from("price_list").select("min_eur").eq("key", "alltagshilfe").maybeSingle();   // Teil 153: eigener Mindestbetrag
  const min = Number(data?.min_total_eur ?? 20), low = Number(a?.min_eur ?? 0);
  return eur(min) + (low > 0 && low < min ? ` (Alltagshilfe: ${eur(low)})` : "");
}
// Teil 122: Glückwunsch; die Karte als Bild zeichnet die App (Knopf), der Bot verschickt sie nicht von selbst
const GIFT_RE = /^gift_([0-9a-f]{32})$/;
async function giftHello(token: string, lang: Lang) {   // /start gift_…: Begrüßung für eingeladene Menschen; eingelöst wird erst in der App
  const { data: g } = await admin.rpc("razom_gift_peek", { p_token: token });
  const min = await minOrder(), a = eur(g?.amount), till = g?.expires_at ? deDay(String(g.expires_at)) : "";
  if (!g?.ok) return { ok: false, btn: "", text: {
    ru: "Эта ссылка на подарок уже использована или её срок истёк. Приложением RAZOM можно пользоваться и без неё.",
    uk: "Це посилання на подарунок уже використане або термін його дії минув. Застосунком RAZOM можна користуватися й без нього.",
    de: "Dieser Geschenk-Link wurde schon benutzt oder ist abgelaufen. Die RAZOM-App können Sie auch ohne ihn nutzen.",
  }[lang] };
  return { ok: true, btn: { ru: "🎁 Забрать подарок", uk: "🎁 Забрати подарунок", de: "🎁 Geschenk abholen" }[lang], text: {
    ru: `🎂 С днём рождения! RAZOM дарит вам ${a} на услуги переводчика.\n\nНажмите кнопку и войдите по номеру телефона, подарок сразу появится на вашем балансе. Забрать можно до ${till}. Минимальный заказ ${min}, подарок вычитается из цены. Заказывать что-либо не обязательно.`,
    uk: `🎂 З днем народження! RAZOM дарує вам ${a} на послуги перекладача.\n\nНатисніть кнопку й увійдіть за номером телефону, подарунок одразу з’явиться на вашому балансі. Забрати можна до ${till}. Мінімальне замовлення ${min}, подарунок віднімається від ціни. Замовляти щось не обов’язково.`,
    de: `🎂 Alles Gute zum Geburtstag! RAZOM schenkt Ihnen ${a} für Dolmetscherleistungen.\n\nTippen Sie auf den Knopf und melden Sie sich mit Ihrer Telefonnummer an, das Geschenk steht sofort auf Ihrem Konto. Abholen können Sie es bis ${till}. Mindestauftrag ${min}, das Geschenk wird vom Preis abgezogen. Eine Bestellung ist nicht nötig.`,
  }[lang] };
}
// Karte als Foto nur in den eigenen Telegram-Chat des angemeldeten Nutzers (von dort leitet er sie selbst weiter)
async function cardToMe(uid: string, q: Record<string, unknown>) {
  const b64 = typeof q.jpg === "string" ? q.jpg : "", caption = typeof q.caption === "string" ? q.caption.slice(0, 1000) : "";
  if (b64.length < 100 || b64.length > 1_400_000 || !/^\/9j\/[A-Za-z0-9+/]+=*$/.test(b64)) return { ok: false, description: "Bild ungültig." };
  const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", uid).maybeSingle();
  if (!link?.telegram_id) return { ok: false, description: "Telegram ist nicht verknüpft." };
  const f = new FormData();
  f.set("chat_id", String(link.telegram_id)); if (caption) f.set("caption", caption);
  f.set("photo", new Blob([Uint8Array.from(atob(b64), (c) => c.charCodeAt(0))], { type: "image/jpeg" }), "razom.jpg");
  const r = await fetch(`https://api.telegram.org/bot${BOT}/sendPhoto`, { method: "POST", body: f }).then((x) => x.json()).catch(() => null);
  return r?.ok ? { ok: true, result: { sent: true } } : { ok: false, description: "Telegram hat das Bild nicht angenommen." };
}
async function opinionNotify(uid: string) {   // Kunde hat seine Meinung gespeichert → Inhaber
  const { data: o } = await admin.from("client_opinions").select("*").eq("profile_id", uid).maybeSingle();
  if (!o || (o.notified_at && String(o.notified_at) >= String(o.updated_at))) return { ok: true, result: { sent: 0 } };
  const { data: p } = await admin.from("profiles").select("full_name").eq("id", uid).maybeSingle();
  const rec = { yes: "👍 порекомендует RAZOM", maybe: "🤔 возможно, порекомендует", no: "👎 не порекомендует" }[String(o.recommend)] ?? "";
  const text = [`⭐ Мнение о RAZOM`, `👤 ${String(p?.full_name ?? "–").slice(0, 120)}`, rec, o.body ? `💬 «${String(o.body)}»` : "", o.publish_ok ? "✅ Разрешает показать публично с именем" : "🔒 Только для вас, публиковать нельзя"].filter(Boolean).join("\n");
  let sent = 0;
  for (const chat of await adminChats()) if ((await tg("sendMessage", { chat_id: chat, text })).ok) sent++;
  await admin.from("client_opinions").update({ notified_at: new Date().toISOString() }).eq("profile_id", uid);
  return { ok: true, result: { sent } };
}
async function birthdayTellAdmins(g: any, told: boolean) {   // Inhaber sieht jeden Geburtstag und kann die Karte öffnen
  const kb = g.client_id ? await appKb("🎂 Открыть открытку", "bcard_" + g.client_id) : undefined;
  const text = `🎂 Сегодня день рождения: ${String(g.name ?? "").trim() || "клиент"}. Подарок ${eur(g.amount)} уже начислен до ${deDay(String(g.until ?? ""))}.\n${told ? "Бот поздравил в Telegram." : "Бот не смог написать. Откройте открытку и отправьте её сами."}`;
  for (const chat of await adminChats()) await tg("sendMessage", { chat_id: chat, text, ...(kb ? { reply_markup: kb } : {}) });
}
async function birthdaySweep() {
  const { data, error } = await admin.rpc("razom_birthday_run");
  if (error) return { ok: false, error: error.message };
  const out = { ok: true, date: data?.date, granted: (data?.granted ?? []).length, expired: data?.expired ?? 0, telegram: 0 };
  const app = await appTarget(), min = await minOrder();
  for (const g of data?.granted ?? []) {
    if (!g.id) { if (BOT) await birthdayTellAdmins(g, false); continue; }                 // Teil 66: Karte ohne App-Konto
    const { data: link } = await admin.from("telegram_links").select("telegram_id").eq("user_id", g.id).maybeSingle();
    if (!link?.telegram_id || !BOT) { if (BOT) await birthdayTellAdmins(g, false); continue; }
    const name = String(g.name ?? "").trim(), until = deDay(String(g.until ?? "")), amount = eur(g.amount);
    const L = await userLang(g.id), text = say3(L, birthday(name, amount, until, min));
    const kb = app.web ? { inline_keyboard: [[{ text: btn3(L, BTN.card), web_app: { url: withParam(app.web, "startapp", "kabinett") } }], [{ text: btn3(L, BTN.request), web_app: { url: withParam(app.web, "startapp", "anfrage") } }]] } : undefined;
    const r = await tg("sendMessage", { chat_id: link.telegram_id, text, ...(kb ? { reply_markup: kb } : {}), disable_web_page_preview: true });
    if (r.ok) out.telegram++;
    await birthdayTellAdmins(g, !!r.ok);
  }
  return out;
}

// Teil 229: Kunde / Profil löschen. Was gelöscht und was anonymisiert wird, entscheidet nur die Datenbank (mit den Rechten des angemeldeten Admins).
// Danach die Anmeldung mit dem Dienstschlüssel nachfassen: ganz löschen bzw. bei Belegen „soft delete“, damit E-Mail und Nummer sicher frei sind.
async function clientDelete(jwt: string, q: Record<string, unknown>) {
  const client = String(q.client ?? ""), profile = String(q.profile ?? "");
  if (!UUID_RE.test(client) && !UUID_RE.test(profile)) return { ok: false, reason: "missing" };
  const asAdmin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: `Bearer ${jwt}` } }, auth: { persistSession: false, autoRefreshToken: false } });
  const { data: r, error } = UUID_RE.test(client) ? await asAdmin.rpc("crm_client_delete", { p_client: client }) : await asAdmin.rpc("admin_delete_profile", { p_id: profile });
  if (error) { console.error("clientDelete", error.message); return { ok: false, reason: "server" }; }
  if (!r?.ok) return { ok: false, reason: String(r?.reason ?? "server") };
  let login = r.login_removed !== false;
  if (UUID_RE.test(String(r.uid ?? ""))) {
    const { error: de } = await admin.auth.admin.deleteUser(String(r.uid), r.mode === "anonymised");
    if (!de) login = true;
    else if (de.status !== 404) console.error("clientDelete auth", de.message);
  }
  return { ok: true, result: { ...r, login_removed: login } };
}

// Teil 82: Aufbewahrungsroutine – Datenbank (RPC) + Storage-Dateien über die Storage-API (SQL darf Storage nicht löschen)
async function retentionSweep() {
  const { data, error } = await admin.rpc("razom_retention_run");
  if (error) return { ok: false, error: error.message };
  const list: { bucket: string; name: string }[] = Array.isArray(data?.storage) ? data.storage : [];
  const byBucket = new Map<string, Set<string>>();
  for (const f of list) {
    if (!f || typeof f.bucket !== "string" || typeof f.name !== "string" || f.bucket !== "order-files") continue;   // nur Anhänge
    if (!byBucket.has(f.bucket)) byBucket.set(f.bucket, new Set());
    byBucket.get(f.bucket)!.add(f.name);
  }
  let removed = 0, failed = 0;
  for (const [bucket, names] of byBucket) {
    const all = [...names];
    for (let i = 0; i < all.length; i += 100) {
      const { data: rm, error: re } = await admin.storage.from(bucket).remove(all.slice(i, i + 100));
      if (re) { failed += Math.min(100, all.length - i); console.error("retention storage", re.message); }
      else removed += Array.isArray(rm) ? rm.length : 0;
    }
  }
  // Teil 183: Nachweise zu Beschwerden, deren Fall oder Konto es nicht mehr gibt
  const { data: df, error: de } = await admin.rpc("razom_dispute_orphans");
  if (de) console.error("retention dispute-files", de.message);
  const old = (Array.isArray(df) ? df : []).filter((x: unknown): x is string => typeof x === "string" && !!x);
  for (let i = 0; i < old.length; i += 100) {
    const { data: rm, error: re } = await admin.storage.from("dispute-files").remove(old.slice(i, i + 100));
    if (re) { failed += Math.min(100, old.length - i); console.error("retention dispute-files", re.message); } else removed += Array.isArray(rm) ? rm.length : 0;
  }
  // Teil 202: Belege ohne Ausgabe (gelöscht, ersetzt oder nie gespeichert)
  const { data: ef, error: ee } = await admin.rpc("razom_expense_orphans");
  if (ee) console.error("retention expense-receipts", ee.message);
  const gone = (Array.isArray(ef) ? ef : []).filter((x: unknown): x is string => typeof x === "string" && !!x);
  for (let i = 0; i < gone.length; i += 100) {
    const { data: rm, error: re } = await admin.storage.from("expense-receipts").remove(gone.slice(i, i + 100));
    if (re) { failed += Math.min(100, gone.length - i); console.error("retention expense-receipts", re.message); } else removed += Array.isArray(rm) ? rm.length : 0;
  }
  // Teil 217: Nachweise gelöschter Konten, die das Gerät beim Löschen nicht mehr entfernen konnte
  const { data: nf, error: ne } = await admin.rpc("razom_erased_files");
  if (ne) console.error("retention translator-docs", ne.message);
  const left = (Array.isArray(nf) ? nf : []).filter((x: unknown): x is string => typeof x === "string" && !!x);
  for (let i = 0; i < left.length; i += 100) {
    const { data: rm, error: re } = await admin.storage.from("translator-docs").remove(left.slice(i, i + 100));
    if (re) { failed += Math.min(100, left.length - i); console.error("retention translator-docs", re.message); } else removed += Array.isArray(rm) ? rm.length : 0;
  }
  const { data: web, error: we } = await admin.rpc("razom_web_request_cleanup");   // Teil 99: Web-Anfragen ohne Auftrag nach 180 Tagen
  if (we) console.error("retention web_request", we.message);
  return { ok: true, deleted: data?.deleted ?? {}, storage_removed: removed, storage_failed: failed, web_requests: web ?? 0 };
}

// ---------- Teil 99: öffentliche Anfrage auf der Website ohne Registrierung (POST ?web=request, ohne Anmeldung) ----------
// Spamschutz: verstecktes Feld, Mindestzeit, Größenlimit; Grenzen je IP/Telefon/gesamt und alle Pflichtprüfungen in der
// RPC razom_web_request (nur service_role). Antwort verrät nie, ob eine Telefonnummer schon Kunde ist.
async function webRequest(req: Request) {
  const c = await cleanJsonBody(req, 16 * 1024, false);
  if (!c.ok) return json({ ok: false, reason: "invalid" }, c.status);
  const b = c.body as Record<string, unknown>;
  if (str(b.hp, 200) || !(Number(b.ms) >= 2500)) {
    await securityLog(admin, req, "web_request_spam", "info", { fn: "telegram-bot" });
    return json({ ok: false, reason: "spam" }, 400);
  }
  const ip = clientIp(req);
  const { data, error } = await admin.rpc("razom_web_request", {
    p: {
      id: str(b.id, 36), name: str(b.name, 120), phone: str(b.phone, 20), email: str(b.email, 254), format: str(b.format, 10), city: str(b.city, 60), place: str(b.place, 100), /* Teil 130 */ description: typeof b.description === "string" ? b.description.slice(0, 1200) : "",
      language: str(b.language, 20), language_other: str(b.language_other, 40), no_appointment: b.no_appointment === true, /* Teil 131 */ date: str(b.date, 10), consent: b.consent === true, consent_version: str(b.consent_version, 20), health: b.health === true,
      time: str(b.time, 5), street: str(b.street, 120), zip: str(b.zip, 5), contact_via: str(b.contact_via, 10), contact_telegram: str(b.contact_telegram, 40),   // Teil 133
    },
    p_ip_hash: ip ? await hashKey(ip) : "",
  });
  if (error) { console.error("webRequest", error.message); return json({ ok: false, reason: "server" }, 500); }
  if (!data?.ok) {
    if (data?.reason === "rate") await securityLog(admin, req, "web_request_rate", "warn", { fn: "telegram-bot", scope: data.scope });
    return json({ ok: false, reason: String(data?.reason ?? "invalid") }, data?.reason === "rate" ? 429 : 400);
  }
  // Teil 133: Belegung prüfen. Ohne Secret oder bei einem Fehler der Tabelle läuft die Anfrage normal weiter.
  const id = str(b.id, 36).toLowerCase();
  if (!data.id) {   // Wiederholung nach Netzfehler: gleiche Antwort wie beim ersten Mal
    const { data: o } = await admin.from("orders").select("web_busy,web_consent_version").eq("id", id).maybeSingle();
    return json({ ok: true, busy: o?.web_busy === "belegt" && webCanHandOver(o) && await isMarket() });
  }
  const busy: Busy = await sheetBusy(Deno.env.get("GOOGLE_SHEET_CHECK_URL"), str(b.date, 10), str(b.time, 5));
  if (busy !== "aus") { const { error: be } = await admin.from("orders").update({ web_busy: busy }).eq("id", id); if (be) console.error("web_busy", be.message); }
  if (BOT) later(orderNotify("", "admin", id).catch((e) => console.error("webRequest notify", e)));
  return json({ ok: true, busy: !!BOT && busy === "belegt" && webCanHandOver({ web_consent_version: str(b.consent_version, 20) }) && await isMarket() });
}

// Teil 75: CORS nur für eigene Herkünfte (_shared/cors.ts), fremde Browser-Herkunft → 403
Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const url = new URL(req.url);

  // Einrichtung: GET ?setup=1 (öffentlich, idempotent – trägt nur die eigene URL ein, gibt kein Geheimnis preis)
  if (req.method === "GET") {
    if (url.searchParams.has("setup")) { ensured = null; const r = await ensureOnce(); let ai = "?"; try { const { data: c } = await admin.from("razom_cron_cfg").select("ai_state").eq("id", 1).maybeSingle(); ai = Deno.env.get("ANTHROPIC_API_KEY") ? String(c?.ai_state || "unbenutzt") : "no_key"; } catch { /* Migration Teil 107 fehlt */ } return json({ ok: r.webhook_ok === true, ...r, ai, mail: mailOn() }); }   // Teil 107: nur Status, kein Geheimnis
    return json({ ok: true, service: "razom-telegram-bot" });
  }
  if (req.method !== "POST") return json({ ok: false, description: "Nur POST" }, 405);

  // Teil 56: Erinnerungs-Cron
  if (url.searchParams.get("cron") === "reminders") {
    const sec = req.headers.get("x-razom-cron") ?? "";
    const { data: cfg } = await admin.from("razom_cron_cfg").select("secret").eq("id", 1).maybeSingle();
    if (!cfg?.secret || !sec || !safeEq(sec, String(cfg.secret))) return json({ ok: false }, 403);
    const rs: any = await reminderSweep();
    let grp = { posted: 0 }; try { if (BOT) grp = await autoGroupSweep(); } catch (e) { console.error("autoGroupSweep", e); }   // Teil 73
    let fb: any = { asked: 0 }; try { if (BOT) fb = await feedbackSweep(); } catch (e) { console.error("feedbackSweep", e); }   // Teil 95
    let dm: any = { taken: 0 }; try { dm = await dmSweep(); } catch (e) { console.error("dmSweep", e); }   // Teil 101
    let ad = { asked: 0 }; try { ad = await addrSweep(); } catch (e) { console.error("addrSweep", e); }   // Teil 119
    let pp: any = {}; try { pp = await prepaySweep(); } catch (e) { console.error("prepaySweep", e); }   // Teil 149
    try { pp.stripe_fees = await feeSweep(admin, Deno.env.get("STRIPE_SECRET_KEY") ?? ""); } catch (e) { console.error("feeSweep", e); }   // Teil 202
    let wd: any = {}; try { wd = await withdrawalSweep(); } catch (e) { console.error("withdrawalSweep", e); }   // Teil 172
    try { pp.support = await supportSweep(); } catch (e) { console.error("supportSweep", e); }   // Teil 219
    try { pp.receipts_mailed = await rcptSweep(); } catch (e) { console.error("rcptSweep", e); }   // Teil 230
    return json({ ...rs, ...pp, ...wd, group_posted: grp.posted, feedback_asked: fb.asked ?? 0, dm_taken: dm.taken, address_asked: ad.asked });
  }
  // Teil 82: Aufbewahrung (Art. 5 Abs. 1 lit. e DSGVO) – pg_cron täglich 03:15 UTC. Löscht abgelaufene Protokolle (RPC
  // razom_retention_run) und alte bzw. verwaiste Anhänge im Storage (order-files, > 180 Tage oder Konto gelöscht).
  if (url.searchParams.get("cron") === "retention") {
    const sec = req.headers.get("x-razom-cron") ?? "";
    const { data: cfg } = await admin.from("razom_cron_cfg").select("secret").eq("id", 1).maybeSingle();
    if (!cfg?.secret || !sec || !safeEq(sec, String(cfg.secret))) {
      await securityLog(admin, req, "cron_forbidden", "high", { fn: "telegram-bot", cron: "retention" });
      return json({ ok: false }, 403);
    }
    return json(await retentionSweep());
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

  if (url.searchParams.get("web") === "request") return await webRequest(req);   // Teil 99: vor der Anmeldung
  if (url.searchParams.get("web") === "address") return await webAddress(req);   // Teil 119: persönlicher Link
  if (url.searchParams.get("web") === "receipt") return await webReceipt(req);   // Teil 230: Link zum Beleg

  // Erster Aufruf nach Kaltstart: Webhook sicherstellen (wartet nicht)
  if (BOT) ensureOnce();

  // Admin-Proxy
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data } = jwt && !jwt.startsWith("sb_") ? await admin.auth.getUser(jwt) : { data: null };
  const user = data?.user;
  if (!user) return json({ ok: false, description: "Nicht angemeldet" }, 401);
  if (!(await rateOk(admin, `bot:user:${user.id}`, 60, 60))) return json({ ok: false, description: "Zu viele Anfragen. Bitte kurz warten." }, 429);   // Teil 79
  const { data: p } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
  let b: { method?: string; payload?: Record<string, unknown> };
  try { b = await req.json(); } catch { return json({ ok: false, description: "Ungültige Anfrage" }, 400); }
  const method = String(b?.method ?? "");
  if (method === "groupForward") {   // Teil 65: auch der zuständige Dolmetscher (Prüfung in groupForward)
    if (!BOT) return json({ ok: false, description: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" }, 500);
    return json(await groupForward(user.id, String(p?.role ?? ""), String(b?.payload?.orderId ?? ""), { force: b?.payload?.force === true }));
  }
  if (method === "orderClientNotify") {   // Teil 93: Admin informiert den Kunden (Preis / bestätigt / abgesagt)
    if (p?.role !== "admin") return json({ ok: false, description: "Nur für Administratoren" }, 403);
    if (!BOT) return json({ ok: true, result: { sent: false, reason: "no_bot" } });
    return json(await orderClientNotify(String(b?.payload?.orderId ?? "").slice(0, 64), String(b?.payload?.event ?? ""), String(b?.payload?.note ?? "")));
  }
  if (method === "addrLink" || method === "addrAsk") {   // Teil 119: Anschrift für Rechnung ab 250 € anfordern
    if (p?.role !== "admin") return json({ ok: false, description: "Nur für Administratoren" }, 403);
    return json(await addrAdmin(String(b?.payload?.orderId ?? "").slice(0, 64), method === "addrAsk"));
  }
  if (method === "orderNotify") {   // Teil 68: Kunde meldet seine neue Anfrage (einmalig) an die Admins
    if (!BOT) return json({ ok: true, result: { sent: 0 } });
    return json(await orderNotify(user.id, String(p?.role ?? ""), String(b?.payload?.orderId ?? "")));
  }
  if (method === "orderNotices") {   // Teil 149: nach Annahme, Rückgabe oder Ablehnung in der App sofort zustellen (Inhalt bestimmt nur die Datenbank)
    later(prepaySweep().catch((e) => console.error("orderNotices", e)));
    return json({ ok: true });
  }
  if (method === "aiChat") {   // Teil 81: „Schreiben, wie gewohnt“ in der App (Anfrage legt die App erst nach Bestätigung an)
    if (!(await rateOk(admin, `ai:user:${user.id}`, 40, 3600))) return json({ ok: false, description: "Zu viele Anfragen. Bitte später erneut versuchen." }, 429);
    return json(await aiChat(admin, b?.payload));
  }
  if (method === "dmSend") {   // Teil 101: Kunde schreibt im Chat der App
    const q = b?.payload ?? {};
    return json(await dmIncoming(user.id, { id: String(q.id ?? ""), text: typeof q.text === "string" ? q.text : "", orderId: String(q.orderId ?? "").slice(0, 64), lang: q.lang, local: typeof q.local === "boolean" ? q.local : undefined, intake: q.intake === true, urgent: q.urgent === true }, false));
  }
  if (method === "dmOwner") {   // Teil 120: Admin antwortet aus der App
    if (p?.role !== "admin") return json({ ok: false, description: "Nur für Administratoren" }, 403);
    const q = b?.payload ?? {}, uid = String(q.client ?? ""), id = String(q.id ?? ""), text = typeof q.text === "string" ? q.text.trim() : "";
    if (!UUID_RE.test(uid) || !UUID_RE.test(id) || !text) return json({ ok: false, reason: "invalid" });
    const o = await dmOrder(uid, String(q.orderId ?? "").slice(0, 64));
    const r = await dmOwnerSend(uid, text, o ? String(o.id) : null, id);
    return json(r.ok ? { ok: true, result: { watching: r.watching, pushed: r.pushed } } : { ok: false, reason: "server" });
  }
  if (method === "dmTick") return json({ ok: true, result: await dmSweep(user.id) });   // Teil 101: Wartezeit des eigenen Chats vorbei
  if (method === "aiIntake") {   // Teil 80: KI-Assistent im Formular „Neue Anfrage“ (Chat wird nicht gespeichert)
    if (!(await rateOk(admin, `ai:user:${user.id}`, 40, 3600))) return json({ ok: false, description: "Zu viele Anfragen. Bitte später erneut versuchen." }, 429);
    return json(await aiIntake(b?.payload));
  }
  if (method === "reminderWays") return json({ ok: true, result: { mail: mailOn(), telegram: !!BOT } });   // Teil 150: ist der E-Mail-Versand eingerichtet?
  if (method === "receiptFile") return json(await rcptGet(user.id, String(b?.payload?.id ?? "")));   // Teil 230: PDF des eigenen Belegs
  if (method === "receiptMail") return json(await rcptMail(user.id, String(b?.payload?.id ?? ""), str(b?.payload?.to, 200), b?.payload?.auto === true, str(b?.payload?.lang, 5)));   // Teil 230
  if (method === "reminderSend") {   // Teil 150: eigene Zustellung verschicken (Prüfung in reminderSend)
    if (!(await rateOk(admin, `remind:user:${user.id}`, 40, 86400))) return json({ ok: false, description: "Zu viele Anfragen. Bitte später erneut versuchen." }, 429);
    return json(await reminderSend(user.id, String(b?.payload?.id ?? "").slice(0, 40)));
  }
  if (method === "calBusy") return json(await calBusy(String(b?.payload?.date ?? "")));   // Teil 69: nur belegt ja/nein, keine Titel
  if (method === "pcrNotify") {   // Teil 66: Kunde meldet seinen eigenen Änderungsantrag an die Admins
    if (!BOT) return json({ ok: true, result: { sent: 0 } });
    return json(await pcrNotify(user.id, String(b?.payload?.id ?? "")));
  }
  if (method === "docReqNotify") {   // Teil 87: Kunde meldet seine Beleg-Anforderung an die Admins
    if (!BOT) return json({ ok: true, result: { sent: 0 } });
    return json(await cdrNotify(user.id, String(b?.payload?.id ?? "")));
  }
  if (method === "feedbackNotify") {   // Teil 95: Kunde hat in der App bewertet → Admins (nur eigener Auftrag, nur Änderungen)
    if (!BOT) return json({ ok: true, result: { sent: 0 } });
    const oid = String(b?.payload?.orderId ?? "").slice(0, 64);
    const { data: fo } = await admin.from("order_feedback").select("client_id").eq("order_id", oid).maybeSingle();
    if (!fo || String(fo.client_id) !== user.id) return json({ ok: false, description: "Nicht gefunden" }, 404);
    return json(await feedbackAdmins(oid));
  }
  if (method === "cardToMe") {   // Teil 122: Geburtstagskarte als Foto in den eigenen Chat
    if (!BOT) return json({ ok: false, description: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" }, 500);
    if (!(await rateOk(admin, `card:user:${user.id}`, 20, 3600))) return json({ ok: false, description: "Zu viele Anfragen. Bitte später erneut versuchen." }, 429);
    return json(await cardToMe(user.id, b?.payload ?? {}));
  }
  if (method === "opinionNotify") return json(BOT ? await opinionNotify(user.id) : { ok: true, result: { sent: 0 } });   // Teil 122
  if (method === "subRequest") {   // Teil 71: Kunde möchte ein Abo (z. B. im Pilot ohne Online-Zahlung)
    if (!BOT) return json({ ok: true, result: { sent: 0 } });
    return json(await subRequest(user.id, String(b?.payload?.plan ?? "").slice(0, 30)));
  }
  if (p?.role !== "admin") return json({ ok: false, description: "Nur für Administratoren" }, 403);
  if (method === "pcrDecide") {   // Teil 66: Entscheidung aus der Admin-App (Bot benachrichtigt Kunde und aktualisiert Admin-Nachrichten)
    const { data: res, error } = await admin.rpc("razom_pcr_decide_v", { p_id: String(b?.payload?.id ?? ""), p_ver: Number(b?.payload?.ver) || 0, p_approve: b?.payload?.approve === true, p_actor: user.id, p_via: "app" });
    if (error) return json({ ok: false, description: error.message }, 400);
    if (BOT) await pcrAfter(res, "App");
    return json({ ok: !!res?.ok, result: res, description: res?.ok ? "" : String(res?.reason ?? "") });
  }
  if (method === "couponNotify") { if (!BOT) return json({ ok: true, result: { sent: false, reason: "no_bot" } }); return json(await couponNotify(String(b?.payload?.id ?? ""))); }   // Teil 66
  if (method === "docReqDone") { if (!BOT) return json({ ok: true, result: { sent: false, reason: "no_bot" } }); return json(await cdrFinish(String(b?.payload?.id ?? ""), "App")); }   // Teil 87
  if (method === "subOffer") { if (!BOT) return json({ ok: true, result: { sent: false, reason: "no_bot" } }); return json(await subOffer(String(b?.payload?.clientId ?? ""))); }   // Teil 71
  if (method === "clientDelete") return json(await clientDelete(jwt, b?.payload ?? {}));   // Teil 229
  if (method === "ping") return json({ ok: true, result: { configured: !!BOT } });
  if (!BOT) return json({ ok: false, description: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" }, 500);
  if (method === "orderHandover") return json(await hoCreate(String(b?.payload?.orderId ?? ""), []));   // Teil 103
  if (method === "groupInvite") return json(await groupInvite(String(b?.payload?.text ?? ""), b?.payload?.pin === true));   // Teil 95
  if (method === "feedbackSweep") return json({ ok: true, result: await feedbackSweep() });   // Teil 95: Admin-Testlauf
  if (method === "reminderSweep") return json({ ok: true, result: await reminderSweep() });   // Teil 56: Admin-Testlauf
  if (method === "birthdaySweep") return json({ ok: true, result: await birthdaySweep() });   // Teil 64: Admin-Testlauf
  if (method === "aiStatus") {   // Teil 107: Einstellungen → 💬 Chat
    const { data: c } = await admin.from("razom_cron_cfg").select("ai_state,ai_state_at").eq("id", 1).maybeSingle();
    return json({ ok: true, result: { state: Deno.env.get("ANTHROPIC_API_KEY") ? String(c?.ai_state ?? "") : "no_key", at: c?.ai_state_at ?? null } });
  }
  if (method === "setupWebhook") { appCache = null; ensured = null; return json({ ok: true, result: await ensureWebhook(true) }); }
  if (!ALLOWED.has(method)) return json({ ok: false, description: "Methode nicht erlaubt" }, 400);
  try { return json(await tg(method, b?.payload ?? {}), 200); }
  catch { return json({ ok: false, description: "Telegram ist nicht erreichbar" }, 502); }
}, "GET, POST, OPTIONS", "authorization, apikey, content-type, x-client-info"));
