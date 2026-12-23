## 🎫 TASK: [TECH-81] Mobile: клавиатура на экранах кода, крупный текст, подписи для скринридера, центральная «+» в Календаре

Источник: прогон пакета 6 на симуляторе Mac 23.12 (iPhone 15 Pro; пункты 7, 13, 15 и два замечания). Снимки прогона лежат на Mac, сюда не переносились.
Исполнители: Ivan → Idrak. Размер: малый.
Решения: D-215; из TECH-78 сюда перенесён пункт о нижней панели при крупном тексте (D-210).
Ветка: `fix/TECH-81-keyboard-a11y`, основа — `feat/FB-13-completion-price` (в ней сборка приёмки и FB-13a).
Free и Pro: одинаково для обоих тарифов.

Пути к коду — от `apps/mobile/lib/`.

### Что не так и что нужно

**1. Клавиатура моргает на экранах кода.**
Сейчас: смена e-mail или «Удалить аккаунт» → ввести неверный код: клавиатура почти целиком уезжает и возвращается примерно за полсекунды. При смене e-mail то же после «Отправить повторно». Вероятная причина (по коду, не проверено запуском): поле кода на время запроса выключается (`CodeField(enabled: !_busy)` в `features/settings/presentation/email_change_screen.dart`), теряет фокус, а после ответа получает его снова.
Нужно: на всех экранах с полем кода (вход, смена e-mail — оба шага, удаление аккаунта) клавиатура остаётся на месте во время запроса, после неверного кода и после повторной отправки. Поведение из TECH-76 сохраняется: после неверного кода поле очищено и в фокусе; во время запроса ввод не принимается и второй запрос не уходит.

**2. Крупный текст.**
Сейчас, при системном размере текста начиная с третьего из пяти увеличенных:
- лист «Tarix» в форме записи: числа дней обрезаны, 20–29 выглядят как «2», день не выбрать наверняка (`features/schedule/presentation/date_range_picker.dart`, ячейка 40×40);
- нижняя панель при самом крупном размере: подпись вкладки обрезана («Глав»);
- заголовок «Новая запись» формы записи срезан.

Нужно (решение PO, D-215):
- **Число дня в сетке дат** уменьшается, чтобы поместиться в свою ячейку, и никогда не обрезается. В `DateRangePicker` так уже сделан ряд дней недели (`FittedBox`). Проверить то же в сетке месяца и в полосе недели Календаря (`features/calendar/presentation/widgets/month_grid.dart`, `week_strip.dart`) и исправить, если число обрезается.
- **Подписи нижней панели** растут вместе с системным размером только до ×1.3, как панели вкладок в iOS; при ширине 320 в AZ, RU и EN подпись не обрезается.
- **Заголовок листа** не обрезается: переносится на вторую строку или уменьшается. Исправить в общем заголовке листов, чтобы правило действовало во всех листах, а не только в форме записи.
- При обычном размере текста вид этих мест не меняется.

**3. Подписи для VoiceOver и TalkBack.**
Сейчас: у стрелок месяца в Календаре, у центральной «+» и у неактивных вкладок нет подписей (это `GestureDetector` без `Semantics`); дни в Календаре читаются просто числом; в листе даты не сказано, какой день сегодня.
Нужно:
- стрелки месяца в Календаре — кнопки с подписями `a11y_prev_month` и `a11y_next_month` (ключи есть, уже используются в `DateRangePicker`);
- центральная «+» — кнопка с подписью `appt_new` («Yeni qeyd»);
- вкладки нижней панели — кнопки с названием вкладки; активная отмечена как выбранная;
- день в сетке месяца и в полосе недели Календаря читается полной датой («23 dekabr, çərşənbə» в том виде, как дату уже пишет приложение); у сегодняшнего дня добавлено `cal_today` («Bu gün»); выбранный день отмечен как выбранный;
- в листе даты у сегодняшнего дня к подписи добавлено `cal_today`.
Новых текстов не нужно. Если для числа записей дня есть готовый текст со склонением и ячейка уже знает число, добавить его в подпись; если нет — не добавлять и написать об этом в отчёте.

