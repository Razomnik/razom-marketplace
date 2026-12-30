// supabase/functions/stripe-webhook/index.ts   (deploy mit --no-verify-jwt)
// Secrets: STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET
// Teil 49: speichert gross_amount, platform_fee, net_payout und die Stripe-Referenzen am Auftrag
//          und stellt danach die Provisionsrechnung von RAZOM an den Dolmetscher aus (RPC issue_platform_fee_invoice).
// Teil 71: Kunden-Abo – checkout.session.completed (mode subscription), invoice.paid (Minuten auffüllen),
//          customer.subscription.updated / .deleted (Status). Diese Ereignisse im Stripe-Dashboard für den Webhook aktivieren.
// Teil 51: payout_status = "held" – die Überweisung an den Dolmetscher folgt nach Bestätigung (release-payout).
// Teil 82: ohne Header stripe-signature sofort 400; falsche Signatur → Sicherheitsprotokoll (high). constructEventAsync
//          prüft zusätzlich den Zeitstempel (Standard-Toleranz 300 s = Schutz vor Wiederholung alter Ereignisse).
//          kind "order": Währung EUR und amount_total = metadata.gross_cents = Betrag des Auftrags in der Datenbank
//          (gross_amount bzw. agreed_price, falls gross_amount NULL). Abweichung → NICHT als bezahlt markieren,
//          'payment_amount_mismatch' protokollieren, 200 an Stripe (keine Endlos-Wiederholung) – Admin prüft manuell.
// Teil 149: kind "prepay" – Anzahlung verbuchen (RPC razom_prepay_paid). Ist der Auftrag inzwischen abgelaufen, vergeben oder storniert,
//          wird das Geld sofort erstattet. Bei kind "order" zählt der Rest nach Abzug der Anzahlung.
// Teil 190: kind "debt" – offene Rechnungen über /pay/<token> (RPC razom_debt_paid). Nur echte Zahlungen (livemode); eine zweite Zahlung geht zurück.
import Stripe from "https://esm.sh/stripe@14.21.0?target=denonext";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";
import { withCors } from "../_shared/cors.ts";
import { securityLog } from "../_shared/security.ts";
import { prepaidCents, refundIntent, refundSweep, restAmountCents } from "../_shared/prepay.ts";
import { isOrderId, isUuid } from "../_shared/validate.ts";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, { apiVersion: "2024-06-20", httpClient: Stripe.createFetchHttpClient() });
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
// Teil 105: Sitzungen aus der Zeit vor der Umstellung (ohne Minuten in den Metadaten), 1 alte Paketminute = 1 € = 2 Minuten bei 30 €/Std.
const OLD_PLANS: Record<string, { name: string; minutes: number; months: number }> = {
  start: { name: "Start", minutes: 600, months: 6 }, standard: { name: "Standard / Familie", minutes: 1200, months: 12 }, b2b: { name: "Corporate B2B", minutes: 3000, months: 12 },
};
const r2 = (n: number) => Math.round(n * 100) / 100;
const OPEN = "payment_status.is.null,payment_status.not.in.(escrow_held,paid_out,refunded)";

