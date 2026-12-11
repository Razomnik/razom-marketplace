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
