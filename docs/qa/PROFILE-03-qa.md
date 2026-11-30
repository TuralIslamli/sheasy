# QA-вердикт: PROFILE-03: недельный график работы с перерывами (PR #31)

Проверил: Idrak (QA) · 2026-11-30
Worktree `/home/claude/wt/ilgar`, ветка `feat/PROFILE-03`. Коммиты: `caeee2f` (фича), `4cda988` (правка после ревью Rufat), `33e735e` (граничные тесты QA).
CI: на `4cda988` run 46305675253, job 141480329067: 350 тестов, 0 падений. На `33e735e` run 46306192351, job 141481946765: **360 тестов, 0 failures, 0 errors, 0 skipped**, BUILD SUCCESS. CI проверял merge-коммит `63fcf45` = `33e735e` + `main` `d7fd921`.
Как проверял: прочитал задачу `specs/tasks/R1/PROFILE-03-working-hours.md` (правила 1–12, все AC), `specs/api.openapi.yaml` 0.5.0 (`/v1/me/working-hours`, `WorkingHours`, `WorkingDay`, `WorkingBreak`, `LocalTime`), `specs/data-models.md` §6.1–6.2 и §13, `specs/release-1.md` §6.9.1, миграцию `V1__baseline.sql` (CHECK-ограничения), main- и test-код diff. Локально не запускал: Maven Central в песочнице закрыт. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к merge.
Все AC задачи (кроме bookingReadiness: перенесён в PROFILE-01) покрыты содержательными тестами.
Добавил 10 граничных тестов (WorkingHoursBoundaryTest), все зелёные. В CI 360 тестов, 0 skipped.
Блокеров и дефектов, нарушающих AC, нет. 7 пунктов в бэклог.
```

## Результат CI (наблюдаемо, из лога job 141481946765)

`WorkingHoursApiTest` 39, `ScheduleServiceTest` 5, `WorkingHoursBoundaryTest` 10 (новый, QA), `SpecSchemaContractTest` 6. Всего 360 / 0 / 0 / 0 skipped. На `4cda988` было 350: разница ровно 10 новых тестов QA, старые не пропали.

## AC → тест

**Validation**
- [x] `start = 10:10` → 400 WORKING_HOURS_INVALID `not_on_grid`, `weekday = 1`, без `breakIndex`. Дополнительно `end = 19:05` в среду → `weekday = 3` (`WorkingHoursApiTest.startNotOnTheQuarterHourGridIsRejected`).
- [x] `start = 25:00` → 400 VALIDATION_ERROR, поле `days[0].start`. Дополнительно `9:00` → `days[0].end`, `13:60` в перерыве → `days[0].breaks[0].start` (`timeThatIsNotAClockTimeIsAValidationError`).
- [x] `19:00–10:00` → `start_not_before_end`. Дополнительно `10:00–10:00` (`startAfterEndIsRejected`).
- [x] `end = 24:00` → VALIDATION_ERROR `days[0].end`; `23:50` → `not_on_grid`; `23:45` → 200 и `end = 23:45` в ответе (`endMustNotBeLaterThan2345`). QA: `00:00–23:45` → 200 (`WorkingHoursBoundaryTest.wholeDayFromMidnightTo2345IsAccepted`).
- [x] Понедельник дважды → `duplicate_weekday`, `weekday = 1`. Дополнительно дубль через выходной день (4 рабочий + 4 выходной) (`duplicateWeekdayIsRejected`).
- [x] `isWorking = true`, `start = null` → `hours_required` (и `end = null`); `isWorking = false`, `start = 10:00` → `hours_on_day_off` (и `end`, и непустые breaks) (`workingDayNeedsStartAndEnd`, `dayOffMustHaveNoTimesAndNoBreaks`).
- [x] 4 перерыва → `too_many_breaks`; 3 перерыва → 200 (`fourBreaksAreTooMany`). `breakIndex` нет: отклонение, принятое Rufat, см. ниже.
- [x] `10:00–19:00` и перерыв `10:00–11:00`, `18:00–19:00`, `09:00–10:30` → `break_outside_hours`, `breakIndex = 0`. Дополнительно `18:30–19:30`, `10:00–19:00`, и индекс после сортировки = 1 (`breakMustBeStrictlyInsideTheWorkingPeriod`, `breakOutsideHoursReportsTheSortedIndex`). QA: `10:15–10:30` и `18:30–18:45` (на шаг сетки внутри) → 200 (`breaksOneGridStepInsideTheWorkingPeriodAreAccepted`).
- [x] `13:00–14:00` + `13:30–15:00` → `break_overlap`, `breakIndex = 1`. Дополнительно обратный порядок в запросе и одинаковые start (`overlappingBreaksAreRejected`).
- [x] `14:00–13:00` → `break_start_not_before_end`, `breakIndex = 0`; и `14:00–14:00` (`breakStartMustBeBeforeEnd`).
- [x] `weekday = 8` → VALIDATION_ERROR `days[0].weekday`; также `0` и `-1` (`weekdayOutsideOneToSevenIsAValidationError`).

**Core Logic**
- [x] 5 рабочих дней и 2 перерыва → ровно одна строка `working_hours.updated`, `workingDays = 5`, `breaks = 2`, ровно 2 ключа, `actor_user_id` = мастер, `entity_id = NULL` (`successfulPutWritesOneWorkingHoursUpdatedEvent`). Неуспешный PUT события не пишет (`failedPutWritesNoEvent`). QA: 7 дней × 3 перерыва → `7 / 21` (`fullWeekWithThreeBreaksEachIsAcceptedAndCounted`).
- [x] Пн–Сб 10:00–19:00 → GET 7 дней, воскресенье ровно `{"weekday":7,"isWorking":false,"start":null,"end":null,"breaks":[]}` (сравнение строкой) (`mondayToSaturdayLeavesSundayNonWorkingAndEventIsRecorded`).
- [x] `16:00–16:30`, `13:00–14:00` → в ответе PUT и в GET `13:00` первым (`breaksAreReturnedSortedByStart`). Дни тоже сортируются по weekday при любом порядке в запросе (`daysAreReturnedSortedByWeekdayWhateverTheRequestOrder`).
- [x] `13:00–14:00` + `14:00–14:30` → 200, в БД 2 строки (`touchingBreaksAreAcceptedAndStoredAsTwo`). QA: три касающихся перерыва → 3 строки, интервалы `[10:00–13:00, 14:15–19:00]` без пустых (`threeTouchingBreaksAreStoredSeparatelyAndLeaveTwoIntervals`).
- [x] `PUT {days: []}` → 7 нерабочих дней, в `working_days` и `working_breaks` 0 строк (`emptyDaysMakeEveryWeekdayNonWorking`). Часть про `bookingReadiness.missing` перенесена в PROFILE-01, здесь не проверял.
- [x] Невалидный запрос не меняет прежний график: GET до и после совпадает строкой, в том числе когда понедельник валиден, а вторник нет (`invalidRequestLeavesThePreviousScheduleUnchanged`). Полная замена недели проверена отдельно (`putReplacesThePreviousWeekCompletely`).
- [x] Вектор правила 11 — unit-тест `ScheduleServiceTest.weeklyIntervalsSplitTheWorkingPeriodAtEveryBreak`; плюс тот же вектор через реальную БД (`WorkingHoursApiTest.weeklyIntervalsReadsTheStoredSchedule`).
- [x] Запись в понедельник 18:00–19:00 (2026-12-07, понедельник, сверил) → график 10:00–17:00 → строка `appointments` совпадает целиком, `status = scheduled` (`existingAppointmentsAreNeverChanged`). Дата фиксированная, от текущего времени тест не зависит.
- [x] Правило 7 (лок): два параллельных PUT через barrier → оба 200, в БД ровно одна согласованная неделя (`parallelReplacesAreSerializedAndLeaveOneConsistentWeek`). `SELECT … FOR UPDATE` в `WorkingHoursRepository.lockBusiness` прочитал в коде.

**Error Handling**
- [x] GET и PUT без Bearer → 401 UNAUTHORIZED по схеме ErrorResponse, ничего не записано (`withoutBearerBothEndpointsAreUnauthorized`). Пользователь без бизнеса → 401 (`userWithoutBusinessIsUnauthorized`).
- [x] QA: неверные типы и битый JSON (`weekday: "mon"`, `isWorking: "yes"`, `10:00:00`, `breaks: {}`, `days: {}`, обрезанное тело) → 400 VALIDATION_ERROR, в теле нет имён исключений и пакетов, в БД ничего (`wrongJsonShapeIsAValidationErrorWithoutInternals`). Null-элементы `days[null]` и `breaks[null]` → VALIDATION_ERROR (правка Rufat, `missingRequiredFieldsAreValidationErrors`).

**Security**
- [x] Два мастера: каждый читает и пишет только свой график, замена недели одного не трогает строки другого (`eachMasterReadsAndWritesOnlyTheirOwnSchedule`). В коде все SQL в `WorkingHoursRepository` фильтруют по `business_id` из `BusinessContext` (из токена), из тела запроса бизнес не берётся.
- [x] Логов в новом коде нет. Свойства события — только два счётчика, PII нет; ключи и типы проверяет каталог `DomainEventPublisher`.

**API Contract**
- [x] Запрос и ответы PUT/GET проверяются по `WorkingHours` из `specs/api.openapi.yaml` **0.5.0** (`requestExamplesAndResponsesConformToTheSpec`, хелпер `ok()` во всех 200-тестах), ошибки — по ErrorResponse. В AC задачи написано 0.4.0, это устаревшая ссылка (см. бэклог п.1). Набор `reason` в коде совпадает с enum из OpenAPI и release-1 §6.9.1 п.7.

**Правило 12 (Free и Pro одинаково).** Проверено чтением кода: в `schedule/**` нет обращений к entitlements или тарифу. Отдельного теста с Pro-бизнесом нет (бэклог п.4).

## Граничные кейсы из запроса Nigar

| Кейс | Покрытие |
|---|---|
| Сетка 15 минут | 10:10, 19:05, 23:50, перерыв 13:10 с индексом; БД дублирует CHECK |
| end ≤ 23:45 | 24:00, 23:50, 23:45, 00:00–23:45 |
| Касающиеся перерывы | 2 и 3 подряд, интервалы без пустых |
| Перерыв вне часов | на границе начала/конца, за границей, на весь день, на шаг внутри (200) |
| 4 перерыва | 4 → ошибка, 3 → 200, 7 × 3 → 200 |
| 8 дней | `days` из 8 элементов → VALIDATION_ERROR `days` (maxItems 7); `weekday = 8` → VALIDATION_ERROR |
| Дубли weekday | рабочий + рабочий, рабочий + выходной |
| Изоляция бизнесов | два мастера, чтение и запись |
| 401 | без Bearer (GET, PUT), без бизнеса |

## Отклонения, принятые Rufat: оценка

1. **Отсутствующий ключ `start`/`end` = null.** OpenAPI требует ключи (`required`), сервер мягче. Для клиента безопасно: результат тот же, что при явном null (`hours_required` или выходной). ОК.
2. **Событие пишется и на PUT без изменений.** Для аналитики это «мастер сохранил график», а не «график изменился». Каталог §13 говорит «When: `PUT /v1/me/working-hours`», то есть формально совпадает. ОК.
3. **`too_many_breaks` без `breakIndex`.** Правило 9 и OpenAPI требуют `breakIndex` для ошибок перерывов, но для «слишком много» индекс не имеет смысла. Тест фиксирует отсутствие поля, поэтому любое уточнение правила Sergei (аналитик) сразу будет видно. ОК, ждём уточнения (бэклог п.2).

## Дефекты

Блокирующих нет. Дефектов, нарушающих AC, не нашёл.

## Не проверено

- **Локальный прогон.** Maven Central закрыт; опираюсь на лог CI (наблюдаемо: 360 / 0 / 0 / 0 skipped на `33e735e`).
- **`bookingReadiness.missing = working_hours`** — перенесено в PROFILE-01.
- **Откат при сбое БД посреди записи** (не валидации). Валидация идёт до транзакции, поэтому AC «прежний график не меняется» покрыт. Сбой после DELETE откатит `@Transactional`; отдельного теста с инъекцией сбоя нет. Риск низкий.
- **Дробный `weekday` (`1.5`).** Jackson по умолчанию может усечь до `1`. Не проверял, на AC не влияет (бэклог п.5).
- **Покрытие в процентах.** JaCoCo без порога и без выгрузки отчёта (как и в AUTH-01).

## В бэклог (не блокирует)

1. Sergei (аналитик): в AC задачи «API Contract» заменить `0.4.0` на `0.5.0`; в OpenAPI у PUT 200 описание «intervals sorted» → «breaks sorted» (остаток от старой модели `intervals[]`).
2. Sergei (аналитик): уточнить правило 9 для `too_many_breaks` (без `breakIndex`, как сейчас в коде и тесте).
3. Код: в `WorkingHoursValidator` ветка `end.isAfter(23:45)` недостижима (после проверки сетки и шаблона `HH:mm` больше 23:45 быть не может). Не мешает, удалять не прошу; страховка есть и в CHECK БД.
4. Тест «Pro-бизнес: те же правила» (правило 12) — когда появится PRO-entitlement в тестовых фабриках.
5. Решить, принимать ли `weekday: 1.5` / `true` (коэрция Jackson); если нет — глобально выключить `ACCEPT_FLOAT_AS_INT` и добавить тест (Rufat).
6. Мелочь в тестах: `withoutBearer…` проверяет ноль строк только для своего бизнеса — достаточно, но можно добавить проверку отсутствия события.
7. PROFILE-05: переиспользовать вектор правила 11 и кейс «три касающихся перерыва» в тестах `schedule-conflicts`.

## Чеклист для Tural (3–5 мин, на телефоне)

Экрана «İş qrafiki» пока нет: эта задача только backend. Ручная проверка будет вместе с мобильным экраном (онбординг «İş saatları» и Настройки → «İş qrafiki»). Тогда:

1. Открой «İş qrafiki» у нового аккаунта → предложено Пн–Сб 10:00–19:00, воскресенье выходной; сохрани → после перезапуска приложения всё так же.
2. Добавь в понедельник перерыв 13:00–14:00 и сохрани → перерыв виден, понедельник рабочий.
3. Добавь второй перерыв 13:30–15:00 → понятная ошибка на азербайджанском о пересечении перерывов, старый график не пропал.
4. Попробуй добавить четвёртый перерыв в один день → не даёт, текст ошибки понятный и не обрезан.
5. Поставь конец дня позже 23:45 → выбрать нельзя или понятная ошибка.
6. Сделай все дни выходными и сохрани → приложение подсказывает, что без рабочих часов онлайн-запись не работает.
7. Выключи интернет и нажми «Сохранить» → понятное сообщение, график не меняется; включи интернет → сохраняется.
8. Проверь то же в тёмной теме и на RU/EN → тексты не обрезаны.
