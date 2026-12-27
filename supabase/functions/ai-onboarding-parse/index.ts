// supabase/functions/ai-onboarding-parse/index.ts
// RAZOM · Teil 148: Einrichtung per KI. Liest Text und/oder Screenshot und gibt einen geprüften Vorschlag zurück.
// Diese Funktion speichert nichts am Profil: das macht erst razom_setup_apply nach „Übernehmen“ in der App.
//
// Aufruf (nur angemeldet, Rolle translator oder admin):
//   { action: "status" }                                        → { ok, ready, left }
//   { mode, lang, text?, image?: { type, data }, draft?, asked? } → { ok, result, left }
//   Fehler: { ok: false, reason: auth | access | off | limit | image | empty | invalid | busy | error }
// Kosten: jede Anfrage wird VOR dem KI-Aufruf in razom_ai_setup_take gezählt (je Nutzer und Tag/Monat, dazu ein
//   Monatslimit für alle). Ist die Zählung nicht möglich, wird nicht gefragt.
//   Fehler beim Anbieter, die nichts kosten, werden zurückgebucht.
// Secrets: MISTRAL_API_KEY, optional AI_SETUP_MODEL (siehe _shared/ai_setup.ts).
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";
import { aiConfig, askAi, cleanSetup, readInput } from "../_shared/ai_setup.ts";
import { withCors } from "../_shared/cors.ts";
import { ipRateOk, tooMany } from "../_shared/security.ts";
import { cleanJsonBody } from "../_shared/validate.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const HEADERS = "authorization, apikey, content-type, x-client-info";
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });
const no = (reason: string, s = 200) => json({ ok: false, reason }, s);

Deno.serve(withCors(async (req: Request) => {
  if (req.method !== "POST") return no("invalid", 405);
  if (!(await ipRateOk(admin, req, "aisetup", 40, 600))) return tooMany();
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: u } = jwt ? await admin.auth.getUser(jwt) : { data: null };
  if (!u?.user) return no("auth", 401);
  const { data: p } = await admin.from("profiles").select("role").eq("id", u.user.id).maybeSingle();
  if (p?.role !== "translator" && p?.role !== "admin") return no("access", 403);

  const body = await cleanJsonBody(req, 4_200_000, false);
  if (!body.ok) return no(body.status === 413 ? "image" : "invalid", body.status);
  const cfg = aiConfig((k) => Deno.env.get(k));
  const take = async (n: 1 | 0 | -1) => {
    const { data, error } = await admin.rpc("razom_ai_setup_take", { p_user: u.user.id, p_n: n });
    return error || !data ? { ok: false, left: 0 } : data as { ok: boolean; left: number };
  };
  if (body.body.action === "status") { const q = cfg ? await take(0) : { left: 0 }; return json({ ok: true, ready: !!cfg, left: q.left }); }
  if (!cfg) return no("off");

  const inp = readInput(body.body);
  if (!inp.ok) return no(inp.reason);
  const q = await take(1);
  if (!q.ok) return no("limit");
  const a = await askAi(cfg, inp.input);
  // Schlüssel, Guthaben oder Modell sind Sache des Betreibers: Der Grund steht im Protokoll, der Dolmetscher sieht „busy“
  if (!a.ok) return json({ ok: false, reason: a.why === "error" ? "error" : "busy", left: a.why === "error" ? q.left : (await take(-1)).left });
  const year = Number(new Intl.DateTimeFormat("en", { timeZone: "Europe/Berlin", year: "numeric" }).format(new Date()));
  return json({ ok: true, result: cleanSetup(a.raw, inp.input.mode, inp.input.lang, year), left: q.left });
}, "POST, OPTIONS", HEADERS));
