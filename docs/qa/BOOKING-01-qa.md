# QA-вердикт: BOOKING-01: публичный профиль мастера и свободные слоты (`GET /v1/public/masters/{slug}`, `…/slots`) (PR #70)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/rufat`, ветка `feat/BOOKING-01`. Фича: Rufat, `21d5f76`, `ccae37e`, `4f06c15`. Leyla ⚠️ (`docs/security/BOOKING-01-review.md`, `e979fd9`), F-2, F-3 и F-4 закрыты в `0353637`. F-1 и F-5 относятся к web/devops и в этот PR не входят. QA-тесты: `e004d03`. Этот отчёт: следующий коммит.
CI: на `0353637` run 46883737130: 1113 тестов, зелёный. На `e004d03` run 46885289872: **1131 тест, 0 упавших, 4 пропущены** (`@Disabled`, были и раньше; 1113 + 18 новых QA), `conclusion = success` (наблюдаемо через `gh api`, лог job).
Как проверял: задача `specs/tasks/R1/BOOKING-01-public-profile-and-slots.md`, `specs/release-1.md` §6.12, OpenAPI 0.5.0 (`PublicMaster`, `PublicSlotsResponse`, параметр `Slug`), отчёт Leyla, код `SlotEngine`, `PublicMastersController`, `PublicGetLimit`, `ClientIpResolver.limitKey`, `ScheduleService.effectiveIntervals(from, to)`, `AppointmentService.busy` (`AppointmentRepository.conflicts`: `status <> 'cancelled'`), `ProfileService.publicProfile`, `SlugService.resolve`, `ServiceRepository.find`, `RequiredConfigGuard`, таблицы `appointments` и `working_days` в `V1__baseline.sql`, все тесты Rufat. Локально не запускал: Maven Central закрыт. Тесты компилировал и прогонял в CI. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC BOOKING-01 и все AC, перенесённые из PROFILE-05 и PROFILE-02, покрыты тестами. CI зелёный на e004d03.
Дефектов, нарушающих AC, нет. F-2, F-3, F-4 Leyla на месте и проверены тестами.
```

## AC → тест

Тесты Rufat: `SlotEngineTest` (18, unit), `PublicMastersApiTest` (19, integration), `PublicMasterCaptchaTest`, `HeadersAndCorsTest` (+2), `ScheduleServiceTest` (+2), `ClientIpResolverTest`, `PublicPiiToStringTest`, `DeployedProfileStartupTest` (+F-3). Тесты QA: `SlotEngineQaBoundaryTest` (10, unit, «сейчас» зафиксировано в каждом тесте), `PublicMastersQaApiTest` (8, integration, часы зафиксированы в каждом тесте).

**Validation**
- [x] `from` = вчера → 400 `VALIDATION_ERROR` `from:min` (`invalidParametersAreValidationErrors`; QA: в 00:30 по Баку `from` = вчерашняя бакинская дата → 400, хотя по UTC это ещё «сегодня», `fromIsTheBakuDateNotTheUtcDate`).
- [x] `to − from = 7` → 400 `to:max` (там же).
- [x] `serviceId` не UUID → 400 `serviceId:format` (там же).

**Core Logic**
- [x] V1–V15 — unit-тесты `SlotEngine` (`SlotEngineTest.v1…v15`, точные списки). V1, V5, V9, V11, V13 — API (`PublicMastersApiTest`).
- [x] Выходной: дата есть в `days[]` с `slots: []`, JSON дня побайтно совпадает с полностью занятым днём (`v13DayOffDateLooksLikeAFullyBookedDate`: `{"date":"2026-12-02","slots":[]}` и `{"date":"2026-12-03","slots":[]}`).
- [x] Исторический slug → 200, `slug` = текущий (`historicalSlugGivesTheCurrentOne…`; QA: старый slug в нижнем, ВЕРХНЕМ и Смешанном регистре, и для профиля, и для слотов, `historicalSlugInLowerAndUpperCase…`).
- [x] Нет имени → `bookingAvailable = false`, `services = []`, `displayName: null` в JSON (`masterWithoutNameIsNotBookable`).
- [x] 7 дат → 7 записей по порядку, пустые тоже (`sevenDatesInOrderIncludingEmptyOnes`).
- [x] `10:00` 2026-12-02 → `2026-12-02T06:00:00Z` (`v11BreakAndStartsAtInUtc`, `everyDateOfTheRangeIsAKeyInOrder`).

**Error Handling**
- [x] Неизвестный или удалённый slug → 404 `MASTER_NOT_FOUND`, без `public` в `Cache-Control` (`unknownOrDeletedSlugIsMasterNotFound`).
- [x] Услуга неактивна, удалена, чужая, несуществующая → 404 `SERVICE_NOT_FOUND` (`serviceMustBeActiveNotDeletedAndOfThisMaster`).
- [x] `bookingEnabled = false` → слоты 409 `BOOKING_UNAVAILABLE` (`bookingDisabledGivesBookingUnavailable`).
- [x] `contact_phone = NULL` → `bookingAvailable = false`, `services = []`, слоты 409 (`masterWithoutContactPhoneIsNotBookable`).
- [x] 121-й GET с одного IP → 429 `RATE_LIMITED`, `Retry-After` 1–60; невалидные запросы тоже считаются (`the121stGetInAMinuteFromOneIpIsRateLimited`). IPv6 — по /64 (`ipv6IsLimitedPerSlash64`, F-2).
- [x] Валидный `X-Internal-Key`: 600 подряд → 200, 601-й → 429; per-IP бюджет того же IP не тронут; слоты ключ игнорируют (`validInternalKeyUsesOneBucketOf600`). AC просит 300 + 601-й — тест строже.
- [x] Неверный ключ → per-IP лимит (121-й → 429), счётчик +121; без ключа счётчик не растёт (`wrongInternalKeyIsLimitedPerIpAndCounted`).

**Security**
- [x] Профиль: только поля правила 3 (`profileHasOnlyTheSpecFields…`: точный набор полей, точный JSON услуги, нет `+994`, телефона, id бизнеса). `SpecSchemaContract` валит любое необъявленное поле (аналог `additionalProperties: false`).
- [x] `BOOKING_CAPTCHA_ENABLED=true` → `captchaRequired = true` (`PublicMasterCaptchaTest`); по умолчанию `false`.
- [x] `X-Internal-Key` не в логах (log-capture в двух тестах выше). Сравнение `MessageDigest.isEqual` (по коду). Длина ключа ≥ 32 байт в `stg`/`prod` (`shortWebInternalKeyFailsStartup`, F-3).
- [x] Слоты не раскрывают причину: нет id записи, имени клиента, `scheduled`, `manual` (`v5ManualAppointment…`); у дня только `date` и `slots`, у слота только `startsAt` и `localTime` (`slotsOk` во всех тестах).
- [x] CORS: чужой origin → нет CORS-заголовков; preflight с `X-Internal-Key` → `Access-Control-Allow-Headers` его не содержит (`HeadersAndCorsTest`).
- [x] Имя мастера не в логах (`masterNameIsNeverLogged`, F-4). В логе CI run 46885289872 нет `Aynur Nails` и `557771234`: 0 совпадений (наблюдаемо).

**API Contract**
- [x] Каждый 200 проверяется по `PublicMaster` / `PublicSlotsResponse`, каждая ошибка — по `ErrorResponse` (`SpecSchemaContract`, `ErrorResponseContract`) во всех тестах Rufat и QA.

**Перенесено из PROFILE-05**
- [x] Слоты на дату выходного пусты: `v13…` (API, выходной 12-01..12-02), `SlotEngineTest.v13`, `v14` (выходной закончился накануне → слоты есть).
- [x] Схемы `PublicMaster`, `PublicSlotsResponse`: см. API Contract.
- [x] В публичных ответах нет дат выходных, `label` и причины: `v13…` проверяет отсутствие `Məzuniyyət`, `2026-12-01`, `label`, `reason`.

**Перенесено из PROFILE-02 (HTTP)**
- [x] Старый slug → текущий: см. Core Logic. Удалённый (`business_id NULL`) → 404.

## Допущения Rufat

| Допущение | Результат | Тест |
|---|---|---|
| год > 9999 → 400; даты до 9999 за горизонтом → 200 с пустыми слотами | подтверждено: `+999999999-…` → 400 `format`, `-999999999-01-01` → 400 `from`, `9999-12-25..9999-12-31` → 200, 7 пустых дней | `invalidParametersAreValidationErrors`, `lastRepresentableDatesDoNotOverflow` |
| порядок: 400 → 404 мастер → 409 не готов → 404 услуга | подтверждено: неизвестный slug + `from` = вчера → 400; неизвестный slug → 404; неготовый мастер + несуществующая/неактивная услуга → 409 | `validationComesBeforeMasterNotFound`, `masterWhoseOnlyServiceIsInactive…`, `masterWithoutServices…` (QA) |
| при `bookingAvailable=false` отдаются `displayName` и `sectors` | подтверждено: имя и оба сектора на месте у мастера без телефона, без услуг, без графика, с единственной неактивной услугой | `masterWithoutContactPhone…` (Rufat), `assertNotBookableButNamed` (QA) |
| лимиты в коде и yml, без env | наблюдаемо: 120 — `application.yml` `sheasy.public-get-per-minute`, 600 — константа `PublicGetLimit.INTERNAL_PER_MINUTE`. По правилу 11 / D-41 константы фиксированы в R1, противоречия нет | — |

## Граничные кейсы из запроса Nigar

Все строки наблюдаемы: CI run 46885289872 зелёный.

| Кейс | Результат | Тест |
|---|---|---|
| слот ровно через 60 мин от now и через 59 | now 09:00 → 10:00 есть; now 09:01 и 09:00:01 → первый слот 10:15 | `leadTimeIsInclusiveAtExactly60MinutesAndExcludesAt59` |
| последний день горизонта и следующий | today 11-30: 12-30 → 7 слотов, 12-31 → пусто; в 23:59 ещё пусто, в 00:00 12-01 — 7 слотов. API: `horizonEndDate = 2026-12-30`, 12-30 → 13 слотов, 12-31…01-05 пусто | `lastHorizonDate…` (QA), `datesBeyondTheHorizonAreEmpty` (Rufat) |
| услуга длиннее свободного окна | окно 45 мин между записями → в нём ничего, только `10:00` и `13:00`; интервал 10:00–10:45 при услуге 60 → пусто | `serviceLongerThanTheFreeWindowIsNotOffered` |
| буфер 30 между двумя записями | записи 11–12 и 14–15, услуга 60, буфер 30: окно 12:00–14:00 = 30 + 60 + 30 → ровно один слот `12:30`, затем `15:30…17:00` (всего 8) | `buffer30BetweenTwoAppointments…` |
| услуга 480 мин | день 10–18 → только `10:00`; 10–17:45 → пусто; через перерыв — никогда. V8 (10–19) → 5 слотов | `service480Minutes…` (QA), `v8LongService` (Rufat) |
| `completed`, `no_show` блокируют, `cancelled` — нет | `completed` 10–11, `cancelled` 11–12, `no_show` 12–13 → свободны `11:00` и `13:00` | `completedAndNoShowBlockTimeCancelledDoesNot` |
| перерыв на стыке | запись 12–13 прямо перед перерывом 13–14, буфер 30: до перерыва `10:00…10:30`, после — `14:00` сразу (буфер от записи 13:30 < 14:00, у перерыва буфера нет). Перерывы в начале и конце дня → эффективно 10:30–13:00 | `breakAtTheJunction…` |
| рабочие часы до 23:45 | 22:00–23:45, услуга 60 → `22:00…22:45`; услуга 15 → последний `23:30`. 23:45 — максимум по `working_days_period_ck` | `workingDayEndingAt2345` |
| сегодня после конца рабочего дня | 19:30 при 10–19 → пусто; 18:00 → пусто (18:30 < now + 60); 17:30 → только `18:30` | `todayAfterTheEndOfTheWorkingDayIsEmpty` |
| `from` = сегодня в 23:59 по Баку | API: 200, сегодня пусто, `horizonEndDate = 2027-01-01`. Unit: завтра 00:00–03:00 → первый слот `01:00` (lead time через полночь). В 00:30 12-03 `from = 12-02` → 400 `from` | `fromIsTheBakuDateNotTheUtcDate`, `at2359Baku…` |
| неактивная услуга у готового мастера | 404 `SERVICE_NOT_FOUND` (Rufat). Если она единственная — мастер не готов: `bookingAvailable = false`, слоты 409 | `serviceMustBeActive…`, `masterWhoseOnlyServiceIsInactive…` |
| мастер без услуг | `bookingAvailable = false`, `services = []`, имя и секторы есть, слоты 409 | `masterWithoutServicesIsNotBookable` |
| мастер без графика | то же | `masterWithoutScheduleIsNotBookable` |
| старый slug в нижнем и верхнем регистре | 200, текущий slug, слоты работают | `historicalSlugInLowerAndUpperCase…` |
| slug с недопустимыми символами | пробел, кириллица (`айнур`, `aynur-нails`), 2 и 31 символ, `aynur'--` → 404 `MASTER_NOT_FOUND` в формате `ErrorResponse` для профиля и слотов. `%` (приходит как `%25`) → 400 или 404, не 500, без stack trace. Точный код для `%` не зафиксирован (см. «Не проверено») | `slugWithInvalidCharacters…` |

