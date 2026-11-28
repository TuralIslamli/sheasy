## 🎫 TASK: [UI-10] Web: public booking page `{WEB_DOMAIN}/<slug>`

Owner: **Fidan** (web-engineer) · Complexity: **L** · Security review: **Leyla** (form, consent, device id)

### Context
The client opens the master's link from WhatsApp/Instagram on a phone and must book in ≤ 30 seconds (D-34): pick a service, a time, enter name + phone, done. No showcase, reviews, or extra content in R1 (D-34). Booking is auto-confirmed (D-31), no OTP (D-33).

### Figma reference
Not drawn. Source of visual truth: HTML prototype by Aleksandra in `docs/design/prototypes/booking-page/` + screen spec `specs/web-pages/master-public-page.md` (to be updated by Aleksandra). node ID = <TO_FILL_FROM_FIGMA_MCP> (n/a unless drawn later). Implementation does not start before the prototype is approved (D-19).

### Screen states
- **Default**: header (master `displayName`, sector chips), list of services (name, «45 dəq · 30 ₼»).
- **Service selected**: date strip for the next 30 days (7 visible, swipe), dates without slots disabled; time chips grid for selected date.
- **Form**: name, phone (`+994` prefix fixed, mask `XX XXX-XX-XX`), consent checkbox, button «Qeydiyyatı təsdiqlə».
- **Submitting**: button spinner, inputs disabled.
- **Confirmed**: «Qeydiyyatınız təsdiqləndi», service, date, time, price, master name, master phone as `tel:` link, hint «Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin». Back navigation does not resubmit.
- **Loading** (slots): skeleton chips. **Empty** (date without slots): «Bu gün üçün boş vaxt yoxdur» + next date with slots button.
- **Unavailable** (`bookingAvailable=false` or `409 BOOKING_UNAVAILABLE`): «Usta hazırda online qeyd qəbul etmir».
- **Not found** (`404 MASTER_NOT_FOUND`): HTTP 404 page «Səhifə tapılmadı».
- **Error**: slot taken (`409 SLOT_UNAVAILABLE`) → toast «Bu vaxt artıq tutulub. Başqa vaxt seçin» + refetch slots; limits (`429 BOOKING_LIMIT_REACHED` with `phone_per_master`) → «Bu usta ilə artıq 2 aktiv qeydiniz var…»; other `429` → «Qeyd limiti keçilib. Sonra yenidən cəhd edin»; network / 5xx → «Xəta baş verdi. Yenidən cəhd edin» with retry (same `Idempotency-Key`).
- Free/Pro: no difference (Pro not in R1). Light theme only on web in R1; dark via `prefers-color-scheme` ⚠️ per prototype decision.

### Components
- `ServiceList` — radio list; selecting scrolls to date strip.
- `DateStrip` — dates `from = today` (Asia/Baku) to `horizonEndDate`; loads slots per 7-day window (`from`…`from+6`).
- `TimeGrid` — chips with `localTime`; tap selects; selected chip highlighted.
- `BookingForm` — client-side validation identical to API (name 2–60 letters/space/`-'.`, phone mobile prefixes `10,50,51,55,60,70,77,99`, consent required); hidden honeypot field `website` (off-screen, `tabindex=-1`, `autocomplete=off`).
- `LocaleSwitch` — AZ / RU / EN.
- `Confirmation`.

### Business rules
1. Routes: `/<slug>` → 307 to `/<locale>/<slug>` (locale: `NEXT_LOCALE` cookie → `Accept-Language` among az/ru/en → `az`). Canonical `/<locale>/<slug>`, `hreflang` for 3 locales. ⚠️ Q-36.
2. If API returns `slug` ≠ requested slug → 308 redirect to `/<locale>/<currentSlug>`.
3. Reserved first segments (`az, ru, en, legal, …` per release-1 §6.6) are routes of the site, not slugs.
4. Profile fetched server-side with revalidate 60 s; slots and booking called from the browser to `https://{API_DOMAIN}/v1` (CORS).
5. Times shown in Asia/Baku; if `Intl.DateTimeFormat().resolvedOptions().timeZone ≠ "Asia/Baku"`, show «Bakı vaxtı ilə» next to times.
6. `X-Device-Id`: UUID in `localStorage['sheasy_device_id']`, created on first visit. `Idempotency-Key`: new UUID per submit attempt of a given (service, slot, phone); reused on retry after network error.
7. Prices formatted `30 ₼` (no decimals when `.00`, else `30,50 ₼`), durations `45 dəq` / `1 saat 30 dəq` (RU `45 мин` / `1 ч 30 мин`, EN `45 min` / `1 h 30 min`).
8. Consent text links to `/<locale>/legal/privacy`.
9. Performance: mobile LCP ≤ 2.5 s on 4G, JS ≤ 120 KB gzip for the page; Lighthouse Performance ≥ 90, Accessibility ≥ 95.
10. No analytics/trackers collecting the phone or name; no third-party scripts in R1.
11. Domains are config (`WEB_DOMAIN`, `API_DOMAIN`), never hard-coded (Q-48).

