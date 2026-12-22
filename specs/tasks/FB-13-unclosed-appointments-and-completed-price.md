## 🎫 TASK: [FB-13] Незакрытые прошедшие записи на Главной, цена при «Tamamlandı», «Məbləğ» только по завершённым

Статус: черновик спеки для Nigar · Автор: Sergei · 22.12.2026
Источник: замечание Tural №6/№7 на приёмке 22.12 («деньги в балансе только после Tamamlandı»); аудит Idrak 22.12 №2, №4, №5, №9; решения Tural 22.12 19:32: блок прошедших незакрытых записей на Главной с закрытием одним нажатием; цену можно поправить при «Tamamlandı»; цену завершённой записи можно менять, отмена окончательна.
Исполнители (предложение): backend — **готово в PR #200** (ветка `fix/AUD-02-backend`, Rufat) · mobile **Ivan** · дизайн **Aleksandra**: два варианта блока, выбирает Tural (D-149) — A «список в блоке», до 3 строк (рекомендация Aleksandra), и B «одна карточка за раз» со счётчиком «1/3» (прототип `docs/design/prototypes/aud-22-12/unclosed.html`, ветка `design/AUD-07-variants`); лист цены — один вариант · QA **Idrak**.
Сложность: backend **готово**, mobile **M**.
OpenAPI: контракт цены описан в PR #200 (`ChangeStatusRequest.priceAmount`, описания `PATCH /v1/appointments/{appointmentId}` и `POST …/status`); эта ветка эти строки не меняет. Ниже — тот же контракт словами.

### Context

«Məbləğ» на Главной сейчас считает все записи дня, кроме отменённых, — это выглядит как уже заработанные деньги, хотя клиент ещё не пришёл. После того как «Məbləğ» будет считать только «Tamamlandı», прошедшие и не отмеченные записи выпадут из денег, а Главная их сейчас вообще не показывает (список «Gözləyən qeydlər» — только будущие). Ещё клиент часто платит другую сумму (скидка, доплата), а поправить цену можно только через возврат статуса.

### User stories

1. Как мастер, я вижу на Главной «Məbləğ» — сумму только завершённых сегодня записей.
2. Как мастер, я вижу на Главной блок прошедших записей, которые я не отметила, и закрываю каждую одним нажатием «Tamamlandı».
3. Как мастер, при «Tamamlandı» в карточке записи я вижу цену и могу её поправить перед подтверждением.
4. Как мастер, я могу поправить цену уже завершённой записи.
5. Как мастер, я не могу вернуть отменённую запись (отмена окончательна, как сейчас).

### Scope

