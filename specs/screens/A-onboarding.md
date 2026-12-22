# A — Onboarding: Sector, «Adınız» (name + phone), «İş saatları», Welcome

Status: for approval (Nigar) · Author: Aleksandra · 04.12.2026 (§10 items 1–3 closed by Sergei 22.12.2026, DOC-03) · Task: UI-22 (MOB-05) · Decisions: D-20 (onboarding steps), D-56 (sign-in without password, contact phone not verified), D-88 (calm style of A2-sign-in), D-91 (onboarding in the A2-sign-in style, 3-dot progress, phone on the name step, Sector added), D-26 (gradient only for the brand), D-21 (light + dark)
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=sector|onbname|onbhours|welcome`** (all states, light / dark). Not in Figma. The old Figma registration frames (gradient header, 6 dots) are obsolete for these screens.
One variant: these screens already exist and are being changed (D-19, D-91).

Behaviour and API: `specs/tasks/R1/UI-22-mobile-onboarding-name-hours.md`, `specs/release-1.md` §6.1, §6.6. This spec defines the layout, components, states and texts.

## 1. Flow

```
(account created — UI-21: email code, Google or Apple)
  → Sector (1/3) → «Adınız» name + phone (2/3) → «İş saatları» (3/3) → Welcome → Home
```

- Every step has «Keç» (skip). Skip saves nothing for that step and goes to the next step.
- If the app is killed before Welcome, the next start opens Sector (`onboardingCompletedAt == null`); steps are not pre-filled from earlier saves except the name / phone already stored in the profile.
- The email and code screens are not part of the progress: the progress is the same 3 steps for every sign-in method (D-91). This replaces the «5 dots for email / 3 dots for Google and Apple» of UI-22 (Sergei to update the task).

## 2. Shell (shared by Sector, Name, Hours)

Same calm style as `specs/screens/A2-sign-in.md` (D-88): no gradient header, screen background `bg.screen`. The brand gradient is used only for the app icon on Welcome (D-26).

Top → bottom:
1. Status bar.
2. **Bar** 56 pt: Back (44 × 44 icon button, `text.primary`, label «Geri») on the left; **progress** centred; a 44 pt spacer on the right. Sector has no Back (the account already exists; Android system back on Sector closes the app). Name → Back to Sector, Hours → Back to Name; Back keeps the values entered on the screen it leaves.
3. `space.4`: title `titleXl` `text.primary`.
4. `space.2`: subtitle `bodyMd` `text.secondary`, max 3 lines.
5. `space.6`: content (scrolls under the bottom bar).
6. **Bottom bar**: `bg.screen`, 1 pt top border `border.default`, padding `space.3` / `space.screenX` / safe area (34 pt on iOS). Primary button 56 full width; under it, `space.1`, ghost button «Keç» 44 high full width, `text.secondary`. When the keyboard is open the bar sits on the keyboard.

**Progress `StepIndicator` (3 steps):** dots 8 × 8, gap `space.1_5` (6). Done = `accent.fill`; current = pill 24 × 8 `accent.fill`; upcoming = `border.strong`. Semantics: one node «Addım {n} / 3» (`a11y_step`), not 3 separate dots. Animation of the current pill: 200 ms width change; none with reduced motion.

Tokens used across the screens: `bg.screen`, `bg.surface`, `bg.surfaceRaised`, `bg.accentSubtle`, `border.default`, `border.strong`, `border.focus`, `text.primary`, `text.secondary`, `text.tertiary`, `text.onAccent`, `accent.fill`, `status.error`, `status.success`, `status.infoSubtle`; type `titleXl`, `titleSm`, `labelLg`, `bodyMd`, `bodySm`, `labelSm`, `caption`; sizes `size.buttonHeight` 56, `size.touchTargetMin` 44, `size.icon.md`, `size.icon.sm`, `size.borderWidth`; radius `radius.lg` (fields, tiles, buttons), `radius.full` (chips, dots).

## 3. Sector (step 1/3)

Source for the list: `Step4SectorScreen` in the current code (10 sectors, multi-select); codes from `specs/release-1.md` §6.1 rule 3.

**Layout:** title `onb_sector_title`, subtitle `onb_sector_hint`. Grid 2 columns, gap `space.2` (8), 10 **sector tiles** in this order:

| Code | Key | AZ | RU | EN |
|---|---|---|---|---|
| `manicure` | `sector_manicure` | Manikür / Pedikür | Маникюр / Педикюр | Manicure / Pedicure |
| `hair_cut` | `sector_hair_cut` | Saç kəsmə / Düzəltmə | Стрижка / Укладка | Haircut / Styling |
| `hair_color` | `sector_hair_color` | Saç boyama | Окрашивание волос | Hair coloring |
| `eyelash` | `sector_eyelash` | Kirpik / Qaş | Ресницы / Брови | Eyelashes / Brows |
| `cosmetology` | `sector_cosmetology` | Kosmetologiya | Косметология | Cosmetology |
| `massage` | `sector_massage` | Masaj / SPA | Массаж / СПА | Massage / SPA |
| `makeup` | `sector_makeup` | Makiyaj / Vizaj | Макияж / Визаж | Makeup / Visage |
| `barber` | `sector_barber` | Bərbər | Барбер | Barber |
| `tattoo` | `sector_tattoo` | Döymə / Piersinq | Тату / Пирсинг | Tattoo / Piercing |
| `other` | `sector_other` | Digər | Другое | Other |

**Sector tile** (`SectorTile`): min height 56, `radius.lg`, padding 8 / 12, `bg.surface`, 1 pt `border.strong`; label `labelLg` `text.primary`, up to 2 lines (AZ «Saç kəsmə / Düzəltmə» wraps), left-aligned; on the right a 22 pt round check: empty circle 2 pt `border.strong` → selected: filled `accent.fill` with a white check. Selected tile: `bg.accentSubtle`, border `border.focus` + 1 pt ring. Selection is not shown by colour only (check mark). Semantics: toggle button, `selected` state. The emoji of the current code are removed (system emoji differ between iOS and Android and do not follow the brand).

**Buttons:** «Saxla və davam et» → `PATCH /v1/me/profile {sectors}` → Name; «Keç» → Name, nothing sent.

| State | What changes | `state=` |
|---|---|---|
| Nothing selected (default) | Primary disabled; «Keç» enabled | `none` |
| 1–10 selected | Primary enabled | `some` |
| Saving | Primary spinner; tiles disabled; Back hidden (none on this step) | `saving` |
| Save error (network / 5xx) | Tiles keep the selection; snackbar `err_network` or `err_generic` with «Yenidən cəhd et»; primary enabled | — (pattern) |

Assumption: with 0 selected the primary is disabled (UI-22 does not say); the master uses «Keç».

## 4. «Adınız» — name + contact phone (step 2/3)

**Layout:** title `onb_name_title` «Adınız», subtitle `onb_name_sub`. Two fields, gap `space.5` (20):

1. **Name** — label `onb_name_label` (`labelSm`, upper-case, `text.secondary`), input 56, placeholder `onb_name_placeholder`, help `onb_name_hint`. Keyboard text, capitalisation `words`, `autofillHints: [AutofillHints.name]`, `textInputAction: next`. Local rule: 2–60 characters, letters / space / `-'.` (UI-22). The field **may come pre-filled** (name from the sign-in provider — implemented in the social sign-in PR after AUTH-02, D-89 / D-91); in that case the value is shown and nothing is sent until «Davam et».
2. **Contact phone** — label `onb_phone_label`, input 56 with a **fixed prefix** `+994` (`text.primary`, separated by a 1 pt `border.strong` divider; not editable, not deletable), the editable part has mask `XX XXX-XX-XX` (e.g. `50 123-45-67`), placeholder `50 123-45-67` in `text.secondary`; help `onb_phone_hint`. Keyboard `TextInputType.phone` (digits only accepted), `autofillHints: [AutofillHints.telephoneNumberNational]`, `textInputAction: done`. Paste: strip everything except digits; a leading `994` or `0` is removed; more than 9 digits → keep the first 9. Any operator / city code is accepted (landlines allowed, release-1 §6.1 rule 2); not verified (D-56).

