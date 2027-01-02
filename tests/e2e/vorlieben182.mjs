// RAZOM · Teil 182: „Meine Vorlieben“ des Kunden (Katalog, Startseite); Dolmetscher: nur Ruhezeit und Preise in der Karte, kein Filter mehr (Teil 214)
import { open } from "./lib.mjs";
const T = await open("teil182", "SHOT182"), { p, ev, wait, txt, n, step, setup, shot, vis } = T;
const saved = async (side) => { await wait(500); return (await T.calls("razom_prefs_set")).filter((c) => c[1].p_side === side).at(-1)?.[1].p; };
const CAT = [{ id: "t1", display_name: "Анна Р", languages: ["Russisch"], city: "Stuttgart", service_cities: "Esslingen", services: "oral_onsite", specs: ["jobcenter"], docs: [{ title: "Zertifikat C1", kind: "certificate" }], rating: 4.1, reviews: 3, price: { hour: 40 }, sworn: false },
  { id: "t2", display_name: "Борис У", languages: ["Ukrainisch"], city: "Ludwigsburg", services: "oral_onsite", specs: [], docs: [], rating: 4.9, reviews: 2, price: { hour: 30 }, sworn: true }];

const wish = async () => { await ev(() => l140Open("wish")); await wait(400); };
await setup({ hash: "#einstellungen", catalog: CAT, rpc: { razom_client_catalog: CAT } }); await wish();
await step("Kunde: Einstellungen → „Мои предпочтения“, Voreinstellung „Standard“", async () => { const a = await txt("#l182-c"); await p.click("#l182-c details summary"); await shot("1-klient", "#l182-c"); return (/Сколько вы хотите видеть/.test(a) && (await ev(() => document.querySelector('#l182-c [aria-checked="true"]').dataset.l182Pre)) === "standard" && !(await T.wide())) || a; });
await step("Kompakt: sofort gespeichert, Hinweise und Angebote aus", async () => { await p.click('#l182-c [data-l182-pre="compact"]'); const v = await saved("client"), st = await txt("#l182-cst"); return (v.preset === "compact" && v.hints === false && v.bonus === false && v.detail === "compact" && !(await p.isChecked("#l182-hints")) && /Сохранено/.test(st)) || { v, st }; });
await step("Einzelne Schalter: eigene Auswahl", async () => { await p.selectOption("#l182-lang", "Ukrainisch"); await p.selectOption("#l182-sort", "rating"); await p.fill("#l182-city", "Людвигсбург"); await p.check("#l182-sworn"); const v = await saved("client"); return (v.preset === "own" && v.lang === "Ukrainisch" && v.sort === "rating" && v.city === "Людвигсбург" && v.sworn === true && v.detail === "compact") || v; });
await step("Katalog startet mit den Vorlieben, „Alle zeigen“ hebt sie auf", async () => { await T.go("#katalog"); const a = await txt("#l178"); await shot("2-katalog"); await p.click("#l178-cnt [data-l178-reset]"); await wait(); const b = await txt("#l178-list"); return (/Борис/.test(a) && !/Анна/.test(a) && /Скрыто фильтрами: 1/.test(a) && /Борис[\s\S]*Анна/.test(b) && !/Zertifikat/.test(b)) || { a, b }; });
await step("Fehler beim Speichern wird gezeigt", async () => { await wish(); await ev(() => fails.add("razom_prefs_set")); await p.click('#l182-c [data-l182-pre="max"]'); await wait(500); return /не получилось|не удалось/i.test(await txt("#l182-cst")) || txt("#l182-cst"); });
const tomorrow = ["o1", "angenommen", 1, { price: "40" }];
await setup({ hash: "#anfragen", orders: [tomorrow], prefs: { client: { hints: false, bonus: false }, translator: {} } });
await step("Startseite: ohne Hinweise kein Balken, die Anfrage bleibt", async () => (!(await vis('.l162-ban[data-k="upcoming_meeting"]')) && /Ludwigsburg/.test(await txt("#app"))) || txt("#app"));
await setup({ hash: "#anfragen", orders: [tomorrow] });
await step("Ohne Vorlieben wie bisher", async () => vis('.l162-ban[data-k="upcoming_meeting"]'));