// Teil 75: CORS nur für eigene Herkünfte (_shared/cors.ts), fremde Browser-Herkunft → 403
Deno.serve(withCors(async (req) => {
  if (req.method !== "POST") return new Response("Nur POST", { status: 405 });
  const sig = req.headers.get("stripe-signature");
  if (!sig || sig.length > 2048) return new Response("Signatur fehlt", { status: 400 });   // Teil 82
  const whSecret = Deno.env.get("STRIPE_WEBHOOK_SECRET") ?? "";
  if (!whSecret) { console.error("[RAZOM] STRIPE_WEBHOOK_SECRET fehlt"); return new Response("Nicht konfiguriert", { status: 500 }); }
  const raw = await req.text();
  if (raw.length > 1024 * 1024) return new Response("Zu groß", { status: 413 });
  let event: Stripe.Event;
  try {
    event = await stripe.webhooks.constructEventAsync(raw, sig, whSecret);   // Standard-Toleranz 300 s (Replay-Schutz)
  } catch (e) {
    console.warn("[RAZOM] Webhook-Signatur ungültig:", String((e as Error)?.message ?? e).slice(0, 160));
    await securityLog(admin, req, "webhook_bad_signature", "high", { fn: "stripe-webhook" });
    return new Response("Signatur ungültig", { status: 400 });
  }

  // async_payment_succeeded: verzögerte Zahlarten (z. B. SEPA-Lastschrift) melden den Zahlungseingang später
  if (event.type === "checkout.session.completed" || event.type === "checkout.session.async_payment_succeeded") {
    const s = event.data.object as Stripe.Checkout.Session;
    const m = s.metadata ?? {};
    if (m.kind === "order" && s.payment_status === "paid") {
      // Teil 82: Betrag gegen Metadaten UND Datenbank prüfen, bevor der Auftrag als bezahlt gilt
      const oid = isOrderId(m.order_id) ? m.order_id : "";
      const { data: ord, error: oe } = oid ? await admin.from("orders").select("*").eq("id", oid).maybeSingle() : { data: null, error: null };
      if (oe) return new Response("DB-Fehler", { status: 500 });   // Stripe wiederholt den Webhook
      const dbCents = restAmountCents(ord);
      const total = Number(s.amount_total), metaCents = Number(m.gross_cents);
      const problem = !ord ? "order_missing" : String(s.currency ?? "").toLowerCase() !== "eur" ? "currency"
        : !Number.isSafeInteger(total) || total <= 0 ? "amount_total" : total !== metaCents ? "metadata" : dbCents === null || total !== dbCents ? "database" : "";
      if (problem) {
        console.error("[RAZOM] Zahlung weicht ab – nicht als bezahlt markiert:", oid, problem);
        await securityLog(admin, req, "payment_amount_mismatch", "high", {
          fn: "stripe-webhook", order_id: oid, session: s.id, problem, currency: String(s.currency ?? ""),
          amount_total: Number.isFinite(total) ? total : null, meta_cents: Number.isFinite(metaCents) ? metaCents : null, db_cents: dbCents,
        });
        return new Response(JSON.stringify({ received: true, held: problem }), { headers: { "Content-Type": "application/json" } });
      }
      const grossCents = total + prepaidCents(ord), feeCents = Number(m.fee_cents ?? 0);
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
    if (m.kind === "prepay" && s.payment_status === "paid") {
      const pi = typeof s.payment_intent === "string" ? s.payment_intent : s.payment_intent?.id ?? "", total = Number(s.amount_total);
      if (!isUuid(m.prepay_id) || !pi || String(s.currency ?? "").toLowerCase() !== "eur" || !Number.isSafeInteger(total) || total !== Number(m.cents)) {
        await securityLog(admin, req, "payment_amount_mismatch", "high", { fn: "stripe-webhook", kind: "prepay", session: s.id, order_id: String(m.order_id ?? ""), amount_total: Number.isFinite(total) ? total : null });
        return new Response(JSON.stringify({ received: true, held: "prepay" }), { headers: { "Content-Type": "application/json" } });
      }
      const { data: r, error } = await admin.rpc("razom_prepay_paid", { p_id: m.prepay_id, p_session: s.id, p_intent: pi, p_cents: total });
      if (error) return new Response("DB-Fehler (Anzahlung): " + error.message, { status: 500 });   // Stripe wiederholt den Webhook
      const key = Deno.env.get("STRIPE_SECRET_KEY") ?? "";
      if (r?.state === "refund") await refundSweep(admin, key);   // schlägt das fehl, wiederholt der Bot-Cron
      // zweite Zahlung oder kein Eintrag mehr (Konto gelöscht): direkt zurück
      if (r?.state === "double" || r?.reason === "missing") {
        const back = await refundIntent(key, pi, `razom_prepay_double_${pi}_${Math.floor(Date.now() / 600000)}`);
        if (back.error) return new Response("Erstattung fehlgeschlagen", { status: 500 });
      }
      if (r?.reason === "amount") await securityLog(admin, req, "payment_amount_mismatch", "high", { fn: "stripe-webhook", kind: "prepay", session: s.id, order_id: String(m.order_id ?? ""), amount_total: total });
    }
    if (m.kind === "debt" && s.payment_status === "paid") {
      const pi = typeof s.payment_intent === "string" ? s.payment_intent : s.payment_intent?.id ?? "", total = Number(s.amount_total), key = Deno.env.get("STRIPE_SECRET_KEY") ?? "";
      const bad = !event.livemode ? "test" : !isUuid(m.debt_id) || !pi ? "metadata" : String(s.currency ?? "").toLowerCase() !== "eur" ? "currency" : !Number.isSafeInteger(total) || total !== Number(m.cents) ? "amount" : "";
      const { data: r, error } = bad ? { data: { ok: false, reason: bad }, error: null } : await admin.rpc("razom_debt_paid", { p_id: m.debt_id, p_session: s.id, p_intent: pi, p_cents: total });
      if (error) return new Response("DB-Fehler (offene Rechnungen): " + error.message, { status: 500 });   // Stripe wiederholt den Webhook
      if (r?.reason === "double" && !r.ok || r?.reason === "missing") {
        const back = await refundIntent(key, pi, `razom_debt_double_${pi}_${Math.floor(Date.now() / 600000)}`);
        if (back.error) return new Response("Erstattung fehlgeschlagen", { status: 500 });
      } else if (!r?.ok) await securityLog(admin, req, "payment_amount_mismatch", "high", { fn: "stripe-webhook", kind: "debt", session: s.id, problem: String(r?.reason ?? "") });
    }
    // Teil 105: Stundenpaket gutschreiben – erst nach Zahlungseingang, einmal je Sitzung (RPC razom_hour_package_paid)
    if (m.kind === "package" && s.payment_status === "paid") {
      const old = m.minutes ? undefined : OLD_PLANS[m.plan], minutes = old?.minutes ?? Number(m.minutes), months = old?.months ?? Number(m.months), total = Number(s.amount_total);
      if (String(s.currency ?? "").toLowerCase() !== "eur" || !(minutes > 0) || !(months > 0) || !(total > 0) || (!old && total !== Number(m.cents))) {
        await securityLog(admin, req, "payment_amount_mismatch", "high", { fn: "stripe-webhook", kind: "package", session: s.id, plan: String(m.plan ?? ""), amount_total: Number.isFinite(total) ? total : null });
        return new Response(JSON.stringify({ received: true, held: "package" }), { headers: { "Content-Type": "application/json" } });
      }
      const { error } = await admin.rpc("razom_hour_package_paid", { p_session: s.id, p_profile: m.owner_id, p_plan: m.plan, p_name: old?.name ?? m.name ?? "", p_minutes: minutes, p_months: months, p_price: total / 100 });
      if (error) return new Response("DB-Fehler (Paket): " + error.message, { status: 500 });   // Stripe wiederholt den Webhook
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
