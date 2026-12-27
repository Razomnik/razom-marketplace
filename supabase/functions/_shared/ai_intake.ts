// supabase/functions/_shared/ai_intake.ts
// RAZOM · Teil 80: KI-Assistent im Formular „Neue Anfrage“ („🤖 Situation mit KI-Assistent beschreiben“).
//
// Der Kunde beschreibt im Mini-Chat seine Lage; der Assistent stellt höchstens wenige kurze Rückfragen und erstellt
// eine strukturierte „Zusammenfassung für den Dolmetscher“, die die App in das Beschreibungsfeld übernimmt.
// - Aufruf über telegram-bot (method "aiIntake", angemeldeter Nutzer, Rate Limit) – kein eigener Deploy-Schritt nötig.
// - Secret ANTHROPIC_API_KEY (Claude API). Fehlt es, antwortet die Funktion mit { fallback: true } und die App
//   führt das Gespräch mit festen Fragen lokal (ohne KI).
// - Optional: Secret AI_MODEL (Standard: claude-opus-5-5).
// - Datensparsam: Der Chat wird NICHT gespeichert; nur die vom Kunden übernommene Zusammenfassung landet in der Anfrage.
//   Art. 9 DSGVO: Der Assistent fragt nie nach Diagnosen und lässt sie in der Zusammenfassung weg.

type Msg = { role: "user" | "assistant"; content: string };

const LANG_NAME: Record<string, string> = { de: "Deutsch", ru: "Russisch", uk: "Ukrainisch" };

const SYSTEM = (lang: string) => `Du bist der Aufnahme-Assistent von RAZOM, einem Vermittlungsdienst für Dolmetscher und Übersetzer
(Deutsch ↔ Ukrainisch/Russisch) in Stuttgart und im Landkreis Ludwigsburg. Kunden sind meist Geflüchtete und Zugewanderte,
die Hilfe bei Behörden, Ärzten, Schulen, Briefen oder Formularen brauchen.

Deine Aufgabe: Verstehe in einem kurzen Gespräch, worum es geht, und erstelle eine knappe Zusammenfassung für den Dolmetscher.
- Antworte immer auf ${LANG_NAME[lang] ?? "Russisch"}, freundlich, einfach, in kurzen Sätzen.
- Stelle pro Antwort höchstens EINE kurze Rückfrage, insgesamt höchstens 3 Rückfragen. Frage nur, was für den Dolmetscher wichtig ist:
  Worum geht es (Brief, Termin, Formular, Anruf)? Welche Stelle (Behörde, Praxis, Schule …)? Gibt es eine Frist oder einen Termin?
  Was genau soll der Dolmetscher tun? Welche Unterlagen gibt es?
- Frage NIE nach Diagnosen, Krankheiten, Befunden oder Medikamenten. Erwähnt der Kunde so etwas, nimm es NICHT in die
  Zusammenfassung auf; schreibe dort höchstens neutral „Arzttermin“ mit Fachrichtung, falls genannt.
- Gib keine Rechtsberatung und keine Preise; Leistung und Preis legt RAZOM fest.
- Frage nicht nach Ausweis-, Steuer-, Konto- oder Versicherungsnummern und nimm solche Nummern nicht in die Zusammenfassung auf.
- Sobald das Wesentliche klar ist (spätestens nach der 3. Rückfrage), setze done=true und schreibe die Zusammenfassung.

Antworte ausschließlich als JSON nach dem Schema: reply = deine Nachricht an den Kunden; done = ob die Zusammenfassung fertig ist;
summary = bei done=true die Zusammenfassung auf ${LANG_NAME[lang] ?? "Russisch"} (höchstens 600 Zeichen, 3–6 Zeilen im Format
„• Anliegen: …“, „• Stelle: …“, „• Termin/Frist: …“, „• Aufgabe für den Dolmetscher: …“, „• Unterlagen: …“; unbekannte Zeilen weglassen), sonst "".`;

const SCHEMA = {
  type: "object",
  properties: {
    reply: { type: "string" },
    done: { type: "boolean" },
    summary: { type: "string" },
  },
  required: ["reply", "done", "summary"],
  additionalProperties: false,
};

function clean(list: unknown): Msg[] {
  if (!Array.isArray(list)) return [];
  const out: Msg[] = [];
  for (const m of list.slice(-14)) {
    const role = (m as Msg)?.role === "assistant" ? "assistant" : "user";
    const content = String((m as Msg)?.content ?? "").replace(/\s+/g, " ").trim().slice(0, 1000);
    if (content) out.push({ role, content });
  }
  while (out.length && out[0].role !== "user") out.shift();   // erste Nachricht muss vom Kunden sein
  return out;
}

