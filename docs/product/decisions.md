# Решения по продукту

Принятые решения, которые ещё не везде отражены в PRD / Flutter Spec / Design brief. Пока документ не обновлён, решение здесь имеет приоритет.

Источник: **T** — Tural в текущем аккаунте; **H** — перенесено из старого аккаунта (`docs/design/DESIGN_HANDOFF.md`, первоисточник не виден — подтвердить при случае).

| # | Дата | Решение | Источник | Отражено в документах |
|---|---|---|---|---|
| D-01 | до 11.2026 | Префикс «Bir» запрещён в любых названиях (риск пересечения с брендами Kapital Bank). Центральная кнопка называется «SHEASY» | H | PRD — да |
| D-02 | до 11.2026 | Backend: Java 21 + Spring Boot 3.3 + PostgreSQL 16 + Redis (не Node/Fastify) | H, ADR-0001 | да |
| D-03 | до 11.2026 | OTP — 6 цифр, TTL 5 мин | H | PRD, Design brief, OpenAPI — да |
| D-04 | до 11.2026 | Pro: 15 AZN/мес или 100 AZN/год | H | PRD, Flutter Spec, Design brief — да |
| D-05 | до 11.2026 | Вкладка **Analytics заменяет Finance** (4-й слот Bottom Nav) | H | ❌ PRD, Flutter Spec, Design brief ещё говорят Finance |
| D-06 | до 11.2026 | Analytics: переключатель День / Неделя / Месяц; bar chart через CustomPainter, без chart-пакетов; summary-карточка — только Income + Total; топ-5 услуг (название + AZN + % выручки) | H | ❌ |
| D-07 | до 11.2026 | Метрика заполненности слотов исключена из текущей версии аналитики | H | ❌ |
| D-08 | до 11.2026 | Flutter UI делается на mock-данных, без Riverpod и backend до фазы интеграции | H | ❌ |
| D-09 | до 11.2026 | Слоганы: EN «Master Your Business. We Handle the Rest.» · RU «Развивайте Своё Дело. Остальное — На Нас.» · AZ «Siz - Peşəkar. Qalanı bizdə.» | H | ❌ BRAND_GUIDELINES |
| D-10 | до 11.2026 | Цены и названия тарифов не выносить во внешние материалы | H | — |
| D-11 | 28.11.2026 | Команда: PO (главная сессия), system-analyst, ux-ui-designer, flutter-dev, backend-dev (агент), qa | T | CLAUDE.md |
| D-12 | 28.11.2026 | Бэклог ведётся в репо (`docs/product/backlog.md`), Trello больше не используется | T | CLAUDE.md |
| D-13 | 28.11.2026 | Backend делает агент, а не отдельный человек | T | CLAUDE.md |
| D-14 | 28.11.2026 | Дизайн будет дорабатываться — в команде есть UX/UI-агент | T | CLAUDE.md |
| D-15 (v1.1) | до 11.2026 | «Истории» в аналитике: карточка недельной/месячной статистики с бейджем; 2 страницы (статистика + один шаблонный инсайт); `GET /analytics/weekly-report?period=week\|month` | H | ❌ |
| D-16 | 28.11.2026 | Центральная кнопка в коде — `SheasyFab` (файл `core/navigation/sheasy_fab.dart`). Название для пользователя — «SHEASY», как в PRD | T | код — да |
| D-17 | 28.11.2026 | `main` — единственная основная ветка; `develop` и `flutter-start` слиты и не используются | T (делегировано PO) | CLAUDE.md |
