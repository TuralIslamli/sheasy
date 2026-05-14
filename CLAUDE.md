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

### UI Tasks — Required Before Starting

- **Trello card:** If no card URL or name is given, ask: "Какую Trello-карточку мне прочитать?"
- **Figma frame:** If no frame is selected in Figma Desktop, ask: "Выбери фрейм в Figma Desktop — я прочитаю дизайн перед реализацией."
- Never implement UI by guessing layout, colors, or spacing. Figma is the source of truth.

## Clarification Rule

Перед тем как начать, задай мне уточняющие вопросы, если без них результат будет
неточным или неполным. Если информации достаточно - не задавай вопросов, а сразу
начинай работу. Если часть данных отсутствует, но можно сделать разумные
предположения, явно перечисли assumptions и продолжай.

## Behavioral Guidelines

> These guidelines bias toward caution over speed. For trivial tasks, use judgment.

### 1. Think Before Coding

Before implementing, explicitly state your assumptions. If uncertain, ask.
If multiple interpretations exist, present them — don't pick silently.
If a simpler approach exists, say so. Push back when warranted.
If something is unclear, stop, name what's confusing, and ask.

### 2. Simplicity First

Write the minimum code that solves the problem. Nothing speculative.

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

### 3. Surgical Changes

Touch only what you must. Clean up only your own mess.

- Don't improve adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it — don't delete it.
- Remove imports/variables/functions that **your** changes made unused.
- Don't remove pre-existing dead code unless asked.

Every changed line should trace directly to the user's request.

### 4. Goal-Driven Execution

Transform tasks into verifiable goals before starting:

- "Add validation" → write tests for invalid inputs, then make them pass.
- "Fix the bug" → write a test that reproduces it, then make it pass.
- "Refactor X" → ensure tests pass before and after.

For multi-step tasks, state a brief plan with a verify step for each stage.
Ask clarifying questions **before** implementation, not after mistakes.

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

## MCP Integrations

### Trello
- Connected via Composio MCP.
- Before starting any task, read the relevant Trello card for full context.
- To reference a card: paste the card URL or name in the prompt.
- Example: "Read Trello card 'F-04 Calendar Screen' and implement it."
- After completing a task, ask me before moving the card or posting a comment.

### Figma
- Connected via Figma Desktop MCP (http://127.0.0.1:3845/mcp).
- For any UI task: select the frame in Figma Desktop first, then prompt Claude Code.
- Example: "Implement the selected Figma frame as a Flutter widget."
- Figma is the source of truth for all visual decisions — never guess layout or colors.
- Mobile UI spec: `docs/SHEASY_FLUTTER_SPEC.md` + Figma (both must match).

### Workflow for UI Tasks
1. Open the Trello card → read requirements.
2. Select the corresponding frame in Figma Desktop.
3. Prompt: "Read the Trello card '[name]' and implement the selected Figma frame."
4. Claude Code reads both sources and implements.