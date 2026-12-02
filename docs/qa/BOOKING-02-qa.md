# QA-вердикт: BOOKING-02: онлайн-запись клиента (`POST /v1/public/masters/{slug}/bookings`) (PR #74)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/rufat`, ветка `feat/BOOKING-02`. Фича: Rufat, `0673dd6`, `3702bbe`. Leyla ⚠️ (`docs/security/BOOKING-02-review.md`, `54e48f3`), F-1 и F-8 закрыты в `1c45573`. F-2…F-7, F-9 вынесены в TECH-19/20 или приняты. QA-тесты: `681df32`, `8eab2d2`. Этот отчёт: следующий коммит.
CI: на `1c45573` run 46898465550: 1182 теста, зелёный. На `681df32` run 46900596152 упал: 2 моих теста не учли, что `TestClock` идёт (это ошибка тестов, не кода), исправлено в `8eab2d2`. На `8eab2d2` run 46901957727: **1199 тестов, 0 упавших, 4 пропущены** (`@Disabled`, были и раньше; 1182 + 17 новых QA), `conclusion = success` (наблюдаемо через `gh api`, лог job). В логе этого run нет `Markerova` и `9137246` (маркеры из теста логов): 0 совпадений.
Как проверял: задача `specs/tasks/R1/BOOKING-02-create-online-booking.md` (включая «Notes from reviews»), `specs/release-1.md` §6.12–6.13, OpenAPI 0.5.0 (`PublicBookingConfirmation`, `ErrorResponse`), `data-models.md` §10, §14, отчёт Leyla, код `PublicBookingsController`, `CreatePublicBookingRequest`, `PublicBookingService`, `BookingIdempotency`, `OnlineBookingWriter`, `OnlineBookingRepository`, `MobilePrefixes`, `PersonName`, `ClientResolver`, `AppointmentService.createOnline`, `SlotEngine` (D-80), `GlobalExceptionHandler`, все тесты Rufat. Локально не запускал: Maven Central закрыт. Тесты прогонял в CI. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC BOOKING-02 покрыты тестами. Дефектов, нарушающих AC, нет.
F-1 и F-8 Leyla на месте (PublicBookingRedisFailureTest). D-80 работает, тесты BOOKING-01 зелёные без изменений.
```

## AC → тест

Тесты Rufat: `PublicBookingApiTest` (25), `PublicBookingConcurrencyTest` (3 × 20 прогонов), `PublicBookingRedisFailureTest` (3), `PublicMasterCaptchaTest` (6), `MobilePrefixesTest` (3), `TurnstileVerifierTest` (3), `SlotEngineTest` (+2, D-80), `DeployedProfileStartupTest` (+капча), `PublicPiiToStringTest`. Тесты QA: `PublicBookingQaApiTest` (17, integration).

**Validation**
- [x] Нет / кривой `Idempotency-Key` или `X-Device-Id` → 400 `VALIDATION_ERROR` (`missingOrMalformedHeadersAreValidationErrors`).
- [x] `A`, `Ali123`, `http://x.az` → 400, поле `clientName` (`invalidNamesAreValidationErrorsOfClientName`, плюс `a@b.az` и 61 символ).
- [x] `+994121234567` → 400 `PHONE_NOT_ALLOWED`; префикс `12` в конфиге → разрешён без правки кода (`landlinePrefixIsPhoneNotAllowed`, `MobilePrefixesTest.addingAPrefixInConfigAllowsItWithoutCodeChange`). Тест конфига unit, не HTTP: достаточно, код читает только список.
- [x] `consentAccepted = false` → 400 `CONSENT_REQUIRED` (`consentMustBeTrue`).

