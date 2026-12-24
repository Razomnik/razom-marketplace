// RAZOM · Teil 118: Regeln für Änderungsanträge am Namen (ohne KI). "" = der Bot darf selbst bestätigen, sonst Grund für den Admin.
// Sicher ist nur eine Korrektur desselben Namens: Tippfehler, andere Umschrift, Ergänzung oder Reihenfolge.
const CYR: Record<string, string> = { а: "a", б: "b", в: "v", г: "h", ґ: "h", д: "d", е: "e", ё: "e", є: "ie", ж: "zh", з: "z", и: "i", і: "i", ї: "i", й: "i", к: "k", л: "l", м: "m", н: "n",
  о: "o", п: "p", р: "r", с: "s", т: "t", у: "u", ф: "f", х: "kh", ц: "ts", ч: "ch", ш: "sh", щ: "shch", ъ: "", ы: "i", ь: "", э: "e", ю: "iu", я: "ia" };
const JUNK = /^(test|tst|asdf|asd|qwe|qwert|admin|razom|name|vorname|nachname|kunde|user|xxx|abc|null|none)/;

/** Vergleichsform: Umschriften desselben Namens fallen zusammen (Olga/Olha, Yulia/Iuliia, Müller/Mueller) */
export function foldName(s: string): string {
  return [...s.toLowerCase()].map((c) => CYR[c] ?? c).join("")
    .replace(/ä/g, "ae").replace(/ö/g, "oe").replace(/ü/g, "ue").replace(/ß/g, "ss").normalize("NFD").replace(/[^a-z]/g, "")
    .replace(/sch/g, "sh").replace(/kh/g, "h").replace(/ph/g, "f").replace(/ck/g, "k").replace(/x/g, "ks").replace(/w/g, "v").replace(/g/g, "h").replace(/[yj]/g, "i")
    .replace(/i+(?=[aeou])/g, "").replace(/(.)\1+/g, "$1");
}
export function editDistance(a: string, b: string): number {
  let row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const next = [i];
    for (let j = 1; j <= b.length; j++) next[j] = Math.min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
    row = next;
  }
  return row[b.length];
}
const words = (s: string) => s.trim().split(/[\s-]+/).filter(Boolean);
function sameWord(a: string, b: string): boolean {
  const x = foldName(a), y = foldName(b), short = Math.min(x.length, y.length);
  if (!short) return false;
  if (x === y) return true;
  if (short >= 4 && (x.startsWith(y) || y.startsWith(x))) return true;             // abgeschnitten: Fedorins → Fedorinskyi
  return short >= 5 && editDistance(x, y) <= (short >= 8 ? 2 : 1);                  // Tippfehler; bei kurzen Namen (Dina/Nina) nie
}
export function nameVerdict(oldName: string, newName: string): string {
  const n = words(newName), o = words(oldName);
  if (!/^[A-Za-zÀ-ÖØ-öø-ÿĀ-žẞ' .-]+$/.test(newName)) return "имя не латинскими буквами";
  if (n.length < 2) return "нет имени или фамилии";
  if (n.length > 5 || n.some((w) => w.replace(/[^A-Za-zÀ-ž]/g, "").length < 2 || JUNK.test(w.toLowerCase()) || /(.)\1\1/i.test(w) || !/[aeiouyà-æè-ïò-öø-ý]/i.test(w))) return "похоже на тест или ненастоящее имя";
  const left = [...n];
  let hit = 0;
  for (const w of o) { const i = left.findIndex((x) => sameWord(w, x)); if (i >= 0) { left.splice(i, 1); hit++; } }
  if (o.length === 1 && hit === 1) return "";                                       // Nachname (oder Vorname) wird ergänzt
  if (hit >= 2 && (hit === o.length || hit === n.length)) return "";
  return hit ? "другая фамилия или другое имя" : "совсем другое имя";
}
