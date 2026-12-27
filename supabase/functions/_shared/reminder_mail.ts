// supabase/functions/_shared/reminder_mail.ts
// RAZOM · Teil 150: Zahlungserinnerung und Mahnung als E-Mail-Text. Grundlage ist nur der unveränderbare Beleg MA-… (snapshot_json),
// damit E-Mail, App und Brief denselben Inhalt haben. Der Text ist wie alle Belege auf Deutsch.
export type ReminderSnap = Record<string, unknown>;
const obj = (v: unknown) => (v && typeof v === "object" ? v : {}) as Record<string, unknown>;
const line = (v: unknown, n = 200) => String(v ?? "").replace(/[\r\n\t]+/g, " ").trim().slice(0, n);
const eur = (v: unknown) => new Intl.NumberFormat("de-DE", { style: "currency", currency: "EUR" }).format(Number(v) || 0).replace(/\u00a0/g, " ");
const day = (v: unknown) => { const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(v ?? "")); return m ? `${m[3]}.${m[2]}.${m[1]}` : "–"; };
export const REMINDER_TITLE: Record<string, string> = { reminder: "Zahlungserinnerung", mahnung_1: "1. Mahnung", mahnung_2: "2. Mahnung" };

export function reminderMail(snap: ReminderSnap): { subject: string; text: string; replyTo: string } {
  const s = obj(snap.seller), b = obj(snap.buyer), r = obj(snap.related), lvl = String(snap.level ?? "reminder"), title = REMINDER_TITLE[lvl] ?? REMINDER_TITLE.reminder;
  const who = line(s.business_name, 120), no = line(r.number, 40), fee = Number(snap.fee) || 0, before = Number(snap.fees_before) || 0, paid = Number(snap.paid) || 0;
  const iban = line(s.iban, 42).replace(/\s+/g, "").replace(/(.{4})/g, "$1 ").trim(), reply = line(s.email, 160);
  const out = [
    `Guten Tag${line(b.name, 160) ? " " + line(b.name, 160) : ""},`, "",
    lvl === "reminder"
      ? `sicher haben Sie es nur übersehen: Die Rechnung ${no} vom ${day(r.date)} war am ${day(r.due_date)} fällig, und ich konnte noch keinen vollständigen Zahlungseingang feststellen.`
      : `trotz Fälligkeit am ${day(r.due_date)} ist die Rechnung ${no} vom ${day(r.date)} noch nicht vollständig bezahlt.`, "",
    `Rechnungsbetrag: ${eur(r.total)}`,
    ...(paid > 0 ? [`Bereits bezahlt: ${eur(-paid)}`] : []),
    `Offener Betrag: ${eur(snap.open)}`,
    ...(before > 0 ? [`Mahngebühr aus früherer Mahnung: ${eur(before)}`] : []),
    ...(lvl !== "reminder" && fee > 0 ? [`Mahngebühr: ${eur(fee)}`] : []),
    `Zu zahlen: ${eur(snap.total)}`, "",
    `Bitte zahlen Sie ${eur(snap.total)} bis zum ${day(snap.due_date)}.`,
    ...(iban ? [`Kontoinhaber: ${who}`, `IBAN: ${iban}`] : []),
    ...(iban && line(s.bic, 20) ? [`BIC: ${line(s.bic, 20)}`] : []),
    ...(line(s.paypal_email, 160) ? [`PayPal: ${line(s.paypal_email, 160)}`] : []),
    `Verwendungszweck: ${no}`, "",
    ...(lvl === "mahnung_2" ? ["Zahlen Sie bis dahin nicht, kann ich ohne weitere Ankündigung ein gerichtliches Mahnverfahren einleiten.", ""] : []),
    "Haben Sie inzwischen gezahlt, betrachten Sie dieses Schreiben bitte als gegenstandslos.", "",
    "Mit freundlichen Grüßen", who,
    ...[line(s.address, 300), line(s.phone, 40), reply].filter(Boolean), "",
    `Beleg ${line(snap.number, 40)} vom ${day(snap.date)}. Diese E-Mail wurde im Auftrag von ${who} über RAZOM versendet.`,
  ];
  return { subject: `${title} zur Rechnung ${no}${who ? " – " + who : ""}`, text: out.join("\n"), replyTo: /^[^@\s]+@[^@\s]+\.[a-z]{2,}$/i.test(reply) ? reply : "" };
}
