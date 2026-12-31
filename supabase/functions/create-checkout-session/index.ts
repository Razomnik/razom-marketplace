// supabase/functions/create-checkout-session/index.ts
// Secrets: STRIPE_SECRET_KEY, SITE_URL (SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY setzt Supabase automatisch)
// Optional: STRIPE_ON_BEHALF_OF=true – der Dolmetscher erscheint als Händler (Abrechnungsbeleg, Kontoauszug);
//           setzt die Fähigkeit card_payments am verbundenen Konto voraus.
// Teil 55: Zahlungslink ohne Konto des Zahlers (?pay=<token>): kind "paylink_create" (angemeldet: Auftraggeber, Dolmetscher, Admin),
//          "paylink_info" und "paylink" (ohne Anmeldung, nur mit dem geheimen Token). Deshalb verify_jwt = false (config.toml);
//          alle übrigen Arten prüfen die Anmeldung weiterhin hier im Code. Zahlarten (Karte, Apple Pay, Google Pay, PayPal,
//          SEPA-Lastschrift …) kommen aus den im Stripe-Dashboard aktivierten Methoden (keine payment_method_types).
// Teil 71: kind "client_sub" (monatliches Kunden-Abo, Stripe Billing) und "client_portal" (Stripe-Kundenportal).
// Teil 105: kind "package" – Stundenpaket; Preis, Minuten und Gültigkeit ausschließlich aus public.hour_plans (aktiv).
// Teil 149: kind "prepay" – Anzahlung zu einem wartenden Auftrag (order_prepayments). Spätere Zahlungen zum selben Auftrag
//          (order, paylink) verlangen nur noch den Rest.
// Teil 190: kind "debt_info", "debt_plan", "debt_pay" – offene Rechnungen eines Kunden über /pay/<token>, ohne Anmeldung (RPC razom_pay_*).
//          Das Geld gehört RAZOM selbst (kein Connect); gebucht wird erst im Webhook (razom_debt_paid).
// Teil 49/51: Split Payment über Stripe Connect. Der Auftraggeber zahlt den Bruttobetrag; seit Teil 51 als
//          „Separate Charges and Transfers“: Das Geld bleibt bis zur Bestätigung der Leistung im Stripe-Guthaben der
//          Plattform, danach überweist release-payout den Nettobetrag (net_payout) an den Dolmetscher, die Provision
//          bleibt bei RAZOM. Betrag und Provision kommen ausschließlich aus der Datenbank (orders, Trigger Teil 49/50).
// Teil 82: alle Eingaben streng geprüft (_shared/validate.ts, Body max. 64 KB), Betrag = gross_amount (Trigger) bzw.
//          agreed_price NUR wenn gross_amount NULL ist (orderAmountCents). Interne Fehlermeldungen gehen nicht an den
//          Browser (nur console.error). Sicherheitsprotokoll: Rate Limit, Zugriff auf fremde Aufträge.
import Stripe from "https://esm.sh/stripe@14.21.0?target=denonext";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";
import { withCors } from "../_shared/cors.ts";
import { ipRateOk, rateOk, securityLog, tooMany } from "../_shared/security.ts";
import { prepaidCents, restAmountCents } from "../_shared/prepay.ts";
import { cleanJsonBody, isOrderId, oneOf, orderAmountCents, str } from "../_shared/validate.ts";
import { DEBT_TOKEN_RE, debtOnline } from "../_shared/debt.ts";
import { siteUrl } from "../_shared/app_url.ts";   // Teil 174, 193