**Buttons:** «Davam et» → `PATCH /v1/me/profile {displayName, contactPhone}` with only the non-empty fields (`contactPhone` = `+994` + 9 digits) → Hours. «Keç» → Hours, nothing sent.
«Davam et» is enabled when at least one field is filled and every filled field passes its local rule. Both empty → disabled («Keç» is the way).

### States

| State | Name field | Phone field | «Davam et» | `state=` |
|---|---|---|---|---|
| Empty | placeholder | placeholder | disabled | `empty` |
| Name pre-filled (provider) | value, focus at the end | empty | enabled | `prefilled` |
| Name invalid (on blur or on «Davam et») | error border `status.error` + 1 pt ring; `err_name_invalid` under it (icon + text, replaces the help) | — | disabled | `name_error` |
| Phone typing, < 9 digits (e.g. 8: `50 123-45`) | — | focus border `border.focus`; help stays; **no error while typing** | disabled | `phone_typing` |
| Phone incomplete after blur / on «Davam et» | — | error border; `err_phone_incomplete` replaces the help | disabled | `phone_incomplete` |
| Phone complete (9 digits) | — | success border `status.success` + check icon at the end (`size.icon.md`, `status.success`) | enabled | `filled` |
| Server `400 VALIDATION_ERROR` on a field | message under that field: name → `err_name_invalid`; phone → `err_phone_invalid` | | disabled until the field is edited | `phone_server` |
| Saving | read-only, value stays `text.primary` | read-only | spinner | `saving` |
| Network / 5xx | values kept; snackbar `err_network` / `err_generic` with «Yenidən cəhd et» | | enabled | — (pattern) |

