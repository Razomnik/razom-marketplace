// supabase/functions/telegram-auth/index.ts
// RAZOM · Teil 48: Anmeldung und Konto-Verknüpfung in der Telegram Mini App
//
// Prüft die initData-Signatur von Telegram SERVERSEITIG (HMAC-SHA-256 mit dem Bot-Token) und
//   mode "login":  meldet ein bereits verknüpftes Konto an (Einmal-Token → supabase.auth.verifyOtp im Browser)
//   mode "link":   verknüpft das angemeldete RAZOM-Konto (Authorization: Bearer <access_token>) mit dem Telegram-Konto
//   mode "unlink": hebt die Verknüpfung auf
//   mode "guest":  Teil 54 – Anfrage ohne Registrierung: legt nach ausdrücklicher Zustimmung (consent: true) ein schlankes
//                  Auftraggeber-Konto an (nur Telegram-ID, Vorname, Zeitpunkt und Version der Zustimmung; keine E-Mail,
//                  kein Telefon) und meldet es an. Bereits verknüpfte Konten werden nur angemeldet.
//   mode "phone":  Teil 66 – Anmeldung per Telefonnummer. Die Nummer kommt signiert aus Telegram.WebApp.requestContact
//                  (contact = signierte Antwort, Prüfung wie initData) oder aus dem Bot-Chat (Kontakt geteilt →
//                  telegram_phone_verifications). Die Nummer wird normalisiert (+49…/+380…) und mit der Kundenkartei
//                  (public.clients) abgeglichen: Tarif, Empfehlungen, DSGVO-Status werden übernommen. Mehrere Karten mit
//                  derselben Nummer (Familie) → Auswahl (choose). Gesperrte Karten (Hausverbot) werden nicht angemeldet.
//   mode "admin":  Teil 66 – Knopf „Admin-Panel“: meldet das Admin-Konto an, das dieser Telegram-ID zugeordnet ist (admin_telegram).
//                  Teil 69: auch über verknüpftes Admin-Konto; Benutzername/Telefon nur einmalig als Start-Kennung (admin_bootstrap).
//   mode "admin_bind": angemeldeter Admin ordnet die eigene Telegram-ID seinem Admin-Konto zu.
//   mode "web_start":  Teil 79 – installierte App / Browser ohne Telegram: legt eine Anmeldeanfrage an (5 Min. gültig) und
//                      gibt id + Geheimnis zurück. Die App öffnet t.me/<bot>?start=wl_<id>; der Nutzer bestätigt im Bot.
//   mode "web_poll":   Teil 79 – die App fragt mit id + Geheimnis nach; nach Bestätigung genau einmal den Einmal-Token.
// Teil 79: Rate Limiting je IP (gehasht) und je Telegram-ID, Sicherheits-Header über _shared/cors.ts.
// Teil 90: web_start gibt zusätzlich eine zweistellige Zahl (code) zurück, die im Bot gewählt werden muss (Zahlenabgleich);
//   Auswahl einer Karte bei gemeinsamer Nummer (choose) wird im Sicherheitsprotokoll vermerkt.
// Teil 82: initData höchstens 1 Std. alt (auth_date), nicht mehr als 60 s in der Zukunft; Prüfung als reine Funktion
//   verifyTelegramInitData (_shared/validate.ts, Unit-Tests in tests/unit/). Body max. 16 KB, alle Felder streng geprüft.
//   Sicherheitsprotokoll (securityLog): falsche Signatur / abgelaufene initData ('auth_failed'), Rate Limit ('rate_limited').
// Der Bot-Token verlässt nie den Server.
//
// Secrets (Supabase → Edge Functions → Secrets): TELEGRAM_BOT_TOKEN (von @BotFather), optional SITE_URL (für CORS)
// SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY setzt Supabase automatisch.
// Deploy: supabase functions deploy telegram-auth --no-verify-jwt   (Prüfung erfolgt hier im Code)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";
import { withCors } from "../_shared/cors.ts";
import { ipRateOk, rateOk, safeEqual, securityLog, tooMany } from "../_shared/security.ts";
import { cleanJsonBody, isOrderId, oneOf, str, toHex, verifyTelegramInitData } from "../_shared/validate.ts";

