# Статус проекта

**Обновлено:** 28.11.2026 · PO

## Где мы сейчас

Проект возобновлён после паузы в новом аккаунте Claude. Настроена команда агентов (`CLAUDE.md`, `.claude/agents/`). В репо — фундамент (Phase 0): структура, документация, ADR, OpenAPI-заглушка для auth, CI-заготовки. Код приложений в репо пока нет.

## Что сделано в этой сессии

- Добавлен `docs/design/DESIGN_HANDOFF.md` из старого аккаунта.
- Настроены агенты: system-analyst, ux-ui-designer, flutter-dev, backend-dev, qa. PO — главная сессия.
- Старые роли `backend-engineer`, `flutter-engineer`, `qa-engineer`, `designer`, `design-to-code`, `spec-steward` перенесены в `docs/archive/agents/` (заменены новыми агентами). `devops`, `security-reviewer`, `release-manager`, `web-engineer` остались в `docs/agents/` как резерв.
- Заведены `backlog.md`, `decisions.md`, `open-questions.md`.
- Проверены противоречия из handoff: OTP, цена Pro, стек и «Bir» уже согласованы в документах; остальные — в `open-questions.md`.

## Ждём от Tural

1. Подключить папку с Flutter-проектом на компьютере (Q-01).
2. Решения по Q-04…Q-11 (PO пройдёт их по одному).
3. Подключить Figma MCP в Claude Code, чтобы агенты читали макеты.

## Следующий шаг

E0-03 → E0-04 → E0-05: найти и перенести Flutter-код, понять, что реально сделано, сверить с Figma. Потом — перепланирование.
