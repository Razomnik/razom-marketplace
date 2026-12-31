// RAZOM · Teil 202: tatsächliche Stripe-Gebühr je Zahlung (balance_transaction.fee) für die Übersicht „Einnahmen und Ausgaben“.
// Liest nur bei Stripe, ohne SDK (wie prepay.ts). Was noch fehlt, sagt razom_stripe_fee_todo; der Bot-Cron ruft feeSweep alle 10 Minuten auf.
// deno-lint-ignore no-explicit-any
type Json = any;

const PATHS: Record<string, [string, string]> = {
  pi: ["payment_intents", "latest_charge.balance_transaction"],
  cs: ["checkout/sessions", "payment_intent.latest_charge.balance_transaction"],
  in: ["invoices", "charge.balance_transaction"],
};
export function feeUrl(ref: string): string | null {
  const m = /^(pi|cs|in)_[A-Za-z0-9_]{4,250}$/.exec(ref);
  return m ? `https://api.stripe.com/v1/${PATHS[m[1]][0]}/${ref}?expand[]=${PATHS[m[1]][1]}` : null;
}
/** Gebühr in Cent und Zeitpunkt; null = noch keine Buchung oder nicht in Euro */
export function feeOf(d: Json): { cents: number; at: string } | null {
  const charge = d?.latest_charge ?? d?.payment_intent?.latest_charge ?? d?.charge, b = charge?.balance_transaction;
  if (!b || typeof b !== "object" || String(b.currency ?? "").toLowerCase() !== "eur" || !Number.isSafeInteger(b.fee) || b.fee < 0 || !(Number(b.created) > 0)) return null;
  return { cents: b.fee, at: new Date(Number(b.created) * 1000).toISOString() };
}

export async function feeSweep(admin: Json, key: string, limit = 10): Promise<number> {
  if (!key) return 0;
  const { data, error } = await admin.rpc("razom_stripe_fee_todo", { p_limit: limit });
  if (error) return 0;   // Migration Teil 202 fehlt
  let n = 0;
  for (const q of (data ?? []) as { ref: string; order_id: string | null }[]) {
    const url = feeUrl(q.ref); let fee: { cents: number; at: string } | null = null;
    if (url) {
      try { const r = await fetch(url, { headers: { Authorization: `Bearer ${key}`, "Stripe-Version": "2024-06-20" } }); if (r.ok) fee = feeOf(await r.json()); else console.warn("[RAZOM] Stripe-Gebühr:", r.status); }
      catch (e) { console.warn("[RAZOM] Stripe-Gebühr:", String((e as Error)?.message ?? e).slice(0, 160)); }
    }
    await admin.rpc("razom_stripe_fee_save", { p_ref: q.ref, p_order: q.order_id, p_fee_cents: fee?.cents ?? null, p_paid_at: fee?.at ?? null });
    if (fee) n++;
  }
  return n;
}
