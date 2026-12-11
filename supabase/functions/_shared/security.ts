// supabase/functions/_shared/security.ts
// RAZOM · Teil 79: Sicherheits-Header und Begrenzung der Anfragehäufigkeit (Rate Limiting) für Edge Functions.
//
// Header (an jeder Antwort, über withCors in _shared/cors.ts):
//   Strict-Transport-Security, X-Frame-Options: DENY, X-Content-Type-Options: nosniff,
//   Content-Security-Policy: default-src 'none'; frame-ancestors 'none' (JSON-API, nichts darf geladen/eingebettet werden),
//   Referrer-Policy: no-referrer.
// Rate Limiting: Zähler in public.rate_limits (RPC razom_rate_hit, nur service_role). IP-Adressen werden nur als
//   gesalzener SHA-256-Hash gespeichert (kein Klartext, Löschung nach 1 Tag). Fällt die Datenbank aus, wird nicht blockiert.
// Teil 82: Permissions-Policy (keine Browser-Funktionen für API-Antworten), securityLog() → RPC razom_security_log
//   (append-only Sicherheitsprotokoll, nur service_role; IP nur gehasht, KEINE personenbezogenen Daten in details),
//   safeEqual() aus _shared/validate.ts. Cross-Origin-Resource-Policy bewusst NICHT gesetzt: same-site würde die
//   Abrufe der Mini App (razomhilfe.de / github.io → supabase.co) blockieren.
import { safeEqual } from "./validate.ts";
export { safeEqual };
// deno-lint-ignore no-explicit-any
type SupabaseClient = { rpc: (fn: string, args: Record<string, unknown>) => any };

export const SECURITY_HEADERS: Record<string, string> = {
  "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
  "X-Frame-Options": "DENY",
  "X-Content-Type-Options": "nosniff",
  "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'; base-uri 'none'",
  "Referrer-Policy": "no-referrer",
  "Permissions-Policy": "camera=(), microphone=(), geolocation=(), payment=(), usb=()",   // Teil 82
};

export function clientIp(req: Request): string {
  const xf = req.headers.get("x-forwarded-for") ?? "";
  return (xf.split(",")[0] || req.headers.get("cf-connecting-ip") || req.headers.get("x-real-ip") || "").trim().slice(0, 64);
}

const enc = new TextEncoder();
export async function hashKey(s: string): Promise<string> {
  const salt = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")?.slice(-16) ?? "razom";
  const d = await crypto.subtle.digest("SHA-256", enc.encode("razom-rl:" + salt + ":" + s));
  return [...new Uint8Array(d)].map((x) => x.toString(16).padStart(2, "0")).join("").slice(0, 32);
}

/** true = erlaubt. key z. B. "auth:ip:<hash>", limit Anfragen je windowS Sekunden. */
export async function rateOk(admin: SupabaseClient, key: string, limit: number, windowS: number): Promise<boolean> {
  try {
    const { data, error } = await admin.rpc("razom_rate_hit", { p_key: key, p_limit: limit, p_window_s: windowS });
    if (error) return true;   // Migration fehlt / DB-Fehler: nicht aussperren
    return data !== false;
  } catch { return true; }
}

/** Rate Limit je IP (gehasht). */
export async function ipRateOk(admin: SupabaseClient, req: Request, scope: string, limit: number, windowS: number) {
  const ip = clientIp(req);
  if (!ip) return true;
  return rateOk(admin, `${scope}:ip:${await hashKey(ip)}`, limit, windowS);
}

export const tooMany = (headers: Record<string, string> = {}) =>
  new Response(JSON.stringify({ error: "Zu viele Anfragen. Bitte kurz warten. / Слишком много запросов, подождите немного." }), {
    status: 429, headers: { ...headers, "Content-Type": "application/json", "Retry-After": "60" },
  });

// ---------- Teil 82: Sicherheitsprotokoll ----------
export type SecSeverity = "info" | "warn" | "high";
// Gleiche Meldung (Art + IP-Hash + Details) höchstens einmal je 60 s und Instanz – verhindert, dass ein Angriff
// (z. B. Rate-Limit-Flut) das Protokoll selbst überschwemmt.
const recentLogs = new Map<string, number>();
const DEDUPE_MS = 60_000;

/**
 * Schreibt einen Eintrag in security_audit_logs (RPC razom_security_log). Wirft nie (fail open).
 * details: nur technische Angaben (Funktion, Grund, Auftrags-ID, Beträge) – keine Namen, Telefonnummern,
 * E-Mails, Klartext-IPs, Tokens oder initData.
 */
export async function securityLog(admin: SupabaseClient, req: Request | null, kind: string, severity: SecSeverity,
  details: Record<string, unknown> = {}, actor?: string | null): Promise<void> {
  try {
    const ip = req ? clientIp(req) : "";
    const ipHash = ip ? await hashKey(ip) : "";
    let det = "{}";
    try { det = JSON.stringify(details ?? {}); } catch { det = "{}"; }
    const key = `${kind}|${ipHash}|${actor ?? ""}|${det}`.slice(0, 600);
    const now = Date.now(), last = recentLogs.get(key);
    if (last && now - last < DEDUPE_MS) return;
    if (recentLogs.size > 500) recentLogs.clear();
    recentLogs.set(key, now);
    const actorId = actor && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(actor) ? actor : null;
    const { error } = await admin.rpc("razom_security_log", {
      p_kind: String(kind).slice(0, 60), p_severity: severity, p_actor: actorId, p_details: JSON.parse(det), p_ip_hash: ipHash,
    });
    if (error) console.warn("[RAZOM] securityLog:", error.message);
  } catch (e) {
    console.warn("[RAZOM] securityLog fehlgeschlagen:", String((e as Error)?.message ?? e).slice(0, 120));
  }
}
