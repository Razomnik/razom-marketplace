// RAZOM · Teil 215: Bot-Nachrichten in drei Sprachen – jede Fassung vorhanden, keine fremde Sprache darin.
import test from "node:test";
import assert from "node:assert/strict";
import * as M from "../../supabase/functions/_shared/bot_i18n.ts";
const RU = /[ыэъё]/i, UK = /[іїєґ]/i, CYR = /[а-яёіїєґ]/i, all = [];
const put = (n, x) => all.push([n, x]), G = (n, o) => Object.entries(o).forEach(([k, v]) => put(`${n}.${k}`, v));
for (const k of ["DIRECT", "URGENT", "URGENT_FOOT", "ADDR_SUBJ", "ADDR_LINK"]) put(k, M[k]);
G("BTN", M.BTN); G("SUBJ", M.SUBJ); G("TAKE", M.TAKE); G("FB", Object.fromEntries(Object.entries(M.FB).filter(([, v]) => typeof v !== "function"))); put("FB.ask", M.FB.ask("01.01.2027"));
for (const a of [true, false]) for (const b of [true, false]) put("priceYes", M.priceYes("50 €", a, b));
put("priceNo", M.priceNo("50 €", "")); put("priceNo2", M.priceNo("50 €", "40 €")); put("phoneAsk", M.phoneAsk("+49"));
for (const f of ["phone", "birth_date", "full_name"]) for (const ok of [true, false]) put("change " + f, M.changeText(f, "X", ok));
for (const n of ["", "Max"]) { put("birthday", M.birthday(n, "10 €", "01.02.2027", "20 €")); put("gift", M.giftText(n, "10 €", "01.02.2027", "20 €")); put("coupon", M.couponText(n, "A", "10 €", "", true)); put("coupon2", M.couponText(n, "A", "10 %", "x", false)); for (const k of [1, 2, 5]) put("abo", M.aboText(n, k, "5 €")); for (const k of ["rechnung", "quittung", "zahlung", "?"]) { put("doc", M.docReady(k, n, true)); put("doc2", M.docReady(k, n, false)); put("docNo", M.docNo(k)); } }
for (const place of ["behoerde", "bank", "arzt"]) for (const fmt of ["phone", "site"]) for (const rate of ["30€", "40€/час"]) put("order", Object.fromEntries(["de", "uk", "ru"].map((L) => [L, M.personOrder(L, { when: "", place, city: "Ludwigsburg", lang: "Russisch", fmt, rate, contact: "@x" })])));
put("addr", M.addrText("01.01.2027")); put("bill", M.billText("RE-1", "50 €", "01.01.2027"));
for (const h of [1, 5, 40]) { put("subj", M.remindSubj(h)); for (const client of [true, false]) for (const remote of ["", "video", "phone"]) put("remind", M.remindText(h, { day: "01.01.2027", time: "10:00", lang: "Russisch", addr: "Ludwigsburg", remote, other: "Max", client })); }
for (const event of ["price", "confirmed", "passed", "cancelled"]) for (const kind of ["beratung", "termin", "anfrage", "unklar"]) for (const reason of ["Kein Dolmetscher verfügbar", "Termin passt nicht", "Doppelte Anfrage", "Kunde hat abgesagt", "Termin entfällt", "Sonstiges", "Dolmetscher kann nicht"]) put("state " + event, Object.fromEntries(["de", "uk", "ru"].map((L) => [L, M.stateText(L, { event, kind, when: "01.01.2027", where: "Ludwigsburg", svc: "", total: "50 €", needAddr: true, reason, reasonNote: "", note: "" })])));
test("jeder Text auf DE, UK und RU, ohne fremde Sprache", () => {
  for (const [n, x] of all) {
    for (const l of ["de", "uk", "ru"]) assert.ok(x[l] && !/undefined|NaN/.test(x[l]), `${n} ${l}: ${x[l]}`);
    assert.ok(!CYR.test(x.de), `${n} de: ${x.de}`); assert.ok(!RU.test(x.uk), `${n} uk: ${x.uk}`); assert.ok(!UK.test(x.ru), `${n} ru: ${x.ru}`);
  }
});
test("Sprache des Kontos: nur diese Fassung, unbekannt = alle drei", () => {
  assert.deepEqual(["ua", "uk", "ru", "de", "", null, "fr"].map(M.langOfLocale), ["uk", "uk", "ru", "de", null, null, null]);
  assert.equal(M.say3("uk", M.DIRECT), M.DIRECT.uk); assert.equal(M.say3(null, M.DIRECT).split("\n\n").length, 3);
  assert.equal(M.btn3(null, M.BTN.order), "📱 Открыть заявку / Anfrage öffnen"); assert.equal(M.btn3("de", M.BTN.order), "📱 Anfrage öffnen");
});