const KEY = Deno.env.get("STRIPE_SECRET_KEY")!;
const stripe = new Stripe(KEY, { apiVersion: "2024-06-20", httpClient: Stripe.createFetchHttpClient() });
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = { "Access-Control-Allow-Headers": "authorization, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const num = (v: unknown) => { const n = Number(v); return Number.isFinite(n) ? n : NaN; };

const WD_DAYS = 14;
const b64url = (u: Uint8Array) => btoa(String.fromCharCode(...u)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const TOKEN_RE = /^[A-Za-z0-9_-]{20,64}$/;
const isoDay = (d: Date) => d.toISOString().slice(0, 10);
const linkMode = (o: any) => (o?.b2b_payment_method === "invoice" ? "invoice" : "prepay");
const PAID_STATES = ["escrow_held", "paid_out", "refunded", "invoice_paid"];
const KINDS = ["debt_info", "debt_plan", "debt_pay", "paylink_info", "paylink", "stripe_status", "paylink_create", "client_portal", "order", "prepay", "package", "client_sub"] as const;
const PLAN_RE = /^[A-Za-z0-9_-]{1,40}$/;
const GENERIC_500 = "Interner Fehler. Bitte später erneut versuchen. / Внутренняя ошибка, попробуйте позже.";

// Ort ohne Straße: nur PLZ/Stadt (Datensparsamkeit auf der öffentlichen Zahlseite)
function cityOnly(addr: unknown) {
  const s = String(addr ?? "").trim(); if (!s) return "";
  const parts = s.split(",").map((x) => x.trim()).filter(Boolean);
  return (parts[parts.length - 1] ?? "").slice(0, 80);
}

// Checkout-Sitzung für einen Auftrag (gemeinsam für eingeloggte Zahlung und Zahlungslink)
async function orderSession(o: any, ps: any, payer: { email?: string; clientId: string }, urls: { success: string; cancel: string }, extraMeta: Record<string, string> = {}) {
  if (o.is_pilot) return { error: "Geschlossener Pilot: keine Online-Zahlung", status: 403 };
  // Teil 136: Online-Zahlung im Admin-Bereich abgeschaltet
  if (Array.isArray(ps?.payment_methods) && !ps.payment_methods.includes("stripe")) return { error: "Online-Zahlung ist derzeit nicht aktiv", status: 403 };
  const { data: tr } = await admin.from("profiles").select("*").eq("id", o.translator_id).single();
  if (!tr?.stripe_account_id) return { error: "Der Dolmetscher hat noch kein Auszahlungskonto", status: 400 };
  if (tr.tax_verified === false) return { error: "Der Dolmetscher hat noch keine bestätigte Steuernummer", status: 400 };
  // Verbundenes Konto muss Zahlungen empfangen dürfen (KYC bei Stripe abgeschlossen)
  try {
    const acct = await stripe.accounts.retrieve(tr.stripe_account_id);
    if (!acct.charges_enabled && acct.capabilities?.transfers !== "active") return { error: "Das Stripe-Konto des Dolmetschers ist noch nicht freigeschaltet", status: 400 };
  } catch (_e) {
    return { error: "Das Stripe-Konto des Dolmetschers wurde nicht gefunden", status: 400 };
  }
  // Teil 82: Betrag nur aus der Datenbank – gross_amount (Provisions-Trigger), agreed_price nur falls gross_amount NULL
  const amount = orderAmountCents(o) ?? 0;
  const pre = prepaidCents(o), charge = restAmountCents(o) ?? 0;   // Teil 149: Anzahlung ist schon da
  if (pre > 0 && charge < 50) return { error: "Der Auftrag ist bereits bezahlt", status: 400 };
  if (!(charge >= 50)) return { error: "Betrag ungültig", status: 400 };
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
  if (fee < 0 || fee > amount) return { error: "Provision ungültig", status: 400 };
  const net = amount - fee;
  const meta = { kind: "order", order_id: String(o.id), client_id: payer.clientId, translator_id: String(o.translator_id), destination: String(tr.stripe_account_id), gross_cents: String(charge), prepaid_cents: String(pre), fee_cents: String(fee), net_cents: String(net), fee_percent: String(pct), ...extraMeta };
  const s = await stripe.checkout.sessions.create({
    mode: "payment", customer_email: payer.email || undefined, locale: extraMeta.via === "paylink" ? "auto" : "de",
    line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: charge, product_data: { name: `Dolmetschen ${o.language ?? ""}${pre ? " – Restbetrag" : ""}`.trim(), description: `Auftrag ${String(o.id).slice(0, 8)} · Leistung von ${tr.full_name ?? "Dolmetscher"} (Vermittlung: RAZOM)` } } }],
    // Teil 51: Separate Charges and Transfers – kein transfer_data/application_fee_amount mehr. Der Nettobetrag
    // wird erst nach Bestätigung der Leistung von release-payout überwiesen (Auszahlung innerhalb von 24 Std.).
    payment_intent_data: {
      ...(Deno.env.get("STRIPE_ON_BEHALF_OF") === "true" ? { on_behalf_of: tr.stripe_account_id } : {}),
      transfer_group: `order_${o.id}`,
      metadata: meta,
    },
    metadata: meta,
    success_url: urls.success, cancel_url: urls.cancel,
  });
  await admin.from("orders").update({ stripe_session_id: s.id }).eq("id", o.id);   // ohne Migration Teil 49: wird ignoriert
  return { url: s.url, id: s.id, gross_cents: charge, fee_cents: fee, net_cents: net, fee_percent: pct };
}

