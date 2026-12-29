// RAZOM · Teil 180: Konto zu einer Telegram-ID (ohne echtes Postfach, Domain .invalid nach RFC 2606).
// Wiederverwendet wird nur ein Konto, das der Server selbst angelegt hat (Tabelle tg_accounts), nie über eine E-Mail-Adresse.
// Die Adresse neuer Konten ist nicht vorhersagbar, aber für dieselbe Telegram-ID gleich: zwei gleichzeitige Aufrufe ergeben ein Konto.
import { toHex } from "./validate.ts";

const enc = new TextEncoder();
export async function tgMail(tgId: number, secret: string): Promise<string> {
  if (!Number.isSafeInteger(tgId) || tgId <= 0 || !secret) throw new Error("tgMail");
  const key = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = toHex(new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(`razom-tg-account:${tgId}`))));
  return `tg-${tgId}-${mac.slice(0, 32)}@telegram.razom.invalid`;
}

export type TgAccount = { uid: string; email: string; created: boolean } | { error: string };
// deno-lint-ignore no-explicit-any
export async function openTgAccount(admin: any, tgId: number, name: string, secret: string): Promise<TgAccount> {
  const find = async () => {
    const { data, error } = await admin.rpc("razom_tg_account", { p_tg: tgId });
    if (error) throw new Error(error.message);
    return data ? String(data) : "";
  };
  const known = async (uid: string): Promise<TgAccount> => {
    const { data } = await admin.auth.admin.getUserById(uid);
    return { uid, email: String(data?.user?.email ?? ""), created: false };
  };
  try {
    const have = await find();
    if (have) return await known(have);
    let msg = "";
    const rnd = toHex(crypto.getRandomValues(new Uint8Array(16)));
    // zweiter Versuch mit Zufallsadresse: das frühere Konto dieser Telegram-ID wurde gelöscht (DSGVO)
    for (const email of [await tgMail(tgId, secret), `tg-${tgId}-${rnd}@telegram.razom.invalid`]) {
      const { data: cu, error } = await admin.auth.admin.createUser({ email, email_confirm: true, user_metadata: { role: "client", full_name: name, tg_guest: true } });
      const uid = cu?.user?.id ? String(cu.user.id) : "";
      if (uid) {
        const { error: te } = await admin.from("tg_accounts").insert({ user_id: uid, telegram_id: tgId });
        if (te) { await admin.auth.admin.deleteUser(uid).catch(() => {}); return { error: te.message }; }
        return { uid, email, created: true };
      }
      msg = error?.message ?? "";
      for (let i = 0; i < 3; i++) {   // gleichzeitiger Aufruf hat das Konto gerade angelegt
        const again = await find(); if (again) return await known(again);
        await new Promise((r) => setTimeout(r, 250));
      }
    }
    return { error: msg };
  } catch (e) { return { error: String((e as Error)?.message ?? e).slice(0, 200) }; }
}
