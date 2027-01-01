// RAZOM · Teil 182: „Meine Vorlieben“ – Kunde (Katalog, Startseite) und Dolmetscher (Aufträge, Übersicht, Karte, Ruhezeit)
import { open } from "./lib.mjs";
const T = await open("teil182", "SHOT182"), { p, ev, wait, txt, n, step, setup, shot, vis } = T;
const saved = async (side) => { await wait(500); return (await T.calls("razom_prefs_set")).filter((c) => c[1].p_side === side).at(-1)?.[1].p; };
const CAT = [{ id: "t1", display_name: "Анна Р", languages: ["Russisch"], city: "Stuttgart", service_cities: "Esslingen", services: "oral_onsite", specs: ["jobcenter"], docs: [{ title: "Zertifikat C1", kind: "certificate" }], rating: 4.1, reviews: 3, price: { hour: 40 }, sworn: false },
  { id: "t2", display_name: "Борис У", languages: ["Ukrainisch"], city: "Ludwigsburg", services: "oral_onsite", specs: [], docs: [], rating: 4.9, reviews: 2, price: { hour: 30 }, sworn: true }];

await setup({ hash: "#kabinett", catalog: CAT, rpc: { razom_client_catalog: CAT } });
await step("Kunde: Abschnitt in „Meine Karte“, Voreinstellung „Standard“", async () => { const a = await txt("#l182-c"); await p.click("#l182-c details summary"); await shot("1-klient", "#l182-c"); return (/Мои предпочтения/.test(a) && (await ev(() => document.querySelector('#l182-c [aria-checked="true"]').dataset.l182Pre)) === "standard" && !(await T.wide())) || a; });
await step("Kompakt: sofort gespeichert, Hinweise und Angebote aus", async () => { await p.click('#l182-c [data-l182-pre="compact"]'); const v = await saved("client"), st = await txt("#l182-cst"); return (v.preset === "compact" && v.hints === false && v.bonus === false && v.detail === "compact" && !(await p.isChecked("#l182-hints")) && /Сохранено/.test(st)) || { v, st }; });
await step("Einzelne Schalter: eigene Auswahl", async () => { await p.selectOption("#l182-lang", "Ukrainisch"); await p.selectOption("#l182-sort", "rating"); await p.fill("#l182-city", "Людвигсбург"); await p.check("#l182-sworn"); const v = await saved("client"); return (v.preset === "own" && v.lang === "Ukrainisch" && v.sort === "rating" && v.city === "Людвигсбург" && v.sworn === true && v.detail === "compact") || v; });
await step("Katalog startet mit den Vorlieben, „Alle zeigen“ hebt sie auf", async () => { await T.go("#katalog"); const a = await txt("#l178"); await shot("2-katalog"); await p.click("#l178-cnt [data-l178-reset]"); await wait(); const b = await txt("#l178-list"); return (/Борис/.test(a) && !/Анна/.test(a) && /Скрыто фильтрами: 1/.test(a) && /Борис[\s\S]*Анна/.test(b) && !/Zertifikat/.test(b)) || { a, b }; });
await step("Fehler beim Speichern wird gezeigt", async () => { await T.go("#kabinett"); await ev(() => fails.add("razom_prefs_set")); await p.click('#l182-c [data-l182-pre="max"]'); await wait(500); return /не получилось|не удалось/i.test(await txt("#l182-cst")) || txt("#l182-cst"); });
const tomorrow = ["o1", "angenommen", 1, { price: "40" }];
await setup({ hash: "#anfragen", orders: [tomorrow], prefs: { client: { hints: false, bonus: false }, translator: {} } });
await step("Startseite: ohne Hinweise kein Balken, die Anfrage bleibt", async () => (!(await vis('.l162-ban[data-k="upcoming_meeting"]')) && /Ludwigsburg/.test(await txt("#app"))) || txt("#app"));
await setup({ hash: "#anfragen", orders: [tomorrow] });
await step("Ohne Vorlieben wie bisher", async () => vis('.l162-ban[data-k="upcoming_meeting"]'));

