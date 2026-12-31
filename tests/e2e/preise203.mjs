// RAZOM · Teil 203: Fachprofil Schritt 5 (Preis + freier Abrechnungsschritt) und Schritt 6 (Nachweise bis 5 MB), Anzeige für Kunden, Rechner im Angebot
//   SHOT203=/pfad node tests/e2e/preise203.mjs   legt zusätzlich Bildschirmfotos ab
import { open } from "./lib.mjs";
const T = await open("teil203", "SHOT203"), { ev, txt, wait, p, step, vis, wide } = T, MB = 1024 * 1024;
const TR = { role: "translator", hash: "#profil", me: { services: "oral_onsite,oral_phone", postal_code: "70173", custom_tariffs: [], partner_terms_version: "x" } };
const wiz = async (n = 5) => { await ev((n) => l43OpenWizard(n, null), n); await wait(200); };
const next = async () => { await p.click("#l43-w-next"); await wait(200); };
const at = async () => ev(() => l43W.step), st = () => txt("#l43-w-status"), prof = () => ev(() => ({ rate: Store.me.hourly_rate, takt: Store.me.billing_takt, remote: Store.me.remote_price, t: normTariffs(Store.me.custom_tariffs).filter((x) => /^l43_/.test(x.id)).map(({ id, unit, price, ul, fixed }) => ({ id, unit, price, ...(ul ? { ul } : {}), ...(fixed ? { fixed } : {}) })) }));
const put = async (k, price, s, n) => { await p.fill(`#w43-${k}`, price); if (s) await p.selectOption(`#w43-${k}-step`, s); if (n !== undefined) await p.fill(`#w43-${k}-n`, n); };
const eq = (a, b) => JSON.stringify(a) === JSON.stringify(b) || { ist: a, soll: b };
/* Speicher mit Fehlern: null = klappt */
const store = (err) => ev((err) => { globalThis.up = []; globalThis.rm = []; Store.sb.storage = { from: (b) => ({ upload: async (path, body, o) => { if (err === "netz") throw new TypeError("Failed to fetch"); if (err) return { data: null, error: { message: err } }; up.push({ b, path, size: body.size, type: o.contentType }); return { data: { path }, error: null }; }, remove: async (x) => { rm.push(...x); return { error: null }; }, list: async () => ({ data: [] }), download: async () => ({ data: new Blob(["%PDF-1.4"], { type: "application/pdf" }), error: null }) }) }; }, err);
const pdf = (mb, head = "%PDF-1.4\n") => ({ name: "Zeugnis.pdf", mimeType: "application/pdf", buffer: Buffer.concat([Buffer.from(head), Buffer.alloc(Math.round(mb * MB))]) });
const pick = async (f, k = "w43d") => { await p.setInputFiles(`#${k}-doc`, f); await wait(350); };

