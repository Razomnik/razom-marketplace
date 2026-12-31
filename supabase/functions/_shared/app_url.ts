// supabase/functions/_shared/app_url.ts
// RAZOM · Teil 174: Die App läuft unter app.razomhilfe.de. Die frühere GitHub-Pages-Adresse kann noch in Secrets
// (MINI_APP_URL, SITE_URL) oder in platform_settings stehen; hier wird sie auf die neue umgeschrieben, Pfad und Parameter bleiben.
// Teil 193: APP_BASE_URL ist die einzige Adresse für Links nach außen (in der App: gleiche Konstante in dolmetscherhub_standalone.html).
export const APP_BASE_URL = "https://app.razomhilfe.de/";
export const APP_URL = APP_BASE_URL;
const OLD = /^https:\/\/razomnik\.github\.io(?=[/?#]|$)(?:\/razom-marketplace(?=[/?#]|$))?\/?/i;

export function appUrl(u: unknown): string {
  return String(u ?? "").trim().replace(OLD, APP_URL);
}

// Teil 193: Rückkehr aus Stripe. Ohne SITE_URL und bei der Domain ohne App (razomhilfe.de, www) gilt die Adresse der App.
export function siteUrl(u: unknown): string {
  const s = appUrl(u);
  return !/^https:\/\/[^\s]+$/i.test(s) || /^https:\/\/(www\.)?razomhilfe\.de(?=[/?#]|$)/i.test(s) ? APP_BASE_URL : s;
}