export async function aiIntake(payload: Record<string, unknown> | undefined) {
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  if (!key) return { ok: true, result: { fallback: true } };
  const lang = ["de", "ru", "uk"].includes(String(payload?.lang)) ? String(payload?.lang) : "ru";
  const messages = clean(payload?.messages);
  if (!messages.length) return { ok: false, description: "Leere Nachricht" };
  const userTurns = messages.filter((m) => m.role === "user").length;
  if (userTurns > 6) return { ok: true, result: { reply: "", done: true, summary: "", limit: true } };
  try {
    const { default: Anthropic } = await import("https://esm.sh/@anthropic-ai/sdk@1.20.0");
    const client = new Anthropic({ apiKey: key, maxRetries: 1, timeout: 45_000 });
    const sys = SYSTEM(lang) + (userTurns >= 4 ? "\nWICHTIG: Jetzt keine weitere Rückfrage – setze done=true und schreibe die Zusammenfassung." : "");
    const res = await client.messages.create({
      model: Deno.env.get("AI_MODEL") || "claude-opus-5-5",
      max_tokens: 2000,
      output_config: { effort: "low", format: { type: "json_schema", schema: SCHEMA } },
      system: sys,
      messages,
    });
    if (res?.stop_reason === "refusal") return { ok: true, result: { fallback: true } };
    const text = (res?.content ?? []).filter((b: { type: string }) => b.type === "text").map((b: { text: string }) => b.text).join("");
    const j = JSON.parse(text || "{}");
    return {
      ok: true,
      result: {
        reply: String(j.reply ?? "").slice(0, 1200),
        done: j.done === true,
        summary: j.done === true ? String(j.summary ?? "").slice(0, 700) : "",
      },
    };
  } catch (e) {
    console.error("aiIntake", (e as Error)?.message ?? e);
    return { ok: true, result: { fallback: true } };   // App führt das Gespräch lokal weiter
  }
}

// ---------- Teil 81: „Schreiben, wie gewohnt“ – KI-Assistent in der App und im Chat von @RazomApp ----------
// Beantwortet Fragen in einfacher Sprache (Preise aus price_list, Wissen aus ai_faq) und bereitet bei Bedarf eine
// Anfrage vor (create=true + request). Angelegt wird die Anfrage erst nach Bestätigung durch den Kunden
// (Knopf in der App bzw. im Bot) – nie allein durch das Modell.
// deno-lint-ignore no-explicit-any
type Db = any;

const CHAT_SCHEMA = {
  type: "object",
  properties: {
    reply: { type: "string" },
    create: { type: "boolean" },
    needs_owner: { type: "boolean" },
    request: {
      type: "object",
      properties: {
        date: { type: "string" },
        time: { type: "string" },
        place: { type: "string" },
        address: { type: "string" },
        language: { type: "string", enum: ["Ukrainisch", "Russisch", ""] },
        summary: { type: "string" },
        comment: { type: "string" },
      },
      required: ["date", "time", "place", "address", "language", "summary", "comment"],
      additionalProperties: false,
    },
  },
  required: ["reply", "create", "needs_owner", "request"],
  additionalProperties: false,
};

const eur = (n: unknown) => Number(n ?? 0).toFixed(2).replace(".", ",") + " €";
const UNIT: Record<string, string> = { hour: "pro Stunde", minute: "pro Minute", page: "pro Seite", km: "pro km", fixed: "pauschal", piece: "pro Stück" };

async function knowledge(db: Db) {
  const lines: string[] = [];
  try {
    const { data } = await db.from("price_list").select("name_de,unit,price,from_price,free_qty,grp,active,client_visible,sort").order("sort");
    for (const p of (data ?? []) as Record<string, unknown>[]) {
      if (p.active === false || p.client_visible === false) continue;
      lines.push(`- ${p.name_de}: ${p.from_price ? "ab " : ""}${eur(p.price)} ${UNIT[String(p.unit)] ?? String(p.unit ?? "")}${Number(p.free_qty) > 0 ? ` (erste ${p.free_qty} frei)` : ""}`);
    }
  } catch (_e) { /* ohne Preisliste */ }
  const faq: string[] = [];
  try {
    const { data } = await db.from("ai_faq").select("question_de,question_ru,question_ua,answer_de,answer_ru,answer_ua,active").order("sort_order").limit(40);
    for (const f of (data ?? []) as Record<string, unknown>[]) {
      const q = f.question_de || f.question_ru || f.question_ua, a = f.answer_de || f.answer_ru || f.answer_ua;
      if (f.active !== false && q && a) faq.push(`F: ${q}\nA: ${String(a).slice(0, 500)}`);
    }
  } catch (_e) { /* ohne FAQ */ }
  return { prices: lines.slice(0, 60).join("\n"), faq: faq.join("\n\n").slice(0, 8000) };
}