const BOT = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const MAX_AGE_S = 3600;                            // Teil 82: initData älter als 1 Std. wird abgelehnt (Schutz vor Wiederverwendung)
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const cors = { "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const enc = new TextEncoder();

const hex = toHex;

// https://core.telegram.org/bots/webapps#validating-data-received-via-the-mini-app
// Teil 82: Prüfung in _shared/validate.ts (rein, getestet).
async function checkSigned(raw: string, maxAge: number) {
  const r = await verifyTelegramInitData(raw, BOT, maxAge, Math.floor(Date.now() / 1000));
  return r.ok ? r.params : null;
}
type TgUser = { id: number; username: string; firstName: string; startParam: string };
async function verifyInitData(initData: string): Promise<{ tg: TgUser; reason?: undefined } | { tg?: undefined; reason: string }> {
  const r = await verifyTelegramInitData(initData, BOT, MAX_AGE_S, Math.floor(Date.now() / 1000));
  if (!r.ok) return { reason: r.reason };
  const p = r.params;
  let user: { id?: number; username?: string; first_name?: string; language_code?: string } | null = null;
  try { user = JSON.parse(p.get("user") ?? "null"); } catch { user = null; }
  if (!user || !Number.isSafeInteger(user.id)) return { reason: "no_user" };
  return { tg: { id: user.id as number, username: String(user.username ?? "").slice(0, 64), firstName: String(user.first_name ?? "").replace(/[\u0000-\u001f<>]/g, "").trim().slice(0, 60), startParam: String(p.get("start_param") ?? "").slice(0, 64) } };
}

async function sessionUser(req: Request) {
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt || jwt.startsWith("sb_")) return null;    // Publishable Key ist kein Nutzer-Token
  const { data } = await admin.auth.getUser(jwt);
  return data?.user ?? null;
}

// ---------- Teil 54: Gastkonto für die Anfrage aus Telegram (ohne Registrierung) ----------
const CONSENT_VERSION = "2026-12-01";
async function createGuest(tg: { id: number; username: string; firstName: string }, b: { consent?: boolean; consent_version?: string }, now: string)
  : Promise<{ uid: string } | { error: string; status: number }> {
  if (b.consent !== true) return { error: "Bitte stimmen Sie zuerst AGB und Datenschutzerklärung zu.", status: 400 };
  const { data: ps } = await admin.from("platform_settings").select("*").limit(5);
  const set = (ps ?? [])[0] as Record<string, unknown> | undefined;
  if (set && set.tg_guest_requests === false) return { error: "Anfragen ohne Registrierung sind derzeit ausgeschaltet. Bitte registrieren Sie sich.", status: 403 };
  const pilot = (ps ?? []).some((r: any) => r.pilot_mode === true);
  const pilotOk = !pilot || !set || set.tg_guest_pilot !== false;
  // Kein echtes Postfach: reservierte Domain .invalid (RFC 2606) – es werden keine E-Mails dorthin gesendet.
  const email = `tg-${tg.id}@telegram.razom.invalid`;
  const name = tg.firstName || "Telegram";
  let uid = "";
  const { data: cu, error: ce } = await admin.auth.admin.createUser({ email, email_confirm: true, user_metadata: { role: "client", full_name: name, tg_guest: true } });
  if (cu?.user?.id) uid = cu.user.id;
  else {
    // Konto existiert schon (z. B. Verknüpfung später aufgehoben): wiederverwenden
    const { data: ex } = await admin.from("profiles").select("id").eq("email", email).maybeSingle();
    if (!ex?.id) return { error: "Gastkonto konnte nicht angelegt werden" + (ce?.message ? `: ${ce.message}` : ""), status: 500 };
    uid = ex.id;
  }
  const prof = {
    id: uid, email, role: "client", full_name: name, is_verified: true,
    is_tg_guest: true, guest_consent_at: now, guest_consent_version: String(b.consent_version || CONSENT_VERSION).slice(0, 20),
    ...(pilotOk ? { pilot_access: true } : {}),
  };
  // Teil 158: gibt es das Profil schon, bleiben Rolle, Name und Prüfstatus unverändert
  const { data: old } = cu?.user?.id ? { data: null } : await admin.from("profiles").select("role").eq("id", uid).maybeSingle();
  const { error: pe } = old && old.role !== "client" ? { error: null } : await admin.from("profiles").upsert(prof, { onConflict: "id" });
  if (pe) {
    if (cu?.user?.id) await admin.auth.admin.deleteUser(uid).catch(() => {});
    return { error: "Gastkonto konnte nicht angelegt werden: " + pe.message, status: 500 };
  }
  const { error: le } = await admin.from("telegram_links").upsert({ user_id: uid, telegram_id: tg.id, telegram_username: tg.username, linked_at: now, last_login_at: now }, { onConflict: "user_id" });
  if (le) return { error: le.message, status: 500 };
  return { uid };
}