await T.setup(TR); await wiz();
await step("Schritt 5: 15 € je 30 Min. ohne Fehler, Vorschau der Formel, nichts läuft über", async () => {
  await put("hour", "15", "30"); await put("call", "5"); await T.shot("1-shag5", null);
  const a = await txt("#w43-hour-p"), b = await txt("#w43-call-p"), w = await wide(), over = await ev(() => { const m = document.querySelector(".l43-wiz").getBoundingClientRect(); return [...document.querySelectorAll(".l203-row > *")].some((x) => x.offsetWidth && x.getBoundingClientRect().right > m.right); }), opt = await ev(() => [...document.querySelectorAll("#w43-call-step option")].map((x) => x.textContent).join("|")); await next();
  return (/15 € \/ 30 мин/.test(a) && /5 € \/ .*30 мин/.test(b) && !w && !over && opt.split("|").length === 7 && (await at()) === 6 && !(await st())) || { a, b, w, over, opt, s: await st() };
});
await step("Gespeichert: Schritt im Tarif, Stundensatz umgerechnet", async () => { await next(); return eq(await prof(), { rate: 30, takt: 30, remote: 5, t: [{ id: "l43_hour", unit: "interval_30", price: 15 }, { id: "l43_call", unit: "piece", price: 5, fixed: true }] }); });
await step("Alle N Min.: Feld erscheint, 0 / leer / 500 abgelehnt, 20 gespeichert und wieder geladen", async () => {
  await wiz(); const hid = !(await vis("#w43-hour-n")); await put("hour", "10", "n"); const on = await vis("#w43-hour-n"), bad = [];
  for (const n of ["", "0", "500", "7,5"]) { await p.fill("#w43-hour-n", n); await next(); if ((await at()) !== 5 || !/1.*240/.test(await st())) bad.push(n); }
  await p.fill("#w43-hour-n", "20"); await put("call", "0,50", "1"); await T.shot("2-kazhdye-n", null); const w = await wide(); await next(); await next();
  const r = await prof(); await wiz(); const back = await ev(() => ["#w43-hour", "#w43-hour-step", "#w43-hour-n", "#w43-call", "#w43-call-step"].map((x) => document.querySelector(x).value).join()); await ev(() => ocClose());
  const x = eq(r, { rate: 30, takt: 20, remote: 0.5, t: [{ id: "l43_hour", unit: "interval_n", price: 10, ul: "20" }, { id: "l43_call", unit: "minute", price: 0.5 }] });
  return (hid && on && !bad.length && !w && x === true && back === "10,n,20,0,5,1") || { hid, on, bad, w, x, back };
});
await step("Grenzen: 1 € und 9.999 € gehen, 10.000 € und Text nicht, eins von beiden genügt", async () => {
  const bad = []; for (const [v, ok] of [["1", 1], ["9999", 1], ["1.500", 1], ["10000", 0], ["abc", 0], ["-5", 0]]) { await wiz(); await put("hour", "", "60"); await put("call", v, "flat"); await next(); if ((await at()) !== (ok ? 6 : 5)) bad.push([v, await st()]); await ev(() => closeChat()); }
  await wiz(); await put("hour", "", "60"); await put("call", "", "flat"); await next(); const none = (await at()) === 5 && !!(await st()); await ev(() => closeChat()); return (!bad.length && none) || { bad, none };
});
await T.setup({ ...TR, me: { ...TR.me, hourly_rate: 40, remote_available: true, remote_price: 25, custom_tariffs: [{ id: "l43_hour", name: "Dolmetschen (pro Stunde)", unit: "hour", price: 40 }, { id: "l43_call", name: "Telefonanruf (Pauschale)", unit: "piece", price: 25, fixed: true }, { id: "x1", name: "Formulare Ausfüllen", unit: "piece", price: 12 }] } }); await wiz();
await step("Altes Profil: 60 Min. und Pauschale bis 30 Min. vorbelegt, Speichern ändert nichts", async () => {
  const v = await ev(() => ["#w43-hour", "#w43-hour-step", "#w43-call", "#w43-call-step"].map((x) => document.querySelector(x).value).join()); await next(); await next(); const r = eq(await prof(), { rate: 40, remote: 25, t: [{ id: "l43_hour", unit: "hour", price: 40 }, { id: "l43_call", unit: "piece", price: 25, fixed: true }] }), own = await ev(() => Store.me.custom_tariffs.some((x) => x.name === "Formulare Ausfüllen" && x.price === 12));
  return (v === "40,60,25,flat" && r === true && own) || { v, r, own };
});
await T.setup({ ...TR, me: { ...TR.me, hourly_rate: 35, custom_tariffs: null } }); await wiz();
await step("Nur alter Stundensatz ohne Tarife: 35 € je 60 Min.", async () => { const v = await ev(() => document.querySelector("#w43-hour").value + document.querySelector("#w43-hour-step").value); await ev(() => closeChat()); return v === "3560" || v; });

await T.setup(TR); await store(null); await wiz(6);
await step("Schritt 6: Hinweis auf RU / UK / DE nennt 5 MB, nirgends 600 KB", async () => { const r = {}; for (const l of ["ru", "uk", "de"]) { await ev((l) => { closeChat(); changeLanguage(l); l43OpenWizard(6, null); }, l); await wait(150); r[l] = await txt("#w43d-docbox"); } await ev(() => { closeChat(); changeLanguage("ru"); l43OpenWizard(6, null); }); await wait(150); return (/5 МБ/.test(r.ru) && /5 МБ/.test(r.uk) && /5 MB/.test(r.de) && !/600/.test(JSON.stringify(r)) && r.ru !== r.uk) || r; });
await step("PDF mit 1 MB und 3 MB: privater Speicher, eigener Ordner, nur Verweis im Profil", async () => {
  await pick(pdf(1)); const e1 = await st(); await pick(pdf(3)); await T.shot("3-shag6-pdf", null); const nm = await txt("#w43d-docbox"), u = await ev(() => up), r1 = await ev(() => rm); await next();
  const d = await ev(() => Store.me.diploma_doc_base64), pub = await ev(() => sent.some((x) => x[0] === "translator_documents"));
  return (!e1 && u.length === 2 && u.every((x) => x.b === "translator-docs" && x.path.startsWith("d1/nw-") && x.type === "application/pdf") && r1.join() === u[0].path && /3[.,]0 (MB|МБ)/.test(nm) && d === `storage:${u[1].path}#${u[1].size}` && !pub) || { e1, u, r1, nm, d, pub };
});
await step("Zu groß, falsches Format, beschädigt, kein Netz, Serverfehler: klarer Text mit echter Größe", async () => {
  const r = {}; await wiz(6); const t = async (k, f, e = null) => { await store(e); await pick(f); r[k] = await st(); };
  await t("big", pdf(6.2)); await T.shot("4-slishkom-bolshoy", null); await t("jpg", { name: "a.jpg", mimeType: "image/jpeg", buffer: Buffer.alloc(7 * MB) }); await t("docx", { name: "a.docx", mimeType: "application/msword", buffer: Buffer.alloc(2 * MB) }); await t("bad", pdf(1, "kaputt")); await t("net", pdf(2), "netz"); await t("srv", pdf(2), "The object exceeded the maximum allowed size"); await t("rls", pdf(2), "new row violates row-level security policy");
  await store(null); await pick(pdf(1)); const after = await st(); await ev(() => closeChat());
  return (/6[.,]2/.test(r.big) && /5[.,]?0? ?(MB|МБ)/.test(r.big) && /7[.,]0/.test(r.jpg) && /2[.,]0/.test(r.docx) && /1[.,]0/.test(r.bad) && /2[.,]0/.test(r.net) && /2[.,]0/.test(r.srv) && /2[.,]0/.test(r.rls) && new Set([r.docx, r.bad, r.net, r.srv, r.rls]).size === 5 && !after && !/[äöüß]|Datei/.test(Object.values(r).join())) || { r, after };
});
await step("Dokumentenliste im Profil: derselbe Grenzwert und Text", async () => { const f = await ev(async (n) => { const f = (s, ty, h) => new File([h, new Uint8Array(s)], "a", { type: ty }), a = await l47Prepare(f(n, "application/pdf", "%PDF-")), b = await l47Prepare(f(3e6, "application/pdf", "%PDF-")), c = await l47Prepare(f(n, "image/png", "x")); return { a: a.err, b: !b.err && b.size, c: c.err }; }, 6 * MB); return (/6[.,]0/.test(f.a) && f.b > 3e6 && f.a === f.c) || f; });

