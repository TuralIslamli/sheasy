## 🎫 TASK: [FB-15] Имя клиента: любые видимые символы; имя на странице записи обязательно

Статус: черновик спеки для Nigar · Автор: Sergei · 22.12.2026
Источник: решения Tural 22.12 19:32 («имена клиентов: любые видимые символы — цифры, скобки, эмодзи»; «имя клиента на странице онлайн-записи обязательное»); аудит Idrak 22.12 №1 (Blocker), №6, №7.
Исполнители: backend — **готово в PR #200** (ветка `fix/AUD-02-backend`, Rufat) · web — **готово в PR #199** (ветка `fix/AUD-01-booking-page`, Fidan) · mobile **Yuri** (ревью Ivan) · QA **Idrak**.
Сложность: backend и web **готово**, mobile **S**.
OpenAPI: контракт имени клиента описан в PR #200 (`NewClientInput.name`, `UpdateClientRequest.name`, `CreatePublicBookingRequest.clientName`); эта ветка эти строки не меняет. Модель данных: без миграции. Экран web: `specs/screens/W1-booking-page.md` § «Form validation and server errors» (обновлён в этой ветке).

### Context

До этих изменений любое имя человека проходило одно строгое правило (release-1 §6.11 rule 9: только буквы, пробел, `- ' .`, первая — буква). Имена клиентов из телефонной книги вроде «Aysel 2», «Leyla (salon)», «Nərmin 🌸» сервер отклонял `400 pattern`, а приложение показывало общий «Xəta baş verdi». Имя клиента видит только мастер — это его заметка, строгость не нужна. Имя мастера видно всем на публичной странице, поэтому для него правило остаётся строгим. На странице записи web считал имя необязательным, а сервер его требует — клиент не мог записаться и не понимал почему.

### User stories

1. Как мастер, я сохраняю клиента с именем как в телефонной книге: «Aysel 2», «Leyla (salon)», «Nərmin 🌸», «Ana/Gülnar».
2. Как мастер, если имя не подходит, я вижу под полем, что не так, а не общую ошибку.
3. Как клиент на странице записи, я вижу, что имя обязательно, и не могу отправить форму без него; ошибка показывается у поля.
4. Как мастер, своё публичное имя я по-прежнему пишу только буквами (защита от подделки бренда).

### Scope

