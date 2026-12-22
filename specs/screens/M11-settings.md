# M11 — Settings, profile edit, account deletion

> **Update needed (D-56, 2026-11-29; the contact phone is already in «Profile» below):** a new «E-poçt» row (email, Apple relay note, sign-in methods, change email); account deletion is confirmed by a 6-digit code sent to the email instead of a password (`delete_password` is obsolete). Rules and texts: task UI-30, `specs/release-1.md` §6.15, §6.20. Aleksandra updates the prototype.

> **Update needed (security review F-01, F-06, F-07, 2026-11-29):** (1) Account group gets «Bütün cihazlardan çıx» between «Çıxış» and «Hesabı sil», with a confirmation dialog (`logout_all_confirm` / `logout_all_body`); (2) email change has three steps — new address → code from the **current** address (with the hint `email_change_no_access` + support link) → code from the new address; (3) on iOS for Apple users the delete screen offers «Apple ilə təsdiqlə» (primary) and «Kodu e-poçta göndər» (secondary). Rules and texts: UI-30, `specs/release-1.md` §6.4 rule 8, §6.15 rule 1a, §6.20, §9.

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, «Profile» rewritten 22.12.2026 (FB-11) · Tasks: UI-30, FB-11 · Decisions: D-25, D-41, D-46, D-48, D-137, D-138
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=settings|profile|delete`.** Not in Figma. UI-30 mentions `prototypes/settings/`; it lives in `mobile-r1/`.

## Settings (5th tab «Ayarlar»)

Title `titleXl`. Profile card (avatar lg, name, sectors, phone, chevron → Profile). Groups with caps labels: **Biznes** (Xidmətlər «5», İş qrafiki «Be–Şə», Online qeyd «Aktiv»), **Tətbiq** (Dil «Azərbaycanca» → sheet with 3 languages, Tema «Sistem»), **Hüquqi** (İstifadə şərtləri, Məxfilik siyasəti — in-app browser), **Hesab** (Çıxış → dialog; «Hesabı sil» in `status.error`, danger plate). Footer: version. No «Pro üzvlük» (D-25).
Logout dialog body tells what happens on this phone (new text).

## Profile («Ayarlar → Profil»)

**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=profile`** (all states, light / dark); screenshots `docs/design/prototypes/mobile-r1/screenshots/profile_<state>[_light].png`. Not in Figma. Address behaviour: `specs/tasks/FB-11-master-address.md`. Decisions: D-137 (address before release 1, optional), D-138 (by default only a client who booked sees it). Code: `apps/mobile/lib/features/profile/presentation/profile_edit_screen.dart`.

**The main risk of this screen:** a master who works at home must not open the address to everyone by accident. So who sees the address is said by four things at once: text, icon, card colour and switch; it stands right under the address; nothing is sent before «Saxla».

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

- Label `address_label` (`labelSm`, upper-case, `text.secondary`). The placeholder is empty: the example is in the hint and stays visible while typing.
- Field: same style as the other fields (`radius.lg`, `bg.surfaceRaised`, 1 pt `border.strong`), `bodyMd`, padding `space.4`. Height grows with the text from 1 line (56) to 3 lines, then the text scrolls inside. Text scale is respected: always 1–3 full lines, not a fixed height.
- Keyboard: text, capitalisation `sentences`, `textInputAction: done` closes the keyboard; Enter adds no line. Line breaks in pasted text become spaces. `autofillHints: [fullStreetAddress]`.
- Under the field (`space.1_5`): left — hint `address_hint` (`caption`, `text.secondary`, wraps) **or** the error in its place (alert icon + `labelSm`, `status.error`); right — counter `{n}/200` (`caption`), only from 180 characters; above 200 in `status.error`.
- Counted in Unicode code points after normalization (FB-11 rules 1–2). The input is **not** cut at 200: a longer pasted text stays, with the counter «211/200» and `err_address_long`, so nothing disappears silently.

| Error | Text | When it appears |
|---|---|---|
| 1–4 characters | `err_address_short` | after leaving the field; while typing «Saxla» is just disabled |
| more than 200 | `err_address_long` | at once |
| `://` or `www.` in any case | `err_address_link` | at once |
| invisible character | `err_address_format` | at once |

Priority when several apply: `err_address_format` → `err_address_link` → `err_address_long` → `err_address_short`. Any error: field border `status.error`, «Saxla» disabled. Only spaces = empty = no error (the address is removed).

### Visibility card «Hamı görsün»

One card, the whole card is the switch: `radius.lg`, padding `space.4`, gap `space.3`; plate 40 × 40 with an icon · title `address_public` (`labelLg`) and caption (`bodySm`, wraps) · switch.

| | Off (`after_booking`, default) | On (`public`) | Disabled (address empty) |
|---|---|---|---|
| Card | `bg.surface`, `border.default` | `status.warningSubtle`, 1 pt `status.warning` | as Off |
| Icon | `lock`, plate `bg.accentSubtle` / `text.accent` | `globe`, `status.warning` | `lock` |
| Title | `text.primary` | `text.primary` | `text.tertiary` |
| Caption | `address_vis_after`, `text.secondary` | `address_vis_public`, `text.primary` | `address_vis_after`, `text.secondary` |
| Switch | off | on (`accent.fill`) | off, 50 % opacity, taps ignored |

- The warning colour is on purpose: «everyone sees it» must look different from «only my client», also at a glance. It is a normal choice, not an error, so there is no dialog and no extra confirmation: «Saxla» is the confirmation.
- The caption stays readable while the card is disabled: the master learns who will see the address **before** typing it.
- Colour and caption change together with the switch; 200 ms, instant with reduced motion.
- An error in the address does not disable the switch (the field is not empty).
- **Clearing the address turns the switch off.** «Saxla» then sends `{"address": null, "addressVisibility": "after_booking"}`. Reason: a master who had a public salon address, cleared it and later types the home address would otherwise open it to everyone without touching the switch. If the server returns `address: null` with `public`, the screen shows the switch off and disabled, and the first saved address goes with `addressVisibility: after_booking` unless the master turns the switch on. (Addition to FB-11 — to be confirmed by Nigar.)

### Save

«Saxla» is enabled when every filled field is valid. `PATCH /v1/me/profile` with only the changed fields; nothing changed → the screen closes. While saving: spinner, fields and the card disabled. Success → back to where the master came from.
`400 VALIDATION_ERROR` with `details.fields[].field = address` → text under the field by `code`: `too_short` → `err_address_short`, `too_long` → `err_address_long`, `pattern` → `err_address_link`, `format` and any other code → `err_address_format`; the values stay, «Saxla» is disabled until the address is edited, the field is scrolled into view. No network / 5xx / any other error → snackbar (`err_network` or the API text), the values stay, «Saxla» enabled.

### States

| State | `state=` |
|---|---|
| Address empty, switch disabled | `default` |
| Address filled, off — only a client who booked sees it | `addr_after` |
| Address filled, on — everyone sees it | `addr_public` |
| Error: too short / too long (211/200) / link | `addr_short` / `addr_toolong` / `addr_link` |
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