Errors are text + icon + colour; the error text is announced (live region) once when it appears. Editing a field clears its error.

## 5. «İş saatları» — `WorkHoursPicker` (step 3/3, reused in M-schedule UI-24)

**Layout:** title `onb_hours_title`, subtitle `onb_hours_hint`.
- «İş günləri» (`onb_days_label`): 7 toggle chips 44 × 44 «Be Ça Çə Ca Cü Şə Ba», spread over the width, `radius.full`; selected = `accent.fill` + `text.onAccent`, not selected = `bg.surface` + 1 pt `border.strong`; default Be–Şə selected; semantics toggle with the full weekday name as label (`Bazar ertəsi` …).
- «Saatlar» (`onb_hours_label`): two select fields «Başlama» / «Bitmə», 56 high, flex 1, dash between; caption label `caption` + value `titleSm`; default 10:00 – 19:00. Tap → time wheel (15-minute step, 00–23 h) under the fields; the active field has `border.focus`.
- Info banner `onb_hours_later` (`status.infoSubtle`, info icon) — breaks and days off are set later in Ayarlar → İş qrafiki.

**Buttons:** «Saxla» → `PUT /v1/me/working-hours` (selected weekdays only, UI-22 rule 3) → Welcome. «Keç» → Welcome, nothing sent.

| State | What changes | `state=` |
|---|---|---|
| Default (Be–Şə, 10:00–19:00) | «Saxla» enabled | `default` |
| Wheel open | Wheel under the hour fields; active field focused | `picker` |
| Start ≥ end | «Bitmə» error border; `err_hours_order` under the fields; «Saxla» disabled | `order` |
| No day selected | `err_no_days` under the chips; «Saxla» disabled | `none` |
| Saving | «Saxla» spinner; chips and fields disabled | `saving` |

Assumption (kept from the previous version): with no day selected «Saxla» is disabled; «Keç» stays available.

## 6. Welcome

