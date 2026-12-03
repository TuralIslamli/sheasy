#!/usr/bin/env bash
# Local acceptance (D-72): PostgreSQL + Redis + Mailpit in Docker, then the backend with the local mailbox.
# Emails (sign-in codes etc.) are read at http://localhost:8025. Docs: docs/infra/local-mailbox.md
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/infra/.env"
[ -f "$ENV_FILE" ] || { echo "Run once: cp infra/.env.example infra/.env" >&2; exit 1; }

docker compose -f "$ROOT/infra/docker-compose.dev.yml" up -d --wait

# Only the DB password is taken from infra/.env; everything else uses the dev profile defaults.
DB_PASSWORD="$(grep -E '^POSTGRES_PASSWORD=' "$ENV_FILE" | tail -n1 | cut -d= -f2-)"
cd "$ROOT/apps/backend"
DB_PASSWORD="$DB_PASSWORD" SPRING_PROFILES_ACTIVE=dev,mailpit exec ./mvnw spring-boot:run
