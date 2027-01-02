// supabase/functions/_shared/receipt_mail.ts
// RAZOM · Teil 230: E-Mail mit der Rechnung / Quittung als Anhang, HTML und Text, in der Sprache des Kunden (DE / UA / RU).
// Keine Bilder, keine fremden Adressen, kein Zählpixel. Tabellen und Inline-Stile, damit es auch in Outlook und Gmail passt.
import { APP_BASE_URL } from "./app_url.ts";
import { day, eur, type Receipt } from "./receipt_pdf.ts";

export type MailLang = "de" | "uk" | "ru";
export type MailExtra = { link: string; translator: string; city: string; profile: string };
const T = {
  de: { subj: (k: string, n: string) => `${k} ${n} · RAZOM`, inv: "Rechnung", rec: "Quittung", hi: (n: string) => `Guten Tag${n ? ", " + n : ""}!`, intro: (k: string) => `vielen Dank, dass Sie RAZOM nutzen. Ihre ${k} liegt als PDF bei.`, open2: (k: string) => `vielen Dank, dass Sie RAZOM nutzen. Ihre ${k} können Sie über den Knopf unten öffnen und als PDF speichern.`, neutral: "Dolmetschleistung", no: "Nummer", date: "Datum", tr: "Dolmetscher/in", svc: "Leistung", more: (n: number) => `und ${n} weitere`, sum: "Summe", st: "Zahlung", paid: "Bezahlt", open: "Offen", due: (d: string) => `Offen, zahlbar bis ${d}`,
    btn: "In der App öffnen", btnHint: "Der Link öffnet nur diesen Beleg. Bitte geben Sie ihn nur an Menschen weiter, die den Beleg sehen dürfen.", your: "Ihr Dolmetscher / Ihre Dolmetscherin", prof: "Profil in RAZOM ansehen", help: "Fragen? Schreiben Sie uns:", auto: "Automatische Nachricht · Bitte antworten Sie nicht auf diese E-Mail" },
  uk: { subj: (k: string, n: string) => `${k} ${n} · RAZOM`, inv: "Рахунок", rec: "Квитанція", hi: (n: string) => `Вітаємо${n ? ", " + n : ""}!`, intro: (k: string) => `Дякуємо, що користуєтеся RAZOM. ${k} у PDF – у вкладенні.`, open2: (k: string) => `Дякуємо, що користуєтеся RAZOM. ${k} відкривається кнопкою нижче, там можна зберегти PDF.`, neutral: "Послуги перекладача", no: "Номер", date: "Дата", tr: "Перекладач", svc: "Послуга", more: (n: number) => `і ще ${n}`, sum: "Сума", st: "Оплата", paid: "Оплачено", open: "Не оплачено", due: (d: string) => `Не оплачено, сплатити до ${d}`,
    btn: "Відкрити в застосунку", btnHint: "Посилання відкриває лише цей документ. Передавайте його тільки тим, кому можна його бачити.", your: "Ваш перекладач", prof: "Профіль у RAZOM", help: "Є запитання? Напишіть нам:", auto: "Автоматичне повідомлення · Будь ласка, не відповідайте на цей лист" },
  ru: { subj: (k: string, n: string) => `${k} ${n} · RAZOM`, inv: "Счёт", rec: "Квитанция", hi: (n: string) => `Здравствуйте${n ? ", " + n : ""}!`, intro: (k: string) => `Спасибо, что пользуетесь RAZOM. ${k} в PDF – во вложении.`, open2: (k: string) => `Спасибо, что пользуетесь RAZOM. ${k} открывается кнопкой ниже, там можно сохранить PDF.`, neutral: "Услуги переводчика", no: "Номер", date: "Дата", tr: "Переводчик", svc: "Услуга", more: (n: number) => `и ещё ${n}`, sum: "Сумма", st: "Оплата", paid: "Оплачено", open: "Не оплачено", due: (d: string) => `Не оплачено, оплатить до ${d}`,
    btn: "Открыть в приложении", btnHint: "Ссылка открывает только этот документ. Передавайте её только тем, кому можно его видеть.", your: "Ваш переводчик", prof: "Профиль в RAZOM", help: "Есть вопросы? Напишите нам:", auto: "Автоматическое сообщение · Пожалуйста, не отвечайте на это письмо" },
};
const LEGAL = { de: ["Impressum", "AGB", "Datenschutz"], uk: ["Impressum (контакти)", "AGB (умови)", "Datenschutz (захист даних)"], ru: ["Impressum (контакты)", "AGB (условия)", "Datenschutz (защита данных)"] };
const esc = (s: unknown) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
const one = (s: unknown, n = 160) => String(s ?? "").replace(/[\s\u0000-\u001f]+/g, " ").trim().slice(0, n);
export const SUPPORT_MAIL = "info@razomhilfe.de";

