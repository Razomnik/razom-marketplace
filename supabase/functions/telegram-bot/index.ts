// supabase/functions/telegram-bot/index.ts
// RAZOM · Teil 48: Serverseitiger Proxy für die Telegram Bot API (Telegram-Brücke in der Administration)
// Der Bot-Token liegt nur als Secret TELEGRAM_BOT_TOKEN in Supabase – nicht mehr im Browser (localStorage).
// Nur angemeldete Admins (profiles.role = 'admin'), nur freigegebene Methoden.
//
// Deploy: supabase functions deploy telegram-bot --no-verify-jwt   (Prüfung erfolgt hier im Code)
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const BOT = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const cors = { "Access-Control-Allow-Origin": Deno.env.get("SITE_URL") ?? "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const ALLOWED = new Set(["getMe", "getUpdates", "sendMessage", "getChat", "getWebhookInfo", "setChatMenuButton", "getChatMenuButton"]);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ ok: false, description: "Nur POST" }, 405);
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data } = jwt && !jwt.startsWith("sb_") ? await admin.auth.getUser(jwt) : { data: null };
  const user = data?.user;
  if (!user) return json({ ok: false, description: "Nicht angemeldet" }, 401);
  const { data: p } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
  if (p?.role !== "admin") return json({ ok: false, description: "Nur für Administratoren" }, 403);
  let b: { method?: string; payload?: Record<string, unknown> };
  try { b = await req.json(); } catch { return json({ ok: false, description: "Ungültige Anfrage" }, 400); }
  const method = String(b?.method ?? "");
  if (method === "ping") return json({ ok: true, result: { configured: !!BOT } });
  if (!BOT) return json({ ok: false, description: "TELEGRAM_BOT_TOKEN ist nicht gesetzt" }, 500);
  if (!ALLOWED.has(method)) return json({ ok: false, description: "Methode nicht erlaubt" }, 400);
  try {
    const r = await fetch(`https://api.telegram.org/bot${BOT}/${method}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(b?.payload ?? {}) });
    const j = await r.json().catch(() => ({ ok: false, description: "Keine gültige Antwort von Telegram" }));
    if (j && typeof j.description === "string") j.description = j.description.split(BOT).join("***");
    return json(j, 200);
  } catch {
    return json({ ok: false, description: "Telegram ist nicht erreichbar" }, 502);
  }
});
