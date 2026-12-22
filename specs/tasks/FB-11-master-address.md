## 🎫 TASK: [FB-11] Адрес мастера: поле профиля, показ на странице записи и в подтверждении

Статус: реализовано в сборке приёмки (пакет 3, D-169) · Автор: Sergei · 22.12.2026; сведено с решениями 23.12.2026 (DOC-04)
Источник: проход на симуляторе 22.12 («нет адреса мастера на странице записи / подтверждении»); решение Tural 22.12 19:34 «адрес мастера — до R1, необязательное поле» (D-137).
Решения по задаче: D-137, D-138 (видимость по умолчанию), D-162 (удаление адреса выключает «Hamı görsün», время показа ошибок, метатеги), D-166 (правила ввода), D-167 и D-170 (тексты), D-171 (web), D-174 (копия ответа 24 ч), D-184 (проверка в приложении слабее серверной), решение PO 23.12 «одна общая проверка эмодзи и пустых символов для имени клиента и адреса» (TECH-64 B-1…B-3).
Исполнители (предложение): backend **Ilgar** (ревью Rufat) · mobile **Yuri** (ревью Ivan) · web **Fidan** · ревью **Leyla** (PII мастера на публичной странице) · QA **Idrak**.
Сложность: backend **S**, mobile **S**, web **S**.
OpenAPI: **0.9.0** (`MasterProfile`, `UpdateProfileRequest`, `PublicMaster`, `PublicBookingConfirmation`). Модель данных: `specs/data-models.md` §3 `businesses`.

### Context

Клиент записался онлайн и не знает, куда идти. Сейчас мастер пишет адрес в WhatsApp вручную. Многие мастера работают дома, поэтому показывать адрес всем посетителям страницы нельзя без согласия мастера.

### User stories

1. Как мастер, я ввожу адрес в «Ayarlar → Profil» одной строкой (улица, дом, ориентир). Поле необязательное.
2. Как мастер, я решаю, где виден адрес: только клиенту, который записался (по умолчанию), или всем на странице записи.
3. Как клиент, после записи я вижу адрес мастера на экране подтверждения и открываю его на карте одним тапом.
4. Как клиент, если мастер разрешил, я вижу адрес ещё до записи — на странице мастера.

### Scope

1. Backend: поля `address`, `addressVisibility` у профиля; валидация; выдача в `GET /v1/me`, `PATCH /v1/me/profile`, `GET /v1/public/masters/{slug}`, `201` онлайн-записи.
2. Mobile: поле «Ünvan» и переключатель «Hamı görsün» в «Ayarlar → Profil» (M11-settings).
3. Web: адрес под именем мастера (если `public`), строка адреса и ссылка «Xəritədə aç» на экране подтверждения.

Онбординг не меняется (адрес не нужен для готовности к записи).

### Flow

1. Мастер: «Ayarlar → Profil» → «Ünvan» → «Nərimanov r., Təbriz küç. 12, «Gənclik» m/st yanı» → переключатель «Hamı görsün» выключен → «Saxla» → `PATCH /v1/me/profile {"address":"…","addressVisibility":"after_booking"}` → `200 MeResponse`.
2. Клиент открывает `sheasy.az/<slug>` → `GET /v1/public/masters/{slug}` → `address: null` (видимость `after_booking`) → записывается → `201 PublicBookingConfirmation` с `master.address` → экран подтверждения: «Ünvan: …» + «Xəritədə aç».
3. Мастер включает «Hamı görsün» → `PATCH {"addressVisibility":"public"}` → страница мастера показывает адрес при следующей загрузке. Кэша страницы нет: сервер страницы запрашивает профиль мастера с `cache: 'no-store'` (TECH-62), поэтому выключение показа и удаление адреса тоже видны при следующей загрузке. Поисковики могут какое-то время хранить свою копию страницы; мастер предупреждён подписью `address_vis_public` (D-170).
4. Мастер стирает адрес → переключатель «Hamı görsün» выключается сам → «Saxla» → `PATCH /v1/me/profile {"address":null,"addressVisibility":"after_booking"}` (D-162).