// ---------- Teil 66: Anmeldung per Telefonnummer ----------
const BLOCKED_MSG = "Die Anmeldung ist für diese Nummer nicht möglich. Bitte wenden Sie sich direkt an RAZOM. / Вход для этого номера невозможен. Пожалуйста, свяжитесь с RAZOM напрямую.";
// Signierte Antwort von Telegram.WebApp.requestContact (gleiches Verfahren wie initData) – nur der eigene Kontakt zählt
async function verifyContact(raw: string, tgId: number) {
  const p = await checkSigned(String(raw ?? ""), 3600);
  if (!p) return null;
  let c: { user_id?: number; phone_number?: string; first_name?: string; last_name?: string } | null = null;
  try { c = JSON.parse(p.get("contact") ?? "null"); } catch { c = null; }
  if (!c || Number(c.user_id) !== tgId || !c.phone_number) return null;
  return { phone: String(c.phone_number), first: String(c.first_name ?? ""), last: String(c.last_name ?? "") };
}
const clean = (s: unknown, n: number) => String(s ?? "").replace(/[\u0000-\u001f<>]/g, "").trim().slice(0, n);
const shortName = (s: string) => { const [a, ...r] = String(s).trim().split(/\s+/); return a + (r.length ? " " + r[r.length - 1].charAt(0) + "." : ""); };

