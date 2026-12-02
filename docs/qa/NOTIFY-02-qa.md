# QA-вердикт: NOTIFY-02: push мастеру о новой онлайн-записи (PR #80)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/rufat`, ветка `feat/NOTIFY-02`. Фича: Rufat, `7900ece`, `4c0a8fb`. Leyla: первое ревью 🟡 (`0293fde`), F-1, F-3, F-4 и D-82 закрыты в `e7eb494`, повторное ревью 🟢 (`48a89a8`). F-2 (ключ Firebase) — задача Qabil (R1-06). QA-тесты: `24b9680`. Этот отчёт: следующий коммит.
CI: на `e7eb494` run 46918342331: 1276 тестов, зелёный (со слов Nigar). На `48a89a8` run 46920059379 `cancelled` (его отменил следующий push; в `48a89a8` только docs). На `24b9680` run 46920507472: **1282 теста, 0 упавших, 4 пропущены** (`@Disabled`, были и раньше; 1276 + 6 новых QA), `conclusion = success` (наблюдаемо через `gh api`, лог job). `BookingPushTest` 28, `PushTextsTest` 4, `PushSenderConfigTest` 12. В логе run нет маркеров телефона и заметок, нет FCM-токенов `tok-…`, нет OAuth-токена `ya29.`, нет текста уведомления (` · sabah`, ` · bu gün`): 0 совпадений. Строки `push_*` есть только с `appointmentId`, `device` и `code`.
Как проверял: задача `specs/tasks/R1/NOTIFY-02-push-new-online-booking.md`, `specs/push-matrix.md`, D-82, отчёт Leyla, `docs/SECURITY.md` «Push sending», код `BookingPushNotifier`, `PushTexts`, `FcmPushSender`, `PushSenderConfig`, `DeviceRepository.pushTargets`, `PublicBookingService` (публикация события), `AppointmentService` (ручная запись), все тесты Rufat. Локально не запускал: Maven Central закрыт, Docker-демона нет. Тесты прогонял в CI. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC NOTIFY-02 покрыты тестами и зелёные. Дефектов, нарушающих AC, нет.
Граничные кейсы из запроса Nigar проверены, 6 новых QA-тестов зелёные.
Реальный push на телефон не проверен: нет аккаунта Firebase и UI-29.
```

## AC → тест

Тесты Rufat: `BookingPushTest` (интеграционный, FCM и OAuth — локальный `HttpServer`-стаб), `PushTextsTest` (unit), `PushSenderConfigTest`, `DeployedProfileStartupTest`. Тесты QA: +5 в `BookingPushTest`, +1 в `PushTextsTest`.

**Validation**
- [x] Событие о несуществующей записи → ничего не отправлено, нет `push_error`/`push_failed` (`noDevicesAndMissingAppointmentSendNothingAndRaiseNothing`).

**Core Logic**
- [x] Завтра 14:30, «Aysel», «Manikür + Örtük», `az` → title «Yeni online qeyd», body «Aysel · Manikür + Örtük · sabah, 14:30». Проверено через настоящий `POST /v1/public/masters/{slug}/bookings`, ответ 201 приходит раньше, чем «медленный» FCM (2 с) ответил (`onlineBookingPushesAzTextAfterTheResponseAndLogsNoPii`).
- [x] `ru`, 2 декабря → body заканчивается «2 декабря, 14:30», title «Новая онлайн-запись» (`ruLocaleOnAnotherDayShowsDayAndMonth`).
- [x] 2 устройства → 2 сообщения, OAuth-токен запрошен один раз (`everyDeviceOfTheOwnerGetsOneMessage`).
- [x] Имя 40 символов → первые 30 + `…` (`longClientNameIsCutTo30CharactersAndAnEllipsis`).
- [x] То же событие дважды (параллельно) → по одному сообщению на устройство (`sameEventTwiceSendsOncePerDevice`).

**Error Handling**
- [x] 503 дважды, затем 200 → 3 запроса, `push_sent`, нет `push_failed` (`unavailableTwiceThenOkIsSentOnceAfterTwoRetries`). Задержки 2/10/60 с — `retryDelaysAreTheSpecifiedOnes` (в интеграционных тестах укорочены).
- [x] `UNREGISTERED` → строка устройства удалена, без ретрая (`invalidTokenDeletesTheDeviceWithoutRetry`, оба варианта: `UNREGISTERED` и `INVALID_ARGUMENT` на `message.token`). Другой `INVALID_ARGUMENT` устройство не удаляет (Leyla F-1, `otherBadRequestKeepsTheDeviceAndFailsWithoutRetry`).
- [x] FCM недоступен на всех попытках → 4 запроса (1 + 3 ретрая), запись создана (201, строка в БД), `push_failed code=INTERNAL`, токена в логе нет (`fcmDownForAllRetriesKeepsTheBookingAndLogsPushFailed`).

**Security**
- [x] В перехваченном запросе нет `+994`, номера, заметок, цены (`27.50`, `AZN`), URL (`payloadHasOnlyTheAgreedFieldsAndNoPhoneNotesOrPrice`). В тестовую запись специально положены телефон, заметки и цена.
- [x] `android.notification.visibility = "PRIVATE"`, `channel_id = bookings`, `priority = high`, `ttl = 86400s`; APNs `apns-priority = 10`, `apns-expiration ≈ now + 86400`, `sound = default` (тот же тест).
- [x] В логах нет FCM-токена, имени клиента, услуги, текста уведомления и OAuth-токена (`onlineBookingPushes…LogsNoPii`, `valuesWithTokensOrTextAreNotPrinted`; плюс grep лога CI — 0 совпадений).
- [x] Ключ только из `FCM_CREDENTIALS`: без него — stub (`configuredSenderIsTheStubWithoutFcmCredentials`); в stg/prod пустое свойство и чужие URL останавливают старт (`PushSenderConfigTest`, Leyla F-3); невалидный ключ останавливает старт без вывода ключа (`DeployedProfileStartupTest`).

**API Contract**
- [x] Ключи `data` ровно `type`, `appointmentId`; корень `message` ровно `token`, `notification`, `data`, `android`, `apns` (`payloadHasOnlyTheAgreedFields…`).

**D-82**
- [x] Запись уже отменена до первой попытки → push не уходит, `push_skipped_cancelled` (`cancelledAppointmentIsNotPushed`).
- [x] Отмена между первой попыткой (503) и ретраем → ретрай не отправляет, `push_skipped_cancelled`, `push_sent` нет (`appointmentCancelledBeforeARetryStopsTheRetries`).

## Граничные кейсы из запроса Nigar

| Кейс | Результат | Тест |
|---|---|---|
| запись на сегодня / завтра / послезавтра | «bu gün» / «sabah» / «2 dekabr»; RU «сегодня» / «завтра» / «2 декабря»; EN «today» / «tomorrow» / «2 December» | `PushTextsTest.todayTomorrowAndOtherDays`; интеграционно today (`en`), sabah (`az`), 2 декабря (`ru`) |
| запись на 00:05 по Баку, создана в 23:58 | «sabah, 00:05» (это следующий календарный день в Баку) | `bookedAt2358ForTheNextDay0005SaysTomorrow` (QA, интеграционно, часы 23:58 Baku); `PushTextsTest.qaEdgeCases` |
| декабрь → январь | 31.12: 23:59 → «bu gün»; 01.01 → «sabah» / «завтра» / «tomorrow»; 02.01 → «2 yanvar» / «2 января» / «2 January». Год в тексте не пишется (по спеке) | `PushTextsTest.qaEdgeCases` (QA) |
| имя ровно 30 и 31 символ | 30 → без изменений; 31 → 30 + `…`; имя из AZ-букв (ş, ə, ü, Ə, Ş) длиной 30 → без `…` | `cutsAfter30Characters…`, `qaEdgeCases` (QA) |
| эмодзи на 30-й позиции | 29 букв + 😀 → без изменений (30 code points); + ещё символ → `…` после 😀, пара не рвётся; 30 букв + 😀 → 30 букв + `…`, одиночного суррогата нет | `qaEdgeCases` (QA); 31 × 😀 → 30 × 😀 + `…` — `cutsAfter30Characters…` |
| service name длиннее 30 | 31 символ → 30 + `…` | `PushTextsTest.cutsAfter30Characters…` |
| `bookedName` есть / нет | есть → введённое имя («Aysel»); нет (`NULL`) → имя из карточки клиента («Saved name»). `booked_name` по BOOKING-02 пишется только если введённое имя отличается от сохранённого, так что в push всегда то имя, которое ввёл клиент | `onlineBookingPushes…` / `withoutBookedNameTheSavedClientNameIsShown` (QA) |
| мастер с locale `ru` / `en` | title и даты на языке мастера | `ruLocaleOnAnotherDay…`, `everyDeviceOfTheOwner…` (`en`), `PushTextsTest` |
| 0 устройств | ничего не отправлено, ошибок нет | `noDevicesAndMissingAppointment…` |
| 10 устройств, одно `UNREGISTERED` | 10 запросов на 10 разных токенов (9 успешных), осталось 9 строк | `tenDevicesOneUnregisteredTheOtherNineStillGetThePush` (QA) |
| отмена между попыткой и ретраем | ретрай пропущен, `push_skipped_cancelled` | `appointmentCancelledBeforeARetryStopsTheRetries` |
| ручная запись мастера (`source=manual`) | `POST /v1/appointments` → 201, строка `source='manual'`, push нет. По коду `AppointmentService` событие не публикует; `BookingCreated` публикует только `PublicBookingService` | `manualAppointmentByTheMasterIsNotPushed` (QA) |
| BOOKING-02 replay по `Idempotency-Key` | два одинаковых `POST` с одним ключом → оба 201, одна запись, один push | `replayedOnlineBookingWithTheSameIdempotencyKeyPushesOnce` (QA) |
| Redis недоступен | push всё равно уходит, `push_dedupe_unavailable` (Leyla F-5, принято) | `redisDownStillSends` |

## Дефекты

Нет (по AC).

## Не проверено

- **Реальный FCM и APNs.** Все ответы Google смоделированы локальным стабом. Формат ответа FCM на невалидный токен (`BadRequest.fieldViolations`) взят из документации, живым ответом не подтверждён (то же у Leyla). Проверка — после аккаунта Firebase (R1-06, Qabil).
- **Как телефон показывает push** (заблокированный экран Android `PRIVATE`, превью iOS, канал `bookings`, обрезка длинного текста системой) — только на устройстве, после UI-29.
- **p95 ≤ 10 с от commit до FCM accept** (правило 10): не замерял. Тесты показывают только, что ответ брони не ждёт FCM.
- **Перезапуск сервера во время ожидания ретрая** (до 72 с): push теряется — известный shortcut в коде, принят Leyla (F-7). Тестом не покрыт.
- **Локальный прогон**: Maven Central закрыт, Docker-демона нет, только CI.
- **Free vs Pro, light/dark, без сети**: задача только backend, push одинаков для Free и Pro (D-32). Проверка — вместе с UI-29 (чеклист ниже).

## В бэклог (не блокирует)

1. Rufat (backend): «сегодня»/«завтра» считается один раз, при первой попытке. Если запись создана около полуночи и ретрай уйдёт уже после 00:00, текст может сказать «sabah» про запись, которая уже «bu gün». Окно ≤ 72 с и только при сбоях FCM. Можно считать дату перед каждой попыткой.
2. Rufat (backend) / Sergei (аналитик): ключ дедупа ставится до отправки. Если все 4 попытки упали, повторная доставка того же события в течение 24 ч push уже не отправит. Правило 9 («не больше одного успешного») соблюдено, но «ни одного» тоже возможно. Записать в спеке, что так и задумано, или снимать ключ после `push_failed`.
3. Sergei (аналитик): в `push-matrix.md` цель «p95 ≤ 60 s to device», в задаче «p95 ≤ 10 s to FCM accept». Это разные метрики, не противоречие, но стоит назвать обе в одном месте.
4. Sergei (аналитик): длина 30 «символов» считается в code points (как и в NOTIFY-01). Составной эмодзи (семья, флаг) может разрезаться между частями — некрасиво, но не ломает текст. Записать правило в спеке.

## Чеклист для Tural (3–5 мин, на телефоне)

Будет возможен после того, как Qabil (devops) создаст аккаунт Firebase и Ivan (mobile) сделает UI-29.

1. Войди в приложение, разреши уведомления → на странице `sheasy.az/<твой slug>` запишись сам на **завтра** → на телефон приходит push «Yeni online qeyd», текст «Имя · Услуга · sabah, ЧЧ:ММ».
2. Запишись на **сегодня** и на дату через неделю → в тексте «bu gün» и, например, «9 dekabr».
3. Заблокируй телефон (с PIN/отпечатком), сделай ещё одну запись → на экране блокировки **не видно** имени клиента и услуги, только заголовок или «содержимое скрыто». После разблокировки текст виден.
4. Нажми на push → открывается именно эта запись.
5. Сам создай запись в приложении (вручную) → push **не** приходит.
6. Переключи язык приложения на RU, потом на EN, сделай запись → заголовок «Новая онлайн-запись» / «New online booking», дата на том же языке.
7. Запишись с длинным именем (больше 30 букв, можно с эмодзи) → имя обрезано с «…», без «квадратиков».
8. Включи авиарежим, сделай запись с другого устройства, через минуту выключи авиарежим → push приходит один раз.
