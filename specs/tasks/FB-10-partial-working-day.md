## 🎫 TASK: [FB-10] Неполный рабочий день на конкретную дату (закрыть часть времени)

Статус: черновик спеки для Nigar · Автор: Sergei · 22.12.2026
Источник: замечание Tural №4 на приёмке 22.12.2026; решение Tural 22.12 19:12 «делаем до релиза 1» (снимает Q-57, меняет часть D-49 «особых часов на дату в R1 нет»).
Исполнители (предложение): backend **Rufat** (движок слотов, конфликты, миграция) · mobile **Ivan** (лист, календарь; рутину можно отдать Yuri) · web **Fidan** (только проверка, кода нет) · дизайн **Aleksandra** (2–3 варианта листа, Tural выбирает) · QA **Idrak**.
Сложность: backend **M**, mobile **M**, web **—**.
OpenAPI: **0.9.0** (`DayOff`, `CreateDayOffRequest`, `UpdateDayOffRequest`, `ScheduleConflictReason`). Модель данных: `specs/data-models.md` §6.3.

### Context

Сейчас мастер может закрыть только целый день (`days_off`). В жизни чаще нужно закрыть часть дня: «24 декабря ухожу в 17:00, а не в 18:00» или «после обеда вернусь в 15:00, а не в 14:00». Без этого клиент онлайн записывается на время, когда мастера нет. Обход сейчас — создать фиктивную ручную запись, это неудобно и портит статистику.

### User stories

1. Как мастер, я выбираю дату и говорю «ухожу раньше, в 17:00» — после 17:00 в этот день онлайн-записи нет.
2. Как мастер, я выбираю дату и говорю «приду позже, в 11:00» — до 11:00 в этот день онлайн-записи нет.
3. Как мастер, я выбираю дату и закрываю промежуток «14:00–15:00» (например, продлеваю обед до 15:00) — в этот промежуток онлайн-записи нет.
4. Как мастер, если на закрытое время уже есть записи, я вижу их список и сам решаю, что с ними делать; ничего не отменяется и не удаляется.
5. Как мастер, я вижу закрытое время в «İş qrafiki» (список «İstirahət günləri») и в календаре, могу изменить или удалить его.
6. Как клиент на странице записи, я просто не вижу закрытого времени; причину мне не показывают.

### Решение по модели (предложение Sergei)

Закрытое время на дату — это та же запись `days_off`, только с часами. Новых таблиц и эндпоинтов нет.

| Вариант | Что хранится | Плюсы | Минусы |
|---|---|---|---|
| A. Особые часы на дату (полная замена расписания дня: начало, конец, перерывы) | новая таблица `date_overrides` + перерывы | умеет и сокращать, и **продлевать** день, открывать выходной | новая сущность, новый CRUD, правила приоритета с недельным графиком, при смене недельного графика особые часы «устаревают» |
| **B. Закрытый промежуток на дату (выбран)** | `days_off` + `start_time`, `end_time` (оба `NULL` = целый день) | минимум изменений: тот же CRUD, тот же список, те же конфликты; хорошо сочетается с последующей сменой недельного графика | нельзя **добавить** рабочее время (поработать в воскресенье, задержаться до 20:00) |

Открытые концы: `startTime = null` — «с начала дня», `endTime = null` — «до конца дня». Так «ухожу в 17:00» остаётся верным, даже если мастер потом поменяет недельный конец дня с 18:00 на 19:00.

⚠️ Assumption (needs confirmation): в R1 нужно только **закрывать** время. Добавить рабочее время на дату (выйти в выходной, задержаться) — вне scope, вопрос к Tural (Q-A в отчёте).

### Scope

1. Backend: поля `startTime` / `endTime` у дня-исключения (`days_off`), валидация, пересечения, лимит, миграция.
2. Backend: движок слотов (`/public/masters/{slug}/slots`), повторная проверка при создании онлайн-записи, `GET /v1/me/schedule-conflicts` (новая причина `time_off`).
3. Mobile: режим «Saatlar» в листе добавления/правки исключения (UI-31), строка в списке «İstirahət günləri», отметка в календаре (неделя, месяц, день), лист конфликтов после сохранения.
4. Дизайн: Aleksandra — 2–3 варианта листа (режим «Saatlar»), Tural выбирает; затем `specs/screens/M-schedule.md`.

