// supabase/functions/_shared/withdrawal_mail.ts
// RAZOM · Teil 172: Eingangsbestätigung eines Widerrufs (§ 356a Abs. 4 BGB: Inhalt, Datum und Uhrzeit des Eingangs auf einem dauerhaften Datenträger).
// Der Text entsteht nur hier aus den Feldern der Tabelle withdrawals. confirmation_text kommt vom Gerät und wird nicht verschickt:
// das Formular ist ohne Anmeldung erreichbar, sonst könnte jemand beliebige Texte im Namen von RAZOM versenden.
export type Withdrawal = Record<string, unknown>;
export const WD_OPERATOR = { name: "Razom, Inh. Mykola Fedorinskyi", addr: "Solitudestraße 59, 71638 Ludwigsburg", email: "info@razomhilfe.de", phone: "+4917626819653" };
// einzeilig, ohne Steuerzeichen, Links nicht anklickbar
const line = (v: unknown, n: number) => String(v ?? "").replace(/[\u0000-\u001f\u007f\u2028\u2029]+/g, " ").replace(/https?:\/\//gi, "").replace(/\bwww\./gi, "").replace(/\s+/g, " ").trim().slice(0, n);

export function withdrawalAt(iso: unknown): { day: string; time: string } {
  const d = new Date(String(iso ?? "")), o = { timeZone: "Europe/Berlin" } as const;
  if (Number.isNaN(d.getTime())) return { day: "–", time: "–" };
  return { day: d.toLocaleDateString("de-DE", { ...o, day: "2-digit", month: "2-digit", year: "numeric" }), time: d.toLocaleTimeString("de-DE", { ...o, hour: "2-digit", minute: "2-digit", second: "2-digit" }) };
}
const INTRO: Record<string, (day: string, time: string) => string> = {
  uk: (d, t) => `Ми отримали вашу відмову від договору ${d} о ${t}. Нижче підтвердження німецькою мовою, будь ласка, збережіть його.`,
  ru: (d, t) => `Мы получили ваш отказ от договора ${d} в ${t}. Ниже подтверждение на немецком языке, пожалуйста, сохраните его.`,
};
export function withdrawalMail(w: Withdrawal): { subject: string; text: string; replyTo: string } {
  const { day, time } = withdrawalAt(w.received_at), name = line(w.consumer_name, 120), note = line(w.contract_note, 300), party = line(w.counterparty, 300), intro = INTRO[String(w.lang ?? "")];
  const out = [
    ...(intro ? [intro(day, time), ""] : []),
    `Guten Tag${name ? " " + name : ""},`, "",
    `Ihr Widerruf ist am ${day} um ${time} Uhr bei uns eingegangen.`, "",
    "Inhalt Ihres Widerrufs:", "Hiermit widerrufe ich den folgenden Vertrag.",
    `Name: ${name || "–"}`, `Vertrag: ${line(w.contract_label, 400) || "–"}`,
    ...(note ? [`Angaben zum Vertrag: ${note}`] : []),
    ...(party ? [`Vertragspartner: ${party}`] : []),
    `E-Mail für diese Bestätigung: ${line(w.email, 160)}`, "",
    `Vorgangsnummer: ${line(w.id, 40)}`, "",
    "Diese E-Mail bestätigt den Eingang Ihres Widerrufs. Bitte bewahren Sie sie auf. Haben Sie keinen Widerruf erklärt, antworten Sie bitte kurz auf diese E-Mail.", "",
    "Mit freundlichen Grüßen", WD_OPERATOR.name, WD_OPERATOR.addr, WD_OPERATOR.phone, WD_OPERATOR.email,
  ];
  return { subject: "Eingangsbestätigung Ihres Widerrufs", text: out.join("\n"), replyTo: WD_OPERATOR.email };
}
