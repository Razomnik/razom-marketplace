// supabase/functions/_shared/availability.ts
// RAZOM · Teil 133: Ist der Inhaber zu diesem Termin schon belegt? Fragt seine Google Tabelle über ein Apps-Script-Web-App
// (Secret GOOGLE_SHEET_CHECK_URL, Skript: docs/google-sheet-belegt.gs). Übertragen werden nur Datum und Uhrzeit, nie Kundendaten.
// Bewusst ohne esm.sh-Importe und ohne Deno.* auf oberster Ebene: wird auch von Node (tests/unit/) geladen.

/** frei / belegt = Antwort der Tabelle · unklar = keine brauchbare Antwort · aus = nicht eingerichtet oder ohne Datum */
export type Busy = "frei" | "belegt" | "unklar" | "aus";

/** Wirft nie: Bei einem Fehler der Tabelle darf keine Anfrage verloren gehen – dann entscheidet der Inhaber selbst. */
export async function sheetBusy(checkUrl: string | undefined, date: string, time: string, timeoutMs = 8000): Promise<Busy> {
  if (!checkUrl?.trim() || !/^\d{4}-\d{2}-\d{2}$/.test(date)) return "aus";
  try {
    const u = new URL(checkUrl.trim());
    if (u.protocol !== "https:") return "unklar";
    u.searchParams.set("date", date);
    if (/^\d{2}:\d{2}$/.test(time)) u.searchParams.set("time", time);
    const r = await fetch(u.toString(), { redirect: "follow", signal: AbortSignal.timeout(timeoutMs) });
    const j = await r.json();   // Anmeldeseite von Google (falsche Freigabe) ist kein JSON → unklar
    return j?.ok === true && typeof j.busy === "boolean" ? (j.busy ? "belegt" : "frei") : "unklar";
  } catch (e) {
    console.error("sheetBusy", (e as Error)?.name ?? "Fehler");   // ohne URL: sie enthält den Schlüssel
    return "unklar";
  }
}