// Schlankes Konto für eine Telegram-ID (ohne echte E-Mail, RFC 2606 .invalid).
// Teil 158: want = gewählte Rolle, gilt nur für ein neues Konto; ein bestehendes Profil behält seine Rolle.
type NewRole = "client" | "translator";
async function ensureTgAccount(tg: { id: number; username: string }, name: string, extra: Record<string, unknown>, want: NewRole): Promise<{ uid: string; role: string } | { error: string; status: number }> {
  const email = `tg-${tg.id}@telegram.razom.invalid`;
  let uid = "";
  const { data: cu, error: ce } = await admin.auth.admin.createUser({ email, email_confirm: true, user_metadata: { role: want, full_name: name, tg_guest: want === "client" } });
  if (cu?.user?.id) uid = cu.user.id;
  else {
    const { data: ex } = await admin.from("profiles").select("id, role").eq("email", email).maybeSingle();
    if (!ex?.id) return { error: "Konto konnte nicht angelegt werden" + (ce?.message ? `: ${ce.message}` : ""), status: 500 };
    uid = ex.id;
    if (ex.role !== "client") return { uid, role: String(ex.role) };   // Dolmetscher oder Admin: nichts überschreiben
    want = "client";
  }
  const { data: ps } = await admin.from("platform_settings").select("*").limit(5);
  const set = (ps ?? [])[0] as Record<string, unknown> | undefined;
  const pilot = (ps ?? []).some((r: any) => r.pilot_mode === true);
  const pilotOk = !pilot || !set || set.tg_guest_pilot !== false;
  const { error: pe } = await admin.from("profiles").upsert({ id: uid, email, role: want, full_name: name, is_verified: want === "client", is_tg_guest: want === "client",
    ...(want === "translator" ? { phone_verified: true } : {}), ...(pilotOk ? { pilot_access: true } : {}), ...extra }, { onConflict: "id" });
  if (pe) {
    if (cu?.user?.id) await admin.auth.admin.deleteUser(uid).catch(() => {});
    return { error: "Konto konnte nicht angelegt werden: " + pe.message, status: 500 };
  }
  return { uid, role: want };
}
async function tokenFor(uid: string, tg: { id: number; username: string }, extra: Record<string, unknown> = {}) {
  const { data: u } = await admin.auth.admin.getUserById(uid);
  const email = u?.user?.email;
  if (!email || u?.user?.banned_until) return json({ ok: true, linked: false });
  const { data: gl, error: ge } = await admin.auth.admin.generateLink({ type: "magiclink", email });
  const tokenHash = gl?.properties?.hashed_token;
  if (ge || !tokenHash) return json({ error: "Anmeldung fehlgeschlagen" }, 500);
  return json({ ok: true, linked: true, token_hash: tokenHash, ...extra });
}
// Teil 69: Admin-Zuordnung – maßgeblich ist allein die numerische Telegram-ID (admin_telegram) bzw. ein verknüpftes
// Konto mit Rolle admin. Benutzername (aus der SIGNIERTEN initData) oder per Telegram bestätigte Telefonnummer
// (telegram_phone_verifications: nur eigener, signierter Kontakt) dienen NUR einmalig als Start-Kennung (admin_bootstrap):
// Beim ersten Treffer wird die ID festgelegt; danach gibt ein (neu vergebener) Benutzername keinen Zugang mehr.
async function isAdminProfile(pid: unknown) {
  if (!pid) return false;
  const { data } = await admin.from("profiles").select("role").eq("id", String(pid)).maybeSingle();
  return data?.role === "admin";
}
async function pinAdminTg(tgId: number, pid: string) {
  await admin.from("admin_telegram").upsert({ telegram_id: tgId, profile_id: pid }, { onConflict: "telegram_id" });
  await admin.from("admin_bootstrap").update({ pinned_tg_id: tgId, pinned_at: new Date().toISOString() }).is("pinned_tg_id", null);
}
async function isAdminTg(tg: { id: number; username?: string }) {
  try {
    const { data: at } = await admin.from("admin_telegram").select("profile_id").eq("telegram_id", tg.id).maybeSingle();
    if (await isAdminProfile(at?.profile_id)) return String(at!.profile_id);
    const { data: tl } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tg.id).maybeSingle();
    if (await isAdminProfile(tl?.user_id)) { await pinAdminTg(tg.id, String(tl!.user_id)); return String(tl!.user_id); }
    const { data: boot } = await admin.from("admin_bootstrap").select("kind,value").is("pinned_tg_id", null);
    if (!boot?.length) return "";
    const un = String(tg.username ?? "").toLowerCase();
    let hit = !!un && boot.some((r: any) => r.kind === "tg_username" && String(r.value).toLowerCase() === un);
    if (!hit && boot.some((r: any) => r.kind === "phone")) {
      const { data: v } = await admin.from("telegram_phone_verifications").select("phone").eq("telegram_id", tg.id).maybeSingle();
      hit = !!v?.phone && boot.some((r: any) => r.kind === "phone" && r.value === v.phone);
    }
    if (!hit) return "";
    const { data: ad } = await admin.from("profiles").select("id").eq("role", "admin").order("created_at", { ascending: true, nullsFirst: false }).limit(1).maybeSingle();
    if (!ad?.id) return "";
    await pinAdminTg(tg.id, String(ad.id));
    return String(ad.id);
  } catch { return ""; }
}