### Flow

**A. «Ухожу раньше»** (недельный график Пт 10:00–18:00, перерыв 13:00–14:00; дата 26.12.2026, пятница):
1. «Ayarlar → İş qrafiki → İstirahət günü əlavə et» → лист, режим «Saatlar».
2. Дата 26.12 → вариант «Tez çıxıram» → время 17:00 (по умолчанию: недельный конец дня минус 1 ч).
3. Превью под полями: «26 dekabr iş vaxtı: 10:00–13:00, 14:00–17:00».
4. «Saxla» → `POST /v1/me/days-off {"startDate":"2026-12-26","endDate":"2026-12-26","startTime":"17:00","endTime":null,"label":null}` → `201`.
5. Mobile → `GET /v1/me/schedule-conflicts?from=2026-12-26&to=2026-12-26`. `total = 0` → тост «Yadda saxlanıldı». `total > 0` → лист «Qrafikdən kənar qeydlər» (как UI-31), у пунктов причина «Bağlı saatlar».
6. Слоты 26.12 для услуги 60 мин: `10:00…12:00`, `14:00…16:00`; `16:15` и позже не предлагаются.

**B. «Приду позже»:** вариант «Gec gəlirəm», время 11:00 → `{"startTime":null,"endTime":"11:00"}`.

**C. «Продлеваю обед»:** вариант «Aralığı bağla», 14:00–15:00 → `{"startTime":"14:00","endTime":"15:00"}`. Для дня с перерывом 13:00–14:00 значения по умолчанию: начало = конец перерыва (14:00), конец = начало + 1 ч.

**D. Правка / удаление:** тап по строке в списке → тот же лист с заполненными полями → `PATCH /v1/me/days-off/{id}` (только изменённые поля) или «Sil» → `DELETE`. После `PATCH` — снова проверка конфликтов (шаг 5), после `DELETE` — нет.

### Business Rules

**Модель и валидация (backend)**

1. Исключение графика (`DayOff`) получает два поля: `startTime`, `endTime` — `HH:mm` или `null`.
   - оба `null` → **весь день** (как сейчас, диапазон дат разрешён);
   - хотя бы одно не `null` → **часть дня**: закрыт промежуток `[startTime ?? 00:00, endTime ?? 24:00)` локального дня Asia/Baku.
2. Часть дня — только одна дата: `startDate = endDate`, иначе `400 DAY_OFF_INVALID {reason: partial_range}`.
3. Время на сетке 15 минут (`mm ∈ {00,15,30,45}`), `00:00 ≤ startTime`, `endTime ≤ 23:45`; иначе `400 DAY_OFF_INVALID {reason: not_on_grid}`. Если заданы оба: `startTime < endTime`, иначе `{reason: time_order}`.
4. Нельзя `startTime = "00:00"` при `endTime = null` (это весь день, используйте полный выходной) → `{reason: whole_day}`.
5. Даты — как сейчас (release-1 §6.9.2): создание `startDate ≥ today`, `endDate ≤ today + 365`; правка не трогает прошедшую неизменённую `startDate`. Для части дня это значит: закрыть время **сегодня** можно, вчера — нельзя (`start_in_past`). Закрыть сегодня уже прошедший промежуток (сейчас 16:00, закрываю 14:00–15:00) разрешено, эффекта нет.
6. Backend **не** проверяет, что промежуток попадает в рабочее время и что день рабочий: недельный график может измениться позже, и закрытие должно сработать. Эти подсказки — только в mobile (правило 17).
7. Пересечения (inclusive по датам, half-open по времени). Каждое исключение на дате D занимает: весь день → `[00:00, 24:00)`; часть дня → правило 1. Два исключения одного мастера пересекаются, если у них есть общая дата и на ней их промежутки пересекаются. Касание разрешено (`14:00–15:00` и `15:00–16:00`; полный выходной 25.12 и часть дня 26.12). Пересечение → `409 DAY_OFF_OVERLAP {details.conflictingDayOffId}`. Следствие: часть дня внутри отпуска невозможна; несколько непересекающихся частей на одну дату — можно.
8. `label` — как сейчас (0–60, видит только мастер).
9. Лимит: части дня считаются в общий технический лимит **100** текущих и будущих исключений (`endDate ≥ today`) → `422 DAY_OFF_LIMIT`. Отдельного лимита на дату нет.
10. `PATCH`: поле отсутствует — не меняется; `null` — открытый конец (или весь день, если оба станут `null`). Правила 2–7 проверяются для **итогового** состояния. Пример: у части дня `PATCH {"endDate":"2026-12-27"}` → `partial_range`. Превратить часть дня в весь день: `PATCH {"startTime":null,"endTime":null}`.
11. Прошедшие исключения (`endDate < today`) — как сейчас: не возвращаются, `PATCH`/`DELETE` → `404 NOT_FOUND`. Часть дня на сегодня видна до 24:00 по Баку.
12. Все записи в `days_off` — под блокировкой бизнеса (как сейчас), поэтому онлайн-запись не проскочит в момент сохранения.

