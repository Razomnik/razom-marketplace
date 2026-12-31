// RAZOM · Teil 190: offene Rechnungen über https://app.razomhilfe.de/pay/<token> – reine Helfer (auch von tests/unit geladen).
export const DEBT_TOKEN_RE = /^[A-Za-z0-9_-]{24,64}$/;

/** Online-Zahlung nur mit echtem Stripe-Schlüssel und eingeschaltetem Produktionsmodus: eine Testkarte darf nie eine echte Rechnung schließen. */
export function debtOnline(key: string, ps: { production_mode?: unknown; pilot_mode?: unknown; payment_methods?: unknown } | null | undefined): boolean {
  if (!String(key ?? "").startsWith("sk_live_") || ps?.production_mode !== true || ps?.pilot_mode === true) return false;
  return !Array.isArray(ps?.payment_methods) || ps.payment_methods.includes("stripe");
}

type Plan = { kind?: string; planned_on?: string; planned_time?: string; place?: string; note?: string; amount?: number | string };
const eur = (n: unknown) => `${(Number(n) || 0).toFixed(2).replace(".", ",")} €`;
/** Nachricht an den Admin: Kunde hat angekündigt, wann er zahlt */
export function planText(p: Plan, name: string): string {
  const d = String(p.planned_on ?? "").split("-").reverse().join(".");
  return [p.kind === "cash" ? `💶 ${name} передаст наличные: ${eur(p.amount)}` : `🏦 ${name} переведёт на счёт: ${eur(p.amount)}`,
    `📅 ${d}${p.planned_time ? ", " + p.planned_time : ""}`, p.kind === "cash" && p.place ? `📍 ${p.place}` : "", p.note ? `💬 ${p.note}` : "",
    "", p.kind === "cash" ? "Подтвердите клиенту точное время." : "Когда деньги придут, отметьте оплату в приложении: «Оплаты»."].filter((x, i) => x || i === 4).join("\n");
}
export function paidText(p: { amount?: number | string; extra?: number | string }, name: string): string {
  return `✅ ${name} оплатил(а) онлайн: ${eur(p.amount)}` + (Number(p.extra) > 0 ? `\n❗ ${eur(p.extra)} к этому моменту уже было оплачено. Верните эту сумму в Stripe.` : "");
}
