## 🎫 TASK: [FB-11] Адрес мастера: поле профиля, показ на странице записи и в подтверждении

Статус: черновик спеки для Nigar · Автор: Sergei · 22.12.2026
Источник: проход на симуляторе 22.12 («нет адреса мастера на странице записи / подтверждении»); решение Tural 22.12 19:34 «адрес мастера — до R1, необязательное поле».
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
3. Мастер включает «Hamı görsün» → `PATCH {"addressVisibility":"public"}` → страница мастера показывает адрес (не позже чем через 60 с — кэш страницы, release-1 §6.6 rule 10).

### Business Rules

1. `address`: строка или `null`. Нормализация на сервере по порядку: Unicode NFC → любые пробельные символы (в т.ч. перевод строки, NBSP) схлопываются в один пробел → trim. Пустая строка или `null` → `null` (адрес удалён).
2. Длина после нормализации **5–200** кодовых точек: меньше → `400 VALIDATION_ERROR {field: address, code: too_short}`, больше → `{code: too_long}`.
3. Невидимые символы (Unicode `Cf`, Hangul fillers U+115F, U+1160, U+3164, U+FFA0) → `{field: address, code: format}`. Исключение — U+200D (ZWJ, склеивает составные эмодзи) разрешён, как у имени клиента (FB-15, PR #200: невидимые символы ищутся после удаления U+200D). Управляющие символы — как для всех строк (TECH-10, `code: format`).
4. Разрешены любые видимые символы: буквы AZ/RU/EN, цифры, `, . - / № ( ) « » " '` и т.п. Запрещены ссылки: подстрока `://` или `www.` (без учёта регистра) → `{field: address, code: pattern}` (страница публичная, защита от фишинга).
5. `addressVisibility`: `after_booking` (по умолчанию) | `public`. Хранится всегда, даже при `address = null`. Другое значение или не строка → `400 VALIDATION_ERROR {field: addressVisibility}` (строгие типы, TECH-05).
6. Где виден адрес:

   | Место | `after_booking` | `public` |
   |---|---|---|
   | `GET /v1/me` (мастер) | да | да |
   | `GET /v1/public/masters/{slug}` → `address` | `null` | значение |
   | `201` онлайн-записи → `master.address` | значение | значение |
   | Push мастеру, письма | нет | нет |

7. Повтор ответа по `Idempotency-Key` (24 ч) возвращает тот же `201`, что и первый раз, включая адрес на момент записи.
8. Ссылка на карту строится на клиенте (web), сервер её не хранит: `https://www.google.com/maps/search/?api=1&query=` + `encodeURIComponent(address)`. Открывается в новой вкладке (`target="_blank" rel="noopener noreferrer"`). Координат и геокодинга в R1 нет.
9. Адрес не входит в готовность к записи (release-1 §6.7 без изменений).
10. Адрес — персональные данные мастера: не пишется в логи приложения и access-логи, не попадает в `domain_events`. Удаляется вместе с аккаунтом (каскад `businesses`).
11. Free и Pro — одинаково (D-45).

**Mobile (M11-settings → Profil)**

12. Поле «Ünvan» (многострочное, до 3 строк видимых, ввод одной строкой — Enter закрывает клавиатуру), счётчик `{n}/200` с 180 символов. Подсказка под полем `address_hint`.
13. Переключатель «Hamı görsün» (`address_public`) под полем: выключен = `after_booking`. Подпись меняется: выкл — `address_vis_after`, вкл — `address_vis_public`. Переключатель неактивен, пока поле пустое.
14. Клиентская проверка = правила 1–4 (длина в кодовых точках, `://`, `www.`); ошибки показываются под полем, «Saxla» неактивна. Ошибка сервера `400 VALIDATION_ERROR` с `details.fields[].field = address` → текст по `code` под полем (не общий «Xəta baş verdi»).

**Web (W1-booking-page)**

15. Страница мастера: если `PublicMaster.address ≠ null` — строка под именем и сферами: иконка `map-pin` + адрес (перенос строк разрешён, без обрезки) + ссылка `booking_map`.
16. Подтверждение: если `master.address ≠ null` — блок «Ünvan» (`booking_address`) с адресом и ссылкой `booking_map`; если `null` — блока нет.
17. Адрес выводится как текст (экранирование React по умолчанию, без `dangerouslySetInnerHTML`).

### Edge cases

| Случай | Ожидание |
|---|---|
| `{"address":"   "}` | → `null`, `200` |
| `{"address":"Bakı"}` (4 символа) | `400 {field: address, code: too_short}` |
| Адрес с переводами строк | Сохраняется одной строкой через пробелы |
| `{"address":"www.fake-bank.az filial"}` | `400 {field: address, code: pattern}` |
| `addressVisibility: public` при `address: null` | `200`; на странице адреса нет; переключатель в mobile неактивен |
| Мастер удалил адрес после записи клиента | Повтор той же записи по `Idempotency-Key` в течение 24 ч показывает старый адрес; новые записи — без адреса |
| Мастер сменил видимость на `after_booking` | Страница может показывать адрес ещё до 60 с (кэш), принимаем |
| Эмодзи в адресе («🏠 Gənclik», «👩‍🦰») | Разрешено (правило 3) |

### ⚠️ Discrepancies / Open Questions

1. ⚠️ Assumption (needs confirmation): по умолчанию адрес виден только после записи (`after_booking`). Причина: мастера, работающие дома, не хотят публиковать домашний адрес. Вопрос Tural (Q-B в отчёте).
2. Leyla: нужна ли бренд-проверка адреса, как у имени мастера (TECH-17)? Рекомендация Sergei — нет: правило 4 закрывает ссылки, а «Kapital Bank filialının yanı» — законный ориентир.
3. Только Google Maps. Waze и другие карты — вне scope.

### ✅ Acceptance Criteria

**Validation**
- [ ] When `PATCH /v1/me/profile {"address":"  Təbriz küç.\n12  "}`, then `200` and `profile.address = "Təbriz küç. 12"`.
- [ ] When `address` has fewer than 5 code points after normalization, then `400 VALIDATION_ERROR {field: address, code: too_short}`.
- [ ] When `address` has more than 200 code points, then `400 VALIDATION_ERROR {field: address, code: too_long}`.
- [ ] When `address` contains U+200B, then `400 VALIDATION_ERROR {field: address, code: format}`.
- [ ] When `address` contains `://` or `WWW.` in any case, then `400 VALIDATION_ERROR {field: address, code: pattern}`.
- [ ] When `address` is `""` or `null`, then `200` and `profile.address = null`.
- [ ] When `addressVisibility` is `"everyone"` or `true`, then `400 VALIDATION_ERROR {field: addressVisibility}`.

**Core Logic**
- [ ] A new business has `profile.addressVisibility = "after_booking"` and `profile.address = null`.
- [ ] Given `after_booking` and an address, `GET /v1/public/masters/{slug}` returns `address: null`.
- [ ] Given `public` and an address, `GET /v1/public/masters/{slug}` returns the address.
- [ ] Given any visibility and an address, `201` of `POST /v1/public/masters/{slug}/bookings` has `master.address` = the address; with no address — `master.address: null`.
- [ ] A replay with the same `Idempotency-Key` returns the same `master.address` as the first response.
- [ ] `bookingReadiness` does not change when the address is set or cleared.

**Security**
- [ ] The address value never appears in application logs, access logs or `domain_events` (test with a marker string).
- [ ] Web renders the address as text: `<script>` in the address is shown literally, not executed.
- [ ] The map link uses `encodeURIComponent` and `rel="noopener noreferrer"`.

**API Contract**
- [ ] `MasterProfile` always has `address` (nullable) and `addressVisibility`; `PublicMaster` always has `address` (nullable); `PublicBookingConfirmation.master` always has `address` (nullable).

**Mobile**
- [ ] When the field is empty, then the switch «Hamı görsün» is disabled.
- [ ] When the server answers `400 {field: address, code: pattern}`, then `err_address_link` is shown under the field.

**Web**
- [ ] When `PublicMaster.address` is set, then the page shows it with «Xəritədə aç» linking to `https://www.google.com/maps/search/?api=1&query=<encoded>`.
- [ ] When `master.address` is set in the confirmation, then the block «Ünvan» is shown; when `null`, no block and no empty space.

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

| Key | AZ | RU | EN |
|---|---|---|---|
| `address_label` | Ünvan (istəyə görə) | Адрес (необязательно) | Address (optional) |
| `address_hint` | Küçə, ev, nişangah. Məsələn: Təbriz küç. 12, «Gənclik» m/st yanı | Улица, дом, ориентир. Например: ул. Тебриз 12, у м. «Гянджлик» | Street, building, landmark. E.g.: 12 Tabriz St, near Ganjlik metro |
| `address_public` | Hamı görsün | Видно всем | Visible to everyone |
| `address_vis_after` | Ünvanı yalnız qeyd olunan müştəri görür | Адрес видит только записавшийся клиент | Only clients who booked see the address |
| `address_vis_public` | Ünvan qeyd səhifənizdə hamıya görünür | Адрес виден всем на странице записи | The address is visible to everyone on your booking page |
| `err_address_short` | Ünvan ən azı 5 simvol olmalıdır | Адрес — минимум 5 символов | Address must be at least 5 characters |
| `err_address_long` | Ünvan ən çox 200 simvol ola bilər | Адрес — максимум 200 символов | Address can be at most 200 characters |
| `err_address_link` | Ünvanda link ola bilməz | В адресе не может быть ссылки | The address can't contain a link |
| `err_address_format` | Ünvanda görünməyən simvol var | В адресе есть невидимый символ | The address contains an invisible character |
| `booking_address` (web) | Ünvan | Адрес | Address |
| `booking_map` (web) | Xəritədə aç | Открыть на карте | Open in maps |