**Core Logic**
- [x] Одна строка `domain_events` `booking.created {source, durationMinutes, leadTimeMinutes}`, `entity_id` = запись, `actor_user_id = NULL`, без данных клиента (`domainEventInTheTransactionHasNoClientData`).
- [x] `contact_phone = NULL` → 409 `BOOKING_UNAVAILABLE` (`masterNotReadyOrDisabledIsBookingUnavailable`).
- [x] Свободный слот → 201 `confirmed`; мастер в `GET /v1/appointments/{id}` видит `online`, `scheduled`, снимок услуги (`freeSlotIsBookedAndShownToTheMasterAsOnline`). QA: та же запись есть в `GET /v1/appointments?from&to` (`bookingLinksToTheKnownClient…`).
- [x] Новый номер → клиент с `clientName`; «Leyla» + «Aysel» → клиент остаётся «Leyla», `bookedName = Aysel` (`existingPhoneKeepsTheClientNameAndStoresBookedName`).
- [x] Повтор с тем же ключом и телом → тот же 201, одна запись (`replayReturnsTheSameBody…`).
- [x] Ровно одно событие `BookingCreated` (там же, `ApplicationEvents`).
- [x] В `online_bookings` не NULL: три хеша, `consent_accepted_at`, `privacy_policy_version`, `locale` (`onlineBookingRowHoldsHashesAndConsentOnly`).
- [x] Перерыв или выходной → 409 `SLOT_UNAVAILABLE` (`breakDayOffOffGridAndLeadTimeAreSlotUnavailable`).
- [x] В 201 есть `master.phoneNumber`, нет ссылки и токена отмены (`freeSlotIsBooked…`: точный набор полей).

**Error Handling**
- [x] 10 параллельных на один слот → ровно один 201, 20 прогонов (`tenParallelBookingsOfOneSlotGiveExactlyOne201`). Также онлайн против ручной записи и против выходного.
- [x] `10:05` и внутри lead time → 409 (`breakDayOff…`).
- [x] Запись выключена → 409 `BOOKING_UNAVAILABLE`.
- [x] Тот же ключ, другое тело → 409 `IDEMPOTENCY_CONFLICT`.
- [x] `website = "x"` → 422, строк нет (`honeypotIsRejectedAndStoresNothing`).
- [x] L1: 3-я будущая → 429 (`l1ThirdFutureBookingOfOnePhoneWithOneMaster`).
- [x] L2 и L3: 6-я за 24 ч → 429, через 24 ч снова 201 (`l2AndL3SixthBooking…`).
- [x] L4: 11-й POST за час → 429, IPv6 по /64 (`l4EleventhPostFromOneIpInAnHour`).
- [x] L5: 21-я → 429, один WARN `booking_master_daily_limit` (`l5TwentyFirstBookingOfAMasterLogsOneWarning`).
- [x] L7: 4-я с IP у мастера → 429, у другого мастера → 201 (`l7FourthBooking…`).
- [x] Единый ответ L1–L5, L7: нет `details`, `BOOKING_LIMIT_REACHED`, `Retry-After: 3600`, тела равны без `traceId` (`everyLimitGivesTheSameAnswer`). QA: **все заголовки** тоже одинаковы (кроме `Content-Length`, который зависит только от длины `traceId`) (`everyLimitGivesTheSameStatusBodyAndHeaders`; L4 там через дневное окно 30/24 ч, у Rufat через часовое).
- [x] Капча включена: нет токена, `success=false`, таймаут (+ `captcha_verify_error`), `success=true` (`PublicMasterCaptchaTest`).
- [x] Капча выключена → токен игнорируется, siteverify не вызывается (`PublicMasterCaptchaTest.captchaRequiredFollowsTheFlag` и тесты с флагом по умолчанию).
- [x] Replay при включённой капче не вызывает siteverify (`replayDoesNotCallSiteverifyAgain`).

**Security**
- [x] В `online_bookings` только 64-hex хеши, нет `+994`, номера, device id, IP, имени (`onlineBookingRowHoldsHashesAndConsentOnly`).
- [x] В логах нет имени, телефона (даже маски), `captchaToken`, `X-Device-Id`, ключа, хешей; лимит — только `limit=`, `masterId` (`logsCarryNoClientDataDeviceIdKeyOrToken`).
- [x] Известный и новый номер → одинаковые статус и форма (`existingPhoneKeeps…`).
- [x] Падение push (слушателя) не меняет 201 (`failingListenerDoesNotChangeThe201`).
- [x] `TURNSTILE_SECRET_KEY`: без него старт при флаге `false`, падение при `true` (`DeployedProfileStartupTest`, `prodFailsToStartWithCaptchaOnAndNoTurnstileSecret`).

