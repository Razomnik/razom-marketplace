// RAZOM · Teil 229: Kunde löschen in der Verwaltung – gelöscht, anonymisiert, abgelehnt, Serverfehler, auf DE / UA / RU.
//   SHOT229=/pfad node tests/e2e/loeschen229.mjs
import { open } from "./lib.mjs";
const T = await open("teil229", "SHOT229"), { p, ev, wait, txt, n } = T;
const CRM = [{ id: "k1", full_name: "Тест Приклад", phone_norm: "+4915100000002", email: "t@example.org", grp: "client", profile_id: "c1", coupons: [] }, { id: "k2", full_name: "Карта Безакаунта", phone_norm: "+4915100000003", grp: "client", coupons: [] }];
const PROF = [{ id: "nik", role: "admin", full_name: "Admin Muster" }, { id: "c1", role: "client", full_name: "Тест Приклад", email: "t@example.org", phone: "+4915100000002" }];
const start = async (lang = "ru") => {
  await T.setup({ role: "admin", lang, hash: "#crm", rpc: { crm_clients: CRM }, store: { profiles: PROF } });
  await ev(() => { globalThis.BOT = { ok: true, result: { ok: true, mode: "deleted", login_removed: true } }; Store.sb.functions.invoke = async (f, o) => { const b = o && o.body || {}; calls.push(["bot:" + b.method, b.payload]); if (b.method !== "clientDelete") return { data: { ok: true } }; if (BOT === "throw") throw new Error("Failed to fetch"); return { data: BOT }; }; });
};
const del = async (bot, id = "k1") => { await ev(async ([b, id]) => { try { ocClose(); } catch (e) { /* zu */ } BOT = b; RPC.crm_clients = RPC.crm_clients; await l66OpenCard(id); const d = document.getElementById("l73-danger"); for (let x = d; x; x = x.parentElement) if (x.tagName === "DETAILS") x.open = true; d.scrollIntoView(); const c = document.getElementById("l73-del-ok"); c.checked = true; c.dispatchEvent(new Event("change", { bubbles: true })); document.querySelector("[data-l73-cdel]").click(); }, [bot, id]); await wait(400); };
const RAW = /violates|constraint|foreign key|orders_client|Failed to fetch|profiles/i;

await start();
await T.step("Ohne Rechnung: Server löscht, Meldung „Удалено полностью“, Fenster zu", async () => { await del({ ok: true, result: { mode: "deleted", login_removed: true } }); const c = await T.calls("bot:clientDelete"), m = await txt("#toast"); return (c.length === 1 && c[0][1].client === "k1" && /Удалено полностью. E-mail и телефон снова свободны/.test(m) && await n("#l73-danger") === 0) || { c, m }; });
await T.step("Mit Rechnung: Fenster erklärt die Anonymisierung", async () => { await del({ ok: true, result: { mode: "anonymised", login_removed: true, kept: ["invoices"] } }); const m = await txt("#oc-modal"); await T.shot("anonim", null); return (/Обезличено по DSGVO/.test(m) && /E-mail и телефон снова свободны/.test(m) && /выставленных счетах имя остаётся/.test(m) && !await T.wide()) || m; });
await T.step("Anmeldung nicht entfernt: deutlich gesagt", async () => { await del({ ok: true, result: { mode: "deleted", login_removed: false } }); const m = await txt("#l229-done"); return (/Вход удалить не получилось/.test(m) && !/снова свободны/.test(m)) || m; });
for (const [lang, re] of [["de", /Geld reserviert/], ["uk", /зарезервовано гроші/], ["ru", /зарезервированы деньги/]]) {
  await T.step(`Grund auf ${lang}`, async () => { await start(lang); await del({ ok: false, reason: "open_money" }); const m = await txt("#l73-del-st"); return (re.test(m) && await ev(() => !document.querySelector("[data-l73-cdel]").disabled)) || m; });
}
await T.step("Hinweis vor dem Löschen", async () => { await del({ ok: false, reason: "server" }); await p.click('[data-l125-tab="acc"]'); await wait(150); await ev(() => { document.getElementById("l73-del-st").textContent = ""; }); const m = await txt("#l73-danger"); await T.shot("kartochka", "#l73-danger"); return /обезличивается по DSGVO/.test(m) || m; });
await T.step("Serverfehler und kein Netz: nie der rohe Text", async () => { const o = []; for (const b of [{ ok: false, reason: "server" }, { ok: false, description: 'update or delete on table "profiles" violates foreign key constraint' }, "throw"]) { await del(b); o.push(await txt("#l73-del-st")); } return (o.every((x) => x && !RAW.test(x)) && /Удалить не получилось/.test(o[0]) && /Нет соединения/.test(o[2])) || o; });
await T.step("Edge Function noch alt: Datenbank löscht selbst, roher Fehler bleibt verborgen", async () => {
  await ev(() => { RPC.crm_client_delete = { ok: true, mode: "deleted", login_removed: true }; }); await del({ ok: false, description: "Methode nicht erlaubt" }, "k2"); const c = await T.calls("crm_client_delete"), m = await txt("#toast");
  await ev(() => { fails.add("crm_client_delete"); }); await del({ ok: false, description: "Methode nicht erlaubt" }); const e = await txt("#l73-del-st"); return (c.length === 1 && c[0][1].p_client === "k2" && /Удалено полностью/.test(m) && /Удалить не получилось/.test(e)) || { c, m, e };
});
await T.step("„Profil / Duplikat löschen“: ohne Übertragung derselbe Weg, mit Übertragung wie bisher", async () => {
  const go = async (into) => { await ev(async (into) => { try { ocClose(); } catch (e) { /* zu */ } Store.profiles = [...Store.profiles.filter((x) => x.id !== "c1"), { id: "c1", role: "client", full_name: "Тест Приклад" }]; BOT = { ok: true, result: { mode: "deleted", login_removed: true } }; RPC.admin_delete_profile = { ok: true, deleted: true }; calls.length = 0; l70OpenDelete("c1"); document.getElementById("l70-into").value = into; const c = document.getElementById("l70-ok"); c.checked = true; c.dispatchEvent(new Event("change")); document.getElementById("l70-go").click(); }, into); await wait(400); return [await T.calls("bot:clientDelete"), await T.calls("admin_delete_profile")]; };
  const [a, a2] = await go(""), [b, b2] = await go("nik"); return (a.length === 1 && a[0][1].profile === "c1" && !a2.length && !b.length && b2.length === 1 && b2[0][1].p_into === "nik") || { a, a2, b, b2 };
});
process.exit((await T.done()).failed ? 1 : 0);
