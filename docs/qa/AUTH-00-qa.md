# QA-вердикт: AUTH-00 — фундамент backend (PR #19)

Проверил: Idrak (QA) · 2026-11-29
Ветка `feat/AUTH-00-backend-foundation`, HEAD `c0e92f5`. CI-прогон: job 141173119624, checkout `pull/19/merge` (merge `c0e92f5` в `6c20b57`), т.е. тот же коммит, что лежит в worktree.
Как проверял: прочитал задачу (все AC), `specs/data-models.md`, `ErrorResponse` в `specs/api.openapi.yaml`, весь main- и test-код backend, лог CI-джоба. Локально не собирал: Maven Central в этой сессии недоступен. Код и git не трогал.

```
Вердикт: ⚠️ Есть замечания: все AC покрыты тестами и зелёные в CI, но есть дефект D-1
(Spring Boot пишет в лог сгенерированный пароль, в том числе на prod-профиле).
Задачу нужно вернуть Rufat на одну точечную правку с регрессионным тестом. После этого будет ✅.
```

## Результат CI (наблюдаемо, из лога)

`./mvnw -B -ntp clean verify`, TZ=UTC, Testcontainers (postgres:16-alpine, redis:7-alpine).
**113 тестов, 0 failures, 0 errors, 0 skipped**, BUILD SUCCESS, jacoco report сформирован, Docker-образ собирается.
Ноль skipped важен: `DeployedProfileStartupTest` использует `assumeTrue`, и при пропусках AC про prod-старт был бы не доказан.

| Класс | Тестов | Результат |
|---|---|---|
| SchemaMigrationTest | 35 | ✅ |
| DeployedProfileStartupTest | 20 (16 переменных + 4) | ✅ |
| JwtAuthenticationTest | 14 | ✅ |
| ClientIpResolverTest | 12 | ✅ |
| ErrorHandlingTest | 10 | ✅ |
| HeadersAndCorsTest | 7 | ✅ |
| PiiLoggingTest | 4 | ✅ |
| OpenApiContractCheckerTest | 4 | ✅ |
| RateLimiterTest | 3 | ✅ |
| PiiMaskerTest | 3 | ✅ |
| OpenApiContractTest | 1 | ✅ |

## AC

**Validation**
- [x] AC-V1. Нарушение схемы даёт `400 VALIDATION_ERROR` и `details.fields[].field` с JSON-именем поля. `ErrorHandlingTest.schemaViolationsNameJsonFields`, `sizeAboveMaxIsTooLongAndBelowMinIsMin`, `unknownEnumValueIsEnum`, `wrongTypeIsFormat`. Покрыты все 8 кодов (required, too_short, too_long, pattern, min, max, enum, format), тело проверяется по контракту. Тест содержательный. Пробел: нет вложенных полей (`breaks[0].startTime`) и нет случая `@JsonProperty` с другим именем (см. «В бэклог»).
- [x] AC-V2. Сломанный JSON даёт `400 VALIDATION_ERROR`. `malformedJsonIsValidationError`, плюс проверка, что фрагмент тела (`Secret123`) не попадает в ответ.

**Core Logic**
- [x] AC-C1. Flyway создаёт все 11 таблиц с ограничениями. `SchemaMigrationTest`: точное множество таблиц; `users.terms_*`; в `online_bookings` есть `client_phone_hash` и нет `client_phone`; дефолты Asia/Baku/AZN/az/free; 22 индекса по именам; 28 негативных кейсов CHECK/FK/UNIQUE; позитивный кейс; каскад при удалении аккаунта с сохранением slug. Миграцию я сверил с data-models §1–§9 построчно, расхождений не нашёл. Слабые места: индексы проверяются только по имени (не по колонкам и условию WHERE); негатив проверяет `DataIntegrityViolationException`, но не имя сработавшего ограничения; позитивных граничных значений мало.
- [x] AC-C2. Превышение лимита даёт `429 RATE_LIMITED` и `Retry-After`. `RateLimiterTest.callAfterLimitIsRateLimitedWithRetryAfter`: 2 запроса проходят, третий получает 429, тело по контракту, `Retry-After` в диапазоне 1–60. Плюс тесты на окно/TTL и независимость ключей.
- [x] AC-C3. `GET /actuator/health` отдаёт 200 без авторизации. `JwtAuthenticationTest.publicRoutesDoNotRequireAuthentication`, `HeadersAndCorsTest.healthIsPublicAndHasNosniff`, а также на реальном Tomcat с prod-профилем (`prodStartsWithFullConfigurationAndSendsHsts`).

