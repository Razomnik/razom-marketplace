// supabase/functions/_shared/cors.ts
// RAZOM · Teil 75: CORS nur für eigene Herkünfte. Teil 79: zusätzlich Sicherheits-Header an jeder Antwort (_shared/security.ts).
//
// Browser-Aufrufe (mit Header „Origin“) werden nur von diesen Adressen angenommen:
//   https://razomhilfe.de, https://www.razomhilfe.de      – eigene Domain
//   https://app.razomhilfe.de                               – App unter eigener Domain (Teil 158: GitHub Pages leitet dorthin um)
//   https://web.telegram.org                                – Telegram Web
//   https://razomnik.github.io                              – bisherige Adresse der Mini App (GitHub Pages);
//                                                             Telegram Desktop/Mobile senden die Herkunft der Seite selbst
//   + Herkunft aus SITE_URL und optional CORS_ORIGINS (Komma-Liste) aus den Edge-Function-Secrets.
// Server-zu-Server-Aufrufe ohne „Origin“ (Stripe-Webhook, Telegram-Webhook, pg_cron/pg_net, GitHub Action ?setup=1)
// sind davon nicht betroffen – sie werden weiterhin über Signatur bzw. Geheimnis geprüft.
// Hinweis: CORS schützt nur vor fremden Webseiten im Browser; die eigentliche Prüfung (JWT, initData-HMAC,
// Stripe-Signatur, RLS) bleibt in den Funktionen und in der Datenbank.

import { SECURITY_HEADERS } from "./security.ts";

const BASE = ["https://razomhilfe.de", "https://www.razomhilfe.de", "https://app.razomhilfe.de", "https://web.telegram.org", "https://razomnik.github.io"];

function originOf(u: string | undefined | null): string {
  try { return u ? new URL(u.trim()).origin : ""; } catch { return ""; }
}

let allowed: Set<string> | null = null;
export function allowedOrigins(): Set<string> {
  if (allowed) return allowed;
  const extra = (Deno.env.get("CORS_ORIGINS") ?? "").split(",").map(originOf);
  allowed = new Set([...BASE, originOf(Deno.env.get("SITE_URL")), ...extra].filter((o) => o.startsWith("https://")));
  return allowed;
}

/** Umhüllt einen Handler: OPTIONS-Vorabanfrage, Ablehnung fremder Herkünfte, CORS-Header an jeder Antwort. */
export function withCors(handler: (req: Request) => Response | Promise<Response>, methods: string, headers: string) {
  return async (req: Request): Promise<Response> => {
    const origin = req.headers.get("Origin");
    const ok = !!origin && allowedOrigins().has(origin);
    const cors: Record<string, string> = {
      "Access-Control-Allow-Origin": ok ? origin! : BASE[0],
      "Access-Control-Allow-Headers": headers,
      "Access-Control-Allow-Methods": methods,
      "Vary": "Origin",
    };
    if (origin !== null && !ok) {
      return new Response(JSON.stringify({ error: "Herkunft nicht erlaubt" }), { status: 403, headers: { ...cors, ...SECURITY_HEADERS, "Content-Type": "application/json" } });
    }
    if (req.method === "OPTIONS") return new Response("ok", { headers: { ...cors, ...SECURITY_HEADERS } });
    const res = await handler(req);
    const h = new Headers(res.headers);
    for (const [k, v] of Object.entries(cors)) h.set(k, v);
    for (const [k, v] of Object.entries(SECURITY_HEADERS)) h.set(k, v);   // Teil 79
    return new Response(res.body, { status: res.status, statusText: res.statusText, headers: h });
  };
}