## Сколько слотов в обычный день

График 10:00–19:00, перерыв 13:00–14:00, услуга 60 мин, буфер 0, шаг 15 мин:
- интервал 10:00–13:00: старты `10:00 … 12:00` → (12:00 − 10:00) / 15 + 1 = **9**;
- интервал 14:00–19:00: старты `14:00 … 18:00` → (18:00 − 14:00) / 15 + 1 = **17**;
- **итого 26 слотов в день** (не 8, как было бы с шагом 60). Совпадает с правилом шага 15 мин и с V11 (10–18 → 9 + 13 = 22). Закреплено тестом `typicalDay10To19WithBreak13To14AndOneHourServiceHas26Slots`.

## Дефекты

Нет (по AC).

## Не проверено

- **`%` в slug на живом сервере.** В MockMvc ответ 400 или 404 (тест принимает оба). На Tomcat сырой `%` отсекает сам Tomcat, а `%25` — firewall Spring Security. Тело такого 400, скорее всего, не в формате `ErrorResponse`. Проверить на stg вместе с UI-10.
- **Метрика `internal_key_invalid_total`.** В коде счётчик `internal.key.invalid`. Имя для Prometheus выведено из соглашения Micrometer, через `/actuator/prometheus` не смотрел.
- **F-1, F-5** (сайт и WAF): не в этом PR, это требования к web-задаче.
- **Нагрузка и время ответа** на 7 дней × 26 слотов: не мерил. По коду 3 запроса к БД на любой диапазон.
- **Локальный прогон**: Maven Central закрыт. Только CI (наблюдаемо зелёный).
- **Free vs Pro, light/dark, AZ/RU/EN, без сети**: задача только backend, правила одинаковы для Free и Pro. UI будет в UI-10.