const o = (id, x) => [id, "offen", 4, { clientId: "", kunde: "", beschreibung: "", estimateBreakdown: null, ort: "Stuttgart", shortTitle: "Termin bei einer Behörde", ...x }];
const FEED = [o("a"), o("b", { sprache: "Arabisch", shortTitle: "Begleitung zu einem Termin" }), o("c", { ort: "München", sprache: "Ukrainisch" }), o("d", { serviceType: "oral_phone", ort: "Remote", price: "10", durationMin: 60 }), o("e", { shortTitle: "Termin bei Gericht oder Notar" })];
const me = { languages: "Ukrainisch,Russisch,Arabisch", postal_code: "70173" }, ids = () => ev(() => [...document.querySelectorAll("#boerse-body [data-oid]")].map((x) => x.dataset.oid).sort().join(""));
await setup({ role: "translator", me, market: true, hash: "#boerse", orders: FEED });
await step("Dolmetscher ohne Vorlieben: alles sichtbar", async () => (await ids()) === "abcde" || ids());
const PR = { client: {}, translator: { langs: ["Russisch", "Ukrainisch"], cats: ["behoerde", "sonst"], cities: ["Штутгарт"], radius: 30, min_rate: 25, quiet: { on: false } } };
await setup({ role: "translator", me, market: true, hash: "#boerse", orders: FEED, prefs: PR });
await step("Filter: Sprache, Thema, Stadt, Mindestpreis; mit Zähler und „Alle zeigen“", async () => { const a = await ids(), h = await txt("#l182-hid"); await shot("3-lenta"); await p.click("[data-l182-all]"); await wait(); const b = await ids(); await p.click("[data-l182-all]"); await wait(); return (a === "a" && /Скрыто вашими предпочтениями: 4/.test(h) && b === "abcde" && (await ids()) === "a") || { a, h, b }; });
await step("Persönliche Anfrage bleibt immer sichtbar", async () => ev(() => l182Pass({ status: "offen", preferredTranslatorId: "d1", directRequest: true, sprache: "Arabisch", ort: "München", serviceType: "oral_onsite" }, Store.me)));

await setup({ role: "translator", me, hash: "#einstellungen" }); await p.click('[data-l140-open="prefs"]'); await wait();
await step("Einstellungen: eigener Bereich, alles wird sofort gespeichert", async () => {
  await shot("4-perevodchik"); await p.check('[data-l182-l="langs"][value="Russisch"]'); await p.check('[data-l182-l="fmt"][value="remote"]'); await p.fill("#l182-cities", "Stuttgart, Esslingen"); await p.fill("#l182-rate", "30"); await p.click("#l182-t details:nth-of-type(3) summary"); await p.check("#l182-q");
  await shot("5-tikhie", "#l182-t details:nth-of-type(3)"); const v = await saved("translator"); return (v.langs.join() === "Russisch" && v.fmt.join() === "remote" && v.cities.length === 2 && v.min_rate === 30 && v.show.price === true && v.show.cert === true && !(await n("#l182-s-price")) && v.quiet.on && v.quiet.from === "22:00" && !(await T.wide())) || v; });
await step("Pflichtverbote stehen als Text da, ohne Schalter", async () => { await T.go("#profil"); await p.uncheck("#f-show-price"); await p.click("#l205-go"); await wait(700); const v = await saved("translator"); return (/Телефон, e-mail, адрес, налоговый номер/.test(await txt(".l209-show")) && !(await n("#f-show-phone")) && v.show.price === false && v.show.cert === true && v.langs.join() === "Russisch") || v; });
await T.go("#einstellungen"); await ev(() => l140Open("prefs")); await wait();
await step("„Kompakt“ räumt die Übersicht auf", async () => { await p.click('#l182-t [data-l182-pre="compact"]'); const v = await saved("translator"); await T.go("#dashboard"); return (v.blocks.news === false && v.blocks.kpi === true && (await vis('[data-l182-b="kpi"]')) && !(await vis('[data-l182-b="news"]'))) || v; });
await step("Ruhezeit: Glocke zeigt nur Dringendes", async () => ev(() => { const m = (x) => { const [h, i] = x.split(":").map(Number); return h * 60 + i; }, now = new Date().toLocaleTimeString("de-DE", { timeZone: "Europe/Berlin", hour: "2-digit", minute: "2-digit" }), h = (d) => String((Number(now.slice(0, 2)) + d + 24) % 24).padStart(2, "0") + ":30"; L182.t.quiet = { on: true, from: h(-2), to: h(2) }; const a = isQuiet(); L182.t.quiet = { on: true, from: h(2), to: h(4) }; return a === true && l182Quiet(m) === false; }));
await setup({ role: "admin", hash: "#einstellungen" });
await step("Admin: kein Bereich für Vorlieben", async () => !(await n('[data-l140-open="prefs"]')));
process.exit((await T.done()).failed ? 1 : 0);
