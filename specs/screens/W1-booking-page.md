# W1 — Public booking page `sheasy.az/<slug>`

> **Решение D-53 (29.11.2026): реализуем вариант B** — `docs/design/prototypes/booking-page/variant-b.html` (3 шага, автопереход).

Status: draft, awaiting choice of variant (Nigar → Tural) · Author: Aleksandra · 29.11.2026
Task: UI-10 (Fidan) · Decisions: D-31, D-33, D-34, D-43, D-44, D-47, D-48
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
- **Step 1 «Xidmət seçin»**: one card per service from `PublicMaster.services` (active and shown online, D-107) (min 64): name `titleSm`, «45 dəq · 30 ₼» `bodySm` secondary, chevron. Whole card = button.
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
| formempty / invalid / form | CTA disabled until valid; inline errors `err_name`, `err_phone`, `err_consent`; checkbox border `status.error` |
| submitting | CTA spinner, inputs disabled |
| captcha / captchafail | Turnstile slot; banner `captcha_failed`, form values kept |
| limit | Banner `limit_generic` (one text for every limit, D-48), CTA disabled |
| network | Banner `error_generic`, CTA label «Yenidən cəhd et» (same Idempotency-Key) |
| confirmed | Confirmation |
| unavailable | Master block + card `unavailable`, no form |
| notfound | HTTP 404 page: wordmark, `not_found` + hint (new text below) |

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

## Accessibility

Checked in headless Chromium (light + dark): touch targets ≥ 44 and text contrast AA, 0 failures. The date strip and time grid are `listbox`/`option` with `aria-selected`. Disabled dates carry the label «…, boş vaxt yoxdur». Focus moves to the step title after auto-advance (to implement). Errors are announced via `aria-live`. Lighthouse targets are in UI-10.

## 💡 Suggestions (not in UI-10, for Tural via Nigar)

1. «Təqvimə əlavə et» (.ics download) on the confirmation. Low cost, no server change. Fewer no-shows.
2. Group time chips by «Səhər / Günorta / Axşam» when a day has > 12 slots.
