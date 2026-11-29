# QA-вердикт: PROFILE-06 — схема business / members / entitlements / domain_events (PR #27)

Проверил: Idrak (QA) · 2026-11-29
Worktree `/home/claude/wt/rufat`, HEAD `7a84256`. CI: Backend CI, run 46270998032, job 141371653644, `head_sha` = `7a84256`.
Как проверял: прочитал задачу (все AC и правила 1–10), `specs/data-models.md` §12–§13, ревью Leyla, diff `origin/main...HEAD` (main- и test-код), лог CI-джоба. Локально не собирал: Maven Central в этой сессии недоступен. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (merge).
Все AC покрыты тестами, тесты зелёные в CI, 0 skipped. Тесты AUTH-00 не ослаблены.
Правки F-1/F-2/F-3/F-5 покрыты тестами. Блокеров нет. 6 пунктов в бэклог.
Пользовательского поведения нет, чеклист для Tural не нужен.
```

## Результат CI (наблюдаемо, из лога)

`./mvnw -B -ntp clean verify`: **211 тестов, 0 failures, 0 errors, 0 skipped**, BUILD SUCCESS, Docker-образ собирается.
0 skipped важно: в `DeployedProfileStartupTest` есть `assumeTrue`.

| Класс | Тестов |
|---|---|
| SchemaMigrationTest | 55 |
| DeployedProfileStartupTest | 40 |
| JwtAuthenticationTest | 17 |
| ErrorHandlingTest | 13 |
| PiiLoggingTest | 12 |
| ClientIpResolverTest | 12 |
| ApiErrorControllerTest | 11 |
| LogoutPathVariantsTest | 9 |
| HeadersAndCorsTest | 7 |
| DomainEventPublisherTest | 7 |
| PiiMaskerTest | 5 |
| LogbackConfigurationTest, EntitlementServiceTest, OpenApiContractCheckerTest | по 4 |
| BusinessContextTest, RateLimiterTest | по 3 |
| DatabaseErrorLoggingTest, RedisUnavailableTest | по 2 |
| OpenApiContractTest | 1 |

## AC

**Validation**
- [x] `users_email_ck`: `Aynur@gmail.com`, `aynur@` и ещё `aynur@gmail` отклоняются. Тест `SchemaMigrationTest.rejectsRowsViolatingSpecConstraints` проверяет **имя** нарушенного constraint. В AUTH-00 проверялся только факт ошибки, так что тест стал строже. Проверка идёт через `UPDATE`, а не `INSERT`, но это тот же CHECK.
- [x] `businesses_contact_phone_ck`: `+99450123456` и `0501234567` отклоняются; `NULL` и `+994121234567` принимаются (`acceptsValidRows`).
- [x] Второй owner отклоняется через `business_members_owner_uq`, `manager` через `business_members_role_ck`, повторное членство через `business_members_pk`.
- [x] `auth_identities`: дубль `(provider, provider_subject)` отклоняется, `facebook` тоже; дополнительно проверено `(user_id, provider)`.
- [x] `Booking-Created` и `booking` отклоняются через `domain_events_event_type_ck`.

**Core Logic**
- [x] Ровно 15 таблиц (`containsExactlyInAnyOrder` по `information_schema.tables`). `master`/`phone_number` нет нигде, кроме `clients.phone_number`. В индексах `master` тоже нет.
- [x] Удаление бизнеса: 0 строк во всех 10 таблицах. `business_slugs` остаётся с `business_id IS NULL`, пользователь остаётся. FK-действия сверены по `pg_constraint`, `businesses_slug_fk` deferrable.
- [x] Удаление пользователя: `auth_identities`, `devices`, `business_members` удаляются. Бизнес остаётся, а `domain_events.actor_user_id` становится NULL. Бизнес остаётся по D-59: это Leyla F-6, перенесено в PROFILE-04.
- [x] `iat` < `tokens_valid_after` → 401; `iat` в ту же секунду → 200. Добавлен граничный тест «на 1 секунду раньше» → 401. Проверено на `/v1/test/secure`: это один представитель «любого защищённого маршрута», фильтр общий.
- [x] `BusinessContext`: одно членство → свой `businessId` и `owner`, чужой бизнес не попадает. Без членства → 401 `UNAUTHORIZED` по контракту `ErrorResponse` и с `Cache-Control: no-store`. Отдельно проверено, что членство пропадает после удаления бизнеса.
- [x] `EntitlementService.isEnabled`: без строки возвращается default (оба значения). Валидная строка возвращает `true`/`false`. Истёкшая и ещё не начавшаяся строка возвращают default. Строка другого бизнеса не применяется.
- [x] `DomainEventPublisher`: при rollback строки нет. Вне транзакции бросается `IllegalTransactionStateException` (`MANDATORY`). Ключ не из allow-list даёт IAE: имя ключа в сообщении есть, значения нет. Неизвестный тип даёт IAE. Каталог в коде сверяется с таблицей в data-models §13; CI запускается и при изменении `data-models.md`.

**Error Handling**
- [x] `prod` не стартует без каждой переменной из `REQUIRED_IN_DEPLOYED` (параметризованный тест), и ошибка называет переменную. `smsIsNoLongerRequired` фиксирует, что `EMAIL_PROVIDER`, `GOOGLE_CLIENT_IDS`, `APPLE_PRIVATE_KEY` и `APPLE_TOKEN_ENC_KEY` есть в списке, а `SMS_*` нет. Это не даёт тесту молча сузиться. Значения секретов в ошибку не попадают (`errorDoesNotPrintSecretValues` расширен ключами Apple).

**Security**
- [x] E-mail в логе. Свободный текст: `a***@gmail.com`. `kv("email", …)`: `***`. Это **строже**, чем написано в AC (там `a***@gmail.com`), и соответствует правилу 6: `email` есть в списке чувствительных полей. Полного адреса в выводе нет. Формулировку AC надо поправить, см. бэклог.
- [x] `apple_refresh_token_enc`, `email` и все остальные поля правила 6 есть в списке. `LogbackConfigurationTest` проверяет, что `<paths>` и `SENSITIVE_FIELDS` совпадают, и что в списке есть добавления PROFILE-06. `PiiLoggingTest` проверяет маскирование каждого поля на маркерах.

**API Contract**
- [x] `OpenApiContractTest` (в `mvn verify`) зелёный: эндпоинтов не добавлено, недокументированных операций нет. Тест идёт против `specs/api.openapi.yaml` **0.5.0**, а не 0.4.0, как написано в AC: в эту ветку влит main с #28. Это ожидаемо.

## Тесты AUTH-00 при переходе на новую схему

Все удалённые тесты заменены переименованными эквивалентами. `@Disabled` и новых пропусков нет. Единственный новый `assumeTrue` стоит в `prodFailsToStartWithRealEmailProviderWithoutApiKey`, и в CI он не сработал.
- `PiiLoggingTest`: `loginPasswordAndPhoneAreNotLogged` (`/v1/auth/login`) заменён на `signInBodyIsNotLoggedAndEmailAndPhoneAreMasked` (`/v1/auth/email/start`). Все старые проверки остались: `Secret123` и `501234567` не попадают в лог, `+99450***4567` есть. Добавлены проверки e-mail. Новый маршрут тоже публичный (в allow-list), поэтому запрос проходит ту же цепочку фильтров. **Не ослаблен.**
- `JwtAuthenticationTest`: password → tokens_valid_after, логика та же. Добавлены тест «−1 с», «неизвестный `/v1/auth/*` → 401» и «5 публичных auth-маршрутов ≠ 401».
- `SchemaMigrationTest`: проверка нарушений стала строже (сверяется имя constraint). Каскад удаления аккаунта разделён на два теста: удаление бизнеса и удаление пользователя.
- `DatabaseErrorLoggingTest`: `master_profiles` заменены на `createBusiness`, проверки не менялись.
- Фикстура `createUser` больше не зависит от случайного телефона: e-mail строится из UUID, коллизий нет.

## Правки по ревью Leyla

- **F-1** (ReDoS/StackOverflow): регекс заменён на вариант без повторяемой группы. Тест `hostileValuesAreLoggedAndMaskedOnSmallStack`: 8 KB враждебного значения в сообщении и в `kv("path", …)` на потоке со стеком 256 KB. Тест проверяет и отсутствие `Throwable`, и **наличие замаскированной строки** в выводе. Значит, регрессия поймается, даже если logback проглотит ошибку внутри себя. Покрыто.
- **F-2** (ведущие `. _ % + -`): `emailsStartingWithSymbolsAreMasked`, все 5 символов. Плюс негативный тест `notAnAddressIsLeftAsIs` (`a@b`, `x@localhost`, `traceId=ab12@x`). Покрыто.
- **F-3** (регистр `stub`): в prod запрещён `stub` в любом регистре и с пробелами (4 значения). В stg запрещено всё, что не подходит под `^[a-z][a-z0-9-]*$` (4 значения). Stg + stub без API-ключа стартует. Покрыто тестами в рамках того, что реализовано.
- **F-5** (`deviceId`): поле есть в обоих списках; `PiiLoggingTest` проверяет маркер `DevMarker7`. Покрыто. `displayName` не добавлен: Leyla предлагала его по желанию.

## Известные отклонения Rufat: оценка риска

1. **`Feature` сделан интерфейсом, а не enum.** Риск: нет. Пустой enum нельзя расширить тестовым значением, интерфейс — нормальный способ выполнить правило 8. Побочный эффект: формат ключа (`^[a-z][a-z0-9_.]{2,63}$`) в коде не проверяется, проверяет только CHECK в БД при вставке. Если при чтении придёт неверный ключ, вернётся default. Надо поправить формулировку в data-models §12 (там «code enum»).
2. **`limit()` возвращает NULL из действующей строки** и не подставляет default. По data-models §12 `NULL` значит «не считается». Значит, строка без `limit_value` для фичи со счётчиком (default 1) превратит её в «без счёта», и вызывающий код может понять это как «без лимита». Сейчас риска нет: в production нет ни одной `Feature`, и `limit()` никто не вызывает. Но **тестом это поведение не закреплено**: в `validRowOverridesTheDefault` у строки с `limit_value = NULL` default тоже NULL. Нужно решение Sergei (аналитик) о семантике и тест до первой фичи со счётчиком.
3. **F-3 без сверки имени провайдера до AUTH-01.** Опечатка вроде `postmrak` в stg/prod пройдёт guard и сломается только при первой отправке письма. Сейчас риск низкий: реализации `EmailSender` ещё нет, отправлять нечего. Нужен AC в AUTH-01: неизвестное значение `EMAIL_PROVIDER` → отказ старта. Отдельно: проверка `!STUB.equals(trim())` для API-ключа после format-guard фактически точная, потому что пробелы и верхний регистр туда не доходят.

## Дефекты

Нет.

## Не проверено

- Локальный прогон `./mvnw clean test`: Maven Central недоступен. Опираюсь на лог CI для того же коммита.
- F-1 end-to-end через Tomcat с длинным URL: тест проверяет сам логгер, а не путь HTTP → `RequestLoggingFilter`. Механизм тот же (`kv("path", …)`), поэтому считаю это достаточным.
- `BusinessContext` при >1 членстве (→ `IllegalStateException` → общий 500): тестом не покрыто, проверил только чтением кода.

## В бэклог (не блокирует)

1. Sergei (аналитик): поправить формулировки AC PROFILE-06. В Security для `kv("email")` ожидается `***`, а не `a***@`. В API Contract версия 0.5.0. В data-models §12 `Feature` — интерфейс, реализуемый enum'ами.
2. Sergei + Rufat: семантика `limit()` при `limit_value = NULL` в действующей строке. Сделать NULL или default, закрепить тестом до первой фичи со счётчиком.
3. AUTH-01: неизвестный `EMAIL_PROVIDER` → отказ старта (Leyla F-3, вторая половина) + тест.
4. Тест: пользователь с двумя членствами → 500 без деталей в теле (инвариант R1, `BusinessContext`).
5. AUTH-01: `tokens_valid_after` выставлять из `Clock` приложения (Leyla F-7). PROFILE-04: AC про удаление бизнеса вместе с аккаунтом (Leyla F-6).
6. Первая задача, которая публикует события: проверять значения properties, не только ключи (Leyla F-4).
