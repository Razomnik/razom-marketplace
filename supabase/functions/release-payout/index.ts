// supabase/functions/release-payout/index.ts
// Teil 51: Auszahlung an den Dolmetscher innerhalb von 24 Stunden nach Bestätigung der Leistung.
// Stripe Connect „Separate Charges and Transfers“: Die Zahlung des Auftraggebers liegt bis zur Bestätigung
// im Stripe-Guthaben der Plattform; danach überweist diese Funktion den Nettobetrag (net_payout, vom Server
// berechnet) auf das verbundene Stripe-Konto des Dolmetschers. Die Provision bleibt bei RAZOM.
// Secrets: STRIPE_SECRET_KEY (SUPABASE_URL und SUPABASE_SERVICE_ROLE_KEY setzt Supabase automatisch)
// Optional: PAYOUT_CRON_SECRET – für den zeitgesteuerten Lauf (Header x-razom-cron), z. B. alle 15 Minuten
//           AUTO_CONFIRM_HOURS – meldet der Dolmetscher „Leistung erbracht“ und der Auftraggeber reagiert nicht,
//           gilt die Leistung nach dieser Zeit als bestätigt (Standard 72, 0 = aus; kein offener Streitfall).
// Freigabe: bestätigt der Auftraggeber selbst („Leistung bestätigen“), wird sofort überwiesen; bestätigt der Dolmetscher
//           mit dem Abschlusscode, nach Ablauf von 24 Std. (payout_due_at), sofern kein Streitfall offen ist.
// Aufruf: { order_id } durch Auftraggeber, Dolmetscher oder Admin; { sweep: true } durch Admin oder Cron.
// Teil 82 (Geldsicherheit): Paketzahlung (ohne PaymentIntent) wird NICHT automatisch überwiesen → payout_status 'manual'.
//          PaymentIntent: metadata.order_id muss passen und amount_received ≥ Auftragsbetrag aus der Datenbank, sonst 'manual'.
//          Rate Limiting je IP und Nutzer, Cron-Geheimnis im Konstantzeit-Vergleich, Sicherheitsprotokoll bei Verstößen.
// Teil 149: Mit Anzahlung liegen zwei Zahlungen zum Auftrag vor (order_prepayments und Restzahlung) → bis zu zwei Überweisungen.
//          Zahlt der Kunde den Rest direkt an den Dolmetscher, überweist releasePrepay die Anzahlung abzüglich Provision.
import Stripe from "https://esm.sh/stripe@14.21.0?target=denonext";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";
import { withCors } from "../_shared/cors.ts";
import { ipRateOk, rateOk, safeEqual, securityLog, tooMany } from "../_shared/security.ts";
import { prepaidCents, restAmountCents, splitPayout } from "../_shared/prepay.ts";
import { cleanJsonBody, isOrderId, orderAmountCents } from "../_shared/validate.ts";

