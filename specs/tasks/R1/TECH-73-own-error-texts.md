## 🎫 TASK: [TECH-73, CAL-03] Свои тексты вместо общей ошибки «Xəta baş verdi. Yenidən cəhd edin»

Статус: принято PO 23.12.2026 (D-214) · Автор: Sergei · 23.12.2026
База: сборка приёмки `chore/acceptance-all-22-12`, голова `cb8a4e3`. «Сейчас» описывает этот код.
Исполнители: Yuri → Ivan (ревью) → Idrak. Размер: малый.
Решения: D-198 (4) и (5), D-195, D-210 (3), D-175, D-189.
Free и Pro: одинаково для обоих тарифов.

### Решение PO (D-214, 23.12.2026)

Спека принята. Ответы на «Вопросы к PO»:

1. **Q1 — вариант A.** `404 NOT_FOUND` в собственных формах услуги, клиента и выходного сюда не входит; заведена задача TECH-79.
2. **Q2 — вариант A.** `CLIENT_NOT_FOUND` делается сейчас. Текст `err_client_gone` изменён: «Bu müştəri silinib. Başqasını seçin». Из приложения этот отказ возможен только после удаления клиента (CLIENT-02), поэтому текст говорит об удалении, как у услуги.
3. **Q3 — вариант A.** Постоянная подсказка о лимите в листе адреса делается сейчас; D-198 (5) этим дополняется. Остаток смен и дата следующей смены — по-прежнему после релиза 1, это требует сервера.

Допущения A-a, A-b и A-c приняты. A-d: новые AZ-тексты добавлены в список на вычитку носителем языка.

Порядок: задача делается после FB-13a и берёт за основу её ветку (обе меняют карточку записи и смену статуса).

### Дополнение PO (D-215, 23.12.2026)

Источник: сверка находок аудита (Idrak, TECH-59, находка №14) и готовая FB-13a (ветка-основа `feat/FB-13-completion-price`).

1. **Нет сети при смене статуса — свой текст.** Сейчас «Tamamlandı», «Gəlmədi», «Gözlənilir et» и «Ləğv et» без сети дают общий текст и в карточке записи, и в блоке на Главной. По правилам A2 и A3 и допущению A-b текст становится `err_network` («İnternet bağlantısı yoxdur»). Это проверяется критериями A-15 и A-16.
2. **Лист цены из FB-13a.** `price_sheet.dart` при ответе `409` закрывается и сообщает карточке только «был конфликт»; карточка пишет общий текст. Нужно передать в карточку саму ошибку: после `409` на «Tamamla» или «Saxla» карточка показывает текст по правилу A1 (`err_appt_status_changed`, `err_appt_not_started` или `err_appt_not_editable`). Ошибка сети в листе цены уже показана своим текстом, её не менять. Критерии A-17 и A-18.
3. Новых текстов это дополнение не добавляет.

- [ ] **A-15.** Given the appointment sheet, When a status request gets no response (no network), Then `err_network` is shown inside the sheet, `error_generic` is not shown, the status and the buttons stay as they were, and a second tap sends the request again.
- [ ] **A-16.** Given Home with «Bağlanmamış qeydlər», When «Tamamlandı» gets no response (no network), Then the snack bar shows `err_network` and the row stays in the block.
- [ ] **A-17.** Given the price sheet «Qeydi tamamla», When «Tamamla · 25 ₼» gets `409 INVALID_STATUS_TRANSITION`, Then the price sheet closes, the appointments are requested again and the appointment sheet shows the text of A-3 or A-4, not `error_generic`.
- [ ] **A-18.** Given the price sheet «Qiyməti dəyiş» of a completed appointment, When «Saxla» gets `409 APPOINTMENT_NOT_EDITABLE`, Then the price sheet closes, the appointments are requested again and the appointment sheet shows `err_appt_not_editable`.

### Context

В нескольких местах приложение показывает мастеру «Xəta baş verdi. Yenidən cəhd edin», хотя причина известна, а повтор не поможет. В двух местах оно называет неверную причину. Мастер должен видеть, что случилось и что делать дальше.

Как проверено. Я прочитал код приложения и сервера и `specs/api.openapi.yaml`. Приложение, сервер и тесты не запускал. «Сейчас» — наблюдение по коду. Предположения собраны в разделе «Assumptions».

### Scope

Только `apps/mobile`. Сервер и OpenAPI не меняются.

