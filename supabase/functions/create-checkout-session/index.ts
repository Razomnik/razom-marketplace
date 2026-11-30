// supabase/functions/create-checkout-session/index.ts
// Secrets: STRIPE_SECRET_KEY, SITE_URL (SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY setzt Supabase automatisch)
// Optional: STRIPE_ON_BEHALF_OF=true – der Dolmetscher erscheint als Händler (Abrechnungsbeleg, Kontoauszug);
//           setzt die Fähigkeit card_payments am verbundenen Konto voraus.
// Teil 49/51: Split Payment über Stripe Connect. Der Auftraggeber zahlt den Bruttobetrag; seit Teil 51 als
//          „Separate Charges and Transfers“: Das Geld bleibt bis zur Bestätigung der Leistung im Stripe-Guthaben der
//          Plattform, danach überweist release-payout den Nettobetrag (net_payout) an den Dolmetscher, die Provision
//          bleibt bei RAZOM. Betrag und Provision kommen ausschließlich aus der Datenbank (orders, Trigger Teil 49/50).
import Stripe from "https://esm.sh/stripe@14.21.0?target=denonext";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const KEY = Deno.env.get("STRIPE_SECRET_KEY")!;
const stripe = new Stripe(KEY, { apiVersion: "2024-06-20", httpClient: Stripe.createFetchHttpClient() });
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = { "Access-Control-Allow-Origin": Deno.env.get("SITE_URL") ?? "*", "Access-Control-Allow-Headers": "authorization, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const num = (v: unknown) => { const n = Number(v); return Number.isFinite(n) ? n : NaN; };
// Pakete serverseitig definieren: Preise aus dem Client werden NIE übernommen
const PLANS: Record<string, { name: string; minutes: number; price: number; months: number; saving: number }> = {
  start: { name: "Start", minutes: 300, price: 285, months: 6, saving: 5 },
  standard: { name: "Standard / Familie", minutes: 600, price: 540, months: 12, saving: 10 },
  b2b: { name: "Corporate B2B", minutes: 1500, price: 1275, months: 12, saving: 15 },
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
    const { data: { user } } = await admin.auth.getUser(jwt);
    if (!user) return json({ error: "Nicht angemeldet" }, 401);
    const b = await req.json();
    if (b.ping) return json({ ok: true });
    const { data: ps } = await admin.from("platform_settings").select("*").limit(1).maybeSingle();
    // Teil 48: geschlossener Pilot – keine Online-Zahlung
    if (ps?.pilot_mode) return json({ error: "Geschlossener Pilot: keine Online-Zahlung" }, 403);
    // Live-Schlüssel nur im Produktionsmodus (Schutz vor echten Abbuchungen im Testbetrieb)
    if (KEY.startsWith("sk_live_") && ps && ps.production_mode !== true) return json({ error: "Live-Zahlungen sind erst im Produktionsmodus freigeschaltet" }, 403);
    const site = Deno.env.get("SITE_URL")!;
    const success = String(b.success_url ?? site).startsWith(site) ? b.success_url : site;
    const cancel = String(b.cancel_url ?? site).startsWith(site) ? b.cancel_url : site;

    if (b.kind === "order") {
      const { data: o } = await admin.from("orders").select("*").eq("id", b.order_id).single();
      if (!o || o.client_id !== user.id || o.status !== "angenommen" || ["escrow_held", "paid_out", "refunded"].includes(o.payment_status)) return json({ error: "Auftrag nicht zahlbar" }, 400);
      if (o.is_pilot) return json({ error: "Geschlossener Pilot: keine Online-Zahlung" }, 403);
      const { data: tr } = await admin.from("profiles").select("*").eq("id", o.translator_id).single();
      if (!tr?.stripe_account_id) return json({ error: "Der Dolmetscher hat noch kein Auszahlungskonto" }, 400);
      if (tr.tax_verified === false) return json({ error: "Der Dolmetscher hat noch keine bestätigte Steuernummer" }, 400);
      // Verbundenes Konto muss Zahlungen empfangen dürfen (KYC bei Stripe abgeschlossen)
      try {
        const acct = await stripe.accounts.retrieve(tr.stripe_account_id);
        if (!acct.charges_enabled && acct.capabilities?.transfers !== "active") return json({ error: "Das Stripe-Konto des Dolmetschers ist noch nicht freigeschaltet" }, 400);
      } catch (_e) {
        return json({ error: "Das Stripe-Konto des Dolmetschers wurde nicht gefunden" }, 400);
      }
      const gross = num(o.gross_amount ?? o.agreed_price);
      const amount = Math.round(gross * 100);                                   // Betrag aus der Datenbank
      if (!(amount >= 50)) return json({ error: "Betrag ungültig" }, 400);
      // Provision: vom Server berechnet (orders.platform_fee, Teil 49/50). Teil 50: Satz vor der Zahlung neu berechnen,
      // weil sich das Freikontingent im Tarif Start (erste Aufträge im Monat 0 %) seit der Annahme geändert haben kann.
      try { const { data: fr } = await admin.rpc("order_fee_refresh", { p_order_id: String(o.id) }); if (fr && fr.pct !== null && fr.pct !== undefined) { o.fee_percent = fr.pct; o.platform_fee = fr.fee; } } catch (_e) { /* ältere Datenbank */ }
      let pct = num(o.fee_percent), fee = Math.round(num(o.platform_fee) * 100);
      if (!Number.isFinite(fee) || !Number.isFinite(pct)) {
        const plan = tr.subscription_plan === "business" ? "business" : tr.subscription_plan === "pro" ? "pro" : "start";
        pct = ps?.launch_promo_zero_fee ? 0 : plan === "business" ? num(ps?.commission_business_pct ?? 5) : plan === "pro" ? num(ps?.commission_pro_pct ?? 10) : num(ps?.commission_basis_pct ?? 15);
        if (!Number.isFinite(pct)) pct = plan === "business" ? 5 : plan === "pro" ? 10 : 15;
        fee = Math.round(amount * pct / 100);
      }
      if (fee < 0 || fee > amount) return json({ error: "Provision ungültig" }, 400);
      const net = amount - fee;
      const meta = { kind: "order", order_id: String(o.id), client_id: user.id, translator_id: String(o.translator_id), destination: String(tr.stripe_account_id), gross_cents: String(amount), fee_cents: String(fee), net_cents: String(net), fee_percent: String(pct) };
      const s = await stripe.checkout.sessions.create({
        mode: "payment", customer_email: user.email ?? undefined, locale: "de",
        line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: amount, product_data: { name: `Dolmetschen ${o.language ?? ""}`.trim(), description: `Auftrag ${String(o.id).slice(0, 8)} · Leistung von ${tr.full_name ?? "Dolmetscher"} (Vermittlung: RAZOM)` } } }],
        // Teil 51: Separate Charges and Transfers – kein transfer_data/application_fee_amount mehr. Der Nettobetrag
        // wird erst nach Bestätigung der Leistung von release-payout überwiesen (Auszahlung innerhalb von 24 Std.).
        payment_intent_data: {
          ...(Deno.env.get("STRIPE_ON_BEHALF_OF") === "true" ? { on_behalf_of: tr.stripe_account_id } : {}),
          transfer_group: `order_${o.id}`,
          metadata: meta,
        },
        metadata: meta,
        success_url: success, cancel_url: cancel,
      });
      await admin.from("orders").update({ stripe_session_id: s.id }).eq("id", o.id);   // ohne Migration Teil 49: wird ignoriert
      return json({ url: s.url, id: s.id, gross_cents: amount, fee_cents: fee, net_cents: net, fee_percent: pct });
    }

    if (b.kind === "package") {
      const p = PLANS[String(b.plan)];
      if (!p) return json({ error: "Unbekanntes Paket" }, 400);
      const s = await stripe.checkout.sessions.create({
        mode: "payment", customer_email: user.email ?? undefined,
        line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: p.price * 100, product_data: { name: `RAZOM Stundenpaket ${p.name} (${p.minutes} Min.)` } } }],
        metadata: { kind: "package", plan: String(b.plan), owner_id: user.id, org_key: String(b.org_key ?? "") },
        success_url: success, cancel_url: cancel,
      });
      return json({ url: s.url, id: s.id });
    }
    return json({ error: "Unbekannte Art" }, 400);
  } catch (e) {
    return json({ error: String((e as Error).message ?? e) }, 500);
  }
});