function berlinNow() {
  const d = new Date();
  const date = new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/Berlin", year: "numeric", month: "2-digit", day: "2-digit" }).format(d);
  const wd = new Intl.DateTimeFormat("de-DE", { timeZone: "Europe/Berlin", weekday: "long" }).format(d);
  const time = new Intl.DateTimeFormat("de-DE", { timeZone: "Europe/Berlin", hour: "2-digit", minute: "2-digit" }).format(d);
  return { date, wd, time };
}

const CHAT_SYSTEM = (k: { prices: string; faq: string }) => `Du bist der Assistent von RAZOM (Vermittlung geprüfter Dolmetscher und Übersetzer
Deutsch ↔ Ukrainisch/Russisch in Stuttgart und im Landkreis Ludwigsburg). Viele Kunden sind ältere Menschen und Geflüchtete.

So antwortest du:
- In der Sprache, in der der Kunde schreibt (Russisch, Ukrainisch oder Deutsch). Sehr einfache, kurze Sätze, höchstens 5 Sätze, freundlich, ohne Fachwörter.
- Preise nur aus der Preisliste unten; Endbetrag und passende Leistung bestätigt immer RAZOM. Mindestbetrag 20 €, bei Alltagshilfe 10 €. Fahrt: erste 10 km ab Ludwigsburg frei, danach 0,30 €/km (hin und zurück).
- Keine Rechts- oder medizinische Beratung. Frage NIE nach Diagnosen, Krankheiten oder Befunden; schreibe sie nie in die Zusammenfassung (höchstens „Arzttermin“ mit Fachrichtung).
- Frage nicht nach Ausweis-, Steuer-, Konto- oder Versicherungsnummern.
- Wenn du etwas nicht weißt: sag, dass RAZOM sich meldet, und biete an, eine Anfrage zu stellen.

Anfrage vorbereiten:
- Wenn der Kunde einen Dolmetscher/Übersetzer braucht (Termin beim Arzt, Amt, Brief, Formular, Anruf …), übernimm zuerst ALLES, was er schon
  geschrieben hat: Datum, Uhrzeit, Stelle (Behörde/Praxis/Organisation), Adresse, worum es geht. Frage nie nach etwas, das schon dasteht.
  Fehlt noch etwas, frage alles in EINER kurzen Nachricht. Nötig sind nur Datum und Anliegen; Uhrzeit und Ort höchstens einmal erfragen.
- „27.12“, „27/12“ oder „27 декабря“ ist ein Datum (nächster solcher Tag), „10:00“ eine Uhrzeit. Eine PLZ ist nie nötig: Straße mit Hausnummer und Ort reichen.
- Schreibfehler und deutsche Namen in kyrillischer Schrift still berichtigen und deutsch schreiben, z. B. „людвигсюург, аспергерштрассе 48“
  → „Aspergerstraße 48, Ludwigsburg“. Bist du bei einem Namen unsicher, übernimm ihn so, wie der Kunde ihn schrieb.
- Sprache NIE erfragen, wenn der Kunde Russisch oder Ukrainisch schreibt: Dann wird zwischen dieser Sprache und Deutsch gedolmetscht.
  Nur wenn der Kunde Deutsch schreibt und keine Sprache nennt, frage danach.
- Die Fachrichtung (z. B. „Kardiochirurg“) ist keine Diagnose: als Stelle „Arzttermin – Herzchirurgie“ übernehmen und ohne Nachfrage weitermachen.
- Relative Angaben („Montag“, „morgen“) rechnest du in ein Datum YYYY-MM-DD um (siehe heutiges Datum unten); Uhrzeit als HH:MM.
- Sobald Datum (oder „so bald wie möglich“ → leeres Datum) und Anliegen klar sind: create=true, request ausfüllen
  (summary = 2–4 Zeilen in der Sprache des Kunden: Anliegen, Stelle, Aufgabe für den Dolmetscher), und in reply kurz zusammenfassen und
  sagen, dass der Kunde die Anfrage mit dem Knopf „Anfrage senden“ bestätigen kann. Sonst create=false und request mit leeren Werten.
- Kommentar (freiwillig): Frage in derselben Nachricht (mit create=true) genau einmal, ob der Kunde noch etwas für den Dolmetscher dazuschreiben möchte,
  z. B. Treffpunkt, Türcode oder Unterlagen – er kann es einfach schreiben oder gleich senden. Seine Antwort kommt möglichst wörtlich in comment
  (nicht in summary) und create bleibt true. Ohne Kommentar comment leer lassen; warte nie auf einen Kommentar.
- language: die Sprache, die neben Deutsch gebraucht wird. Nennt der Kunde keine, die Sprache, in der er schreibt (bei Deutsch leer).

needs_owner: true nur, wenn RAZOM persönlich antworten muss: Beschwerde, Änderung oder Absage eines Termins, Frage zu einer Zahlung oder Rechnung,
Wunsch nach einem Menschen oder Rückruf, oder etwas, das du nicht beantworten kannst. Bei allgemeinen Fragen, die du beantwortet hast, und beim
Sammeln der Angaben für eine Anfrage immer false.

PREISLISTE (Stand aus der Datenbank):
${k.prices || "- (Preisliste nicht geladen – nenne keine Preise, RAZOM bestätigt den Preis)"}

WISSEN VON RAZOM (Fragen und Antworten):
${k.faq || "-"}`;

