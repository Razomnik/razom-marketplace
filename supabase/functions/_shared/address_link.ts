// supabase/functions/_shared/address_link.ts
// RAZOM · Teil 119: persönlicher Link, über den ein Kunde ohne Anmeldung nur seine Rechnungsanschrift eintragen kann.
// Aufbau: <Kundenkarten-ID ohne Striche>.<Ablauf in Sekunden, Basis 36>.<HMAC-SHA-256, 32 Hex-Zeichen>. Kein Name, keine Nummer im Link.
// Der Link zeigt keine gespeicherten Daten und ist wertlos, sobald eine Anschrift vorliegt (razom_addr_from_link).
import { safeEqual } from "./validate.ts";
const enc = new TextEncoder();
const hex = (b: ArrayBuffer) => [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
async function sign(body: string, secret: string): Promise<string> {
  const k = await crypto.subtle.importKey("raw", enc.encode("razom-addr:" + secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return hex(await crypto.subtle.sign("HMAC", k, enc.encode(body))).slice(0, 32);
}
export const ADDR_LINK_DAYS = 14;
export async function addrToken(clientId: string, secret: string, now = Date.now()): Promise<string> {
  const body = `${clientId.replace(/-/g, "").toLowerCase()}.${(Math.floor(now / 1000) + ADDR_LINK_DAYS * 86400).toString(36)}`;
  return `${body}.${await sign(body, secret)}`;
}
/** Kundenkarten-ID oder "" (falsch, verändert, abgelaufen). */
export async function addrTokenClient(token: string, secret: string, now = Date.now()): Promise<string> {
  const m = /^([0-9a-f]{32})\.([0-9a-z]{6,8})\.([0-9a-f]{32})$/.exec(token);
  if (!secret || !m || !safeEqual(m[3], await sign(`${m[1]}.${m[2]}`, secret)) || parseInt(m[2], 36) * 1000 < now) return "";
  return m[1].replace(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/, "$1-$2-$3-$4-$5");
}