1. Backend (PR #200): необязательное поле `priceAmount` в `POST /v1/appointments/{id}/status`; `PATCH` завершённой записи только с `priceAmount`.
2. Mobile Главная: «Məbləğ» = только `completed`; новый блок «Bağlanmamış qeydlər».
3. Mobile Календарь: итог дня = только `completed` (одна функция суммы с Главной).
4. Mobile карточка записи: лист «Tamamlandı» с ценой; для `completed` — действие «Məbləği dəyiş».
5. Обновление всех экранов после смены статуса или цены (аудит Idrak №2).

### Flow

**A. Закрыть одним нажатием (Главная):**
1. Главная загружает `GET /v1/appointments?from={today−30}&to={today}&status=scheduled` и оставляет записи с `endsAt ≤ now`.
2. Блок «Bağlanmamış qeydlər (2)»: строки «Dünən 18:00 · Aysel · Manikür · 20 ₼» с кнопкой «Tamamlandı» и меню «⋯».
3. Тап «Tamamlandı» → `POST /v1/appointments/{id}/status {"status":"completed"}` → `200` → строка исчезает, снэкбар «Tamamlandı · 20 ₼» с «Geri al» (5 с). «Geri al» → `POST …/status {"status":"scheduled"}`.
4. Если запись была сегодняшней — «Məbləğ» растёт на 20 ₼ сразу после `200`.

**B. Цена при завершении (карточка записи или «⋯ → Məbləği dəyiş və tamamla»):**
1. «Tamamlandı» → лист «Qeydi tamamla»: поле «Məbləğ, ₼» с ценой записи (`20.00` → показывается `20`), кнопка «Tamamla».
2. Мастер меняет на `25` → «Tamamla» → `POST …/status {"status":"completed","priceAmount":"25.00"}` → `200`, `priceAmount = "25.00"`.
   Если цена не изменилась — поле `priceAmount` не отправляется.

**C. Поправить цену завершённой записи:** карточка `completed` → «Məbləği dəyiş» → тот же лист, кнопка «Saxla» → `PATCH /v1/appointments/{id} {"priceAmount":"30.00"}` → `200`.

### Business Rules

**Backend (как сделано в PR #200)**

1. `ChangeStatusRequest` получает необязательное поле `priceAmount` (`Money`: строка `^\d{1,5}(\.\d{1,2})?$`, 0.00–10000.00).
2. `priceAmount` с `status` ≠ `completed` → `400 VALIDATION_ERROR {field: priceAmount, code: format}`, ничего не меняется. Проверка идёт до проверки перехода: `{"status":"cancelled","priceAmount":"10.00"}` всегда `400`.
3. Неверная сумма: не по шаблону → `{field: priceAmount, code: pattern}`; больше 10000 → `{field: priceAmount, code: max}`.
4. Переход в `completed` (из `scheduled`, только если `startsAt ≤ now`, или из `no_show`) с `priceAmount`: статус и цена меняются в одной транзакции; пишется одно событие `appointment.status_changed` (как сейчас, без суммы). Недопустимый переход → `409 INVALID_STATUS_TRANSITION`, цена не меняется.
5. Запись уже `completed` + `{"status":"completed","priceAmount":"30.00"}` → `200`, меняется только цена (`updatedAt`), события нет. Без `priceAmount` — `200` без изменений.
6. `PATCH /v1/appointments/{id}` для `completed`: тело только с `priceAmount` (`allowOverlap` игнорируется) → `200`, меняется только цена, события нет. Любое другое поле в теле → `409 APPOINTMENT_NOT_EDITABLE`. `no_show` и `cancelled` → `409 APPOINTMENT_NOT_EDITABLE` (как сейчас). `scheduled` — как сейчас.
7. Отмена окончательна: из `cancelled` любой переход → `409 INVALID_STATUS_TRANSITION`.
8. `totalSpentAmount` клиента (сумма `completed`) пересчитывается сам (вычисляемое поле).

**Mobile: деньги**

9. «Məbləğ» (Главная, «Bu gün») = сумма `priceAmount` записей со `status = completed` и `startsAt` в сегодняшней дате по Asia/Baku. Запись вчерашней даты, закрытая сегодня, в сегодняшнюю сумму **не** входит.
10. «Qeydlər» (счётчик рядом) — без изменений: записи сегодняшней даты со статусом ≠ `cancelled`.
11. Итог дня в Календаре = та же функция, что правило 9, для выбранной даты. Карточка клиента не меняется (уже считает `completed`).
12. Формат суммы: `₼` после числа, без копеек, если они `00` («20 ₼», «22,50 ₼» в AZ/RU, «22.50 ₼» в EN).

**Mobile: блок «Bağlanmamış qeydlər»** (D-144, D-145)

Правила 14–16 описывают вариант A. Если Tural выберет B, меняется только раскладка: одна карточка «Nəticəni qeyd edin» со счётчиком «{i}/{n}» и кнопками «Tamamlandı», «Gəlmədi», «⋯»; после действия показывается следующая запись. Выборка (правило 13), закрытие по одной записи, «Geri al», перезагрузка и лист цены — те же.

13. В блок попадают записи со `status = scheduled`, `endsAt ≤ now`, `startsAt` не раньше `today − 30` дней (Asia/Baku). Сортировка — сначала самые свежие (`startsAt` по убыванию).
14. Блок показывается над «Gözləyən qeydlər», только если есть хотя бы одна такая запись. Скрыть блок без закрытия записей нельзя.
15. Видно до 3 строк; если больше — ссылка «Hamısı ({n})» открывает экран со всем списком (те же строки).
16. Строка: дата/время («Bu gün 11:00», «Dünən 18:00», «20 dekabr 15:30»), имя клиента, услуга, цена; кнопка «Tamamlandı» (44 pt) и меню «⋯»: «Məbləği dəyiş və tamamla» (Flow B), «Gəlmədi», «Ləğv et» (с подтверждением, как в карточке), «Aç» (карточка записи). Тап по строке = «Aç».
17. «Tamamlandı» в строке отправляет запрос без `priceAmount` и сразу убирает строку (оптимистично). Ошибка → строка возвращается, тост `error_generic`; `409 INVALID_STATUS_TRANSITION` → перезагрузка блока.
18. «Geri al» (5 с) возвращает `scheduled`; строка возвращается в блок.
19. Перезагрузка блока: при открытии Главной, возврате приложения из фона, pull-to-refresh и после любой смены статуса или цены на любом экране.
20. Записи старше 30 дней в блок не попадают, остаются в Календаре со статусом «Gözlənilir».

**Mobile: лист цены**

21. Поле «Məbləğ, ₼», цифровая клавиатура с разделителем; запятая и точка принимаются как разделитель (в запрос всегда точка, 2 знака: `25` → `"25.00"`, `22,5` → `"22.50"`).
22. Пустое поле, больше 2 знаков после разделителя, больше 10000 → ошибка под полем, кнопка неактивна (`err_price_invalid`). `0` разрешён.
23. Ответ `400 VALIDATION_ERROR {field: priceAmount}` → `err_price_invalid` под полем.

**Обновление экранов**

24. После успешной смены статуса или цены приложение обновляет все экраны с записями: Главную (сумма, счётчик, оба списка), Календарь (все загруженные диапазоны), карточку и список клиентов.

25. Free и Pro — одинаково (D-45).

### Edge cases

| Случай | Ожидание |
|---|---|
| Запись сегодня 11:00–12:00, сейчас 11:30 | Не в блоке (ещё идёт), «Tamamlandı» в карточке уже доступна (`startsAt ≤ now`) |
| Запись 23:30–00:30, сейчас 00:10 | Не в блоке до 00:30; в сумму попадёт дата 23:30 (вчера) |
| Полночь, приложение в фоне | При возврате «сегодня» пересчитывается по Asia/Baku (аудит Idrak №3) |
| `{"status":"no_show","priceAmount":"10.00"}` | `400 {field: priceAmount, code: format}` |
| `{"status":"completed","priceAmount":"25.00"}` для будущей `scheduled` | `409 INVALID_STATUS_TRANSITION`, цена прежняя |
| `{"status":"completed","priceAmount":"25.00"}` для `cancelled` | `409 INVALID_STATUS_TRANSITION` |
| `{"status":"completed","priceAmount":"25"}` | `200`, ответ `"25.00"` |
| `{"status":"completed","priceAmount":25}` | `400 VALIDATION_ERROR {field: priceAmount}` (строгие типы) |
| `PATCH {"priceAmount":"30.00","notes":"x"}` для `completed` | `409 APPOINTMENT_NOT_EDITABLE` |
| `PATCH {"priceAmount":"30.00"}` для `no_show` | `409 APPOINTMENT_NOT_EDITABLE` |
| Завершена с 20 ₼, потом «Gəlmədi» | Из «Məbləğ» уходит 20 ₼; цена в записи остаётся 20.00 |
| 45 незакрытых записей | 3 строки + «Hamısı (45)» |
| Нет сети при «Tamamlandı» | Строка возвращается, тост `err_network` |

### ⚠️ Discrepancies / Open Questions

1. `specs/screens/M1-home-r1.md` п. 2 и `specs/tasks/R1/UI-25-mobile-calendar-home-integration.md` (Home «sum of non-cancelled», rule 2, AC) противоречат решению: исправить на «только completed».
2. Решено (D-145): «закрыть одним нажатием» = отметить одну **запись** «Tamamlandı» одним нажатием; кнопок «закрыть все» и «скрыть блок» нет; глубина 30 дней; видно 3 строки и «Hamısı (n)». В базовом виде PR #201 пока 7 дней и без «Hamısı» — выравнивается в этой задаче.
3. Вариант блока (A или B) — выбор Tural, вопрос уже задан.

### ✅ Acceptance Criteria

**Validation**
- [ ] When `POST /v1/appointments/{id}/status {"status":"cancelled","priceAmount":"10.00"}`, then `400 VALIDATION_ERROR {field: priceAmount, code: format}` and the appointment is unchanged.
- [ ] When `priceAmount` is `"1.234"` → `{field: priceAmount, code: pattern}`; `"10000.01"` → `{code: max}`; `25` (number) → `400 VALIDATION_ERROR {field: priceAmount}`.

**Core Logic**
- [ ] Given a past `scheduled` appointment with `priceAmount "20.00"`, when `{"status":"completed","priceAmount":"25.00"}`, then `200`, `status = completed`, `priceAmount = "25.00"`, one `appointment.status_changed` event.
- [ ] Given a `completed` appointment, when `{"status":"completed","priceAmount":"30.00"}`, then `200`, `priceAmount = "30.00"`, no new event.
- [ ] Given a `completed` appointment, when `PATCH {"priceAmount":"30.00"}`, then `200`, `priceAmount = "30.00"`, no event; with `allowOverlap: true` added — the same.
- [ ] Given a `completed` appointment, when `{"status":"completed"}`, then `200` and nothing changes.
- [ ] Given a `no_show` appointment, when `{"status":"completed","priceAmount":"15.00"}`, then `200` with both changed.
- [ ] Given a future `scheduled` appointment, when `{"status":"completed","priceAmount":"25.00"}`, then `409 INVALID_STATUS_TRANSITION` and `priceAmount` unchanged.
- [ ] After a price change of a completed appointment, the client's `totalSpentAmount` reflects the new price.

**Error Handling**
- [ ] Given a `cancelled` appointment, when `{"status":"completed","priceAmount":"25.00"}`, then `409 INVALID_STATUS_TRANSITION`.
- [ ] Given a `completed` appointment, `PATCH` with `priceAmount` and any other field → `409 APPOINTMENT_NOT_EDITABLE`, nothing changes.
- [ ] Given a `no_show` or `cancelled` appointment, `PATCH {"priceAmount":"30.00"}` → `409 APPOINTMENT_NOT_EDITABLE`.

**Security**
- [ ] A status or `PATCH` request for another master's appointment → `404 NOT_FOUND`.

**API Contract**
- [ ] `ChangeStatusRequest` has optional `priceAmount` (`Money`); responses are the full `Appointment` (PR #200).

**Mobile**
- [ ] Given today: completed 20 ₼, scheduled 30 ₼, no_show 15 ₼, cancelled 50 ₼, then «Məbləğ» = «20 ₼» and «Qeydlər» = 3.
- [ ] The Calendar day total for the same date = «20 ₼».
- [ ] Given yesterday 18:00 `scheduled` and today 09:00–10:00 `scheduled` (now 11:00), then the block «Bağlanmamış qeydlər» lists both, today first.
- [ ] An appointment of 31 days ago with `status = scheduled` is not in the block.
- [ ] When «Tamamlandı» is tapped in the block, then the request body is `{"status":"completed"}`, the row disappears and the snackbar shows «Tamamlandı · 20 ₼» with «Geri al»; «Geri al» sends `{"status":"scheduled"}` and the row returns.
- [ ] When the block has 0 items, it is not shown.
- [ ] When the price sheet value is changed from 20 to «22,5», then the request has `"priceAmount":"22.50"`; when unchanged, `priceAmount` is absent.
- [ ] When the price field is empty, then «Tamamla» is disabled and `err_price_invalid` is shown.
- [ ] When an appointment is completed in the Calendar, then returning to Home shows the new «Məbləğ» without pull-to-refresh.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| GET | `/v1/appointments` | yes |
| PATCH | `/v1/appointments/{appointmentId}` | yes |
| POST | `/v1/appointments/{appointmentId}/status` | yes |

### Данные

Миграции нет. `appointments.price_amount` уже хранит снимок цены (`numeric(10,2)`, 0–10000).

### 📎 Dependencies

APPT-01, UI-25 — в `main`; backend цены — PR #200 (mobile строится поверх его ветки или после merge). Пересчёт «сегодня» при возврате из фона (аудит Idrak №3) — отдельная задача Ivan, желательно в той же ветке.

### 🚫 Out of Scope

- Автоматическое завершение записей (D-41: в R1 нет).
- Массовое «закрыть все».
- Способ оплаты, чаевые, частичная оплата.
- Аналитика доходов за неделю/месяц.

### Localization

| Key | AZ | RU | EN |
|---|---|---|---|
| `home_unclosed_title` | Bağlanmamış qeydlər ({n}) | Незакрытые записи ({n}) | Unclosed appointments ({n}) |
| `home_unclosed_hint` | Nəticəni qeyd edin ki, məbləğ düzgün olsun | Отметьте результат, чтобы сумма была верной | Mark the result so the amount is right |
| `home_unclosed_all` | Hamısı ({n}) | Все ({n}) | All ({n}) |
| `appt_complete` | Tamamlandı | Выполнено | Completed |
| `appt_complete_with_price` | Məbləği dəyiş və tamamla | Изменить сумму и завершить | Change amount and complete |
| `appt_change_price` | Məbləği dəyiş | Изменить сумму | Change amount |
| `appt_complete_sheet_title` | Qeydi tamamla | Завершить запись | Complete appointment |
| `appt_price_label` | Məbləğ, ₼ | Сумма, ₼ | Amount, ₼ |
| `appt_complete_cta` | Tamamla | Завершить | Complete |
| `appt_completed_snack` | Tamamlandı · {amount} | Выполнено · {amount} | Completed · {amount} |
| `undo` | Geri al | Отменить | Undo |
| `err_price_invalid` | Məbləği daxil edin: 0-dan 10000-ə qədər | Введите сумму от 0 до 10000 | Enter an amount from 0 to 10000 |
| `date_yesterday` | Dünən | Вчера | Yesterday |
| `date_today` | Bu gün | Сегодня | Today |