**Error Handling**
- [x] AC-E1. Необработанное исключение даёт `500 INTERNAL_ERROR`: в теле есть `traceId`, нет stack trace. `unhandledExceptionIsInternalErrorWithoutDetails`. Тест сильный: в теле нет класса исключения, сообщения и `at app.`; в логе есть класс и traceId, но нет сообщения с PII.
- [x] AC-E2. Несуществующий маршрут даёт `404 NOT_FOUND`. `unknownRouteIsNotFound` (с токеном и публичный). Без токена на непубличном префиксе ответ будет 401, а не 404. Это нормально (сначала аутентификация, маршруты не перебрать), но в спеке это не записано.

**Security**
- [x] AC-S1. Нет `Authorization` / HS256 / истёкший токен / чужой `kid` дают 401. Тесты есть на каждый случай и ещё на: malformed, Basic, HS256 с публичным ключом (algorithm confusion), `alg:none`, токен чужим RSA-ключом. Везде проверяются 401, тело по контракту и `Cache-Control: no-store`.
- [x] AC-S2. Удалённый пользователь или `iat` раньше `password_changed_at` дают 401. `deletedUserIsUnauthorized` (оба варианта: удалён и вообще не было), `tokenIssuedBeforePasswordChangeIsUnauthorized`, граница «та же секунда принимается» (`tokenIssuedInTheSameSecondAsPasswordChangeIsAccepted`).
- [x] AC-S3. При HOPS=1 и `X-Forwarded-For: 1.2.3.4, 5.6.7.8` получаем 5.6.7.8, при HOPS=2 получаем 1.2.3.4. `ClientIpResolverTest` (unit), формулировки AC повторены дословно. Плюс крайние случаи: 0 hops, записей меньше, чем hops, несколько заголовков, не-IP в записи, IPv6. Пробел: нет интеграционного теста, что фильтр берёт hops из конфигурации.
- [x] AC-S4. `CF-Connecting-IP` с hop вне `CLOUDFLARE_IP_RANGES` игнорируется. `cloudflareHeaderIgnoredWhenHopIsOutsideRanges`, плюс позитив, выключенный режим, невалидный заголовок и пустые диапазоны.
- [x] AC-S5. prod без `TRUSTED_PROXY_HOPS` не стартует. `prodFailsToStartWithoutRequiredVariable[TRUSTED_PROXY_HOPS]` и `stgFailsToStartWithoutTrustedProxyHops`. Проверяется имя переменной в ошибке, то есть падает именно из-за неё.
- [x] AC-S6. nosniff везде, `no-store` на аутентифицированных ответах, HSTS на stg/prod. nosniff проверен на 200/401/404; no-store на 200 и 401; HSTS на prod (реальный HTTP, точное значение), отсутствие HSTS в test. **stg-HSTS проверен только чтением конфига** (`application-stg.yml: hsts-enabled: true`), теста нет.
- [x] AC-S7. В логах `GET /v1/clients?query=Aysel` нет `Aysel`. `PiiLoggingTest.clientSearchQueryIsNotLogged`: в access log есть `path`, нет `Aysel`, `query=`, JWT, X-Device-Id, Idempotency-Key. Маршрут здесь заглушка; при CLIENT-01 тест надо прогнать на реальном контроллере (механизм ambiguous mapping это заставит).
- [x] AC-S8. В логах логина нет `Secret123` и `501234567`, есть `+99450***4567`. `loginPasswordAndPhoneAreNotLogged` и `rawPhoneLoggedByMistakeIsMaskedByEncoder`. **Оговорка:** маску пишет сама заглушка `/v1/auth/login` через `PiiMasker`. Для AUTH-00 тест доказывает, что фундамент не логирует тело, а энкодер маскирует номер. Для AUTH-02 AC нужно перепроверить на реальном эндпоинте.
- [x] AC-S9. OPTIONS с чужого origin идёт без ACAO, с разрешённого получает ACAO. `preflightFromAllowedOriginGetsCorsHeaders` / `preflightFromOtherOriginGetsNoCorsHeaders`, плюс запрещённые метод и заголовок, отсутствие CORS на аутентифицированных маршрутах и отсутствие `Allow-Credentials`.
- [x] AC-S10. Ни у одного секрета нет дефолта для prod, без них приложение не стартует. Параметризованный тест по всем 16 переменным `REQUIRED_IN_DEPLOYED`, проверка, что значения секретов не печатаются в ошибке, и что приложение без профиля не стартует. YAML я тоже прочитал: в `application.yml` и `application-prod.yml` у секретов нет дефолтов.

