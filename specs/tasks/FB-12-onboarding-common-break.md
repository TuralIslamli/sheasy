## 🎫 TASK: [FB-12] Общий перерыв на шаге онбординга «İş saatları» (по умолчанию 13:00–14:00)

Статус: черновик спеки для Nigar · Автор: Sergei · 22.12.2026
Источник: замечание Tural №3 на приёмке 22.12.2026.
Исполнители (предложение): дизайн **Aleksandra** (один вариант — изменение экрана) · mobile **Yuri** (ревью Ivan) · QA **Idrak**.
Сложность: mobile **S**, backend **нет**.
OpenAPI: без изменений, используется `PUT /v1/me/working-hours` (PROFILE-03).

### Context

Новый мастер на онбординге задаёт часы, но не перерыв; перерыв можно добавить только потом в «İş qrafiki». Пока мастер этого не сделал, клиенты онлайн записываются на обед. У большинства мастеров обед один на всю неделю, поэтому предлагаем его сразу.

### User stories

1. Как новый мастер, на шаге «İş saatları» я вижу общий перерыв 13:00–14:00, уже включённый для всех выбранных рабочих дней.
2. Как новый мастер, я меняю время перерыва или выключаю его одним переключателем.
3. Как клиент, я не могу записаться онлайн на время перерыва мастера.

### Scope

1. `HoursStep` / `WorkHoursPicker` (онбординг, шаг 3/3): блок «Ümumi fasilə» под полями часов.
2. Тело `PUT /v1/me/working-hours` с перерывом на каждом выбранном дне.
3. Обновление текста `onb_hours_later`.
4. Прототип Aleksandra: `docs/design/prototypes/mobile-r1/index.html?screen=onbhours` и `specs/screens/A-onboarding.md` §5.

### Flow

1. Шаг «İş saatları»: дни Be–Şə выбраны, часы 10:00–19:00 (как сейчас), ниже блок «Ümumi fasilə»: переключатель **включён**, «Başlama 13:00» – «Bitmə 14:00».
2. «Saxla» → `PUT /v1/me/working-hours` с телом вида
   `{"days":[{"weekday":1,"isWorking":true,"start":"10:00","end":"19:00","breaks":[{"start":"13:00","end":"14:00"}]}, … weekday 2…6 так же]}`
   (воскресенье не передаётся = нерабочий) → `200` → Welcome.
3. В «Ayarlar → İş qrafiki» строка «Ümumi fasilə · 13:00 – 14:00 · 6 gün» (вычисляется, D-112, FB-04).
4. На странице записи 13:00–14:00 закрыто (существующий движок слотов: услуга не пересекает перерыв).

### Business Rules

1. Блок «Ümumi fasilə»: переключатель (по умолчанию **вкл**) + два поля времени «Başlama» / «Bitmə» с тем же колесом, что у часов (шаг 15 мин). Значения по умолчанию **13:00** и **14:00**. При выключенном переключателе поля скрыты (значения запоминаются до конца шага).
2. Перерыв применяется ко **всем выбранным** дням одинаково. Отдельный перерыв для одного дня на онбординге не задаётся (это в «İş qrafiki»).
3. Проверки (локально, до отправки), при ошибке «Saxla» неактивна, текст ошибки под блоком перерыва:
   - начало перерыва ≥ конца → `err_break_order`;
   - перерыв не строго внутри часов (`start < breakStart` и `breakEnd < end`) → `err_break_outside` (пример: часы 14:00–20:00 и перерыв 13:00–14:00).
   Ошибка показывается сразу при изменении (не ждёт ухода из поля). Перерыв **не** сдвигается и **не** выключается автоматически.
4. Переключатель выключен → каждый выбранный день уходит с `breaks: []` (как до этой задачи).
5. «Keç» → ничего не отправляется (как сейчас); часов и перерыва нет, онлайн-запись не готова (`working_hours` в `missing`).
6. Сервер — источник истины: `400 WORKING_HOURS_INVALID` с `reason` `break_outside_hours` / `break_start_not_before_end` → тот же текст под блоком перерыва; прочие причины — как сейчас.
7. Существующие мастера (онбординг пройден) не затрагиваются: перерыв никому не добавляется, миграции нет.
8. Назад со следующего экрана → значения блока сохраняются (как у полей часов, A-onboarding §2).
9. Free и Pro — одинаково.

### Edge cases