**Слоты и онлайн-запись**

13. Эффективное рабочее время даты D (заменяет формулу release-1 §6.9):
    ```
    если D внутри исключения «весь день» → нет рабочего времени
    иначе если weekday(D) нерабочий → нет рабочего времени
    иначе → [start, end) недельного дня − все перерывы − все закрытые промежутки (часть дня) даты D
    ```
    Шаг 3 алгоритма слотов (release-1 §6.12) использует эти интервалы. Услуга целиком внутри одного интервала. Буфер вокруг закрытого промежутка не применяется (как вокруг перерыва).
14. `POST /v1/public/masters/{slug}/bookings` под блокировкой бизнеса считает те же интервалы. Время, закрытое после того, как клиент загрузил слоты → `409 SLOT_UNAVAILABLE` (страница показывает существующий текст «время занято» и обновляет слоты). Ответ API никогда не говорит, почему время недоступно.
15. Если закрытые промежутки съели всё рабочее время даты, дата на странице записи выглядит как день без свободного времени (как сейчас).

**Конфликты (существующие записи)**

16. `GET /v1/me/schedule-conflicts` — новая причина `time_off`. Порядок проверки для записи `scheduled`, `startsAt ≥ now`: `day_off` (дата внутри исключения «весь день») → `time_off` (`[startsAt, endsAt)` пересекает закрытый промежуток своей даты) → `outside_working_hours` (не помещается целиком в один интервал правила 13). Записи **не** отменяются, не переносятся и не меняются (D-43). Ручную запись в закрытое время можно создать без предупреждения (release-1 §6.10 rule 5).

**Mobile**

17. Лист исключения: третий режим «Saatlar» рядом с «Gün» и «Tarix aralığı». В режиме «Saatlar»: одна дата (сегодня … сегодня + 365), три варианта — «Tez çıxıram» (одно время → `startTime`, `endTime = null`), «Gec gəlirəm» (одно время → `startTime = null`, `endTime`), «Aralığı bağla» (два времени). Колесо времени — шаг 15 мин.
    - Значения по умолчанию берутся из недельного графика выбранной даты: «Tez çıxıram» = конец дня − 60 мин; «Gec gəlirəm» = начало дня + 60 мин; «Aralığı bağla» = конец первого перерыва … + 60 мин, без перерыва — 13:00–14:00.
    - Превью «{date} iş vaxtı: …» — интервалы правила 13 для этой даты с учётом нового промежутка и уже сохранённых.
    - Дата нерабочая по неделе или внутри полного выходного → режим недоступен для этой даты, подсказка `partial_not_working_day`, «Saxla» неактивна.
    - Промежуток не убирает ни минуты рабочего времени → подсказка `partial_no_effect`, «Saxla» неактивна.
    - Промежуток убирает всё рабочее время → подсказка `partial_whole_day` (предложить режим «Gün»), «Saxla» активна.
