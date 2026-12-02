# TECH-04 — QA: лимит тела JSON-запроса 256 KB

QA: Idrak · 02.12.2026 · ветка `chore/TECH-04-body-limit` · PR #72

## Что проверено

| Проверка | Тест | Результат |
|---|---|---|
| ~250 KB проходит (PATCH /v1/me/profile → 200) | `BodyLimitTest.profilePatchJustBelowTheLimitStillPasses` | ✅ CI |
| 300 KB → 400 `VALIDATION_ERROR` | `BodyLimitTest.profilePatchOverTheLimitIsRejected` | ✅ CI |
| 1.1 MB на публичном POST /v1/auth/email/start → 400 | `BodyLimitTest.publicPostOver1MbIsRejected` | ✅ CI |
| chunked (без Content-Length), реальный Tomcat → 400 | `BodyLimitChunkedTest.chunkedBodyOverTheLimitIsRejected` | ✅ CI |
| Ответ — `ErrorResponse` по контракту, без `Exception`, `jackson`, `StreamConstraints`, `app.sheasy`, stack trace, фрагментов тела | все тесты выше (`assertRejected`) | ✅ CI |
| **Новое:** обрезанное тело 300 KB → 400, не 500 | `BodyLimitTest.truncatedBodyOverTheLimitIsRejectedNot500` | ✅ CI |
| **Новое:** обрезанное тело 200 KB (под лимитом, конец данных) → 400, не 500 | `BodyLimitTest.truncatedBodyBelowTheLimitIsRejectedNot500` | ✅ CI |

Локально тесты не запускались (нет Docker для Testcontainers); результат — по CI: run 46891182022 на `65c2a96`, 1137 тестов, 0 падений, 4 skipped (было 1135 + 2 новых). `BodyLimitTest` 5/5, `BodyLimitChunkedTest` 1/1. В логах CI тело запросов (`padding`) не появляется.

## Нормальные запросы не задеты (оценка по `specs/api.openapi.yaml`)

| Запрос | Оценка размера |
|---|---|
| `PUT /v1/me/working-hours`: 7 дней (maxItems 7) × 3 перерыва (maxItems 3) | ~1–1.5 KB |
| Клиент/запись с `notes` maxLength 1000 в эмодзи: 1000 UTF-16 = 500 эмодзи × 4 B UTF-8 = 2 KB; в `\uXXXX`-экранировании 500 × 12 B = 6 KB | ≤ 6 KB |
| `POST /v1/auth/apple`: identityToken 4096 + authorizationCode 1024 + rawNonce 128 + прочее | ~5.5 KB |

Самый большой легитимный запрос ≤ ~6 KB — запас больше 40× до 256 KB. Массивов без `maxItems` в запросах не нашёл (`maxItems: 100` — только в ответе `ScheduleConflictsResponse`).

## Вердикт

✅ Готово к merge. Дефектов нет. Чеклист для Tural не нужен: у задачи нет пользовательского поведения.

В бэклог: лимит не byte-exact (проверка по буферу чтения) — тела чуть больше 256 KB могут пройти; на защиту не влияет.