| Случай | Ожидание |
|---|---|
| Часы 10:00–13:00, перерыв 13:00–14:00 | `err_break_outside`, «Saxla» неактивна; мастер меняет перерыв или выключает его |
| Часы 13:00–14:15, перерыв 13:00–14:00 | `err_break_outside` (перерыв должен начинаться позже начала дня) |
| Перерыв 13:00–13:00 | `err_break_order` |
| Выбран один день | Перерыв уходит только для него |
| Ни одного дня не выбрано | Существующая ошибка `err_no_days`, блок перерыва не проверяется |
| Мастер выключил перерыв, затем включил | Возвращаются последние введённые значения |
| Сразу после онбординга существующие записи | Их нет (новый аккаунт) — проверка конфликтов не нужна |

### ⚠️ Discrepancies / Open Questions

1. `specs/release-1.md` US-M-02 и §6.9.1 rule 6 («по умолчанию без перерывов»), `specs/tasks/R1/UI-22-mobile-onboarding-name-hours.md` rule 3 и AC (`breaks:[]`), `specs/screens/A-onboarding.md` §5 и текст `onb_hours_later` — устарели. Рекомендация: обновить после приёмки FB-12.

### ✅ Acceptance Criteria

- [ ] When the Hours step opens, then «Ümumi fasilə» is on with 13:00 – 14:00.
- [ ] When Mon–Sat 10:00–19:00 with the default break is saved, then `PUT /v1/me/working-hours` has 6 days, each `{isWorking:true, start:"10:00", end:"19:00", breaks:[{start:"13:00", end:"14:00"}]}`, and no Sunday.
- [ ] When the switch is off and Mon–Fri 09:00–18:00 is saved, then each day has `breaks: []`.
- [ ] When the break is changed to 12:30–13:30, then every selected day gets `{start:"12:30", end:"13:30"}`.
- [ ] When hours are 14:00–20:00 and the break is 13:00–14:00, then `err_break_outside` is shown immediately and «Saxla» is disabled.
- [ ] When break start ≥ break end, then `err_break_order` is shown and «Saxla» is disabled.
- [ ] When the server answers `400 WORKING_HOURS_INVALID {reason: break_outside_hours}`, then `err_break_outside` is shown under the break block (not the generic error).
- [ ] When «Keç» is tapped, then no request is sent.
- [ ] After saving with the default break, «İş qrafiki» shows «Ümumi fasilə · 13:00 – 14:00 · 6 gün».
- [ ] After saving with the default break, `GET /v1/public/masters/{slug}/slots` for a 60-min service on a working day has no slot in `12:15…13:45`.
- [ ] A master who finished onboarding before this change has an unchanged schedule.

### Definition of Done

`flutter analyze` без ошибок; widget-тесты: по умолчанию вкл, выключение, обе ошибки, тело `PUT`; golden `WorkHoursPicker` с блоком перерыва (light + dark, 320 pt, масштаб 1.3); AZ/RU/EN.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| PUT | `/v1/me/working-hours` | yes |

### 📎 Dependencies

UI-22 (онбординг), FB-04 (строка «Ümumi fasilə» в «İş qrafiki», D-112) — в `main`.

### 🚫 Out of Scope

- Разные перерывы по дням и несколько перерывов на онбординге.
- Добавление перерыва существующим мастерам.
- Изменения backend.

### Localization

| Key | AZ | RU | EN |
|---|---|---|---|
| `onb_break_label` | Ümumi fasilə | Общий перерыв | Common break |
| `onb_break_hint` | Bütün iş günlərinə tətbiq olunur. Bu vaxt online qeyd bağlıdır | Применяется ко всем рабочим дням. В это время онлайн-запись закрыта | Applies to all working days. Online booking is closed at this time |
| `err_break_order` | Fasilənin başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало перерыва должно быть раньше окончания | Break start must be before its end |
| `err_break_outside` | Fasilə iş saatlarının içində olmalıdır | Перерыв должен быть внутри рабочих часов | The break must be within working hours |
| `onb_hours_later` (изменён) | İstirahət günlərini və ayrı günlər üçün fasiləni sonra Ayarlar → İş qrafiki bölməsində dəyişə bilərsiniz. | Выходные и перерыв для отдельных дней можно изменить позже: Настройки → График работы. | You can change days off and breaks for single days later in Settings → Work schedule. |