### Business Rules

1. `address`: строка или `null`. Нормализация на сервере по порядку: Unicode NFC → любые пробельные символы (в т.ч. перевод строки, NBSP) схлопываются в один пробел → trim. Пустая строка или `null` → `null` (адрес удалён).
2. Длина после нормализации **5–200** кодовых точек: меньше → `400 VALIDATION_ERROR {field: address, code: too_short}`, больше → `{code: too_long}`. До нормализации: сырая строка длиннее **1000** единиц UTF-16 → сразу `{code: too_long}` (NFC на длинной цепочке комбинируемых знаков растёт квадратично).
3. Невидимые символы → `{field: address, code: format}`. Проверка невидимых символов у адреса та же, что у имени клиента: одна общая проверка (решение PO 23.12, TECH-64 B-1, B-2; на сервере `PersonName.invisibleOutsideEmoji`). Невидимые — Unicode `Cf` и Hangul fillers U+115F, U+1160, U+3164, U+FFA0. Исключения есть только внутри эмодзи:
   - U+200D (ZWJ), если перед ним эмодзи (`\p{IsExtended_Pictographic}`), модификатор тона кожи U+1F3FB–U+1F3FF или U+FE0F, а после него эмодзи (`\p{IsExtended_Pictographic}`). Проходят «👩‍🦰», «🙂‍↔️», «🏃‍➡️». ZWJ между буквами, в начале и в конце адреса, после пробела → `format`.
   - Символы тегов (U+E0020–U+E007F) только в трёх флагах: Англия (U+1F3F4 + теги `gbeng` + U+E007F), Шотландия (`gbsct`), Уэльс (`gbwls`). Любая другая цепочка тегов, теги без флага и флаг без завершающего U+E007F → `format`.

   Так же `format`: невидимые знаки U+034F и U+E0100–U+E01EF, пять и более комбинируемых знаков подряд, одиночный суррогат и адрес без единой буквы или цифры. U+13441 и U+13442 (пустые знаки египетского письма, категория `Lo`) буквой не считаются: адрес только из них → `format`, рядом с текстом они разрешены. Управляющие символы — как для всех строк (TECH-10, `code: format`).
4. Разрешены видимые символы любых алфавитов, цифры, знаки препинания, символы и эмодзи, кроме запрещённых правилами 3 и 4. Запрещены ссылки: подстрока `://` или `www.` (без учёта регистра) → `{field: address, code: pattern}` (страница публичная, защита от фишинга). Так же `pattern`: символ `@` и номер от 9 цифр, разделённых только пробелами, дефисами, тире и круглыми скобками (телефон, карта, D-166): `\p{Nd}(?:[\s\p{Pd}()]*\p{Nd}){8,}`. Правило 4 проверяется после NFKC и удаления комбинируемых знаков (`\p{M}`), поэтому полноширинные `ｗｗｗ．` и `＠` тоже ловятся; сохраняется адрес после NFC. Порядок ошибок поля на сервере: сырая длина → `format` → длина → `pattern`, возвращается первая.
5. `addressVisibility`: `after_booking` (по умолчанию) | `public`. Хранится всегда, даже при `address = null`. Другое значение или не строка → `400 VALIDATION_ERROR {field: addressVisibility}` (строгие типы, TECH-05).
6. Где виден адрес:

   | Место | `after_booking` | `public` |
   |---|---|---|
   | `GET /v1/me` (мастер) | да | да |
   | `GET /v1/public/masters/{slug}` → `address`, онлайн-запись доступна (`bookingAvailable = true`) | `null` | значение |
   | То же, `bookingAvailable = false` (услуги тоже скрыты) | `null` | `null` |
   | `201` онлайн-записи → `master.address` | значение | значение |
   | Push мастеру, письма | нет | нет |

