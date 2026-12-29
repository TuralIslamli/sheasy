## 🎫 TASK: [FB-15] Имя клиента: любые видимые символы; имя на странице записи обязательно

Статус: черновик спеки для Nigar · Автор: Sergei · 22.12.2026 (обновлено в тот же день: окончательное правило номера D-140, текст `form.err_name_format` из PR #199, ключи mobile из кода — решения Nigar)
Источник: решения Tural 22.12 19:32 («имена клиентов: любые видимые символы — цифры, скобки, эмодзи»; «имя клиента на странице онлайн-записи обязательное»): D-139, D-141; уточнения D-140 (находки Leyla и Idrak; ограничения имени на странице записи); аудит Idrak 22.12 №1 (Blocker), №6, №7.
Исполнители: backend — **готово в PR #200** (ветка `fix/AUD-02-backend`, Rufat; в сборке приёмки `chore/acc-aud-backend`) · web — **готово в PR #199** (ветка `fix/AUD-01-booking-page`, Fidan) · mobile **Yuri** (ревью Ivan): локальная проверка и ошибка сервера у поля — в ветке `fix/AUD-05-mobile-forms` (PR #202, наблюдение по коду) · QA **Idrak**.
Сложность: backend и web **готово**, mobile **S**.
OpenAPI: контракт имени клиента — с версии 0.8.0 (PR #200, TECH-57): `NewClientInput.name`, `UpdateClientRequest.name`, `CreatePublicBookingRequest.clientName`, включая ссылки, `@` и номер телефона на странице записи (D-140); эта спека эти строки не меняет. Правило в release-1: §6.11 rule 9b (имя клиента) и 9c (страница записи). Модель данных: без миграции. Экран web: `specs/screens/W1-booking-page.md` § «Form validation and server errors» (обновлён в этой ветке).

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

**Правило имени клиента (D-139, D-140; как сделано в PR #200, `PersonName.clientViolation`, коммит `b9b5f95`; release-1 §6.11 rule 9b)** — для `client.name`, `name` (клиент), `clientName`:

1. Нормализация: Unicode NFC (в сборке приёмки, TECH-57); затем любая последовательность пробельных символов (включая NBSP и перевод строки) → один пробел; trim; апострофы U+2018, U+2019, U+02BC → `'` (D-81). Сохраняется и возвращается нормализованное значение.
2. Разрешены любые видимые символы: буквы, цифры, скобки, знаки препинания, эмодзи.
3. `400 VALIDATION_ERROR`, `details.fields[] = {field, code: format}`, если в имени есть:
   - невидимый символ: категория `Cf` (например U+200B, U+200C, U+2060, U+FEFF) или Hangul fillers U+115F, U+1160, U+3164, U+FFA0. **U+200D (ZWJ) разрешён только между частями эмодзи** («👩‍🦰», «👩‍👧»); в другом месте → `format`;
   - пять комбинирующих знаков подряд (категория `M`, «Zalgo»);
   - одиночный суррогат;
   - ни одного видимого символа в непустом имени (только комбинирующие знаки, селекторы вариантов или U+2800).
   Ничего не удаляется молча.
4. Длина: минимум **2 видимых символа** — буквы, цифры, знаки препинания, символы и эмодзи; U+2800 не считается. Меньше → `code: too_short` (пустое имя и имя только из пробелов — тоже `too_short`). Максимум **60 кодовых точек** любых символов, больше → `code: too_long`. Кода `pattern` для имён клиентов больше нет.
5. Управляющие символы (U+0000–U+001F кроме tab/LF/CR, U+007F–U+009F) → `400 VALIDATION_ERROR {code: format}` для любой строки запроса (TECH-10).
6. `field` = имя свойства запроса: `client.name`, `name`, `clientName`.
7. Публичная страница (`clientName`) использует то же правило и ещё одно ограничение (D-140), потому что имя попадает в push мастеру и в текст напоминания WhatsApp:
   - ссылка (`://` или `www.` в любом регистре) или `@` → `400 VALIDATION_ERROR {field: clientName, code: format}`. Проверка идёт после NFKC, поэтому полноширинные формы («＠», «ｗｗｗ．») тоже ловятся (как сделано в PR #200);
   - номер телефона → тот же `format`. Номер — 7 и больше десятичных цифр, между которыми только пробелы или дефисы (тире): `\p{Nd}(?:[\s\p{Pd}]*\p{Nd}){6,}` после NFKC (полноширинные цифры «７» тоже ловятся). Точки, скобки, двоеточия и буквы разрывают номер. Отклоняются «Leyla 050 123 45 67», «Leyla 050-123-45-67», «(050) 123-45-67» (часть `123-45-67` — 7 цифр), «Aysel 1234567»; проходят «Leyla 15.30-16.00», «Aysel 12 34 56», «Leyla (3-cü mərtəbə) 2». Так же сделано на сервере (PR #200, `d54efd6`) и на странице записи (PR #199, `hasContactInName`);
   - проверка выполняется, только если правила 3–4 не нашли ошибку;
   - в приложении мастера (`client.name`, `name`) такие имена разрешены.
   Имя обязательно: нет поля или `null` → `{field: clientName, code: required}`; пустая строка → `too_short`.

**Имя мастера** (`displayName`) — без изменений: строгое правило release-1 §6.11 rule 9a (NFC, буквы, пробел, `- ' .`, первая — буква) + бренд-проверка (§6.5 rule 1).

**Остальное**

8. Сравнение `bookedName` с именем существующего клиента при онлайн-записи — через свёртку `TextFold` (PR #200; «Aysel» и «Aysəl» — одно имя, лишней строки «Online adı» нет).
9. Поиск клиентов (D-128) не меняется; цифры в имени участвуют в поиске по существующим правилам.
10. Push `booking.created` (push-matrix): `clientName` обрезается до 30 **видимых знаков** (графемных кластеров) + `…`. Флаг, эмодзи с соединителем и буква со знаками ударения не разрезаются; то же для названия услуги. Сделано в TECH-69 B-1 (`0444020`, обновлено 23.12.2026); отправка push пока заблокирована (D-97).
11. Существующие имена не переписываются (миграции нет).
12. Free и Pro — одинаково.

**Mobile**

13. Локальная проверка — предварительная: правило 1 и длина 2–60 кодовых точек (не UTF-16). Остальное (правило 3, минимум видимых символов) решает сервер, его ответ показывается у поля (правило 15). Ошибка у поля после ухода из поля или попытки сохранить — `err_client_name`; кнопка «Saxla» неактивна, пока имя не проходит локальную проверку.
14. Имя из контактов (FB-06) длиннее 60 кодовых точек обрезается по границе графемы до ≤ 60 и показывается в поле — мастер видит и может поправить. Невидимые символы из контакта (кроме U+200D между частями эмодзи) удаляются при подстановке — это не ввод мастера.
15. Ответ `400 VALIDATION_ERROR` с `details.fields[].field` = `client.name` или `name` → текст под полем имени по `code` (ключи как в коде `fix/AUD-05-mobile-forms`, `clientNameError`): `format` → `err_name_chars`; `pattern` → `err_name_invalid` (старое правило «только буквы»; для имён клиентов сервер его больше не возвращает); `too_short`, `too_long` и любой другой код → `err_client_name`. Общий «Xəta baş verdi» для этих случаев не показывается.

**Web (страница записи, шаг «Məlumatlarınız»; PR #199, `W1-booking-page.md`)**

16. Имя обязательно (`required`, `aria-required="true"`). Локальная проверка: после trim 2–60 кодовых точек, любые видимые символы; остальное решает сервер.
17. Кнопка «Qeydiyyatı təsdiqlə» активна только при верных имени, телефоне и согласии. Ошибка у поля — после ухода из поля или после попытки отправки: пустое имя → `form.err_name_required`, иначе неверное → `form.err_name`.
18. Ответы сервера: `409 BOOKING_UNAVAILABLE` → баннер `errors.unavailable`, кнопка неактивна, повтора нет; `400 VALIDATION_ERROR` → ошибка у поля из `details.fields` (`clientName` → `form.err_name` или `form.err_name_format`, правило 19; `clientPhone` → `form.err_phone`), если таких полей нет — баннер `errors.check_fields`; `400 PHONE_NOT_ALLOWED` → ошибка у поля телефона `form.err_phone`. После этих `400` — новый `Idempotency-Key` (D-125); значения формы сохраняются; ошибка сервера у поля исчезает, когда клиент меняет это поле.
19. `clientName` с `code: format` и именем, в котором страница видит ссылку, `@` или номер (та же проверка, что на сервере, после NFKC: `/:\/\/|www\.|@|\p{Nd}(?:[\s\p{Pd}]*\p{Nd}){6,}/iu`, PR #199 `hasContactInName`) → `form.err_name_format`. Другой `format` (невидимый символ, Zalgo), `too_short`, `too_long` → `form.err_name`. Локально ссылки, `@` и номера не блокируются: кнопка активна, решает сервер (как сделано в PR #199).

### Edge cases

| Ввод | Приложение мастера (`client.name`, `name`) | Страница записи (`clientName`) |
|---|---|---|
| `Aysel 2`, `Leyla (salon)`, `Nərmin 🌸`, `Ana/Gülnar`, `12`, `..` | ✅ сохраняется как введено (после нормализации) | ✅ |
| `👩‍🦰 Ana` | ✅ (U+200D между частями эмодзи) | ✅ |
| `Ana` + U+200D в конце | `format` | `format` |
| `ali@mail.az`, `www.site.az`, `https://salon.az` | ✅ | `format` (D-140) |
| `Leyla ＠salon` (полноширинный @) | ✅ | `format` (после NFKC) |
| `Leyla 0501234567`, `Aysel 1234567` | ✅ | `format` (D-140) |
| `Leyla 050 123 45 67`, `Leyla 050-123-45-67`, `(050) 123-45-67` | ✅ | `format` (7 и больше цифр, между ними только пробелы или дефисы) |
| `Leyla ０５０１２３４５６７` (полноширинные цифры) | ✅ | `format` (после NFKC) |
| `Leyla 123456` (6 цифр), `Aysel 12 34 56` | ✅ | ✅ |
| `Leyla 15.30-16.00`, `Leyla (3-cü mərtəbə) 2` | ✅ | ✅ (точка и скобка разрывают номер) |
| имя с U+200B или U+FEFF | `format` | `format` |
| буква и 5 комбинирующих знаков подряд | `format` | `format` |
| `A`, `🌸`, `A` + U+0301 (1 видимый символ) | `too_short` | `too_short` |
| `🌸🌸` (2 видимых символа) | ✅ | ✅ |
| `"   "` | `too_short` | `too_short` |
| 61 кодовая точка | `too_long` | `too_long` |
| `O’Neil` | ✅, сохраняется `O'Neil` | ✅, `O'Neil` |
| пустое имя на странице | — | web: кнопка неактивна, `form.err_name_required`; API: `400 VALIDATION_ERROR {field: clientName, code: too_short}` |
| `displayName` = `Aysel 2` | `400 VALIDATION_ERROR {field: displayName, code: pattern}` (строгое правило мастера) | — |

### ⚠️ Discrepancies / Open Questions

1. `specs/screens/W1-booking-page.md` (до этой ветки: кнопка активна при телефоне и согласии) и `apps/web/src/lib/validation.ts` в `main` («optional per D-34») против OpenAPI (`clientName` обязателен). D-34 про необязательное имя ничего не говорит. Решение Tural 22.12: обязательно. W1 обновлён в этой ветке, код — PR #199.
2. `specs/release-1.md` обновлён (ветка `chore/acc-aud-docs`): §6.11 rule 9a — имя мастера, 9b — имя клиента, 9c — страница записи; §6.5 rule 1, §6.11 rule 4, §6.13 rule 1 ссылаются на нужную часть. Задачи R1 `specs/tasks/R1/UI-10-web-booking-page.md` («2–60 letters»), `CLIENT-01` п. 7, `BOOKING-02` п. 2, `APPT-01` п. 1 по-прежнему описывают строгое правило для имён клиентов. ⚠️ Assumption (needs confirmation): это история задач R1, действующее правило — release-1 §6.11 rule 9b/9c и эта спека; задачи R1 не правлю.
3. Закрыто: NFC для имён клиентов. В сборке приёмки (TECH-57, `a138ffe`) имена клиентов проходят NFC, как обещают release-1 §6.11 rule 9 шаг 1 и OpenAPI.
4. Закрыто (Nigar, 22.12): текст `form.err_name_format` — как в PR #199 (AZ «Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır», RU «В имени не должно быть ссылки, знака @ или номера телефона»).
5. Закрыто (Nigar, 22.12): ключи mobile — как в коде `fix/AUD-05-mobile-forms`: `err_name_chars` (`format`), `err_name_invalid` (`pattern`), `err_client_name` (остальные коды и локальная проверка).

### ✅ Acceptance Criteria

**Validation (backend, PR #200)**
- [ ] When `POST /v1/appointments` with `client.name` «Aysel 2», «Leyla (salon)», «Nərmin 🌸», «👩‍🦰 Ana», «12», then `201` and the stored name equals the input after whitespace collapse.
- [ ] When `client.name` contains U+200B, or U+200D that is not between emoji parts, or five combining marks in a row, then `400 VALIDATION_ERROR` with `details.fields[0] = {field: client.name, code: format}`.
- [ ] When `client.name` has fewer than 2 visible characters («A», «🌸», «A» + U+0301) or only spaces, then `code: too_short`; «🌸🌸» → `201`; 61 code points → `code: too_long`.
- [ ] When `client.name` is «ali@mail.az» or «Leyla 0501234567» in the master's app, then `201`.
- [ ] When `PATCH /v1/clients/{id} {"name":"Leyla (salon)"}`, then `200`.
- [ ] When public `clientName` is «Aysel 2» or «Nərmin 🌸», then `201`.
- [ ] When public `clientName` is empty, then `400 VALIDATION_ERROR {field: clientName, code: too_short}`; when it is missing, then `{field: clientName, code: required}`.
- [ ] When public `clientName` is «Leyla https://salon.az», «WWW.salon.az», «leyla@salon» or «Leyla ＠salon», then `400 VALIDATION_ERROR {field: clientName, code: format}` and no appointment is created.
- [ ] When public `clientName` is «Leyla 0501234567», «Leyla 050 123 45 67», «Leyla 050-123-45-67», «(050) 123-45-67» or «Aysel １２３４５６７» (full-width digits), then `400 VALIDATION_ERROR {field: clientName, code: format}` and no appointment is created.
- [ ] When public `clientName` is «Leyla 123456», «Aysel 12 34 56», «Leyla 15.30-16.00» or «Leyla (3-cü mərtəbə) 2», then `201`.

**Core Logic**
- [ ] `displayName` «Aysel 2» is still rejected: `400 VALIDATION_ERROR {field: displayName, code: pattern}`.
- [ ] `client.name` «O’Neil» is stored as «O'Neil».
- [ ] Existing clients' names are unchanged after deploy.
- [ ] An online booking by «Aysel» for an existing client «Aysəl» with the same phone stores `bookedName = null`.
- [ ] (NOTIFY-02, TECH-69 B-1) A push for an online booking with a name of 40 visible characters ending in «👩‍🦰» shows the first 30 visible characters + `…`; a name of 29 letters + «👩‍🦰» is shown whole; an emoji is never broken.

**Error Handling (mobile)**
- [ ] When the server returns `400 VALIDATION_ERROR` with `details.fields[0] = {field: client.name, code: format}`, then `err_name_chars` is shown under the name field, not the generic error.
- [ ] When the server returns `code: too_short` or `code: too_long` for `client.name` or `name`, then `err_client_name` is shown under the name field.
- [ ] When the name has 1 code point, then «Saxla» is disabled and, after leaving the field, `err_client_name` is shown.
- [ ] When a contact with a 70-code-point name is picked, then the field shows the first ≤ 60 code points without a broken emoji.

**Web (PR #199)**
- [ ] When the name is empty, then «Qeydiyyatı təsdiqlə» is disabled; after the name field loses focus, `form.err_name_required` is shown under it.
- [ ] When the name is «Nərmin 🌸» (8 code points), then the local check passes.
- [ ] When the server answers `400 VALIDATION_ERROR` with `details.fields[].field = clientName`, then `form.err_name` is under the name field, values stay, and the error clears when the name is edited.
- [ ] When the server answers `clientName` `code: format` for «Leyla https://salon.az», «leyla@salon», «Leyla 0501234567» or «Leyla 050 123 45 67», then `form.err_name_format` is under the name field; for «Ley» + U+200B + «la», then `form.err_name`.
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
| `err_client_name` (mobile, `fix/AUD-05-mobile-forms`) | Ad 2–60 simvoldan ibarət olmalıdır | Имя: от 2 до 60 символов | Name must be 2–60 characters |
| `err_name_chars` (mobile, `fix/AUD-05-mobile-forms`) | Adda görünməyən simvol var. Silib yenidən yazın | В имени есть невидимый символ. Сотрите и введите заново | The name has an invisible character. Delete it and type again |
| `err_name_invalid` (mobile, без изменений; старое правило «только буквы», имя мастера) | Ad 2–60 hərfdən ibarət olmalıdır | Имя: от 2 до 60 букв | Name must be 2–60 letters |
| `form.err_name_required` (web, PR #199) | Adınızı yazın | Введите имя | Enter your name |
| `form.err_name` (web, без изменений) | Adınızı düzgün daxil edin | Введите имя корректно | Enter a valid name |
| `form.err_name_format` (web, PR #199) | Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır | В имени не должно быть ссылки, знака @ или номера телефона | The name can't contain a link, @ or a phone number |
| `errors.check_fields` (web, PR #199) | Məlumatları yoxlayın və yenidən göndərin | Проверьте данные и отправьте снова | Check your details and send again |
| `errors.unavailable` (web, без изменений) | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