**API Contract**
- [x] Каждый 201 сверяется с `PublicBookingConfirmation`, каждая ошибка — с `ErrorResponse` (`created()` / `error()` в `BookingTestBase` → `SpecSchemaContract`, `ErrorResponseContract`). В AC написано «OpenAPI 0.4.0», в репозитории 0.5.0 (см. «В бэклог»).

**Notes from reviews**
- [x] PROFILE-05 F-3: блокировка до проверки слота, гонка «выходной против записи» 20 прогонов (`dayOffAgainstOnlineBookingNeverLeavesAHiddenBooking`).
- [x] BOOKING-01 F-5: готовность перепроверяется под блокировкой (по коду `OnlineBookingWriter.create`: `lockBusiness` → `publicProfile`).
- [x] D-80: запись вчера 23:00–23:50 с буфером 30 закрывает 00:00 и 00:15, открыт 00:30, и в `/slots`, и в POST (`appointmentOfThePreviousDayBlocksThroughItsBuffer`, `SlotEngineTest.appointmentOfAnotherDayBlocksThroughItsBuffer`, `appointmentsAreReadWithTheBufferAroundTheRange`). **BOOKING-01 не сломан:** `SlotEngineQaBoundaryTest` (10), `PublicMastersQaApiTest` (8), `PublicMastersApiTest` (20) зелёные без единой правки в этом PR. Единственный изменённый тест BOOKING-01 — `appointmentOfAnotherDayDoesNotBlock`: он закреплял поведение, которое D-80 сознательно отменил.

## Принятые отклонения (сверено)

| Отклонение | Что проверил |
|---|---|
| Ключ `booking:l5:alert:{businessId}` | В ключе только UUID; WARN один раз за 24 ч (`l5TwentyFirst…`); сбой Redis на нём не меняет 429 (`redisDownForTheL5AlertKeepsThe429`) |
| `TURNSTILE_SECRET_KEY` обязателен только с капчей | `DeployedProfileStartupTest` |
| L2/L3 могут превыситься на 1–2 при параллели к разным мастерам | Не тестировал отдельно: это принятый риск (Leyla F-4) |
| Порядок: валидация → идемпотентность → L4 → honeypot → капча → slug | По коду `PublicBookingService.book`; honeypot считается в L4 (`l4Eleventh…` набирает лимит honeypot-запросами) |

## Граничные кейсы из запроса Nigar

Тесты QA — `PublicBookingQaApiTest`. Результаты наблюдаемы в CI.

