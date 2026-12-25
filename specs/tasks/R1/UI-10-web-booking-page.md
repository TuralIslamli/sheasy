## 🎫 TASK: [UI-10] Web: public booking page `{WEB_DOMAIN}/<slug>` (`sheasy.az/<slug>`)

> **Решение D-53 (29.11.2026): реализуем вариант B** — `docs/design/prototypes/booking-page/variant-b.html` (3 шага, автопереход).

Owner: **Fidan** (web-engineer) · Complexity: **L** · Security review: **Leyla** (form, consent, device id, headers, Turnstile, internal key) · Updated 2026-11-29 (D-43, D-44, D-47, D-48)

> **Status 23.12.2026 (DOC-04):** implemented. The current screen spec is `specs/screens/W1-booking-page.md`; it covers the later changes: «Davam et» instead of the automatic step change (D-108, replaces the «switch by themselves» part of D-53), language switch (TECH-39, D-118, D-177), client name rule (D-139, D-140, D-141, D-154, D-155), master address (FB-11), `BOOKING_REJECTED` (D-176). Lines of this task updated in DOC-04: «Error», `BookingForm`, rule 4, Localization `limit_generic` and `rejected`, the honeypot and happy-path criteria, notes F-1 and F-5. Where this task and W1 still differ, W1 and the decisions apply.
>
> **Updated 23.12.2026 (TECH-136):** texts, day without free time, day ribbon, client number on the confirmation, capital letters in the link, language switch while sending, policy in a new tab. Rules and criteria: `specs/tasks/R1/TECH-136-booking-page-audit2.md`.

### Context
The client opens the master's link `https://sheasy.az/<slug>` from WhatsApp/Instagram on a phone and must book in ≤ 30 seconds (D-34): pick a service, a time, enter name + phone, done. No showcase, reviews, or extra content in R1 (D-34). Booking is auto-confirmed (D-31), no OTP (D-33). The client never cancels or reschedules on the page — they call the master (D-44).

### Figma reference
Not drawn. Source of visual truth: HTML prototype by Aleksandra in `docs/design/prototypes/booking-page/` + screen spec `specs/screens/W1-booking-page.md` (to be updated by Aleksandra). node ID = <TO_FILL_FROM_FIGMA_MCP> (n/a unless drawn later). Implementation does not start before the prototype is approved (D-19).

### Screen states
- **Default**: header (master `displayName`, sector chips), list of services (name, «45 dəq · 30 ₼»).
- **Service selected**: date strip for the next 30 days (7 visible, swipe), dates without slots disabled (days off, breaks, non-working days and full days look the same — no reason shown, D-43); time chips grid for selected date.
- **Form**: name, phone (`+994` prefix fixed, mask `XX XXX-XX-XX`), consent checkbox (not pre-ticked; text says data goes to the master and is stored by Sheasy in the EU), Turnstile widget only when `captchaRequired=true`, button «Qeydiyyatı təsdiqlə».
- **Submitting**: button spinner, inputs and the language switch disabled.
- **Confirmed**: «Qeydiyyatınız təsdiqləndi», service, date, time, price, master name, the client's own number as it was sent («Nömrəniz», `+994 XX XXX-XX-XX`; page memory only), master phone as `tel:` link, hint «Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin». No cancel / reschedule button or link (D-44). Back navigation does not resubmit.
- **Loading** (slots): skeleton chips. **Empty** (date without slots): «Bu tarix üçün boş vaxt yoxdur» + button «Ən yaxın boş gün: {date}»: the nearest free day before or after this one, on a tie the later; no other free day → no button. **Empty horizon** (no slots in all 30 days, e.g. master on vacation): «Yaxın 30 gündə boş vaxt yoxdur» (no reason).
- **Unavailable** (`bookingAvailable=false` or `409 BOOKING_UNAVAILABLE`): «Usta hazırda online qeyd qəbul etmir».
- **Not found** (`404 MASTER_NOT_FOUND`): HTTP 404 page «Səhifə tapılmadı».
- **Error**: slot taken (`409 SLOT_UNAVAILABLE`) → toast «Bu vaxt artıq tutulub. Başqa vaxt seçin» + refetch slots, the chosen day stays selected; **any** `429` on submit (`BOOKING_LIMIT_REACHED`, no `details`) → one text `limit_generic` «İndi online yazılmaq alınmadı. Ustaya özünüz bildiyiniz yolla yazın» (D-48, TECH-136); `422 BOOKING_REJECTED` → `errors.rejected` «Qeyd alınmadı. Səhifəni yeniləyin və yenidən cəhd edin», no retry button (D-176); `400 CAPTCHA_INVALID` → re-fetch profile in the browser, show/reset the Turnstile widget, keep form values, text `captcha_failed`; `429 RATE_LIMITED` on GET → `error_generic`; network / 5xx → «Xəta baş verdi. Yenidən cəhd edin» with retry (same `Idempotency-Key`).
- Free / paid: no difference (D-45). Light theme only on web in R1; dark via `prefers-color-scheme` ⚠️ per prototype decision.

