# M11 — Settings, profile edit, account deletion

> **Update needed (D-56, 2026-11-29; the contact phone is already in «Profile» below):** a new «E-poçt» row (email, Apple relay note, sign-in methods, change email); account deletion is confirmed by a 6-digit code sent to the email instead of a password (`delete_password` is obsolete). Rules and texts: task UI-30, `specs/release-1.md` §6.15, §6.20. Aleksandra updates the prototype.

> **Update needed (security review F-01, F-06, F-07, 2026-11-29):** (1) Account group gets «Bütün cihazlardan çıx» between «Çıxış» and «Hesabı sil», with a confirmation dialog (`logout_all_confirm` / `logout_all_body`); (2) email change has three steps — new address → code from the **current** address (with the hint `email_change_no_access` + support link) → code from the new address; (3) on iOS for Apple users the delete screen offers «Apple ilə təsdiqlə» (primary) and «Kodu e-poçta göndər» (secondary). Rules and texts: UI-30, `specs/release-1.md` §6.4 rule 8, §6.15 rule 1a, §6.20, §9.

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, «Profile» rewritten 22.12.2026 (FB-11) · «Settings» rewritten 23.12.2026 (TECH-77) · Tasks: UI-30, FB-11, TECH-77 · Decisions: D-25, D-41, D-46, D-48, D-137, D-138, D-196, D-208
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=settings|profile|delete`.** Not in Figma. UI-30 mentions `prototypes/settings/`; it lives in `mobile-r1/`.

## Settings (5th tab «Ayarlar»)

**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=settings`; for the e-mail row and the logout dialogs — this section and `specs/tasks/R1/TECH-77-visual-consistency.md` items 1 and 5 (D-208).** The prototype still shows the older e-mail row; there this section wins. Code: `apps/mobile/lib/features/settings/presentation/settings_screen.dart`.

Title `titleXl`. Profile card (avatar lg, name, sectors, phone, chevron → Profile). Groups with caps labels, top → bottom:

| Group | Rows |
|---|---|
| **Biznes** | Xidmətlər «5» · İş qrafiki «Be–Şə» · Online qeyd «Aktiv» |
| **Tətbiq** | Dil «Azərbaycanca» → sheet with 3 languages · Tema «Sistem» |
| **Hüquqi** | İstifadə şərtləri · Məxfilik siyasəti (in-app browser) |
| **Hesab** | E-poçt → «E-poçt» screen · Çıxış → dialog · Bütün cihazlardan çıx → dialog · Hesabı sil (`status.error`, danger plate) → Delete account |

Footer: version. No «Pro üzvlük» (D-25).

### Rows

Card `bg.surface`, 1 pt `border.default`, `radius.lg`, min height 56, padding `space.4` / `space.2`, gap between rows `space.2`. Icon 20, `space.3`, label `labelLg` `text.primary`, chevron 20 `text.secondary` at the right edge. All chevrons stand on one vertical line, with or without a value. «Bütün cihazlardan çıx» has the devices icon `monitorSmartphone`, not the phone handset.

| Kind | Rows | Value |
|---|---|---|
| Short value | Dil, Tema | to the right of the label, right-aligned, one line, `bodySm`, `text.secondary`, «…» when long (D-196) |
| E-mail | E-poçt | under the label, see below (D-208) |

### E-mail row

- Label `settings_email`: AZ «E-poçt», RU «E-mail», EN «Email». The address stands right under it, aligned with its left edge: `labelSm`, `text.secondary` (4.83:1 light, 6.82:1 dark).
- **Up to two lines**, broken at any character. Only an address longer than two lines ends with «…»; the whole address is on the «E-poçt» screen.
- One line: the row is 56 high. Two lines: the row grows, icon and chevron stay in its vertical centre.
- Account not loaded yet: only the label, height 56, no empty space for the address.
- The whole row is one tap target → «E-poçt» screen. The screen reader reads the label and the whole address, also when «…» is shown.
- Why under the label: next to it a usual address lost its domain, and the domain is what tells the master's own addresses apart. Apple relay addresses were always cut.

| Address | 393 | 360 | 320 |
|---|---|---|---|
| `audit-2312-4@salon.az` | 1 line | 1 line | 1 line |
| Apple relay, 35 characters | 1 line | 1 line | 2 lines |
| 40 characters | 1 line | 2 lines | 2 lines |

### Logout dialogs