| Кейс | Результат | Тест |
|---|---|---|
| последний свободный слот дня | ручная запись 10:00–17:00 → в `/slots` только `17:00`; бронь → 201; после неё день пуст, 17:00 и 17:15 → 409 | `lastFreeSlotOfTheDayIsBooked…` |
| lead time 60 и 59 мин | сейчас 11:59:59.5 → 13:00 (60 мин + ≤ 0,5 с) → 201; сейчас 12:01 → 13:00 → 409, 13:15 → 201. Ровно 60:00 проверено unit-тестом BOOKING-01 (часы в API-тестах идут, заморозить нельзя) | `leadTimeIsInclusive…`, `SlotEngineQaBoundaryTest.leadTimeIsInclusive…` |
| последний день горизонта | сегодня 11-30: 12-30 17:00 → 201, 12-31 10:00 → 409 | `lastDayOfTheHorizon…` |
| клиент с тем же номером уже есть (CLIENT-01) | клиентов по-прежнему 2, имя «Leyla» не перезаписано, `bookedName = Aysel`; `last_activity_at` поднялся до момента брони; в `GET /v1/clients` «Leyla» встала первой (перед более свежей «Nərgiz»); в `GET /v1/appointments` запись `online`, `scheduled`, `client.name = Leyla` | `bookingLinksToTheKnownClient…` |
| то же имя в другом регистре AZ | «İlkin Əliyev» в книге, ввели «ilkin əliyev» → `bookedName = NULL` | `azerbaijaniCaseOfTheSameName…` |
| `0551112233` | 400 `VALIDATION_ERROR` `clientPhone` (по спеке нормализации нет, только `^\+994[0-9]{9}$`). Также `994…`, с пробелами, с `-`, 8 и 10 цифр | `phoneFormatsAndPrefixes` |
| префикс не из списка | `+99412…`, `+99440…`, `+99418…` → 400 `PHONE_NOT_ALLOWED` без `details`; `+99410…`, `+99470…` → 201 | `phoneFormatsAndPrefixes` |
| `clientName` с NBSP, `ə`, апострофом | NBSP внутри и по краям схлопывается → «Aysel Məmmədova», «Ülviyyə Ağayeva»; «O'Neil Şəhla-Nur» → 201; «Ə» + NBSP → 400 (1 буква). **Типографский апостроф `’` → 400** (см. «В бэклог» п. 1) | `namesWithNbsp…` |
| `locale` вне az/ru/en | `de`, `AZ`, `az-AZ`, `""` → 400 поле `locale`; нет поля → 400; `az`, `ru`, `en` → 201 | `localeOutsideAzRuEn…` |
| тот же `Idempotency-Key` с другого устройства и IP | replay: тот же 201 побайтно, одна запись, одна строка `online_bookings`. Это по спеке: хеш строится по телу, заголовки в него не входят | `sameKeyFromAnotherDevice…` |
| replay через 23 ч 59 мин и 24 ч 01 мин | TTL ключа после 201 = 86 340…86 400 с. Остаток 60 с → тот же 201. После истечения → новая попытка → 409 `SLOT_UNAVAILABLE` (слот занят собственной записью), записей по-прежнему 1. Время Redis не двигал: истечение имитировано `EXPIRE` | `replayJustBeforeAndAfterTheTtl` |
| параллельно два запроса с одним ключом | оба 201 с одинаковым телом, одна запись (10 прогонов) — правило 6 «второй ждёт ≤ 5 с» | `parallelRequestsWithOneKey…` |
| L1: после отмены мастером снова можно | 2 будущих → 3-я 429; мастер отменяет через `POST /v1/appointments/{id}/status` → 3-я 201 → 4-я снова 429 | `l1IsFreedWhenTheMasterCancels…` |
| L1 не считает `completed`/`no_show` и прошлые | 1 `completed` + 1 `no_show` (будущие) + 2 прошлых `scheduled` → две новые 201, третья 429 | `l1CountsOnlyScheduledFutureBookings` |
| honeypot с пробелом | `" "` → 422, ничего не создано (спека: «non-empty»); без поля → 201 | `honeypotWithASpaceIsRejected` |
| услугу деактивировали в ту же секунду | у мастера есть вторая услуга, чтобы он оставался «готов». После деактивации → 404 `SERVICE_NOT_FOUND`. Гонка PATCH vs POST, 20 прогонов: либо 404 и ничего не создано, либо 201 со снимком «Manikür»; 500 нет ни разу | `deactivated…`, `deactivationRacing…` |
| запись видна мастеру | `GET /v1/appointments` и `GET /v1/clients`: см. строку CLIENT-01 выше | `bookingLinksToTheKnownClient…` |
| единый ответ на лимиты | статус, тело без `traceId` и все заголовки совпадают для L1, L2, L3, L4, L5, L7 | `everyLimitGivesTheSameStatusBodyAndHeaders` |

## Дефекты

Нет (по AC).

## Не проверено

