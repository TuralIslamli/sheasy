# Security-ревью APPT-01 — ручные записи мастера (PR #56)

- Ревьюер: Leyla (инфосек)
- Дата: 02.12.2026
- Ветка: `feat/APPT-01`, голова `5482186` (CI run 46851580599, 808 тестов — зелёный, со слов Nigar; сама тесты не запускала)
- Источники: `specs/tasks/R1/APPT-01-appointments.md`, `specs/api.openapi.yaml` 0.5.0, `docs/SECURITY.md`, D-59, `docs/security/CLIENT-01-review.md`

## Итог: ✅ можно мержить

Блокирующих находок нет. Одна рекомендация (F-1) — дешёвая, если сделать сейчас, пока V1 правится на месте. Остальное — информационные замечания.

## Для Tural (простыми словами)

Критичного нет, выносить Tural отдельно нечего. Если нужна одна фраза для итога:

1. ✅ **Записи одного мастера не видны другому.** Мастер не может открыть, изменить или «подцепить» к своей записи чужого клиента или чужую услугу. Это проверено тестами по всем 5 действиям с записями. Имена, телефоны и заметки клиентов не попадают в журналы сервера.
2. 🔵 **Дополнительный замок в базе для услуг.** Для клиентов база теперь сама запрещает связать запись с клиентом другого мастера. Для услуг такой запрет сейчас есть только в программе. Рекомендую добавить его и в базу, пока это стоит пару строк (F-1).
   → **Чем грозит без него:** сейчас ничем: программа проверяет правильно. Это запас на случай будущей ошибки в коде.
   → **Что делать:** Ilgar добавляет 2 строки в схему базы и 1 тест. **Стоимость: мало.**

## Ответы Rufat

### 1. Закрытие F-3 из CLIENT-01 — ✅ принимаю, `CLIENT_NOT_FOUND` меня устраивает

- `V1__baseline.sql`: `clients_business_id_uq UNIQUE (business_id, id)` и `appointments_client_fk FOREIGN KEY (business_id, client_id) REFERENCES clients (business_id, id) ON DELETE CASCADE`. Тест `SchemaMigrationTest.rejectsAnAppointmentWithAClientOfAnotherBusiness` проверяет имя нарушенного ограничения. Минимальная мера из F-3 (`AND business_id = c.business_id` в LATERAL `ClientRepository`) тоже на месте.
- Код ответа. В F-3 я не задавала код ответа, я описывала только ограничение в БД. `404 CLIENT_NOT_FOUND` соответствует правилу 1 спеки и OpenAPI (create, стр. 1137). С точки зрения безопасности важно одно: чужой и несуществующий `clientId` дают одинаковый ответ. Так и есть: оба идут через `AppointmentRepository.clientExists(businessId, clientId)` (`AppointmentService.java:101,128`), `details` нет. По ответу нельзя узнать, существует ли клиент у другого мастера.
- Правка V1 на месте допустима: со слов Rufat V1 ещё не применялся к общей БД, общих stg/prod окружений по D-72 пока нет. См. F-3 о том, когда это правило перестаёт действовать.

### 2. PII — ✅ подтверждаю

- `toString()` → `Type[***]`: `NewAppointment`, `AppointmentChanges`, `CreateAppointmentRequest`, `CreateAppointmentRequest.NewClientInput`, `UpdateAppointmentRequest`, `AppointmentListResponse`; `AppointmentResponse`, `ClientRef`, `AppointmentView` — с CLIENT-01. `AppointmentsPiiToStringTest` проверяет это маркерами.
- `AppointmentsLoggingTest`: маркеры имени, заметок и телефона отсутствуют в stdout/stderr на 201, 400 (длинные заметки, неверный телефон, неверный тип, битый JSON), 404, 409 overlap, 409 not editable, 409 status, list и неверный `status` в query. Access log при этом пишется (проверяется `"path"`), то есть тест не пустой.
- `APPOINTMENT_OVERLAP`: `details.conflicts[] = {id, startsAt, endsAt}`, без клиента, услуги и заметок.
- `domain_events`: `appointment.created {source, durationMinutes}`, `appointment.status_changed {from, to, source}`. Соответствует D-59.
- `GlobalExceptionHandler` не использует тексты исключений и отклонённые значения: в `details.fields` только `{field, code}`. `FieldErrors` в appointments делает так же.