### Components
- `ServiceList` — radio list; selecting scrolls to date strip.
- `DateStrip` — dates `from = today` (Asia/Baku) to `horizonEndDate`; loads slots per 7-day window (`from`…`from+6`), the next one as the ribbon scrolls; keeps the chosen day visible.
- `TimeGrid` — chips with `localTime`; tap selects; selected chip highlighted.
- `BookingForm` — client-side validation as hints, the server decides (name required, D-141: after trim 2–60 Unicode code points, any visible characters — letters, digits, brackets, punctuation, emoji, D-139; a link, `@` or a phone number in the name is rejected by the server only, D-140, D-154; phone mobile prefixes `10,50,51,55,60,70,77,99` as a hint — the server decides, consent required); hidden honeypot field `website` (off-screen, `tabindex=-1`, `autocomplete=off`).
- `TurnstileWidget` — rendered only when `captchaRequired=true`; loads `https://challenges.cloudflare.com/turnstile/v0/api.js` lazily; site key from `NEXT_PUBLIC_TURNSTILE_SITE_KEY`; token sent as `captchaToken`.
- `LocaleSwitch` — AZ / RU / EN.
- `Confirmation`.

### Business rules
1. Routes: `/<slug>` → 307 to `/<locale>/<slug>` (locale: `NEXT_LOCALE` cookie → `Accept-Language` among az/ru/en → `az`). Capital letters in the path → lower case in the same single 307 (`/Aysel` → `/az/aysel`). Canonical `/<locale>/<slug>`, `hreflang` for 3 locales (D-41).
2. If API returns `slug` ≠ requested slug → 308 redirect to `/<locale>/<currentSlug>`.
3. Reserved first segments (`az, ru, en, legal, …` per release-1 §6.6) are routes of the site, not slugs.
4. Profile fetched server-side with `cache: 'no-store'` (TECH-62: a cached page would outlive a deleted or blocked master or a hidden address; `404` is not cached either) and header `X-Internal-Key` = server env `SHEASY_INTERNAL_API_KEY` (the backend's `WEB_INTERNAL_KEY`; never `NEXT_PUBLIC_*`, never sent from the browser, never logged); slots and booking called from the browser to `https://{API_DOMAIN}/v1` = `https://api.sheasy.az/v1` (CORS). Client name and phone go from the browser directly to the API, never through the Next.js server.
5. Times shown in Asia/Baku; if `Intl.DateTimeFormat().resolvedOptions().timeZone ≠ "Asia/Baku"`, show «Bakı vaxtı ilə» next to times.
6. `X-Device-Id`: UUID in `localStorage['sheasy_device_id']`, created on first visit. `Idempotency-Key`: new UUID per submit attempt of a given (service, slot, phone); reused on retry after network error.
7. Prices formatted `30 ₼` (no decimals when `.00`, else `30,50 ₼`), durations `45 dəq` / `1 saat 30 dəq` (RU `45 мин` / `1 ч 30 мин`, EN `45 min` / `1 h 30 min`).
8. Consent text (`consent`, final wording from the lawyer — Q-56) states that data goes to the master, the operator is Sheasy, and data is stored on servers in the EU; links to `/<locale>/legal/privacy`, opened in a new tab. Checkbox is not pre-ticked.
9. Performance: mobile LCP ≤ 2.5 s on 4G, JS ≤ 120 KB gzip for the page; Lighthouse Performance ≥ 90, Accessibility ≥ 95.
10. No analytics/trackers collecting the phone or name; no third-party scripts in R1 except Turnstile, loaded only when `captchaRequired=true`.
11. Domains are config (`WEB_DOMAIN` default `sheasy.az`, `API_DOMAIN` default `api.sheasy.az`, D-47), never hard-coded. `sheasy.com`, `www.sheasy.com`, `www.sheasy.az` → `308` to `https://sheasy.az` with path and query (Vercel domain config by Qabil/Fidan in R1-06).
12. Security headers (D-48) on all pages: `Content-Security-Policy` with per-request nonce (`script-src 'self' 'nonce-…' https://challenges.cloudflare.com; frame-src https://challenges.cloudflare.com; connect-src 'self' https://{API_DOMAIN}; frame-ancestors 'none'`; no `unsafe-inline` for scripts), `Referrer-Policy: strict-origin-when-cross-origin`, `X-Content-Type-Options: nosniff`, `Strict-Transport-Security: max-age=31536000; includeSubDomains`.
13. After a slot is chosen, there is no UI to cancel or move a confirmed booking (D-44).
14. `X-Device-Id` is a weak extra signal, not a protection; it is mentioned in the Privacy Policy (Q-56).

### Data
`GET /v1/public/masters/{slug}`, `GET /v1/public/masters/{slug}/slots`, `POST /v1/public/masters/{slug}/bookings` (`specs/api.openapi.yaml`). Before BOOKING-01/02 are deployed: MSW mocks generated from the OpenAPI examples, covering all error codes above.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `choose_service` | Xidmət seçin | Выберите услугу | Choose a service |
| `choose_time` | Vaxt seçin | Выберите время | Choose a time |
| `name` | Adınız | Ваше имя | Your name |
| `phone` | Telefon nömrəsi | Номер телефона | Phone number |
| `consent` | Adımın və telefon nömrəmin qeydiyyat üçün ustaya ötürülməsinə və Sheasy tərəfindən Avropa İttifaqındakı serverlərdə saxlanmasına razıyam (Məxfilik siyasəti) | Я согласен(на) на передачу моего имени и телефона мастеру для записи и их хранение Sheasy на серверах в Европейском союзе (Политика конфиденциальности) | I agree that my name and phone number are shared with the master for this booking and stored by Sheasy on servers in the European Union (Privacy Policy) |
| `cta` | Qeydiyyatı təsdiqlə | Подтвердить запись | Confirm booking |
| `confirmed` | Qeydiyyatınız təsdiqləndi | Ваша запись подтверждена | Your booking is confirmed |
| `conf_phone` | Nömrəniz | Ваш номер | Your number |
| `call_to_change` | Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin | Чтобы отменить или перенести, позвоните мастеру | To cancel or reschedule, call the master |
| `no_slots_day` | Bu tarix üçün boş vaxt yoxdur | На эту дату свободного времени нет | No free time on this date |
| `next_free_day` (`<day>` = the date on its own line) | Ən yaxın boş gün: <day>{date}</day> | Ближайший свободный день: <day>{date}</day> | Nearest free day: <day>{date}</day> |
| `no_slots_horizon` | Yaxın 30 gündə boş vaxt yoxdur | В ближайшие 30 дней свободного времени нет | No free time in the next 30 days |
| `slot_taken` | Bu vaxt artıq tutulub. Başqa vaxt seçin | Это время уже занято. Выберите другое | This time is already taken. Choose another |
| `unavailable` | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
| `limit_generic` | İndi online yazılmaq alınmadı. Ustaya özünüz bildiyiniz yolla yazın | Сейчас записаться онлайн не получилось. Свяжитесь с мастером привычным способом | Online booking didn't work this time. Contact the master the way you usually do |
| `rejected` (D-176) | Qeyd alınmadı. Səhifəni yeniləyin və yenidən cəhd edin | Запись не прошла. Обновите страницу и попробуйте снова | The booking didn't go through. Reload the page and try again |
| `captcha_failed` | Yoxlama alınmadı. Yenidən cəhd edin | Проверка не пройдена. Попробуйте снова | Verification failed. Try again |
| `error_generic` | Xəta baş verdi. Yenidən cəhd edin | Произошла ошибка. Попробуйте снова | Something went wrong. Try again |
| `baku_time` | Bakı vaxtı ilə | По бакинскому времени | Baku time |
| `not_found` | Səhifə tapılmadı | Страница не найдена | Page not found |
| `err_name` | Adınızı düzgün daxil edin | Введите имя корректно | Enter a valid name |
| `err_phone` | Mobil nömrəni düzgün daxil edin | Введите корректный мобильный номер | Enter a valid mobile number |
| `err_consent` | Davam etmək üçün razılığı təsdiqləyin | Подтвердите согласие, чтобы продолжить | Confirm consent to continue |

### ✅ Acceptance Criteria
- [ ] When `/aynur-nails` is opened with `Accept-Language: ru`, then 307 → `/ru/aynur-nails`.
- [ ] When an old slug is opened, then 308 → current slug URL.
- [ ] When the master is not ready, then only the «unavailable» state is shown, no form.
- [ ] When a service is selected, then slots for 7 days are requested with `from = today (Baku)`; dates with empty `slots` are disabled.
- [ ] When the form is invalid (name `A`, phone `12 345-67-89`, consent unchecked), then the button is disabled and field errors are shown; no request is sent.
- [ ] When the honeypot is filled by a bot, the request is still sent (server rejects with `422 BOOKING_REJECTED`) and the page shows `errors.rejected` without a retry button; the CTA stays disabled until a reload or a return to the form through Back (D-176).
- [ ] When `201`, then the confirmation shows service, date, time, price, master name, the client's number and `tel:` master phone.
- [ ] When `409 SLOT_UNAVAILABLE`, then toast `slot_taken` and the time grid refreshes.
- [ ] When the mock returns `429 BOOKING_LIMIT_REACHED` (any limit), then `limit_generic` is shown; there is no other limit text in the bundle (`limit_master` removed).
- [ ] When the profile has `captchaRequired=false`, then no request to `challenges.cloudflare.com` is made (network assertion); when `true`, the widget renders and `captchaToken` is sent.
- [ ] When submit returns `400 CAPTCHA_INVALID`, then the profile is re-fetched, the widget is shown/reset, and the form keeps name, phone and selected slot.
- [ ] When all 30 days have empty `slots`, then `no_slots_horizon` is shown and no reason (vacation / day off) appears anywhere.
- [ ] The confirmation page has no cancel/reschedule control; it shows the master phone as `tel:`.
- [ ] `SHEASY_INTERNAL_API_KEY` value is absent from every file of `.next/static/**` after `pnpm build` (CI grep), and the SSR request to the profile carries `X-Internal-Key`.
- [ ] Response headers of `/<locale>/<slug>` contain CSP with a nonce and without `'unsafe-inline'` in `script-src`, `frame-ancestors 'none'`, `Referrer-Policy`, `nosniff`, HSTS (Playwright header check).
- [ ] The consent checkbox is unchecked on load and its text mentions storage in the EU in all 3 languages.
- [ ] When a network error happens on submit and the user retries, then the same `Idempotency-Key` is sent.
- [ ] `X-Device-Id` persists across reloads.
- [ ] With device tz `Europe/Moscow`, «Bakı vaxtı ilə» is shown and times equal API `localTime`.
- [ ] End-to-end (Playwright, mobile viewport 390×844): select service → time → «Davam et» → fill → confirm in ≤ 7 taps/inputs (D-108 added «Davam et»).
- [ ] Lighthouse mobile: Performance ≥ 90, Accessibility ≥ 95, SEO ≥ 95.
- [ ] All texts available in AZ/RU/EN; no hard-coded strings.

### Definition of Done
`pnpm lint`, `pnpm test`, `pnpm build` green; unit tests for validation and formatting; Playwright smoke for happy path + 409 + 429 + captcha + unavailable + empty horizon + 404 (on mocks); AZ/RU/EN; light (+ dark if approved in prototype); Leyla review done.

### 🚫 Out of Scope
Landing, pricing, blog, SEO site (separate web release); master showcase, photos, reviews, map (D-34); client cancel / reschedule (D-44); showing the master's days off or vacation; analytics; Turnstile account and keys (R1-06).

### 🔧 Notes from BOOKING-01 security review (Leyla, 2026-12-02)
- F-1: validate slug format (`^[a-z0-9-]{3,30}$`) before calling the backend; own per-client-IP limit (TECH-63, before public launch); a friendly page for `429` — so one visitor cannot exhaust the shared 600/min SSR bucket. Updated 23.12.2026: `404` responses are **not** cached (TECH-62, `docs/SECURITY.md`).
- F-5: updated 23.12.2026 (TECH-62): every backend `fetch` of a master profile, slots or a booking uses `cache: 'no-store'`, `404` included; never rely on the Next.js default cache. (Was: `revalidate: 60`.)
- `bookingAvailable=false`: the page shows name and sectors with a «booking is unavailable» message, not an error.