«Çıxış» (`logout_confirm` / `logout_body`) and «Bütün cihazlardan çıx» (`logout_all_confirm` / `logout_all_body`) use the common question dialog: title `titleSm` and body `bodySm` centred, red main button (`statusFill.error`, white, 4.83:1), and `space.2` under it a grey «Geri» of the same size (`bg.surfaceRaised`, `text.primary`). Both buttons are at least 56 high and full width. The body says what happens on this phone.

- **Working:** the main button stays red with a white spinner instead of its text, «Geri» is disabled, the dialog cannot be closed by «Back» or a tap outside. Red stays because the action the master confirmed is running; a grey button would read as «unavailable».
- **Error:** text in `status.error` between the body and the buttons (live region); both buttons work again.
- Large text: the content scrolls inside the dialog.

### Observed and assumed (23.12.2026)

- **Observed, Flutter render (Inter, not a device), build `5395df7`:** e-mail row with a 21- and a 40-character address at 393 and 320, both themes, AZ; logout dialog at 393 and 320, text scale 1.0 and 2.0, and its working state.
- **Observed in widget tests of the build:** 35 characters in one line at 393 (AZ, RU, EN); more than 40 characters in two lines at 360 and at text scale 1.3; «…» and the full label for the screen reader; the row without an address.
- **Calculated from text widths, not rendered:** the 360 column and the Apple relay address at 320.
- **Observed differences of the build from the layout above, not decided here:** the profile card has a pencil icon instead of the avatar; the Biznes rows have no values; «Tema» shows «Açıq» / «Tünd» and switches on tap, without «Sistem»; there is no version footer.
- **Not checked:** a real iPhone or Android phone, VoiceOver and TalkBack.

## Profile («Ayarlar → Profil»)

**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=profile`** (all states, light / dark); screenshots `docs/design/prototypes/mobile-r1/screenshots/profile_<state>[_light].png`. Not in Figma. Address behaviour: `specs/tasks/FB-11-master-address.md`. Decisions: D-137 (address before release 1, optional), D-138 (by default the address is shown only after an online booking), D-162 (clearing the address turns the switch off; error timing), D-166 (input rules), D-167 and D-170 (texts), D-184 (the app check is simpler than the server check). Code: `apps/mobile/lib/features/profile/presentation/profile_edit_screen.dart`.

**The main risk of this screen:** a master who works at home must not open the address to everyone by accident. So who sees the address is said by four things at once: text, icon, card colour and switch; it stands right under the address; nothing is sent before «Saxla».
**The second risk:** «after booking» is not a protection. Anyone can book online under any name, so the off state must not promise safety: the caption says «everyone who books» and «we don't verify», the icon is a calendar and not a lock, and the hint advises a master who works at home to enter only a landmark.

### Layout (top → bottom)

1. App bar 56: back + «Profil» `profile_edit_title`.
2. **Name** — label `onb_name_label`, field 56, placeholder `onb_name_placeholder`; error `err_name_invalid` / `err_name_reserved` under it.
3. `space.5`: **Contact phone** — label `onb_phone_label`, field with the fixed prefix `+994` and mask `XX XXX-XX-XX`; help `onb_phone_hint`; complete = `status.success` border + check. Not verified (D-56).
4. `space.5`: **Address** — below.
5. `space.3`: **Visibility card** — below.
6. `space.6`: **«İxtisas»** `profile_sectors` — 13 sectors, multi-select tiles in 2 columns, gap `space.2`; selected = `bg.accentSubtle`, 2 pt `border.focus`, filled check circle.
7. Bottom bar (pinned): «Saxla» `save`, 56, full width.

The address goes after the phone (both are contacts) and before the 13 sectors, so on 390 × 844 the field and the visibility card are visible without scrolling.

### Address field «Ünvan»

- Label `address_label` (`labelSm`, upper-case, `text.secondary`). Placeholder (empty field only): the example `address_placeholder`, `text.secondary`, one line, ends with an ellipsis if it does not fit.
- Field: same style as the other fields (`radius.lg`, `bg.surfaceRaised`, 1 pt `border.strong`), `bodyMd`, padding `space.4`. Height grows with the text from 1 line (56) to 3 lines, then the text scrolls inside. Text scale is respected: always 1–3 full lines, not a fixed height.
- Keyboard: text, capitalisation `sentences`, `textInputAction: done` closes the keyboard; Enter adds no line. Line breaks in pasted text become spaces. `autofillHints: [fullStreetAddress]`.
- Under the field (`space.1_5`): left — hint `address_hint` (`caption`, `text.secondary`, wraps; it is shown before the first character is typed and stays after) **or** the error in its place (alert icon + `labelSm`, `status.error`); right — counter `{n}/200` (`caption`), only from 180 characters; above 200 in `status.error`.
- Counted in Unicode code points after normalization (FB-11 rules 1–2). The input is **not** cut at 200: a longer pasted text stays, with the counter «211/200» and `err_address_long`, so nothing disappears silently.

| Error | Text | When it appears |
|---|---|---|
| 1–4 characters | `err_address_short` | after leaving the field; while typing «Saxla» is just disabled |
| more than 200 | `err_address_long` | at once |
| `://` or `www.` in any case, `@`, or a phone number: 9 or more digits with only spaces, hyphens, dashes or round brackets between them, e.g. «(050) 123-45-67» (D-166) | `err_address_link` | at once |
| invisible character; emoji are allowed, including U+200D between two emoji and the flags of England, Scotland and Wales (FB-11 rule 3) | `err_address_format` | at once |
| not a single letter or digit, e.g. «— ... —» | `err_address_format` | after leaving the field |

