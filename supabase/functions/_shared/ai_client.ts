// supabase/functions/_shared/ai_client.ts
// RAZOM · Teil 159: gemeinsamer Zugang zur KI für alle Aufgaben (Einrichtung Teil 148, Anfrage Teil 159, …).
//
// Anbieter: Mistral (Frankreich), EU-Endpunkt: die Verarbeitung bleibt in der EU/EFTA (10 % Aufpreis auf den Listenpreis).
// Der AVV ist Teil des Vertrags; das Training mit Eingaben schaltet Nik im Mistral-Konto unter Admin → Privacy ab.
//   MISTRAL_API_KEY   Schlüssel aus einem bezahlten Konto. Fehlt er, ist aiConfig() = null: es wird nichts gefragt.
//   AI_SETUP_MODEL    optional; das Modell muss Bilder und JSON-Schema können. Standard: Mistral Small 4, feste Fassung
// Schalter, Einwilligung und Limits je Aufgabe: Tabelle ai_tasks, Funktionen razom_ai_gate / razom_ai_take (nur service_role).
const AI_URL = "https://api.eu.mistral.ai/v1/chat/completions";
export type AiConfig = { key: string; model: string };
export function aiConfig(env: (k: string) => string | undefined): AiConfig | null {
  const key = (env("MISTRAL_API_KEY") ?? "").trim();
  return key ? { key, model: (env("AI_SETUP_MODEL") ?? "").trim() || "mistral-small-2603" } : null;
}

export type AiWhy = "auth" | "billing" | "model" | "busy" | "error";
export type AiAnswer = { ok: true; raw: unknown; why?: undefined } | { ok: false; raw?: undefined; why: AiWhy };
export const whyOf = (st: number): AiWhy => (st === 401 || st === 403 ? "auth" : st === 402 ? "billing" : st === 404 ? "model" : st === 429 || st >= 500 ? "busy" : "error");

/** tag = Name im Protokoll; user = Text oder Teile (Text, Bild). */
export type AiCall = { tag: string; name: string; schema: unknown; system: string; user: string | unknown[]; maxTokens: number; timeoutMs: number };

/** Eine Anfrage mit festem JSON-Schema. Protokolliert nur Status oder Fehlername, nie Inhalte. */
export async function askJson(cfg: AiConfig, c: AiCall): Promise<AiAnswer> {
  try {
    const res = await fetch(AI_URL, {
      method: "POST", headers: { "Content-Type": "application/json", Authorization: "Bearer " + cfg.key }, signal: AbortSignal.timeout(c.timeoutMs),
      body: JSON.stringify({
        model: cfg.model, max_tokens: c.maxTokens, temperature: 0.1,
        response_format: { type: "json_schema", json_schema: { name: c.name, strict: true, schema: c.schema } },
        messages: [{ role: "system", content: c.system }, { role: "user", content: c.user }],
      }),
    });
    if (!res.ok) { console.error(c.tag + ": Mistral antwortet", res.status); return { ok: false, why: whyOf(res.status) }; }   // ohne Antworttext: könnte Eingaben enthalten
    const x = (await res.json())?.choices?.[0];
    if (x?.finish_reason !== "stop" || typeof x?.message?.content !== "string") return { ok: false, why: "error" };
    return { ok: true, raw: JSON.parse(x.message.content) };
  } catch (e) {
    const name = String((e as Error)?.name ?? "");
    console.error(c.tag + ":", name);
    return { ok: false, why: /Timeout|Abort|TypeError/.test(name) ? "busy" : "error" };   // TypeError = keine Verbindung
  }
}