7. Повтор ответа по `Idempotency-Key` (24 ч) возвращает тот же `201`, что и первый раз, включая адрес на момент записи.
8. Ссылка на карту строится на клиенте (web), сервер её не хранит: `https://www.google.com/maps/search/?api=1&query=` + `encodeURIComponent(address)`. Открывается в новой вкладке (`target="_blank" rel="noopener noreferrer"`). Координат и геокодинга в R1 нет.
9. Адрес не входит в готовность к записи (release-1 §6.7 без изменений).
10. Адрес — персональные данные мастера: не пишется в логи приложения и access-логи, не попадает в `domain_events`. Удаляется вместе с аккаунтом (каскад `businesses`); копия ответа на онлайн-запись хранится до 24 часов (ключ идемпотентности), резервные копии — до 30 дней.
11. Free и Pro — одинаково (D-45).

**Mobile (M11-settings → Profil)**

Экран полностью описан в `specs/screens/M11-settings.md` («Address field «Ünvan»», «Visibility card «Hamı görsün»»); здесь правила, которые проверяет QA.

12. Поле «Ünvan» (`address_label`; многострочное, до 3 видимых строк, ввод одной строкой — Enter закрывает клавиатуру, переводы строк во вставленном тексте становятся пробелами). Пустое поле показывает пример `address_placeholder` (D-167). Под полем всегда подсказка `address_hint` (D-167), на её месте — ошибка, если она есть. Счётчик `{n}/200` с 180 символов; ввод не обрезается на 200.
13. Переключатель «Hamı görsün» (`address_public`) под полем: выключен = `after_booking`. Подпись меняется: выкл — `address_vis_after` (D-167), вкл — `address_vis_public` (D-170). Переключатель неактивен, пока поле пустое. Стирание адреса выключает переключатель, «Saxla» отправляет `{"address":null,"addressVisibility":"after_booking"}` (D-162).
14. Ошибки под полем, «Saxla» неактивна, пока ошибка есть. `err_address_short` и «нет ни буквы, ни цифры» (`err_address_format`) — после ухода из поля, остальные — сразу (D-162). Ошибка сервера `400 VALIDATION_ERROR` с `details.fields[].field = address` → текст по `code` под полем: `too_short` → `err_address_short`, `too_long` → `err_address_long`, `pattern` → `err_address_link`, `format` и любой другой код → `err_address_format` (не общий «Xəta baş verdi»). Решает сервер. Проверка в приложении не совпадает с серверной:
    - слабее: полноширинные знаки, пять комбинируемых знаков подряд, U+034F и U+E0100–U+E01EF, адрес только из U+13441 или U+13442 — такие адреса сервер отклоняет после «Saxla», и приложение показывает текст по `code`. Для релиза 1 принято, единое правило — TECH-66 (D-184).
    - ⚠️ Assumption (needs confirmation): строже. По коду кандидата 4 (`apps/mobile/lib/features/profile/domain/address.dart`) приложение ещё проверяет ZWJ по старому правилу (перед `\p{So}`) и считает все символы тегов невидимыми. Поэтому адрес с «🙂‍↔️» или с флагом Англии, Шотландии, Уэльса приложение не даёт сохранить (`err_address_format` сразу), хотя сервер его принимает (правило 3). Рекомендация: принять для релиза 1 и отнести в TECH-66 вместе с D-184; другой вариант — две строки в `address.dart` (Yuri, второй проход TECH-64). Вопрос к PO.

**Web (W1-booking-page)**

Экран полностью описан в `specs/screens/W1-booking-page.md` («Master address (FB-11)»).

15. Страница мастера: если `PublicMaster.address ≠ null` — строка под именем и сферами: иконка `map-pin` + адрес (перенос строк разрешён, без обрезки) + ссылка `booking_map`. Блок адреса помечен `data-nosnippet` (D-171).
16. Подтверждение: если `master.address ≠ null` — блок «Ünvan» (`booking_address`) с адресом и ссылкой `booking_map` в виде кнопки, подпись полужирная, как у «Zəng et» (D-171); если `null` — блока нет.
17. Адрес выводится как текст (экранирование React по умолчанию, без `dangerouslySetInnerHTML`).
18. Адрес не попадает в `<title>`, `description`, Open Graph и структурированные данные страницы (D-162): после того как мастер закроет адрес, он не должен оставаться в превью ссылок и в выдаче поисковиков.