**API Contract**
- [x] AC-A1. Тело каждой ошибки соответствует `ErrorResponse`. Валидатор `ErrorResponseContract.assertConforms` читает схему из `specs/api.openapi.yaml`: required-поля, отсутствие лишних полей, типы, код из списка спеки, `traceId` из 32 hex-символов, нет stack trace. Применяется к 400, 401, 404, 429, 500. Плюс `errorCodesMatchSpecList`: enum `ErrorCode` совпадает со списком спеки. Это самописный валидатор, а не полный JSON Schema validator; для такой простой схемы этого достаточно. Исключение: CORS-403 вообще без тела (см. отклонения).
- [x] AC-A2. CI падает при breaking diff OpenAPI. `OpenApiContractTest` выполняется в `mvn verify`, то есть в CI-шаге «Maven verify». Логика чекера доказана на фикстурах (`OpenApiContractCheckerTest`: совместимо, не реализовано, breaking, недокументированная операция). Сейчас в springdoc нет бизнес-эндпоинтов, поэтому реальный gate пока проверяет пустое множество; содержательной проверка станет с AUTH-01.

## Дефекты

**D-1. В лог пишется сгенерированный пароль Spring Security, в том числе на prod-профиле.** Серьёзность: **Medium** (нарушен жёсткий запрет логировать пароли и правило 7; эксплуатировать сейчас нельзя).
- Шаги: запустить приложение с профилем `prod` и полной конфигурацией (именно это делает `DeployedProfileStartupTest.prodStartsWithFullConfigurationAndSendsHsts`).
- Ожидаемо: в логе нет паролей, нет in-memory пользователя.
- Фактически (лог CI, 00:40:17.635Z, prod-контекст; также 00:40:07Z и 00:40:25Z в test-контекстах): WARN от `UserDetailsServiceAutoConfiguration`: `Using generated security password: <uuid>`, затем `Global AuthenticationManager configured with UserDetailsService bean with name inMemoryUserDetailsManager`.
- Почему важно: строка с паролем попадёт в логи хостинга и Sentry. В контексте живёт `InMemoryUserDetailsManager` с пользователем `user`. Сейчас его не использовать: httpBasic и formLogin выключены. Но любой будущий код, который возьмёт глобальный `AuthenticationManager` (например, в AUTH-02), получит рабочую учётку.
- Исправление (решает Rufat): исключить `UserDetailsServiceAutoConfiguration` или объявить свой `UserDetailsService`/`AuthenticationManager` bean.
- Регрессионный тест (по моему правилу «сначала тест»; сам не добавил, потому что worktree только для чтения). Добавить в `apps/backend/src/test/java/app/sheasy/config/DeployedProfileStartupTest.java`, класс пометить `@ExtendWith(OutputCaptureExtension.class)`:
  ```java
  @Test
  void prodStartupLogsNoGeneratedPasswordAndHasNoInMemoryUsers(CapturedOutput output) {
      try (ConfigurableApplicationContext context = start("prod", fullConfig())) {
          assertThat(output.getAll()).doesNotContain("generated security password");
          assertThat(context.getBeanNamesForType(InMemoryUserDetailsManager.class)).isEmpty();
      }
  }
  ```
