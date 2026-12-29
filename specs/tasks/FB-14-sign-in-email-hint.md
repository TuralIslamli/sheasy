## 🎫 TASK: [FB-14] Вход: подсказка формата e-mail и причина, почему «Kodu göndər» неактивна

Статус: реализовано в сборке приёмки (пакет 2, D-169) · Автор: Sergei · 22.12.2026; уточнено D-165, хвосты — TECH-64 M-12 (D-183); обновлено 23.12.2026 (DOC-04)
Источник: замечание Tural №1 на приёмке 22.12.2026.
Исполнители (предложение): mobile **Yuri** (ревью Ivan) · дизайн **Aleksandra** (правка состояния поля в A2) · QA **Idrak**.
Сложность: mobile **S**, backend **нет**.
OpenAPI: без изменений (`POST /v1/auth/email/start`, release-1 §6.2 rule 1).

### Context

На экране ввода e-mail кнопка «Kodu göndər» неактивна, пока адрес неполный или неверный, но причина не видна: пример «ad@nümunə.az» есть только в пустом поле (placeholder), а ошибка «E-poçt ünvanı düzgün deyil» появляется только после ухода из поля. Мастер не понимает, что не так. Кроме того, сам пример `ad@nümunə.az` неверен по нашему же правилу (в адресе разрешены только латинские буквы).

### User stories

1. Как мастер, я всё время вижу пример правильного адреса под полем.
2. Как мастер, пока я печатаю, я вижу спокойную подсказку, чего не хватает (например, «нет @»), а не красную ошибку.
3. Как мастер, если я нажимаю на неактивную кнопку, я вижу, почему она неактивна.

### Scope

`EmailEntryScreen` (A2-sign-in §4): строка-подсказка под полем, новые тексты причин, поведение при тапе по неактивной кнопке, исправленный пример.

### Business Rules

1. Под полем всегда есть строка-подсказка (`labelSm`). Она не обрезается и переносится на столько строк, сколько нужно (A2-sign-in §10; ограничение «2 строки» снято, D-165). Placeholder в пустом поле: `tural@sheasy.az` (`email_placeholder`).
2. Локальная проверка = нормализация release-1 §6.2 rule 1 (trim, нижний регистр) + причины ниже. Проверки идут по порядку, показывается **первая** не пройденная:

   | # | Условие (после trim) | Ключ подсказки |
   |---|---|---|
   | 1 | пусто | `email_need_input` |
   | 2 | есть символ вне `a–z A–Z 0–9 . _ % + - @` (пробел, `ə`, `ş`, кириллица…) | `email_bad_char` с этим символом (пробел — словом `email_char_space`); невидимый символ (категория `Cf`, `Cc`, `Mn`, `Me` или U+115F, U+1160, U+3164, U+FFA0, U+2800) → `email_bad_char_invisible` без самого символа (D-183, TECH-64 M-12) |
   | 3 | нет `@` | `email_need_at` |
   | 4 | больше одного `@` | `email_one_at` |
   | 5 | пусто до `@` → `email_need_name`; длина до `@` > 64 → `email_too_long` (D-165) | `email_need_name` / `email_too_long` |
   | 6 | после `@` нет точки, или после последней точки меньше 2 латинских букв | `email_need_domain` |
   | 7 | длина > 254 | `email_too_long` |
   | 8 | не совпадает с regex release-1 §6.2 rule 1 (например, `aynur@gmail..com`) | `err_email_invalid` |
   | 9 | адрес равен примеру (TECH-119, решение Tural 23.12.2026) | `email_is_example` |

3. Вид подсказки:
   - пока поле в фокусе и мастер ещё ни разу не уходил из поля и не нажимал отправку — подсказка **нейтральная** (`text.secondary`, иконка `info`), рамка поля обычная;
   - после ухода из поля или попытки отправки — та же причина **ошибкой** (`status.error`, иконка `alert-circle`, рамка поля `status.error`);
   - адрес прошёл все проверки — подсказка возвращается к примеру `email_example` нейтральным цветом, кнопка активна.
   Подсказка обновляется на каждое изменение текста без задержки.
4. Кнопка «Kodu göndər» активна только когда все проверки пройдены (как сейчас). Тап по неактивной кнопке: фокус в поле, подсказка переходит в вид ошибки, лёгкая вибрация (`HapticFeedback.selectionClick`). Запроса нет.
5. Клавиша «Send» на клавиатуре при неверном адресе ведёт себя как тап по неактивной кнопке.
6. Ошибка сервера `400 VALIDATION_ERROR {field: email}` → подсказка `err_email_invalid` в виде ошибки (сервер — источник истины).
7. Доступность: строка-подсказка — `Semantics(liveRegion: true)`; объявляется только при смене **причины**, не на каждую букву. Кнопка в неактивном состоянии читается как «Kodu göndər, deaktiv» + текст причины.
8. Остальные состояния экрана (лимиты, отправка, баннеры) — без изменений (A2-sign-in §4).
9. Free и Pro — одинаково (вход общий).

### Edge cases

| Ввод | Подсказка |
|---|---|
| `` | `email_need_input` |
| `aynur` | `email_need_at` |
| `aynur@` | `email_need_domain` |
| `aynur@gmail` | `email_need_domain` |
| `aynur@gmail.c` | `email_need_domain` |
| `aynur@gmail.com` | `email_example`, кнопка активна |
| `Aynur@Gmail.COM ` | проходит (trim и нижний регистр) |
| `aynur məmmədova@gmail.com` | `email_bad_char` «boşluq» |
| `aynur@gmaıl.com` | `email_bad_char` «ı» |
| `aynur@@gmail.com` | `email_one_at` |
| `@gmail.com` | `email_need_name` |
| 65 букв `a` + `@gmail.com` | `email_too_long` (D-165) |
| `aynur` + U+200B + `@gmail.com` | `email_bad_char_invisible`, символа в подсказке нет (D-183) |
| `aynur@gmail..com` | `err_email_invalid` |
| `tural@sheasy.az`, `Tural@Sheasy.AZ ` | `email_is_example`, кнопка неактивна (TECH-119) |
| `tural@sheasy.az.com` | `email_example`, кнопка активна |

