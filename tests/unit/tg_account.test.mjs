// RAZOM · Teil 180: Konto zu einer Telegram-ID (_shared/tg_account.ts)
import { test } from "node:test";
import assert from "node:assert/strict";
const { openTgAccount, tgMail } = await import("../../supabase/functions/_shared/tg_account.ts");

// Nachbildung von Supabase: Konten nach E-Mail, Zuordnung nur in tg_accounts
function fake({ users = [], links = {}, fail = "" } = {}) {
  const db = { users: [...users], links: { ...links }, deleted: [], asked: [] };
  const admin = {
    rpc: async (fn, a) => { db.asked.push(fn); return fail === "rpc" ? { data: null, error: { message: "aus" } } : { data: db.links[a.p_tg] ?? null, error: null }; },
    from: (t) => ({ insert: async (r) => { assert.equal(t, "tg_accounts"); if (fail === "insert") return { error: { message: "voll" } }; db.links[r.telegram_id] = r.user_id; return { error: null }; } }),
    auth: { admin: {
      createUser: async (u) => { if (db.users.some((x) => x.email === u.email)) return { data: { user: null }, error: { message: "exists" } }; const id = "u" + (db.users.length + 1); db.users.push({ id, email: u.email }); return { data: { user: { id } }, error: null }; },
      getUserById: async (id) => ({ data: { user: db.users.find((x) => x.id === id) } }),
      deleteUser: async (id) => { db.deleted.push(id); },
    } },
  };
  return { admin, db };
}

test("Adresse: gleich je Telegram-ID, ohne Geheimnis nicht vorhersagbar", async () => {
  const a = await tgMail(42, "s1");
  assert.match(a, /^tg-42-[0-9a-f]{32}@telegram\.razom\.invalid$/);
  assert.equal(a, await tgMail(42, "s1"));
  assert.notEqual(a, await tgMail(42, "s2")); assert.notEqual(a, await tgMail(43, "s1"));
  await assert.rejects(tgMail(42, ""));
});
test("neues Konto und Wiederkehr nach aufgehobener Verknüpfung", async () => {
  const { admin, db } = fake();
  const a = await openTgAccount(admin, 42, "Anna", "s"), b = await openTgAccount(admin, 42, "Anna", "s");
  assert.equal(a.created, true); assert.deepEqual(b, { ...a, created: false }); assert.equal(db.users.length, 1);
});
test("fremdes Konto mit der alten Adresse wird nicht übernommen", async () => {
  const { admin } = fake({ users: [{ id: "fremd", email: "tg-42@telegram.razom.invalid" }] });
  const a = await openTgAccount(admin, 42, "Anna", "s");
  assert.equal(a.created, true); assert.notEqual(a.uid, "fremd");
});
test("Bestandskonto mit alter Adresse bleibt", async () => {
  const { admin, db } = fake({ users: [{ id: "alt", email: "tg-42@telegram.razom.invalid" }], links: { 42: "alt" } });
  assert.deepEqual(await openTgAccount(admin, 42, "Anna", "s"), { uid: "alt", email: "tg-42@telegram.razom.invalid", created: false });
  assert.equal(db.users.length, 1);
});
test("zwei gleichzeitige Aufrufe ergeben ein Konto", async () => {
  const { admin, db } = fake();
  const r = await Promise.all([openTgAccount(admin, 42, "A", "s"), openTgAccount(admin, 42, "A", "s")]);
  assert.equal(r[0].uid, r[1].uid); assert.equal(db.users.length, 1);
});
test("früheres Konto gelöscht: neues mit anderer Adresse", async () => {
  const { admin } = fake({ users: [{ id: "weg", email: await tgMail(42, "s") }] });
  const a = await openTgAccount(admin, 42, "A", "s");
  assert.equal(a.created, true); assert.notEqual(a.uid, "weg");
});
test("Fehler: kein Konto ohne Zuordnung", async () => {
  assert.ok("error" in await openTgAccount(fake({ fail: "rpc" }).admin, 42, "A", "s"));
  const { admin, db } = fake({ fail: "insert" });
  assert.ok("error" in await openTgAccount(admin, 42, "A", "s")); assert.equal(db.deleted.length, 1);
});
