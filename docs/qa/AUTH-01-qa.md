# QA-вердикт: AUTH-01: вход и регистрация по коду на почту, сессии, refresh, logout, лимиты (PR #29)

Проверил: Idrak (QA) · 2026-11-30
Worktree `/home/claude/wt/rufat`, HEAD `ade669b`. CI: run 46303795994, job 141474462116, `head_sha` = `ade669b`. CI проверял merge-коммит `17706a2` = `ade669b` + `origin/main` `334cd79`, и `origin/main` с тех пор не сдвинулся.
Как проверял: прочитал задачу (все AC и правила 1–20), ревью Leyla `docs/security/AUTH-01-review.md`, diff `origin/main...HEAD` (main- и test-код), лог CI-джоба. Локально не запускал: в этой сессии нет Docker, а Testcontainers без него не работают. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к merge.
Все AC покрыты содержательными тестами, в CI 305 тестов зелёные, 0 skipped.
Тесты AUTH-00 и PROFILE-06 не ослаблены. Правки Leyla R-1, L-1, L-2 и I-5 покрыты тестами.
Два AC проверены эквивалентом, потому что нужного эндпоинта ещё нет: GET /v1/me (PROFILE-01) и scrape /metrics (экспорт выключен).
Блокеров нет. 7 пунктов в бэклог.
```

## Результат CI (наблюдаемо, из лога)

`./mvnw -B -ntp clean verify`: **305 тестов, 0 failures, 0 errors, 0 skipped**, BUILD SUCCESS, Docker-образ собирается.
Все 27 классов `*Test` из `src/test` есть в логе. Не попали в лог только абстрактные базы: `AuthIntegrationTest`, `IntegrationTest`, `InfraTest`.

Новые классы AUTH-01: EmailSignInFlowTest 22, SessionFlowTest 12, EmailCodeConcurrencyTest 13, EmailCodeLimitsTest 8, ConfiguredLimitsTest 7, EmailSignInSecurityTest 4, EmailDailyCapTest 4, HttpEmailSenderTest 4, SpecSchemaContractTest 5, EmailTemplatesTest 3, LegalVersionsTest 2.

**Регрессия AUTH-00 / PROFILE-06.** Сравнил с таблицей из `PROFILE-06-qa.md`: ни в одном классе тестов не стало меньше. DeployedProfileStartupTest 40 → 46, DomainEventPublisherTest 7 → 9, BusinessContextTest 3 → 4, EntitlementServiceTest 4 → 5, остальные без изменений. Удалённых `@Test` нет. Изменились два старых теста, и ни один не ослаблен:
- `PiiLoggingTest.signInBody…`: раньше тест бил в заглушку `/v1/auth/email/start` (её убрали), теперь бьёт в настоящий эндпоинт. Пропали проверки пароля и телефона, но у настоящего эндпоинта этих полей нет. Маскирование телефона по-прежнему покрыто в `PiiMaskerTest`. Отсутствие e-mail в логах проверяется на живом пути, так что тест стал ближе к реальности.
- `DomainEventPublisherTest.catalogMatchesDataModels`: сравнение идёт по ключам, потому что CATALOG теперь хранит ещё и правила значений. Кроме того, добавлены тесты на значения (закрывает PROFILE-06 F-4).

## AC

**Validation**
- [x] `aynur@`, `aynur@gmail`, `ayn ur@gmail.com`, `aynur@gmaıl.com`, 255 символов → 400, `fields[0].field = email`, писем 0 (`EmailSignInFlowTest.invalidEmailIsValidationErrorOnEmail`). Длину 255 пересчитал: 64+1+186+4.
- [x] `  Aynur@Gmail.COM ` → 202, письмо уходит на нормализованный адрес, verify создаёт `users.email` в нижнем регистре (`emailIsTrimmedAndLowerCased`).
- [x] `locale = tr` → 400 VALIDATION_ERROR.
- [x] `12a456`, 5 цифр и дополнительно 7 цифр → 400, `field = code`.
- [x] Без `acceptedTermsVersion`, причём для существующего пользователя → 400, `field = acceptedTermsVersion`.

**Core Logic**
- [x] Новый адрес: 202, 600 / 60, ровно одно письмо, код есть в text и html, в теме кода нет, `tag = sign_in`.
- [x] Существующий адрес: тот же статус, тот же набор полей, тоже одно письмо.
- [x] Новый аккаунт: `isNewUser = true`, slug `^usta-[a-z0-9]{6}$`, `contact_phone/display_name = NULL`, booking true, buffer 0, `Asia/Baku`, free, 1 owner-членство, `business_slugs.source = random`, версии = config, `terms_accepted_at` ≈ now, `tokens_valid_after` по часам приложения. **Оговорка:** AC требует проверить это через `GET /v1/me`, но этого эндпоинта нет, он входит в PROFILE-01. Тест проверяет те же поля прямо в БД, а `signInMethods = ["email"]` проверяет как «0 строк `auth_identities`». Это эквивалентно. Через API проверить будет можно, когда появится PROFILE-01.
- [x] Существующий адрес: `isNewUser = false`, число строк users/businesses не изменилось, `last_login_at` ≈ now, событие `user.signed_in {isNewUser:false}`.
- [x] События `account.created {method:email}` и `user.signed_in {method:email,isNewUser:true}` проверены точным сравнением jsonb, `@` в properties нет.
- [x] Повторный verify → OTP_EXPIRED. Verify через 601 с → OTP_EXPIRED. Новый код через 61 с: первый → OTP_EXPIRED, второй работает.
- [x] LEGAL_VERSION_MISMATCH: в details текущие версии, users не создан. Повтор с тем же challengeId и кодом → 200, `isNewUser = true`. У существующего пользователя устаревшие версии игнорируются.
- [x] Токены: 900 / 2592000, `alg = RS256`, `kid` есть, claims ровно `sub, iat, exp, jti`, e-mail и `@` в payload нет. Access-токен принимается защищённым маршрутом.
- [x] Refresh: новая пара. Старый токен через 31 с → 401, все сессии отозваны, старые access-токены → 401 (`refreshRotatesAndLateReuseRevokesEverything`).
- [x] Повтор через 5 с → 200, у первого child `superseded = true`, другие сессии живы. Superseded child через 60 с → 401, все семьи отозваны, access → 401.
- [x] Два параллельных refresh (barrier): оба 200, `zCard(rt:user) = 1`, ровно один superseded.
- [x] 11-я сессия отзывает 1-ю. Есть и через `issue`, и через реальный email sign-in.
- [x] Logout с deviceId: токен → 401, устройство удалено, другая сессия жива, повтор идемпотентен (204). Дополнительно проверено, что чужие токен и устройство не трогаются.
- [x] Параллельная регистрация через тест-хук между lookup и insert: 1 строка users, 200, сессия выдана победителю. Второй «вызов» здесь сам хук, как и разрешает AC.
- [x] `GET /v1/public/legal`: версии из config, `Cache-Control: max-age=300, public` (порядок директив значения не имеет), схема LegalVersions. Дополнительно проверен лимит 120/мин/IP.
- [x] 20 параллельных неверных verify через API: два OTP_INVALID (2 и 1), 18 OTP_ATTEMPTS_EXCEEDED, 0 ответов 200, ≤ 3 сравнений по тест-хуку, лок с TTL ≤ 600.
- [x] 2 параллельных верных verify: один 200, второй OTP_EXPIRED, одна семья.
- [x] Параметризованные тесты по всем `CodePurpose` (4 значения, включая sign_in) для обоих сценариев, плюс отказ на чужой purpose или userId без расхода челленджа.

**Error Handling**
- [x] Повтор через 20 с → 429 OTP_RESEND_TOO_EARLY, `Retry-After` в 1..60, письмо одно.
- [x] 6-е письмо за час → OTP_SEND_LIMIT. 11-е за сутки → OTP_SEND_LIMIT, `Retry-After` > 3600, писем ровно 10.
- [x] 11-й запрос с IP за час и 31-й за сутки → 429 RATE_LIMITED.
- [x] Три неверных кода: 2 → 1 → 429 с `Retry-After: 600`. Затем start → OTP_ATTEMPTS_EXCEEDED. После лока старый челлендж мёртв, а новый start проходит.
- [x] 30 неверных кодов с IP (10 челленджей по 3) → 31-й verify → RATE_LIMITED. С другого IP тот же код проходит.
- [x] Отказ stub → 503 EMAIL_SEND_FAILED: `otp:ch:*` и `otp:mail:*` пусты, глобальный счётчик 0, счётчик на IP вырос. Verify идёт по случайному id, потому что в ответе 503 challengeId нет, а отсутствие челленджа проверено по Redis. Следующий запрос сразу отправляется: cooldown возвращён.
- [x] `EMAIL_DAILY_CAP=4`: 5-й запрос → 429, `Retry-After` = секунды до полуночи Баку (±2 с), письма нет, метрика `global_cap` +1. Часы приложения поставлены на полдень Баку, поэтому от реальной полуночи тест не зависит.
- [x] Алерты: `level=50` ровно один раз на 2-м письме, `level=100` ровно один раз на 4-м, дальше новых нет. WARN и ERROR есть.
- [x] `cfg:email_daily_cap = 10` без рестарта: через 61 с проходит. После `DEL` и ещё 61 с снова 429. Невалидные override (`abc`, `0`, `100001`, `-5`) откатываются на config.
- [x] `OTP_ADDR_HOURLY=2` → 3-е письмо → OTP_SEND_LIMIT. Дефолты сверены со спекой.
- [x] `OTP_IP_DAILY` = `0`, `abc`, `-1`, `1.5`, `""` → старт падает с текстом `OTP_IP_DAILY must be an integer >= 1`.
- [x] Метрика `auth_rate_limited_total`: +1 для `resend_too_early` и `addr_hourly` (EmailCodeLimitsTest), +1 для `global_cap` (EmailDailyCapTest). Это два класса, а не один сценарий, но каждый инкремент проверен точно.
- [x] Logout без Bearer → 401 UNAUTHORIZED. Неизвестный refresh → 401 INVALID_REFRESH_TOKEN.

**Security**
- [x] Кода нет ни в логах, ни в значениях Redis (дамп всех ключей и значений после start и verify), ни в ответах. Сырого e-mail нет в логах и Redis, маска `a***@gmail.com` в логах есть.
- [x] Refresh-токены хранятся только как SHA-256: ключи `rt:<64 hex>`, сырых токенов нет ни в ключах, ни в значениях.
- [x] Тела ответов `start` отличаются только `challengeId`. Разница медиан < 50 мс на 50 + 50 вызовов, после прогрева.
- [x] Ключи properties обоих событий ровно по каталогу.
- [x] Code review «Java не читает и не пишет обратно `attempts`»: подтверждено Leyla. Сам я посмотрел `CodeChallengeStore.VERIFY` и `EmailCodeService.verify`: Java получает от скрипта только статус и `attemptsLeft`.
- [x] Метрика имеет только метку `reason`, у `auth_code_request_total` ровно метки `purpose` и `result`. **Оговорка:** AC требует scrape-тест эндпоинта метрик, а тест читает `MeterRegistry`. Экспорт метрик наружу выключен намеренно (`exposure: health`, Leyla (6)), поэтому scrape сейчас невозможен. Проверка по реестру эквивалентна по смыслу.

**API Contract**
- [x] Ответы 200/202 проверяются по схемам спеки (`SpecSchemaContract`), ошибки по ErrorResponse (`ErrorResponseContract`). Валидатор не тривиальный: `SpecSchemaContractTest` проверяет, что лишнее поле, отсутствие обязательного, неверный тип или enum или pattern и null падают. `OpenApiContractTest` зелёный.

## Правки Leyla: покрытие тестами

| Находка | Тест | Ловит ли регресс |
|---|---|---|
| R-1 cooldown до отправки | `EmailCodeConcurrencyTest.tenParallelStartsForOneAddressSendOneEmail`: 10 параллельных start с разных IP → ровно один 202, 9 OTP_RESEND_TOO_EARLY, 1 письмо. `failedSendReleasesTheCooldown`: после 503 сразу можно снова | Да: со старым «GET, потом SET после отправки» прошли бы несколько |
| L-1 вилка семьи | `SessionFlowTest.retryOfParentWhoseChildWasAlreadyRotatedIsReuse`: T0→T1→T1a, T0 через 5 с → 401, T1a, другая семья и access → 401 | Да, ровно сценарий Leyla |
| L-2 только https | `DeployedProfileStartupTest.httpAdapterWithPlainHttpUrlFailsStartup` (stg, prod) | Да |
| I-5 длина токена | `SessionFlowTest.overlongRefreshTokenIsInvalidAndLogoutStaysIdempotent`: 65 символов → 401, logout 204, число ключей Redis не изменилось | Да |

## Отклонения Rufat: оценка

1. **Cooldown через Lua по часам приложения вместо `SET NX`.** Атомарность та же: проверка и запись идут одним скриптом. Ключ получает и реальный `PX 60000`. Release удаляет ключ, только если значение совпадает со своим. Плюс решения в том, что тесты двигают часы и не ждут реальные 60 с. Риска не вижу. ОК.
2. **Лимиты на адрес держатся через cooldown.** Проверка 5/ч и 10/сут остаётся «посмотреть, потом записать», но параллельно в отправке может быть не больше одного запроса на адрес + purpose. Значит, превышение не больше 1 письма на каждый purpose. Сейчас purpose один (`sign_in`), то есть максимум +1 письмо. Когда появятся AUTH-03 и PROFILE-04, теоретически до +4 на адрес, но эти purpose доступны только под авторизацией и с `OTP_USER_DAILY`. Риск низкий. ОК, см. бэклог п.2.
3. **I-5: 401 в сервисе вместо `@Size` → 400.** В `specs/api.openapi.yaml` у `refreshToken` нет `maxLength`, поэтому 401 INVALID_REFRESH_TOKEN не противоречит контракту и совпадает с правилом «неизвестный токен → 401». Для клиента это даже проще: один исход. ОК.
4. **Покрытие ≥ 80 % не измерено.** JaCoCo в CI строит отчёт (87 классов), но порога нет, и отчёт не выгружается в артефакты, так что цифры я не видел. Риск оцениваю как **низкий** для этого PR. Каждый публичный путь auth (5 эндпоинтов, все ветки Lua-скриптов VERIFY / ROTATE / CLAIM / RELEASE, все 11 `reason`, кроме `user_daily`, `social_ip` и `logout_all`, которые принадлежат AUTH-02/03/04) прогоняется интеграционными тестами на настоящих Redis и Postgres. Непокрытыми скорее остаются ветки обработки ошибок инфраструктуры. Само требование 80 % без порога в CI не проверяется вообще. Это долг процесса, а не дефект PR, см. бэклог п.1.

## Дефекты

Блокирующих нет. Новых дефектов, нарушающих AC, не нашёл.

## Не проверено

- **Локальный прогон.** Docker в сессии недоступен, поэтому опираюсь на лог CI (наблюдаемо: 305 / 0 / 0 / 0 skipped на `ade669b`).
- **Цифра покрытия.** Отчёт JaCoCo не выгружается.
- **Настоящий почтовый провайдер, доставляемость, SPF/DKIM.** Провайдера ещё нет (R1-06).
- **Поведение на dev-стенде** (реальные IP за прокси, `TRUSTED_PROXY_HOPS`, Redis не в Cluster). См. пункты ниже.
- **Тест медианы задержки** опирается на реальное время (wall-clock). Порог 50 мс щедрый, но на перегруженном раннере тест теоретически может мигать. Пока ни разу не падал.

## В бэклог (не блокирует)

1. CI: порог JaCoCo (например, 80 % line на пакет `app.sheasy.auth`) и выгрузка отчёта в artifacts (Qabil).
2. AUTH-03 / PROFILE-04: тест «параллельные start по разным purpose на один адрес» и решение, допустимо ли превышение до +1 письма на purpose.
3. PROFILE-01: в его AC продублировать проверку нового аккаунта через `GET /v1/me` (поля из AUTH-01 AC Core Logic, `signInMethods = ["email"]`).
4. Когда Qabil включит экспорт метрик: scrape-тест `/actuator/prometheus` на метку `reason`.
5. Leyla I-6: проверять ASCII до `toLowerCase` (знак Кельвина `K` U+212A сейчас превращается в `k` и проходит). Тест: `aynur@Kapital.az` → 400.
6. Мелочь в тестах: проверки «access-токен после reuse → 401» смотрят только статус, без `code = UNAUTHORIZED`. Стоит добавить `assertError`.
7. Граница grace ровно 30 с (сейчас покрыто 5 с и 31 с) и граница 254/255 символов e-mail (сейчас только 255): добавить граничные тесты.

## Что проверить на dev после деплоя (Nigar / Qabil, 3–5 мин)

Мобильного клиента пока нет, поэтому проверка идёт через curl или Postman с `EMAIL_PROVIDER=stub` или реальным провайдером команды. Реальные письма отправлять только на адреса команды.

1. `GET /v1/public/legal` → 200, обе версии, заголовок `Cache-Control: public, max-age=300` (проверить, что прокси или CDN его не переписывает).
2. `POST /v1/auth/email/start` на адрес команды → 202, письмо с 6-значным кодом. Повтор сразу → 429 OTP_RESEND_TOO_EARLY с `Retry-After`. В логах dev только `a***@…`, ни кода, ни адреса.
3. Verify с этим кодом и версиями из шага 1 → 200 `isNewUser = true`. Второй verify тем же кодом → 400 OTP_EXPIRED. Вход тем же адресом ещё раз → `isNewUser = false`.
4. `POST /v1/auth/refresh` → новая пара. Старый refresh через минуту → 401, после этого и новый refresh, и access → 401 (все сессии отозваны).
5. Лимит на IP за прокси: 11 start с одной машины на разные адреса → 11-й 429 RATE_LIMITED. Если 429 приходит раньше или все запросы проходят, значит, IP клиента определяется неверно (`TRUSTED_PROXY_HOPS`). Заодно убедиться, что Redis на dev не в режиме Cluster (Leyla I-2).