async function phoneLogin(tg: { id: number; username: string; firstName: string; startParam: string }, b: Record<string, unknown>, now: string) {
  const { data: had } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tg.id).maybeSingle();
  if (had?.user_id) {
    // Teil 87: Konto ist schon verbunden – neu geteilte Nummer vermerken (Trigger verknüpft eine Bestandskarte mit Einwilligung)
    if (b.contact) {
      const c = await verifyContact(String(b.contact), tg.id);
      const { data: n } = c ? await admin.rpc("razom_phone_norm", { p: c.phone }) : { data: null };
      if (n) await admin.from("telegram_phone_verifications").upsert({ telegram_id: tg.id, phone: n, first_name: clean(c!.first, 60), last_name: clean(c!.last, 60), verified_at: now }, { onConflict: "telegram_id" });
    }
    try { await admin.rpc("razom_client_autolink", { p_profile: String(had.user_id) }); } catch { /* optional */ }
    return tokenFor(String(had.user_id), tg, { start_param: tg.startParam, admin: !!(await isAdminTg(tg)) });
  }
  // 1. Nummer: signierter Kontakt aus der Mini App, sonst vom Bot bestätigt (Kontakt im Chat geteilt, max. 2 Std. alt)
  let phone = "", first = tg.firstName, last = "";
  if (b.contact) { const c = await verifyContact(String(b.contact), tg.id); if (c) { phone = c.phone; first = c.first || first; last = c.last; } }
  if (!phone) {
    const { data: v } = await admin.from("telegram_phone_verifications").select("*").eq("telegram_id", tg.id).gte("verified_at", new Date(Date.now() - 2 * 3600e3).toISOString()).maybeSingle();
    if (v?.phone) { phone = String(v.phone); first = String(v.first_name || first); last = String(v.last_name || ""); }
  }
  if (!phone) return json({ ok: true, need_phone: true });
  const { data: norm } = await admin.rpc("razom_phone_norm", { p: phone });
  if (!norm) return json({ error: "Telefonnummer ungültig / Номер телефона некорректен" }, 400);
  await admin.from("telegram_phone_verifications").upsert({ telegram_id: tg.id, phone: norm, first_name: clean(first, 60), last_name: clean(last, 60), verified_at: now }, { onConflict: "telegram_id" });
  // 2. Kundenkartei
  const { data: cands } = await admin.rpc("razom_phone_candidates", { p_phone: norm });
  const all = (cands ?? []) as { id: string; full_name: string; linked: boolean; blocked: boolean; gdpr: boolean }[];
  const open = all.filter((c) => !c.linked);
  let chosen: typeof all[number] | null = null;
  if (b.choose) {
    chosen = open.find((c) => c.id === String(b.choose)) ?? null;
    if (!chosen) return json({ error: "Auswahl ungültig / Неверный выбор" }, 400);
    // Teil 90: gemeinsame Nummer (Familie) – Auswahl der Karte nachvollziehbar protokollieren (Admin: Sicherheitsprotokoll)
    await securityLog(admin, null, "phone_choose", "info", { fn: "telegram-auth", client_id: chosen.id, telegram_id: tg.id, options: open.length });
  }
  else if (open.length === 1) chosen = open[0];
  else if (open.length > 1) {
    const sel = open.filter((c) => !c.blocked);
    if (!sel.length) return json({ error: BLOCKED_MSG, blocked: true }, 403);
    if (sel.length === 1) chosen = sel[0];
    else return json({ ok: true, choose: sel.map((c) => ({ id: c.id, label: shortName(c.full_name) })) });
  } else if (all.length) {
    return json({ error: "Diese Nummer ist bereits mit einem anderen Telegram-Konto verbunden. Bitte schreiben Sie uns. / Этот номер уже привязан к другому Telegram-аккаунту. Напишите нам, пожалуйста." }, 409);
  }
  if (chosen?.blocked) return json({ error: BLOCKED_MSG, blocked: true }, 403);
  if (b.consent !== true && !(chosen && chosen.gdpr)) return json({ ok: true, need_consent: true, known: !!chosen });
  // 3. Konto + Verknüpfung
  const name = chosen?.full_name || clean([first, last].filter(Boolean).join(" "), 120) || "Telegram";
  const made = await ensureTgAccount(tg, name, { phone: norm, ...(b.consent === true ? { guest_consent_at: now, guest_consent_version: String(b.consent_version || CONSENT_VERSION).slice(0, 20) } : {}) },
    !chosen && b.role === "translator" ? "translator" : "client");   // Teil 158: wer schon in der Kundenkartei steht, bleibt Kunde
  if ("error" in made) return json({ error: made.error }, made.status);
  const { error: le } = made.role === "client" ? await admin.rpc("razom_client_link", { p_client: chosen?.id ?? null, p_profile: made.uid, p_phone: norm, p_name: name, p_consent: b.consent === true }) : { error: null };
  if (le) return json({ error: "Verknüpfung fehlgeschlagen: " + le.message }, 500);
  const { error: te } = await admin.from("telegram_links").upsert({ user_id: made.uid, telegram_id: tg.id, telegram_username: tg.username, linked_at: now, last_login_at: now }, { onConflict: "user_id" });
  if (te) return json({ error: te.message }, 500);
  return tokenFor(made.uid, tg, { start_param: tg.startParam, known: !!chosen && made.role === "client", admin: !!(await isAdminTg(tg)) });
}

