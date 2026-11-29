# Infrastructure

Infrastructure and local environment files.

## Local Development

PostgreSQL 16 and Redis 7 are defined in `docker-compose.dev.yml` (dev) and
`docker-compose.test.yml` (throwaway, for local integration tests).
Copy `.env.example` to `.env` first. Without Docker (cloud sessions) use
`scripts/local-services.sh`. Full guide: `docs/infra/local-dev.md`.

## Deployment

Plan for dev/prod on Render + Vercel: `docs/infra/deploy-plan.md`.
Backend image: `docker/backend/Dockerfile`.