1. Backend (PR #200): правило имени клиента для `client.name` (`POST /v1/appointments`), `name` (`PATCH /v1/clients/{clientId}`), `clientName` (`POST /v1/public/masters/{slug}/bookings`).
2. Web (PR #199): имя обязательно, ошибки у полей, разбор ошибок сервера — `W1-booking-page.md`.
3. Mobile (новое): проверка имени клиента в форме записи, выборе из контактов и правке клиента; ошибка сервера у поля.
4. Push (при реализации NOTIFY-02): обрезка имени без разрыва эмодзи.

### Business Rules

**Правило имени клиента (как сделано в PR #200, `PersonName.clientViolation`)** — для `client.name`, `name` (клиент), `clientName`:

1. Нормализация: любая последовательность пробельных символов (включая NBSP и перевод строки) → один пробел; trim; апострофы U+2018, U+2019, U+02BC → `'` (D-81). Сохраняется и возвращается нормализованное значение.
2. Разрешены любые видимые символы: буквы, цифры, скобки, знаки препинания, эмодзи.
3. Невидимые символы → `400 VALIDATION_ERROR`, `details.fields[] = {field, code: format}`: символы категории `Cf` (например U+200B, U+200C, U+2060, U+FEFF) и Hangul fillers U+115F, U+1160, U+3164, U+FFA0. **U+200D (ZWJ) разрешён** — он склеивает составные эмодзи («👩‍🦰»). Ничего не удаляется молча.
4. Длина в кодовых точках Unicode: < 2 → `code: too_short` (пустое имя и имя только из пробелов — тоже `too_short`); > 60 → `code: too_long`. Кода `pattern` для имён клиентов больше нет.
5. Управляющие символы (U+0000–U+001F кроме tab/LF/CR, U+007F–U+009F) → `400 VALIDATION_ERROR {code: format}` для любой строки запроса (TECH-10).
6. `field` = имя свойства запроса: `client.name`, `name`, `clientName`.
7. Публичная страница (`clientName`) использует то же правило, без дополнительных ограничений. Имя обязательно (`required` в схеме).

**Имя мастера** (`displayName`) — без изменений: строгое правило release-1 §6.11 rule 9 (NFC, буквы, пробел, `- ' .`, первая — буква) + бренд-проверка (§6.5 rule 1).

**Остальное**

8. Сравнение `bookedName` с именем существующего клиента при онлайн-записи — через свёртку `TextFold` (PR #200; «Aysel» и «Aysəl» — одно имя, лишней строки «Online adı» нет).
9. Поиск клиентов (D-128) не меняется; цифры в имени участвуют в поиске по существующим правилам.
10. Push `booking.created` (push-matrix): `clientName` обрезается до 30 кодовых точек **по границе графемы** (составное эмодзи не разрывается) + `…`. Делается вместе с NOTIFY-02 (push пока заблокирован, D-97).
11. Существующие имена не переписываются (миграции нет).
12. Free и Pro — одинаково.

**Mobile**

13. Локальная проверка = правила 1, 3, 4 (длина в кодовых точках, не в UTF-16; U+200D разрешён). Ошибка у поля после ухода из поля или попытки сохранить; кнопка «Saxla» неактивна, пока имя неверно.
14. Имя из контактов (FB-06) длиннее 60 кодовых точек обрезается по границе графемы до ≤ 60 и показывается в поле — мастер видит и может поправить. Невидимые символы из контакта (кроме U+200D) удаляются при подстановке — это не ввод мастера.
15. Ответ `400 VALIDATION_ERROR` с `details.fields[].field` = `client.name` или `name` → текст под полем имени по `code`: `too_short` → `err_client_name_short`, `too_long` → `err_client_name_long`, `format` → `err_client_name_invisible`. Общий «Xəta baş verdi» для этих случаев не показывается.

**Web (страница записи, шаг «Məlumatlarınız»; PR #199, `W1-booking-page.md`)**

16. Имя обязательно (`required`, `aria-required="true"`). Локальная проверка: после trim 2–60 кодовых точек, любые видимые символы; остальное решает сервер.
17. Кнопка «Qeydiyyatı təsdiqlə» активна только при верных имени, телефоне и согласии. Ошибка у поля — после ухода из поля или после попытки отправки: пустое имя → `form.err_name_required`, иначе неверное → `form.err_name`.
18. Ответы сервера: `409 BOOKING_UNAVAILABLE` → баннер `errors.unavailable`, кнопка неактивна, повтора нет; `400 VALIDATION_ERROR` → ошибка у поля из `details.fields` (`clientName` → `form.err_name`, `clientPhone` → `form.err_phone`), если таких полей нет — баннер `errors.check_fields`; `400 PHONE_NOT_ALLOWED` → ошибка у поля телефона `form.err_phone`. После этих `400` — новый `Idempotency-Key` (D-125); значения формы сохраняются; ошибка сервера у поля исчезает, когда клиент меняет это поле.

### Edge cases

| Ввод | Результат (`client.name`, `name`, `clientName`) |
|---|---|
| `Aysel 2`, `Leyla (salon)`, `Nərmin 🌸`, `Ana/Gülnar`, `12`, `..` | ✅ сохраняется как введено (после нормализации) |
| `👩‍🦰 Ana` | ✅ (U+200D разрешён) |
| `ali@mail.az`, `www.site.az` | ✅ (ограничений на ссылки нет — см. предложение в отчёте Sergei) |
| имя с U+200B или U+FEFF | `format` |
| `A`, `🌸` (1 кодовая точка) | `too_short` |
| `"   "` | `too_short` |
| 61 кодовая точка | `too_long` |
| `O’Neil` | ✅, сохраняется `O'Neil` |
| пустое `clientName` на странице | web: кнопка неактивна, `form.err_name_required`; API: `400 VALIDATION_ERROR {field: clientName, code: too_short}` |
| `displayName` = `Aysel 2` | `400 VALIDATION_ERROR {field: displayName, code: pattern}` (строгое правило мастера) |

### ⚠️ Discrepancies / Open Questions

1. `specs/screens/W1-booking-page.md` (до этой ветки: кнопка активна при телефоне и согласии) и `apps/web/src/lib/validation.ts` в `main` («optional per D-34») против OpenAPI (`clientName` обязателен). D-34 про необязательное имя ничего не говорит. Решение Tural 22.12: обязательно. W1 обновлён в этой ветке, код — PR #199.
2. `specs/release-1.md` §6.11 rule 9 и §6.13 rule 1, `specs/tasks/R1/UI-10-web-booking-page.md` («2–60 letters») описывают одно строгое правило для всех имён людей. Теперь их два: «имя мастера» (строгое) и «имя клиента» (это правило). Обновить release-1 и UI-10 после merge PR #199/#200.
3. release-1 §6.11 rule 9 шаг 1 и OpenAPI 0.5.1 changelog обещают NFC для имён клиентов, а код (`main` и PR #200) применяет NFC только к `displayName` (наблюдение по коду, не проверено тестом). Предложение — в отчёте Sergei.

### ✅ Acceptance Criteria

**Validation (backend, PR #200)**
- [ ] When `POST /v1/appointments` with `client.name` «Aysel 2», «Leyla (salon)», «Nərmin 🌸», «👩‍🦰 Ana», «12», then `201` and the stored name equals the input after whitespace collapse.
- [ ] When `client.name` contains U+200B, then `400 VALIDATION_ERROR` with `details.fields[0] = {field: client.name, code: format}`.
- [ ] When `client.name` has 1 code point («A», «🌸») or only spaces, then `code: too_short`; 61 code points → `code: too_long`.
- [ ] When `PATCH /v1/clients/{id} {"name":"Leyla (salon)"}`, then `200`.
- [ ] When public `clientName` is «Aysel 2» or «Nərmin 🌸», then `201`.
- [ ] When public `clientName` is empty or missing, then `400 VALIDATION_ERROR {field: clientName}`.

**Core Logic**
- [ ] `displayName` «Aysel 2» is still rejected: `400 VALIDATION_ERROR {field: displayName, code: pattern}`.
- [ ] `client.name` «O’Neil» is stored as «O'Neil».
- [ ] Existing clients' names are unchanged after deploy.
- [ ] An online booking by «Aysel» for an existing client «Aysəl» with the same phone stores `bookedName = null`.
- [ ] (NOTIFY-02) A push for an online booking with a 40-code-point name ending in «👩‍🦰» shows at most 30 code points and never a broken emoji.

**Error Handling (mobile)**
- [ ] When the server returns `400 VALIDATION_ERROR` with `details.fields[0] = {field: client.name, code: format}`, then `err_client_name_invisible` is shown under the name field, not the generic error.
- [ ] When the name has 1 code point, then «Saxla» is disabled and, after leaving the field, `err_client_name_short` is shown.
- [ ] When a contact with a 70-code-point name is picked, then the field shows the first ≤ 60 code points without a broken emoji.

**Web (PR #199)**
- [ ] When the name is empty, then «Qeydiyyatı təsdiqlə» is disabled; after the name field loses focus, `form.err_name_required` is shown under it.
- [ ] When the name is «Nərmin 🌸» (8 code points), then the local check passes.
- [ ] When the server answers `400 VALIDATION_ERROR` with `details.fields[].field = clientName`, then `form.err_name` is under the name field, values stay, and the error clears when the name is edited.
- [ ] When the server answers `400 VALIDATION_ERROR` without `clientName` / `clientPhone` in `details.fields`, then the banner `errors.check_fields` is shown.
- [ ] When the server answers `409 BOOKING_UNAVAILABLE`, then the banner `errors.unavailable` is shown and the CTA is disabled (no retry).
- [ ] When the server answers `400 PHONE_NOT_ALLOWED`, then `form.err_phone` is under the phone field.

**Security**
- [ ] Client names are never written to logs (as now, D-48).
- [ ] A name with `<script>` is stored as text and rendered as text in the app and on the web confirmation.

**API Contract**
- [ ] Error codes for client names are `too_short | too_long | format` in `details.fields[]` of `400 VALIDATION_ERROR`.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| POST | `/v1/appointments` | yes |
| PATCH | `/v1/clients/{clientId}` | yes |
| POST | `/v1/public/masters/{slug}/bookings` | no |

### 📎 Dependencies

CLIENT-01, APPT-01, BOOKING-02, UI-10, UI-26, UI-27, FB-06 — в `main`; backend — PR #200; web — PR #199; push — NOTIFY-02. Разбор `details.fields` в формах mobile (аудит Idrak №7) — в той же ветке mobile.

### 🚫 Out of Scope

- Изменение правила имени мастера.
- Объединение клиентов, поиск по эмодзи.
- Прочие пункты аудита, не связанные с именем.

### Localization

| Key | AZ | RU | EN |
|---|---|---|---|
| `err_client_name_short` | Ad ən azı 2 simvol olmalıdır | Имя — минимум 2 символа | Name must be at least 2 characters |
| `err_client_name_long` | Ad ən çox 60 simvol ola bilər | Имя — максимум 60 символов | Name can be at most 60 characters |
| `err_client_name_invisible` | Adda görünməyən simvol var — silib yenidən yazın | В имени есть невидимый символ — сотрите и введите заново | The name has an invisible character — delete it and type again |
| `form.err_name_required` (web, PR #199) | Adınızı yazın | Введите имя | Enter your name |
| `form.err_name` (web, без изменений) | Adınızı düzgün daxil edin | Введите имя корректно | Enter a valid name |
| `errors.check_fields` (web, PR #199) | Məlumatları yoxlayın və yenidən göndərin | Проверьте данные и отправьте снова | Check your details and send again |
| `errors.unavailable` (web, без изменений) | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