### ⚠️ Discrepancies / Open Questions

1. `specs/screens/A2-sign-in.md` §8: `email_placeholder` = `ad@nümunə.az` / `имя@пример.az` — не проходит правило release-1 §6.2 rule 1 (только ASCII). Заменяется на `tural@sheasy.az` во всех языках (адрес выбрал Tural 23.12.2026, D-227).
2. `A2-sign-in.md` §4, состояние «Invalid format» («on every change after the first blur») — заменяется правилом 3.

### ✅ Acceptance Criteria

- [ ] When the screen opens with an empty field, then the placeholder is `tural@sheasy.az` and the hint `email_need_input` is shown in neutral style; «Kodu göndər» is disabled.
- [ ] When the master types `aynur`, then the hint changes to `email_need_at` immediately (neutral style, no red border).
- [ ] When the master types `aynur@gmail`, then the hint is `email_need_domain`.
- [ ] When the input contains `ə`, then the hint is `email_bad_char` naming «ə».
- [ ] When the input contains an inner space, then the hint names «boşluq» / «пробел» / «space».
- [ ] When the field loses focus with an invalid address, then the hint turns to error style and the field border is `status.error`.
- [ ] When the disabled «Kodu göndər» is tapped, then the field gets focus, the hint turns to error style, and no request is sent.
- [ ] When the address becomes valid, then the hint shows `email_example` in neutral style and the button is enabled.
- [ ] When the server returns `400 VALIDATION_ERROR {field: email}`, then `err_email_invalid` is shown in error style.
- [ ] Each case of the Edge cases table gives exactly the listed hint (widget test per row).
- [ ] The screen reader announces the hint when the reason changes, not on every character.

### Definition of Done

`flutter analyze` без ошибок; unit-тест функции причины по таблице Edge cases; widget-тесты нейтрального/ошибочного вида и тапа по неактивной кнопке; golden поля в трёх видах (нейтральный, ошибка, валидный), light + dark; AZ/RU/EN.

Состояние 23.12.2026 (по коду кандидата 4, `b7e79de`): golden поля в трёх видах добавлен в TECH-64 M-12 (`f6ebbcc`) — `test/features/auth/email_hint_golden_test.dart`, 6 снимков: нейтральный, ошибка, верный адрес, светлая и тёмная тема. Эталонов в репозитории нет: их снимают на macOS (MAC-01). Golden-тесты в CI не запускаются.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| POST | `/v1/auth/email/start` | no |

### Пример не принимается (TECH-119)

Пример остаётся в подсказке, но как ввод не принимается: `specs/tasks/R1/TECH-119-example-email-not-accepted.md`. Адрес примера хранится в коде одной константой; в таблице ниже он показан так, как его видит мастер. После TECH-119 ключа `email_placeholder` нет, `email_example` и `email_need_input` получают адрес параметром.

### 📎 Dependencies

UI-21 (экран входа) — в `main`.

### 🚫 Out of Scope

- Подсказки опечаток домена («gmial.com → gmail.com?»).
- Дизайн кнопки «+» в нижнем меню (замечание Tural №2 — отдельно, Aleksandra).
- Изменения проверки на сервере.

### Localization

| Key | AZ | RU | EN |
|---|---|---|---|
| `email_placeholder` (изменён) | tural@sheasy.az | tural@sheasy.az | tural@sheasy.az |
| `email_example` | Nümunə: tural@sheasy.az | Пример: tural@sheasy.az | Example: tural@sheasy.az |
| `email_need_input` | E-poçt ünvanınızı yazın. Nümunə: tural@sheasy.az | Введите e-mail. Пример: tural@sheasy.az | Enter your email. Example: tural@sheasy.az |
| `email_bad_char` | «{char}» simvolu ünvanda ola bilməz. Yalnız latın hərfləri, rəqəmlər və . _ - + | Символ «{char}» нельзя использовать. Только латинские буквы, цифры и . _ - + | «{char}» can't be used. Only Latin letters, digits and . _ - + |
| `email_char_space` | boşluq | пробел | space |
| `email_need_at` | Ünvanda @ işarəsi olmalıdır | В адресе должен быть знак @ | The address needs an @ |
| `email_one_at` | Ünvanda yalnız bir @ ola bilər | В адресе может быть только один @ | The address can have only one @ |
| `email_need_name` | @ işarəsindən əvvəl adı yazın | Введите имя перед @ | Enter the name before @ |
| `email_need_domain` | @ işarəsindən sonra domeni yazın, məsələn: gmail.com | После @ введите домен, например: gmail.com | After @ enter the domain, e.g. gmail.com |
| `email_too_long` | Ünvan çox uzundur | Адрес слишком длинный | The address is too long |
| `email_is_example` (новый, TECH-119) | Bu ünvan nümunədir. Öz e-poçtunuzu yazın | Это адрес из примера. Введите свой e-mail | This is the example address. Enter your own email |
| `email_bad_char_invisible` (новый, D-183; добавлен в TECH-64 M-12, `f6ebbcc`) | Ünvanda görünməyən simvol var. Silib yenidən yazın | В адресе есть невидимый символ. Сотрите и введите заново | The address has an invisible character. Delete it and type again |
| `err_email_invalid` (без изменений) | E-poçt ünvanı düzgün deyil | Неверный адрес e-mail | The email address is not valid |