## В бэклог (не блокирует)

1. Sergei (аналитик): шаг 4 §6.12 берёт только записи, которые пересекают день D. Запись вчера 23:00–23:50 с буфером 30 не блокирует слот сегодня в 00:00 (так и задумано тестом Rufat `appointmentOfAnotherDayDoesNotBlock`). Это редкий случай (работа около полуночи), но BOOKING-02 использует тот же движок. Решить: брать записи из `[начало дня − буфер, конец дня + буфер)` или оставить и записать в спеке.
2. Sergei (аналитик): в OpenAPI у `Slug` стоит `minLength: 3`, `maxLength: 30`, а backend на slug вне этих рамок отвечает 404, а не 400. Для публичной страницы 404 правильнее (правило 1). Предлагаю дописать в описание параметра: «вне рамок → 404 `MASTER_NOT_FOUND`».
3. Aleksandra (дизайн) и Fidan (web), UI-10: в обычный день у мастера 26 стартов по 15 минут. Длинную сетку на телефоне нужно сгруппировать (утро / день / вечер) или ограничить высоту. Проверить AZ-подписи групп на узком экране.
4. Fidan (web), UI-10: запрос со slug с `%` может вернуть 400 без JSON (firewall). Страница должна показывать «не найдено», а не падать на разборе ответа.