| Часть | Что | Файлы (`apps/mobile/lib/…`) |
|---|---|---|
| A | Четыре отказа сервера | `core/api/api_error.dart`, `features/calendar/domain/appointments_providers.dart`, `features/calendar/presentation/widgets/appointment_detail_sheet.dart`, `features/home/presentation/home_screen.dart`, `features/appointment_form/presentation/appointment_form_sheet.dart` |
| B | Длина названия услуги | `features/services/presentation/service_edit_sheet.dart`, `appointment_form_sheet.dart` |
| C | Подсказка о лимите смен адреса страницы | `features/online_booking/presentation/widgets/slug_edit_sheet.dart` |
| D | CAL-03: дата дальше года | `appointment_form_sheet.dart` |

Тексты — в `l10n/intl_az.arb`, `intl_ru.arb`, `intl_en.arb`. Новых виджетов и пакетов нет.

---

## A. Отказы сервера

### Где возможен каждый код

| Код | Запрос (сервер и OpenAPI совпадают) | Условие на сервере |
|---|---|---|
| `409 APPOINTMENT_NOT_EDITABLE` | `PATCH /v1/appointments/{appointmentId}` | Запись не `scheduled`. Исключение: у `completed` принимается тело только с `priceAmount` |
| `409 INVALID_STATUS_TRANSITION` | `POST /v1/appointments/{appointmentId}/status` | Переход запрещён; `details.from` и `details.to` — статусы. Тот же статус ещё раз — `200`, не ошибка |
| `404 SERVICE_NOT_FOUND` | `POST /v1/appointments`; `PATCH /v1/appointments/{appointmentId}`, если `serviceId` меняется | Услуга удалена или чужая |
| `404 CLIENT_NOT_FOUND` | `POST /v1/appointments`; `PATCH /v1/appointments/{appointmentId}`, если передан `clientId` | Клиента нет или он чужой |

- `SERVICE_NOT_FOUND` отдают ещё `GET /v1/public/masters/{slug}/slots` и `POST /v1/public/masters/{slug}/bookings`. Их вызывает только страница записи, не приложение.
- Формы самой услуги и самого клиента получают другой код, `404 NOT_FOUND`. Он в задачу не входит (вопрос Q1).
- `CLIENT_NOT_FOUND` на текущем сервере из приложения получить нельзя: удаления клиента в API нет. Код станет возможен после CLIENT-02 (вопрос Q2).

### Где приложение сейчас показывает общий текст

| № | Код | Экран и действие | Место в коде | Сейчас |
|---|---|---|---|---|
| 1 | `APPOINTMENT_NOT_EDITABLE` | «Qeydi redaktə et» → «Saxla» | `appointment_form_sheet.dart`, `_save` → `_failure` | Общий текст над «Saxla», форма открыта, списки старые |
| 2 | `INVALID_STATUS_TRANSITION` | Карточка записи: «Tamamlandı», «Gəlmədi», «Gözlənilir et», «Ləğv et» | `appointment_detail_sheet.dart`, `_change` → `_failed` | Общий текст внизу листа, записи дня перезагружены |
| 3 | `INVALID_STATUS_TRANSITION` | То же, но после перезагрузки записи в списке нет | `appointment_detail_sheet.dart`, `_change`, `SnackBar` | Лист закрыт, общий текст в `SnackBar` |
| 4 | `INVALID_STATUS_TRANSITION` | Главная, «Bağlanmamış qeydlər» → «Tamamlandı» | `home_screen.dart`, `_UnclosedBlockState._complete` | Общий текст в `SnackBar`, записи Главной перезагружены |
| 5 | `SERVICE_NOT_FOUND` | «Yeni qeyd» → «Saxla» | `appointment_form_sheet.dart`, `_save` | Общий текст над «Saxla», удалённая услуга выбрана |
| 6 | `SERVICE_NOT_FOUND` | «Qeydi redaktə et», выбрана другая услуга → «Saxla» | то же | то же |
| 7 | `CLIENT_NOT_FOUND` | «Yeni qeyd» → «Saxla» | то же | Общий текст над «Saxla», клиент выбран |
| 8 | `CLIENT_NOT_FOUND` | «Qeydi redaktə et», выбран другой клиент → «Saxla» | то же | то же |

- Места 5–8 срабатывают и после «Yenə də saxla» в вопросе о пересечении: это второй вызов `_save`.
- Карточка записи (места 2 и 3) открывается с Главной, из Календаря, из истории клиента и из листа «Qrafikdən kənar qeydlər». Код один, отдельных правок там не нужно.
- В `changeStatus` (`appointments_providers.dart`) ошибка теряется: метод возвращает `false`, и экран не знает причину.

