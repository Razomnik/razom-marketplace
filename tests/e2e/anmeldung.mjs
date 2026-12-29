// RAZOM · Teil 131: Startseite mit allen Anmeldewegen, „← Zurück“, Code per E-Mail, Installation, Formular ohne Registrierung,
// Ziel nach der Anmeldung je Rolle. Ohne Backend (Supabase nachgebildet).  SHOT131=<Ordner> speichert Bilder.
import { createRequire } from "node:module";
import { pathToFileURL, fileURLToPath } from "node:url";
import { join, dirname } from "node:path";

const { chromium } = createRequire(import.meta.url)("playwright");
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL0 = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT131;
let failed = 0;
const ok = (label, cond, extra = "") => { console.log(`${cond ? "ok  " : "FAIL"} ${label}${extra ? " – " + extra : ""}`); if (!cond) failed++; };
const browser = await chromium.launch();

async function open(width, tg = false, ctx = null) {
  const p = ctx ? await ctx.newPage() : await browser.newPage({ viewport: { width, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
  p.errs = []; p.on("pageerror", (e) => p.errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL0, { waitUntil: "load" }); await p.waitForFunction(() => Store.ready, null, { timeout: 15000 });
  await p.addStyleTag({ content: "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.items-center{align-items:center}.justify-between{justify-content:space-between}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.py-3{padding-top:12px;padding-bottom:12px}p,h1,h2,h3,dl,dd{margin:0}" });
  await p.evaluate((isTg) => {
    window.__c = []; window.__r = {}; window.__ext = { google: true };
    window.fetch = async (u) => ({ ok: true, json: async () => (String(u).endsWith("/auth/v1/settings") ? { external: __ext } : {}) });
    if (isTg) L48.tg = { initData: "x", version: "7.10", isVersionAtLeast: () => true, HapticFeedback: null, BackButton: { isVisible: false, show() { this.isVisible = true; }, hide() { this.isVisible = false; } } };
    const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
    const call = (k, d) => async (...x) => { __c.push([k, x.length > 1 ? x : x[0]]); await new Promise((f) => setTimeout(f, 60)); return __r[k] || d; };
    Store.mode = "remote"; Store.me = null; window.__role = "client";
    Store.sb = { rpc: async () => ({ data: null, error: null }), from: () => q, channel: () => q, removeChannel() {},
      functions: { invoke: async (fn, o) => { __c.push([fn, o && o.body]); return { data: o && o.body && o.body.mode === "web_start" ? { ok: true, id: "00000001-0000-4000-8000-000000000000", secret: "ab", code: 42, bot: "RazomApp" } : fn.includes("web=request") ? { ok: true } : {} }; } },
      auth: { signOut: async () => ({}), getSession: async () => ({ data: { session: window.__sess || null } }), signUp: call("signUp", { data: { user: { identities: [{}] }, session: null }, error: null }), signInWithPassword: call("signIn", { data: {}, error: null }), updateUser: call("update", { data: {}, error: null }), signInWithOtp: call("otp", { data: {}, error: null }), verifyOtp: call("verify", { data: {}, error: null }), signInWithOAuth: call("oauth", { data: {}, error: null }), resend: call("resend", { error: null }) } };
    window.hydrate = async () => { Store.authEmailOk = true; Store.me = { id: "00000000-0000-4000-8000-0000000000a1", role: __role, full_name: "Марія Приклад", email: "m@example.org", phone: "+4915100000001", email_verified: true, onboarded: true, onboarding_completed: true, has_tax_number: true, tax_number: "12345/67890", is_verified: true, tax_verified: true, languages: ["Ukrainisch"], city: "Ludwigsburg" }; return true; };
    changeLanguage("ru"); history.replaceState(null, "", location.pathname + "#start"); render();
  }, tg);
  p.ev = (f, a) => p.evaluate(f, a); p.wait = (ms) => p.waitForTimeout(ms);
  p.shot = async (x) => { if (SHOT) { await p.wait(200); await p.screenshot({ path: `${SHOT}/teil131-${x}.png`, fullPage: true }); } };
  p.fits = () => p.ev(() => document.documentElement.scrollWidth <= innerWidth);
  p.atStart = () => p.ev((s) => !!document.querySelector(s) && ["", "#start"].includes(location.hash), tg ? "#l88-start" : "#l79-login");
  return p;
}
const flush = (n, p, all) => { for (const [k, v] of Object.entries(all)) ok(`Teil 131 (${n}): ${k}`, v === true); ok(`Teil 131 (${n}): keine JavaScript-Fehler`, !p.errs.length, p.errs.slice(0, 3).join(" | ")); };

async function wege(width) {
  const p = await open(width), all = {};
  const tops = await p.ev(() => ["[data-l128-oauth=google]", "#l79-go", ".l99-link", "#l79-mail"].map((s) => document.querySelector("#l79-login " + s).getBoundingClientRect()).map((r) => [r.top, r.height]));
  all.nurKostenlos = !(await p.locator("[data-l128-oauth=apple], #l131-phone").count());
  all.stack = tops.every((t, i) => t[1] >= 43.5 && (!i || t[0] > tops[i - 1][0]));
  all.ohneScrollen = tops[3][0] + tops[3][1] <= 844;
  const lang = []; for (const l of ["de", "uk", "ru"]) { await p.click(`.lang-btn[data-lang="${l}"]`); const x = await p.locator("#app").innerText(); if (!(await p.fits()) || (l !== "de" && /[ÄÖÜäöüß]|Anmeld|Passwort|fortfahren/.test(x))) lang.push(l); }
  all.sprachen = !lang.length; all.keinZurueck = !(await p.locator("[data-l131-back]").count()); await p.shot(`1-start-${width}`);
  // Zurück: vom Formular über den Browserverlauf, ohne neuen Eintrag
  const n0 = await p.ev(() => history.length);
  await p.click(".l99-link"); await p.waitForSelector("#l99-form");
  const b = await p.locator("[data-l131-back]").boundingBox(); all.zurueckLinksOben = b.x < 40 && b.height >= 43.5 && b.y < (await p.locator("#view-title").boundingBox()).y;
  await p.click("[data-l131-back]"); await p.wait(150); all.zurueckFormular = await p.atStart();
  await p.goForward(); await p.wait(150); all.verlauf = await p.locator("#l99-form").isVisible() && (await p.ev(() => history.length)) === n0 + 1; await p.goBack(); await p.wait(100);
  for (const [k, open1] of [["zurueckEmail", "#l79-mail"]]) { await p.click(open1); await p.wait(150); await p.click("[data-l131-back]"); await p.wait(150); all[k] = await p.atStart(); }
  await p.click("#l79-mail"); await p.wait(100); await p.click("#l128-t-reg"); await p.wait(100); await p.click("[data-l131-back]"); await p.wait(150); all.zurueckRegistrierung = await p.atStart();
  // direkt geöffnete Adresse, danach Logo und Browser-Zurück: „Zurück“ verlässt die App nie
  await p.ev(() => { history.replaceState(null, "", location.pathname + "#anfrage"); render(); }); await p.click("#brand"); await p.wait(150); all.logo = await p.atStart();
  await p.goBack(); await p.wait(150); const f = await p.locator("#l99-form").isVisible(); await p.click("[data-l131-back]"); await p.wait(150); all.direkt = f && await p.atStart();
  await p.click("#l79-go"); await p.waitForSelector("#l90-num"); await p.click("[data-l131-back]"); await p.wait(80); all.telegramZurueck = await p.locator("#l79-go").isVisible();
  await p.click("#l79-go"); await p.waitForSelector("#l90-num"); await p.click("#brand"); await p.wait(80); all.telegramLogo = await p.locator("#l79-go").isVisible();
  // Google
  await p.ev(() => { __ext.google = false; L128.ext = null; }); await p.click("[data-l128-oauth=google]"); await p.wait(150); all.googleAus = /Google пока недоступен/.test(await p.locator("#l128-ost").innerText()) && !(await p.ev(() => __c.some((x) => x[0] === "oauth")));
  await p.ev(() => { __ext.google = true; L128.ext = null; });
  await p.click("[data-l128-oauth=google]"); await p.wait(150); all.google = await p.ev(() => __c.some((x) => x[0] === "oauth" && x[1].provider === "google"));
  // E-Mail: nur Formular mit Passwort, umschaltbar
  await p.click("#l79-mail"); await p.waitForSelector("#login-form"); const e1 = !(await p.locator("[data-l128-oauth]").count()) && await p.locator("#l-pass").isVisible(); await p.shot(`2-email-${width}`);
  await p.click("#l128-t-reg"); await p.wait(80); all.emailFormular = e1 && await p.locator("#l128-pass").isVisible() && await p.fits(); await p.click("[data-l131-back]"); await p.wait(150);
  // Installieren: Browser-Dialog; danach und in der installierten App ausgeblendet
  all.installNativ = await p.ev(async () => { let n = 0; const e = new Event("beforeinstallprompt", { cancelable: true }); e.prompt = () => { n++; }; e.userChoice = Promise.resolve({ outcome: "accepted" }); window.dispatchEvent(e); document.getElementById("l131-install").click(); await new Promise((f) => setTimeout(f, 50)); return n === 1 && !document.getElementById("install-modal"); });
  all.installWeg = await p.ev(() => { window.dispatchEvent(new Event("appinstalled")); const a = document.getElementById("l131-install").hidden; render(); const b = document.getElementById("l131-install").hidden; L131.installed = false; const mm = window.matchMedia; window.matchMedia = (q) => (/standalone/.test(q) ? { matches: true, addEventListener() {} } : mm.call(window, q)); render(); const c = document.getElementById("l131-install").hidden; window.matchMedia = mm; render(); return a && b && c && !document.getElementById("l131-install").hidden; });
  flush(`Wege ${width}px`, p, all); await p.close();
}

async function email(role, tg) {
  const p = await open(390, tg), all = {}, n = `E-Mail ${role}${tg ? ", Telegram" : ""}`;
  await p.ev((r) => { __role = r; }, role);
  if (tg) { await p.click("#l88-mail"); await p.waitForSelector("#l131-otp"); await p.click("#l131-otp"); } else { await p.click("#l79-mail"); await p.waitForSelector("#l131-otp"); await p.click("#l131-otp"); }
  await p.waitForSelector("#l131-email");
  await p.fill("#l131-email", "falsch"); await p.press("#l131-email", "Enter"); all.pruefung = /адрес/.test(await p.locator("#l131-st").innerText()) && !(await p.ev(() => __c.some((x) => x[0] === "otp"))); await p.shot(`6-kod-email-${role}`);
  await p.ev(() => { __r.otp = { error: { message: "Error sending magic link email" } }; }); await p.fill("#l131-email", "M@Example.org"); await p.press("#l131-email", "Enter"); await p.wait(200);
  all.sendefehler = await p.locator("#l131-email").isVisible() && /Не удалось отправить/.test(await p.locator("#l131-st").innerText());
  await p.ev(() => { __r.otp = null; __c.length = 0; }); await p.ev(() => { const b = document.querySelector("#l131-form button"); b.click(); b.click(); }); await p.waitForSelector("#l131-code");
  all.einmal = await p.ev(() => { const o = __c.filter((x) => x[0] === "otp"); return o.length === 1 && o[0][1].email === "m@example.org" && o[0][1].options.shouldCreateUser === true && o[0][1].options.data.role === "client"; });
  all.hinweis = /m@example\.org/.test(await p.locator("#l131-sub").innerText()) && await p.locator("#l131-again").isDisabled() && await p.fits(); await p.shot(`7-kod-vvod-${role}`);
  await p.ev(() => { document.getElementById("app").innerHTML = ""; render(); }); all.bleibt = await p.locator("#l131-code").isVisible();
  await p.ev(() => { __r.verify = { error: { message: "Token has expired or is invalid" } }; }); await p.fill("#l131-code", "123 456"); await p.press("#l131-code", "Enter"); await p.wait(200); all.falsch = /неверный или устарел/.test(await p.locator("#l131-st").innerText());
  await p.ev(() => { __r.verify = null; }); await p.press("#l131-code", "Enter"); await p.waitForFunction(() => !!Store.me && !document.getElementById("l131-page"));
  await p.wait(200);
  all.code = await p.ev(() => { const v = __c.filter((x) => x[0] === "verify").at(-1)[1]; return v.token === "123456" && v.type === "email" && !lsGet("razom.l131.mail"); });
  all.ziel = await p.ev((r) => location.hash === (r === "client" ? "#anfragen" : "#dashboard") && getRole() === (r === "client" ? "kunde" : "dolmetscher"), role);
  if (role === "translator") {
    await p.ev(() => document.querySelectorAll(".modal-back, [role=dialog][aria-modal=true]").forEach((m) => m.remove()));
    all.kabinett = await p.ev(() => { const c = document.getElementById("l131-cab"); return !!c && c.querySelectorAll(".l131-row").length === 3 && /Активирован[\s\S]*Доступные заказы[\s\S]*Принятые встречи/.test(c.innerText); });
    if (SHOT) await p.locator("#l131-cab").screenshot({ path: `${SHOT}/teil131-5-kabinet.png` });
    all.status = await p.ev(() => { Store.me.is_verified = false; go("#einstieg"); render(); return /На проверке/.test(document.getElementById("l131-cab").innerText); });
  } else all.keinKabinett = !(await p.locator("#l131-cab").count());
  flush(n, p, all); await p.close();
}

async function iphone() {
  const c = await browser.newContext({ userAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
  const p = await open(390, false, c), all = {};
  await p.click("#l131-install"); await p.waitForSelector("#install-modal");
  const x = await p.locator("#install-modal").innerText(); all.kurz = /Поделиться/.test(x) && /На экран/.test(x) && !/Android|Chrome|Schließen|installieren/.test(x) && await p.fits(); if (SHOT) { await p.wait(300); await p.screenshot({ path: `${SHOT}/teil131-9-iphone.png` }); }
  await p.locator("#install-modal [data-ic]").first().click(); all.zu = !(await p.locator("#install-modal").count());
  flush("iPhone", p, all); await p.close(); await c.close();
}

async function formular() {
  const p = await open(390), all = {};
  await p.click(".l99-link"); await p.waitForSelector("#l99-form");
  all.sprachen = await p.ev(() => [...document.getElementById("l99-lang").options].map((o) => o.textContent).join() === "Русский,Украинский,Немецкий,Другой" && document.getElementById("l99-lang").value === "Russisch");
  all.platzhalter = await p.locator("#l99-date + .l131-ph").isVisible() && /Выберите дату/.test(await p.locator("#l99-date + .l131-ph").innerText()) && await p.fits(); await p.shot("4-zayavka");
  await p.fill("#l99-date", "2031-05-06"); all.datum = !(await p.locator("#l99-date + .l131-ph").isVisible());
  await p.check("#l99-nodate"); all.keinTermin = await p.ev(() => { const d = document.getElementById("l99-date"); return d.disabled && d.value === "" && !document.getElementById("l131-nodate-h").hidden; });
  await p.fill("#l99-name", "Olena Test"); await p.fill("#l99-street", "Musterweg 5"); await p.fill("#l99-city", "71638 Ludwigsburg"); await p.fill("#l99-phone", "0151 23456789"); await p.fill("#l99-desc", "Нужна помощь в Jobcenter"); await p.ev(() => document.getElementById("l99-consent").click());
  await p.selectOption("#l99-lang", "Andere Sprache"); await p.click("#l99-go"); all.andereLeer = await p.ev(() => document.getElementById("l99-lang2").getAttribute("aria-invalid") === "true" && !__c.some((x) => /web=request/.test(x[0])));
  await p.fill("#l99-lang2", "Польский"); await p.click("#l99-go"); await p.waitForSelector("#l99-ok");
  all.gesendet = await p.ev(() => { const b = __c.find((x) => /web=request/.test(x[0]))[1]; return b.language === "Andere Sprache" && b.language_other === "Польский" && b.no_appointment === true && b.date === ""; });
  await p.click("[data-l131-back]"); await p.wait(150); all.dankeZurueck = await p.atStart();
  all.deutschWaehlen = await p.ev(() => { changeLanguage("de"); location.hash = "#anfrage"; render(); return document.getElementById("l99-lang").value === ""; });
  all.karte = await p.ev(() => { const me = Store.me; Store.me = { id: "adm", role: "admin" }; const c = (x) => l73OrdCard(orderFromRow({ id: "w1", status: "offen", client_name: "O", language: "Deutsch", order_date: null, web_request: true, estimate_breakdown: { src: "l67", pending: true, items: [], no_termin: true }, ...x })); const a = c({ contact_phone: "+4915123456789" }), b = c({ client_email: "o@example.org" }); Store.me = me; return a.includes("Noch kein Termin") && a.includes("tel:+49") && !a.includes("Deutsch ↔ Deutsch") && b.includes("mailto:o@example.org") && b.includes("E-Mail-Adresse nicht geprüft"); });
  flush("Formular", p, all); await p.close();
}
// Teil 158: Schalter Kunde / Dolmetscher; die Wahl zählt nur beim ersten Anlegen des Profils
async function rolle(width) {
  const p = await open(width), all = {}, on = () => p.ev(() => [...document.querySelectorAll("[data-l158]")].filter((b) => b.getAttribute("aria-checked") === "true").map((b) => b.dataset.l158).join());
  const go = async (h) => { await p.ev((x) => { location.hash = x; }, h); await p.wait(120); }, T = '[data-l158="translator"]', shot = (x) => p.shot(`158-${x}-${width}`);
  all.vorgabe = (await on()) === "client" && /Я клиент\s+Я переводчик/.test(await p.locator(".l158-seg").innerText()); await shot("1-klient");
  const h = await p.ev(() => [...document.querySelectorAll("[data-l158]")].map((b) => { const r = b.getBoundingClientRect(); return [r.height, r.top]; })); all.antippbar = h[0][0] >= 43.5 && h[0][1] === h[1][1];
  await p.click(T); all.wahl = (await on()) === "translator"; await shot("2-perevodchik");
  await p.press(T, "ArrowLeft"); const k = await on(); await p.keyboard.press("ArrowRight"); all.tastatur = k === "client" && (await on()) === "translator";
  await p.click("#l79-go"); await p.waitForSelector("#l90-num"); all.telegram = await p.ev(() => __c.find((x) => x[1] && x[1].mode === "web_start")[1].role === "translator"); await p.click("[data-l131-back]"); await p.wait(80);
  // Google: Wahl überlebt die Weiterleitung und gilt nur für ein neues Profil
  await p.ev(() => { __ext.google = true; L128.ext = null; }); await p.click("[data-l128-oauth=google]"); await p.wait(200);
  const prof = (row, md) => p.ev(async ([row, md]) => {
    const ins = [], sb = Store.sb; let cur = row;
    Store.sb = { ...sb, from: () => ({ select: () => ({ eq: async () => ({ data: cur ? [cur] : [], error: null }) }), insert: async (r) => { ins.push(r); cur = r; return { error: null }; }, update: (r) => { ins.push(r); return { eq: async () => ({ error: null }) }; } }) };
    try { const me = await remoteProfile({ id: "00000000-0000-4000-8000-0000000000f1", email: "g@example.org", user_metadata: md || {} }); return [me.role, me.is_verified, ins.length].join("|"); } finally { Store.sb = sb; }
  }, [row, md]);
  // Teil 168: das Profil ist immer ein Kundenkonto, die Wahl öffnet nur die Bewerbung (tests/e2e/bewerbung168.mjs)
  all.googleNeu = (await prof(null, { full_name: "G" })) === "client|true|1"; all.mailNeu = (await prof(null, { role: "translator" })) === "client|true|1";
  all.admin = (await prof({ id: "f1", role: "admin", is_verified: true })) === "admin|true|0"; all.kunde = (await prof({ id: "f1", role: "client", is_verified: true })) === "client|true|0";
  const pend = (x) => p.ev((v) => { v && ssSet("razom.l158", JSON.stringify(v)); const r = l158Pending(); ssSet("razom.l158", null); return r; }, x);
  all.weiterleitung = await p.ev(() => { L158.role = "translator"; l158Remember(); return lsGet("razom.l158") === null && l158Pending() === "translator"; });
  all.abgelaufen = (await pend({ role: "translator", at: Date.now() - 31 * 60e3 })) === ""; all.nieAdmin = (await pend({ role: "admin", at: Date.now() })) === "client"; await p.ev(() => { L158.role = ""; });
  // E-Mail mit Passwort und mit Code
  await go("#login"); all.anmeldenOhne = !(await p.locator(".l158-seg").count());
  await go("#register"); const d = await on(); await p.click(T); const lang = []; for (const l of ["de", "uk", "en", "ru"]) { await p.click(`.lang-btn[data-lang="${l}"]`); if (!(await p.fits()) || (await on()) !== "translator" || (l !== "de" && /Ich bin/.test(await p.locator(".l158-seg").innerText()))) lang.push(l); } all.sprachen = d === "client" && !lang.length; await shot("3-email");
  await p.fill("#l128-email", "t@example.org"); await p.fill("#l128-pass", "Geheim-123"); await p.fill("#l128-pass2", "Geheim-123"); await p.click("#l128-form button[type=submit]"); await p.waitForSelector("#l131-code");
  all.passwort = await p.ev(() => __c.filter((x) => x[0] === "signUp").at(-1)[1].options.data.role === "translator") && !(await p.locator(".l158-seg").count());
  await p.ev(() => { lsDel("razom.l131.mail"); }); await go("#email"); if (await p.locator("#l131-other").count()) await p.click("#l131-other"); await p.waitForSelector("#l131-email, #l128-form"); await p.ev(() => { lsDel("razom.l131.mail"); location.hash = "#email"; render(); });
  all.codeSchalter = (await on()) === "translator"; await p.fill("#l131-email", "t2@example.org"); await p.press("#l131-email", "Enter"); await p.waitForSelector("#l131-code"); all.code = await p.ev(() => __c.filter((x) => x[0] === "otp").at(-1)[1].options.data.role === "translator");
  await go("#passwort"); all.passwortOhne = !(await p.locator(".l158-seg").count());
  flush(`158 Rolle ${width}px`, p, all); await p.close();
  // In Telegram: Vorauswahl aus dem Browser, Rolle geht an den Server, Ziel nach der echten Rolle
  for (const [real, ziel] of [["translator", "#dashboard"], ["client", "#anfragen"]]) {
    const q = await open(width, true), a = {};
    await q.ev((x) => { __role = x; L48.startParam = "r_translator"; L48.tg.requestContact = (f) => f(true, { response: "c" }); render(); const inv = Store.sb.functions.invoke; Store.sb.functions.invoke = async (fn, o) => { await inv(fn, o); return { data: o.body.mode === "phone" ? { ok: true, token_hash: "h", known: false } : {} }; }; }, real);
    a.vorauswahl = await q.ev(() => document.querySelector('[data-l158="translator"]').getAttribute("aria-checked") === "true") && await q.fits(); if (SHOT) await q.shot(`158-4-telegram-${width}`);
    await q.click("#l66-phone-go"); await q.waitForFunction(() => !!Store.me); await q.wait(200);
    a.server = await q.ev(() => __c.some((x) => x[0] === "telegram-auth" && x[1].mode === "phone" && x[1].role === "translator")); const at = await q.ev(() => location.hash); a.ziel = at === ziel; if (!a.ziel) console.log(at);
    flush(`158 Telegram ${real} ${width}px`, q, a); await q.close();
  }
}
// Teil 154: Leerzeichen, Passwortregeln, Wiederholung, Anmeldung für ältere Konten, Passwort zurücksetzen per Code
async function passwort(width) {
  const p = await open(width), all = {}, txt = (s) => p.locator(s).innerText(), rules = () => p.ev(() => [...document.querySelectorAll("#l128-pass-rules li")].map((x) => x.dataset.ok).join("")), n = (k) => p.ev((x) => __c.filter((c) => c[0] === x).length, k);
  const border = (s) => p.ev((q) => { const x = document.querySelector(q); return [x.getAttribute("aria-invalid") || "", x.dataset.ok || ""].join("|"); }, s);
  await p.ev(() => { location.hash = "#register"; }); await p.waitForSelector("#l128-form");
  all.leer = (await rules()) === "" && (await border("#l128-pass")) === "|"; if (SHOT) await p.shot(`154-1-pusto-${width}`);
  await p.locator("#l128-email").pressSequentially(" ole na@example.org "); await p.ev(() => document.activeElement.blur()); all.mailTippen = (await p.inputValue("#l128-email")) === "olena@example.org";
  await p.ev(() => { const x = document.getElementById("l128-email"); x.type = "text"; x.value = " Olena @exam\u00a0ple.org\u200b "; x.dispatchEvent(new Event("input", { bubbles: true })); x.type = "email"; }); all.mailEinfuegen = (await p.inputValue("#l128-email")) === "Olena@example.org";
  await p.fill("#l128-pass", "    1234"); all.leerzeichen = (await rules()) === "0001" && /не должен содержать пробелы/.test(await txt("#l128-pass-msg")) && (await border("#l128-pass")) === "true|"; await p.shot(`154-2-probel-${width}`);
  await p.fill("#l128-pass2", "    1234"); await p.click("#l128-form button[type=submit]"); all.gesperrt = (await n("signUp")) === 0 && /пробелы/.test(await txt("#l128-st"));
  const bad = []; for (const [v, r] of [["geheim12", "1011"], ["GEHEIM12", "1101"], ["Geheimnis", "1110"], ["Geh1", "0111"], ["Пароль123", "1001"], ["Geheim 123", "0111"], ["Geheim\u00a0123", "0111"]]) { await p.fill("#l128-pass", v); await p.fill("#l128-pass2", v); await p.press("#l128-pass2", "Enter"); if ((await rules()) !== r || (await n("signUp")) || (await border("#l128-pass")) !== "true|") bad.push(v + (await rules())); }
  all.regeln = !bad.length; if (bad.length) console.log(bad);
  await p.fill("#l128-pass", "aA1" + "ü".repeat(40)); await p.press("#l128-pass", "Enter"); all.zuLang = /слишком длинный/.test(await txt("#l128-pass-msg"));
  const pw = "Aa1!@#$%^&*{}[]()<>'\"\\";
  await p.fill("#l128-pass", pw); await p.fill("#l128-pass2", "Aa1"); all.nochOffen = (await border("#l128-pass2")) === "|"; await p.press("#l128-pass2", "Enter"); all.wiederholen = (await n("signUp")) === 0 && /не совпадают/.test(await txt("#l128-st"));
  await p.fill("#l128-pass2", "xyz"); all.anders = (await border("#l128-pass2")) === "true|" && /не совпадают/.test(await txt("#l128-pass2-msg"));
  await p.fill("#l128-pass2", pw); all.gruen = (await rules()) === "1111" && (await border("#l128-pass")) === "|1" && (await border("#l128-pass2")) === "|1" && await p.ev(() => getComputedStyle(document.getElementById("l128-pass")).borderColor !== getComputedStyle(document.getElementById("l128-email")).borderColor);
  await p.click("#l128-pass2 + [data-l154-eye]"); all.auge = await p.ev(() => document.getElementById("l128-pass2").type === "text" && document.getElementById("l128-pass").type === "password" && document.querySelector("#l128-pass2 + button").getAttribute("aria-label") === "Скрыть пароль"); await p.shot(`154-3-ok-${width}`);
  const lang = []; for (const l of ["de", "uk", "en", "ru"]) { await p.click(`.lang-btn[data-lang="${l}"]`); const x = await txt("#app"); if (!(await p.fits()) || (l !== "de" && /[ÄÖÜäöüß]|Passw|Mindest/.test(x.replace("Password", ""))) || (await p.inputValue("#l128-pass")) !== pw) lang.push(l); } all.sprachen = !lang.length; if (lang.length) console.log(lang);
  await p.click("#l128-form button[type=submit]"); await p.waitForSelector("#l131-code"); all.unveraendert = await p.ev((v) => { const c = __c.filter((x) => x[0] === "signUp"); return c.length === 1 && c[0][1].password === v && c[0][1].email === "olena@example.org"; }, pw); await p.shot(`154-4-kod-${width}`);
  await p.fill("#l131-code", "123456"); await p.ev(() => { __r.verify = { error: { message: "Token has expired or is invalid" } }; }); await p.press("#l131-code", "Enter"); await p.wait(150); all.codeFalsch = /неверный или устарел/.test(await txt("#l131-st")); await p.ev(() => { __r.verify = null; });
  // Anmeldung: alte, schwache Passwörter gehen unverändert durch, nur leer oder reine Leerzeichen nicht
  await p.click("#l131-pass"); await p.waitForSelector("#login-form"); await p.fill("#l-email", "alt@example.org");
  await p.fill("#l-pass", "     "); await p.press("#l-pass", "Enter"); await p.wait(50); all.nurLeer = (await n("signIn")) === 0 && /Введите пароль/.test(await txt("#l-status"));
  await p.ev(() => { __r.signIn = { error: { message: "Invalid login credentials" } }; }); await p.fill("#l-pass", " alt 1"); await p.press("#l-pass", "Enter"); await p.wait(200); all.altesKonto = await p.ev(() => __c.filter((x) => x[0] === "signIn")[0][1].password === " alt 1") && !(await p.locator("#login-form .l154-rules").count()); await p.shot(`154-5-vhod-${width}`);
  // Passwort vergessen: Adresse übernommen, unbekanntes Konto wird nicht verraten, Sendefehler schon gezeigt
  await p.click("#l154-forgot"); await p.waitForSelector("#l131-email"); all.vergessen = (await p.inputValue("#l131-email")) === "alt@example.org" && /Восстановление пароля/.test(await txt("#view-title")); await p.shot(`154-6-sbros-${width}`);
  await p.ev(() => { __r.otp = { error: { message: "Error sending magic link email" } }; }); await p.press("#l131-email", "Enter"); await p.wait(150); all.sendefehler = await p.locator("#l131-email").isVisible() && /Не удалось отправить/.test(await txt("#l131-st"));
  await p.ev(() => { __r.otp = { error: { code: "otp_disabled", message: "Signups not allowed for otp" } }; }); await p.press("#l131-email", "Enter"); await p.waitForSelector("#l131-code"); all.neutral = /Если аккаунт с адресом alt@example\.org существует/.test(await txt("#l131-sub")) && await p.ev(() => __c.filter((x) => x[0] === "otp").every((x) => x[1].options.shouldCreateUser === false && !x[1].options.data));
  await p.fill("#l131-code", "12345678"); await p.press("#l131-code", "Enter"); await p.waitForSelector("#l154-pass"); all.nochNichtDrin = await p.ev(() => !Store.me); await p.shot(`154-7-noviy-${width}`);
  await p.fill("#l154-pass", "schwach"); await p.fill("#l154-pass2", "schwach"); await p.press("#l154-pass2", "Enter"); all.neuGeprueft = (await n("update")) === 0;
  await p.ev(() => { __r.update = { error: { message: "New password should be different from the old password." } }; }); await p.fill("#l154-pass", "Neu-Pass1"); await p.fill("#l154-pass2", "Neu-Pass1"); await p.press("#l154-pass2", "Enter"); await p.wait(150); all.gleich = /прежний пароль/.test(await txt("#l131-st"));
  await p.ev(() => { __r.update = null; }); await p.press("#l154-pass2", "Enter"); await p.waitForFunction(() => !!Store.me); await p.wait(150); all.gespeichert = await p.ev(() => __c.filter((x) => x[0] === "update").at(-1)[1].password === "Neu-Pass1" && location.hash === "#anfragen" && !document.getElementById("l131-page") && !lsGet("razom.l131.mail") && !L131.pw);
  flush(`Passwort ${width}px`, p, all); await p.close();
}
// Teil 134: iPhone mit Aussparung oben (installierte App) – die Kopfzeile darf ganz oben nichts verdecken
async function aussparung() {
  const p = await open(390), all = {}, cdp = await p.context().newCDPSession(p);
  await cdp.send("Emulation.setSafeAreaInsetsOverride", { insets: { top: 59, bottom: 34 } });
  const free = (sel) => p.ev((q) => { window.scrollTo(0, 0); const b = document.querySelector(q), h = document.querySelector(".app-header").getBoundingClientRect(); if (!b) return "fehlt"; const r = b.getBoundingClientRect(), hit = document.elementFromPoint(r.x + r.width / 2, r.y + 2);
    return h.top === 59 && r.top >= h.bottom && b.contains(hit) ? true : JSON.stringify([h.top, h.bottom, r.top]); }, sel);
  all.start = await free("#l79-login > *");
  for (const h of ["anfrage", "login", "register", "email", "passwort"]) { await p.ev((x) => { location.hash = "#" + x; }, h); await p.wait(200); all[h] = await free("[data-l131-back]"); if (h === "anfrage") { if (SHOT) await p.screenshot({ path: `${SHOT}/teil134-nazad.png` }); await p.ev(() => window.scrollTo(0, 400)); all.kopfBleibt = await p.ev(() => document.querySelector(".app-header").getBoundingClientRect().top === 59); await p.ev(() => window.scrollTo(0, 0)); } }
  await p.ev(() => { location.hash = "#start"; }); await p.wait(150); await p.click("#l79-go"); await p.waitForSelector("#l90-num"); all.telegram = await free("[data-l131-back]");
  await p.ev(() => { document.documentElement.dataset.role = "admin"; }); all.admin = await p.ev(() => { const h = document.querySelector(".app-header").getBoundingClientRect(); return h.top === 59 && document.querySelector("main").getBoundingClientRect().top >= h.bottom - 1; });
  for (const [k, v] of Object.entries(all)) if (v !== true) console.log("  ", k, v);
  flush("Aussparung", p, all); await p.close();
}
await Promise.all([rolle(390), rolle(320), passwort(390), passwort(320), wege(390), aussparung(), wege(320), email("client", false), email("translator", false), email("client", true), iphone(), formular()].map((x) => x.catch((e) => ok("Teil 131: Ablauf", false, String(e.message || e).slice(0, 400)))));
await browser.close();
console.log(failed ? `\nFAIL ${failed} Test(s)` : "\nok  ANMELDE-TESTS BESTANDEN");
process.exit(failed ? 1 : 0);