18. Ошибки сервера: `DAY_OFF_OVERLAP` → `err_partial_overlap`; `DAY_OFF_INVALID` `partial_range | not_on_grid | time_order | whole_day` → `err_hours_order` (для `time_order`) или `error_generic` (остальные — не должны случаться из UI); прочие — как UI-31 rule 3.
19. Список «İstirahət günləri»: часть дня — строка «26 dekabr · Bağlı: 17:00 – gün sonu» / «26 dekabr · Bağlı: gün əvvəli – 11:00» / «26 dekabr · Bağlı: 14:00 – 15:00», затем `· {label}`, если есть. Сортировка: `startDate`, затем начало промежутка (весь день и `startTime = null` раньше).
20. Календарь: неделя и день — в списке дня строка `calendar_closed` («Bağlı: 17:00 – gün sonu») на месте по времени, без тапа на запись (тап открывает лист правки исключения); месяц — приглушённая точка-контур (весь день — существующая штриховка, D-98). Источник — `GET /v1/me/days-off` (кэш сессии, обновление после любой записи, UI-31 rule 7).
21. После успешного создания/правки части дня — `GET /v1/me/schedule-conflicts?from=max(date,today)&to=date` (UI-31 rule 4). Чип причины `time_off` → `conflict_reason_time_off`.
22. Free и Pro — одинаково (D-45).

### Edge cases

| Случай | Ожидание |
|---|---|
| Сейчас 23:50 24.12, мастер закрывает 24.12 с 17:00 | `201`; запись на 24.12 после 17:00 уже недоступна по lead time; конфликты считаются только для `startsAt ≥ now` |
| Закрытие на 25.12 создано в 00:05 25.12 по Баку (24.12 20:05 UTC) | `startDate = today` по Баку → `201`. Дата «сегодня» считается в Asia/Baku, не в UTC |
| Запись вчера 23:00–23:45 с буфером 30 мин и «Gec gəlirəm 11:00» сегодня | Буфер вчерашней записи (D-80) и закрытие действуют независимо; первый слот — 11:00 |
| Существующая запись 16:30–17:30, «Tez çıxıram 17:00» | Сохраняется; конфликт `time_off`; запись не меняется |
| Запись 17:00–18:00 со статусом `cancelled` / `completed` | Не конфликт |
| Отпуск 20.12–05.01 и часть дня 26.12 | `409 DAY_OFF_OVERLAP` |
| Две части 26.12: до 11:00 и с 17:00 | Обе сохраняются; рабочее время 11:00–13:00, 14:00–17:00 |
| Мастер потом меняет недельный конец пятницы 18:00 → 19:00 | 26.12 закрыто с 17:00 до конца дня (открытый конец); 18:00–19:00 тоже закрыто |
| Мастер потом делает пятницу выходной | Часть дня на 26.12 остаётся в списке, эффекта нет; mobile не удаляет её сам |
| Клиент загрузил слоты в 10:00, мастер закрыл 14:00–15:00 в 10:05, клиент жмёт 14:00 в 10:06 | `409 SLOT_UNAVAILABLE`, запись не создаётся |
| `{"startDate":"2026-12-26","endDate":"2026-12-28","startTime":"17:00"}` | `400 DAY_OFF_INVALID {reason: partial_range}` |
| `{"startTime":"17:10"}` | `400 DAY_OFF_INVALID {reason: not_on_grid}` |
| `{"startTime":"15:00","endTime":"14:00"}` | `400 DAY_OFF_INVALID {reason: time_order}` |
| Часовой пояс | Азербайджан без перехода на летнее время (UTC+4 круглый год); все вычисления — в `Asia/Baku` через tz-базу, не через фиксированное смещение |

### ⚠️ Discrepancies / Open Questions

1. `specs/release-1.md` §3.2 («особые часы на дату — вне R1»), §6.9 (формула), §6.9.2, §6.12 шаг 3, D-49 («особых часов на дату в R1 нет», Q-57) — устарели после решения Tural 22.12. Рекомендация: Nigar записывает D-136, Sergei потом обновляет release-1.
2. ⚠️ Assumption: только закрытие времени, без добавления (см. выше). Вопрос Tural.

### ✅ Acceptance Criteria

**Validation**
- [ ] When `POST /v1/me/days-off` has `startTime:"17:00"`, `endTime:null`, `startDate = endDate`, then `201` and the response `DayOff` has `startTime:"17:00"`, `endTime:null`.
- [ ] When `startTime` or `endTime` is set and `startDate ≠ endDate`, then `400 DAY_OFF_INVALID` with `details.reason = partial_range`, nothing saved.
- [ ] When a time is not on the 15-minute grid or `endTime > "23:45"`, then `400 DAY_OFF_INVALID {reason: not_on_grid}`.
- [ ] When both times are set and `startTime ≥ endTime`, then `400 DAY_OFF_INVALID {reason: time_order}`.
- [ ] When `startTime:"00:00"` and `endTime:null`, then `400 DAY_OFF_INVALID {reason: whole_day}`.
- [ ] When `startTime:"17:0"` or `startTime: 17`, then `400 VALIDATION_ERROR {field: startTime}` (strict types, TECH-05).
- [ ] When a partial day is created for yesterday (Baku date), then `400 DAY_OFF_INVALID {reason: start_in_past}`.

