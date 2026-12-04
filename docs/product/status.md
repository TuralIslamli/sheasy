# Статус проекта

**Обновлено:** 04.12.2026 · Nigar (PO)

## Где мы сейчас

Проект возобновлён после паузы в новом аккаунте Claude. Настроена команда агентов (`CLAUDE.md`, `.claude/agents/`). Mobile-код (Flutter) был в ветке `develop` — 28.11.2026 он слит в `main`, теперь `main` — единственная основная ветка. Backend и web ещё не начаты.

## Что есть в mobile (по коду, без запуска)

Проверено чтением кода в `apps/mobile/lib`. Приложение пока не запускалось в этой сессии — в облачном окружении нет Flutter.

| Область | Что есть | Статус |
|---|---|---|
| Каркас | `app.dart`, тема (цвета, типографика), провайдеры locale/theme/plan/user (Riverpod), локализация AZ/RU/EN (`.arb`) | есть |
| Splash | `features/splash` | есть |
| Регистрация | 5 шагов: телефон → OTP → пароль → сфера → приветствие (с конфетти) | есть, на моках |
| Вход | 3 шага: телефон → пароль → приветствие | есть, на моках |
| Bottom Nav | `core/navigation/main_shell.dart`: Home, Calendar, центральная кнопка, Finance, Settings | есть |
| Home (UI-01) | шапка, недельная статистика, статистика за сегодня, предстоящие записи | есть, на моках |
| Calendar (UI-02) | календарь, неделя/месяц, статусы, карточки записей, пустое состояние, итоги дня | есть, на моках |
| Analytics (UI-03) | вкладка всё ещё Finance-заглушка | **не сделано** |
| Settings | заготовка | частично |
| Тесты | widget-тесты Home и Calendar, golden-тест Home | есть |

Центральная кнопка переименована `BirClickFab` → `SheasyFab` (MOB-01). Включён Mobile CI (CI-01): analyze + тесты на каждый PR. Golden-эталоны в репо отсутствуют — golden-тест пока запускается только локально (QA-01).

## Аудит дизайна (28.11.2026)

Figma экспортирована в `docs/design/figma-export/`, аудит Aleksandra — `docs/design/figma-audit.md`. В Figma только тёмная тема; нарисованы Home, Calendar (неделя/месяц), выбор сферы, частично регистрация, вход, OTP и Analytics (4 фрейма); нет 12 экранов (A1, A5, A6, M4–M6, M8–M13). Analytics в Figma расходится с D-06 (Q-18).

## Сейчас (30.11.2026)

Пауза снята 29.11 в 23:43. Работает **один агент за раз** (D-68).