// Datenschutz Nr. 7: Gesundheitsangaben gehen nicht per E-Mail hinaus. Klingt eine Position danach („Begleitung zum Arzt“), nennt die E-Mail
// nur „Dolmetschleistung“ und hat keinen Anhang; das PDF öffnet der Link.
const HEALTH = /arzt|ärzt|klinik|krankenh|krankenk|therap|medizin|praxis|psych|patient|diagnos|pflege|schwanger|hebamme|\breha|behinder|hospital|лікар|врач|больниц|клини|клінік|медиц|терап|псих|беремен|вагітн/i;
export const healthHint = (r: Receipt) => r.rows.some((w) => HEALTH.test(w.name + " " + w.sub)) || HEALTH.test(r.ref);

export function receiptMail(r: Receipt, lang: MailLang, x: MailExtra): { subject: string; html: string; text: string } {
  const t = T[lang] ?? T.de, kind = r.kind === "receipt" || (r.atIssue && r.cash) ? t.rec : t.inv, first = r.rows.filter((w) => w.amount > 0), health = healthHint(r), svc = health ? t.neutral : one(first[0]?.name, 90) + (first.length > 1 ? ` ${t.more(first.length - 1)}` : "");
  const status = r.paid ? `${t.paid}${r.paidOn ? " · " + day(r.paidOn) : ""}` : r.due ? t.due(day(r.due)) : t.open, name = one(r.buyer, 80), tr = one(x.translator || r.seller, 90), city = one(x.city, 60);
  const rows: [string, string][] = [[t.no, r.number], [t.date, day(r.service || r.date)], [t.tr, tr], [t.svc, svc], [t.sum, eur(r.total)], [t.st, status]], legal = ["impressum", "agb", "datenschutz"].map((k, i) => [LEGAL[lang][i], `${APP_BASE_URL}?legal=${k}`]);
  const host = APP_BASE_URL.replace(/^https:\/\/|\/$/g, ""), font = "font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Arial,sans-serif;";
  const row = ([k, v]: [string, string], i: number) => `<tr><td class="m" style="padding:10px 12px 10px 0;color:#5B6B78;font-size:14px;line-height:20px;vertical-align:top;${i ? "border-top:1px solid #E3EAEE;" : ""}">${esc(k)}</td><td class="t" align="right" style="padding:10px 0;color:#14212B;font-size:${k === t.sum ? "18px;font-weight:700" : "15px;font-weight:600"};line-height:20px;text-align:right;vertical-align:top;word-break:break-word;overflow-wrap:anywhere;${i ? "border-top:1px solid #E3EAEE;" : ""}">${k === t.st ? `<span class="${r.paid ? "ok" : "due"}" style="color:${r.paid ? "#0B6E4F" : "#9A4B00"}">${esc(v)}</span>` : esc(v)}</td></tr>`;
  const html = `<!DOCTYPE html>
<html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light dark"><meta name="supported-color-schemes" content="light dark"><meta name="format-detection" content="telephone=no,date=no,address=no,email=no"><title>${esc(t.subj(kind, r.number))}</title>
<style>:root{color-scheme:light dark;supported-color-schemes:light dark}body{margin:0;padding:0;-webkit-text-size-adjust:100%}a{text-decoration:none}
@media (max-width:480px){.pad{padding-left:20px!important;padding-right:20px!important}.out{padding:12px 8px!important}}
@media (prefers-color-scheme:dark){.bg{background:#0E171D!important}.card{background:#17242C!important}.box{background:#1E2E38!important}.t,.h{color:#F1F6F8!important}.m{color:#A9BAC5!important}.box td{border-color:#2F434F!important}.lnk{color:#6FD3CF!important}.ok{color:#6FDDB0!important}.due{color:#FFC078!important}}</style></head>
<body class="bg" style="margin:0;padding:0;background:#EEF3F5;${font}">
<div style="display:none;max-height:0;overflow:hidden;opacity:0">${esc(`${kind} ${r.number} · ${eur(r.total)} · ${status}`)}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" class="bg" style="background:#EEF3F5"><tr><td align="center" class="out" style="padding:24px 12px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" class="card" style="max-width:560px;background:#FFFFFF;border-radius:16px;overflow:hidden;${font}">
<tr><td class="pad" style="background:#0B6E6E;padding:20px 32px;color:#FFFFFF;font-size:22px;line-height:28px;font-weight:800;letter-spacing:3px">RAZOM</td></tr>
<tr><td class="pad" style="padding:28px 32px 8px"><h1 class="h" style="margin:0 0 8px;font-size:21px;line-height:28px;color:#14212B;overflow-wrap:anywhere">${esc(t.hi(name))}</h1><p class="t" style="margin:0;font-size:16px;line-height:24px;color:#14212B">${esc((health ? t.open2 : t.intro)(kind))}</p></td></tr>
<tr><td class="pad" style="padding:16px 32px"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" class="box" style="background:#F5F8F9;border-radius:12px"><tr><td style="padding:6px 16px"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">${rows.filter((q) => q[1]).map(row).join("")}</table></td></tr></table></td></tr>
<tr><td class="pad" align="center" style="padding:8px 32px 8px"><a href="${esc(x.link)}" style="display:block;background:#0B6E6E;color:#FFFFFF;border-radius:12px;padding:15px 20px;font-size:17px;line-height:22px;font-weight:700;text-align:center;text-decoration:none">${esc(t.btn)}</a><p class="m" style="margin:10px 0 0;font-size:13px;line-height:18px;color:#5B6B78">${esc(t.btnHint)}</p></td></tr>
<tr><td class="pad" style="padding:16px 32px 24px"><p class="m" style="margin:0 0 4px;font-size:13px;line-height:18px;color:#5B6B78">${esc(t.your)}</p><p class="t" style="margin:0;font-size:16px;line-height:23px;font-weight:700;color:#14212B;overflow-wrap:anywhere">${esc(tr)}${city ? `<span class="m" style="font-weight:400;color:#5B6B78"> · ${esc(city)}</span>` : ""}</p>${x.profile ? `<p style="margin:4px 0 0;font-size:15px;line-height:22px"><a class="lnk" href="${esc(x.profile)}" style="color:#0B6E6E;text-decoration:underline">${esc(t.prof)}</a></p>` : ""}</td></tr>
</table>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:560px;${font}"><tr><td class="m pad" align="center" style="padding:20px 32px;font-size:13px;line-height:20px;color:#5B6B78">
<b>RAZOM</b> · <a class="lnk" href="${APP_BASE_URL}" style="color:#0B6E6E;text-decoration:underline">${host}</a><br>${esc(t.help)} <a class="lnk" href="mailto:${SUPPORT_MAIL}" style="color:#0B6E6E;text-decoration:underline">${SUPPORT_MAIL}</a><br>
${legal.map(([k, u]) => `<a class="lnk" href="${u}" style="color:#0B6E6E;text-decoration:underline;white-space:nowrap">${esc(k)}</a>`).join(" · ")}<br><span style="display:inline-block;padding-top:8px">${esc(t.auto)}</span></td></tr></table>
</td></tr></table></body></html>`;
  const text = [t.hi(name), "", (health ? t.open2 : t.intro)(kind), "", ...rows.filter((q) => q[1]).map(([k, v]) => `${k}: ${v}`), "", `${t.btn}: ${x.link}`, t.btnHint, "", `${t.your}: ${tr}${city ? ", " + city : ""}`, ...(x.profile ? [`${t.prof}: ${x.profile}`] : []), "", "--", `RAZOM · ${APP_BASE_URL}`, `${t.help} ${SUPPORT_MAIL}`, ...legal.map(([k, u]) => `${k}: ${u}`), "", t.auto].join("\n");
  return { subject: t.subj(kind, r.number), html, text };
}
// Antwort von Resend → kurzer Grund, den die App erklärt (nie der rohe Text)
export function mailReason(status: number, body: string): string {
  const b = body.toLowerCase();
  if (status === 429) return "limit";
  if (/domain|testing emails|from address|`from`/.test(b)) return "domain";
  if (status === 401 || status === 403) return "key";
  if (status === 400 || status === 422) return "address";
  return "send";
}