### Что должно быть

| Код | Текст (AZ) | Где показать | Что делает приложение |
|---|---|---|---|
| `APPOINTMENT_NOT_EDITABLE` | «Qeydin statusu dəyişib. Onu redaktə etmək olmaz» | Над «Saxla» | Форма остаётся открытой, ввод сохранён. Записи обновляются |
| `INVALID_STATUS_TRANSITION`, `details.from` = `scheduled` | «Qeydin vaxtı hələ çatmayıb» | Как сейчас: внизу листа или `SnackBar` | Лист открыт, записи обновляются |
| `INVALID_STATUS_TRANSITION`, остальное | «Qeydin statusu artıq dəyişib. Yeni statusa baxın» | то же | Лист открыт с новым статусом и его кнопками, записи обновляются |
| `SERVICE_NOT_FOUND` | «Bu xidmət silinib. Başqasını seçin» | Под услугами | Форма открыта, выбор услуги снят, список услуг обновляется |
| `CLIENT_NOT_FOUND` | «Bu müştəri silinib. Başqasını seçin» | Под полем клиента | Форма открыта, выбор клиента снят, список клиентов обновляется |

Почему `from = scheduled` означает «время не наступило»: сервер разрешает `scheduled → cancelled` всегда, а `scheduled → completed | no_show` запрещает только до начала записи.

### Business Rules

**A1.** `api_error.dart`:
- в `apiErrorMessageKeys` добавить `'APPOINTMENT_NOT_EDITABLE': 'err_appt_not_editable'` и `'INVALID_STATUS_TRANSITION': 'err_appt_status_changed'`;
- в `messageKey` добавить случай по образцу `_rangeTooLarge`: код `INVALID_STATUS_TRANSITION` и `details?['from'] == 'scheduled'` → `err_appt_not_started`. Нет `details` или в `from` другое значение → `err_appt_status_changed`;
- в `apiErrorText` добавить три новых ключа.
- `SERVICE_NOT_FOUND` и `CLIENT_NOT_FOUND` в карту не добавлять: их показывает форма у поля (A5, A6).

**A2.** `AppointmentsNotifier.changeStatus` возвращает `Future<ApiError?>`: `null` — сохранено, иначе ошибка. Исключение, которое не `ApiError`, превращается в `const ApiError(ApiError.unknown)`. После ошибки, как сейчас, выполняется `await refresh()`. Для кода `INVALID_STATUS_TRANSITION` после `refresh()` вызывается ещё `invalidateAppointmentData(ref.invalidate)`: запись изменили на другом устройстве, поэтому устарели и другие экраны. Обновить комментарий метода.

**A3.** Вызовы `changeStatus`:
- карточка записи: вместо `bool _failed` хранить `String? _error` и показывать его тем же `FieldError` на том же месте. Текст — `apiErrorText(l10n, e.messageKey)`. В `SnackBar` (место 3) тот же текст. `ContactActions.onResult` при неудаче ставит `l10n.error_generic`, при успехе — `null`. `_change` по-прежнему возвращает `bool`;
- Главная: `SnackBar` с текстом `apiErrorText(l10n, e.messageKey)`.

**A4.** Форма записи, `APPOINTMENT_NOT_EDITABLE`: текст показывает существующая строка `_failure`. Дополнительно вызвать `invalidateAppointmentData(ref.invalidate)`. Форма сама не закрывается, «Saxla» остаётся активной. При закрытии работает обычный вопрос о несохранённых изменениях.

**A5.** Форма записи, `SERVICE_NOT_FOUND`, в `catch` метода `_save`, в одном `setState` с `_busy = false`:
- `_serviceId = null`, `_fieldErrors = {'serviceId': 'not_found'}`, `_failure = null`;
- `ref.invalidate(servicesProvider)`;
- длительность, цена, дата, время, клиент и заметка не меняются.

**A6.** Форма записи, `CLIENT_NOT_FOUND`, там же:
- `_client = null`, `_fieldErrors = {'clientId': 'not_found'}`, `_failure = null`;
- `ref.invalidate(clientsListProvider)`;
- остальные поля не меняются.
- Параметр `error` у `ClientPicker`: если `_fieldErrors` содержит `clientId` → `l.err_client_gone`, иначе как сейчас.

**A7.** Под услугами показывается одна строка `FieldError`, первая подходящая сверху вниз:
1. в `_fieldErrors` есть `serviceId` → `err_service_gone`;
2. в `_fieldErrors` есть `serviceName` → `err_service_name` (часть B);
3. `_showErrors && !_serviceOk` → `err_appt_service`, как сейчас.