const t203 = (x) => ({ custom_tariffs: x }), S30 = { id: "l43_hour", name: "Dolmetschen", unit: "interval_30", price: 15 }, CM = { id: "l43_call", name: "Telefonanruf", unit: "minute", price: 0.5 };
await T.setup({ role: "client", hash: "#katalog", set: { marketplace_enabled: true }, catalog: [{ id: "d1", display_name: "Олена", languages: "Ukrainisch", city: "Stuttgart", services: "", specs: [], docs: [], reviews: 0, availability: "available", price: { hour: 30, step: { price: 15, unit: "interval_30" }, call: { price: 0.5, unit: "minute" } } }, { id: "d2", display_name: "Іван", languages: "Ukrainisch", city: "Stuttgart", services: "", specs: [], docs: [], reviews: 0, availability: "available", price: { hour: 40 } }] });
await step("Katalog: genaue Formel, altes Profil wie bisher", async () => { const s = await txt("#app"); await T.shot("5-katalog"); return (/15 € \/ 30 мин/.test(s) && /0,50 € \/ мин/.test(s) && /40,00 € \/ час/.test(s) && !(await wide())) || s.slice(0, 900); });
await step("Profil des Dolmetschers: dieselbe Formel, ohne doppelten Stundensatz", async () => { const s = await ev((x) => { const d = document.createElement("div"); d.innerHTML = l179ListHTML(l179Rows({ id: "d1", full_name: "O", role: "translator", hourly_rate: 30, ...x }, [])); return d.innerText.replace(/\u00a0/g, " "); }, t203([S30, CM])); return (/15 € \/ 30 мин/.test(s) && /0,50 € \/ мин/.test(s) && !/30,00/.test(s)) || s; });
await T.setup({ ...TR, me: { ...TR.me, hourly_rate: 30, billing_takt: 30, ...t203([S30, CM]) } });
await step("Rechner im Angebot: 75 Min. = 3 × 15 € = 45 €", async () => { const r = await ev(() => { const c = tariffCatalog(loadProfile()), it = c.find((x) => x.ref === "l43_hour"), q = defQty(it, { durationMin: 75 }), l = lineCalc(it, q), cl = c.find((x) => x.ref === "l43_call"); return { lab: catLabel(it).replace(/\u00a0/g, " "), q, l, call: catLabel(cl).replace(/\u00a0/g, " "), n: c.filter((x) => x.unit === "hour").length }; }); return (/15 € \/ 30 мин/.test(r.lab) && r.q === 3 && JSON.stringify(r.l).includes("45") && /0,50 € \/ мин/.test(r.call) && r.n === 0) || r; });
await step("Formel in RU / UK / DE", async () => { const r = await ev(() => ["ru", "uk", "de"].map((l) => { changeLanguage(l); return [l203Txt(15, "interval_30"), l203Txt(30, "hour"), l203Txt(0.5, "minute"), l203Txt(12, "interval_n", "45"), l203Txt(5, "piece", "", true)].join("|").replace(/\u00a0/g, " "); })); await ev(() => changeLanguage("ru")); return (r[0].startsWith("15 € / 30 мин|30 € / час|0,50 € / мин|12 € / 45 мин|5 € / ") && r[2] === "15 € / 30 Min.|30 € / Stunde|0,50 € / Minute|12 € / 45 Min.|5 € / Anruf bis 30 Min.") || r; });
const r = await T.done(); process.exit(r.failed ? 1 : 0);
