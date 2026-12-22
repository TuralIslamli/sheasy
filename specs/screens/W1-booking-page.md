# W1 — Public booking page `sheasy.az/<slug>`

> **Решение D-53 (29.11.2026): реализуем вариант B** — `docs/design/prototypes/booking-page/variant-b.html` (3 шага, автопереход).

Status: draft, awaiting choice of variant (Nigar → Tural) · Author: Aleksandra · 29.11.2026
Task: UI-10 (Fidan) · Decisions: D-31, D-33, D-34, D-43, D-44, D-47, D-48, D-125
Updated 22.12.2026 by Sergei: the client name is required and may contain any visible characters; server-error mapping on submit (Tural's decisions 22.12.2026, FB-15, web PR #199); on this page a name with a link, @ or a phone number is rejected (D-140). See «Form validation and server errors».
**Source: prototype `docs/design/prototypes/booking-page/variant-b.html` (recommended), alternative `variant-a.html`.** Not in Figma.
This file is the screen spec that UI-10 calls `specs/web-pages/master-public-page.md`. That file is outside my write area. Nigar/Sergei should point it here or replace it.

## Variants

| | A — one page | B — 3 short steps, auto-advance (recommended) |
|---|---|---|
| Flow | Sections 1 Xidmət → 2 Vaxt → 3 Məlumatlarınız open one after another on one scroll. A completed section collapses to a summary row with «Dəyiş». Sticky panel: summary + CTA | Step 1 services, step 2 date + time, step 3 details. Tapping a service or a time moves to the next step. There are no «Next» buttons. «n/3» counter. Back arrow (and browser back) = previous step |
| Taps (happy path) | service 1 + time 1 + name + phone + consent 1 + submit 1 = 6 | same 6 |
| Strengths | Everything visible, nothing hidden | One decision per screen, big targets, keyboard never covers the slots, simpler error recovery (slot taken → back to step 2) |
| Weaknesses | Long page on 390 px; keyboard and sticky bar compete; scroll jumps when sections expand | One extra screen transition |

Recommendation: **B**. Fresha's online booking is also sequential: service → date and time → review → confirmation. B keeps the ≤ 30 s goal (D-34) with less scrolling. Browser history per step means the system back gesture works as expected.

## Layout (B)

Frame 390 × 844, mobile-first; desktop: same column, max width 480, centred. Browser chrome is drawn only for context.
- **Top bar** (min 56): wordmark «Sheasy» (Bricolage 800, 20 px, `text.accent`) — steps 2–3 replace it with back + avatar sm + master name; language switch AZ / RU / EN (3 × 44, selected = `accent.fill`).
- **Master block** (step 1): initials avatar lg (`bg.accentSubtle`), `displayName` (`titleXl`), sectors joined «·» (`bodyMd` secondary). No photo, reviews or map (D-34).
- **Step 1 «Xidmət seçin»**: one card per active service (min 64): name `titleSm`, «45 dəq · 30 ₼» `bodySm` secondary, chevron. Whole card = button.
- **Step 2 «Vaxt seçin»**: selected service card with «Dəyiş». Month label. Date strip: 48 × 64 tiles, 30 days, horizontal scroll, first tile «Bu gün». Disabled dates (no slots for any reason: days off, breaks, non-working, full) = `text.tertiary` + strike-through, no reason shown (D-43). Default selection = first date with slots. Day title «1 dekabr, çərşənbə axşamı» then time chips grid 4 columns (chip 44 high, `labelLg`). If the device time zone ≠ Asia/Baku: pill «Bakı vaxtı ilə» next to the title.
- **Step 3 «Məlumatlarınız»**: summary card (`surfaceRaised`): service · price, date · time · duration, «Dəyiş» → step 2. Fields «Adınız» (`autocomplete=name`) and «Telefon nömrəsi» with fixed «+994» prefix, mask `XX XXX-XX-XX`, `inputmode=tel`. Consent checkbox (not pre-ticked), text `consent` with link «Məxfilik siyasəti» (inline link, WCAG 2.5.8 exception). Turnstile slot 300 × 65 only when `captchaRequired=true`. Honeypot `website` off-screen (not drawn). Sticky CTA «Qeydiyyatı təsdiqlə» (56) above the browser bar.
- **Confirmation**: success circle 72 (`status.successSubtle` / `status.success`; green = success, D-26), «Qeydiyyatınız təsdiqləndi» (`titleXl`), «Sizi gözləyirik, {name}!». Details card: Usta, Xidmət, Tarix, Vaxt, Qiymət. Card «Ustanın nömrəsi» with the phone (`titleMd`) + «Zəng et» (`tel:` link styled as button) + hint `call_to_change`. No cancel or reschedule control anywhere (D-44).
- **Footer**: «Online qeyd: Sheasy» + «Məxfilik siyasəti» (44 high).

Variant A uses the same components: numbered section headers (28 px circle, `accent.fill` with ✓ when done), the service list with a radio indicator, and a sticky panel «Manikür · 1 dek, 12:00 · 30 ₼» + CTA.

## States (all in the prototype, `?state=`)

| State | What the client sees |
|---|---|
| services (default) | Step 1 |
| time | Step 2 with slots |
| slotsloading | 12 skeleton chips |
| dayempty | Card `no_slots_day` + button «Növbəti boş gün: {date}» (jumps to it) |
| horizon | All dates disabled + card `no_slots_horizon` + «Başqa xidmət seçin» (a shorter service may still fit); no reason |
| tz | Pill `baku_time` |
| slottaken | Toast `slot_taken` (top), grid refreshed without the taken time; B returns to step 2 |
| formempty / invalid / form | CTA «Qeydiyyatı təsdiqlə» is active only when the name (trimmed, 2–60 Unicode code points, any visible characters), the phone and the consent are valid. An inline error appears when the client leaves a field (or after a tap on the CTA): `err_name_required` (empty name), `err_name`, `err_phone`, `err_consent`; field and checkbox border `status.error`. Details: «Form validation and server errors» |
| fielderror (server) | `400 VALIDATION_ERROR` naming `clientName` / `clientPhone`, or `400 PHONE_NOT_ALLOWED`: error under that field, values kept, CTA disabled until the field is edited |
| checkfields | `400 VALIDATION_ERROR` naming no form field: banner `errors.check_fields`, values kept |
| unavailable on submit | `409 BOOKING_UNAVAILABLE` on submit: banner `errors.unavailable`, CTA disabled, no retry |
| submitting | CTA spinner, inputs disabled |
| captcha / captchafail | Turnstile slot; banner `captcha_failed`, form values kept |
| limit | Banner `limit_generic` (one text for every limit, D-48), CTA disabled |
| network | Banner `error_generic`, CTA label «Yenidən cəhd et» (same Idempotency-Key) |
| confirmed | Confirmation |
| unavailable | Master block + card `unavailable`, no form |
| notfound | HTTP 404 page: wordmark, `not_found` + hint (new text below) |

## Form validation and server errors (step 3)

Source: Tural's decisions 22.12.2026 (client name required; client names may contain any visible characters), D-139, D-140, D-141, FB-15, web PR #199 (branch `fix/AUD-01-booking-page`). The local checks are hints; the server decides (OpenAPI `CreatePublicBookingRequest`).

**Local checks**

| Field | Valid when | Error under the field |
|---|---|---|
| «Adınız» (required: `required`, `aria-required="true"`) | after trim, 2–60 Unicode code points (an emoji = 1 code point, `Array.from(name.trim()).length`); any visible characters: letters, digits, brackets, emoji | empty → `err_name_required`; otherwise → `err_name` |
| «Telefon nömrəsi» (required) | 9 digits after `+994`, mobile prefix (UI-10) | `err_phone` |
| Consent checkbox | ticked | `err_consent` |

1. The CTA «Qeydiyyatı təsdiqlə» is active only when all three are valid (and no server field error is pending, rule 4).
2. An error appears under a field when the client leaves it (blur) or after a tap on the CTA; not while the client types in a field for the first time. Errors are announced to screen readers (`role="alert"`, as built in PR #199).
3. Values are never cleared by an error.

**Name rule of this page (D-140).** The name reaches the master's push and the text of the WhatsApp reminder, so on this page the server also rejects a name with a link (`://` or `www.`, any case), with `@`, or with a phone number of 7 or more digits: `400 VALIDATION_ERROR {field: clientName, code: format}`. The check runs after NFKC (full-width «＠», «ｗｗｗ．» count). The exact digit check — digits in a row only, or also with spaces and hyphens between them — is decided when the code is merged (PR #200 has links and `@` so far). The page does not block these names locally: the CTA stays active and the server answer is shown under the field (rule 6). The master's app allows such names.

**Server answers to `POST /v1/public/masters/{slug}/bookings`**

| Answer | What the client sees | `Idempotency-Key` |
|---|---|---|
| `409 BOOKING_UNAVAILABLE` (the master switched booking off or is not ready) | Banner `errors.unavailable`; CTA disabled; no retry button | not used again |
| `400 VALIDATION_ERROR`, `details.fields[].field` contains `clientName` and/or `clientPhone` | Error under that field: `clientName` → `err_name_format` or `err_name` (rule 6), `clientPhone` → `err_phone`; values kept | new key for the next attempt |
| `400 VALIDATION_ERROR` without `clientName` / `clientPhone` in `details.fields` | Banner `errors.check_fields`; values kept | new key |
| `400 PHONE_NOT_ALLOWED` | Error under the phone field `err_phone` | new key |
| `409 SLOT_UNAVAILABLE`, `429 BOOKING_LIMIT_REACHED`, `400 CAPTCHA_INVALID`, network / 5xx | Unchanged: states `slottaken`, `limit`, `captchafail`, `network` (D-125 for an attempt without an answer) | as in D-125 |

4. A server field error (rows 2 and 4) keeps the CTA disabled until the client edits that field; editing removes the error.
5. `details.fields` is read as an array of `{field, code}`; anything else is treated as «no field» (row 3).
6. `clientName` with `code: format` → `err_name_format` when the page finds a link, `@` or a phone number in the entered name (the same check after NFKC; PR #199 `hasContactInName` currently counts 7 or more digits in a row); any other `format` (an invisible character, stacked combining marks), `too_short`, `too_long` → `err_name`.

## Theme

UI-10: web is light in R1. The prototype has both themes from the same tokens. Recommendation: light by default, dark only through `prefers-color-scheme: dark`, with no toggle on the page. Cost: low (tokens exist). Risk: none for contrast (both checked). Nigar decides; it is not a product question.

## Texts

All keys from UI-10 «Localization». New texts proposed here:

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `step_details` | Məlumatlarınız | Ваши данные | Your details |
| `change` | Dəyiş | Изменить | Change |
| `today_short` | Bu gün | Сегодня | Today |
| `next_free_day` | Növbəti boş gün: {date} | Ближайший свободный день: {date} | Next free day: {date} |
| `choose_other_service` | Başqa xidmət seçin | Выберите другую услугу | Choose another service |
| `retry` | Yenidən cəhd et | Повторить | Try again |
| `confirmed_sub` | Sizi gözləyirik, {name}! | Ждём вас, {name}! | See you soon, {name}! |
| `conf_master` / `conf_service` / `conf_date` / `conf_time` / `conf_price` | Usta / Xidmət / Tarix / Vaxt / Qiymət | Мастер / Услуга / Дата / Время / Цена | Master / Service / Date / Time / Price |
| `master_phone` | Ustanın nömrəsi | Номер мастера | Master's number |
| `call` | Zəng et | Позвонить | Call |
| `not_found_hint` | Linki yoxlayın və ya ustadan yenisini istəyin | Проверьте ссылку или попросите у мастера новую | Check the link or ask the master for a new one |
| `powered_by` | Online qeyd: Sheasy | Онлайн-запись: Sheasy | Online booking: Sheasy |
| `err_name_required` (`form.err_name_required`, PR #199) | Adınızı yazın | Введите имя | Enter your name |
| `err_name_format` (`form.err_name_format`, PR #199; PO text, PR #199 has «@ işarəsi» / «знака @» — FB-15 question 4) | Adda link, @ və ya telefon nömrəsi olmamalıdır | В имени не должно быть ссылки, @ или номера телефона | The name can't contain a link, @ or a phone number |
| `errors.check_fields` (PR #199) | Məlumatları yoxlayın və yenidən göndərin | Проверьте данные и отправьте снова | Check your details and send again |

## Accessibility

Checked in headless Chromium (light + dark): touch targets ≥ 44 and text contrast AA, 0 failures. The date strip and time grid are `listbox`/`option` with `aria-selected`. Disabled dates carry the label «…, boş vaxt yoxdur». Focus moves to the step title after auto-advance (to implement). Errors are announced via `aria-live`. Lighthouse targets are in UI-10.

## 💡 Suggestions (not in UI-10, for Tural via Nigar)

1. «Təqvimə əlavə et» (.ics download) on the confirmation. Low cost, no server change. Fewer no-shows.
2. Group time chips by «Səhər / Günorta / Axşam» when a day has > 12 slots.