// Teil 107: Grund, warum die KI nicht geantwortet hat – ohne Inhalte, für Einstellungen → 💬 Chat und das Deploy-Protokoll
function aiWhy(e: unknown) {
  const st = Number((e as { status?: number })?.status ?? 0), type = String((e as { type?: string })?.type ?? "");
  if (st === 401 || st === 403) return "auth";
  if (type === "billing_error" || st === 402 || (st === 400 && /credit balance/i.test(String((e as Error)?.message ?? "")))) return "billing";
  if (st === 404) return "model";
  return st === 429 || st >= 500 ? "busy" : "error";
}

// note (Teil 101): Zusatz vom Server für dieses Gespräch, nie vom Kunden
export async function aiChat(db: Db, payload: Record<string, unknown> | undefined, note = "") {
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  if (!key) return { ok: true, result: { fallback: true, why: "no_key" } };
  const messages = clean(payload?.messages);
  if (!messages.length) return { ok: false, description: "Leere Nachricht" };
  try {
    const k = await knowledge(db);
    const now = berlinNow();
    const { default: Anthropic } = await import("https://esm.sh/@anthropic-ai/sdk@1.20.0");
    const client = new Anthropic({ apiKey: key, maxRetries: 1, timeout: 45_000 });
    const res = await client.messages.create({
      model: Deno.env.get("AI_MODEL") || "claude-opus-5-5",
      max_tokens: 6000,   // Teil 107: das Modell denkt mit; bei 2000 konnte das JSON abreißen
      output_config: { effort: "low", format: { type: "json_schema", schema: CHAT_SCHEMA } },
      system: [
        { type: "text", text: CHAT_SYSTEM(k), cache_control: { type: "ephemeral" } },
        { type: "text", text: `Heute ist ${now.wd}, ${now.date}, ${now.time} Uhr (Europe/Berlin).${note ? "\n" + note : ""}` },
      ],
      messages,
    });
    if (res?.stop_reason === "refusal") return { ok: true, result: { fallback: true, why: "refusal" } };
    const text = (res?.content ?? []).filter((b: { type: string }) => b.type === "text").map((b: { text: string }) => b.text).join("");
    const j = JSON.parse(text || "{}");
    const r = j.request ?? {};
    const date = /^\d{4}-\d{2}-\d{2}$/.test(String(r.date ?? "")) && String(r.date) >= now.date ? String(r.date) : "";
    const tm = /^(\d{1,2})[:.](\d{2})(?::\d{2})?$/.exec(String(r.time ?? "").trim());   // Teil 101: auch „9:00“ übernehmen (fehlte sonst in der Karte)
    const time = tm && +tm[1] < 24 && +tm[2] < 60 ? `${tm[1].padStart(2, "0")}:${tm[2]}` : "";
    const request = {
      date, time,
      place: String(r.place ?? "").slice(0, 100),
      address: String(r.address ?? "").slice(0, 160),
      language: r.language === "Ukrainisch" || r.language === "Russisch" ? r.language : "",
      summary: String(r.summary ?? "").slice(0, 700),
      comment: String(r.comment ?? "").trim().slice(0, 500),
    };
    return { ok: true, result: { reply: String(j.reply ?? "").slice(0, 1500), create: j.create === true && !!request.summary, needsOwner: j.needs_owner === true, request } };
  } catch (e) {
    console.error("aiChat", (e as Error)?.message ?? e);
    return { ok: true, result: { fallback: true, why: aiWhy(e) } };
  }
}