**A8.** Ошибка уходит, когда мастер меняет поле, через существующий `_clearField`:
- выбор услуги (`_pickService`) и нажатие «+ Başqa xidmət» убирают `serviceId` и `serviceName`;
- любое изменение в `ClientPicker` (`onChanged`) убирает `clientId`, а `client.name` и `client.phoneNumber` — как сейчас.

**A9.** Карточка записи не должна закрывать форму, открытую поверх неё. Сейчас, если записи нет в перезагруженном списке, карточка вызывает `Navigator.maybePop()`, а он действует на верхний лист. После A4 это может случиться при открытой форме. В ветке `if (a == null)` метода `build` планировать закрытие, только если `ModalRoute.isCurrentOf(context) != false` (так уже сделано в `core/navigation/main_shell.dart`). Когда форма закроется, карточка перестроится и закроется сама.

### Edge cases

| Случай | Поведение |
|---|---|
| Запись завершена на другом устройстве, в форме изменена только цена | Сервер отвечает `200`, форма закрывается как после обычного сохранения. Ошибки нет |
| Запись уже завершена на другом устройстве, мастер нажал «Tamamlandı» | `200`, ошибки нет |
| Часы телефона спешат, приложение показывает «Tamamlandı» раньше начала записи | `409`, `from = scheduled` → `err_appt_not_started` |
| Запись перенесли на будущее на другом устройстве, здесь видна старая | То же; после обновления видно новое время, кнопки «Tamamlandı» нет |
| Запись отменена на другом устройстве, мастер нажал «Tamamlandı» на Главной | `err_appt_status_changed` в `SnackBar`, запись уходит из «Bağlanmamış qeydlər» |
| После `409` перезагрузка не удалась (нет сети) | Текст ошибки показан, лист открыт со старыми данными |
| Удалены и услуга, и клиент | Сервер называет одну причину за раз; вторая появится после следующего «Saxla» |
| После `SERVICE_NOT_FOUND` мастер снова нажал «Saxla», не выбрав услугу | Запрос не уходит, под услугами остаётся `err_service_gone` |
| Список услуг не обновился (нет сети), удалённая услуга видна, мастер выбрал её снова | Сервер снова отвечает `404`, поведение то же |
| Услуга записи удалена, но в форме её не меняли | `serviceId` не отправляется, запись сохраняется как сейчас |

---

## B. Название услуги длиннее 60 кодов Unicode

### Сейчас (по коду)

- Сервер (`ServiceRequest.validName`, `AppointmentRequest.validServiceName`) заменяет каждую группу пробельных символов одним пробелом, убирает пробелы по краям и считает коды Unicode (`codePointCount`). Допустимо 1–60, иначе `400 VALIDATION_ERROR` с кодом поля `too_short` или `too_long`. Поле — `name` в услуге и `serviceName` в записи.
- Приложение в обоих полях ставит `LengthLimitingTextInputFormatter(60)`, а он считает видимые знаки. «👩‍👩‍👧» для него 1 знак, для сервера 5.
- Форма услуги на любую ошибку `name` показывает `err_name_chars` («Adda görünməyən simvol var…»). Это всегда неверно: невидимые символы в названии услуги сервер не проверяет.
- Форма записи на ошибку `serviceName` показывает `err_appt_service` («Xidmət seçin və ya adını yazın»).

### Business Rules

**B1.** В поле «Xidmətin adı» формы услуги и в поле «Başqa xidmət» формы записи заменить `LengthLimitingTextInputFormatter(60)` на существующий `CodePointLengthFormatter(60)` из `core/widgets/code_point_length_formatter.dart`. Он считает коды Unicode, как сервер, и не разрезает эмодзи. Лишний ввод не принимается без сообщения, как и сейчас на 60-м знаке. Счётчик «n/60» не добавлять. Неиспользуемые импорты убрать.

**B2.** Если сервер всё же вернул ошибку поля `name` (форма услуги) или `serviceName` (форма записи), показать `err_service_name` независимо от кода поля. После B1 такой ответ возможен, только если правила приложения и сервера разойдутся.

**B3.** Пустое название в форме записи: `err_appt_service`, как сейчас. В форме услуги «Saxla» неактивна, как сейчас. Занятое название: `err_service_exists`, как сейчас. `err_name_chars` остаётся для имени клиента.

### Edge cases

