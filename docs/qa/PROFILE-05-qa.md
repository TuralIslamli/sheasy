# QA-вердикт: PROFILE-05: выходные дни (`/v1/me/days-off`) и конфликты графика (`GET /v1/me/schedule-conflicts`) (PR #64)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/rufat`, ветка `feat/PROFILE-05`. Фича: Rufat, `a01c6ad`. Leyla ⚠️ (`docs/security/PROFILE-05-review.md`), F-1 и F-2 закрыты в `f75c799`. QA-тесты: `8150733` и `f973c2e` (в `8150733` два моих теста падали с 401: токен истекал после сдвига часов на месяцы вперёд, исправлено в `f973c2e`). Этот отчёт: следующий коммит.
CI: на `f75c799` run 46869170506: 1024 теста, зелёный. На `f973c2e` run 46871984864: **1040 тестов, 0 упавших, 4 пропущены** (`@Disabled`, были и раньше; 1024 + 16 новых QA), `conclusion = success` (наблюдаемо через `gh api`, лог job).
Как проверял: задача `specs/tasks/R1/PROFILE-05-days-off-and-schedule-conflicts.md`, OpenAPI 0.5.0, `specs/data-models.md` §6.3, отчёт Leyla, код `DayOffService`, `ScheduleConflictService`, `ScheduleService`, `DayOffRepository`, `AppointmentRepository.forEachScheduled`, `DayOffRequest`, `ScheduleController`, таблица `days_off` в `V1__baseline.sql`, все тесты Rufat. Локально не запускал: Maven Central закрыт, Docker нет. Тесты компилировал и прогонял в CI. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC, кроме трёх перенесённых в BOOKING-01/02 (не дефект), покрыты тестами. CI зелёный на f973c2e.
Дефектов, нарушающих AC, нет. F-1 и F-2 Leyla на месте и проверены тестами.
```

## AC → тест

Тесты Rufat: `DaysOffApiTest` (25), `ScheduleConflictsApiTest` (8), `ScheduleServiceTest` (7), `DayOffConcurrencyTest`, `ScheduleLoggingTest`, `SchedulePiiToStringTest`. Тесты QA: `DaysOffQaBoundaryTest` (16, integration, часы зафиксированы в каждом тесте).

**Validation**
- [x] `startDate` = вчера → 400 `DAY_OFF_INVALID` `start_in_past` (`startYesterdayIsStartInPast`).
- [x] `endDate < startDate` → `end_before_start` (`endBeforeStartIsRejected`).
- [x] 366 дней → `too_long`, 365 → 201 (`rangeOf366DaysIsTooLongAnd365IsCreated`; QA: високосный 2028 год, `wholeLeapYear…`).
- [x] `endDate = today + 366` → `beyond_horizon` (`endAfterTheHorizonIsRejected`; QA: один день на `today+365` → 201, на `+366` → 400). Порядок причин (`reasonsAreCheckedInOrder`).
- [x] `label` 61 символ → 400 `VALIDATION_ERROR` `label`; `"   "` → 201, `label = null` (`labelOf61Chars…`; QA: эмодзи, см. ниже).
- [x] `2026-13-01` → 400 `VALIDATION_ERROR` (`invalidDatesAreValidationErrors`; QA: `2027-02-29`). Числа, массивы, `null` → 400, не 500 (`nullMissingAndWrongTypes…`).
- [x] Конфликты: `from` = вчера и `to − from = 366` → 400 `VALIDATION_ERROR` (`invalidRangesAreValidationErrors`).

**Core Logic**
- [x] `12-20..01-05` → одно событие `day_off.created {days: 17}` с `entity_id`, без `label` (`createWritesOneEvent…`; QA: через Новый год `{days: 4}`, весь 2028 год `{days: 366}`).
- [x] Один день `12-31..12-31` → 201 и есть в `GET` (`singleDayIsCreatedAndListed`; QA: выходной ровно сегодня).
- [x] Соседние диапазоны → оба 201 (`adjacentRangesAreAllowed`; QA: соседние через границу года).
- [x] Закончился вчера → нет в `GET`, `PATCH`/`DELETE` → 404 (`rangeThatEndedYesterdayIsNotFound`; QA: заканчивается сегодня → ещё в списке, DELETE → 204).
- [x] Идущий диапазон (`start` = 3 дня назад), `PATCH {endDate: today+2}` → 200 (`ongoingRangeKeepsItsPastStart…`).
- [x] Удаление идущего → 204, `effectiveIntervals(today)` = недельный график (`deletingAnOngoingRange…`; QA: выходной на сегодня).
- [x] `effectiveIntervals`: `[]` внутри, недельный график до и после (`ScheduleServiceTest.effectiveIntervalsAreEmptyInsideADayOff…`, `createdDayOffEmptiesEffectiveIntervalsOfEveryDate`).
- [x] Векторы C1–C8, `total = 5` (`testVectorsC1ToC8`, точный порядок и `reason`).
- [x] 120 конфликтов → `total = 120`, 100 `items` по `startsAt` (`only100ItemsButTheFullTotal`; QA: 2000 конфликтов через несколько порций курсора по 500 строк, `total = 2000`).
- [x] Выходной поверх 2 записей → обе `scheduled`, `updated_at` не меняется, других событий нет (push/сообщений нет) (`dayOffNeverChangesAppointments`).
- [ ] → **перенос в BOOKING-01** (не дефект): слоты на выходной. Вход движка слотов (`effectiveIntervals` = `[]`) проверен.

**Error Handling**
- [x] Пересечение на одну дату → 409 `DAY_OFF_OVERLAP`, `conflictingDayOffId` (`overlapByOneDate…`).
- [x] PATCH в чужой диапазон → 409; по своим датам → 200 (`patchIntoAnotherRange…`).
- [x] 101-й текущий диапазон → 422 `DAY_OFF_LIMIT` (`the101stCurrentRange…`; QA: 100 + 1 прошедший, см. ниже).
- [x] `PATCH {}` → 400 (`emptyPatchIsValidationError`).
- [x] Без Bearer все 5 эндпоинтов → 401 (`everyEndpointRequiresBearer`).

**Security**
- [x] Чужой выходной: `GET` пуст, `PATCH`/`DELETE` → 404, `label` не изменён; в конфликтах только свои записи (`anotherMastersDayOffIsInvisible`, `onlyTheCallersAppointmentsAreConflicts`).
- [x] `label` и имена клиентов не в логах (`ScheduleLoggingTest`, `SchedulePiiToStringTest`). В логе CI run 46871984864 нет `Aysel`, `Məzuniyyət`, `Yeni il`, `🏖`, `+994501112233`: 0 совпадений (наблюдаемо).
- [ ] → **перенос в BOOKING-01** (не дефект): схемы `PublicMaster`, `PublicSlotsResponse`.
- [ ] → **перенос в BOOKING-02** (не дефект): гонка «выходной против онлайн-брони». Сейчас проверено: параллельные пересекающиеся create → ровно 201 + 409, 10 прогонов (`DayOffConcurrencyTest`). Требование к BOOKING-02 записано в `docs/SECURITY.md` (Leyla F-3).

**API Contract**
- [x] Ответы проверяются по `DayOff`, `ScheduleConflictsResponse`, `ErrorResponse` (`SpecSchemaContract`, `ErrorResponseContract`) во всех тестах; `Cache-Control: no-store` на конфликтах. В AC указан OpenAPI 0.4.0, фактически сверка с 0.5.0 (см. «В бэклог»).

## Исправления Leyla

| Находка | Что в коде | Тест |
|---|---|---|
| F-1 DoS | `AppointmentRepository.forEachScheduled`: `RowCallbackHandler`, только 8 нужных колонок (без `notes`, `booked_name`), `fetchSize 500`, хранятся первые 100, остальные считаются. Старый `shortcut:` удалён (grep: 0) | `only100ItemsButTheFullTotal` (Rufat), `twoThousandConflictsAreCountedAcrossFetchBatches` (QA) — 2000 строк, 4 порции, `total` точный |
| F-2 500 на крайних датах | `from > today + 365` → 400 `from:max` до любой арифметики | `extremeDatesAreValidationErrorsNot500` (`+999999999-12-31`, `-999999999-01-01`), `invalidRangesAreValidationErrors` (`from = today+366` → `from:max`, `from = today+365` без `to` → 200) |

## Граничные кейсы из запроса Nigar

Все строки наблюдаемы: CI run 46871984864 зелёный. Тесты QA — в `DaysOffQaBoundaryTest`.

| Кейс | Результат | Тест |
|---|---|---|
| выходной ровно сегодня | 201, в списке; `effectiveIntervals(сегодня) = []`, завтра — график; запись сегодня 11:00 → `day_off`, сегодня 08:00 (уже прошла) — не конфликт; DELETE → 204, график сегодня вернулся, конфликтов 0 | `dayOffExactlyToday…` |
| выходной на `today + 365` | один день `2027-12-01` (при today 2026-12-01) → 201; `2027-12-02` → `beyond_horizon`; диапазон до `2027-11-30` → 201; конфликты `from = to = today+365` → 200 | `singleDayOnTheHorizon…` |
| диапазон через Новый год | `2026-12-30..2027-01-02` → 201, `{days: 4}`; 31.12 и 01.01 → `day_off`; 29.12 и 04.01 — не конфликт; вс 03.01 → `outside_working_hours`; `01-02..01-03` → 409, `01-03` отдельно → 201 (соседний) | `rangeAcrossNewYear` |
| 29 февраля 2028 | при today 2027-03-01 горизонт = 2028-02-29: один день → 201, `2028-03-01` → `beyond_horizon`; `2027-02-29` → 400 `format`; 28.02 и 01.03 — график, 29.02 — `[]`, запись 29.02 → `day_off`. Весь 2028 год (`01-01..12-31`, разница 365) → 201, `{days: 366}`; `2028-01-01..2029-01-01` → `too_long` | `leapDay2028…`, `wholeLeapYear…` |
| PATCH сдвигает начало идущего | `11-28..12-06` (today 12-01): `startDate = today` → 200, сегодня `[]`; `startDate = завтра` → 200, сегодня график; вернуть `11-28` → `start_in_past` (теперь это изменение), строка в БД не тронута | `patchMovesTheStartOfAnOngoingRange…` |
| PATCH `endDate < today` у идущего | допущение Rufat подтверждено: 200, после этого выходного нет в `GET`, следующий PATCH → 404. По сути это «удаление через PATCH» (см. «В бэклог» 1) | `patchCanEndAnOngoingRangeYesterday` |
| DELETE прошедшего | закончился вчера → 404, строка остаётся в БД; заканчивается сегодня → 204 | `rangeThatEndedYesterdayIsNotFound` (Rufat), `rangeEndingToday…` (QA) |
| 100 активных + 1 прошедший | 1 «заканчивается сегодня» + 99 будущих = 100 текущих, + 1 прошедший: create → 422; PATCH текущего → 200 (лимит не мешает); DELETE одного → 201 на новый, следующий снова 422. Порядок: 400 → 409 → 422 (допущение Rufat подтверждено при полном лимите) | `hundredCurrentRangesPlusOnePast…`, `validationAndOverlapComeBeforeTheLimit` |
| label 60 символов с эмодзи | 60 × `🏖` (60 code points, 120 UTF-16) → 201, в БД без искажений; 61 → 400 `label:too_long`; «Məzuniyyət 🏖 » + 47 × `ə` = 60 → 201. Семья `👨‍👩‍👧` = 1 видимый символ, но 5 code points: 12 проходят, 13 → 400 (см. «В бэклог» 2) | `labelLengthIsCountedInCodePoints…` |
| запись ровно на перерыв 13:00–14:00 | `outside_working_hours` | `conflictEdges…` |
| начало за 5 мин до конца дня и выход за него (17:55–18:55) | `outside_working_hours`; 17:55–18:00 — не конфликт; 09:55–10:05 → конфликт | там же |
| запись на нерабочий день недели | вс 11:00 → `outside_working_hours` (C4 у Rufat — сб) | там же, `testVectorsC1ToC8` |
| ещё по краям | 10:00–13:00 и 14:00–18:00 — не конфликт; 12:00–14:00 через перерыв → конфликт; 23:30–00:30 через полночь → конфликт | там же |
| `cancelled`, `completed`, `no_show` | по спеке (правило 14 и правило 12 `status = scheduled`) не конфликты никогда. Все 4 статуса на одно время в нерабочую субботу → в ответе только `scheduled`. Запись, начавшаяся 5 мин назад, не конфликт (`startsAt < now`) | `onlyFutureScheduled…` (QA), C6/C7 и доп. строки в `testVectorsC1ToC8` (Rufat) |
| `from = to` | один локальный день: сегодня 20:00 → конфликт, сегодня 08:00 (прошло) и завтра 00:00 — нет; `from`, `to` в ответе = запрошенным. `to` = вчера без `from` → 400 `to:min` | `fromEqualsToIsOneLocalDay` (QA), `appointmentsOutsideTheRange…` (Rufat) |
| пустой график | **да, все будущие `scheduled` записи — конфликты**: без сохранённой недели и с неделей «7 дней нерабочие» одинаково, `outside_working_hours`; на дате выходного — `day_off`; прошедшие — нет. Это по правилу 12 (интервалов нет → запись не внутри интервала), см. «В бэклог» 5 | `withoutAnyWorkingDay…` |
| без `to` при явном `from` | допущение Rufat: `to = today + 365` (не `from + 365`). Подтверждено: `from = today+365` без `to` → 200 | `invalidRangesAreValidationErrors` |
| даты как сырые JSON-значения | допущение Rufat: `20261220`, `[2026,12,20]`, `{}`, `true` → 400 `format`, `null` → `required` | `nullMissingAndWrongTypes…` |

## Дефекты

Нет (по AC).

## Не проверено

- **Три AC в BOOKING-01/02**: слоты на выходной, схемы `Public*`, гонка с онлайн-бронью. Не дефект, закрыть в QA BOOKING-01/02.
- **Нагрузка F-1**: память на запрос не измерял. Проверены только объём колонок (по коду) и корректный `total` на 2000 строк.
- **Локальный прогон**: Maven Central закрыт, Docker нет. Только CI (наблюдаемо зелёный).
- **Free vs Pro, light/dark, AZ/RU/EN, без сети**: задача только backend, правила одинаковы для Free и Pro. UI будет в UI-24 и UI-31.

## В бэклог (не блокирует)

1. Sergei (аналитик): правило 6 явно не говорит, можно ли через PATCH поставить `endDate < today`. Сейчас можно (200, выходной исчезает). Нужно либо записать это в спеку как «завершить досрочно», либо требовать `endDate ≥ today` (`end_in_past`). Для UI-31 удобнее DELETE.
2. Ivan (mobile, UI-31): сервер считает 60 символов `label` в code points. Счётчик в поле должен считать так же. Иначе эмодзи-семья или флаг (2–7 code points) дадут 400 при «57/60» на экране.
3. Sergei (аналитик): в AC «API Contract» указан OpenAPI 0.4.0, фактически 0.5.0. Ограничения `from ≤ today + 365` (F-2, `400 from:max`) нет ни в правиле 12 спеки, ни в описании параметра `from` в OpenAPI 0.5.0 (проверено).
4. Rufat: тесты Rufat берут `today()` по реальным часам. Если прогон пересечёт полночь по Баку между вычислением даты в тесте и запросом, тест может упасть. Вероятность низкая. В QA-тестах часы зафиксированы.
5. Nigar / Aleksandra (дизайн): мастер без сохранённого графика увидит **все** будущие записи как «вне графика». Это по спеке (Q-59), но в UI-31 нужен понятный текст или подсказка «сначала заполните график», а не список на 100 записей.
6. Leyla (инфосек): TECH-задача из F-1 (rate limit на авторизованные эндпоинты и потолок будущих записей) ещё не заведена в бэклог, проверить у Nigar.

## Чеклист для Tural (3–5 мин, на телефоне)

Экранов пока нет: эта задача только backend. Ручная проверка — вместе с экранами «İş qrafiki» (UI-24) и выходными (UI-31). Тогда:

1. Добавь выходной на завтра с подписью «Məzuniyyət» → он появился в списке, подпись на азербайджанском видна целиком, не обрезана.
2. Добавь отпуск с 30 декабря по 2 января → в списке один отпуск через Новый год, даты показаны правильно.
3. Попробуй добавить ещё один выходной на 1 января → понятное сообщение «даты пересекаются», без технических кодов.
4. Создай запись клиенту на день отпуска, потом открой «записи вне графика» → запись в списке с пометкой «выходной», имя и телефон клиента видны. Запись не отменилась, клиенту ничего не пришло.
5. Измени рабочие часы так, чтобы одна запись оказалась после конца дня → после сохранения приложение показывает эту запись как «вне рабочего времени».
6. Удали выходной → запись пропала из «вне графика», день снова доступен.
7. Впиши подпись из 60 символов с эмодзи (🏖) → сохраняется. Счётчик не даёт набрать 61-й.
8. Включи тёмную тему и RU/EN, потом попробуй сохранить выходной без интернета → тексты читаются, при ошибке сети понятное сообщение, приложение не падает.
