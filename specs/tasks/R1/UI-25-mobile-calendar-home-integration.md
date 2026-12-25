## 🎫 TASK: [UI-25] Mobile: Calendar and Home on real data, appointment detail and statuses

Owner: **Ivan** (senior) · Complexity: **L** · Updated 2026-11-29 (D-48 cache encryption, D-57/D-60 quick actions slot)

### Context
Calendar and Home exist on mocks. R1 makes them real, adds appointment detail with status changes and cancel, and the «Online» badge (D-29).

### Figma reference
Calendar `docs/design/figma-export/calendar/`, Home `home/`. node ID = <TO_FILL_FROM_FIGMA_MCP>. Appointment detail sheet: not drawn → prototype by Aleksandra `docs/design/prototypes/mobile-r1/`.

### Screen states
- Calendar week/month: loading skeleton, data, empty («Qeyd yoxdur»), error with retry; pull-to-refresh; refresh on app resume and on push received.
- Status tabs «Hamısı / Gözlənilir / Tamamlandı» (existing, R-13 pending design). Labels are always one line and share one size; when the longest does not fit, all shrink together ([TECH-149](TECH-149-status-filter-large-text.md)).
- Card: time, client name, service, duration (localized — fixes R-15), price, status colour, «Online» badge when `source=online`; tap on the card opens the detail (D-50); when the client has a phone, the card shows the quick actions «Zəng et» and «Mesaj» (component `ContactActions` from UI-32 — UI-25 leaves the slot in the card layout per Aleksandra's updated prototype).
- Detail sheet: client (name, phone with «Zəng et» `tel:` and «Mesaj» — `ContactActions`, UI-32), service, date/time, duration, price, notes, `bookedName` line «Online adı: …» when present; actions by status: scheduled → «Redaktə et», «Tamamlandı», «Gəlmədi» (only if started), «Ləğv et»; completed/no_show → «Gözlənilir»-ə qaytar and switch between them; cancelled → none.
- Cancel confirm; for `source=online` after cancel show hint `appt_cancel_online_hint` + «Zəng et».
- Home (R1): greeting (D-20), «Bu gün» card: count of today's non-cancelled appointments and sum (₼) of today's completed appointments (D-142), «Gözləyən qeydlər» list (today, scheduled, from now) — fixes R-11. Weekly income card and bell hidden (D-41).
- Light/dark.

### Components
Existing calendar widgets, new `AppointmentDetailSheet`, `OnlineBadge`, `StatusActions`; `ContactActions` is built in UI-32 and placed by UI-25 (whichever merges first adds a placeholder; UI-32 replaces it).

### Business rules
1. Calendar loads `GET /v1/appointments?from&to` for the visible range (week: Mon–Sun; month: 6-week grid ≤ 42 days).
2. Day summary and Home today values computed client-side from the list: the count «Qeydlər» = today's non-cancelled appointments; the sum «Məbləğ» and the Calendar day total = sum of `priceAmount` of appointments with `status = completed` on that date (Asia/Baku), the same function in both places (D-142, D-143). On the Calendar tab «Gözlənilir» no sum is shown (D-143).
3. Status change → `POST /status`. Any failure → an error line inside the detail sheet, under the scrollable content (visible at any scroll position), + reload; not a snackbar, which is drawn under the open sheet (ACC-D1, `b2ac51e`). The text (TECH-73, D-214): `409 INVALID_STATUS_TRANSITION` with `details.from = scheduled` → `err_appt_not_started`, any other → `err_appt_status_changed`; no network → `err_network`; everything else → `error_generic`. If the reload no longer finds the appointment, the sheet closes and the page shows the same text in a snackbar. After a failed cancel the hint «tell the client» is not shown (ACC-D2): it appears only after the server accepted the cancel.
4. Times shown in Asia/Baku.
5. Push tap / deep link `appointmentId` opens the detail sheet (used by UI-29).
6. Cache loaded appointments **by day** in Hive `appointments_cache` opened through `SecureCache` (encrypted, UI-20) for instant display; always revalidate. The cache is wiped on logout, session expiry and account deletion. Updated 2026-12-23 (TECH-69 M-5, `ced9875`; was: the last loaded range): the week, the month and Home share loaded days, so «Ayı göstər» or «Yığ» with the server unavailable keeps the loaded days with «Məlumatlar köhnə ola bilər»; a day that is not loaded has no dots, a `text.tertiary` number and is announced as «Yüklənmədi», and when it is selected «Yüklənmədi» and «Yenidən cəhd et» replace the list — never «0 qeyd».
7. Day-off markers in the calendar are implemented by UI-31 on these widgets; the detail sheet is also opened from the conflicts sheet (UI-31).

### Data
`GET /v1/appointments`, `GET /v1/appointments/{id}`, `POST /v1/appointments/{id}/status`, `GET /v1/me`.

### Localization
Keys from release-1 §9: `status_*`, `badge_online`, `appt_cancel_online_hint`; plus:
| Key | AZ | RU | EN |
|---|---|---|---|
| `appt_cancel_confirm` | Qeyd ləğv edilsin? | Отменить запись? | Cancel the appointment? |
| `appt_call` | Zəng et | Позвонить | Call |
| `appt_online_name` | Online adı: {name} | Имя при онлайн-записи: {name} | Name on online booking: {name} |
| `appt_back_to_scheduled` | Gözlənilir et | Вернуть в ожидаемые | Mark as upcoming |
| `dur_h_m` | {h} saat {m} dəq | {h} ч {m} мин | {h} h {m} min |
| `dur_m` | {m} dəq | {m} мин | {m} min |

### ✅ Acceptance Criteria
- [ ] When a week is opened, then one request with `from`=Monday, `to`=Sunday is made.
- [ ] Online appointments show «Online» badge; manual do not.
- [ ] When «Tamamlandı» is tapped on a future appointment, the action is not shown (only after start).
- [ ] When an online appointment is cancelled, then the hint and «Zəng et» appear.
- [ ] Duration shows «1 saat 30 dəq» in AZ, «1 ч 30 мин» in RU, «1 h 30 min» in EN.
- [ ] Home «Bu gün» shows the count of today's non-cancelled appointments and the sum of today's `completed` appointments only (D-142): a `scheduled` appointment of 20 ₼ adds 1 to «Qeydlər» and 0 ₼ to «Məbləğ»; after «Tamamlandı» «Məbləğ» grows by 20 ₼. Weekly card and bell are not shown.
- [ ] When a status change fails and the appointment is still in the reloaded list, then the text of rule 3 is shown inside the detail sheet and no snackbar appears (ACC-D1): `409` with `details.from = cancelled` → `err_appt_status_changed`, no network → `err_network`, `500` → `error_generic`.
- [ ] With device tz ≠ Asia/Baku, an appointment at `06:00Z` shows at 10:00.
- [ ] `appointments_cache` is opened with a cipher (unit test: opening it without the key fails).
- [ ] Tapping the card body opens the detail; the quick-action area of a card with a client phone does not open the detail (behaviour of the buttons themselves — UI-32).

### Definition of Done
analyze clean; widget tests for states; golden for card (manual/online × 4 statuses) light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Create/edit form (UI-26); «Zəng et» / «Mesaj» behaviour and texts (UI-32); analytics; drag-to-reschedule.