// ---------- Teil 79: Anmeldung in der installierten App über @RazomApp (ohne Telegram Mini App) ----------
const sha = async (s: string) => hex(new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(s))));
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
async function botName() {
  try {
    const { data } = await admin.from("platform_settings").select("*").limit(5);
    for (const s of data ?? []) { const n = String((s as any).telegram_bot_username ?? "").replace(/^@/, "").trim(); if (/^[A-Za-z0-9_]{5,64}$/.test(n)) return n; }
  } catch { /* Standard */ }
  return "RazomApp";
}
function deviceOf(req: Request, b: Record<string, unknown>) {
  const ua = String(req.headers.get("user-agent") ?? "");
  const os = /iPhone|iPad/.test(ua) ? "iPhone/iPad" : /Android/.test(ua) ? "Android" : /Windows/.test(ua) ? "Windows" : /Mac OS/.test(ua) ? "Mac" : /Linux/.test(ua) ? "Linux" : "";
  const br = /CriOS|Chrome/.test(ua) && !/Edg/.test(ua) ? "Chrome" : /Edg/.test(ua) ? "Edge" : /Firefox|FxiOS/.test(ua) ? "Firefox" : /Safari/.test(ua) ? "Safari" : "";
  const app = b.standalone === true ? "App" : "Browser";
  return [os, br, app].filter(Boolean).join(" · ").slice(0, 80);
}
async function webStart(req: Request, b: Record<string, unknown>) {
  if (!(await ipRateOk(admin, req, "wl-start", 10, 600))) {   // max. 10 neue Anfragen je IP in 10 Min.
    await securityLog(admin, req, "rate_limited", "warn", { fn: "telegram-auth", scope: "wl-start" });
    return tooMany(cors);
  }
  const secret = hex(crypto.getRandomValues(new Uint8Array(32)));
  // Teil 90: Zahlenabgleich gegen Consent-Phishing – die App zeigt die Zahl, im Bot muss genau sie gewählt werden
  const code = 10 + (crypto.getRandomValues(new Uint32Array(1))[0] % 90);
  const { data, error } = await admin.from("tg_web_logins").insert({ secret_hash: await sha(secret), device: deviceOf(req, b), code, ...(b.role === "translator" ? { role: "translator" } : {}) }).select("id, expires_at").single();
  if (error || !data) return json({ error: "Anmeldung derzeit nicht möglich" + (error ? ": " + error.message : "") }, 500);
  return json({ ok: true, id: data.id, secret, code, bot: await botName(), expires_at: data.expires_at });
}
async function webPoll(req: Request, b: Record<string, unknown>) {
  const id = typeof b.id === "string" ? b.id : "", secret = typeof b.secret === "string" ? b.secret : "";
  if (!UUID_RE.test(id) || !/^[0-9a-f]{64}$/.test(secret)) return json({ error: "Ungültige Anfrage" }, 400);
  if (!(await rateOk(admin, `wl-poll:${id}`, 200, 300))) {
    await securityLog(admin, req, "rate_limited", "warn", { fn: "telegram-auth", scope: "wl-poll" });
    return tooMany(cors);
  }
  const { data: r } = await admin.from("tg_web_logins").select("*").eq("id", id).maybeSingle();
  if (!r || !safeEqual(String(r.secret_hash), await sha(secret))) return json({ error: "Anmeldeanfrage unbekannt" }, 404);
  if (r.status === "denied") return json({ ok: false, denied: true });
  if (r.status === "used") return json({ ok: false, used: true });
  if (new Date(r.expires_at).getTime() < Date.now() && r.status !== "ready") return json({ ok: false, expired: true });
  if (r.status !== "ready" || !r.token_hash) return json({ ok: true, pending: true });
  // genau einmal abholen: nur wenn der Status noch „ready“ ist
  const { data: upd } = await admin.from("tg_web_logins").update({ status: "used", token_hash: null }).eq("id", id).eq("status", "ready").select("id");
  if (!upd?.length) return json({ ok: false, used: true });
  if (new Date(r.expires_at).getTime() + 60_000 < Date.now()) return json({ ok: false, expired: true });
  return json({ ok: true, linked: true, token_hash: r.token_hash });
}