### Data
`GET /v1/public/masters/{slug}`, `GET /v1/public/masters/{slug}/slots`, `POST /v1/public/masters/{slug}/bookings` (`specs/api.openapi.yaml`). Before BOOKING-01/02 are deployed: MSW mocks generated from the OpenAPI examples, covering all error codes above.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `choose_service` | Xidmət seçin | Выберите услугу | Choose a service |
| `choose_time` | Vaxt seçin | Выберите время | Choose a time |
| `name` | Adınız | Ваше имя | Your name |
| `phone` | Telefon nömrəsi | Номер телефона | Phone number |
| `consent` | Şəxsi məlumatlarımın qeydiyyat üçün ustaya ötürülməsinə razıyam (Məxfilik siyasəti) | Я согласен(на) на передачу моих данных мастеру для записи (Политика конфиденциальности) | I agree to share my data with the master for this booking (Privacy policy) |
| `cta` | Qeydiyyatı təsdiqlə | Подтвердить запись | Confirm booking |
| `confirmed` | Qeydiyyatınız təsdiqləndi | Ваша запись подтверждена | Your booking is confirmed |
| `call_to_change` | Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin | Чтобы отменить или перенести, позвоните мастеру | To cancel or reschedule, call the master |
| `no_slots_day` | Bu gün üçün boş vaxt yoxdur | На этот день свободного времени нет | No free time on this day |
| `slot_taken` | Bu vaxt artıq tutulub. Başqa vaxt seçin | Это время уже занято. Выберите другое | This time is already taken. Choose another |
| `unavailable` | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
| `limit_master` | Bu usta ilə artıq 2 aktiv qeydiniz var. Əlavə qeyd üçün ustaya zəng edin | У вас уже 2 активные записи к этому мастеру. Для новой записи позвоните мастеру | You already have 2 upcoming bookings with this master. Call the master to book more |
| `limit_generic` | Qeyd limiti keçilib. Sonra yenidən cəhd edin | Превышен лимит записей. Попробуйте позже | Booking limit reached. Try again later |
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
- [ ] When the honeypot is filled by a bot, the request is still sent (server rejects with `422 BOOKING_REJECTED`) and the page shows `error_generic`.
- [ ] When `201`, then the confirmation shows service, date, time, price, master name and `tel:` master phone.
- [ ] When `409 SLOT_UNAVAILABLE`, then toast `slot_taken` and the time grid refreshes.
- [ ] When a network error happens on submit and the user retries, then the same `Idempotency-Key` is sent.
- [ ] `X-Device-Id` persists across reloads.
- [ ] With device tz `Europe/Moscow`, «Bakı vaxtı ilə» is shown and times equal API `localTime`.
- [ ] End-to-end (Playwright, mobile viewport 390×844): select service → time → fill → confirm in ≤ 6 taps/inputs.
- [ ] Lighthouse mobile: Performance ≥ 90, Accessibility ≥ 95, SEO ≥ 95.
- [ ] All texts available in AZ/RU/EN; no hard-coded strings.

### Definition of Done
`pnpm lint`, `pnpm test`, `pnpm build` green; unit tests for validation and formatting; Playwright smoke for happy path + 409 + 429 + unavailable + 404 (on mocks); AZ/RU/EN; light (+ dark if approved in prototype); Leyla review done.

### 🚫 Out of Scope
Landing, pricing, blog, SEO site (separate web release); master showcase, photos, reviews, map (D-34); client cancel link; CAPTCHA; analytics.