### Edge cases

| Случай | Ожидание |
|---|---|
| `{"address":"   "}` | → `null`, `200` |
| `{"address":"Bakı"}` (4 символа) | `400 {field: address, code: too_short}` |
| Адрес с переводами строк | Сохраняется одной строкой через пробелы |
| `{"address":"www.fake-bank.az filial"}` | `400 {field: address, code: pattern}` |
| «(050) 123-45-67», «usta@mail.az», «Kart 4169 7388 1234 5678» | `400 {field: address, code: pattern}` |
| «203-205, 1010» (запятая разрывает цепочку цифр) | Разрешено; «203-205 1010» — 10 цифр подряд, `pattern` |
| `.....`, только эмодзи, только U+2800 | `400 {field: address, code: format}` |
| 60 000 комбинируемых знаков | Быстрый `400 {field: address, code: too_long}` |
| `public`, мастер выключил онлайн-запись | На странице `address: null`; после включения адрес снова виден |
| `addressVisibility: public` при `address: null` (запрос не из приложения) | `200`; на странице адреса нет; в приложении переключатель выключен и неактивен, первый сохранённый адрес уходит с `after_booking`, если мастер не включил переключатель |
| Мастер стёр адрес в приложении | Переключатель выключается сам, отправляется `{"address":null,"addressVisibility":"after_booking"}` (D-162) |
| Мастер удалил адрес после записи клиента | Повтор той же записи по `Idempotency-Key` в течение 24 ч показывает старый адрес; новые записи — без адреса (D-174) |
| Мастер сменил видимость на `after_booking` | Страница перестаёт показывать адрес при следующей загрузке (кэша нет, TECH-62). Копия у поисковиков может жить дольше — об этом подпись `address_vis_public` (D-170) |
| Эмодзи в адресе («🏠 Gənclik», «👩‍🦰», «🙂‍↔️», флаг Англии) | Разрешено сервером (правило 3); в приложении см. правило 14 |
| Флаг из других тегов (🏴 + `usca` + U+E007F) | `400 {field: address, code: format}` |
| Только U+13441 (5 раз) | `400 {field: address, code: format}` |

### ⚠️ Discrepancies / Open Questions

1. Решено (D-138): по умолчанию адрес виден только после записи (`after_booking`). Причина: мастера, работающие дома, не хотят публиковать домашний адрес.
2. Решено (D-166): бренд-проверки адреса нет. Правило 4 закрывает ссылки, а «Kapital Bank filialının yanı» — законный ориентир.
3. Только Google Maps. Waze и другие карты — вне scope.
4. Решено (D-170): показ адреса по кнопке вместо HTML страницы (чтобы поисковики не сохраняли его) решается перед публичным запуском, TECH-63.
5. ⚠️ Assumption (needs confirmation): проверка эмодзи в приложении строже серверной (правило 14). Рекомендация: принять для релиза 1, TECH-66.

### ✅ Acceptance Criteria