| Случай | Поведение |
|---|---|
| 60 букв | Помещаются все |
| Вставка 13 «👩‍👩‍👧» (65 кодов) | Остаются 12 целых (60 кодов) |
| Набор 61-го кода в конце | Не принимается, текст прежний |
| Пробелы по краям или подряд | В поле входят в 60, на сервере схлопываются; отказа из-за них не будет |

---

## C. Лимит смен адреса страницы записи

### Сейчас (по коду)

- Правило сервера (`SlugService.enforceChangeLimit`): не больше 3 ручных смен за последние 30 дней. Возврат на свой старый адрес — тоже смена. Сохранение текущего адреса сменой не считается.
- API **не отдаёт** заранее ни остаток смен, ни дату следующей. В `MasterProfile` есть только `slug` и `slugCustomized`, в `SlugAvailabilityResponse` — `slug`, `available`, `reason`. Время ожидания приходит только в `Retry-After` ответа `429 SLUG_CHANGE_LIMIT`, и мастеру мы его не показываем (D-195).
- Лист адреса узнаёт о лимите после «Saxla»: красная строка `err_slug_limit`.

### Business Rules

**C1.** В листе адреса под полем всегда видна серая подсказка с существующим текстом `err_slug_limit`: «Linki 30 gündə 3 dəfədən çox dəyişmək olmaz». Использовать существующий параметр `help` у `LabeledTextField`. Новый ключ не нужен.

**C2.** При `SlugCheckStatus.limitReached` подсказку не показывать (`help: null`): тот же текст уже стоит красной строкой статуса. Мастер изменил адрес — красная строка ушла, подсказка вернулась.

**C3.** Остаток смен и дату приложение не считает и не показывает.

### Edge cases

| Случай | Поведение |
|---|---|
| Адрес не подходит, занят или не проверился | Видны и подсказка, и строка с ошибкой |
| Мастер уже исчерпал лимит и открыл лист | Видна та же серая подсказка; отказ — после «Saxla» |

**Вариант с сервером (не делаем).** Если сервер добавит в `MasterProfile` остаток смен и дату следующей, лист сможет писать, сколько смен осталось, а при нуле — сразу выключать «Saxla» и называть дату. Для этого нужны правка контракта, сервера и спеки PROFILE-02.

---

## D. CAL-03. Запись на дату дальше года от сегодня

### Сейчас (по коду)

- Сервер принимает `startsAt` в пределах «сейчас ± 365 дней», иначе `400 VALIDATION_ERROR {field: startsAt, code: min | max}`. При правке проверяет, только если `startsAt` передан.
- Лист «Tarix» разрешает дни от «сегодня − 364» до «сегодня + 364» по Баку. Любое время в эти дни сервер принимает.
- Календарь листается без границ. «+ Qeyd» передаёт в форму выбранный день, форма его не проверяет.
- «Saxla» получает `400`, поле `startsAt` форме незнакомо, поэтому над кнопкой стоит общий текст.

### Выбор правила

| Вариант | За | Против |
|---|---|---|
| **1. Свой текст у «Tarix» (выбран)** | Одно место, причина видна сразу. Работает для «+ Qeyd», для прошлых дат и для правки | Форма открывается на день, который придётся сменить |
| 2. Недоступный «+ Qeyd» на таких днях | Форма не открывается зря | Непонятно, почему кнопка не работает, — нужен ещё текст в Календаре. Правку старой записи не закрывает, проверка в форме всё равно нужна |

### Business Rules

**D1.** Разрешённые дни: от «сегодня − 364» до «сегодня + 364» включительно, «сегодня» — `bakuToday(widget.now)`. Это границы, которые уже стоят в листе «Tarix». Вынести число 364 в одну константу файла для листа и для проверки.

**D2.** Дата проверяется, только если `startsAt` будет отправлен:
- новая запись — всегда;
- правка — если `_patchBody(a)` содержит `startsAt`, то есть изменены дата или время.

**D3.** Если дата проверяется и день вне границ:
- под строкой «Tarix» / «Vaxt» (перед колесом времени) сразу, без нажатия «Saxla», стоит `FieldError(l.err_appt_date_range)`;
- «Saxla» неактивна (условие в `_canSave`), запрос не уходит.

**D4.** Мастер выбрал разрешённый день — строка уходит, «Saxla» работает по обычным правилам.

**D5.** Ответ сервера с полем `startsAt`: добавить `startsAt` в `_atField` и показать `err_appt_date_range` в той же строке. Общий текст над «Saxla» не нужен. Изменение даты или времени убирает эту ошибку через `_clearField('startsAt')`. Такой ответ возможен при неверных часах телефона.

