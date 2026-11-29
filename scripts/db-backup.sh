#!/usr/bin/env bash
# Encrypted logical backup of PostgreSQL (release-1 §8 rule 10, D-48).
#
#   DATABASE_URL=postgresql://... AGE_RECIPIENT=age1... scripts/db-backup.sh <out-file>
#
# pg_dump (custom format) is piped straight into `age`, so the unencrypted dump
# never touches disk. Only the PUBLIC age key (recipient) is needed here; the
# private key lives only in the password manager and is used for restore.
# Nothing sensitive is printed: no URL, no row data.
set -euo pipefail

OUT="${1:?usage: db-backup.sh <out-file.dump.age>}"
: "${DATABASE_URL:?DATABASE_URL is required}"
: "${AGE_RECIPIENT:?AGE_RECIPIENT (age public key) is required}"

command -v pg_dump >/dev/null || { echo "pg_dump not found" >&2; exit 1; }
command -v age >/dev/null || { echo "age not found" >&2; exit 1; }

PG_MAJOR="$(pg_dump --version | sed -E 's/.* ([0-9]+)(\.[0-9]+)*.*/\1/')"
if [ "$PG_MAJOR" -lt 16 ]; then
  echo "pg_dump $PG_MAJOR is older than the server (16); install postgresql-client-16+" >&2
  exit 1
fi

umask 077
pg_dump --format=custom --no-owner --no-acl --dbname="$DATABASE_URL" \
  | age --encrypt --recipient "$AGE_RECIPIENT" --output "$OUT"

SIZE="$(wc -c < "$OUT")"
# An empty DB still gives a few KB; anything tiny means the dump failed silently.
if [ "$SIZE" -lt 1024 ]; then
  echo "backup too small ($SIZE bytes) - treating as failure" >&2
  exit 1
fi
echo "backup ok: $(basename "$OUT"), $SIZE bytes (encrypted)"