- Leyla стоит посмотреть: это её зона (логи и auth).

Других дефектов, которые нарушают AC или правила спеки, не нашёл.

## Оценка отклонений, вынесенных Rufat на решение

| Отклонение | Риск | Тестируемость | Моя рекомендация |
|---|---|---|---|
| 405 → `404 NOT_FOUND` | Низкий. Кода METHOD_NOT_ALLOWED в списке спеки нет; 404 не раскрывает, какие методы есть у маршрута | **Теста нет** | Принять. Добавить тест (`DELETE /v1/test/secure` → 404 по контракту) и записать в decisions |
| 415 / 406 → `400 VALIDATION_ERROR` | Низкий для 415. Для 406 (`Accept: text/html`) **не проверено**, сможет ли Spring вообще записать JSON-тело, если клиент JSON не принимает; ответ может оказаться пустым или другим | **Теста нет** | Принять при условии двух тестов (415 и 406), которые фиксируют фактический ответ |
| query string не пишется в access log ни для одного маршрута | Нет; это строже спеки. Минус: отладка фильтров по логам станет сложнее | Покрыто для `/v1/clients` | Принять |
| CORS с чужого origin → 403 без тела | Низкий; браузеру тело не нужно. Формально это исключение из AC-A1 («каждое тело ошибки»): тела нет. Обычные (не preflight) запросы с чужим `Origin` тоже получат 403; server-side fetch из Next.js `Origin` не шлёт, поэтому не затронут | Покрыто (403 и отсутствие ACAO) | Принять и записать в decisions как осознанное исключение из ErrorResponse |
| `UNIQUE (md5(fcm_token))` | Очень низкий: data-models §9 прямо разрешает этот вариант; коллизия md5 для FCM-токенов практически невозможна | Вставка токена длиной 4096 проверена; **отказ на дубликате токена не проверен** | Принять; тест на дубликат в бэклог (или в задачу devices) |
| Нет pg_trgm-индекса | Нет: data-models §6 называет его опциональным для R1 | n/a | Принять |
| `TURNSTILE_SECRET_KEY`, `FCM_CREDENTIALS` обязательны в prod/stg | Технически верно: правило 12 запрещает дефолты для `*_KEY` и `FCM_CREDENTIALS`. **Риск по срокам:** stg не стартует, пока у Tural нет аккаунтов Cloudflare Turnstile и Firebase (D-39), хотя капча выключена (`BOOKING_CAPTCHA_ENABLED=false`) | Покрыто параметризованным тестом | Принять. Nigar стоит заранее сказать Tural, что эти ключи нужны до первого stg-деплоя (или временно ставить заглушку, если разрешит Leyla) |
| fail-closed лимитера при недоступном Redis | Безопасность: правильно. **Доступность:** при падении Redis все лимитированные маршруты (логин, OTP, онлайн-запись) отвечают 500, а `/actuator/health` по умолчанию включает redis-индикатор: health станет DOWN, и Docker HEALTHCHECK может начать перезапускать контейнер | **Теста нет**: что именно вернётся (500 по контракту, без stack trace) не доказано | Принять как решение, но нужен тест (остановить Redis-контейнер или подменить `StringRedisTemplate` и проверить 500 `INTERNAL_ERROR` по контракту). Qabil должен решить, какие индикаторы входят в liveness |
| `ddl-auto: none` | Низкий. Flyway владеет схемой; расхождение entity и таблицы всплывёт только при запросе. Сейчас единственный запрос `UserRepository` прогоняется JWT-тестами | Косвенно покрыто | Принять; когда сущностей станет больше, рассмотреть `validate` в test-профиле |
| probe-маршруты в `TestEndpoints` | Низкий: они в `src/test`, в jar не попадают; в prod-контекст не попадают (доказательство: `OpenApiContractTest` не видит `/v1/test/*`). При появлении реальных `/v1/clients`, `/v1/auth/login`, `/v1/public/masters/{slug}` контекст упадёт с ambiguous mapping, и это заставит переключить тесты на реальные эндпоинты | Хорошо | Принять. В AUTH-02/CLIENT-01/BOOKING-01 в DoD добавить: «PII-тесты AUTH-00 переведены на реальный эндпоинт» |
| jacoco без порога | Сейчас нет: отчёт генерируется, gate отсутствует | n/a | Принять; порог ввести после первых бизнес-эндпоинтов (бэклог) |