Priority when several apply: `err_address_format` → `err_address_link` → `err_address_long` → `err_address_short`. The app checks a simpler copy of the server rules; the server decides, and its `400` is shown by `code` (see «Save»). Differences accepted for release 1 (D-184, TECH-66): the app does not catch full-width characters, five combining marks in a row, U+034F, U+E0100–U+E01EF or an address of only U+13441 / U+13442. ⚠️ Assumption (needs confirmation): in the candidate-4 code the app is stricter than the server for «🙂‍↔️» and the three tag flags (`err_address_format` at once); see FB-11 rule 14. Ordinary numbers pass: «Nümunə küç. 12, mənzil 58, 4-cü mərtəbə». Any error: field border `status.error`, «Saxla» disabled. Only spaces = empty = no error (the address is removed).

### Visibility card «Hamı görsün»

One card, the whole card is the switch: `radius.lg`, padding `space.3` / `space.4`.
1. Row, gap `space.3`: plate 40 × 40 with an icon · title `address_public` (`labelLg`) · switch.
2. `space.2` under the row, **over the full width of the card**: caption (`bodySm`, wraps, never cut).

The same layout at every width. Next to the plate and the switch only about 170 px are left at 360 px: the AZ off caption still fits there in 3 lines (`profile_addr_360_row`), but the warning reads as a side note and the longer RU / EN texts get more lines. Under the row it takes 2 lines (`profile_addr_360`) for 8 px more height.

| | Off (`after_booking`, default) | On (`public`) | Disabled (address empty) |
|---|---|---|---|
| Card | `bg.surface`, `border.default` | `status.warningSubtle`, 1 pt `status.warning` | as Off |
| Icon | `calendar`, plate `bg.accentSubtle` / `text.accent` | `globe`, `status.warning` | `calendar` |
| Title | `text.primary` | `text.primary` | `text.tertiary` |
| Caption | `address_vis_after`, `text.secondary` | `address_vis_public`, `text.primary` | `address_vis_after`, `text.secondary` |
| Switch | off | on (`accent.fill`) | off, 50 % opacity, taps ignored |

- The warning colour is on purpose: «everyone sees it» must look different from «after a booking», also at a glance. It is a normal choice, not an error, so there is no dialog and no extra confirmation: «Saxla» is the confirmation.
- The caption stays readable while the card is disabled: the master learns who will see the address **before** typing it.
- Colour and caption change together with the switch; 200 ms, instant with reduced motion.
- An error in the address does not disable the switch (the field is not empty).
- **Clearing the address turns the switch off.** «Saxla» then sends `{"address": null, "addressVisibility": "after_booking"}`. Reason: a master who had a public salon address, cleared it and later types the home address would otherwise open it to everyone without touching the switch. If the server returns `address: null` with `public`, the screen shows the switch off and disabled, and the first saved address goes with `addressVisibility: after_booking` unless the master turns the switch on. (Confirmed by Nigar, 22.12.2026.)

- **Online booking switched off:** the server does not give the address to anyone, also with «Hamı görsün» on; the booking page shows only «not accepting bookings». The switch and its caption stay as they are, the choice is kept and works again when booking is switched on. The caption does not mention this: it describes the choice, a condition would make the warning longer and weaker, and showing less than promised is safe.

### Save