- **Ровно 60:00 lead time по HTTP.** Тестовые часы идут, поэтому в API проверено «60 мин + ≤ 0,5 с». Точная граница — unit-тест BOOKING-01 (зелёный).
- **Реальное истечение TTL 24 ч.** Время Redis не двигается. TTL проверен значением, истечение — через `EXPIRE`.
- **L2/L3 при параллели к разным мастерам.** Принятое отклонение, отдельного теста нет.
- **Реальный Cloudflare siteverify.** Ключей нет (D-39), только мок.
- **Метрики `booking_limit_total`, `booking_honeypot_total` в Prometheus.** В коде счётчики `booking.limit` и `booking.honeypot`. Имена в Prometheus выведены из соглашения Micrometer, `/actuator/prometheus` не смотрел.
- **Нагрузка** (очередь на `FOR UPDATE` при всплеске к одному мастеру): не мерил.
- **Локальный прогон**: Maven Central закрыт, только CI.
- **Free vs Pro, light/dark, AZ/RU/EN, без сети**: задача только backend, правила одинаковы для Free и Pro. Проверка — вместе с UI-10 (чеклист ниже).

## В бэклог (не блокирует)

1. Sergei (аналитик) и Fidan (web), UI-10: iPhone по умолчанию заменяет `'` на `’` (Smart Punctuation). Имя вроде «O’Neil» получает 400. Предлагаю на backend в `PersonName.normalize` переводить `’` и `ʼ` в `'` (или то же на странице). Наблюдаемо: тест `namesWithNbsp…`.
2. Sergei (аналитик): имя вида `www.casino.az` проходит правило (буквы и точки), а §6.13 rule 1 запрещает только `http`. Имя попадает в push мастеру. Риск низкий, решить: запрещать ли `www` и `.<tld>`. Вывод по коду regex, тестом не проверял.
3. Sergei (аналитик): в AC указан «OpenAPI 0.4.0», актуальная версия 0.5.0. Поправить текст задачи.
4. Fidan (web), UI-10: новый `Idempotency-Key` на каждую попытку записи, повтор после сетевой ошибки — с тем же ключом. Если ответ потерян дольше 24 ч или Redis не сохранил ответ (Leyla F-1), повтор вернёт 409 `SLOT_UNAVAILABLE` на собственную запись. Текст 409 должен предлагать позвонить мастеру.
5. Sergei (аналитик), к сведению: replay в течение 24 ч отдаёт сохранённый `confirmed`, даже если мастер уже отменил запись; тот же ключ с другого устройства тоже получает replay. Обе вещи по спеке, утечки нет (нужно знать ключ и всё тело). Записать в спеку явно.
6. Rufat (backend), к сведению: деактивация услуги не берёт блокировку бизнеса. Гонка безопасна (результат как при любом порядке, тест 20 прогонов), но в отличие от выходных запись может появиться на услуге, которая через миллисекунды стала неактивной. Это так же, как у ручных записей, менять не нужно.

## Чеклист для Tural (3–5 мин, на телефоне)

Делается вместе с UI-10, когда будет страница `sheasy.az/<slug>`. Нужны два телефона: твой (приложение мастера) и второй (как клиент).

1. На втором телефоне открой `sheasy.az/<твой-slug>`, выбери услугу и время, введи имя «Aysel» и номер `+99450…`, отметь согласие, нажми «Yazıl» → видно «Вы записаны»: услуга, дата, время и твой номер телефона для связи. Кнопки «отменить» нет.
2. Открой приложение мастера → запись есть в календаре на это время, пришёл push с именем клиента.
3. Снова открой страницу → это время пропало из списка.
4. Запишись с того же номера ещё на одно время → получилось. Попробуй третий раз → вежливое сообщение «лимит», без подробностей, почему.
5. Отмени в приложении одну из этих записей → с этого номера снова можно записаться.
6. Введи номер, который уже есть у тебя в клиентах, но с другим именем → в карточке клиента осталось твоё имя, у записи видно имя, которое ввёл клиент.
7. Введи номер `0501234567` или городской `+99412…` → страница просит исправить номер, запись не создаётся. Введи имя с цифрами → то же.
8. Переключи страницу на RU и EN, включи тёмную тему, выключи интернет и нажми «Yazıl» → тексты читаются и не обрезаются, без сети понятное сообщение, повторная отправка после включения сети не создаёт вторую запись.