No bar, no progress, no Back (system back → Home after completion is sent).
Centred block: **app icon Two Anchors 88 × 88** (gradient version — the only gradient on these screens, D-26 / D-91; replaces the earlier gradient tile with sparkles), `space.6`, title `welcome_named` «Xoş gəlmisiniz, {firstName}!» or `welcome_no_name` «Xoş gəlmisiniz!» (`titleXl`, centred), `space.2`, `welcome_body` (`bodyMd` `text.secondary`, max width 300). Bottom: primary «Başlayaq» → `PATCH /v1/me/profile {onboardingCompleted: true}` once → Home.
`{firstName}` = first word of `displayName` (UI-22 rule 5).

| State | `state=` |
|---|---|
| With name | `named` |
| Without name | `noname` |
| Sending `onboardingCompleted` (button spinner; a second tap does nothing) | `saving` |

The confetti of the current code may stay (one burst, ≤ 1.5 s, no loop); with reduced motion it does not play.

## 7. Texts

Existing keys used: `skip` «Keç», `retry` «Yenidən cəhd et», `err_network`, `err_hours_order`, `welcome_no_name`, `onb_name_title`, `onb_name_hint`, `onb_hours_title`, `onb_hours_hint`, `onb_phone_label`, `onb_phone_hint`, `sector_*` (§3) — AZ / RU / EN as in UI-22 / release-1 §9 / the `.arb` files.

All keys of these screens (new ones marked):

| Key | AZ | RU | EN |
|---|---|---|---|
| `a11y_step` (new) | Addım {n} / {total} | Шаг {n} из {total} | Step {n} of {total} |
| `onb_sector_title` (new; replaces `reg_title_step4`) | İxtisasınız nədir? | Ваша специализация? | Your specialization? |
| `onb_sector_hint` (new; replaces `reg_subtitle_step4`, `reg_subtitle_step4_badge`) | İşlədiyiniz sahələri seçin. Online qeyd səhifənizdə göstəriləcək | Выберите сферы, в которых работаете. Они будут на странице онлайн-записи | Choose the areas you work in. They will appear on your booking page |
| `onb_sector_save` (new; replaces `complete_registration_btn`) | Saxla və davam et | Сохранить и продолжить | Save and continue |
| `skip` | Keç | Пропустить | Skip |
| `onb_name_title` | Adınız | Ваше имя | Your name |
| `onb_name_sub` (new) | Online qeyd səhifənizdə və salamlamada göstərilir | Показывается на странице онлайн-записи и в приветствии | Shown on your booking page and in the greeting |
| `onb_name_label` (new) | Ad və soyad | Имя и фамилия | Full name |
| `onb_name_placeholder` (new) | Məs.: Aynur Məmmədova | Напр.: Айнур Мамедова | E.g.: Aynur Mammadova |
| `onb_name_hint` | Müştərilər sizi bu adla görəcək | Клиенты увидят вас под этим именем | Clients will see you by this name |
| `err_name_invalid` (new) | Ad 2–60 hərfdən ibarət olmalıdır | Имя: от 2 до 60 букв | Name must be 2–60 letters |
| `onb_phone_label` | Telefon nömrəniz | Ваш номер телефона | Your phone number |
| `onb_phone_hint` | Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək | Клиенты будут звонить на этот номер после записи | Clients will call this number after booking |
| `err_phone_incomplete` (new) | Nömrə 9 rəqəmdən ibarət olmalıdır | Номер должен состоять из 9 цифр | The number must have 9 digits |
| `err_phone_invalid` (new) | Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin | Не удаётся сохранить этот номер. Проверьте и попробуйте снова | This number can't be saved. Check it and try again |
| `onb_continue` (new) | Davam et | Продолжить | Continue |
| `onb_hours_title` | İş saatları | Рабочие часы | Working hours |
| `onb_hours_hint` | Müştərilər yalnız bu saatlarda online qeyd edə biləcək | Клиенты смогут записаться онлайн только в эти часы | Clients can book online only during these hours |
| `onb_days_label` (new) | İş günləri | Рабочие дни | Working days |
| `onb_hours_label` (new) | Saatlar | Часы | Hours |
| `onb_hours_start` / `onb_hours_end` (new) | Başlama / Bitmə | Начало / Конец | Start / End |
| `err_no_days` (new) | Ən azı 1 iş günü seçin | Выберите хотя бы 1 рабочий день | Choose at least 1 working day |
| `err_hours_order` | Başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало должно быть раньше окончания | Start must be before end |
| `onb_hours_later` (new) | Fasilələri və istirahət günlərini sonra Ayarlar → İş qrafiki bölməsində əlavə edə bilərsiniz. | Перерывы и выходные можно добавить позже: Настройки → График работы. | You can add breaks and days off later in Settings → Work schedule. |
| `onb_hours_save` (new) | Saxla | Сохранить | Save |
| `welcome_named` (new) | Xoş gəlmisiniz, {firstName}! | Добро пожаловать, {firstName}! | Welcome, {firstName}! |
| `welcome_no_name` | Xoş gəlmisiniz! | Добро пожаловать! | Welcome! |
| `welcome_body` (new) | Hesabınız hazırdır. Xidmətlərinizi əlavə edin və online qeyd linkinizi müştərilərlə paylaşın. | Аккаунт готов. Добавьте услуги и поделитесь ссылкой онлайн-записи с клиентами. | Your account is ready. Add your services and share your booking link with clients. |
| `welcome_cta` (new) | Başlayaq | Начнём | Let's start |

