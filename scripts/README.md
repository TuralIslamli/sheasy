# Scripts

- `local-services.sh` — start/stop PostgreSQL 16 + Redis without Docker (cloud sessions). See `docs/infra/local-dev.md`.
- `db-backup.sh` — encrypted `pg_dump` (age), used by `.github/workflows/db-backup.yml`.
- `db-restore-check.sh` — local restore check of an encrypted dump. See `docs/infra/deploy-plan.md` §6.
- `run-mobile-ios.sh` — run the Flutter app on an iOS simulator.
- `run-backend-local.sh` — local acceptance: Docker services + backend with the local mailbox (`dev,mailpit`). See `docs/infra/local-mailbox.md`.