**D6.** Календарь, «+ Qeyd» и лист «Tarix» не меняются. Для дня вне границ лист, как сейчас, открывается на крайнем разрешённом месяце.

### Edge cases

Примеры при «сегодня» = 2 декабря 2026: разрешено с 3 декабря 2025 по 1 декабря 2027.

| Случай | Поведение |
|---|---|
| «+ Qeyd» на 1 декабря 2027 | Ошибки нет |
| «+ Qeyd» на 2 декабря 2027 | Ошибка у «Tarix» сразу при открытии |
| «+ Qeyd» на 2 декабря 2025 (прошлое) | То же и тот же текст |
| Правка записи от 1 ноября 2025, изменена только заметка, цена или длительность | Ошибки нет, `startsAt` не отправляется, запись сохраняется |
| В той же записи изменено время | Ошибка у «Tarix». Вернули прежнее время или выбрали разрешённый день — ошибка ушла |
| Центральная кнопка «+» внизу экрана | Форма открывается на сегодня, как сейчас |

---

### Localization

| Ключ | Есть сейчас | AZ | RU | EN |
|---|---|---|---|---|
| `err_appt_not_editable` | новый | Qeydin statusu dəyişib. Onu redaktə etmək olmaz | Статус записи изменился. Редактировать её нельзя | The appointment's status has changed. It can't be edited |
| `err_appt_status_changed` | новый | Qeydin statusu artıq dəyişib. Yeni statusa baxın | Статус записи уже изменился. Проверьте новый статус | The appointment's status has already changed. Check the new status |
| `err_appt_not_started` | новый | Qeydin vaxtı hələ çatmayıb | Время записи ещё не наступило | The appointment hasn't started yet |
| `err_service_gone` | новый | Bu xidmət silinib. Başqasını seçin | Эта услуга удалена. Выберите другую | This service was deleted. Choose another one |
| `err_client_gone` | новый | Bu müştəri silinib. Başqasını seçin | Этот клиент удалён. Выберите другого | This client was deleted. Choose another one |
| `err_service_name` | новый | Ad 1–60 simvoldan ibarət olmalıdır. Bir emoji bir neçə simvol sayıla bilər | Название: от 1 до 60 символов. Один эмодзи может считаться за несколько | Name must be 1–60 characters. One emoji can count as several |
| `err_appt_date_range` | новый | Tarix bu gündən ən çox 1 il əvvəl və ya sonra ola bilər | Дата может быть не дальше 1 года от сегодня | The date must be within 1 year of today |
| `err_slug_limit` | **есть**, не менять | Linki 30 gündə 3 dəfədən çox dəyişmək olmaz | Ссылку можно менять не чаще 3 раз за 30 дней | You can change the link up to 3 times in 30 days |
| `err_appt_service` | **есть**, не менять | Xidmət seçin və ya adını yazın | Выберите услугу или введите название | Choose a service or type its name |
| `error_generic` | **есть**, не менять | Xəta baş verdi. Yenidən cəhd edin | Произошла ошибка. Попробуйте снова | Something went wrong. Try again |

Существующие тексты для новых случаев не подошли: `err_client_name` говорит о 2–60 знаках, `err_day_off_too_long` («Ən çox 1 il seçmək olar») — о длине отпуска, `err_appt_service` не объясняет, что услуга удалена.

### ✅ Acceptance Criteria

**A. Server refusals**