### 3. Изоляция — ✅ подтверждаю

- Все SQL в `AppointmentRepository` ограничены `business_id = ?`, включая `conflicts`, `update`, `setStatus`. `JOIN clients` дополнительно связан по `c.business_id = a.business_id`. Значения передаются только параметрами. Конкатенируются только фиксированные фрагменты и список `?` для статусов, а статусы — уже проверенные значения enum.
- `businessId` берётся только из `BusinessContext`. Лишнее поле `businessId` в теле игнорируется (тест `theBusinessComesFromTheTokenNotFromTheBody`).
- `AppointmentsIsolationTest`: чужая запись — 404 на get, patch и status, без изменений в БД. Список показывает только свои записи. Чужой клиент и чужая услуга — 404 на create и patch. Чужие записи не дают пересечений, а `details.conflicts` содержит только свои. Один телефон у двух мастеров даёт двух клиентов. Все эндпоинты требуют токен.

### 4. Составной FK для `service_id` — да, сделать сейчас в V1 (F-1)

См. F-1. Коротко: делать в V1 сейчас — пара строк. Если делать позже через V2 на живых данных, понадобится проверка существующих строк и отдельная миграция. Сама по себе находка низкая.

### 5. Hard delete — ✅

Эндпоинта удаления записи нет. `PATCH {"notes": null}` очищает заметки (`setNotes` отличает «прислано null» от «не прислано»). Полное удаление данных клиента — вопрос удаления аккаунта и права на удаление, это отдельная задача перед релизом, не APPT-01.

## Находки

### F-1 🔵 Low (защита в глубину) — `appointments.service_id` не привязан к бизнесу на уровне БД

- `V1__baseline.sql`: `appointments_service_fk FOREIGN KEY (service_id) REFERENCES services (id) ON DELETE SET NULL`. База позволит записи бизнеса B ссылаться на услугу бизнеса A.
- Сейчас это не эксплуатируется: `ServiceCatalogService.find` → `ServiceRepository.find` с `business_id = ? AND deleted_at IS NULL`, тесты на create и patch есть. Последствия возможной будущей ошибки меньше, чем у клиента: в ответе записи только `serviceId` и снимок названия, цены и длительности, которые копируются при создании. Но в будущих отчётах по услугам (статистика по `service_id`) чужая запись попала бы в чужую статистику.
- Рекомендация (Ilgar, ревью Rufat), в V1, пока он правится на месте:
  ```sql
  -- services
  CONSTRAINT services_business_id_uq UNIQUE (business_id, id)
  -- appointments
  CONSTRAINT appointments_service_fk FOREIGN KEY (business_id, service_id)
      REFERENCES services (business_id, id) ON DELETE SET NULL (service_id)
  ```
  - Список колонок `(service_id)` в `SET NULL` обязателен. Без него PostgreSQL обнулит и `business_id` (`NOT NULL`), и удаление услуги упадёт. Синтаксис поддерживается с PG15; во всех окружениях `postgres:16-alpine` (dev, test, Testcontainers).
  - `MATCH SIMPLE` по умолчанию: запись без услуги (`service_id IS NULL`) не проверяется — это правильно для «своей» услуги.
  - Тест в `SchemaMigrationTest`: запись с услугой другого бизнеса → `appointments_service_fk`. Сейчас услуги удаляются только мягко (`deleted_at`), жёсткое удаление идёт только каскадом от бизнеса. Поэтому отдельный тест на `SET NULL` полезен, но не обязателен.
- Стоимость: мало. Если Nigar согласна, предлагаю правило для `docs/SECURITY.md`: «каждый FK из таблицы бизнеса на другую таблицу бизнеса — составной `(business_id, id)`». Внесу после решения.

### F-2 🔵 Info (не security) — OpenAPI: 404 у `updateAppointment`

- `specs/api.openapi.yaml:1187`: `"404": $ref NotFound` (описание `NOT_FOUND`). Код (`AppointmentsController`) и спека (правило 7 → правила 1–2) возвращают также `CLIENT_NOT_FOUND` и `SERVICE_NOT_FOUND`. Для create это указано явно (стр. 1137).
- Для Sergei: описать 404 у PATCH как `NOT_FOUND | SERVICE_NOT_FOUND | CLIENT_NOT_FOUND`. На безопасность не влияет.