«Saxla» is enabled when every filled field is valid. `PATCH /v1/me/profile` with only the changed fields; nothing changed → the screen closes. While saving: spinner, fields and the card disabled. Success → back to where the master came from.
`400 VALIDATION_ERROR` with `details.fields[].field = address` → text under the field by `code`: `too_short` → `err_address_short`, `too_long` → `err_address_long`, `pattern` → `err_address_link`, `format` and any other code → `err_address_format`; the values stay, «Saxla» is disabled until the address is edited, the field is scrolled into view. No network / 5xx / any other error → snackbar (`err_network` or the API text), the values stay, «Saxla» enabled.

### States

| State | `state=` |
|---|---|
| Address empty, switch disabled | `default` |
| Address filled, off — everyone who books online sees it | `addr_after` |
| Address filled, on — everyone sees it | `addr_public` |
| Error: too short / too long (211/200) / link / phone number | `addr_short` / `addr_toolong` / `addr_link` / `addr_phone` |
| 360 px, off: caption under the row | `addr_360` |
| 360 px, rejected layout for comparison: caption inside the row | `addr_360_row` |
| Address of 200 characters, 3 visible lines, counter | `addr_200` |
| Server `400 {field: address, code: format}` | `addr_server` |
| No network | `addr_network` |
| Name error | `error` |

### Accessibility

- Switch: one node, role switch, label «Ünvanı hamı görsün» (`a11y_address_public`: «Hamı görsün» alone does not say what is seen), value on / off, hint = the current caption. When toggled, the new caption is announced once.
- The hint or the error is linked to the field; the error is a live region. Counter: announced when 180 and 200 are reached, not on every key.
- Targets: card ≥ 72 high, field ≥ 56. Contrast AA in both themes (prototype check 22.12.2026: 0 failures).
- 320 pt and text scale 1.3: the caption, the hint and the errors wrap, nothing is cut.

### Texts

All texts of the screen. The first group already exists in the app.

| Key | AZ | RU | EN |
|---|---|---|---|
| `profile_edit_title` | Profil | Профиль | Profile |
| `onb_name_label` | Ad və soyad | Имя и фамилия | Full name |
| `onb_name_placeholder` | Məs.: Aynur Məmmədova | Напр.: Айнур Мамедова | E.g.: Aynur Mammadova |
| `err_name_invalid` | Ad 2–60 hərfdən ibarət olmalıdır | Имя: от 2 до 60 букв | Name must be 2–60 letters |
| `err_name_reserved` | Bu ad istifadə edilə bilməz. Başqa ad yazın | Это имя нельзя использовать. Укажите другое | This name can't be used. Choose another one |
| `onb_phone_label` | Telefon nömrəniz | Ваш номер телефона | Your phone number |
| `onb_phone_hint` | Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək | Клиенты будут звонить на этот номер после записи | Clients will call this number after booking |
| `err_phone_incomplete` (text changed by TECH-107) | Nömrə tam deyil. Nümunə: 50 123-45-67 | Номер неполный. Пример: 50 123-45-67 | The number is incomplete. Example: 50 123-45-67 |
| `phone_format_hint` (TECH-107) | 9 rəqəm yazın. Nümunə: 50 123-45-67 | Введите 9 цифр. Пример: 50 123-45-67 | Enter 9 digits. Example: 50 123-45-67 |
| `err_phone_invalid` | Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin | Не удаётся сохранить этот номер. Проверьте и попробуйте снова | This number can't be saved. Check it and try again |
| `profile_sectors` | İxtisas | Специализация | Specialisation |
| `sector_manicure` | Manikür / Pedikür | Маникюр / Педикюр | Manicure / Pedicure |
| `sector_hair_cut` | Saç kəsmə / Düzəltmə | Стрижка / Укладка | Haircut / Styling |
| `sector_hair_color` | Saç boyama | Окрашивание волос | Hair coloring |
| `sector_eyelash` | Kirpik / Qaş | Ресницы / Брови | Eyelashes / Brows |
| `sector_cosmetology` | Kosmetologiya | Косметология | Cosmetology |
| `sector_massage` | Masaj / SPA | Массаж / СПА | Massage / SPA |
| `sector_makeup` | Makiyaj / Vizaj | Макияж / Визаж | Makeup / Visage |
| `sector_barber` | Bərbər | Барбер | Barber |
| `sector_tattoo` | Döymə / Piersinq | Тату / Пирсинг | Tattoo / Piercing |
| `sector_fitness` | Fitnes | Фитнес | Fitness |
| `sector_yoga` | Yoqa | Йога | Yoga |
| `sector_pilates` | Pilates | Пилатес | Pilates |
| `sector_other` | Digər | Другое | Other |
| `save` | Saxla | Сохранить | Save |
| `err_network` | İnternet bağlantısı yoxdur | Нет подключения к интернету | No internet connection |
| `address_label` (new) | Ünvan (istəyə görə) | Адрес (необязательно) | Address (optional) |
| `address_placeholder` (new) | Təbriz küç. 12, «Gənclik» m/st yanı | ул. Тебриз 12, у м. «Гянджлик» | 12 Tabriz St, near Ganjlik metro |
| `address_hint` (new) | Evdə işləyirsinizsə, yalnız nişangah yazın, dəqiq ünvanı müştəriyə özünüz göndərin | Если работаете дома, укажите только ориентир, а точный адрес отправьте клиенту сами | If you work from home, enter only a landmark and send the exact address to the client yourself |
| `address_public` (new) | Hamı görsün | Видно всем | Visible to everyone |
| `address_vis_after` (new) | Ünvanı online qeyd edən hər kəs görəcək. Adı və nömrəni yoxlamırıq | Адрес увидит каждый, кто запишется онлайн. Имя и номер мы не проверяем | Anyone who books online will see the address. We don't verify names or numbers |
| `address_vis_public` (new, D-170) | Ünvan qeyd səhifənizdə hamıya görünür. Axtarış sistemləri onu sonradan gizlətsəniz də bir müddət saxlaya bilər | Адрес виден всем на странице записи. Поисковики могут хранить его какое-то время и после того, как вы его скроете | The address is visible to everyone on your booking page. Search engines may keep it for a while even after you hide it |
| `err_address_short` (new) | Ünvan ən azı 5 simvol olmalıdır | Адрес — минимум 5 символов | Address must be at least 5 characters |
| `err_address_long` (new) | Ünvan ən çox 200 simvol ola bilər | Адрес — максимум 200 символов | Address can be at most 200 characters |
| `err_address_link` (new) | Ünvanda link, @ işarəsi və ya telefon nömrəsi ola bilməz | В адресе не может быть ссылки, знака @ или номера телефона | The address can't contain a link, @ or a phone number |
| `err_address_format` (new) | Ünvanı hərf və ya rəqəmlə yazın, görünməyən simvol olmasın | Напишите адрес буквами или цифрами, без невидимых символов | Write the address with letters or digits, without invisible characters |
| `a11y_address_public` (new, screen reader only) | Ünvanı hamı görsün | Адрес виден всем | Address visible to everyone |

