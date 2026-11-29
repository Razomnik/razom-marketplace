// supabase/functions/telegram-auth/index.ts
// RAZOM · Teil 48: Anmeldung und Konto-Verknüpfung in der Telegram Mini App
//
// Prüft die initData-Signatur von Telegram SERVERSEITIG (HMAC-SHA-256 mit dem Bot-Token) und
//   mode "login":  meldet ein bereits verknüpftes Konto an (Einmal-Token → supabase.auth.verifyOtp im Browser)
//   mode "link":   verknüpft das angemeldete RAZOM-Konto (Authorization: Bearer <access_token>) mit dem Telegram-Konto
//   mode "unlink": hebt die Verknüpfung auf
// Der Bot-Token verlässt nie den Server.
//
// Secrets (Supabase → Edge Functions → Secrets): TELEGRAM_BOT_TOKEN (von @BotFather), optional SITE_URL (für CORS)
// SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY setzt Supabase automatisch.
// Deploy: supabase functions deploy telegram-auth --no-verify-jwt   (Prüfung erfolgt hier im Code)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const BOT = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const MAX_AGE_S = 24 * 3600;                       // ältere initData wird abgelehnt (Schutz vor Wiederverwendung)
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const cors = { "Access-Control-Allow-Origin": Deno.env.get("SITE_URL") ?? "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const enc = new TextEncoder();

async function hmac(key: Uint8Array, data: string): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey("raw", key, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", k, enc.encode(data)));
}
const hex = (b: Uint8Array) => [...b].map((x) => x.toString(16).padStart(2, "0")).join("");
function safeEq(a: string, b: string) { if (a.length !== b.length) return false; let r = 0; for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i); return r === 0; }

// https://core.telegram.org/bots/webapps#validating-data-received-via-the-mini-app
async function verifyInitData(initData: string) {
  if (!initData || initData.length > 8192) return null;
  const p = new URLSearchParams(initData);
  const hash = p.get("hash") ?? "";
  if (!/^[0-9a-f]{64}$/.test(hash)) return null;
  p.delete("hash");
  const dcs = [...p.entries()].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)).map(([k, v]) => `${k}=${v}`).join("\n");
  const secret = await hmac(enc.encode("WebAppData"), BOT);
  if (!safeEq(hex(await hmac(secret, dcs)), hash)) return null;
  const authDate = Number(p.get("auth_date") ?? 0);
  if (!authDate || Date.now() / 1000 - authDate > MAX_AGE_S) return null;
  let user: { id?: number; username?: string } | null = null;
  try { user = JSON.parse(p.get("user") ?? "null"); } catch { user = null; }
  if (!user || !Number.isSafeInteger(user.id)) return null;
  return { id: user.id as number, username: String(user.username ?? "").slice(0, 64), startParam: String(p.get("start_param") ?? "").slice(0, 64) };
}

async function sessionUser(req: Request) {
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt || jwt.startsWith("sb_")) return null;    // Publishable Key ist kein Nutzer-Token
  const { data } = await admin.auth.getUser(jwt);
  return data?.user ?? null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);
  let b: { mode?: string; init_data?: string; ping?: boolean };
  try { b = await req.json(); } catch { return json({ error: "Ungültige Anfrage" }, 400); }
  if (b?.ping) return json({ ok: true, configured: !!BOT });
  if (!BOT) return json({ error: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" }, 500);
  const tg = await verifyInitData(String(b?.init_data ?? ""));
  if (!tg) return json({ error: "Telegram-Daten ungültig oder abgelaufen" }, 401);
  const now = new Date().toISOString();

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

  // mode "login"
  const { data: link } = await admin.from("telegram_links").select("user_id").eq("telegram_id", tg.id).maybeSingle();
  if (!link) return json({ ok: true, linked: false, start_param: tg.startParam });
  const { data: u } = await admin.auth.admin.getUserById(link.user_id);
  const email = u?.user?.email;
  if (!email || u?.user?.banned_until) return json({ ok: true, linked: false, start_param: tg.startParam });
  const { data: gl, error: ge } = await admin.auth.admin.generateLink({ type: "magiclink", email });
  const tokenHash = gl?.properties?.hashed_token;
  if (ge || !tokenHash) return json({ error: "Anmeldung fehlgeschlagen" }, 500);
  await admin.from("telegram_links").update({ last_login_at: now, telegram_username: tg.username }).eq("user_id", link.user_id);
  return json({ ok: true, linked: true, token_hash: tokenHash, start_param: tg.startParam });
});