**Core Logic**
- [ ] Given Fri 10:00–18:00 with break 13:00–14:00 and a partial day 26.12 `17:00–null`, when slots for a 60-min service are requested for 26.12, then slots are `10:00…12:00` and `14:00…16:00` (step 15), nothing ≥ `16:15`.
- [ ] Given a partial day `null–11:00`, then the first slot of that date is `11:00`.
- [ ] Given a partial day `14:00–15:00` and break `13:00–14:00`, then no slot of a 60-min service starts in `12:15…14:45`.
- [ ] Given buffer 15 min and a partial day `14:00–15:00`, then `15:00` is offered (buffer not applied around a closure).
- [ ] Given two partial days on one date `null–11:00` and `17:00–null`, both are saved and both apply.
- [ ] When the weekly end of Friday changes from 18:00 to 19:00 after the partial day `17:00–null`, then no slot on 26.12 starts at or after 17:00.
- [ ] When a closure is saved, then no existing appointment changes (`status`, `startsAt`, `updatedAt` unchanged).
- [ ] Given an appointment 16:30–17:30 `scheduled` and a partial day `17:00–null`, when `GET /v1/me/schedule-conflicts` is called, then the item has `reason: time_off`.
- [ ] Given the same appointment and a full day off on that date, then `reason: day_off` (full day wins).
- [ ] When a partial day ends the working time on a date completely, then the date has empty `slots` and the response does not say why.

**Error Handling**
- [ ] When a partial day overlaps a full day-off range or another partial day on the same date, then `409 DAY_OFF_OVERLAP` with `details.conflictingDayOffId`.
- [ ] When two partial days only touch (`14:00–15:00` and `15:00–16:00`), then both are saved.
- [ ] When the master has 100 current or future exceptions (full and partial together), then the 101st → `422 DAY_OFF_LIMIT`.
- [ ] When an online booking `POST` targets a time closed after the slots were loaded, then `409 SLOT_UNAVAILABLE` and no appointment is created.
- [ ] When `PATCH` sets `endDate` of a partial day to another date, then `400 DAY_OFF_INVALID {reason: partial_range}`.
- [ ] When `PATCH {"startTime":null,"endTime":null}` on a partial day, then it becomes a full day off (`200`) and the overlap check runs again.

**Security**
- [ ] `label` and client data of conflicts are never written to logs (as UI-31 rule 9).
- [ ] `PATCH`/`DELETE` of another master's exception → `404 NOT_FOUND`.
- [ ] Public endpoints (`/public/masters/{slug}`, `/slots`) return no closure times, labels or reasons.

**API Contract**
- [ ] `DayOff` always contains `startTime` and `endTime` (`null` for full days); old full days read back as `startTime:null, endTime:null`.
- [ ] `ScheduleConflictReason` enum = `day_off | time_off | outside_working_hours`.
- [ ] `day_off.created` event has `properties = {days: 1, partial: true}` for a partial day.

**Mobile**
- [ ] When «Tez çıxıram» 17:00 is saved for 26.12, then the request body is `{startDate:"2026-12-26", endDate:"2026-12-26", startTime:"17:00", endTime:null, label:null}` and the list shows «26 dekabr · Bağlı: 17:00 – gün sonu».
- [ ] When the chosen date is non-working by the weekly schedule, then mode «Saatlar» shows `partial_not_working_day` and «Saxla» is disabled.
- [ ] When the closure removes no working time, then `partial_no_effect` is shown and «Saxla» is disabled.
- [ ] The preview line shows the resulting intervals of the date (e.g. «10:00–13:00, 14:00–17:00»).
- [ ] When conflicts `total > 0` after saving, then the conflicts sheet opens with chip «Bağlı saatlar».
- [ ] Calendar week view shows «Bağlı: 17:00 – gün sonu» on 26.12; month view shows the outline marker.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| GET | `/v1/me/days-off` | yes |
| POST | `/v1/me/days-off` | yes |
| PATCH | `/v1/me/days-off/{dayOffId}` | yes |
| DELETE | `/v1/me/days-off/{dayOffId}` | yes |
| GET | `/v1/me/schedule-conflicts` | yes |
| GET | `/v1/public/masters/{slug}/slots` | no |
| POST | `/v1/public/masters/{slug}/bookings` | no |