- В `main`: AUTH-00 (#19), TECH-01 Spring Boot 4.1.3 (#24), PROFILE-06 схема business (#27), спека входа без пароля OpenAPI 0.5.0 (#26, #28), **AUTH-01 вход по коду на почту (#29)**, **PROFILE-03 недельный график с перерывами (#31)**, **PROFILE-01 профиль мастера и `GET /v1/me` (#33)**, **SERVICE-01 услуги (#50)**, **CLIENT-01 клиенты (#52)**, **APPT-01 записи (#56)** — цепочка Ilgar на критическом пути закрыта, **PROFILE-02 ссылка мастера (#59)**, **PROFILE-05 выходные и конфликты (#64)**, **TECH-15 бренд в ссылке (#67)**, **BOOKING-01 публичный профиль и слоты (#70)**, **TECH-04 лимит тела запроса (#72)**, **BOOKING-02 онлайн-запись клиента (#74)**, **NOTIFY-01 регистрация устройства (#77)**, **NOTIFY-02 push мастеру (#80, 1282 теста)** — критический путь backend R1 закрыт.
- **AUTH-04 выйти на всех устройствах (#85) — в `main`** (03.12). CI снова запускается (помог `update-branch`, дело было не в минутах). По ревью Leyla закрыта дыра: после сбоя Redis старые refresh-токены отклоняются (D-83). Хвосты — TECH-26. TECH-21 (#83) закрыта.
- **AUTH-03 смена email (#89) — в `main`** (03.12): новая семья токенов после смены (D-84). Хвосты — TECH-27, SUP-04; C6/C7 перенесены в AUTH-02.
- **PROFILE-04 удаление аккаунта (#91) — в `main`** (03.12): по коду с почты; Apple-часть в AUTH-02 (D-85). Хвосты — TECH-28.
- **DEV-01 локальный почтовый ящик Mailpit (#93) — в `main`** (04.12): коды входа для приёмки видны на `localhost:8025` (`docs/infra/local-mailbox.md`).
- **UI-20 фундамент mobile (#95) — в `main`** (04.12): API-клиент к backend, сессия в Keychain (стирается при переустановке), ошибки, офлайн-баннер. Bundle ID `az.sheasy.app` (D-86).
- **UI-21 вход по коду в mobile (#101) — в `main`** (04.12): экраны входа вариант A (D-88), выход в настройках чистит сессию на устройстве.
- **UI-22 онбординг (#105) — в `main`** (04.12): сфера, имя и телефон, часы, Welcome в стиле A2 (D-91).
- **UI-23 услуги (#107) — в `main`** (04.12): Настройки → «Xidmətlər».
- **UI-24 график работы — ветка готова к merge** (04.12): `feat/UI-24-working-hours-settings`, Idrak ✅, PR: https://github.com/TuralIslamli/sheasy/compare/main...feat/UI-24-working-hours-settings?expand=1
- **UI-25 календарь и Home на реальных данных — ветка готова к merge** (04.12): `feat/UI-25-calendar-home-integration`, Idrak ✅, PR: https://github.com/TuralIslamli/sheasy/compare/main...feat/UI-25-calendar-home-integration?expand=1
- **UI-28 Online qeyd — ветка готова к merge** (04.12): `feat/UI-28-online-booking-link`, Idrak ✅, PR: https://github.com/TuralIslamli/sheasy/compare/main...feat/UI-28-online-booking-link?expand=1
- **UI-10 web-страница записи — ветка готова к merge** (04.12): `feat/UI-10-web-booking-page`, Leyla ✅, Idrak ✅, PR: https://github.com/TuralIslamli/sheasy/compare/main...feat/UI-10-web-booking-page?expand=1
- Технически: смёрженные ветки из этой сессии удалить нельзя (прокси запрещает удаление), их можно удалить в GitHub или включить «Automatically delete head branches».
- **Открытый вопрос (Sergei):** добавить поле `profile.onlineBookingCount` в `GET /v1/me` — нужно чтобы баннер «Поделитесь ссылкой» на Home скрывался после первой онлайн-записи (D-54).

## Первая приёмка Tural (D-72)

Когда все 4 PR выше смёржены — основной flow для теста готов:
- Локальный запуск backend: `docker compose -f infra/docker-compose.dev.yml up -d && cd apps/backend && ./mvnw spring-boot:run`
- Локальный запуск web: `cd apps/web && pnpm dev`
- Mobile на iOS-симуляторе: `./scripts/run-mobile-ios.sh`
- Коды входа на email: видны на `localhost:8025` (Mailpit, DEV-01)

Оставшиеся mobile-задачи до полного R1: UI-26 (форма записи), UI-27 (клиенты), UI-29 (push), UI-30 (настройки аккаунта), UI-31 (выходные и конфликты), UI-32 (звонок и WhatsApp).

## Очередь работ (D-68: один агент за раз — колонки ниже идут последовательно)

Слот 1 — критический путь backend, слот 2 — ревью/QA или параллельная работа без зависимостей.

| # | Слот 1 (критический путь) | Слот 2 |
|---|---|---|
| 1 | Rufat: правки AUTH-00 по ревью (PR #19) | — |
| 2 | Rufat: TECH-01 обновление Spring Boot (D-52) | Idrak + Leyla: повторная проверка AUTH-00 → merge |
| 3 | Rufat: AUTH-01 OTP | Fidan: UI-10 страница записи на моках |
| 4 | Rufat: AUTH-02 регистрация/вход | Leyla/Idrak: ревью AUTH-01 |
| 5 | Ilgar: PROFILE-03 → PROFILE-01 → SERVICE-01 → CLIENT-01 → APPT-01 | Rufat: PROFILE-05 → PROFILE-02 → PROFILE-04 (с ревью Ilgar) |
| 6 | Rufat: BOOKING-01 → BOOKING-02 → NOTIFY-02 | Ivan: UI-20 → UI-21; Yuri: экраны по готовым API |
| 7 | Ivan/Yuri: интеграция mobile; Fidan: UI-10 на реальном API | Idrak: регресс R1, Leyla: аудит перед бетой |

## Ждём от Tural

1. Решения по Q-04…Q-11 (PO пройдёт их по одному).
2. Подключить Figma MCP в Claude Code, чтобы агенты читали макеты.
3. Запустить приложение на своём Mac (`./scripts/run-mobile-ios.sh`) — или дать агентам возможность запускать (Flutter на этом Mac).

## Следующий шаг

E0-04 аудит mobile (flutter analyze, тесты, сверка со спекой) → E0-05 аудит Figma → решения по open-questions → перепланирование.
