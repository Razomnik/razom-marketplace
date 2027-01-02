// supabase/functions/_shared/receipt_pdf.ts
// RAZOM · Teil 230: Rechnung / Quittung als PDF. Grundlage ist nur der unveränderbare Beleg in public.invoices (render), dazu der
// Zahlungsstand. Aufbau und Wortlaut wie invoiceHTML (Teil 226) in dolmetscherhub_standalone.html; der Beleg bleibt Deutsch.
import { A4, Pdf } from "./pdf_writer.ts";

type Obj = Record<string, any>;
const obj = (v: unknown) => (v && typeof v === "object" ? v : {}) as Obj;
const s1 = (v: unknown, n = 300) => String(v ?? "").trim().slice(0, n);
const num = (v: unknown) => Number(v) || 0;
export const eur = (v: unknown) => new Intl.NumberFormat("de-DE", { style: "currency", currency: "EUR" }).format(num(v)).replace(/[\u00a0\u202f]/g, " ");
export const day = (v: unknown) => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(v ?? "")); return m ? `${m[3]}.${m[2]}.${m[1]}` : ""; };
const lines = (v: unknown) => s1(v, 600).split(/\s*\n\s*|,\s+(?=\d{5}\s)/).filter(Boolean);
const UNIT: Record<string, string> = { hour: "Std.", minute: "Min.", page: "Seite", piece: "Stück", km: "km", quarter: "15 Min.", trip: "Fahrt", fixed: "" };   // wie L139_UNIT
const METHOD: Record<string, string> = { bar: "Barzahlung", karte: "Kartenzahlung", ueberweisung: "Banküberweisung", paypal: "PayPal", online: "Online-Zahlung (Stripe)", gemischt: "Mehrere Zahlungsarten" };

export type ReceiptRow = { name: string; sub: string; qty: string; price: string; amount: number };
export type Receipt = {
  number: string; kind: "invoice" | "receipt"; title: string; date: string; service: string; due: string; seller: string; sellerAddr: string[]; taxLabel: string; tax: string; office: string; iban: string;
  buyer: string; buyerAddr: string[]; ref: string; cost: string; rows: ReceiptRow[]; net: number; vat: number; rate: number; total: number; small: boolean;
  paid: boolean; paidOn: string; method: string; cash: boolean; atIssue: boolean; old: boolean; part: number;
};
// inv = Zeile aus public.invoices, snap = documents.snapshot_json (nur bei Belegen aus dem Arbeitsbereich, Teil 139)
export function receiptOf(inv: Obj, snap?: Obj | null): Receipt {
  const r = obj(inv.render), p = obj(r.p), j = obj(r.j), c = obj(r.c), pay = obj(j.pay), sn = obj(snap), ws = !!snap, qt = inv.kind === "receipt" || j.doc === "quittung";
  const total = num(c.total ?? inv.gross_total), svc = s1(j.datum || inv.service_date, 10), date = s1(r.date || inv.issue_date, 10);
  const pays: Obj[] = Array.isArray(sn.payments) ? sn.payments : [], wsPaid = ws && pays.length > 0 && Math.round((total - num(sn.paid)) * 100) <= 0;
  const atIssue = qt || wsPaid || (num(j.v) >= 226 && (pay.method === "bar" || pay.status === "bezahlt")), live = inv.payment_status === "bezahlt";
  const paid = atIssue || live || pay.status === "bezahlt";
  const method = s1(wsPaid || (qt && ws) ? (new Set(pays.map((x) => x.method)).size > 1 ? "gemischt" : { Barzahlung: "bar", Kartenzahlung: "karte", PayPal: "paypal" }[String(pays[0]?.method)] ?? "ueberweisung") : (atIssue ? pay.method : inv.payment_method || pay.method) || inv.payment_method, 20);
  const rows: ReceiptRow[] = ws && Array.isArray(sn.items)
    ? sn.items.map((i: Obj) => ({ name: s1(i.title), sub: "", qty: i.unit === "percent" ? "" : `${num(i.qty).toLocaleString("de-DE")} ${UNIT[i.unit] ?? ""}`.trim(), price: i.unit === "percent" ? `${num(i.unit_price).toLocaleString("de-DE")} %` : eur(num(i.total) < 0 ? -num(i.unit_price) : i.unit_price), amount: num(i.total) }))
      .concat(num(sn.discount) > 0 ? [{ name: num(sn.coupon) > 0 ? "Rabatt / Gutschein" : "Rabatt", sub: "", qty: "", price: "", amount: -num(sn.discount) }] : [])
    : (Array.isArray(c.rows) ? c.rows : []).map((x: Obj) => ({ name: s1(x.name), sub: s1(x.sub, 400), qty: s1(x.qty, 40), price: s1(x.price, 60), amount: num(x.amount) }));
  if (!rows.length) rows.push({ name: s1(j.desc) || "Dolmetschleistung", sub: svc ? `Einsatz am ${day(svc)}` : "", qty: "", price: "", amount: p.kleinu ? total : num(c.net) || total });
  const tax = s1(p.tax, 40), small = !!p.kleinu, due = inv.due_date || sn.due_date || obj(inv.app_meta).due_date;
  let d2 = ""; if (!due && date) { const d = new Date(date + "T00:00:00Z"); d.setUTCDate(d.getUTCDate() + 14); d2 = d.toISOString().slice(0, 10); }
  return {
    number: s1(inv.number || j.nr, 60), kind: qt ? "receipt" : "invoice", title: atIssue && method === "bar" ? "Quittung / Bar-Rechnung" : qt ? "Quittung" : atIssue ? "Quittung / Rechnung" : "Rechnung",
    date, service: svc, due: s1(due || d2, 10), seller: s1(p.name, 160), sellerAddr: lines(p.addr), taxLabel: /^DE\d{9}$/i.test(tax.replace(/\s+/g, "")) ? "USt-IdNr." : "Steuernummer", tax, office: s1(p.finanzamt, 80),
    iban: s1(p.iban, 42).replace(/\s+/g, "").toUpperCase().replace(/(.{4})/g, "$1 ").trim(),
    // Anschrift des Kunden: aus dem Formular nur, wenn sie dort eingetragen wurde (Pflicht über 250 €); aus der Kundenkarte nur über 250 €
    buyer: s1(j.kunde || obj(inv.buyer).name, 160), buyerAddr: ws && total <= 250 ? [] : lines(j.kaddr), ref: s1(j.az, 60), cost: s1(j.cc, 60),
    rows, net: num(c.net), vat: num(c.vat), rate: num(inv.vat_rate) || 19, total, small, paid,
    paidOn: paid ? s1((atIssue ? pay.date || pays.map((x) => String(x.date ?? "")).sort().pop() : inv.paid_on || pay.date) || inv.paid_on || date, 10) : "", method, cash: method === "bar", atIssue, old: qt && !ws && num(j.v) < 226, part: !paid && num(sn.paid) > 0 ? num(sn.paid) : 0,
  };
}
export const receiptName = (r: Receipt) => `${r.kind === "receipt" || (r.atIssue && r.cash) ? "Quittung" : "Rechnung"}_${r.number.replace(/[^\p{L}\p{N}._-]+/gu, "-")}.pdf`;