const o = (id, x) => [id, "offen", 4, { clientId: "", kunde: "", beschreibung: "", estimateBreakdown: null, ort: "Stuttgart", shortTitle: "Termin bei einer Behörde", ...x }];
const FEED = [o("a"), o("b", { sprache: "Arabisch", shortTitle: "Begleitung zu einem Termin" }), o("c", { ort: "München", sprache: "Ukrainisch" }), o("d", { serviceType: "oral_phone", ort: "Remote", price: "10", durationMin: 60 }), o("e", { shortTitle: "Termin bei Gericht oder Notar" })];
const me = { languages: "Ukrainisch,Russisch,Arabisch", postal_code: "70173" }, ids = () => ev(() => [...document.querySelectorAll("#boerse-body [data-oid]")].map((x) => x.dataset.oid).sort().join(""));
await setup({ role: "translator", me, market: true, hash: "#boerse", orders: FEED });
await step("Dolmetscher: alles sichtbar", async () => (await ids()) === "abcde" || ids());
const PR = { client: {}, translator: { langs: ["Russisch", "Ukrainisch"], cats: ["behoerde", "sonst"], cities: ["Штутгарт"], radius: 30, min_rate: 25, blocks: { kpi: false, news: false, steps: false }, show: { price: false }, quiet: { on: false, from: "21:00", to: "07:00" } } };
await setup({ role: "translator", me, market: true, hash: "#boerse", orders: FEED, prefs: PR });
await step("Früher gespeicherter Filter wirkt nicht mehr im Verborgenen", async () => { const a = await ids(); await T.go("#dashboard"); return (a === "abcde" && !(await n("#l182-hid")) && (await vis("#st-count")) && (await vis('[data-l191-b="rate"]'))) || a; });
await step("Benachrichtigungen und Ruhezeit: alte Ruhezeit steht da, Speichern behält „Preise zeigen“ und räumt den Filter weg", async () => {
  await T.go("#einstellungen"); await p.click('[data-l140-open="notify"]'); await wait(300); const a = [await p.inputValue("#l182-qf"), await vis("#l140-n-orders"), await vis("#l182-q"), await n("[data-l182-pre], [data-l182-l]")]; await p.check("#l182-q"); const v = await saved("translator"); await T.shot("4-uvedomleniya", null);
  return (a.join() === "21:00,true,true,0" && JSON.stringify(v) === '{"show":{"price":false},"quiet":{"on":true,"from":"21:00","to":"07:00"}}' && !(await T.wide())) || { a, v }; });
await step("Alter Link „prefs“ führt zu den Benachrichtigungen", async () => { await ev(() => l140Open("prefs")); await wait(200); return vis("#l182-q"); });
await step("Preise in der Karte: Schalter im Profil, Pflichtverbote als Text", async () => { await T.go("#profil"); const a = await p.isChecked("#f-show-price"); await p.check("#f-show-price"); await p.click("#l205-go"); await wait(700); const v = await saved("translator"); return (!a && /Телефон, e-mail, адрес, налоговый номер/.test(await txt(".l209-show")) && v.show.price === true && v.quiet.on === true) || { a, v }; });
await step("Ruhezeit: Glocke zeigt nur Dringendes", async () => ev(() => { const m = (x) => { const [h, i] = x.split(":").map(Number); return h * 60 + i; }, now = new Date().toLocaleTimeString("de-DE", { timeZone: "Europe/Berlin", hour: "2-digit", minute: "2-digit" }), h = (d) => String((Number(now.slice(0, 2)) + d + 24) % 24).padStart(2, "0") + ":30"; L182.t.quiet = { on: true, from: h(-2), to: h(2) }; const a = isQuiet(); L182.t.quiet = { on: true, from: h(2), to: h(4) }; return a === true && l182Quiet(m) === false; }));
await step("Benachrichtigungen: Schalter speichern wie bisher; im Punkt „Aussehen“ stehen sie nicht mehr", async () => { await setup({ role: "translator", me, hash: "#einstellungen", realSave: true }); await ev(() => l140Open("notify")); await wait(200); await p.uncheck("#l140-n-chat"); await wait(300); const a = await ev(() => l140Prefs().chat); await p.uncheck("#l140-n-inapp"); await wait(300); const b = await vis("#l140-n-sub"); await ev(() => l140Open("look")); await wait(200); return (a === false && !b && (await vis("[data-l140-lang]")) && !(await vis("#l140-n-inapp"))) || [a, b]; });
await setup({ role: "admin", hash: "#einstellungen" });
await step("Admin: kein Bereich für Vorlieben", async () => !(await n('[data-l140-open="prefs"], [data-l140-open="notify"]')));
process.exit((await T.done()).failed ? 1 : 0);
