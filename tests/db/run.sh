#!/usr/bin/env bash
# RAZOM · Teil 82: Datenbank-Sicherheitstests (Pentest-Simulation) auf einer lokalen PostgreSQL-16-Instanz.
#   npm run test:db
# Legt einen Wegwerf-Cluster an (oder nutzt PG_URL), spielt stub.sql + ALLE Migrationen + seed.sql ein
# und führt security.test.sql, belege.test.sql (Teil 139) und guthaben.test.sql (Teil 145) aus. Jeder fehlgeschlagene Test bricht mit „FAIL …“ ab (Exit-Code 1).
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
for f in "$ROOT"/supabase/migrations/*.sql; do
  out=$("${P[@]}" -f "$f" 2>&1) || { echo "FAIL Migration $(basename "$f")"; echo "$out" | grep -v NOTICE | tail -5; exit 1; }
done
# Dateien ab Teil 138 führt Nik von Hand aus: zweimal hintereinander darf nichts kaputtgehen
for f in $(ls "$ROOT"/supabase/migrations/*.sql | sed -n '/teil138/,$p'); do
  out=$("${P[@]}" -f "$f" 2>&1) || { echo "FAIL zweiter Lauf $(basename "$f")"; echo "$out" | grep -v NOTICE | tail -5; exit 1; }
done
echo "✓ $(ls "$ROOT"/supabase/migrations/*.sql | wc -l) Migrationen eingespielt"
out=$("${P[@]}" -f "$DIR/seed.sql" 2>&1) || { echo "FAIL seed.sql"; echo "$out" | grep ERROR | head; exit 1; }
for f in security.test.sql belege.test.sql guthaben.test.sql; do
  "${P[@]}" -f "$DIR/$f" 2>&1 | sed -E "s/^psql:[^ ]+ (NOTICE|ERROR):  /\1 /; s/^NOTICE //" | grep -vE "^(SET|RESET|CREATE|GRANT|INSERT|UPDATE|DO|DELETE|\s*)$" || exit 1
done
