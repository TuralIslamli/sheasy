# Sheasy - Claude Code Instructions

## Project

Mobile app, website, and backend for self-employed service masters in Azerbaijan.

Read product details in `docs/SHEASY_PRD.md`.

## Stack

- Backend: Java 21 + Spring Boot 3.3 + JPA + Flyway + PostgreSQL + Redis
- Mobile: Flutter 3.22+ + Riverpod 2 + Dio + Hive + freezed
- Web: Next.js 14 App Router + TypeScript + Tailwind CSS + next-intl + MDX

## Before Any Task

1. Read the relevant role prompt in `docs/agents/`.
2. Read the linked spec in `specs/` or `docs/`.
3. If the spec is missing, add or update the spec before implementation.

## Clarification Rule

Перед тем как начать, задай мне уточняющие вопросы, если без них результат будет
неточным или неполным. Если информации достаточно - не задавай вопросов, а сразу
начинай работу. Если часть данных отсутствует, но можно сделать разумные
предположения, явно перечисли assumptions и продолжай.

## Hard Rules

- Product source of truth: `docs/SHEASY_PRD.md`.
- API source of truth: `specs/api.openapi.yaml`.
- Mobile UI source of truth: `docs/SHEASY_FLUTTER_SPEC.md` and Figma.
- Web source of truth: `docs/SHEASY_WEB_SPEC.md`.
- Languages: AZ first, then RU and EN.
- Currency: AZN.
- Default timezone: `Asia/Baku`.
- Never commit secrets.
- Never log passwords, OTPs, JWTs, or unmasked PII.

## Safe Local Commands

- `git status`, `git diff`, `git log`
- `docker compose -f infra/docker-compose.dev.yml up -d`
- `cd apps/backend && ./mvnw clean test`
- `cd apps/mobile && flutter pub get && flutter analyze && flutter test`
- `cd apps/web && pnpm install && pnpm lint && pnpm test && pnpm build`

## Commands Requiring Human Intent

- `git push`
- `git commit`
- destructive cleanup such as `rm -rf`
- production deploys
- real payment, SMS, store, or signing operations

## Commit Style

Use Conventional Commits:

- `feat(scope): ...`
- `fix(scope): ...`
- `docs(scope): ...`
- `test(scope): ...`
- `chore(scope): ...`
- `refactor(scope): ...`
