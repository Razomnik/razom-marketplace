// supabase/functions/_shared/security.ts
// RAZOM · Teil 79: Sicherheits-Header und Begrenzung der Anfragehäufigkeit (Rate Limiting) für Edge Functions.
//
// Header (an jeder Antwort, über withCors in _shared/cors.ts):
//   Strict-Transport-Security, X-Frame-Options: DENY, X-Content-Type-Options: nosniff,
//   Content-Security-Policy: default-src 'none'; frame-ancestors 'none' (JSON-API, nichts darf geladen/eingebettet werden),
//   Referrer-Policy: no-referrer.
// Rate Limiting: Zähler in public.rate_limits (RPC razom_rate_hit, nur service_role). IP-Adressen werden nur als
//   gesalzener SHA-256-Hash gespeichert (kein Klartext, Löschung nach 1 Tag). Fällt die Datenbank aus, wird nicht blockiert.
// deno-lint-ignore no-explicit-any
type SupabaseClient = { rpc: (fn: string, args: Record<string, unknown>) => any };

export const SECURITY_HEADERS: Record<string, string> = {
  "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
  "X-Frame-Options": "DENY",
  "X-Content-Type-Options": "nosniff",
  "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'; base-uri 'none'",
  "Referrer-Policy": "no-referrer",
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