const stripe = new Stripe(Deno.env.get("STRIPE_SECRET_KEY")!, { apiVersion: "2024-06-20", httpClient: Stripe.createFetchHttpClient() });
const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const cors = { "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-razom-cron", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const AUTO_H = Number(Deno.env.get("AUTO_CONFIRM_HOURS") ?? "72");
const PAID = ["escrow_held", "paid_out"];

type Row = Record<string, any>;
async function mark(id: string, patch: Row) { await admin.from("orders").update(patch).eq("id", id); }

// Stillschweigende Bestätigung: „Leistung erbracht“ gemeldet, AUTO_CONFIRM_HOURS ohne Rückmeldung, kein Streitfall
async function autoConfirm(o: Row): Promise<Row | null> {
  if (!(AUTO_H > 0) || o.completion_confirmed_at || o.status !== "angenommen" || o.payment_status !== "escrow_held" || !o.service_done_at || o.dispute_status === "open") return null;
  if (Date.parse(o.service_done_at) + AUTO_H * 3600e3 > Date.now()) return null;
  const now = new Date().toISOString();
  const { data } = await admin.from("orders").update({ completion_confirmed_at: now, completed_at: now, paid_at: now, status: "bezahlt", payment_status: "paid_out", auto_confirmed: true })
    .eq("id", o.id).is("completion_confirmed_at", null).select("*").maybeSingle();
  return data ?? null;
}

// Teil 167: Der Admin behält Auszahlungen ein, weil Pflichtangaben fehlen (§ 23 PStTG). Der Auftrag bleibt offen und läuft nach der Aufhebung weiter.
async function payoutHeld(o: Row): Promise<Row | null> {
  const { data, error } = await admin.rpc("razom_payout_held", { p_translator: o.translator_id });
  if (error) return { id: o.id, error: "compliance_check" };   // unklar: lieber später noch einmal als trotz Einbehalt überweisen
  return data === true ? { id: o.id, skipped: "compliance_hold" } : null;
}

// Teil 149: Zahlung hinter der Anzahlung prüfen – gehört zum Auftrag, ist eingegangen und nicht erstattet
async function prepayCharge(o: Row, cents: number): Promise<string> {
  const { data: q } = await admin.from("order_prepayments").select("stripe_payment_intent_id").eq("order_id", String(o.id)).eq("status", "paid").maybeSingle();
  if (!q?.stripe_payment_intent_id) return "";
  const pi = await stripe.paymentIntents.retrieve(q.stripe_payment_intent_id, { expand: ["latest_charge"] });
  const ch = pi.latest_charge as Stripe.Charge | null;
  return pi.status === "succeeded" && ch && !ch.refunded && !(ch.amount_refunded > 0) && String(pi.metadata?.order_id ?? "") === String(o.id) && Number(pi.amount_received) >= cents ? ch.id : "";
}

// Teil 149: Termin erledigt, Rest nicht online bezahlt → nur die Anzahlung überweisen (24 Std. nach Abschluss)
async function releasePrepay(o: Row): Promise<Row> {
  const stop = await payoutHeld(o); if (stop) return stop;
  if (o.dispute_status === "open" || o.payout_status || PAID.includes(o.payment_status)) return { id: o.id, skipped: "state" };
  const { data: tr } = await admin.from("profiles").select("stripe_account_id, role").eq("id", o.translator_id).maybeSingle();
  if (!tr?.stripe_account_id || tr.role === "admin") return { id: o.id, skipped: "own" };   // eigener Auftrag von RAZOM: Geld bleibt auf dem Konto
  const pre = prepaidCents(o), amount = pre - Math.max(0, Math.round(Number(o.platform_fee ?? 0) * 100) || 0);
  if (!(amount > 0)) return { id: o.id, skipped: "fee" };
  try {
    const source = await prepayCharge(o, pre);
    if (!source) { await mark(o.id, { payout_status: "manual", payout_error: "Anzahlung nicht gefunden oder erstattet – bitte prüfen" }); return { id: o.id, skipped: "payment_mismatch" }; }
    const t = await stripe.transfers.create({
      amount, currency: "eur", destination: tr.stripe_account_id, transfer_group: `order_${o.id}`, source_transaction: source,
      description: `RAZOM Auszahlung Anzahlung ${String(o.id).slice(0, 8)}`, metadata: { order_id: String(o.id), translator_id: String(o.translator_id), kind: "payout_prepay" },
    }, { idempotencyKey: `razom_payout_${o.id}_a` });
    await mark(o.id, { payout_status: "released", payout_released_at: new Date().toISOString(), stripe_transfer_id: t.id, payout_error: null });
    return { id: o.id, ok: true, transfer: t.id, net_cents: amount };
  } catch (e) {
    console.error("[RAZOM] Auszahlung der Anzahlung:", o.id, String((e as Error)?.message ?? e).slice(0, 300));
    return { id: o.id, error: "prepay_transfer" };
  }
}

async function release(o: Row): Promise<Row> {
  if (!o.completion_confirmed_at) { const c = await autoConfirm(o); if (!c) return { id: o.id, skipped: "not_confirmed" }; o = c; }
  if (o.dispute_status === "open") return { id: o.id, skipped: "dispute" };
  if (o.payout_status === "released") return { id: o.id, ok: true, already: true, transfer: o.stripe_transfer_id };
  if (!PAID.includes(o.payment_status)) return { id: o.id, skipped: "not_paid" };
  const stop = await payoutHeld(o); if (stop) return stop;
  // Bestätigung per Abschlusscode durch den Dolmetscher: 24 Std. Beanstandungsfenster für den Auftraggeber
  if (o.confirmed_by === "translator" && o.payout_due_at && Date.now() < Date.parse(o.payout_due_at)) return { id: o.id, skipped: "hold", until: o.payout_due_at };
  const net = Math.round(Number(o.net_payout ?? o.translator_payout_amount ?? 0) * 100);
  if (!(net > 0)) { await mark(o.id, { payout_status: "released", payout_released_at: new Date().toISOString(), payout_error: null }); return { id: o.id, ok: true, zero: true }; }
  const { data: tr } = await admin.from("profiles").select("stripe_account_id").eq("id", o.translator_id).maybeSingle();
  if (!tr?.stripe_account_id) { await mark(o.id, { payout_status: "failed", payout_error: "Kein Stripe-Konto des Dolmetschers" }); return { id: o.id, error: "no_account" }; }
  try {
    let source: string | undefined, preSource = "", parts = { prepay: 0, main: net };
    if (o.stripe_payment_intent_id) {
      const pi = await stripe.paymentIntents.retrieve(o.stripe_payment_intent_id, { expand: ["latest_charge"] });
      const ch = pi.latest_charge as Stripe.Charge | null;
      // Zahlungen aus Teil 49 (Destination Charge): Geld ist bereits beim Dolmetscher
      if (pi.transfer_data?.destination) {
        await mark(o.id, { payout_status: "released", payout_released_at: new Date().toISOString(), stripe_transfer_id: typeof ch?.transfer === "string" ? ch.transfer : null, payout_error: null });
        return { id: o.id, ok: true, destination_charge: true };
      }
      if (pi.status !== "succeeded" || !ch) return { id: o.id, skipped: "payment_not_succeeded" };
      // Teil 82: PaymentIntent gehört zu diesem Auftrag und deckt den Auftragsbetrag aus der Datenbank
      // Teil 149: mit Teil-Anzahlung deckt diese Zahlung nur den Rest; war die Anzahlung der volle Preis, ist sie selbst diese Zahlung
      const pre = pi.metadata?.kind === "prepay" ? 0 : prepaidCents(o);
      if (pre > 0) { preSource = await prepayCharge(o, pre); parts = splitPayout(net, pre, Number(pi.amount_received)) ?? parts; }
      const need = pre > 0 ? restAmountCents(o) : orderAmountCents(o);
      if (String(pi.metadata?.order_id ?? "") !== String(o.id) || need === null || !(Number(pi.amount_received) >= need) || (pre > 0 && !preSource) || parts.main > Number(pi.amount_received)) {
        await mark(o.id, { payout_status: "manual", payout_error: "Zahlung passt nicht zum Auftrag – bitte manuell prüfen" });
        await securityLog(admin, null, "payout_mismatch", "high", { fn: "release-payout", order_id: String(o.id), received: Number(pi.amount_received) || 0, need, net });
        return { id: o.id, skipped: "payment_mismatch" };
      }
      if (ch.refunded || (ch.amount_refunded ?? 0) > 0) { await mark(o.id, { payout_status: "manual", payout_error: "Zahlung (teilweise) erstattet – bitte manuell prüfen" }); return { id: o.id, skipped: "refunded" }; }
      source = ch.id;
    } else if (Number(o.package_minutes_used) > 0) {
      // Teil 82: Paketzahlung – kein Zahlungsnachweis je Auftrag bei Stripe → keine automatische Überweisung
      await mark(o.id, { payout_status: "manual", payout_error: "Paketzahlung – bitte manuell prüfen" });
      return { id: o.id, skipped: "package_manual" };
    } else {
      return { id: o.id, skipped: "no_stripe_payment" };   // Rechnung, Pilot oder Testmodus
    }
    // Schon überwiesen (z. B. Antwort ging verloren)? Dann nur den Status nachtragen – nie doppelt überweisen.
    const prev = await stripe.transfers.list({ transfer_group: `order_${o.id}`, limit: 10 });
    const done = prev.data.find((x) => x.metadata?.kind === "payout" && !x.reversed);
    if (done) { await mark(o.id, { payout_status: "released", payout_released_at: new Date(done.created * 1000).toISOString(), stripe_transfer_id: done.id, payout_error: null }); return { id: o.id, ok: true, transfer: done.id, already: true }; }
    // Idempotenz: erster Versuch fester Schlüssel; nach einem Fehler neuer Schlüssel je 10-Minuten-Fenster (Stripe speichert Fehlerantworten)
    const key = o.payout_status === "failed" ? `razom_payout_${o.id}_r${Math.floor(Date.now() / 600000)}` : `razom_payout_${o.id}`;
    if (!source) return { id: o.id, skipped: "no_source" };   // Teil 82: nur mit nachgewiesener Zahlung überweisen
    const send = (amount: number, src: string, kind: string, idem: string) => stripe.transfers.create({
      amount, currency: "eur", destination: tr.stripe_account_id, transfer_group: `order_${o.id}`,
      source_transaction: src,
      description: `RAZOM Auszahlung Auftrag ${String(o.id).slice(0, 8)}`,
      metadata: { order_id: String(o.id), translator_id: String(o.translator_id), kind },
    }, { idempotencyKey: idem });
    // zuerst die Anzahlung (Teil 149), „payout“ als letzte Überweisung schließt den Vorgang ab
    let t: { id: string } | undefined;
    if (parts.prepay > 0) t = prev.data.find((x) => x.metadata?.kind === "payout_prepay" && !x.reversed) ?? await send(parts.prepay, preSource, "payout_prepay", key + "_a");
    if (parts.main > 0 || !t) t = await send(parts.main, source, "payout", key);
    await mark(o.id, { payout_status: "released", payout_released_at: new Date().toISOString(), stripe_transfer_id: t.id, payout_error: null });
    return { id: o.id, ok: true, transfer: t.id, net_cents: net };
  } catch (e) {
    const msg = String((e as Error).message ?? e).slice(0, 300);
    await mark(o.id, { payout_status: "failed", payout_error: msg });
    return { id: o.id, error: msg };
  }
}

async function sweep(limit = 25): Promise<Row[]> {
  const out: Row[] = [];
  // 1) stillschweigende Bestätigung nach AUTO_CONFIRM_HOURS (nur bezahlte Aufträge ohne Streitfall)
  if (AUTO_H > 0) {
    const cut = new Date(Date.now() - AUTO_H * 3600e3).toISOString();
    const { data: late } = await admin.from("orders").select("*").eq("status", "angenommen").eq("payment_status", "escrow_held")
      .not("service_done_at", "is", null).lt("service_done_at", cut).is("completion_confirmed_at", null).limit(limit);
    for (const o of late ?? []) await autoConfirm(o);
  }
  // 2) alle bestätigten, noch nicht ausgezahlten Aufträge
  const { data: due } = await admin.from("orders").select("*").in("payout_status", ["pending", "failed"]).not("completion_confirmed_at", "is", null).order("payout_due_at", { ascending: true }).limit(limit);
  for (const o of due ?? []) out.push(await release(o));
  // 3) Teil 149: Anzahlungen erledigter Aufträge, deren Rest nicht online bezahlt wurde
  const { data: pre } = await admin.from("orders").select("*").gt("prepaid_eur", 0).in("status", ["abgeschlossen", "bezahlt"]).is("payout_status", null)
    .lt("completed_at", new Date(Date.now() - 24 * 3600e3).toISOString()).limit(limit);
  for (const o of pre ?? []) out.push(await releasePrepay(o));
  return out;
}

// Teil 75: CORS nur für eigene Herkünfte (_shared/cors.ts), fremde Browser-Herkunft → 403
Deno.serve(withCors(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const parsed = await cleanJsonBody(req, 16 * 1024);   // Teil 82
    if (!parsed.ok) return json({ error: parsed.error }, parsed.status);
    const b = parsed.body;
    const cronSecret = Deno.env.get("PAYOUT_CRON_SECRET") ?? "";
    const cronHdr = req.headers.get("x-razom-cron") ?? "";
    if (cronSecret && cronHdr && safeEqual(cronHdr, cronSecret)) return json({ ok: true, results: await sweep(50) });
    if (!(await ipRateOk(admin, req, "payout", 30, 60))) {
      await securityLog(admin, req, "rate_limited", "warn", { fn: "release-payout", scope: "ip" });
      return tooMany(cors);
    }
    if (cronHdr) await securityLog(admin, req, "auth_failed", "high", { fn: "release-payout", reason: "bad_cron_secret" });
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    if (!jwt || jwt.startsWith("sb_")) return json({ error: "Nicht angemeldet" }, 401);
    const { data: { user } } = await admin.auth.getUser(jwt);
    if (!user) return json({ error: "Nicht angemeldet" }, 401);
    if (b.ping === true) return json({ ok: true });
    if (!(await rateOk(admin, `payout:user:${user.id}`, 20, 600))) {
      await securityLog(admin, req, "rate_limited", "warn", { fn: "release-payout", scope: "user" }, user.id);
      return tooMany(cors);
    }
    const { data: me } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
    const isAdmin = me?.role === "admin";
    if (b.sweep === true) {
      if (!isAdmin) {
        await securityLog(admin, req, "forbidden", "warn", { fn: "release-payout", action: "sweep" }, user.id);
        return json({ error: "Keine Berechtigung" }, 403);
      }
      return json({ ok: true, results: await sweep(50) });
    }
    if (!isOrderId(b.order_id)) return json({ error: "Auftrag nicht gefunden" }, 404);
    const { data: o } = await admin.from("orders").select("*").eq("id", b.order_id).maybeSingle();
    if (!o) return json({ error: "Auftrag nicht gefunden" }, 404);
    if (!isAdmin && o.client_id !== user.id && o.translator_id !== user.id) {
      await securityLog(admin, req, "forbidden", "warn", { fn: "release-payout", action: "release", order_id: String(o.id) }, user.id);
      return json({ error: "Keine Berechtigung" }, 403);
    }
    const r = await release(o);
    return json({ ok: !r.error, result: r }, r.error ? 502 : 200);
  } catch (e) {
    console.error("[RAZOM] release-payout:", String((e as Error)?.message ?? e).slice(0, 300));   // Teil 82: nicht an den Browser
    return json({ error: "Interner Fehler. Bitte später erneut versuchen." }, 500);
  }
}, "POST, OPTIONS", "authorization, apikey, content-type, x-client-info, x-razom-cron"));