// Teil 75: Rücksprung nur auf die eigene Seite (gleiche Herkunft und Pfad unterhalb von SITE_URL) – kein offener Redirect
function sameSite(url: unknown, site: string): boolean {
  if (typeof url !== "string" || !url || url.length > 2048 || !site) return false;   // Teil 82: nur Text, max. 2048 Zeichen
  try {
    const u = new URL(String(url)), s = new URL(site);
    return u.origin === s.origin && u.pathname.startsWith(s.pathname.replace(/[^/]*$/, ""));
  } catch { return false; }
}

async function tokenOrder(token: unknown) {
  const tk = typeof token === "string" ? token : "";
  if (!TOKEN_RE.test(tk)) return null;
  const { data } = await admin.from("orders").select("*").eq("pay_token", tk).maybeSingle();
  return data ?? null;
}

// Teil 75: CORS nur für eigene Herkünfte (_shared/cors.ts), fremde Browser-Herkunft → 403
Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    // Teil 79: Rate Limiting – je IP 30 Aufrufe/Minute (Zahlungslink-Tokens nicht durchprobierbar)
    if (!(await ipRateOk(admin, req, "pay", 30, 60))) {
      await securityLog(admin, req, "rate_limited", "warn", { fn: "create-checkout-session", scope: "ip" });
      return tooMany(cors);
    }
    // Teil 82: Body max. 64 KB, nur JSON-Objekt; Felder streng geprüft
    const parsed = await cleanJsonBody(req, 64 * 1024);
    if (!parsed.ok) return json({ error: parsed.error }, parsed.status);
    const b = parsed.body as Record<string, any>;
    const kind = oneOf(b.kind, KINDS);
    const orderId = isOrderId(b.order_id) ? b.order_id : "";
    const planKey = typeof b.plan === "string" && PLAN_RE.test(b.plan) ? b.plan : "";
    const { data: ps } = await admin.from("platform_settings").select("*").limit(1).maybeSingle();
    const site = siteUrl(Deno.env.get("SITE_URL")).replace(/[?#].*$/, "");

    // ---------- Teil 55: Zahlungslink (ohne Anmeldung, nur mit Token) ----------
    if (kind === "paylink_info") {
      const o = await tokenOrder(b.token);
      if (!o) return json({ error: "Zahlungslink ungültig oder abgelaufen" }, 404);
      const { data: tr } = await admin.from("profiles").select("full_name, city, is_sworn, is_kleinunternehmer, company_name").eq("id", o.translator_id).maybeSingle();
      const { data: cl } = await admin.from("profiles").select("is_b2b_client, client_type").eq("id", o.client_id).maybeSingle();
      const mode = linkMode(o), ps0 = String(o.payment_status ?? "");
      const state = ["escrow_held", "paid_out", "invoice_paid"].includes(ps0) ? "paid" : ps0 === "refunded" ? "refunded"
        : o.status === "storniert" ? "cancelled" : mode === "invoice" ? "invoice" : (o.status !== "angenommen" ? "not_payable" : o.is_pilot || ps?.pilot_mode ? "pilot" : "open");
      const base = o.completed_at || o.paid_at || o.order_date;
      const due = base ? isoDay(new Date(new Date(base).getTime() + 14 * 864e5)) : "";
      return json({
        ok: true, mode, state, amount: (restAmountCents(o) ?? 0) / 100, prepaid: prepaidCents(o) / 100, currency: "EUR",
        order_ref: String(o.id).slice(0, 8).toUpperCase(), language: o.language ?? "", service_type: o.service_type ?? "", date: o.order_date ?? "", time: o.event_time ?? "",
        place: /remote|telefon|video/i.test(String(o.event_address ?? "")) ? String(o.event_address) : cityOnly(o.event_address),
        translator: { name: tr?.company_name || tr?.full_name || "", city: tr?.city ?? "", sworn: !!tr?.is_sworn, kleinunternehmer: !!tr?.is_kleinunternehmer },
        consumer_default: !(cl?.is_b2b_client || cl?.client_type === "b2b"),
        consent_given: !!o.pay_consent, invoice_number: o.invoice_number ?? "", due,
        bank: mode === "invoice" && o.pay_link_bank ? o.pay_link_bank : null,
        test: !String(KEY).startsWith("sk_live_"),
      });
    }
    if (kind === "paylink") {
      const o = await tokenOrder(b.token);
      if (!o) return json({ error: "Zahlungslink ungültig oder abgelaufen" }, 404);
      if (ps?.pilot_mode) return json({ error: "Geschlossener Pilot: keine Online-Zahlung" }, 403);
      if (KEY.startsWith("sk_live_") && ps && ps.production_mode !== true) return json({ error: "Live-Zahlungen sind erst im Produktionsmodus freigeschaltet" }, 403);
      if (o.status !== "angenommen" || PAID_STATES.includes(String(o.payment_status ?? ""))) return json({ error: "Auftrag nicht zahlbar" }, 400);
      if (!site) return json({ error: "SITE_URL ist nicht gesetzt" }, 500);
      const c = b.consent && typeof b.consent === "object" ? b.consent : {};
      if (c.accepted !== true) return json({ error: "Bitte bestätigen Sie die Bestellung." }, 400);
      const consumer = c.consumer !== false;
      const soon = !/^\d{4}-\d{2}-\d{2}$/.test(String(o.order_date ?? "")) || String(o.order_date) <= isoDay(new Date(Date.now() + WD_DAYS * 864e5));
      if (consumer && soon && c.early !== true) return json({ error: "Bitte bestätigen Sie den Beginn vor Ablauf der Widerrufsfrist." }, 400);
      const consent = { at: new Date().toISOString(), via: "paylink", button: "Zahlungspflichtig bestellen", consumer, earlyStart: consumer && soon ? true : null, terms: str(c.terms, 40) };
      await admin.from("orders").update({ pay_consent: consent }).eq("id", o.id);
      const back = (r: string) => `${site}?pay=${encodeURIComponent(String(b.token))}&razom_pay=${r}`;
      const r = await orderSession(o, ps, { clientId: String(o.client_id ?? "") }, { success: back("success"), cancel: back("cancel") }, { via: "paylink" });
      if ("error" in r) return json({ error: r.error }, r.status);
      return json(r);
    }

    // ---------- Teil 190: offene Rechnungen (ohne Anmeldung, nur mit Token) ----------
    if (kind === "debt_info" || kind === "debt_plan" || kind === "debt_pay") {
      const token = typeof b.token === "string" && DEBT_TOKEN_RE.test(b.token) ? b.token : "";
      if (!token) return json({ error: "Link ungültig", reason: "link" }, 404);
      const online = debtOnline(KEY, ps);
      if (kind === "debt_info") {
        const { data: d, error } = await admin.rpc("razom_pay_info", { p_token: token });
        if (error) throw new Error(error.message);
        return d?.ok ? json({ ...d, online }) : json({ error: "Link ungültig", reason: "link" }, 404);
      }
      if (kind === "debt_plan") {
        const { data: d, error } = await admin.rpc("razom_pay_plan", { p_token: token, p_kind: str(b.how, 10), p_date: str(b.date, 10), p_time: str(b.time, 5), p_place: str(b.place, 120), p_note: str(b.note, 300) });
        if (error) throw new Error(error.message);
        return d?.ok ? json(d) : json({ error: "Angaben prüfen", reason: d?.reason ?? "invalid" }, 400);
      }
      if (!online) return json({ error: "Online-Zahlung ist derzeit nicht aktiv", reason: "offline" }, 403);
      if (!site) return json({ error: "SITE_URL ist nicht gesetzt" }, 500);
      const { data: q, error } = await admin.rpc("razom_debt_checkout", { p_token: token });
      if (error) throw new Error(error.message);
      if (!q?.ok) return json({ error: "Nichts zu zahlen", reason: q?.reason ?? "invalid" }, 409);
      // frühere Zahlungsseiten mit anderem Betrag schließen, damit niemand zweimal zahlt
      for (const o of (q.old ?? []) as { id: string; session: string }[]) {
        try {
          const old = await stripe.checkout.sessions.retrieve(o.session);
          if (old.payment_status === "paid") return json({ error: "Die Zahlung wird gerade verbucht", reason: "booking" }, 409);
          if (old.status === "open") await stripe.checkout.sessions.expire(o.session);
        } catch (e) { console.warn("[RAZOM] debt_pay old:", String((e as Error)?.message ?? e).slice(0, 160)); return json({ error: GENERIC_500 }, 503); }
        await admin.from("debt_payments").update({ status: "closed" }).eq("id", o.id).eq("status", "open");
      }
      if (q.session) {
        const cur = await stripe.checkout.sessions.retrieve(q.session);
        if (cur.payment_status === "paid") return json({ error: "Die Zahlung wird gerade verbucht", reason: "booking" }, 409);
        if (cur.status === "open" && cur.url) return json({ url: cur.url, id: cur.id });
      }
      if (!(q.cents >= 50)) return json({ error: "Betrag ungültig" }, 400);
      const meta = { kind: "debt", debt_id: String(q.id), cents: String(q.cents) }, base = `${site.replace(/\/$/, "")}/pay/${token}`;
      const make = (methods: string[]) => stripe.checkout.sessions.create({
        mode: "payment", locale: "auto", payment_method_types: methods as any,   // nur Zahlarten mit sofortiger Bestätigung
        line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: q.cents, product_data: { name: "RAZOM – offene Rechnungen", ...(q.numbers ? { description: String(q.numbers).slice(0, 300) } : {}) } } }],
        payment_intent_data: { metadata: meta }, metadata: meta, expires_at: Math.floor(Date.now() / 1000) + 60 * 60,
        success_url: `${base}?paid=1`, cancel_url: base,
      });
      let s: Stripe.Checkout.Session;
      try { s = await make(["card", "paypal"]); } catch (_e) { s = await make(["card"]); }   // PayPal im Stripe-Konto nicht aktiv
      // zwei Geräte gleichzeitig: nur eine Sitzung gewinnt
      const { data: mine } = await (q.session ? admin.from("debt_payments").update({ stripe_session_id: s.id }).eq("id", q.id).eq("status", "open").eq("stripe_session_id", q.session)
        : admin.from("debt_payments").update({ stripe_session_id: s.id }).eq("id", q.id).eq("status", "open").is("stripe_session_id", null)).select("id");
      if (!mine?.length) { try { await stripe.checkout.sessions.expire(s.id); } catch (_e) { /* läuft von selbst ab */ } return json({ error: "Bitte noch einmal versuchen", reason: "again" }, 409); }
      return json({ url: s.url, id: s.id });
    }

    const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
    const { data: { user } } = jwt && !jwt.startsWith("sb_") ? await admin.auth.getUser(jwt) : { data: { user: null } };
    if (!user) return json({ error: "Nicht angemeldet" }, 401);
    if (b.ping) return json({ ok: true });
    if (!(await rateOk(admin, `pay:user:${user.id}`, 10, 600))) {   // Teil 79: max. 10 Checkout-Aufrufe je Nutzer in 10 Min.
      await securityLog(admin, req, "rate_limited", "warn", { fn: "create-checkout-session", scope: "user" }, user.id);
      return tooMany(cors);
    }
    if (kind === "stripe_status") {   // Teil 73: Status für die Admin-Einstellungen (keine Schlüssel, nur ja/nein)
      const { data: me } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
      if (me?.role !== "admin") return json({ error: "Nur für Administratoren" }, 403);
      let account = false, err = "";
      if (KEY) { try { await stripe.balance.retrieve(); account = true; } catch (e) { err = String((e as Error)?.message ?? e).slice(0, 160); } }
      return json({ ok: true, configured: !!KEY, live: String(KEY ?? "").startsWith("sk_live_"), account, error: err,
        webhook: !!Deno.env.get("STRIPE_WEBHOOK_SECRET"), pilot: ps?.pilot_mode === true, production: ps?.production_mode === true });
    }

    // Zahlungslink erzeugen (Auftraggeber, Dolmetscher oder Admin des Auftrags)
    if (kind === "paylink_create") {
      if (!orderId) return json({ error: "Auftrag nicht gefunden" }, 404);
      const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
      if (!o) return json({ error: "Auftrag nicht gefunden" }, 404);
      const { data: me } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
      const isTr = o.translator_id === user.id, isAdmin = me?.role === "admin";
      if (!isAdmin && !isTr && o.client_id !== user.id) {
        await securityLog(admin, req, "forbidden", "warn", { fn: "create-checkout-session", kind, order_id: String(o.id) }, user.id);
        return json({ error: "Keine Berechtigung" }, 403);
      }
      if (!((orderAmountCents(o) ?? 0) > 0) || !["angenommen", "abgeschlossen", "bezahlt"].includes(o.status)) return json({ error: "Für diesen Auftrag ist noch kein Preis vereinbart." }, 400);
      const mode = linkMode(o);
      const patch: Record<string, unknown> = {};
      let token = String(o.pay_token ?? "");
      if (!TOKEN_RE.test(token)) {
        token = b64url(crypto.getRandomValues(new Uint8Array(18)));
        Object.assign(patch, { pay_token: token, pay_link_created_at: new Date().toISOString(), pay_link_by: user.id });
      }
      // Bankverbindung für die Rechnung (nur vom Dolmetscher, nur bei Kauf auf Rechnung)
      const bk = b.bank && typeof b.bank === "object" ? b.bank : null, iban = String(bk?.iban ?? "").replace(/\s+/g, "").toUpperCase();
      if (mode === "invoice" && isTr && /^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$/.test(iban)) {
        const bic = str(bk.bic, 20).replace(/\s+/g, "").toUpperCase().slice(0, 11);
        patch.pay_link_bank = { holder: str(bk.holder, 70), iban, bic: /^[A-Z0-9]{8,11}$/.test(bic) ? bic : "" };
      }
      if (Object.keys(patch).length) {
        const { error } = await admin.from("orders").update(patch).eq("id", o.id);
        if (error) { console.error("[RAZOM] paylink_create:", error.message); return json({ error: GENERIC_500 }, 500); }
      }
      return json({ ok: true, token, mode });
    }

    // Teil 71: Kunden-Abo verwalten (Stripe-Kundenportal: Zahlungsmittel, Kündigung, Rechnungen)
    if (kind === "client_portal") {
      const { data: c } = await admin.from("clients").select("stripe_customer_id").eq("profile_id", user.id).maybeSingle();
      if (!c?.stripe_customer_id) return json({ error: "Kein Stripe-Abo vorhanden" }, 400);
      const site1 = siteUrl(Deno.env.get("SITE_URL"));
      const ret = sameSite(b.return_url, site1) ? String(b.return_url) : site1;
      const s = await stripe.billingPortal.sessions.create({ customer: c.stripe_customer_id, return_url: ret });
      return json({ url: s.url });
    }

    // Teil 48: geschlossener Pilot – keine Online-Zahlung
    if (ps?.pilot_mode) return json({ error: "Geschlossener Pilot: keine Online-Zahlung" }, 403);
    // Live-Schlüssel nur im Produktionsmodus (Schutz vor echten Abbuchungen im Testbetrieb)
    if (KEY.startsWith("sk_live_") && ps && ps.production_mode !== true) return json({ error: "Live-Zahlungen sind erst im Produktionsmodus freigeschaltet" }, 403);
    const site0 = siteUrl(Deno.env.get("SITE_URL"));
    const success = sameSite(b.success_url, site0) ? String(b.success_url) : site0;
    const cancel = sameSite(b.cancel_url, site0) ? String(b.cancel_url) : site0;

    if (kind === "order") {
      if (!orderId) return json({ error: "Auftrag nicht zahlbar" }, 400);
      const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
      if (o && o.client_id !== user.id) {   // Teil 82: fremder Auftrag
        await securityLog(admin, req, "forbidden", "warn", { fn: "create-checkout-session", kind, order_id: String(o.id) }, user.id);
        return json({ error: "Auftrag nicht zahlbar" }, 400);
      }
      if (!o || o.status !== "angenommen" || PAID_STATES.includes(String(o.payment_status ?? ""))) return json({ error: "Auftrag nicht zahlbar" }, 400);
      const r = await orderSession(o, ps, { email: user.email ?? undefined, clientId: user.id }, { success, cancel });
      if ("error" in r) return json({ error: r.error }, r.status);
      return json(r);
    }

    // Teil 149: Anzahlung. Betrag, Frist und Dolmetscher stehen in order_prepayments; gebucht wird erst im Webhook (razom_prepay_paid).
    if (kind === "prepay") {
      if (!orderId) return json({ error: "Auftrag nicht zahlbar" }, 400);
      const { data: q } = await admin.from("order_prepayments").select("*").eq("order_id", orderId).eq("status", "requested").maybeSingle();
      const { data: o } = await admin.from("orders").select("*").eq("id", orderId).maybeSingle();
      if (o && o.client_id !== user.id) {
        await securityLog(admin, req, "forbidden", "warn", { fn: "create-checkout-session", kind, order_id: String(o.id) }, user.id);
        return json({ error: "Auftrag nicht zahlbar" }, 400);
      }
      if (!q || !o || q.client_id !== user.id || o.status !== "awaiting_prepayment" || Date.parse(q.expires_at) <= Date.now()) return json({ error: "Die Anzahlung ist nicht mehr offen", reason: "state" }, 409);
      if (Array.isArray(ps?.payment_methods) && !ps.payment_methods.includes("stripe")) return json({ error: "Online-Zahlung ist derzeit nicht aktiv" }, 403);
      const c = b.consent && typeof b.consent === "object" ? b.consent : {};
      if (c.accepted !== true) return json({ error: "Bitte bestätigen Sie die Bestellung." }, 400);
      const consumer = c.consumer !== false;
      const soon = !/^\d{4}-\d{2}-\d{2}$/.test(String(o.order_date ?? "")) || String(o.order_date) <= isoDay(new Date(Date.now() + WD_DAYS * 864e5));
      if (consumer && soon && c.early !== true) return json({ error: "Bitte bestätigen Sie den Beginn vor Ablauf der Widerrufsfrist." }, 400);
      const consent = { at: new Date().toISOString(), via: "prepay", button: str(c.button, 80), consumer, earlyStart: consumer && soon ? true : null, terms: str(c.terms, 40) };
      const cents = Math.round(Number(q.amount) * 100);
      if (!(cents >= 100)) return json({ error: "Betrag ungültig" }, 400);
      // schon geöffnete Zahlungsseite weiterverwenden, damit niemand zweimal zahlt
      if (q.stripe_session_id) {
        try {
          const old = await stripe.checkout.sessions.retrieve(q.stripe_session_id);
          if (old.status === "open" && old.url) {
            if (!(await admin.rpc("razom_prepay_checkout", { p_id: q.id, p_session: old.id, p_consent: consent })).data) return json({ error: "Die Anzahlung ist nicht mehr offen", reason: "state" }, 409);
            return json({ url: old.url, id: old.id });
          }
          if (old.payment_status === "paid") return json({ error: "Die Zahlung wird gerade verbucht", reason: "paid" }, 409);
        } catch (_e) { /* neue Sitzung */ }
      }
      const meta = { kind: "prepay", prepay_id: String(q.id), order_id: String(o.id), cents: String(cents) };
      const make = (methods: string[]) => stripe.checkout.sessions.create({
        mode: "payment", customer_email: user.email && !/\.invalid$/i.test(user.email) ? user.email : undefined, locale: "auto",
        payment_method_types: methods as any,   // nur Zahlarten mit sofortiger Bestätigung: die Frist des Auftrags läuft
        line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: cents, product_data: { name: `Anzahlung – Dolmetschen ${o.language ?? ""}`.trim(), description: `Auftrag ${String(o.id).slice(0, 8)} · Gesamtpreis ${Number(q.total).toFixed(2).replace(".", ",")} €` } } }],
        payment_intent_data: { transfer_group: `order_${o.id}`, metadata: meta },
        metadata: meta, expires_at: Math.floor(Date.now() / 1000) + 31 * 60,
        success_url: success, cancel_url: cancel,
      });
      let s: Stripe.Checkout.Session;
      try { s = await make(["card", "paypal"]); } catch (_e) { s = await make(["card"]); }   // PayPal im Stripe-Konto nicht aktiv
      const { data: until } = await admin.rpc("razom_prepay_checkout", { p_id: q.id, p_session: s.id, p_consent: consent });
      if (!until) { try { await stripe.checkout.sessions.expire(s.id); } catch (_e) { /* läuft von selbst ab */ } return json({ error: "Die Anzahlung ist nicht mehr offen", reason: "state" }, 409); }
      return json({ url: s.url, id: s.id });
    }

    // Teil 105: Stundenpaket. Alle Angaben stehen in den Metadaten der Sitzung – eine spätere Preisänderung ändert den Kauf nicht.
    if (kind === "package") {
      if (!planKey) return json({ error: "Unbekanntes Paket" }, 400);
      const { data: p } = await admin.from("hour_plans").select("*").eq("key", planKey).eq("active", true).maybeSingle();
      if (!p) return json({ error: "Unbekanntes Paket" }, 400);
      const { data: c } = await admin.from("clients").select("id,email,is_blocked").eq("profile_id", user.id).maybeSingle();
      if (!c || c.is_blocked) return json({ error: "Kundenkarte nicht gefunden" }, 400);
      const cents = Math.round(Number(p.price_eur) * 100);
      if (!(cents >= 100)) return json({ error: "Preis ungültig" }, 400);
      const s = await stripe.checkout.sessions.create({
        mode: "payment", customer_email: (c.email || user.email) || undefined,
        line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: cents, product_data: { name: `RAZOM Stundenpaket ${p.name_de} – ${String(Number(p.minutes) / 60).replace(".", ",")} Std., gültig ${p.months} Monate` } } }],
        metadata: { kind: "package", plan: String(p.key), name: String(p.name_de), minutes: String(p.minutes), months: String(p.months), cents: String(cents), owner_id: user.id },
        locale: "auto", success_url: success, cancel_url: cancel,
      });
      return json({ url: s.url, id: s.id });
    }
    // Teil 71: Kunden-Abo (monatlich). Preis und Minuten ausschließlich aus public.client_sub_plans (aktiv).
    if (kind === "client_sub") {
      if (!planKey) return json({ error: "Unbekanntes Abo" }, 400);
      const { data: pl } = await admin.from("client_sub_plans").select("*").eq("key", planKey).eq("active", true).maybeSingle();
      if (!pl) return json({ error: "Unbekanntes Abo" }, 400);
      const { data: c } = await admin.from("clients").select("id,full_name,email,stripe_customer_id,sub_status,sub_source,is_blocked").eq("profile_id", user.id).maybeSingle();
      if (!c || c.is_blocked) return json({ error: "Kundenkarte nicht gefunden" }, 400);
      if (c.sub_status === "active" && c.sub_source === "stripe") return json({ error: "Abo ist bereits aktiv" }, 400);
      const cents = Math.round(Number(pl.price_eur) * 100);
      if (!(cents >= 100)) return json({ error: "Preis ungültig" }, 400);
      const meta = { kind: "client_sub", plan: String(pl.key), client_id: String(c.id), profile_id: user.id };
      const s = await stripe.checkout.sessions.create({
        mode: "subscription",
        ...(c.stripe_customer_id ? { customer: c.stripe_customer_id } : { customer_email: (c.email || user.email) || undefined }),
        line_items: [{ quantity: 1, price_data: { currency: "eur", unit_amount: cents, recurring: { interval: "month" },
          product_data: { name: `${pl.name_de} – ${pl.minutes} Min./Monat${pl.unlimited_termin ? ", Terminbuchungen inklusive" : ""}` } } }],
        metadata: meta, subscription_data: { metadata: meta }, client_reference_id: String(c.id), locale: "auto",
        success_url: success, cancel_url: cancel,
      });
      return json({ url: s.url, id: s.id });
    }
    return json({ error: "Unbekannte Art" }, 400);
  } catch (e) {
    // Teil 82: interne Fehlermeldung nur ins Log, nie an den Browser
    console.error("[RAZOM] create-checkout-session:", String((e as Error)?.message ?? e).slice(0, 300));
    return json({ error: GENERIC_500 }, 500);
  }
}, "POST, OPTIONS", "authorization, apikey, content-type, x-client-info"));