**4. Центральная «+» в Календаре открывает сегодня, а не выбранный день.**
Сейчас: Календарь, выбран 25 декабря → центральная «+» → форма открывается на сегодняшней дате. Кнопка «+ Qeyd» под сеткой открывает форму на выбранном дне. Мастер может не заметить дату и записать клиента не на тот день.
Нужно (решение PO, D-215): на вкладке Календарь центральная «+» открывает форму на выбранном дне, как «+ Qeyd». На остальных вкладках — на сегодня, как сейчас. Долгое нажатие не меняется.

**5. Форма выходного: клавиатура открывается сама.**
Наблюдение прогона: «После закрытия листа даты в форме выходного клавиатура открывается сама». Точные шаги уточняются у прогона на Mac; до ответа — разобраться по коду `features/schedule/presentation/day_off_editor_sheet.dart`. Вероятная причина (допущение): после закрытия листа фокус возвращается в текстовое поле, которое держало его раньше.
Нужно: после выбора даты и после закрытия листа клавиатура сама не открывается ни в форме выходного, ни в форме записи. Если по коду воспроизвести не удаётся, ничего не менять и написать об этом в отчёте.

### ✅ Acceptance Criteria

- [ ] **1.** Given the e-mail change code step with the keyboard open, When a wrong code is entered, Then the code field keeps the focus during the request and after the answer, the field is cleared and the error text is shown.
- [ ] **2.** Given the same step, When «Kodu yenidən göndər» is tapped, Then the code field keeps the focus during the request and after it.
- [ ] **3.** The same as 1 for «Hesabı sil» and for the sign-in code screen.
- [ ] **4.** Given a code request is running, When digits are typed, Then no second request is sent.
- [ ] **5.** Given text scale ×2 and width 320, When the date sheet of the appointment form is open, Then every day number 1–31 is fully painted inside its cell (no clipping, no overflow error).
- [ ] **6.** Given text scale ×2 and width 320, When the Calendar is shown in month and in week view, Then no day number is clipped.
- [ ] **7.** Given text scale ×2 and width 320, in AZ, RU and EN, Then no bottom bar label is cut and there is no overflow error.
- [ ] **8.** Given text scale ×2 and width 320, When the appointment form is open, Then the title «Yeni qeyd» / «Новая запись» / «New appointment» is not cut.
- [ ] **9.** Given text scale ×1, Then the date sheet, the bottom bar and the sheet title look as before (existing tests stay green without changes to their expectations).
- [ ] **10.** The Calendar month arrows are buttons labelled `a11y_prev_month` and `a11y_next_month`; the central «+» is a button labelled `appt_new`; every bottom bar tab is a button with its name, the active one is marked as selected.
- [ ] **11.** Given the Calendar, Then a day cell is announced with its full date, today's cell also with `cal_today`, and the selected day is marked as selected; in the date sheet today's cell also has `cal_today`.
- [ ] **12.** Given the Calendar tab with 25 December selected and today being another day, When the central «+» is tapped, Then the appointment form opens with 25 December.
- [ ] **13.** Given the Home, Clients or Settings tab, When the central «+» is tapped, Then the form opens with today, also after another day was selected in the Calendar earlier.
- [ ] `flutter analyze` adds no new messages; the whole test suite passes except the 32 golden tests that have no reference images (MAC-01).

### 🚫 Out of Scope

- Остальные пункты TECH-78: тень карточки, общий синий цвет кнопок, ширина ячейки 40 при ширине экрана 320, кнопки карточки ссылки и листа записи при ширине 320 и тексте ×2.
- Вид центральной «+» (свечение) — ждёт выбора варианта Tural (FB-16).
- Дефекты из TECH-80 и свои тексты ошибок (TECH-73).

### Не проверено при постановке

Причины в пунктах 1 и 5 — допущения по коду. Пункты 2 и 3 наблюдались на симуляторе iPhone 15 Pro в тёмной теме на русском; VoiceOver при прогоне не включали, подписи смотрели в дереве доступности. На устройстве не проверялось.
