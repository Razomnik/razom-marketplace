// supabase/functions/stripe-webhook/index.ts   (deploy mit --no-verify-jwt)
// Secrets: STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET
// Teil 49: speichert gross_amount, platform_fee, net_payout und die Stripe-Referenzen am Auftrag
//          und stellt danach die Provisionsrechnung von RAZOM an den Dolmetscher aus (RPC issue_platform_fee_invoice).
// Teil 51: payout_status = "held" – die Überweisung an den Dolmetscher folgt nach Bestätigung (release-payout).
import Stripe from "https://esm.sh/stripe@14.21.0?target=denonext";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, { apiVersion: "2024-06-20", httpClient: Stripe.createFetchHttpClient() });
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const PLANS: Record<string, { name: string; minutes: number; price: number; months: number; saving: number }> = {
  start: { name: "Start", minutes: 300, price: 285, months: 6, saving: 5 },
  standard: { name: "Standard / Familie", minutes: 600, price: 540, months: 12, saving: 10 },
  b2b: { name: "Corporate B2B", minutes: 1500, price: 1275, months: 12, saving: 15 },
};
const r2 = (n: number) => Math.round(n * 100) / 100;
const OPEN = "payment_status.is.null,payment_status.not.in.(escrow_held,paid_out,refunded)";

Deno.serve(async (req) => {
  const sig = req.headers.get("stripe-signature");
  const raw = await req.text();
  let event: Stripe.Event;
  try {
    event = await stripe.webhooks.constructEventAsync(raw, sig!, Deno.env.get("STRIPE_WEBHOOK_SECRET")!);
  } catch (e) {
    return new Response("Signatur ungültig: " + (e as Error).message, { status: 400 });
  }

  // async_payment_succeeded: verzögerte Zahlarten (z. B. SEPA-Lastschrift) melden den Zahlungseingang später
  if (event.type === "checkout.session.completed" || event.type === "checkout.session.async_payment_succeeded") {
    const s = event.data.object as Stripe.Checkout.Session;
    const m = s.metadata ?? {};
    if (m.kind === "order" && s.payment_status === "paid") {
      const grossCents = s.amount_total ?? Number(m.gross_cents ?? 0), feeCents = Number(m.fee_cents ?? 0);
      const gross = grossCents / 100, fee = feeCents / 100, pct = Number(m.fee_percent ?? 0);
      const code = String(Math.floor(1000 + Math.random() * 9000));          // 4-stelliger Abschlusscode
      const pi = typeof s.payment_intent === "string" ? s.payment_intent : s.payment_intent?.id ?? null;
      const base = { payment_status: "escrow_held", platform_fee_amount: fee, translator_payout_amount: r2(gross - fee), completion_code: code };
      const split = { gross_amount: r2(gross), platform_fee: r2(fee), net_payout: r2(gross - fee), fee_percent: Number.isFinite(pct) ? pct : null, fee_locked_at: new Date().toISOString(), stripe_session_id: s.id, stripe_payment_intent_id: pi };
      // idempotent bei Webhook-Wiederholung: nur einmal von "unbezahlt" auf "reserviert"
      let { error } = await admin.from("orders").update({ ...base, ...split }).eq("id", m.order_id).or(OPEN);
      if (error && /column|schema cache/i.test(error.message)) {   // Migration Teil 49 fehlt
        ({ error } = await admin.from("orders").update(base).eq("id", m.order_id).or(OPEN));
      }
      if (error) return new Response("DB-Fehler: " + error.message, { status: 500 });   // Stripe wiederholt den Webhook
      // Teil 51: Auszahlung erst nach Bestätigung der Leistung (release-payout); ohne Migration Teil 51 ohne Wirkung
      await admin.from("orders").update({ payout_status: "held" }).eq("id", m.order_id).is("payout_status", null);
      if (feeCents > 0) {
        const { data: inv, error: ie } = await admin.rpc("issue_platform_fee_invoice", { p_order_id: String(m.order_id) });
        if (ie) console.warn("[RAZOM] Provisionsrechnung:", ie.message);
        else if (inv?.skipped && inv.skipped !== "exists") console.info("[RAZOM] Provisionsrechnung übersprungen:", inv.skipped);
      }
    }
    if (m.kind === "package" && PLANS[m.plan]) {
      const p = PLANS[m.plan];
      const { data: dup } = await admin.from("hour_packages").select("id").eq("stripe_session_id", s.id).maybeSingle();
      if (!dup) {
        const exp = new Date(); exp.setMonth(exp.getMonth() + p.months);
        await admin.from("hour_packages").insert({
          id: crypto.randomUUID(), owner_id: m.owner_id, org_key: m.org_key ?? "", plan: m.plan, name: `Paket ${p.name}`,
          minutes_total: p.minutes, minutes_left: p.minutes, price_paid: p.price, list_value: p.minutes, saving_pct: p.saving,
          purchased_at: new Date().toISOString(), expires_at: exp.toISOString().slice(0, 10), status: "active", source: "purchase", pay_method: "card",
          invoice_number: `RZ-PKG-${new Date().getFullYear()}-${s.id.slice(-4).toUpperCase()}`, bill_to: "", stripe_session_id: s.id,
        });
      }
    }
  }
  return new Response(JSON.stringify({ received: true }), { headers: { "Content-Type": "application/json" } });
});
