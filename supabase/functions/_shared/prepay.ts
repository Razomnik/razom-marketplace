// RAZOM · Teil 149: Anzahlung zu einem Auftrag (order_prepayments) – gemeinsam für create-checkout-session, stripe-webhook,
// release-payout und telegram-bot. Erstattet wird immer in voller Höhe auf demselben Zahlungsweg (POST /v1/refunds).
// Ohne Stripe-SDK, damit der Bot kein weiteres Paket lädt. Fehlgeschlagene Erstattungen wiederholt der Bot-Cron alle 10 Minuten.
// deno-lint-ignore no-explicit-any
type SupabaseClient = any;
import { orderAmountCents } from "./validate.ts";

type OrderMoney = { gross_amount?: unknown; agreed_price?: unknown; prepaid_eur?: unknown };
export const prepaidCents = (o: OrderMoney | null | undefined): number => {
  const n = Number(o?.prepaid_eur ?? 0);
  return Number.isFinite(n) && n > 0 ? Math.round(n * 100) : 0;
};
/** Offener Restbetrag des Auftrags nach Abzug der eingegangenen Anzahlung */
export function restAmountCents(o: OrderMoney | null | undefined): number | null {
  const all = orderAmountCents(o);
  return all === null ? null : Math.max(0, all - prepaidCents(o));
}

/** Auszahlung an den Dolmetscher auf Anzahlung und Restzahlung verteilen (eine Überweisung darf ihre Zahlung nicht übersteigen) */
export function splitPayout(net: number, prepaid: number, rest: number): { prepay: number; main: number } | null {
  const prepay = Math.min(net, prepaid), main = net - prepay;
  return net > 0 && main <= rest ? { prepay, main } : null;
}

export async function refundIntent(key: string, intent: string, idem: string): Promise<{ id?: string; error?: string }> {
  if (!key) return { error: "STRIPE_SECRET_KEY fehlt" };
  try {
    const r = await fetch("https://api.stripe.com/v1/refunds", {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/x-www-form-urlencoded", "Idempotency-Key": idem, "Stripe-Version": "2024-06-20" },
      body: new URLSearchParams({ payment_intent: intent, "metadata[kind]": "prepay_refund" }).toString(),
    });
    const d = await r.json().catch(() => ({}));
    if (r.ok && d?.id) return { id: String(d.id) };
    if (d?.error?.code === "charge_already_refunded") return { id: "already" };
    return { error: String(d?.error?.message ?? `HTTP ${r.status}`).slice(0, 300) };
  } catch (e) {
    return { error: String((e as Error)?.message ?? e).slice(0, 300) };
  }
}

type Prepay = { id: string; stripe_payment_intent_id: string | null; refund_tries?: number | null };
export async function refundPrepay(admin: SupabaseClient, key: string, q: Prepay): Promise<boolean> {
  if (!q.stripe_payment_intent_id) return false;
  // Stripe merkt sich auch Fehlerantworten: nach einem Fehlversuch neuer Schlüssel (doppelt erstatten kann Stripe eine Zahlung nicht)
  const r = await refundIntent(key, q.stripe_payment_intent_id, `razom_prepay_refund_${q.id}_${Number(q.refund_tries) || 0}`);
  await admin.rpc("razom_prepay_refunded", { p_id: q.id, p_refund: r.id ?? null, p_error: r.id ? null : r.error ?? "unbekannt" });
  if (!r.id) console.error("[RAZOM] Erstattung der Anzahlung fehlgeschlagen:", q.id, r.error);
  return !!r.id;
}

/** Offene Erstattungen ausführen; nach 30 Fehlversuchen (rund 5 Stunden) entscheidet RAZOM im Stripe-Dashboard */
export async function refundSweep(admin: SupabaseClient, key: string, limit = 20): Promise<number> {
  const { data } = await admin.from("order_prepayments").select("id, stripe_payment_intent_id, refund_tries").eq("status", "refund_due").lt("refund_tries", 30).order("closed_at").limit(limit);
  let n = 0;
  for (const q of (data ?? []) as Prepay[]) if (await refundPrepay(admin, key, q)) n++;
  return n;
}