### Данные: миграция

Следующая свободная Flyway-миграция на момент merge (D-115: V1 не трогаем; номер зависит от того, какие из V2…V6 уже в `main`), имя `V{n}__days_off_partial.sql`:

```sql
ALTER TABLE days_off
  ADD COLUMN start_time time NULL,
  ADD COLUMN end_time   time NULL,
  ADD CONSTRAINT days_off_partial_single_date CHECK ((start_time IS NULL AND end_time IS NULL) OR start_date = end_date),
  ADD CONSTRAINT days_off_time_grid CHECK (
        (start_time IS NULL OR (extract(minute FROM start_time)::int % 15 = 0 AND extract(second FROM start_time) = 0))
    AND (end_time   IS NULL OR (extract(minute FROM end_time)::int % 15 = 0 AND extract(second FROM end_time) = 0 AND end_time <= '23:45'))),
  ADD CONSTRAINT days_off_time_order CHECK (start_time IS NULL OR end_time IS NULL OR start_time < end_time),
  ADD CONSTRAINT days_off_not_whole_day CHECK (NOT (start_time = '00:00' AND end_time IS NULL));
```

Существующие строки получают `NULL, NULL` = весь день, поведение не меняется. Индексы не нужны (`(business_id, end_date)` уже есть).

### 📎 Dependencies

- PROFILE-05 (days off, конфликты), BOOKING-01/02 (движок слотов), UI-31 (лист и список), UI-25 (календарь) — всё в `main`.
- Варианты листа от Aleksandra → выбор Tural → `M-schedule.md`.

### 🚫 Out of Scope

- Добавить рабочее время на дату (выйти в выходной, задержаться после конца дня) — вопрос Tural.
- Часть дня на диапазон дат («всю неделю ухожу в 17:00») и повторяющиеся закрытия.
- Сообщения клиентам о закрытом времени (D-32), автоматический перенос или отмена записей.
- Предупреждение при ручной записи в закрытое время (release-1 §6.10 rule 5 без изменений).

### Localization

| Key | AZ | RU | EN |
|---|---|---|---|
| `days_off_mode_hours` | Saatlar | Часы | Hours |
| `partial_leave_early` | Tez çıxıram | Ухожу раньше | Leaving early |
| `partial_come_late` | Gec gəlirəm | Приду позже | Coming later |
| `partial_close_range` | Aralığı bağla | Закрыть промежуток | Close a time range |
| `partial_preview` | {date} iş vaxtı: {intervals} | {date} рабочее время: {intervals} | {date} working time: {intervals} |
| `closed_interval` | Bağlı: {from} – {to} | Закрыто: {from} – {to} | Closed: {from} – {to} |
| `closed_day_start` | gün əvvəli | начало дня | start of day |
| `closed_day_end` | gün sonu | конец дня | end of day |
| `calendar_closed` | = `closed_interval` | = `closed_interval` | = `closed_interval` |
| `partial_not_working_day` | Bu gün onsuz da iş günü deyil | В этот день вы и так не работаете | You don't work on this day anyway |
| `partial_no_effect` | Bu saatlar onsuz da iş vaxtından kənardadır | Это время и так вне рабочих часов | This time is already outside your working hours |
| `partial_whole_day` | Bütün iş vaxtı bağlanır. Bütün günü istirahət etmək üçün «Gün» seçin | Закрывается всё рабочее время. Для выходного выберите «День» | All working time is closed. To take the whole day off, choose «Day» |
| `err_partial_overlap` | Bu vaxt artıq bağlıdır | Это время уже закрыто | This time is already closed |
| `conflict_reason_time_off` | Bağlı saatlar | Закрытое время | Closed hours |

Тексты без падежных окончаний после времени (`17:00-dan` зависит от того, как читается число: `on yeddi-dən`, `on doqquz-dan`): открытый конец пишется словами `closed_day_start` / `closed_day_end`.
