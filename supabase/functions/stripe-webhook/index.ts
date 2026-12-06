// supabase/functions/stripe-webhook/index.ts   (deploy mit --no-verify-jwt)
// Secrets: STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET
// Teil 49: speichert gross_amount, platform_fee, net_payout und die Stripe-Referenzen am Auftrag
//          und stellt danach die Provisionsrechnung von RAZOM an den Dolmetscher aus (RPC issue_platform_fee_invoice).
// Teil 71: Kunden-Abo – checkout.session.completed (mode subscription), invoice.paid (Minuten auffüllen),
//          customer.subscription.updated / .deleted (Status). Diese Ereignisse im Stripe-Dashboard für den Webhook aktivieren.
// Teil 51: payout_status = "held" – die Überweisung an den Dolmetscher folgt nach Bestätigung (release-payout).
import Stripe from "https://esm.sh/stripe@14.21.0?target=denonext";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";
import { withCors } from "../_shared/cors.ts";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, { apiVersion: "2024-06-20", httpClient: Stripe.createFetchHttpClient() });
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const PLANS: Record<string, { name: string; minutes: number; price: number; months: number; saving: number }> = {
  start: { name: "Start", minutes: 300, price: 285, months: 6, saving: 5 },
  standard: { name: "Standard / Familie", minutes: 600, price: 540, months: 12, saving: 10 },
  b2b: { name: "Corporate B2B", minutes: 1500, price: 1275, months: 12, saving: 15 },
};
const r2 = (n: number) => Math.round(n * 100) / 100;
const OPEN = "payment_status.is.null,payment_status.not.in.(escrow_held,paid_out,refunded)";

// Teil 75: CORS nur für eigene Herkünfte (_shared/cors.ts), fremde Browser-Herkunft → 403
Deno.serve(withCors(async (req) => {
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
  // Teil 71: Kunden-Abo. Minuten werden NUR bei invoice.paid aufgefüllt (Erstzahlung und jede Verlängerung, idempotent je Rechnung).
  const dayOf = (sec?: number | null) => sec ? new Date(sec * 1000).toISOString().slice(0, 10) : null;
  const subRpc = async (ev: string, a: { client?: string | null; plan?: string; customer?: string; sub?: string; status?: string; until?: string | null; invoice?: string; amount?: number | null }) => {
    const { data, error } = await admin.rpc("razom_sub_stripe", { p_event: ev, p_client: a.client || null, p_plan: a.plan ?? "", p_customer: a.customer ?? "", p_subscription: a.sub ?? "",
      p_status: a.status ?? "", p_until: a.until ?? null, p_invoice: a.invoice ?? "", p_amount: a.amount ?? null });
    if (error) throw new Error(error.message);
    return data;
  };
  try {
    if (event.type === "checkout.session.completed") {
      const s = event.data.object as Stripe.Checkout.Session, m = s.metadata ?? {};
      if (m.kind === "client_sub" && s.mode === "subscription") {
        const subId = typeof s.subscription === "string" ? s.subscription : s.subscription?.id ?? "";
        let until: string | null = null;
        if (subId) { try { until = dayOf((await stripe.subscriptions.retrieve(subId)).current_period_end); } catch (_e) { /* optional */ } }
        await subRpc("checkout", { client: m.client_id, plan: m.plan, customer: typeof s.customer === "string" ? s.customer : s.customer?.id ?? "", sub: subId, until });
      }
    }
    if (event.type === "invoice.paid") {
      const inv = event.data.object as Stripe.Invoice;
      const subId = typeof inv.subscription === "string" ? inv.subscription : inv.subscription?.id ?? "";
      if (subId) {
        let meta: Record<string, string> = (inv as any).subscription_details?.metadata ?? {};
        let until: string | null = dayOf(inv.lines?.data?.[0]?.period?.end ?? null);
        if (meta.kind !== "client_sub") { try { const sub = await stripe.subscriptions.retrieve(subId); meta = sub.metadata ?? {}; until = dayOf(sub.current_period_end); } catch (_e) { /* optional */ } }
        if (meta.kind === "client_sub") {
          await subRpc("invoice_paid", { client: meta.client_id, plan: meta.plan, customer: typeof inv.customer === "string" ? inv.customer : inv.customer?.id ?? "", sub: subId, until, invoice: inv.id, amount: (inv.amount_paid ?? 0) / 100 });
        }
      }
    }
    if (event.type === "customer.subscription.updated" || event.type === "customer.subscription.deleted") {
      const sub = event.data.object as Stripe.Subscription, m = sub.metadata ?? {};
      if (m.kind === "client_sub") {
        const st = event.type === "customer.subscription.deleted" ? "canceled" : sub.status;
        await subRpc("status", { client: m.client_id, plan: m.plan, sub: sub.id, status: st, until: dayOf(event.type === "customer.subscription.deleted" ? (sub.ended_at ?? sub.current_period_end) : sub.current_period_end) });
      }
    }
  } catch (e) {
    return new Response("DB-Fehler (Abo): " + (e as Error).message, { status: 500 });   // Stripe wiederholt den Webhook
  }
  return new Response(JSON.stringify({ received: true }), { headers: { "Content-Type": "application/json" } });
}, "POST, OPTIONS", "content-type, stripe-signature"));
