#!/usr/bin/env bash
# Restore check for an encrypted backup made by scripts/db-backup.sh.
# Run LOCALLY (Mac with docker compose, or a cloud session with local Postgres) -
# never in CI: the age private key must not leave the password manager.
#
#   AGE_IDENTITY_FILE=~/sheasy-backup.key \
#   RESTORE_DATABASE_URL=postgresql://sheasy:...@localhost:5432/postgres \
#   scripts/db-restore-check.sh <file.dump.age>
#
# Creates a scratch database, restores into it, prints table row counts,
# then drops the scratch database. The restored data stays on this machine only
# for the duration of the check; nothing is printed except table names and counts.
set -euo pipefail

IN="${1:?usage: db-restore-check.sh <file.dump.age>}"
: "${AGE_IDENTITY_FILE:?AGE_IDENTITY_FILE (age private key file) is required}"
: "${RESTORE_DATABASE_URL:?RESTORE_DATABASE_URL (admin connection to a LOCAL server) is required}"

SCRATCH="sheasy_restore_check_$(date +%s)"
cleanup() { psql -q "$RESTORE_DATABASE_URL" -c "DROP DATABASE IF EXISTS $SCRATCH" >/dev/null 2>&1 || true; }
trap cleanup EXIT

psql -q -v ON_ERROR_STOP=1 "$RESTORE_DATABASE_URL" -c "CREATE DATABASE $SCRATCH"
SCRATCH_URL="$(python3 -c 'import sys,urllib.parse as u; p=u.urlsplit(sys.argv[1]); print(u.urlunsplit(p._replace(path="/"+sys.argv[2])))' "$RESTORE_DATABASE_URL" "$SCRATCH")"

age --decrypt --identity "$AGE_IDENTITY_FILE" "$IN" \
  | pg_restore --no-owner --no-acl --exit-on-error --dbname="$SCRATCH_URL"

echo "restore ok into scratch DB. Row counts:"
psql -q -v ON_ERROR_STOP=1 "$SCRATCH_URL" -At -F ' ' <<'SQL'
SELECT format('%s.%s', table_schema, table_name),
       (xpath('/row/c/text()', query_to_xml(format('SELECT count(*) AS c FROM %I.%I', table_schema, table_name), false, true, '')))[1]::text
FROM information_schema.tables
WHERE table_type = 'BASE TABLE' AND table_schema NOT IN ('pg_catalog', 'information_schema')
ORDER BY 1;
SQL
