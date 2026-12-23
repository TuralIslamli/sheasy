## 🎫 TASK: [TECH-80] Mobile: мелкие дефекты из сверки аудита и прогона пакета 6

Источник: сверка находок аудита 22.12 на сборке `cb8a4e3` (Idrak, TECH-59: N1, N2) и прогон пакета 6 на симуляторе Mac 23.12 (пункт 6 и два замечания).
Исполнители: Yuri → Ivan (ревью) → Idrak. Размер: малый.
Решения: D-215.
Ветка: `fix/TECH-80-acceptance-pass-fixes`, основа — `feat/FB-13-completion-price` (в ней сборка приёмки и FB-13a).
Free и Pro: одинаково для обоих тарифов.

Пути к коду — от `apps/mobile/lib/`.

### Что не так и что нужно

**1. После правки клиента Главная и Календарь показывают старое имя и номер (N1).**
Сейчас: Müştərilər → клиент → «Redaktə et» → новое имя → «Saxla» → Календарь: имя старое, пока не потянуть экран вниз, не свернуть приложение или не изменить любую запись. Причина: `features/clients/presentation/client_edit_sheet.dart` после сохранения обновляет только карточку и список клиентов.
Нужно: после успешного «Saxla» обновляются и записи. В приложении для этого уже есть `invalidateAppointmentData` (`features/calendar/domain/appointments_providers.dart`): она обновляет записи, список клиентов, карточку и историю клиента. Использовать её вместо двух отдельных строк.

**2. «#» вместо числа в текстах со склонением.**
Сейчас: Настройки → График работы → «Общий перерыв», русский язык: «13:00 – 14:00 · # дня» вместо «4 дня». Причина: в текстах со склонением стоит знак `#`, а приложение его числом не заменяет. Мест пять:

| Ключ | Язык | Сейчас на экране | Нужно |
|---|---|---|---|
| `wh_common_break_days` | RU | 13:00 – 14:00 · # дня | 13:00 – 14:00 · 4 дня |
| `wh_common_break_days` | EN | 13:00 – 14:00 · # days | 13:00 – 14:00 · 4 days |
| `calendar_day_off_info` | RU | …осталось # записи… | …осталось 2 записи… |
| `calendar_day_off_info` | EN | …# appointments remain… | …2 appointments remain… |
| `err_otp_attempts_left` | EN | Incorrect code. # attempts left | Incorrect code. 2 attempts left |

Нужно: в каждом из пяти текстов вместо `#` стоит имя параметра этого текста в фигурных скобках (`{n}` или `{count}`). Слова и склонения не меняются. В азербайджанских текстах `#` нет, их не трогать.
Чтобы ошибка не вернулась: тест, который читает три файла `l10n/intl_{az,ru,en}.arb` и падает, если в значении любого ключа есть `#`.

**3. Форма услуги: цена введена, имя пустое — «Saxla» серая без объяснения (N2).**
Сейчас: новая услуга → ввести только цену 30 → «Saxla» неактивна, причины на экране нет. То же, если при правке стереть имя. Обратный случай (имя есть, цены нет) уже объясняется текстом `err_price_required`.
Нужно: когда цена введена, а имя пустое (после обрезки пробелов), под полем имени показан текст `err_service_name_required`. Если имя занято другой услугой, показан прежний текст о занятом имени. «Saxla» остаётся неактивной, как сейчас. Пока оба поля пустые, ошибок нет.

**4. Главная: «Qeydlər 5» и ниже «Bu gün qeyd yoxdur».**
Сейчас: все записи дня уже прошли или закрыты, список «Gözləyən qeydlər» пуст, и под ним написано «Bu gün qeyd yoxdur», хотя плитка выше показывает 5 записей.
Нужно: если на сегодня есть хотя бы одна неотменённая запись, а ожидающих нет, под заголовком «Gözləyən qeydlər» текст `home_pending_empty`. Подсказка `home_empty_hint` под ним остаётся. Если неотменённых записей на сегодня нет, текст прежний, `home_empty_title`. Вид пустого состояния (значок, отступы, стили) не меняется.

