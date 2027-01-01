// RAZOM · Teil 212: kein stilles „Gespeichert“. Fehlt in der Datenbank eine Spalte, meldet die App das Feld; „Über mich“ vom Gerät wird nachgereicht. Erfundene Daten.
import { open } from "./lib.mjs";
const T = await open("teil212a", "SHOT212"), { p, ev, step, wait } = T;
const ME = { full_name: "Дарина Приклад", languages: "Ukrainisch", postal_code: "70173", street: "Musterweg", house_number: "1", city: "Stuttgart", address: "Musterweg 1\n70173 Stuttgart", hourly_rate: 50, bio_de: null, bio_ua: null, bio_ru: null };
const start = async (me = {}, no = []) => {
  await T.setup({ role: "translator", hash: "#profil", realSave: true, me: { ...ME, ...me } });
  await ev((no) => { lsDel("razom.schema.missing2"); L140.uid = Store.me.id; L140.bill = {};
    globalThis.up = []; const from = Store.sb.from;
    Store.sb.from = (t) => t !== "profiles" ? from(t) : new Proxy({}, { get: (_, k) => k === "update" ? (r) => ({ eq: async () => { const m = no.find((c) => c in r); if (m) return { error: { message: `Could not find the '${m}' column of 'profiles' in the schema cache` } }; up.push({ ...r }); return { error: null }; } }) : from(t)[k] }); }, no);
};
await step("Alle Spalten da: „Über mich“ kommt an", async () => { await start(); const r = await ev(async () => [await l204Save({ bio_de: "Hallo" }), up.at(-1).bio_de, Store.me.bio_de]); return JSON.stringify(r) === '[{},"Hallo","Hallo"]' || r; });
await step("Spalte fehlt: Fehler statt „Gespeichert“, der Rest ist gespeichert, auch beim zweiten Mal", async () => {
  await start({}, ["bio_de"]); const f = () => ev(async () => { const r = await l204Save({ bio_de: "Hallo" + up.length, bio_ru: "Привет" + up.length }); return [r.error, Store.me.bio_de, Store.me.bio_ru, up.at(-1).bio_ru]; });
  const a = await f(), b = await f(), c = await ev(async () => (await l204Save({ bio_de: "nur" })).error);
  return (/Не сохранено: bio_de/.test(a[0]) && a[1] === null && a[2] === "Привет0" && a[3] === "Привет0" && /bio_de/.test(b[0]) && b[2] === "Привет1" && /bio_de/.test(c)) || [a, b, c]; });
await step("Im Formular steht kein „Сохранено“, wenn die Beschreibung fehlt", async () => {
  await start({}, ["bio_de"]); await p.fill("#f-bio", "Mein Text"); await p.click("#l205-go"); await wait(300); const s = await ev(() => document.getElementById("l205-bar").textContent + document.getElementById("save-status")?.textContent);
  return (/Не сохранено: bio_de|Не удалось сохранить/.test(s) && !/Сохранено\./.test(s) && (await p.inputValue("#f-bio")) === "Mein Text") || s; });
await step("Interne Felder der App melden nichts", async () => { await start({}, ["onboarding_hidden"]); return (await ev(async () => JSON.stringify(await saveMe({ onboarding_hidden: true })))) === "{}"; });
await step("Text vom Gerät wird einmal nachgereicht, nie über Gespeichertes", async () => {
  await start(); const go = (me) => ev(async (me) => { up.length = 0; Object.assign(Store.me, me); lsSet(STORE_KEY + ":" + Store.me.id, JSON.stringify({ bio: "Vom Gerät", bioRu: "С телефона" })); await l212Bio(); return [up.length, Store.me.bio_de, Store.me.bio_ru]; }, me);
  const a = await go({}), b = await go({ bio_de: "", bio_ua: "", bio_ru: "" }), c = await go({ bio_de: "Server", bio_ua: null, bio_ru: null }); return ([a, b, c].flat().join() === "1,Vom Gerät,С телефона,0,,,0,Server,") || [a, b, c]; });
await step("Chat ohne Textspalte: Fehler statt leerer Nachricht", async () => { await start(); const r = await ev(async () => { Store.sb.from = () => ({ insert: async () => ({ error: { message: "Could not find the 'content' column of 'messages' in the schema cache" } }) }); try { await dbInsert("messages", { id: "1", order_id: "o", content: "x" }, MSG_CORE); return "still"; } catch (e) { return e.message; } }); return /content/.test(r) || r; });
await step("Teil 213: Auftrag mit fehlender Spalte nennt das Feld", async () => { await start(); const r = await ev(async () => { Store.sb.from = () => ({ insert: async (x) => ("case_number" in x ? { error: { message: "Could not find the 'case_number' column of 'orders' in the schema cache" } } : { error: null }) }); const a = await dbInsert("orders", { id: "1", client_id: "c", case_number: "AZ" }, ORDER_CORE); return [a.lost.join(), document.getElementById("toast").textContent]; }); return (r[0] === "case_number" && /Не сохранено: case_number/.test(r[1])) || r; });
process.exit((await T.done()).failed ? 1 : 0);
