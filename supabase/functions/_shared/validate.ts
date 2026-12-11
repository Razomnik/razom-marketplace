// supabase/functions/_shared/validate.ts
// RAZOM · Teil 82: strenge, reine Prüf-Helfer für Edge Functions (Eingaben aus dem Browser sind nie vertrauenswürdig).
// Bewusst ohne esm.sh-Importe und ohne Deno.* auf oberster Ebene: die Datei wird auch von Node (tests/unit/) geladen.
// Kryptografie nur über WebCrypto (crypto.subtle) – vorhanden in Deno 2 und Node 22.

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
const EMAIL_RE = /^[^\s@<>()[\]\\,;:"]{1,64}@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$/;
// Steuerzeichen (C0, DEL, C1) sowie unsichtbare Richtungs-/Nullbreite-Zeichen
const CTRL_RE = /[\u0000-\u001f\u007f-\u009f​-‏‪-‮⁦-⁩﻿]/g;

/** UUID (beliebige Version, Groß-/Kleinschreibung egal). */
export function isUuid(v: unknown): v is string {
  return typeof v === "string" && UUID_RE.test(v);
}

/** Auftrags-ID: UUID oder kurze Text-ID aus Buchstaben/Ziffern/-/_ (max. 64 Zeichen). */
export function isOrderId(v: unknown): v is string {
  return typeof v === "string" && (UUID_RE.test(v) || ID_RE.test(v));
}

/** Text: nur string/number zulässig, Steuerzeichen entfernt, getrimmt, auf max Zeichen gekürzt. Sonst "". */
export function str(v: unknown, max: number): string {
  if (typeof v !== "string" && !(typeof v === "number" && Number.isFinite(v))) return "";
  return String(v).replace(CTRL_RE, "").trim().slice(0, Math.max(0, max));
}

/** Ganze Zahl im Bereich [min, max], sonst null. Akzeptiert Zahlen und Ziffern-Strings. */
export function intIn(v: unknown, min: number, max: number): number | null {
  const n = typeof v === "number" ? v : typeof v === "string" && /^-?\d{1,15}$/.test(v.trim()) ? Number(v.trim()) : NaN;
  return Number.isSafeInteger(n) && n >= min && n <= max ? n : null;
}

/** Wert aus fester Liste, sonst null. */
export function oneOf<T extends string>(v: unknown, list: readonly T[]): T | null {
  return typeof v === "string" && (list as readonly string[]).includes(v) ? (v as T) : null;
}

/** Einfache, strenge E-Mail-Prüfung (max. 254 Zeichen). */
export function isEmail(v: unknown): v is string {
  return typeof v === "string" && v.length <= 254 && EMAIL_RE.test(v);
}

/** Konstantzeit-Vergleich zweier Strings (Geheimnisse, Hashes). */
export function safeEqual(a: string, b: string): boolean {
  const x = String(a ?? ""), y = String(b ?? "");
  let r = x.length ^ y.length;
  const n = Math.max(x.length, y.length);
  for (let i = 0; i < n; i++) r |= (x.charCodeAt(i) | 0) ^ (y.charCodeAt(i) | 0);   // außerhalb der Länge: NaN | 0 = 0
  return r === 0;
}

// Beide Varianten deklarieren alle Felder, damit die Typprüfung auch ohne strictNullChecks (scripts/types) eindeutig ist
export type JsonBody =
  | { ok: true; body: Record<string, unknown>; status?: undefined; error?: undefined }
  | { ok: false; body?: undefined; status: number; error: string };

/**
 * Liest den Body als JSON-Objekt. Lehnt ab: > maxBytes (413), kein JSON / kein Objekt (400).
 * Leerer Body ergibt {} (z. B. Cron-Aufrufe ohne Inhalt), sofern allowEmpty.
 */
export async function cleanJsonBody(req: Request, maxBytes = 64 * 1024, allowEmpty = true): Promise<JsonBody> {
  const cl = Number(req.headers.get("content-length") ?? "");
  if (Number.isFinite(cl) && cl > maxBytes) return { ok: false, status: 413, error: "Anfrage zu groß" };
  let raw = "";
  try {
    const buf = new Uint8Array(await req.arrayBuffer());
    if (buf.byteLength > maxBytes) return { ok: false, status: 413, error: "Anfrage zu groß" };
    raw = new TextDecoder("utf-8", { fatal: true }).decode(buf);
  } catch { return { ok: false, status: 400, error: "Ungültige Anfrage" }; }
  if (!raw.trim()) return allowEmpty ? { ok: true, body: {} } : { ok: false, status: 400, error: "Ungültige Anfrage" };
  let v: unknown;
  try { v = JSON.parse(raw); } catch { return { ok: false, status: 400, error: "Ungültige Anfrage" }; }
  if (!v || typeof v !== "object" || Array.isArray(v)) return { ok: false, status: 400, error: "Ungültige Anfrage" };
  return { ok: true, body: v as Record<string, unknown> };
}

/**
 * Zahlbetrag eines Auftrags in Cent – ausschließlich aus der Datenbank.
 * gross_amount (vom Provisions-Trigger berechnet) hat Vorrang; agreed_price nur, wenn gross_amount NULL ist.
 * Ist gross_amount gesetzt, aber ungültig, wird NICHT auf agreed_price ausgewichen (null = nicht zahlbar).
 */
export function orderAmountCents(o: { gross_amount?: unknown; agreed_price?: unknown } | null | undefined): number | null {
  if (!o) return null;
  const src = o.gross_amount !== null && o.gross_amount !== undefined ? o.gross_amount : o.agreed_price;
  if (src === null || src === undefined || src === "") return null;
  const n = Number(src);
  if (!Number.isFinite(n) || n <= 0) return null;
  return Math.round(n * 100);
}

// ---------- Telegram initData (https://core.telegram.org/bots/webapps#validating-data-received-via-the-mini-app) ----------
export const INIT_DATA_MAX_LEN = 8192;
export const INIT_DATA_FUTURE_SKEW_S = 60;
export type InitDataResult =
  | { ok: true; params: URLSearchParams; authDate: number; reason?: undefined }
  | { ok: false; params?: undefined; authDate?: undefined; reason: "empty" | "too_long" | "no_hash" | "bad_signature" | "no_auth_date" | "expired" | "future" | "no_token" };

const te = new TextEncoder();
async function hmacSha256(key: Uint8Array, data: string): Promise<Uint8Array> {
  const k = await crypto.subtle.importKey("raw", key, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", k, te.encode(data)));
}
export const toHex = (b: Uint8Array) => Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");

/**
 * Prüft signierte Telegram-Daten (initData bzw. requestContact-Antwort) rein funktional:
 * secret = HMAC_SHA256(key "WebAppData", botToken); hash = hex(HMAC_SHA256(secret, data_check_string)),
 * data_check_string = alle Felder außer hash, nach Schlüssel sortiert, "k=v" mit "\n" verbunden.
 * Zusätzlich: auth_date nicht älter als maxAgeS und nicht mehr als 60 s in der Zukunft.
 */
export async function verifyTelegramInitData(raw: string, botToken: string, maxAgeS: number, nowS: number): Promise<InitDataResult> {
  if (!botToken) return { ok: false, reason: "no_token" };
  if (typeof raw !== "string" || !raw) return { ok: false, reason: "empty" };
  if (raw.length > INIT_DATA_MAX_LEN) return { ok: false, reason: "too_long" };
  const p = new URLSearchParams(raw);
  const hash = p.get("hash") ?? "";
  if (!/^[0-9a-f]{64}$/.test(hash)) return { ok: false, reason: "no_hash" };
  p.delete("hash");
  const dcs = [...p.entries()].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)).map(([k, v]) => `${k}=${v}`).join("\n");
  const secret = await hmacSha256(te.encode("WebAppData"), botToken);
  if (!safeEqual(toHex(await hmacSha256(secret, dcs)), hash)) return { ok: false, reason: "bad_signature" };
  const authDate = Number(p.get("auth_date") ?? 0);
  if (!Number.isSafeInteger(authDate) || authDate <= 0) return { ok: false, reason: "no_auth_date" };
  if (authDate - nowS > INIT_DATA_FUTURE_SKEW_S) return { ok: false, reason: "future" };
  if (nowS - authDate > maxAgeS) return { ok: false, reason: "expired" };
  return { ok: true, params: p, authDate };
}