const MODES = ["login", "link", "unlink", "guest", "phone", "admin", "admin_bind", "web_start", "web_poll"] as const;
type Body = { mode: string; init_data: string; ping: boolean; consent: boolean; consent_version: string; contact: string; choose: string; id: string; secret: string; standalone: boolean; role: NewRole };

// Teil 75: CORS nur für eigene Herkünfte (_shared/cors.ts), fremde Browser-Herkunft → 403
Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);
  // Teil 82: Body max. 16 KB, nur JSON-Objekt; jedes Feld wird typ- und längengeprüft übernommen
  const parsed = await cleanJsonBody(req, 16 * 1024, false);
  if (!parsed.ok) return json({ error: parsed.error }, parsed.status);
  const raw = parsed.body;
  const mode = oneOf(raw.mode, MODES) ?? "login";   // unbekannte/fehlende Art = Anmeldung (wie bisher)
  const b: Body = {
    mode, ping: raw.ping === true,
    init_data: typeof raw.init_data === "string" ? raw.init_data : "",            // Länge prüft verifyTelegramInitData
    consent: raw.consent === true, consent_version: str(raw.consent_version, 20),
    contact: typeof raw.contact === "string" && raw.contact.length <= 8192 ? raw.contact : "",
    choose: isOrderId(raw.choose) ? raw.choose : (raw.choose ? "-" : ""),           // ungültige Auswahl → „Auswahl ungültig“
    id: raw.id as string, secret: raw.secret as string, standalone: raw.standalone === true,
    role: oneOf(raw.role, ["client", "translator"] as const) ?? "client",             // Teil 158: nie admin; gilt nur für neue Konten
  };
  if (b.ping) return json({ ok: true, configured: !!BOT });
  if (!BOT) return json({ error: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" }, 500);
  // Teil 79: Grundschutz gegen Spam und Durchprobieren – je IP 60 Anfragen pro Minute
  if (!(await ipRateOk(admin, req, "auth", 60, 60))) {
    await securityLog(admin, req, "rate_limited", "warn", { fn: "telegram-auth", scope: "ip" });
    return tooMany(cors);
  }
  if (b.mode === "web_start") return webStart(req, b as Record<string, unknown>);
  if (b.mode === "web_poll") return webPoll(req, b as Record<string, unknown>);
  const vr = await verifyInitData(b.init_data);
  if (!vr.tg) {
    // Teil 82: nur echte Auffälligkeiten protokollieren (fehlende initData außerhalb von Telegram ist normal)
    if (vr.reason !== "empty") {
      const sev = vr.reason === "bad_signature" || vr.reason === "future" ? "warn" : "info";
      await securityLog(admin, req, "auth_failed", sev, { fn: "telegram-auth", reason: vr.reason, mode: b.mode });
    }
    return json({ error: "Telegram-Daten ungültig oder abgelaufen", reason: vr.reason === "expired" ? "expired" : undefined }, 401);
  }
  const tg = vr.tg;
  if (!(await rateOk(admin, `auth:tg:${tg.id}`, 20, 60))) {
    await securityLog(admin, req, "rate_limited", "warn", { fn: "telegram-auth", scope: "tg" });
    return tooMany(cors);
  }
  const now = new Date().toISOString();

  if (b.mode === "phone") return phoneLogin(tg, b as Record<string, unknown>, now);   // Teil 66
  if (b.mode === "admin") {                                                          // Teil 66/69: Knopf „Admin-Panel“
    const pid = await isAdminTg(tg);                                                // prüft die Rolle admin selbst
    if (!pid) return json({ error: "Kein Admin-Zugang für dieses Telegram-Konto. / Нет доступа администратора для этого Telegram-аккаунта." }, 403);
    return tokenFor(pid, tg, { admin: true });
  }
  if (b.mode === "admin_bind") {                                                     // Teil 66: eigene Telegram-ID zuordnen
    const user = await sessionUser(req);
    if (!user) return json({ error: "Nicht angemeldet" }, 401);
    const { data: ap } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
    if (ap?.role !== "admin") return json({ error: "Nur für Administratoren" }, 403);
    const { error } = await admin.from("admin_telegram").upsert({ telegram_id: tg.id, profile_id: user.id }, { onConflict: "telegram_id" });
    if (error) return json({ error: error.message }, 500);
    return json({ ok: true, telegram_id: tg.id });
  }

  if (b.mode === "link" || b.mode === "unlink") {
    const user = await sessionUser(req);
    if (!user) return json({ error: "Nicht angemeldet" }, 401);
    if (b.mode === "unlink") {
      await admin.from("telegram_links").delete().eq("user_id", user.id);
      return json({ ok: true, linked: false });
    }
    const { data: other } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tg.id).maybeSingle();
    if (other && other.user_id !== user.id) return json({ error: "Dieses Telegram-Konto ist bereits mit einem anderen RAZOM-Konto verknüpft." }, 409);
    const { error } = await admin.from("telegram_links").upsert({ user_id: user.id, telegram_id: tg.id, telegram_username: tg.username, linked_at: now, last_login_at: now }, { onConflict: "user_id" });
    if (error) return json({ error: error.message }, 500);
    return json({ ok: true, linked: true, username: tg.username });
  }

  // mode "login" (und "guest" für bereits verknüpfte Konten)
  let { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tg.id).maybeSingle();
  if (!link && b.mode === "guest") {
    const made = await createGuest(tg, b, now);
    if ("error" in made) return json({ error: made.error }, made.status);
    link = { user_id: made.uid };
  }
  if (!link) return json({ ok: true, linked: false, start_param: tg.startParam, admin: !!(await isAdminTg(tg)) });
  const { data: u } = await admin.auth.admin.getUserById(link.user_id);
  const email = u?.user?.email;
  if (!email || u?.user?.banned_until) return json({ ok: true, linked: false, start_param: tg.startParam });
  const { data: gl, error: ge } = await admin.auth.admin.generateLink({ type: "magiclink", email });
  const tokenHash = gl?.properties?.hashed_token;
  if (ge || !tokenHash) return json({ error: "Anmeldung fehlgeschlagen" }, 500);
  await admin.from("telegram_links").update({ last_login_at: now, telegram_username: tg.username }).eq("user_id", link.user_id);
  return json({ ok: true, linked: true, token_hash: tokenHash, start_param: tg.startParam, admin: !!(await isAdminTg(tg)) });
}, "POST, OPTIONS", "authorization, apikey, content-type, x-client-info"));