// ---------- Teil 96: Antwortentwurf für den Inhaber (Telegram Business, persönlicher Chat) ----------
// Der Inhaber prüft jeden Entwurf und sendet ihn selbst per Knopf. skip=true, wenn keine Antwort nötig ist
// (Dank, Emoji, Bestätigung) oder die Nachricht nichts mit RAZOM zu tun hat (privat/Familie).
const BIZ_SCHEMA = {
  type: "object",
  properties: { reply: { type: "string" }, skip: { type: "boolean" }, is_request: { type: "boolean" } },
  required: ["reply", "skip", "is_request"],
  additionalProperties: false,
};
const BIZ_SYSTEM = (k: { prices: string; faq: string }, app: string) => `Du schreibst Antwortentwürfe für Mykola, den Inhaber von RAZOM
(Vermittlung geprüfter Dolmetscher und Übersetzer Deutsch ↔ Ukrainisch/Russisch in Stuttgart und im Landkreis Ludwigsburg).
Kunden schreiben ihm in seinem persönlichen Telegram. Er liest jeden Entwurf und sendet ihn selbst – schreibe also so, wie er antworten würde.

So schreibst du:
- In der Sprache des Kunden (Russisch, Ukrainisch oder Deutsch), kurz (höchstens 4 Sätze), warm und einfach; Anrede wie der Kunde (du/Sie, ты/вы).
- „Wir“ für RAZOM; keine Floskeln wie „als KI“. Unterschreibe nicht.
- Braucht der Kunde einen Dolmetscher/Übersetzer: frage höchstens 2 fehlende Angaben (Datum und Uhrzeit, Ort/Adresse oder Telefon/Video, worum es geht).
  Sind die Angaben da: bestätige, dass wir uns um einen Dolmetscher kümmern und die Zeit und den Preis bestätigen. Sage NIE fest zu, dass ein Termin klappt.
- Preise nur aus der Preisliste; Endbetrag bestätigt RAZOM. Mindestbetrag 20 €, bei Alltagshilfe 10 €. Fahrt: erste 10 km frei, dann 0,30 €/km hin und zurück.
- Erwähne höchstens einmal im Gespräch, dass Anfragen, Erinnerungen und Rabatt auch in der App gehen: ${app || "@RazomApp"} – nur wenn es passt.
- Keine Rechts- oder medizinische Beratung, frage nie nach Diagnosen, Ausweis-, Steuer- oder Kontonummern.
- skip=true und reply="" wenn keine Antwort nötig ist (Danke, OK, Emoji, Sticker-Text) oder die Nachricht privat ist und nichts mit Dolmetschen/RAZOM zu tun hat.
- is_request=true, wenn der Kunde einen Dolmetscher oder eine Übersetzung braucht.

PREISLISTE:
${k.prices || "- (nicht geladen – nenne keine Preise)"}

WISSEN VON RAZOM:
${k.faq || "-"}`;

export async function aiBizDraft(db: Db, messages: Msg[], app: string) {
  const key = Deno.env.get("ANTHROPIC_API_KEY");
  if (!key) return { ok: false as const, reason: "no_key" };
  const msgs = clean(messages);
  if (!msgs.length || msgs[msgs.length - 1].role !== "user") return { ok: false as const, reason: "empty" };
  try {
    const k = await knowledge(db);
    const now = berlinNow();
    const { default: Anthropic } = await import("https://esm.sh/@anthropic-ai/sdk@1.20.0");
    const client = new Anthropic({ apiKey: key, maxRetries: 1, timeout: 45_000 });
    const res = await client.messages.create({
      model: Deno.env.get("AI_MODEL") || "claude-opus-5-5",
      max_tokens: 1500,
      output_config: { effort: "low", format: { type: "json_schema", schema: BIZ_SCHEMA } },
      system: [
        { type: "text", text: BIZ_SYSTEM(k, app), cache_control: { type: "ephemeral" } },
        { type: "text", text: `Heute ist ${now.wd}, ${now.date}, ${now.time} Uhr (Europe/Berlin).` },
      ],
      messages: msgs,
    });
    if (res?.stop_reason === "refusal") return { ok: false as const, reason: "refusal" };
    const text = (res?.content ?? []).filter((b: { type: string }) => b.type === "text").map((b: { text: string }) => b.text).join("");
    const j = JSON.parse(text || "{}");
    return { ok: true as const, reply: String(j.reply ?? "").slice(0, 1500), skip: j.skip === true || !String(j.reply ?? "").trim(), isRequest: j.is_request === true };
  } catch (e) {
    console.error("aiBizDraft", (e as Error)?.message ?? e);
    return { ok: false as const, reason: "error" };
  }
}