- [ ] **A-1.** Given the edit form is open, When `PATCH /v1/appointments/{id}` answers `409 APPOINTMENT_NOT_EDITABLE`, Then `err_appt_not_editable` is shown above «Saxla», `error_generic` is not shown, the form stays open with every typed value, and the appointments are requested again.
- [ ] **A-2.** Given the edit form is open above the appointment sheet, When A-1 happens and the reloaded list no longer has the appointment, Then the form stays open and no «unsaved changes» question appears by itself; When the form is closed, Then the appointment sheet closes too.
- [ ] **A-3.** Given the appointment sheet, When the status request answers `409 INVALID_STATUS_TRANSITION` with `details {from: cancelled, to: completed}`, Then `err_appt_status_changed` is shown inside the sheet, and the sheet shows the reloaded status and its buttons.
- [ ] **A-4.** Given the appointment sheet, When the same code comes with `details {from: scheduled, to: completed}` or `{from: scheduled, to: no_show}`, Then `err_appt_not_started` is shown.
- [ ] **A-5.** Given the code comes without `details`, When the text is chosen, Then it is `err_appt_status_changed`.
- [ ] **A-6.** Given the status request fails with `INVALID_STATUS_TRANSITION` and the reloaded list no longer has the appointment, When the sheet closes, Then the snack bar shows the text of A-3 or A-4, not `error_generic`.
- [ ] **A-7.** Given Home with «Bağlanmamış qeydlər», When «Tamamlandı» gets `409 INVALID_STATUS_TRANSITION`, Then the snack bar shows the text of A-3 or A-4 and the block shows the reloaded data.
- [ ] **A-8.** Given a status change fails with `500` or an exception that is not an `ApiError`, When the error is shown, Then the text is `error_generic`, and the sheet is not locked.
- [ ] **A-9.** Given a new appointment with a chosen service, When `POST /v1/appointments` answers `404 SERVICE_NOT_FOUND`, Then `err_service_gone` is shown under the services, no service is selected, `GET /v1/services` is requested again, client, date, time, duration, price and notes are unchanged, and nothing is shown above «Saxla».
- [ ] **A-10.** Given A-9, When «Saxla» is tapped without choosing a service, Then no request is sent and `err_service_gone` stays; When another service or «+ Başqa xidmət» is tapped, Then the text disappears.
- [ ] **A-11.** Given the edit form with another service chosen, When `PATCH` answers `404 SERVICE_NOT_FOUND`, Then the result is the same as in A-9.
- [ ] **A-12.** Given an existing client is chosen, When `POST` or `PATCH` answers `404 CLIENT_NOT_FOUND`, Then `err_client_gone` is shown under the client block, the client search is shown instead of the chosen client, the other fields are unchanged, and nothing is shown above «Saxla».
- [ ] **A-13.** Given A-12, When another client or a new client is chosen, Then the text disappears and «Saxla» sends the new choice.
- [ ] **A-14.** Given the overlap question was answered «Yenə də saxla», When the second request gets any code of A-1, A-9 or A-12, Then the behaviour is the same as for the first request.

**B. Service name**

- [ ] **B-1.** Given the service form or the «Başqa xidmət» field, When 13 × «👩‍👩‍👧» (65 code points) is entered, Then the field holds 12 of them (60 code points), none is cut in half, and «Saxla» sends exactly that text.
- [ ] **B-2.** Given either field, When 61 letters are entered, Then the field holds 60.
- [ ] **B-3.** Given the service form, When the server answers `400 VALIDATION_ERROR` with `{field: name, code: too_long}`, Then `err_service_name` is shown under the name and `err_name_chars` is not shown.
- [ ] **B-4.** Given «Başqa xidmət» in the appointment form, When the server answers `400 VALIDATION_ERROR` with `{field: serviceName, code: too_long}`, Then `err_service_name` is shown under the field and `err_appt_service` is not shown.
- [ ] **B-5.** Given «Başqa xidmət» with an empty name, When «Saxla» is tapped, Then `err_appt_service` is shown and no request is sent.

**C. Page address limit**

- [ ] **C-1.** Given the address sheet is opened, When nothing has been typed or saved yet, Then `err_slug_limit` is shown under the field in the secondary text colour.
- [ ] **C-2.** Given the address is invalid, reserved or taken, When its error is shown, Then the hint of C-1 is still visible.
- [ ] **C-3.** Given «Saxla» gets `429 SLUG_CHANGE_LIMIT`, When the answer is shown, Then the text appears exactly once, in the error colour; When the address is edited, Then the hint of C-1 is back.

**D. CAL-03** (today is 2 Dec 2026 in Baku)

- [ ] **D-1.** Given the Calendar with 2 Dec 2027 selected, When «+ Qeyd» is tapped, Then the form opens with `err_appt_date_range` under «Tarix» / «Vaxt» and «Saxla» is disabled.
- [ ] **D-2.** Given 2 Dec 2025 selected, When «+ Qeyd» is tapped, Then the result is the same as in D-1.
- [ ] **D-3.** Given 1 Dec 2027 or 3 Dec 2025 selected, When «+ Qeyd» is tapped, Then no date error is shown and a filled form can be saved.
- [ ] **D-4.** Given D-1 and a filled form, When a day inside the limits is chosen in the «Tarix» sheet, Then the error disappears and «Saxla» sends that day in `startsAt`.
- [ ] **D-5.** Given a scheduled appointment of 1 Nov 2025, When only the notes are changed and «Saxla» is tapped, Then no date error is shown and the `PATCH` body has no `startsAt`.
- [ ] **D-6.** Given the same appointment, When its time is changed, Then `err_appt_date_range` is shown and «Saxla» is disabled; When the old time is restored, Then the error disappears.
- [ ] **D-7.** Given a date inside the limits, When the server answers `400 VALIDATION_ERROR` with `{field: startsAt, code: min}` or `max`, Then `err_appt_date_range` is shown at the date and `error_generic` is not shown; When the date or the time is changed, Then the error disappears.