## Чеклист для Tural (3–5 мин, на телефоне)

Страницы записи пока нет: эта задача только backend. Ручная проверка — когда будет страница `sheasy.az/<slug>` (UI-10). Тогда:

1. Открой свою страницу `sheasy.az/<твой-slug>` → видно имя, сферу и услуги с ценами в AZN. Телефона мастера на странице нет.
2. Выбери услугу на 1 час и день, когда ты работаешь 10:00–19:00 с перерывом 13:00–14:00 → времена идут каждые 15 минут: 10:00…12:00 и 14:00…18:00. Нет 12:15 и 13:00.
3. Поставь себе в приложении запись на этот день 15:00–16:00 → обнови страницу: 15:00 и времена, которые на неё налезают (14:15–15:45), пропали. Ни имени клиента, ни слова «занято» не видно.
4. Отмени эту запись → время снова доступно.
5. Добавь выходной на завтра → на странице завтра без времён и без подписи выходного. Выглядит так же, как полностью занятый день.
6. Открой страницу поздно вечером → на сегодня времён нет, завтра есть, если ты работаешь.
7. Смени slug в настройках и открой старую ссылку → открывается твоя страница с новым адресом.
8. Выключи онлайн-запись в настройках → страница говорит, что запись сейчас недоступна. Переключи язык на RU/EN и включи тёмную тему: тексты читаются и не обрезаются.
