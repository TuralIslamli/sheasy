#!/usr/bin/env bash
# Start/stop PostgreSQL 16 + Redis 7 WITHOUT Docker (cloud Claude sessions where
# postgresql-16 and redis-server are installed as system packages).
# On a Mac with Docker use infra/docker-compose.dev.yml instead.
#
#   scripts/local-services.sh start    # start both, create role + DB from infra/.env
#   scripts/local-services.sh status
#   scripts/local-services.sh stop
#
# Reads POSTGRES_DB / POSTGRES_USER / POSTGRES_PASSWORD from infra/.env
# (falls back to infra/.env.example). Docs: docs/infra/local-dev.md
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/infra/.env"
[ -f "$ENV_FILE" ] || ENV_FILE="$ROOT/infra/.env.example"

# Read only the three variables we need; do not source the whole file.
read_var() { grep -E "^$1=" "$ENV_FILE" | tail -n1 | cut -d= -f2-; }
DB_NAME="$(read_var POSTGRES_DB)"
DB_USER="$(read_var POSTGRES_USER)"
DB_PASS="$(read_var POSTGRES_PASSWORD)"
PG_VERSION=16
PG_CLUSTER=main

need_root() {
  if [ "$(id -u)" -ne 0 ]; then echo "Run as root (or with sudo)." >&2; exit 1; fi
}

pg_start() {
  pg_ctlcluster "$PG_VERSION" "$PG_CLUSTER" start 2>/dev/null || true
  for _ in $(seq 1 20); do pg_isready -q -h localhost -p 5432 && break; sleep 0.5; done
  pg_isready -h localhost -p 5432
  # Idempotent role + database. Values are local-only placeholders from infra/.env.
  su postgres -c "psql -v ON_ERROR_STOP=1 -q -v u='$DB_USER' -v p='$DB_PASS'" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN', :'u')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'u') \gexec
ALTER ROLE :"u" WITH LOGIN PASSWORD :'p';
SQL
  if ! su postgres -c "psql -tAc \"SELECT 1 FROM pg_database WHERE datname='$DB_NAME'\"" | grep -q 1; then
    su postgres -c "createdb -O '$DB_USER' '$DB_NAME'"
  fi
  echo "postgres: ok ($DB_NAME, user $DB_USER, localhost:5432)"
}

redis_start() {
  if ! redis-cli -p 6379 ping >/dev/null 2>&1; then
    redis-server --port 6379 --bind 127.0.0.1 --save "" --appendonly no --daemonize yes >/dev/null
    sleep 0.5
  fi
  echo "redis: $(redis-cli -p 6379 ping) (localhost:6379)"
}

case "${1:-}" in
  start)
    need_root
    pg_start
    redis_start
    ;;
  status)
    pg_isready -h localhost -p 5432 || true
    echo "redis: $(redis-cli -p 6379 ping 2>/dev/null || echo 'not running')"
    ;;
  stop)
    need_root
    pg_ctlcluster "$PG_VERSION" "$PG_CLUSTER" stop 2>/dev/null || true
    redis-cli -p 6379 shutdown nosave 2>/dev/null || true
    echo "stopped"
    ;;
  *)
    echo "Usage: $0 start|status|stop" >&2
    exit 2
    ;;
esac
