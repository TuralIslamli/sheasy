# QA-вердикт: APPT-01: ручные записи мастера, `GET/POST /v1/appointments`, `GET/PATCH /v1/appointments/{id}`, `POST /v1/appointments/{id}/status` (PR #56)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/ilgar`, ветка `feat/APPT-01`. Фича: Ilgar, approve Rufat; F-1 Leyla (составной FK на `services`) закрыт в `cda78d3`. QA-тесты: `6cf8fdb`. Этот отчёт: следующий коммит.
CI: на `cda78d3` run 46853392833: 810 тестов, зелёный. На `6cf8fdb` run 46854600550: **845 тестов, 0 упавших, 4 пропущены** (`@Disabled`; 810 + 35 новых QA), `conclusion = success` (наблюдаемо через `gh api`, лог job `verify`).
Как проверял: прочитал задачу `specs/tasks/R1/APPT-01-appointments.md`, решения D-73 (от Nigar), отчёт Leyla `docs/security/APPT-01-review.md`, main-код `appointments/**` (сервис, репозиторий, DTO, контроллер, матрица статусов), CHECK-ограничения таблицы `appointments` в `V1__baseline.sql`, все тесты Ilgar. Локально не запускал: Maven Central закрыт, мои тесты скомпилировал и прогнал CI. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC задачи и все решения D-73 покрыты тестами, CI зелёный на 6cf8fdb.
Дефектов, нарушающих AC, нет.
```

## AC → тест

Тесты Ilgar: `AppointmentsApiTest`, `AppointmentsListTest`, `AppointmentsIsolationTest`, `AppointmentsConcurrencyTest`, `AppointmentsLoggingTest`, `AppointmentsPiiToStringTest`, `AppointmentStatusTest`, `SchemaMigrationTest`. Тесты QA: `AppointmentRequestBoundaryTest` (26, unit, фиксированное `now`), `AppointmentsQaBoundaryTest` (9, integration).

**Validation**
- [x] `clientId` и `client` вместе или ни одного → 400 `client`, записи не создаются (`clientIdAndClientTogetherOrNeitherIsInvalid`).
- [x] Без `serviceId` и без `serviceName` → 400 `serviceName`; без `durationMinutes` → 400 `durationMinutes` (`withoutAServiceTheNameAndTheDurationAreRequired`).
- [x] `startsAt` `…T10:03:00Z`, с секундами, с долями секунды, на 400 дней вперёд/назад → 400 `startsAt` (`startsAtOffTheGridOrTooFarAheadIsInvalid`, `startsAtBeyondTheRangeOfAYearIsInvalidInBothDirections`).
- [x] `to − from` = 63 дня → 400 `to`, 62 → 200 (`sixtyTwoDaysAreAllowedAndSixtyThreeAreNot`).

**Core Logic**
- [x] Одно событие `appointment.created {source: manual, durationMinutes}` и по одному `appointment.status_changed {from, to, source}`; повтор того же статуса события не пишет; в `properties` нет имени, телефона, заметок, названия услуги (`createAndStatusChangesWriteOneEventEachWithoutPersonalData`).
- [x] Услуга «Pedikür» 60 мин `45.00` → `serviceName`, `durationMinutes`, `"45.00"`, `endsAt = startsAt + 60`, `scheduled`, `manual`, `AZN` (`aServiceGivesNameDurationAndPriceAndEndsAtIsStartPlusDuration`).
- [x] `priceAmount: "40"` → `"40.00"`; явные значения перекрывают услугу (`aPriceWithoutDecimalsGetsTwoAndSentValuesOverrideTheService`).
- [x] `allowOverlap: true` → 201; пересечение только с cancelled → 201 (`anOverlapIsRefusedWithTheConflictsUnlessAllowedOrCancelledOrTouching`).
- [x] Выходной, перерыв, нерабочий день → 201 без полей предупреждения (`aDayOffABreakAndANonWorkingDayGiveNoWarning`).
- [x] `from=to=2026-12-01`: `20:30Z` (00:30 Баку) входит, `19:30Z` нет; также 00:00 входит, 23:55 входит, 00:00 следующего дня нет (`aLocalDayStartsAtTwentyHundredUtcTheDayBefore`).
- [x] scheduled → cancelled → 200, `cancelled_at` и `status_changed_at` заполнены (`aScheduledAppointmentCanBeCancelledAnyTimeAndCancelledIsTerminal`).
- [x] Прошедшая scheduled → completed → scheduled, каждый шаг 200; также completed ↔ no_show (`aPastAppointmentGoesScheduledCompletedScheduledAndCompletedNoShowCompleted`).

**Error Handling**
- [x] Пересечение → 409 `APPOINTMENT_OVERLAP`, `details.conflicts[0] = {id, startsAt, endsAt}`; неудачный create не оставляет нового клиента (`anOverlapIsRefused…`, `aFailedCreateLeavesNoClientBehind`).
- [x] PATCH completed / no_show / cancelled → 409 `APPOINTMENT_NOT_EDITABLE`, ничего не меняется (`onlyAScheduledAppointmentCanBeEdited`).
- [x] Будущая → completed / no_show → 409 `INVALID_STATUS_TRANSITION` с `details.from/to` (`aFutureAppointmentCannotBeCompletedOrMarkedNoShow`).
- [x] cancelled → scheduled / completed / no_show → 409 (`aScheduledAppointmentCanBeCancelledAnyTime…`).
- [x] `GET` чужой записи → 404 `NOT_FOUND`; несуществующий id → 404 на всех трёх эндпоинтах; кривой UUID → 400 (`anotherMastersAppointmentIsNotFoundToRead`, `anUnknownAppointmentIsNotFoundForEveryEndpointAndABadIdIs400`).

**Security**
- [x] Имена, телефоны и заметки не попадают в лог ни на одном пути (`AppointmentsLoggingTest`, log-capture); `toString()` команд и DTO без PII (`AppointmentsPiiToStringTest`). Тела ошибок без `Exception`, пакетов, `SQL`, имён ограничений (хелпер `error` во всех тестах).
- [x] Изоляция двух мастеров на всех 5 эндпоинтах: чужая запись не читается, не правится, статус не меняется, в списке не видна; чужие клиент и услуга → 404 на create и PATCH; чужие записи не дают пересечения; бизнес берётся из токена; без токена → 401 (`AppointmentsIsolationTest`). Плюс в БД составные FK на `clients` и `services` (`SchemaMigrationTest`).
- [x] Конкурентность: два параллельных POST/PATCH в один слот → один 201/200 и один 409; один новый телефон параллельно → один клиент (`AppointmentsConcurrencyTest`).

**API Contract**
- [x] Каждый ответ 200/201 проверяется по схеме `Appointment` из OpenAPI 0.5.0, список — ровно `{items: [Appointment]}`, ошибки — по `ErrorResponse` (`SpecSchemaContract`, `ErrorResponseContract`).

## Граничные кейсы из запроса Nigar

Все строки наблюдаемы: CI run 46854600550 зелёный.

| Кейс | Результат | Тест |
|---|---|---|
| duration 5 / 720 / 725 / 7 | 5 и 720 → 201 через API и CHECK в БД; 725 → 400 `max`; 7 → 400 `format`; также 4, 0, −5 → `min`, 721 → `max` | `theLargestValuesPassTheApiAndTheDatabase`, `durationFromFive…`, `durationOutside…` (QA); 4/7/725/0 — Ilgar |
| priceAmount `"0"`, `"10000"`, `"10000.01"` | `"0.00"`, `"10000.00"` (API и CHECK в БД); `10000.01` и `10000.1` → 400 `max`; `100000`, `-0.01`, `1e3` → 400 `pattern` | `theLargestValuesPassTheApiAndTheDatabase`, `priceFromZero…`, `priceAbove…` (QA) |
| notes 500 / 501 | `ə`×500 → 201, ×501 → 400 (Ilgar); 💅×500 (1000 UTF-16 единиц) принимается — считаются символы | `notesOfFiveHundred…` (Ilgar), `notesOfFiveHundredCharactersAreAcceptedEvenAsEmoji…` (QA) |
| startsAt ровно now ± 365 д | `now+365д` и `now−365д` принимаются, ещё +5 мин → `max` / `min` (unit, фиксированное `now`); `now+365д` через API с `TestClock` → 201, +5 мин → 400 | `startsAtExactlyAYearAheadOrBack…`, `startsAtExactlyAYearAheadIsAcceptedThroughTheApi` (QA). Ровно `−365д` через API детерминированно не проверить (часы идут), закрыто unit-тестом |
| список `from = to` | один локальный день Баку | `aLocalDayStarts…`, `toBeforeFromIsInvalidAndEqualDatesAreOneDay` (Ilgar) |
| 62 дня | 62 → 200 с записью в последний день, 63 → 400 | `sixtyTwoDaysAreAllowed…` (Ilgar) |
| `status=scheduled,completed` | только эти два, по `startsAt`; пустой элемент, пробел, регистр, `;` → 400 | `theStatusFilterTakesCommaSeparatedValues`, `anInvalidStatusFilterIs400` (Ilgar) |
| касание интервалов | create: до и после соседа → 201 (Ilgar); PATCH: встать ровно между двумя соседями → 200, +5 мин длительности → 409 | `anOverlapIsRefused…` (Ilgar), `anEditMayTouchItsNeighboursOnBothSides` (QA) |
| пересечение с собой при PATCH | сдвиг на 5 мин внутри своего интервала → 200 | `anEditChecksOverlapExceptItselfAndOnlyWhenTheTimeChanges` (Ilgar) |
| смена `serviceId` на удалённую услугу | 404 `SERVICE_NOT_FOUND`; несуществующая — тоже | `aNewServiceReappliesItsDefaults…` (Ilgar) |
| неактивная услуга | create → 201 (Ilgar); PATCH на неактивную → 200, её значения применяются | `anInactiveServiceIsAccepted…` (Ilgar), `theSameServiceIdDoesNotReapply…AndAnInactiveServiceCanBeChosen` (QA) |
| no_show → completed поднимает `last_activity_at` | → no_show: не меняется; → completed: ровно `starts_at` записи | `noShowToCompletedRaisesTheActivity…` (QA) |
| 23:55 Баку | через API: запись 23:55–00:00 местного → в списке своего дня, не следующего | `anAppointmentAtFiveToMidnightInBakuIsOnItsLocalDay` (QA); прямой вставкой — Ilgar |
| Asia/Baku без DST | **подтверждено**: в tzdata нет переходов после 2016-11-01; каждый локальный день 2026–2028 начинается в +04:00 и длится 24 ч. Границы дня считаются в Java (`TimeConfig.BUSINESS_ZONE`), в SQL зоны нет | `asiaBakuHasNoDaylightSavingSince2016…` (QA) |

## Решения D-73 (Nigar)

| Решение | Результат | Тест |
|---|---|---|
| PATCH проверяет пересечение только при смене `startsAt` или длительности | правка заметок у записи, сохранённой с `allowOverlap`, → 200 (Ilgar); PATCH с тем же `startsAt` и той же длительностью рядом с пересекающимся соседом → 200 | `anEditChecksOverlap…` (Ilgar), `aPatchWithoutRealChanges…` (QA) |
| тот же `serviceId` не применяет услугу заново; `serviceId: null` оставляет значения | после изменения услуги в каталоге (имя, 90 мин, 99) PATCH с тем же `serviceId` оставляет «Pedikür», 45 мин, `10.00`; `null` → custom с прежними значениями (Ilgar) | `theSameServiceIdDoesNotReapply…` (QA), `aNewServiceReappliesItsDefaults…` (Ilgar) |
| смена `clientId` не трогает `last_activity_at` | у старого и нового клиента значение не изменилось | `anotherClientIdDoesNotTouchTheActivityOfEitherClient` (QA) |
| completed / no_show → scheduled без проверки пересечения | обе → 200 при пересекающейся scheduled-записи | `completedOrNoShowBackToScheduledIsNotCheckedForOverlap` (QA) |
| PATCH без фактических изменений → 200, `updated_at` обновляется | 200, `updated_at` в БД и в ответе позже прежнего | `aPatchWithoutRealChanges…` (QA) |

**Ожидаемое поведение (замечание Rufat), зафиксировано тестом:** после completed → scheduled `last_activity_at` клиента не откатывается (`GREATEST`), остаётся `starts_at` отменённого визита (`noShowToCompletedRaisesTheActivityAndBackToScheduledDoesNotLowerIt`). Это значит: если мастер по ошибке отметил визит и потом откатил, клиент остаётся выше в списке «Müştərilər». Сумма и число визитов при этом считаются правильно (только completed, CLIENT-01).

## Дефекты

Нет.

## Не проверено

- **Локальный прогон** — Maven Central закрыт; компиляция и прогон только в CI (наблюдаемо зелёный).
- **`startsAt` ровно `now − 365 д` через API** — с идущими часами детерминированно не воспроизвести; граница проверена unit-тестом валидатора с фиксированным `now`.
- **`\u0000` в `notes`** — вероятно тот же 500, что CLIENT-01 F-4 (TECH-10), не проверял.
- **Free vs Pro, light/dark, AZ/RU/EN, без сети** — задача только backend, правила одинаковы для Free и Pro, UI ещё нет.
- **Онлайн-записи в одной таблице с ручными** — BOOKING-02, ещё нет.

## В бэклог (не блокирует)

1. Sergei (аналитик): в спеке APPT-01 правило 7 («Changing `serviceId` re-applies defaults») и правило 8 обновить по D-73, чтобы документ был самодостаточным.
2. Sergei: Leyla F-2 — 404 у `updateAppointment` в OpenAPI (уже в её отчёте).
3. Ivan (mobile): после отката completed → scheduled клиент остаётся наверху списка (см. выше) — учесть в тексте/UX, если мастер спросит; менять бэкенд не нужно.
4. TECH-10: проверить `\u0000` в `notes` записи вместе с заметками клиента.

## Чеклист для Tural (3–5 мин, на телефоне)

Экранов пока нет: эта задача только backend. Ручная проверка будет вместе с календарём и формой записи (UI-25, UI-26). Тогда:

1. Создай запись «Aysel Məmmədova» на завтра 11:00, услуга «Pedikür» → в календаре 11:00–12:00, цена и длительность взяты из услуги, буквы ə на месте.
2. Создай вторую запись на завтра 11:30 → приложение предупреждает о пересечении; нажми «всё равно сохранить» → обе записи видны.
3. Поставь запись ровно на 12:00 (сразу после первой) → предупреждения нет.
4. Создай запись на 23:55 → она в календаре в этот же день, не на следующий.
5. Отметь вчерашнюю запись «завершена», потом верни в «запланирована» → оба раза получается; будущую запись «завершить» нельзя — понятное сообщение на азербайджанском, текст не обрезан.
6. Отмени запись → её место в календаре свободно, на это время можно записать другого клиента без предупреждения; отменённую вернуть нельзя.
7. Без интернета попробуй создать запись → понятное сообщение, приложение не падает.
8. Календарь в тёмной теме и на RU/EN → длинное имя и название услуги читаются.