### F-3 🔵 Info (процесс) — правка V1 на месте допустима только до первого общего окружения

- Сейчас это безопасно (D-72: всё локально). Локальные БД разработчиков, где V1 уже применён, не пройдут проверку checksum Flyway. Их нужно пересоздать (`docker compose -f infra/docker-compose.dev.yml down -v`). Это неудобство, не риск.
- После первого деплоя в stg/prod — только новые миграции `V2+`, без правки применённых. Для Qabil (devops) и release-manager: зафиксировать это в чеклисте первого деплоя.

## Стандартный чеклист

| Проверка | Результат |
|---|---|
| 400 без отражённых значений | ✅ `details.fields = [{field, code}]`. Тексты Jackson и исключений не используются. `status=<любое>` → `{status, enum}`. Тест с маркерами в `AppointmentsLoggingTest`. |
| Валидация на границе | ✅ ровно одно из `clientId` / `client`; `client.name` — `PersonName` (как CLIENT-01); телефон `^\+994[0-9]{9}$` + CHECK; `serviceName` 1–60 code points; длительность 5–720, кратно 5 + CHECK; цена — строковый regex `^\d{1,5}(\.\d{1,2})?$`, ≤ 10000 + CHECK (нет `1e9`, отрицательных, NaN); `startsAt` кратно 5 мин, now ± 365 дней; list — годы 2000–2100, `to ≥ from`, ≤ 62 дня; статус перехода — enum. |
| notes ≤ 500 | ✅ `notesTooLong` считает code points, колонка `varchar(500)` (PostgreSQL считает символы, не байты) — совпадает. `\u0000` — TECH-10, здесь не учитывается. |
| Новые зависимости | ✅ нет: `pom.xml` и `mvnw` не менялись. |
| `details.conflicts` без чужих данных | ✅ `conflicts` ограничен `business_id`, только `id`/`startsAt`/`endsAt`; тест `anotherMastersAppointmentsDoNotCauseOverlapAndTheConflictsAreOnlyTheCallers`. |
| Секреты в диффе | ✅ нет (в тестах только JWT, выпущенные на лету `jwtService`). |
| Конкурентность | ✅ `SELECT … FOR UPDATE` на `businesses` перед проверкой пересечений; `AppointmentsConcurrencyTest`. Это бизнес-правило, а не security: гонка затрагивает только расписание своего мастера. |

## Что остаётся открытым из прошлых ревью (не в scope APPT-01, уже в бэклоге)

- TECH-08 / `SECURITY.md` — лог сервера PostgreSQL (CLIENT-01 F-1). С APPT-01 в параметрах запросов появились заметки записей, поэтому настройка остаётся обязательной до stg/prod.
- TECH-09 — лимит запросов на пользователя (CLIENT-01 F-2). `GET /v1/appointments` за 62 дня отдаёт имена и телефоны клиентов, это ещё один путь массовой выгрузки при краже сессии. Тот же лимит его закроет, отдельная мера не нужна.
- TECH-10 — `U+0000` в свободных текстах (теперь и `notes`, `serviceName` записей).
- CLIENT-01 F-5 — `notes` на экране выводить только как текст, никогда — на публичной странице `sheasy.az/<slug>`.

## Кто что правит

| # | Кто | Что | Когда |
|---|---|---|---|
| F-1 | Ilgar, ревью Rufat | составной FK для услуг в V1 + тест | в этом PR или сразу следующим, пока V1 не применён в общем окружении; решает Nigar |
| F-2 | Sergei | 404 у `updateAppointment` в OpenAPI | при следующей правке OpenAPI |
| F-3 | Qabil / release-manager | «после первого деплоя — только V2+» в чеклист деплоя | до первого stg |
| — | Leyla | правило о составных FK в `SECURITY.md` | после решения Nigar по F-1 |

## Не проверено

- Тесты сама не запускала: опираюсь на CI run 46851580599 со слов Nigar и на чтение кода тестов.
- Mobile и web для записей ещё не написаны — хранение записей на устройстве (Hive) и вывод заметок проверю в их ревью.
- Настройки логов PostgreSQL на stg/prod — окружений ещё нет.