**Validation**
- [ ] When `PATCH /v1/me/profile {"address":"  Təbriz küç.\n12  "}`, then `200` and `profile.address = "Təbriz küç. 12"`.
- [ ] When `address` has fewer than 5 code points after normalization, then `400 VALIDATION_ERROR {field: address, code: too_short}`.
- [ ] When `address` has more than 200 code points, then `400 VALIDATION_ERROR {field: address, code: too_long}`.
- [ ] When `address` contains U+200B, then `400 VALIDATION_ERROR {field: address, code: format}`.
- [ ] When `address` contains `://` or `WWW.` in any case, then `400 VALIDATION_ERROR {field: address, code: pattern}`.
- [ ] When `address` contains `@` or 9 or more digits separated only by spaces, hyphens, dashes or round brackets (`(050) 123-45-67`), then `400 VALIDATION_ERROR {field: address, code: pattern}`; `203-205, 1010` is saved (a comma breaks the run).
- [ ] When `address` has no letter or digit, five combining marks in a row, U+034F, U+E0100–U+E01EF or a lone surrogate, then `400 VALIDATION_ERROR {field: address, code: format}`.
- [ ] When `address` is `Nizami 5 🙂‍↔️`, `Nizami 5 👩‍🦰` or `Nizami 5` + the flag of England, Scotland or Wales, then `200` and the address is saved as sent.
- [ ] When `address` has U+200D between letters (`Niz\u200Dami 5`), U+1F3F4 + tags `usca` + U+E007F, or tags without U+1F3F4, then `400 VALIDATION_ERROR {field: address, code: format}`.
- [ ] When `address` is 5 × U+13441 or 5 × U+13442, then `400 VALIDATION_ERROR {field: address, code: format}`; `Nizami 5` + U+13441 → `200`.
- [ ] When `address` contains full-width `ｗｗｗ．` or `＠`, then `400 VALIDATION_ERROR {field: address, code: pattern}`.
- [ ] When the raw `address` is longer than 1000 UTF-16 units, then `400 VALIDATION_ERROR {field: address, code: too_long}` without Unicode normalization.
- [ ] When `address` is `""` or `null`, then `200` and `profile.address = null`.
- [ ] When `addressVisibility` is `"everyone"` or `true`, then `400 VALIDATION_ERROR {field: addressVisibility}`.

**Core Logic**
- [ ] A new business has `profile.addressVisibility = "after_booking"` and `profile.address = null`.
- [ ] Given `after_booking` and an address, `GET /v1/public/masters/{slug}` returns `address: null`.
- [ ] Given `public`, an address and `bookingAvailable = true`, `GET /v1/public/masters/{slug}` returns the address; given `bookingAvailable = false`, it returns `address: null`.
- [ ] Given any visibility and an address, `201` of `POST /v1/public/masters/{slug}/bookings` has `master.address` = the address; with no address — `master.address: null`.
- [ ] A replay with the same `Idempotency-Key` returns the same `master.address` as the first response.
- [ ] `bookingReadiness` does not change when the address is set or cleared.
- [ ] Given `public` and an address shown on the page, when the master saves `after_booking`, then the next load of `sheasy.az/<slug>` has no address (no page cache, TECH-62).

**Security**
- [ ] The address value never appears in application logs, access logs or `domain_events` (test with a marker string).
- [ ] Web renders the address as text: `<script>` in the address is shown literally, not executed.
- [ ] The map link uses `encodeURIComponent` and `rel="noopener noreferrer"`.

**API Contract**
- [ ] `MasterProfile` always has `address` (nullable) and `addressVisibility`; `PublicMaster` always has `address` (nullable); `PublicBookingConfirmation.master` always has `address` (nullable).

**Mobile**
- [ ] When the field is empty, then the switch «Hamı görsün» is disabled.
- [ ] When the master clears an address saved with `public`, then the switch turns off and «Saxla» sends `{"address":null,"addressVisibility":"after_booking"}`.
- [ ] When the master types «Bakı» (4 characters), then no error is shown while the field has focus; after leaving the field `err_address_short` is shown. When the master types `www.`, then `err_address_link` is shown at once.
- [ ] When the switch is off, then the caption is `address_vis_after`; when on, `address_vis_public` with the search-engine sentence (D-170).
- [ ] When the server answers `400 {field: address, code: pattern}`, then `err_address_link` is shown under the field.

**Web**
- [ ] When `PublicMaster.address` is set, then the page shows it with «Xəritədə aç» linking to `https://www.google.com/maps/search/?api=1&query=<encoded>`.
- [ ] When `master.address` is set in the confirmation, then the block «Ünvan» is shown; when `null`, no block and no empty space.
- [ ] Given `PublicMaster.address` is set, the page `<title>`, `<meta name="description">` and Open Graph tags do not contain the address, and the address block on step 1 has the attribute `data-nosnippet`.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| GET | `/v1/me` | yes |
| PATCH | `/v1/me/profile` | yes |
| GET | `/v1/public/masters/{slug}` | no |
| POST | `/v1/public/masters/{slug}/bookings` | no |