const MUT = "#5B6B78", ACC = "#0B6E6E", INK = "#14212B", L = 48, R = A4.w - 48;
export async function receiptPdf(r: Receipt): Promise<Uint8Array> {
  const d = new Pdf(); let y = 58;
  const room = (h: number) => { if (y + h > A4.h - 62) { d.page(); y = 58; return true; } return false; };
  const para = (s: string, o: { size?: number; bold?: boolean; color?: string; w?: number } = {}) => { const z = o.size ?? 10; for (const ln of d.wrap(s, o.w ?? R - L, z, o.bold)) { room(z * 1.45); d.text(L, y, ln, o); y += z * 1.45; } };
  // Kopf: links Aussteller, rechts Angaben zum Beleg
  let ly = y; for (const ln of d.wrap(r.seller, 285, 16, true)) { d.text(L, ly, ln, { size: 16, bold: true, color: ACC }); ly += 20; }
  for (const a of r.sellerAddr) for (const ln of d.wrap(a, 285)) { d.text(L, ly, ln); ly += 14; }
  ly += 4; for (const t of [`${r.taxLabel}: ${r.tax}`, r.office ? `Finanzamt: ${r.office}` : "", !r.paid && r.iban ? `IBAN: ${r.iban}` : ""]) if (t) { d.text(L, ly, t, { size: 9, color: MUT }); ly += 12.5; }
  let ry = y - 2; const word = r.kind === "receipt" ? "Quittung" : "Rechnung";
  const meta: [string, string, boolean?][] = [[`${word}snummer`, r.number, true], [`${word}sdatum`, day(r.date)], ["Leistungsdatum", day(r.service)], ["Zahlungsziel", r.paid ? "" : day(r.due)], ["Zahlungsart", METHOD[r.method] ?? ""], ["Zahlungsstatus", r.paid ? "Bezahlt" : r.part ? "Teilweise bezahlt" : "Offen"], ["Aktenzeichen", r.ref, true], ["Kostenstelle", r.cost]];
  for (const [k, v, b] of meta) if (v) { d.text(352, ry, k, { size: 9.5, color: MUT }); for (const ln of d.wrap(v, R - 448, 9.5, b)) { d.text(R, ry, ln, { size: 9.5, bold: b, align: "right" }); ry += 14; } }
  y = Math.max(ly, ry) + 26;
  // Empfänger
  d.text(L, y, [r.seller, ...r.sellerAddr].join(" · ").slice(0, 110), { size: 7.5, color: MUT }); y += 5; d.line(L, y, L + 250, y, "#9AA8B2", .5); y += 15;
  for (const ln of d.wrap(r.buyer, 300, 11, true)) { d.text(L, y, ln, { size: 11, bold: true }); y += 15; }
  for (const a of r.buyerAddr) for (const ln of d.wrap(a, 300, 11)) { d.text(L, y, ln, { size: 11 }); y += 15; }
  y += 26; for (const ln of d.wrap(`${r.title} ${r.number}`, R - L, 18, true)) { d.text(L, y, ln, { size: 18, bold: true }); y += 23; }
  y += 2; const got = `Betrag dankend ${r.cash ? "bar " : ""}erhalten am ${day(r.paidOn)}.`;
  if (r.old) para(`Hiermit bestätige ich, den Gesamtbetrag von ${eur(r.total)} für die unten genannte Leistung dankend erhalten zu haben.`);
  else if (r.atIssue) { para("Vielen Dank für Ihren Auftrag."); para(r.total > 0 ? got : "Für diese Leistung ist nichts zu zahlen.", { bold: true }); }
  else if (r.paid) para("Vielen Dank für Ihren Auftrag.");
  else para(`Vielen Dank für Ihren Auftrag. Bitte überweisen Sie ${r.part ? `den offenen Betrag von ${eur(r.total - r.part)}` : "den Gesamtbetrag"} bis zum ${day(r.due)} unter Angabe der Rechnungsnummer${r.iban ? ` auf das Konto ${r.iban} (Kontoinhaber: ${r.seller})` : ""}.`);
  // Leistungen
  const X = { n: L, name: L + 20, qty: 372, price: 462, sum: R }, head = () => {
    for (const [x, t, a] of [[X.name, "LEISTUNG"], [X.qty, "MENGE", 1], [X.price, "EINZELPREIS", 1], [X.sum, "BETRAG", 1]] as [number, string, number?][]) d.text(x, y, t, { size: 7.5, color: MUT, bold: true, align: a ? "right" : "left" });
    y += 6; d.line(L, y, R, y, ACC, 1.2); y += 15;
  };
  y += 14; head();
  r.rows.forEach((w, i) => {
    const a = d.wrap(w.name, 252, 10, true), b = w.sub ? d.wrap(w.sub, 252, 8.5) : [], q = d.wrap(w.qty, 62, 9.5), pr = d.wrap(w.price, 82, 9.5), h = Math.max(a.length * 13.5 + b.length * 11.5, q.length * 13, pr.length * 13) + 9;
    if (room(h)) head();
    d.text(X.n, y, String(i + 1), { size: 9.5, color: MUT });
    q.forEach((t, k) => d.text(X.qty, y + k * 13, t, { size: 9.5, align: "right" })); pr.forEach((t, k) => d.text(X.price, y + k * 13, t, { size: 9.5, align: "right" })); d.text(X.sum, y, eur(w.amount), { size: 9.5, align: "right" });
    let t = y; for (const ln of a) { d.text(X.name, t, ln, { bold: true }); t += 13.5; } for (const ln of b) { d.text(X.name, t - 1, ln, { size: 8.5, color: MUT }); t += 11.5; }
    y += h - 9; d.line(L, y - 4, R, y - 4); y += 11;
  });
  // Summen
  const sums: [string, string, boolean?][] = [...(r.small ? [] : [["Nettobetrag", eur(r.net)], [`Umsatzsteuer ${r.rate.toLocaleString("de-DE")} %`, eur(r.vat)]] as [string, string][]), ["Gesamtbetrag", eur(r.total), true], ...(r.part ? [["Bereits bezahlt", eur(-r.part)], ["Noch zu zahlen", eur(r.total - r.part), true]] as [string, string, boolean?][] : [])];
  room(sums.length * 20 + 8); y += 6;
  for (const [k, v, b] of sums) { if (b) { d.line(330, y - 12, R, y - 12, INK, 1.1); y += 4; } d.text(330, y, k, { size: b ? 12 : 10, bold: b }); d.text(R, y, v, { size: b ? 12 : 10, bold: b, align: "right" }); y += b ? 22 : 16; }
  y += 8; if (r.paid && !r.atIssue) { para(got, { bold: true }); if (METHOD[r.method]) para(`Zahlungsart: ${METHOD[r.method]}`, { color: MUT }); y += 4; }
  if (r.small) para("Gemäß § 19 UStG wird keine Umsatzsteuer berechnet.");
  if (r.atIssue && (r.cash || r.kind === "receipt")) { room(56); y += 40; d.line(L, y, L + 270, y, INK, .75); y += 12; d.text(L, y, `Ort, Datum, Unterschrift (${r.seller})`, { size: 8.5, color: MUT }); }
  for (let i = 0; i < d.count; i++) { d.on(i); d.line(L, A4.h - 46, R, A4.h - 46); d.text(L, A4.h - 33, [r.seller, ...r.sellerAddr].join(" · ").slice(0, 105), { size: 7.5, color: MUT }); d.text(R, A4.h - 33, `${r.number} · Seite ${i + 1} von ${d.count}`, { size: 7.5, color: MUT, align: "right" }); }
  return await d.finish({ title: `${r.title} ${r.number}`, author: r.seller });
}