Weekday short / full names: existing AZ formatters (`Be Ça Çə Ca Cü Şə Ba`, `Bazar ertəsi` …); RU `Пн Вт Ср Чт Пт Сб Вс`, EN `Mon Tue Wed Thu Fri Sat Sun`.
Keys to drop from `.arb` with this change (Yuri, with UI-22): `reg_title_step4`, `reg_subtitle_step4`, `reg_subtitle_step4_badge`, `complete_registration_btn`, `skip_btn` («Keç →» — the arrow is removed; use `skip`).
Length: the longest AZ strings (`onb_sector_hint`, `onb_hours_later`, `err_phone_invalid`) wrap to 2–3 lines at 320 pt with text scale 1.3; tiles wrap labels to 2 lines and grow; nothing is truncated.

## 8. Light / dark, platforms

All colours from tokens in both themes (prototype `theme=dark|light`). iOS and Android use the same layout; Android system back follows §2; the numeric keyboard on Android is `phone` (shows `+`, ignored by the input filter).

## 9. Accessibility

- WCAG AA in both themes; targets ≥ 44 (chips 44 × 44, tiles ≥ 56, «Keç» 44). Check: `python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/mobile-r1/index.html` — 04.12.2026: 200 views (whole mobile-r1 prototype, all states × 2 themes), 0 console errors, 0 touch-target failures, 0 contrast failures.
- Progress is one semantics node «Addım 2 / 3». The `+994` prefix is read together with the field label («Telefon nömrəniz, +994»). Selected tiles and chips expose `selected`.
- Reduced motion: no pill animation, no confetti.

## 10. Open questions

1. ~~UI-22 5 dots for the email flow~~ — **closed** 22.12.2026: UI-22 updated to 3 dots for every method (D-91).
2. `err_phone_not_allowed` in release-1 §9 («Yalnız Azərbaycan mobil nömrələri qəbul edilir») conflicts with the contact-phone rule «landlines allowed» (§6.1 rule 2) if it were used here. This screen does not use it (uses `err_phone_incomplete` / `err_phone_invalid`). **Closed** 22.12.2026: `err_phone_not_allowed` is only for client phones (`PHONE_NOT_ALLOWED` exists only on the online booking `clientPhone`, OpenAPI 0.4.0+); release-1 §9 key notes and UI-22 rule 6 say so.
3. ~~New keys in release-1 §9 and UI-22~~ — **closed** 22.12.2026: added (DOC-03).