### Данные: миграция

`V{n}__business_address.sql` (следующий свободный номер на момент merge, D-115):

```sql
ALTER TABLE businesses
  ADD COLUMN address varchar(200) NULL,
  ADD COLUMN address_visibility varchar(16) NOT NULL DEFAULT 'after_booking',
  ADD CONSTRAINT businesses_address_len CHECK (address IS NULL OR char_length(address) >= 5),
  ADD CONSTRAINT businesses_address_visibility CHECK (address_visibility IN ('after_booking','public'));
```

Существующие мастера получают `NULL` и `after_booking`.

### 📎 Dependencies

- PROFILE-01 (профиль), BOOKING-01/02 (публичные ответы), UI-30 / M11-settings (экран профиля), UI-10 / W1 (страница). Баг «профиль в настройках открывается пустым» (проход 22.12) чинится раньше или в той же ветке mobile — иначе сохранение адреса сотрёт сферы.

### 🚫 Out of Scope

- Адрес в онбординге; несколько адресов; выезд к клиенту.
- Координаты, выбор точки на карте, Waze / Yandex.
- Адрес в push, письмах, напоминаниях клиентам.

### Localization

Тексты утверждены решениями D-167 и D-170; AZ вычитывает носитель.

| Key | AZ | RU | EN |
|---|---|---|---|
| `address_label` | Ünvan (istəyə görə) | Адрес (необязательно) | Address (optional) |
| `address_placeholder` | Təbriz küç. 12, «Gənclik» m/st yanı | ул. Тебриз 12, у м. «Гянджлик» | 12 Tabriz St, near Ganjlik metro |
| `address_hint` | Evdə işləyirsinizsə, yalnız nişangah yazın, dəqiq ünvanı müştəriyə özünüz göndərin | Если работаете дома, укажите только ориентир, а точный адрес отправьте клиенту сами | If you work from home, enter only a landmark and send the exact address to the client yourself |
| `address_public` | Hamı görsün | Видно всем | Visible to everyone |
| `address_vis_after` | Ünvanı online qeyd edən hər kəs görəcək. Adı və nömrəni yoxlamırıq | Адрес увидит каждый, кто запишется онлайн. Имя и номер мы не проверяем | Anyone who books online will see the address. We don't verify names or numbers |
| `address_vis_public` | Ünvan qeyd səhifənizdə hamıya görünür. Axtarış sistemləri onu sonradan gizlətsəniz də bir müddət saxlaya bilər | Адрес виден всем на странице записи. Поисковики могут хранить его какое-то время и после того, как вы его скроете | The address is visible to everyone on your booking page. Search engines may keep it for a while even after you hide it |
| `a11y_address_public` (только для экранного диктора) | Ünvanı hamı görsün | Адрес виден всем | Address visible to everyone |
| `err_address_short` | Ünvan ən azı 5 simvol olmalıdır | Адрес — минимум 5 символов | Address must be at least 5 characters |
| `err_address_long` | Ünvan ən çox 200 simvol ola bilər | Адрес — максимум 200 символов | Address can be at most 200 characters |
| `err_address_link` | Ünvanda link, @ işarəsi və ya telefon nömrəsi ola bilməz | В адресе не может быть ссылки, знака @ или номера телефона | The address can't contain a link, @ or a phone number |
| `err_address_format` | Ünvanı hərf və ya rəqəmlə yazın, görünməyən simvol olmasın | Напишите адрес буквами или цифрами, без невидимых символов | Write the address with letters or digits, without invisible characters |
| `booking_address` (web) | Ünvan | Адрес | Address |
| `booking_map` (web) | Xəritədə aç | Открыть на карте | Open in maps |