## Не проверено

- Локальный прогон тестов: Maven Central недоступен, опираюсь на лог CI того же коммита.
- HSTS на stg: только чтением конфига, теста нет.
- Поведение 405/415/406 и Redis-down: тестов нет, вживую не проверял.
- Логи хостинга и прокси (query string, IP), реальная цепочка прокси и spoofed-IP проверка: вне scope (R1-06, release-1 §8.1).
- Профиль, с которым будет запущен hosted dev: в `infra/.env.example` стоит `SPRING_PROFILES_ACTIVE=dev`, а у dev-профиля небезопасные дефолтные секреты и эфемерные JWT-ключи. `infra/railway/` пуст, фактическую настройку окружения не видел.

## В бэклог (не блокирует)

1. Тесты на отклонения: 405 → 404, 415 → 400, 406 → 400 (зафиксировать фактическое тело), Redis недоступен → 500 по контракту.
2. Тест HSTS на stg-профиле (по аналогии с prod-тестом).
3. `SchemaMigrationTest`: проверять определения индексов (`pg_indexes.indexdef`: колонки и WHERE), а не только имена; в негативных кейсах проверять имя сработавшего constraint; добавить позитивные граничные значения (`end_time = '23:45'`, duration 480/15, price 10000, buffer 30, `days_off` ровно 365 дней); тест на дубликат `fcm_token`.
4. Валидация: вложенные поля (`items[0].name`) и `@JsonProperty` с другим именем: `details.fields[].field` должен совпадать с JSON-путём.
5. `RateLimiterTest.windowStartsAtFirstHitAndExpires` использует `Thread.sleep(1700)` и зависит от реального времени (возможна нестабильность на медленном раннере). Лучше проверять PTTL ключа напрямую.
6. Интеграционный тест, что `RequestLoggingFilter` берёт `TRUSTED_PROXY_HOPS` из конфигурации (сейчас резолвер покрыт только unit-тестами).
7. Маска телефона в энкодере ловит только `+994XXXXXXXXX`. Номера без `+` (`994501234567`, `0501234567`) не маскируются. Расширить regex или явно принять как ограничение.
8. Публичные маршруты получают Spring-дефолт `Cache-Control: no-cache, no-store…`. Для `GET /v1/public/masters/{slug}` это может мешать кешированию на стороне web. Решить в BOOKING-01 (Fidan/Rufat).
9. Записать в decisions: «unknown route без токена на непубличном префиксе → 401, а не 404».
10. jacoco: ввести порог покрытия после первых бизнес-эндпоинтов.
11. `PageNotFound` пишет WARN с полным путём неизвестного маршрута. Номера в пути маскирует энкодер, но лучше понизить логгер до DEBUG.

## Что проверить на dev после деплоя (вместо чеклиста для Tural)

