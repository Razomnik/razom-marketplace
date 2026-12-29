// supabase/functions/_shared/app_url.ts
// RAZOM · Teil 174: Die App läuft unter app.razomhilfe.de. Die frühere GitHub-Pages-Adresse kann noch in Secrets
// (MINI_APP_URL, SITE_URL) oder in platform_settings stehen; hier wird sie auf die neue umgeschrieben, Pfad und Parameter bleiben.
export const APP_URL = "https://app.razomhilfe.de/";
const OLD = /^https:\/\/razomnik\.github\.io(?=[/?#]|$)(?:\/razom-marketplace(?=[/?#]|$))?\/?/i;

export function appUrl(u: unknown): string {
  return String(u ?? "").trim().replace(OLD, APP_URL);
}