## Delete account (D-46: one confirmation)

App bar «Hesabı sil». Danger plate, title, `delete_warning`, card listing what is deleted (red ✕ rows) + «Bərpa etmək mümkün olmayacaq.», password field «Təsdiq üçün şifrə», sticky `btn danger` «Hesabı həmişəlik sil» (`statusFill.error`, white 4.83:1) — disabled until a password is typed. No second dialog. States: empty · filled · wrong password (`err_invalid_credentials`) · locked (`err_login_locked`, field disabled) · deleting · done → Login with toast «Hesabınız silindi».

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `settings_app` / `settings_legal` / `settings_account` | Tətbiq / Hüquqi / Hesab | Приложение / Правовое / Аккаунт | App / Legal / Account |
| `settings_theme_system` | Sistem | Системная | System |
| `settings_booking_on` | Aktiv | Вкл. | On |
| `logout_body` | Bu telefondakı qeydlər və müştərilər silinəcək, serverdə qalacaq. | Записи и клиенты удалятся с этого телефона, на сервере останутся. | Appointments and clients are removed from this phone and stay on the server. |
| `profile_edit_title` | Profil | Профиль | Profile |
| `profile_sectors` | İxtisas | Специализация | Specialisation |
| `delete_title` | Hesab həmişəlik silinəcək | Аккаунт будет удалён навсегда | Your account will be deleted permanently |
| `delete_items` | Profil və iş qrafiki · Xidmətlər və qiymətlər · Bütün qeydlər və müştərilər · Online qeyd linki | Профиль и график · Услуги и цены · Все записи и клиенты · Ссылка онлайн-записи | Profile and schedule · Services and prices · All appointments and clients · Booking link |
| `delete_irreversible` | Bərpa etmək mümkün olmayacaq. | Восстановить будет нельзя. | This cannot be undone. |
| `delete_password` | Təsdiq üçün şifrə | Пароль для подтверждения | Password to confirm |