1. `curl -i https://<dev-api>/actuator/health` → `200`, тело только `{"status":"UP"}` без деталей; есть `X-Content-Type-Options: nosniff`; на stg ещё `Strict-Transport-Security: max-age=31536000; includeSubDomains`.
2. `curl -i https://<dev-api>/v1/me` без токена → `401`, JSON `{code:"UNAUTHORIZED", message, traceId}` из 32 hex-символов, `Cache-Control: no-store`, без stack trace; `curl -i https://<dev-api>/v1/public/nope` → `404 NOT_FOUND` в том же формате.
3. Логи хостинга после старта: нет строки `generated security password` (D-1), нет значений секретов; запрос `GET /v1/clients?query=Test` с токеном → в логах приложения и **в HTTP-логах самой платформы** нет `Test` и `query=` (release-1 §8.1: если платформа пишет query string, сообщить Nigar).
4. Preflight: `curl -i -X OPTIONS https://<dev-api>/v1/public/masters/x -H "Origin: <web-домен окружения>" -H "Access-Control-Request-Method: GET"` → `Access-Control-Allow-Origin` с этим доменом; с `Origin: https://evil.example` → 403 без ACAO. Убедиться, что `CORS_ALLOWED_ORIGINS` окружения содержит его web-хост: дефолт `https://sheasy.az` на stg заблокирует staging-сайт.
5. IP за прокси: сделать запрос с поддельным `X-Forwarded-For: 1.2.3.4` и проверить, что `ipHash` в access log совпадает с `ipHash` такого же запроса без поддельного заголовка (значит, `TRUSTED_PROXY_HOPS` выставлен правильно); заодно проверить, какой профиль активен (не `dev` с небезопасными дефолтами на публично доступном хосте). Остановка Redis на 1 минуту → лимитированные маршруты отвечают 500 по контракту; посмотреть, не перезапускает ли платформа контейнер по health.

## Повторная проверка (29.11.2026, коммит ecf0201)

Вердикт: ✅ Готово к приёмке. D-1 закрыт, новых дефектов, нарушающих AC, нет.

Проверено (код + тесты + лог CI job 141286845562, PR merge e502307 = ecf0201 в worktree; 135 тестов, 0 failures/errors/skipped):
- D-1: `@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)`; регрессионный тест в `DeployedProfileStartupTest` (нет строки, нет `InMemoryUserDetailsManager`/`UserDetailsService`). В логе CI строки `generated security password` нет.
- DB-ошибки: `SqlExceptionHelper` OFF, `logServerErrorDetail: false`; `DatabaseErrorLoggingTest` (CHECK через Hibernate, UNIQUE через JDBC) проверяет и stack trace исключения, и весь вывод. В логе CI маркеры имени (`AyselMarker*`) и тестовый номер не встречаются.
- Redis: `timeout`/`connect-timeout` 2s; `RedisUnavailableTest` с «зависшим» Redis: 500 `INTERNAL_ERROR` по контракту < 10 s, маршруты без Redis работают.
- Маска: regex энкодера покрывает `+994`/`994`/`0`, не трогает id с цифрами; `MaskingMessageJsonProvider` маскирует `kv()` в `message`; `paths` дополнены (phone, phoneNumber, name, query, email, otp, XFF, CF-Connecting-IP). Тесты в `PiiLoggingTest`.
- `ApiErrorController`: 4xx сохраняют статус (403/413 → VALIDATION_ERROR, 405 → 404), 5xx → 500; параметризованный тест + `ErrorHandlingTest` для 405/415/406.

В бэклог (новое, не блокирует):
1. `PiiMasker.maskPhone("0501234567")` → `***`, а энкодер тот же номер выводит как `050***4567`. Обе формы безопасны, но формат разный; выровнять, когда в коде появятся номера без `+994`.
2. Список чувствительных полей продублирован в `logback-spring.xml` и `MaskingMessageJsonProvider.SENSITIVE_FIELDS` (синхронизация вручную). Тест на совпадение двух списков снял бы риск расхождения.
3. Пункты 1, 7 прежнего списка «В бэклог» закрыты; остальные актуальны.
