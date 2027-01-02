// RAZOM · Teil 185: automatischer Tester für die drei Rollen. Ein Befehl:  npm run test:rollen   (mit „-- --live“ zusätzlich die echte Seite ohne Anmeldung, nur lesend)
//   Bericht: tests/e2e/report/bericht.html und bericht.md (Knopf → Bildschirm → OK / FEHLER, Bildschirmfoto bei Fehlern).
//   App aus der Datei, Server nachgebaut: keine echten Daten, keine Nachrichten, keine Zahlungen.
import { mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync, existsSync } from "node:fs";
import { join } from "node:path";
import { open, REPORT, ME } from "./lib.mjs";
const ROOT = join(REPORT, "..", "..", ".."), LIVE = process.argv.includes("--live"), at = new Date();
rmSync(REPORT, { recursive: true, force: true }); mkdirSync(REPORT, { recursive: true });
const out = [], tabs = (T) => T.ev(() => [...document.querySelectorAll("#main-nav .tab")].map((x) => (x.querySelector(".tl-short") || x).innerText.trim() || x.innerText.trim()));
const views = (T) => T.ev(() => [...document.querySelectorAll("#main-nav .tab")].map((x) => x.dataset.view)), hash = (T) => T.ev(() => location.hash);
/* Ein Bildschirm ist in Ordnung: Überschrift, Inhalt, nichts ragt heraus, kein roher Platzhalter, keine neuen Fehler */
const good = async (T) => {
  const e0 = T.errs.length + T.cons.length, r = await T.ev(() => { const a = document.getElementById("app"), h = a.querySelector("h1, h2"), x = a.innerText.trim(); return { h: h ? h.innerText.trim() : "", n: x.length, raw: (x.match(/\bundefined\b|\bNaN\b|\[object Object\]|\{\d\}/) || [])[0] || "" }; });
  if (!r.h) return "keine Überschrift"; if (r.n < 60) return `fast leer (${r.n} Zeichen)`; if (r.raw) return `Platzhalter sichtbar: ${r.raw}`; if (await T.wide()) return "breiter als der Bildschirm";
  return T.errs.length + T.cons.length === e0 || [...T.errs, ...T.cons].slice(-2);
};
/* offene Fenster schließen wie ein Mensch: Pfeil oder Kreuz */
const free = async (T) => { for (let i = 0; i < 4; i++) { const b = T.p.locator("[data-l99-x]:visible, .modal-back:visible .modal-x:visible, #oc-modal [data-oc-close]:visible, [role=dialog]:visible button[aria-label]:visible"); if (!(await b.count())) return; await b.first().click(); await T.wait(200); } };
const screen = (T) => T.ev(() => ((document.querySelector("#app h1, #app h2") || {}).innerText || "").trim());
const walk = async (T, label, press, want) => { let s = ""; await T.step(label, async () => { const e = T.errs.length + T.cons.length; await free(T); await press(); await T.wait(350); s = await screen(T); const g = await good(T); if (g !== true) return g; if (T.errs.length + T.cons.length > e) return [...T.errs, ...T.cons].slice(e); return want ? want() : true; }, () => s); };
/* Alle Links #… eines Bildschirms führen auf einen vorhandenen Bildschirm */
const links = async (T, extra = []) => T.ev((extra) => { const ok = new Set([...navFor(getRole()), ...extra]); return [...new Set([...document.querySelectorAll('#app a[href^="#"], .app-header a[href^="#"], footer a[href^="#"]')].map((a) => a.getAttribute("href").slice(1)))].filter((h) => h && !ok.has(h) && !document.getElementById(h)); }, extra);
const EXTRA = ["start", "partner-terms", "dolmetscher-werden", "bewerbung", "anfrage", "login", "register"];