**Localization**

- [ ] **L-1.** Given the app language is AZ, RU or EN, When any text of this task is shown, Then it matches the Localization table and is not cut at 320 pt.

### Tests

Существующие тесты, которые изменятся:
- `test/features/appointment_form/appointment_form_test.dart`, «VALIDATION_ERROR on a field the form does not show»: сейчас берёт поле `startsAt`. Взять `invalid('notes', 'too_long')`; для `startsAt` добавить отдельный тест (D-7).
- `test/features/calendar/appointment_detail_sheet_test.dart` и `test/features/home/home_state_test.dart`: на `409 INVALID_STATUS_TRANSITION` ждут общий текст. `AppointmentsApi` в `appointments_harness.dart` отвечает `details {from: 'x', to: 'y'}`, поэтому новый текст — `err_appt_status_changed`.

Новые тесты — в тех же файлах, а также в `test/core/api/api_error_test.dart` (A-4, A-5), `test/features/services/services_screen_test.dart` (B) и `test/features/online_booking/slug_contract_test.dart` (C). Помощнику `pumpForm` понадобится параметр `day`.

### Definition of Done

`flutter analyze` без замечаний, `flutter test` зелёный, все критерии покрыты widget- или unit-тестами. Новых golden-тестов не нужно.

### 📎 Dependencies

- FB-13a (ветка `feat/FB-13-completion-price`) меняет ту же карточку записи и смену статуса. Задачи делать по очереди: вторая берёт за основу первую. Правка цены из FB-13a тоже может получить `APPOINTMENT_NOT_EDITABLE`; текст она возьмёт из A1.
- CLIENT-02 (удаление клиента) сделает `CLIENT_NOT_FOUND` возможным на живом сервере.
- После слияния обновить описание поведения: `UI-25` (правило 3 и критерий о `error_generic`), `UI-26`, `UI-28`, `specs/screens/M4-new-appointment.md`, `M-appointment-detail.md`, `M-online-booking.md`. Делает Sergei.

### 🚫 Out of Scope

- Сервер и OpenAPI, в том числе остаток смен адреса.
- `404 NOT_FOUND` в формах услуги, клиента и выходного (вопрос Q1).
- Другие места с `error_generic`: загрузка экранов, график, вход, аккаунт.
- Границы листания Календаря, вид «+ Qeyd».
- Подмена сервера в приложении (`mock_adapter.dart`) — TECH-72.
- Длина имени клиента.

### Assumptions

- **A-a.** ⚠️ Assumption (needs confirmation): после `APPOINTMENT_NOT_EDITABLE` форма не закрывается сама, чтобы мастер не потерял набранный текст (например, заметку).
- **A-b.** ⚠️ Assumption (needs confirmation): через `messageKey` свои тексты при смене статуса получат и другие известные коды, например нет сети («İnternet bağlantısı yoxdur») и `RATE_LIMITED`. Сейчас там общий текст. Отдельное условие, чтобы сохранить его, было бы лишним.
- **A-c.** ⚠️ Assumption (needs confirmation): «1 год» в тексте о дате — это 364 дня в приложении. Точное число мастеру не показываем.
- **A-d.** AZ-тексты написаны мной, носитель языка их не вычитывал. Предлагаю отдать Tural на вычитку, как в D-195.

### Вопросы к PO

**Q1. Услугу или клиента удалили на другом устройстве, пока открыта их собственная форма.** Сервер отвечает `404 NOT_FOUND`, мастер видит общий текст. В задаче этого кода нет.
- A (рекомендую): не включать, завести отдельной строкой бэклога. Там нужно другое поведение: закрыть форму и обновить список.
- B: добавить сюда же.

**Q2. `CLIENT_NOT_FOUND` на текущем сервере недостижим.** Делать его сейчас?
- A (рекомендую): да. Правка мала, проверяется тестом, и CLIENT-02 не придётся к ней возвращаться.
- B: перенести в CLIENT-02.

**Q3. Подсказка о лимите смен адреса и D-198.** По D-198 (5) предупреждение заранее — после релиза 1, а эта задача просит его сейчас.
- A (рекомендую): сделать сейчас. Это одна строка с готовым текстом, без сервера. PO дополняет D-198.
- B: убрать часть C до релиза 1; остальные части от неё не зависят.