**5. Смена e-mail: поле нового адреса не активно сразу.**
Сейчас: Ayarlar → e-mail → смена адреса: экран открывается без курсора в поле, клавиатуру нужно вызывать нажатием. На экране входа поле e-mail активно сразу.
Нужно: при открытии шага с новым адресом поле получает фокус и клавиатура открыта, как на экране входа (`features/auth/presentation/email_entry_screen.dart`). На шагах с кодом ничего не меняется.

### Localization

| Ключ | Есть сейчас | AZ | RU | EN |
|---|---|---|---|---|
| `err_service_name_required` | новый | Ad daxil edin | Укажите название | Enter a name |
| `home_pending_empty` | новый | Gözləyən qeyd yoxdur | Ожидающих записей нет | No upcoming appointments |
| `err_price_required` | **есть**, не менять | Qiymət daxil edin | Укажите цену | Enter a price |
| `home_empty_title` | **есть**, не менять | Bu gün qeyd yoxdur | Сегодня записей нет | No appointments today |
| `home_empty_hint` | **есть**; текст позже изменён в TECH-84 | «+» düyməsi ilə qeyd əlavə edin. | Добавьте запись кнопкой «+». | Add one with the “+” button. |

Новые ключи ставить рядом с родственными (`err_service_name_required` возле `err_price_required`, `home_pending_empty` возле `home_empty_title`), не в конец файла: в соседних ветках тоже добавляются тексты.

### ✅ Acceptance Criteria

- [ ] **1.** Given the Calendar has loaded a day with an appointment of client «Aysel», When the client is renamed to «Aysel Hüseynova» in the client edit sheet and «Saxla» succeeds, Then the appointments are requested again and the Calendar and Home show «Aysel Hüseynova» without a pull-to-refresh.
- [ ] **2.** Given the same client, When the phone number is changed and saved, Then the appointment sheet opened from the Calendar shows the new number.
- [ ] **3.** Given RU, When `wh_common_break_days` is built for 13:00, 14:00 and 4 days, Then the text is «13:00 – 14:00 · 4 дня»; for 1 day it is «… · 1 день», for 5 days «… · 5 дней».
- [ ] **4.** Given EN, When `wh_common_break_days` is built for 1 and 4 days, Then the texts end with «1 day» and «4 days».
- [ ] **5.** Given RU and EN, When `calendar_day_off_info` is built for 1, 2 and 5 appointments, Then the number is in the text and no «#» is shown.
- [ ] **6.** Given EN, When `err_otp_attempts_left` is built for 1 and 2 attempts, Then the texts are «Incorrect code. 1 attempt left» and «Incorrect code. 2 attempts left».
- [ ] **7.** A test reads `intl_az.arb`, `intl_ru.arb` and `intl_en.arb` and fails when any value contains «#».
- [ ] **8.** Given a new service form, When only the price «30» is typed, Then `err_service_name_required` is shown under the name and «Saxla» is disabled; When a name is typed, Then the text disappears.
- [ ] **9.** Given the edit form of a service, When the name is erased, Then `err_service_name_required` is shown under the name.
- [ ] **10.** Given a new service form with both fields empty, Then no error is shown.
- [ ] **11.** Given today has 5 appointments that are all completed or already over, When Home is shown, Then under «Gözləyən qeydlər» the text is `home_pending_empty` and `home_empty_title` is not shown.
- [ ] **12.** Given today has no appointments, or only cancelled ones, When Home is shown, Then the text is `home_empty_title`, as before.
- [ ] **13.** Given Ayarlar → e-mail change, When the step with the new address opens, Then the address field has the focus.
- [ ] `flutter analyze` adds no new messages; the whole test suite passes except the 32 golden tests that have no reference images (MAC-01).

### 🚫 Out of Scope

- Клавиатура на экранах кода, крупный текст, подписи для VoiceOver, центральная «+» в Календаре — задача TECH-81.
- Свои тексты отказов сервера — TECH-73.
- Вид блока «Bağlanmamış qeydlər» — FB-13b.

### Не проверено при постановке

Пункты 1, 3 и 4 описаны по отчётам Idrak и прогона на симуляторе; пункты 2 (кроме первой строки таблицы) и 5 — по коду, на экране их не смотрели.