async function client() {
  const T = await open("client");
  await T.setup({ role: "client", orders: [["o1", "offen", 5], ["o2", "angenommen", 8, { translatorId: "d1", price: "50" }]], catalog: [{ id: "d1", display_name: "Іван Зразок", languages: ["Russisch"], city: "Stuttgart", services: "oral_onsite", specs: [], docs: [], rating: 0, reviews: 0, price: {}, sworn: false }], store: {} });
  await T.step("Nach dem Einloggen", async () => (await T.ev(() => homeFor(getRole()))) === "anfragen" && /Заявки/.test(await screen(T)), "Заявки");
  await T.step("Menü: 4 Reiter", async () => { const v = await tabs(T); return v.join("|") === "Новый|Переводчики|Заявки|Моя карточка" || v; }, "Нижнее меню");
  for (const v of await views(T)) await walk(T, `Reiter ${v}`, () => T.p.click(`#main-nav [data-view="${v}"]`), async () => { const l = await links(T, EXTRA); return !l.length || { "tote Links": l }; });
  for (const h of ["dashboard", "boerse", "meine", "termine", "verlauf", "kunden", "auszahlungen", "provisionen", "profil", "l139task", "l147fin", "l73ord", "crm", "l73set", "pruefung-d1"]) await walk(T, `Adresse #${h} ist gesperrt`, () => T.go("#" + h), async () => { const x = await hash(T); return ["#anfragen", ""].includes(x) && (await T.ev(() => getRole())) === "kunde" || x; });
  await T.step("Kein Umschalter zum Dolmetscher", async () => !(await T.n("#mode-switch")), "Шапка");
  await T.setup({ role: "client", hash: "#dashboard", me: { translator_status: "pending" }, store: {} });
  await T.step("Alter Speicher im Gerät ändert die Rolle nicht", async () => { await T.ev(() => { try { localStorage.setItem("razom.mode:c1", "translator"); localStorage.setItem("role", "translator"); } catch (e) { /* gesperrt */ } render(); }); await T.wait(); return (await T.ev(() => getRole())) === "kunde" && !(await views(T)).includes("dashboard"); }, "Статус заявки");
  return T.done();
}
async function translator() {
  const T = await open("translator"), base = { role: "translator", market: true, orders: [["o1", "angenommen", 3, { translatorId: "d1", timerStartedAt: new Date(Date.now() - 125000).toISOString(), kunde: "Олена" }], ["o2", "offen", 5, { clientId: "k9" }]] };
  await T.setup(base);
  await T.step("Menü: 4 Reiter", async () => { const v = await tabs(T); return v.join("|") === "Обзор|Биржа|Заказы|Клиенты|Счета" || v; }, "Нижнее меню");
  const timer = async () => { if (!(await T.vis("#l177-bar"))) return "Timer fehlt"; await T.ev(() => window.scrollTo(0, 600)); await T.wait(120); const y = await T.ev(() => { const r = document.getElementById("l177-bar").getBoundingClientRect(), h = document.querySelector(".app-header").getBoundingClientRect(); return [Math.round(r.top), Math.round(Math.max(0, h.bottom))]; }); await T.ev(() => window.scrollTo(0, 0)); return (/\d\d:\d\d:\d\d/.test(await T.txt("#l177-t")) && Math.abs(y[0] - y[1]) <= 2) || { "Timer nicht oben": y }; };
  for (const v of await views(T)) {
    await walk(T, `Reiter ${v}, Timer bleibt oben`, () => T.p.click(`#main-nav [data-view="${v}"]`), async () => { if ((await T.ev((v) => document.querySelector(`#main-nav [data-view="${v}"]`).getAttribute("aria-current"), v)) !== "page") return "Reiter nicht markiert"; const l = await links(T, EXTRA); return l.length ? { "tote Links": l } : timer(); });
    for (const s of await T.ev(() => [...document.querySelectorAll("#l185-sub a:not([aria-current])")].map((a) => a.getAttribute("href")))) { await walk(T, `Reiter ${v} → ${s}`, () => T.p.click(`#l185-sub a[href="${s}"]`), async () => ((await T.ev((v) => document.querySelector(`#main-nav [data-view="${v}"]`).getAttribute("aria-current"), v)) === "page" && !(await T.n("#l144-back")) ? timer() : "falscher Reiter markiert")); }
  }
  await T.go("#einstellungen");
  for (const k of await T.ev(() => l140Secs().map((x) => x[0]))) await walk(T, `Einstellungen → ${k}`, async () => { await T.p.click("#l225-btn"); await T.p.click('#l225 [data-l225="set"]'); await T.wait(450); await T.ev((k) => l140Open(k), k); }, timer);
  for (const h of ["anfragen", "gesuch", "katalog", "kabinett", "buchhaltung", "anfrage", "l73ord", "crm", "l73set", "nutzer", "hub"]) await walk(T, `Adresse #${h} ist gesperrt`, () => T.go("#" + h), async () => { const x = await hash(T); return x === "#dashboard" && (await T.ev(() => getRole())) === "dolmetscher" || x; });
  await T.step("Kein Umschalter zum Kunden", async () => !(await T.n("#mode-switch")) && !/Заказчик|Режим/.test(await T.txt(".app-header")), "Шапка");
  await T.setup({ ...base, me: { suspended: true } }); await walk(T, "Pausiertes Konto: Start und Profil erreichbar", async () => { await T.p.click("#l225-btn"); await T.p.click('#l225 [data-l225="profil"]'); await T.wait(450); }, async () => { const v = await views(T), h = await hash(T); return v.join() === "einstieg" && h === "#profil" || [v, h]; });
  return T.done();
}
async function admin() {
  const T = await open("admin"), who = [{ ...ME.translator, id: "11111111-aaaa-4bbb-8ccc-000000000001", full_name: "Перша Людина" }, { ...ME.translator, id: "22222222-aaaa-4bbb-8ccc-000000000002", full_name: "Друга Людина", is_verified: false, translator_status: "pending", role: "client" }, { ...ME.translator, id: "33333333-aaaa-4bbb-8ccc-000000000003", full_name: "Gelöscht", erased_at: "2026-12-01T00:00:00Z", phone: "", email: "" }];
  const s = { role: "admin", orders: [["o1", "offen", 5]], store: { profiles: who } };
  await T.setup(s);
  for (const mode of ["admin", "work"]) {
    await T.ev((m) => { l136Set(m); go("#" + ROLES.admin.home); render(); }, mode); await T.wait(300);
    for (const v of await views(T)) await walk(T, `${mode === "admin" ? "Admin-Bereich" : "Arbeitsbereich"}: Reiter ${v}`, () => T.p.click(`#main-nav [data-view="${v}"]`));
  }
  for (const [i, x] of [who[0], who[1]].entries()) {
    await T.setup({ ...s, hash: "#start" });
    await T.step(`Link zur Prüfung öffnet genau Konto ${i + 1}`, async () => { await T.go("#pruefung-" + x.id); await T.wait(400); const m = await T.txt("#oc-modal"); const o = who.filter((y) => y !== x).some((y) => m.includes(y.full_name)); return (m.includes(x.full_name) && !o && (await hash(T)) === "#crm") || m.slice(0, 200); }, x.full_name);
    const b = `#oc-modal [data-l47-adm="${x.id}"]`; await T.step(`Nachweise von Konto ${i + 1}: gleiche user_id`, async () => { const l = await T.ev(() => [...document.querySelectorAll("#oc-modal [data-l47-adm]")].map((y) => y.dataset.l47Adm)); return l.every((y) => y === x.id) || { l, b }; }, x.full_name);
  }
  await T.step("Unbekannte user_id: Meldung statt fremdem Konto", async () => { await T.ev(() => ocClose()); await T.go("#pruefung-99999999-aaaa-4bbb-8ccc-000000000009"); await T.wait(400); return !(await T.n("#oc-modal .l136-acts")) && /не найден/.test(await T.txt("#toast")) || T.txt("#toast"); }, "Участники");
  await T.step("Gelöschtes Konto: keine Kontakt- und Freigabe-Knöpfe", async () => { await T.go("#pruefung-" + who[2].id); await T.wait(400); const r = await T.ev(() => ({ gone: !!document.querySelector("#oc-modal #l174-gone"), bad: [...document.querySelectorAll('#oc-modal a[href^="tel:"], #oc-modal a[href^="mailto:"], #oc-modal a[href*="wa.me"], #oc-modal .l136-acts button, #oc-modal [data-l120-chat]')].length })); return (r.gone && !r.bad) || r; }, "Удалён (DSGVO)");
  return T.done();
}
async function files() {   // ohne Browser: nichts fehlt, was die App anspricht
  const rows = [], html = readFileSync(join(ROOT, "dolmetscherhub_standalone.html"), "utf8"), dir = join(ROOT, "supabase"), sql = readdirSync(join(dir, "migrations")).map((f) => readFileSync(join(dir, "migrations", f), "utf8")).join("\n");
  const add = (title, bad) => { rows.push({ title, screen: "Dateien", ok: !bad.length, why: bad.join(", ") }); console.log(`${bad.length ? "FAIL" : "ok  "} ${title} ${bad.join(", ")}`); };
  add("Jede aufgerufene Server-Funktion steht in den Migrationen", [...new Set([...html.matchAll(/(?:\.rpc|[lL]\d+Rpc|rpcCall)\(\s*"([a-z0-9_]+)"/g)].map((m) => m[1]))].filter((n) => !new RegExp(`function\\s+(?:public\\.)?"?${n}"?\\s*\\(`, "i").test(sql)));
  // send-notification: alter Versand, Schalter email_gateway_enabled / sms_gateway_enabled sind aus (PLAN_AND_CHANGES.md)
  add("Jede aufgerufene Edge Function gibt es", [...new Set([...html.matchAll(/(?:edgeCall|functions\.invoke)\(\s*"([a-z0-9-]+)"/g)].map((m) => m[1]))].filter((n) => n !== "send-notification" && !existsSync(join(dir, "functions", n, "index.ts"))));
  return { name: "Dateien", rows, failed: rows.filter((x) => !x.ok).length };
}
async function live() {   // nur öffentliche Seiten lesen, nichts absenden
  const { createRequire } = await import("node:module"), rq = createRequire(import.meta.url); let pw; try { pw = rq("playwright"); } catch { pw = rq("/opt/node22/lib/node_modules/playwright"); }
  const rows = [], skip = new Set(), px = process.env.HTTPS_PROXY || process.env.https_proxy, b = await pw.chromium.launch(px ? { proxy: { server: px } } : {});
  for (const u of ["", "#login", "#register", "#anfrage", "#partner-terms"]) {
    const p = await b.newPage({ viewport: { width: 390, height: 844 } }), bad = [], t0 = Date.now(); p.on("console", (m) => { if (m.type() === "error" && !/ERR_TUNNEL_CONNECTION_FAILED|Failed to load resource/.test(m.text())) bad.push(m.text().slice(0, 200)); }); p.on("pageerror", (e) => bad.push(e.message)); p.on("requestfailed", (r) => { if (/ERR_TUNNEL/.test((r.failure() || {}).errorText || "")) skip.add(new URL(r.url()).host); }); p.on("response", (r) => { if (r.status() >= 400) bad.push(`${r.status()} ${r.url().split("?")[0]}`); });
    let shot = ""; try { await p.goto("https://app.razomhilfe.de/" + u, { waitUntil: "load", timeout: 25000 }); await p.waitForTimeout(2500); if ((await p.locator("#app").innerText()).trim().length < 40) bad.push("leerer Bildschirm"); } catch (e) { bad.push(String(e.message).split("\n")[0]); }
    if (bad.length) { shot = `live-${rows.length + 1}.png`; await p.screenshot({ path: join(REPORT, shot) }).catch(() => { shot = ""; }); }
    rows.push({ title: `app.razomhilfe.de/${u}`, screen: "Echte Seite", ok: !bad.length, why: [...new Set(bad)].join(" · "), ms: Date.now() - t0, shot }); console.log(`${bad.length ? "FAIL" : "ok  "} live /${u} ${bad.join(" · ")}`); await p.close();
  }
  if (skip.size) console.log(`     nicht geprüft, von diesem Rechner nicht erreichbar: ${[...skip].join(", ")}`); await b.close(); return { name: "Live", rows, failed: rows.filter((x) => !x.ok).length };
}
const fail = (name) => (e) => ({ name, failed: 1, rows: [{ title: "Durchlauf abgebrochen", screen: "", ok: false, why: String(e && e.message).split("\n")[0] }] });
out.push(...await Promise.all([client().catch(fail("client")), translator().catch(fail("translator")), admin().catch(fail("admin")), files().catch(fail("Dateien")), ...(LIVE ? [live().catch(fail("Live"))] : [])]));
const n = out.reduce((a, x) => a + x.rows.length, 0), f = out.reduce((a, x) => a + x.failed, 0), h = (s) => String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]), NAME = { client: "Клиент", translator: "Переводчик", admin: "Админ", Dateien: "Файлы", Live: "Живой сайт" };
writeFileSync(join(REPORT, "bericht.md"), `# RAZOM: отчёт автотеста\n\n${at.toISOString().slice(0, 16).replace("T", " ")} UTC · проверок: ${n} · ошибок: ${f}\n\n${out.map((x) => `## ${NAME[x.name]}\n\n| Кнопка / проверка | Экран | Итог |\n|---|---|---|\n${x.rows.map((r) => `| ${r.title.replace(/\|/g, "/")} | ${String(r.screen || "").replace(/\s+/g, " ")} | ${r.ok ? "OK" : `ОШИБКА: ${String(r.why).replace(/[|\n]/g, " ")}${r.shot ? ` ([фото](${r.shot}))` : ""}`} |`).join("\n")}`).join("\n\n")}\n`);
writeFileSync(join(REPORT, "bericht.html"), `<!DOCTYPE html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>RAZOM: отчёт автотеста</title><style>body{font:16px/1.5 system-ui;margin:24px auto;max-width:900px;padding:0 16px}table{width:100%;border-collapse:collapse}td,th{text-align:left;padding:8px;border-bottom:1px solid #ddd;vertical-align:top}.e{color:#b00020;font-weight:600}.o{color:#1b7a3d}img{max-width:220px;display:block;margin-top:8px}</style><h1>Отчёт автотеста</h1><p>${h(at.toISOString().slice(0, 16).replace("T", " "))} UTC · проверок: ${n} · ошибок: <b>${f}</b></p>${out.map((x) => `<h2>${NAME[x.name]}</h2><table><tr><th>Кнопка / проверка<th>Экран<th>Итог</tr>${x.rows.map((r) => `<tr><td>${h(r.title)}<td>${h(r.screen)}<td class="${r.ok ? "o" : "e"}">${r.ok ? "OK" : `ОШИБКА: ${h(r.why)}${r.shot ? `<img src="${h(r.shot)}" alt="">` : ""}`}</tr>`).join("")}</table>`).join("")}</html>`);
console.log(`\n${f ? "✗" : "✓"} ${n} Prüfungen, ${f} Fehler → tests/e2e/report/bericht.html`); process.exit(f ? 1 : 0);
