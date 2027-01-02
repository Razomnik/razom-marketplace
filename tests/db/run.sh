#!/usr/bin/env bash
# RAZOM · Teil 82: Datenbank-Sicherheitstests (Pentest-Simulation) auf einer lokalen PostgreSQL-16-Instanz.
#   npm run test:db
# Legt einen Wegwerf-Cluster an (oder nutzt PG_URL), spielt stub.sql + ALLE Migrationen + seed.sql ein
# und führt security.test.sql, belege.test.sql (Teil 139), guthaben.test.sql (Teil 145), kategorien.test.sql (Teil 147), ki_einrichtung.test.sql (Teil 148), boerse149.test.sql , zahlungen.test.sql (Teil 150), preis156.test.sql, textpruefung.test.sql (Teil 160), stufen.test.sql (Teil 163), seiten164.test.sql (Teil 164), tagesplan.test.sql (Teil 165) , promo166.test.sql (Teil 166), pruefung167.test.sql (Teil 167) und bewerbung168.test.sql (Teil 168), schritt169.test.sql (Teil 169) , hinweis170.test.sql (Teil 170), zustimmung192.test.sql (Teil 192), zeit195.test.sql (Teil 195), eine_rolle197.test.sql (Teil 197), etappen201.test.sql (Teil 201), finanzen202.test.sql (Teil 202), preise203.test.sql (Teil 203), daten204.test.sql (Teil 204), rueckgabe198.test.sql (Teil 198) und katalog178.test.sql (Teil 178), karte179.test.sql (Teil 179), sicherheit180.test.sql (Teil 180), code187.test.sql (Teil 187), eigene228.test.sql (Teil 228), loeschen229.test.sql (Teil 229) aus. Jeder fehlgeschlagene Test bricht mit „FAIL …“ ab (Exit-Code 1).
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"; ROOT="$DIR/../.."
PGBIN="${PGBIN:-$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -1)}"
if [ -z "${PG_URL:-}" ]; then
  [ -x "$PGBIN/initdb" ] || { echo "PostgreSQL nicht gefunden (PGBIN oder PG_URL setzen)"; exit 2; }
  TMP="$(mktemp -d)"; PORT="${PGPORT_TEST:-54399}"; RUNAS=()
  if [ "$(id -u)" = 0 ]; then chown postgres "$TMP"; RUNAS=(su postgres -c); fi
  run() { if [ ${#RUNAS[@]} -gt 0 ]; then "${RUNAS[@]}" "$*"; else bash -c "$*"; fi; }
  run "$PGBIN/initdb -D $TMP/data -A trust -U postgres" >/dev/null
  run "$PGBIN/pg_ctl -D $TMP/data -o '-p $PORT -k $TMP' -l $TMP/log -w start" >/dev/null
  trap 'run "$PGBIN/pg_ctl -D $TMP/data -m immediate stop" >/dev/null 2>&1; rm -rf "$TMP"' EXIT
  PG_URL="postgresql://postgres@/postgres?host=$TMP&port=$PORT"
fi
PSQL=(psql "$PG_URL" -q -v ON_ERROR_STOP=1 -X)
"${PSQL[@]}" -c "drop database if exists razom_test" -c "create database razom_test" >/dev/null 2>&1
DB="${PG_URL/\/postgres\?//razom_test?}"
P=(psql "$DB" -q -t -v ON_ERROR_STOP=1 -X)
"${P[@]}" -f "$DIR/stub.sql" >/dev/null 2>&1
# ab Teil 138 läuft jede Datei zweimal hintereinander: ein zweiter Lauf darf nichts kaputtmachen
for f in "$ROOT"/supabase/migrations/*.sql; do
  runs=1; [[ "$(basename "$f")" < "20261229020138" ]] || runs=2
  for n in $(seq $runs); do
    out=$("${P[@]}" -f "$f" 2>&1) || { echo "FAIL Migration $(basename "$f") (Lauf $n)"; echo "$out" | grep -v NOTICE | tail -5; exit 1; }
  done
done
echo "✓ $(ls "$ROOT"/supabase/migrations/*.sql | wc -l) Migrationen eingespielt"
out=$("${P[@]}" -f "$DIR/seed.sql" 2>&1) || { echo "FAIL seed.sql"; echo "$out" | grep ERROR | head; exit 1; }
for f in security.test.sql belege.test.sql guthaben.test.sql kategorien.test.sql ki_einrichtung.test.sql boerse149.test.sql zahlungen.test.sql preis156.test.sql textpruefung.test.sql stufen.test.sql seiten164.test.sql tagesplan.test.sql promo166.test.sql pruefung167.test.sql bewerbung168.test.sql schritt169.test.sql hinweis170.test.sql katalog178.test.sql karte179.test.sql geloescht174.test.sql aufgaben171.test.sql sicherheit180.test.sql anfrage181.test.sql vorlieben182.test.sql code187.test.sql beschwerden183.test.sql rettung184.test.sql modus189.test.sql zustimmung192.test.sql links193.test.sql zeit195.test.sql eine_rolle197.test.sql rueckgabe198.test.sql bewertungen199.test.sql etappen201.test.sql finanzen202.test.sql preise203.test.sql daten204.test.sql preise207.test.sql timer210.test.sql spalten212.test.sql auftrag213.test.sql nachweise212.test.sql neuigkeiten215.test.sql bonus216.test.sql loeschung217.test.sql support219.test.sql angebote221.test.sql leistungen223.test.sql kontakte222.test.sql provision227.test.sql eigene228.test.sql loeschen229.test.sql quittung230.test.sql; do
  "${P[@]}" -f "$DIR/$f" 2>&1 | sed -E "s/^psql:[^ ]+ (NOTICE|ERROR):  /\1 /; s/^NOTICE //" | grep -vE "^(SET|RESET|CREATE|GRANT|INSERT|UPDATE|DO|DELETE|\s*)$" || exit 1
done
