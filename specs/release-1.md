# Release 1 (R1) — Specification

Status: draft for review · Author: Sergei (System & Business Analyst) · Created 2026-11-28 · Updated 2026-11-29 (D-43…D-48)
Backlog: `docs/product/backlog.md` → R1-01
Decisions applied: D-20, D-22, D-25, D-28…D-35, D-41, D-43 (schedule: weekly hours, breaks, days off), D-44 (client never cancels), D-45 (no commercial limits), D-46 (immediate deletion), D-47 (domain `sheasy.az`), D-48 (security review R1-02 accepted) — `docs/product/decisions.md`. Security requirements: `docs/SECURITY.md`, review `docs/security/R1-spec-review.md`.

Related contracts (must stay consistent with this document):

- API: `specs/api.openapi.yaml` (version 0.3.0)
- Data model: `specs/data-models.md`
- Push: `specs/push-matrix.md`
- Tasks: `specs/tasks/R1/README.md`

Domains (D-47): `{WEB_DOMAIN}` = public web host, default **`sheasy.az`** (booking page `https://sheasy.az/<slug>`); `{API_DOMAIN}` = API host, default **`api.sheasy.az`** (base `https://api.sheasy.az/v1`). Both stay configuration (`WEB_DOMAIN`, `API_DOMAIN` env vars in backend and web), never hard-coded; staging/dev hosts are set by Qabil in R1-06 (e.g. `stg.sheasy.az`, `api-stg.sheasy.az`). `sheasy.com`, `www.sheasy.com` and `www.sheasy.az` answer `308` to `https://sheasy.az` with path and query preserved; there is no `api.sheasy.com`. `sheasy.app` is not used (D-38).

Legend: `⚠️ Assumption (needs confirmation)` — chosen by the analyst, work continues on it, listed in `docs/product/open-questions.md` (Q-57…Q-60) with the person who must confirm it (Tural / Leyla / Nigar).

---

## 1. Goal

Put Sheasy in the hands of the first **100 masters** (D-28) with a product that is useful on day one:

1. The master runs their own appointment book on the phone (services, prices, work schedule, calendar, clients).
2. The master shares one public link `{WEB_DOMAIN}/<slug>`; clients book themselves through it without any app or account, and the booking is confirmed automatically (D-29, D-31, D-33).
3. The master learns about each new online booking by push (D-32).

Success signal for R1 (product, not a release gate): a master registers, sets up at least one service and working hours, shares the link, and receives at least one online booking.

## 2. Tier model in R1

R1 ships **Free only** (D-25) and **Free has no commercial limits** (D-45): services, appointments and clients are unlimited. Paid features will later be **additional services** on top of Free, once there is a user base (D-45). There is no paywall and no subscription check anywhere in R1.

Technical anti-abuse limits (OTP, login, public booking L1–L7, rate limits) are protection, not tariff limits; they apply equally to everyone and stay (D-45, D-48).

| Capability | Free (R1) | Paid add-ons (later, D-45) |
|---|---|---|
| Registration, login, password reset | Yes | — |
| Services with prices | Yes, unlimited | — |
| Work schedule: weekly hours, breaks, days off (D-43) | Yes | — |
| Calendar (create / edit / cancel / statuses) | Yes, unlimited | — |
| Public booking link + online booking (auto-confirmed) | Yes (D-29) | — |
| Clients list (auto from appointments) | Yes, unlimited | — |
| Push to master about a new online booking | Yes (D-32) | — |
| Voice (STT), client reminders, SMS to client, analytics, expenses, payments | No | deferred (D-25, D-30) — not specified in R1 |

Backend still stores `users.subscription_tier = 'free'` (default) so paid features can be added later without a migration of existing rows. No endpoint in R1 reads it for gating.

## 3. Scope

### 3.1 In scope

| Area | What |
|---|---|
| Auth | Registration by phone `+994` → SMS OTP (6 digits) → password (D-22, D-48) with acceptance of Terms and Privacy Policy; login by phone + password; refresh; logout; password reset by OTP |
| Onboarding (D-20) | After password: sector (multi-select, skippable) → name «Adınız» (skippable) → working hours «İş saatları» (skippable) → welcome |
| Profile | Display name, sectors, language, public slug, online booking on/off, buffer between online bookings, account deletion |
| Services | Create / edit / deactivate / delete; name, duration, price in AZN; no count limit (D-45) |
| Work schedule (D-43) | Weekly working hours per weekday; 0–3 breaks per working day; days off by date (single date or date range, e.g. vacation); list of existing appointments that fall outside the schedule (never auto-cancelled) |
| Calendar | Master creates, edits, cancels appointments, changes status (scheduled / completed / cancelled / no_show); week and month view (existing UI); days off marked |
| Public booking | Web page `{WEB_DOMAIN}/<slug>`: master name, services, free slots, form (name + phone, no OTP), consent, auto-confirmation, confirmation screen with the master's phone |
| Clients | Auto-created from appointments (dedup by phone); list with search; detail with history; edit name / phone / notes |
| Push | FCM push to all master devices on a new online booking; Android lock screen shows content only after unlock (D-48) |

### 3.2 Out of scope (R1)

- Analytics, expenses, finance screen (release 2, D-30). Home weekly income card and bell are hidden in R1 (D-41).
- Pro / paid add-ons, paywall, subscriptions, payments, acquiring (D-25, D-45).
- Voice / STT, SHEASY long-press voice widget behaviour beyond the existing Free stub.
- SMS or push to clients; client reminders (D-32).
- Client self-cancel / reschedule of any kind — the client calls the master (D-44).
- Special working hours on a specific date (e.g. a short Saturday): R1 supports only full non-working dates — ⚠️ Assumption (Nigar), Q-57. Partial-day blocks: the master switches online booking off or adds a manual appointment.
- Automatic cancellation or moving of appointments when the schedule changes (D-43: conflicts are shown, the master decides).
- Showing the reason for unavailable dates on the public page (vacation, day off) — dates are simply disabled.
- Manual client creation without an appointment; client deletion; client merge.
- Profile photo / avatar upload (initials only).
- Phone number change, password change from Settings while logged in (reset by OTP covers it).
- Re-acceptance of updated Terms / Privacy Policy by existing masters (versions are stored; the re-accept flow comes with the first change of the documents).
- Notification centre / bell list (D-41).
- Multi-employee salons, marketplace / master discovery, SEO landing, blog, pricing pages (web release is the booking page + legal pages).
- Service names in several languages; service ordering.

## 4. User stories and acceptance criteria

IDs: `US-M-NN` — master, `US-C-NN` — client. Each AC is binary. Detailed endpoint-level AC are in task files under `specs/tasks/R1/`.

### US-M-01 Register with phone

As a master, I want to register with my mobile number and a password, so that my data is protected and tied to my phone.

- [ ] Given a valid AZ mobile number not yet registered, when I tap «Davam et», then an SMS with a 6-digit code is sent and the OTP screen opens with a 60 s resend countdown.
- [ ] Given a number that is already registered, when I tap «Davam et», then I see «Bu nömrə artıq qeydiyyatdan keçib. Daxil olun» with a link to Login, and no SMS is sent.
- [ ] Given a correct code within 5 minutes, when 6 digits are entered, then the password step opens.
- [ ] Given 3 wrong codes, then the code is invalidated, the input is locked for 5 minutes, and the message «Çox sayda cəhd. 5 dəqiqə sonra yenidən cəhd edin» is shown.
- [ ] The password step shows «Davam etməklə İstifadə şərtləri və Məxfilik siyasəti ilə razılaşırsınız» with both documents as links.
- [ ] Given a password that meets §6.3 and matching confirmation, when I tap «Davam et», then the account is created with the accepted Terms and Privacy Policy versions and time, and I am logged in.
- [ ] Given a password without a digit or without a letter, or containing the 9 digits of my phone number, then the button stays disabled and the rule hint is highlighted.
- [ ] Given a password from the list of common passwords (e.g. `qwerty123`), then I see «Bu şifrə çox sadədir. Başqa şifrə seçin» after tapping «Davam et».

### US-M-02 Onboarding (D-20)

As a new master, I want a short optional setup, so that the app and my booking page are ready quickly.

- [ ] After the password step, the steps are shown in this order: Sector → Name «Adınız» → Working hours «İş saatları» → Welcome.
- [ ] Each of the three steps has «Keç» (skip); skipping saves nothing for that step.
- [ ] Given I entered a name, then the welcome screen and Home greet me by first word of the name; given I skipped it, then Home greets without a name («Sabahınız xeyir!»).
- [ ] Given I set working hours, then they are saved as my weekly schedule (no breaks; breaks and days off are set later in Settings).
- [ ] Given I close the app during onboarding, when I open it again, then onboarding resumes from the Sector step; after Welcome it never shows again.

### US-M-03 Log in / log out / reset password

- [ ] Given a correct phone and password, when I tap «Daxil ol», then Home opens.
- [ ] Given a wrong phone or password, then I see «Nömrə və ya şifrə yanlışdır» (same text for both cases).
- [ ] Given 5 wrong passwords in 15 minutes, then login for this number is locked for 15 minutes with «Çox sayda cəhd. 15 dəqiqə sonra yenidən cəhd edin» and a link «Şifrəni unutmusunuz?».
- [ ] Given I tap «Şifrəni unutmusunuz?», when I confirm my number by OTP and set a new password, then I am logged in, and all my other sessions are logged out.
- [ ] Given I tap «Çıxış» and confirm, then the session is revoked on the server, the device stops receiving push, local cached appointments and clients are deleted, and the Login screen opens.

### US-M-04 Manage services

- [ ] I can add a service with name (1–60 chars), duration (15–480 min, step 5) and price (0–10 000 AZN, up to 2 decimals).
- [ ] There is no limit on the number of services (D-45).
- [ ] Two non-deleted services cannot have the same name (case-insensitive) — message «Bu adda xidmət artıq var».
- [ ] I can edit a service; existing appointments keep their original name, duration, and price.
- [ ] I can deactivate a service: it disappears from my booking page and from the create-appointment picker, but stays in my list as inactive.
- [ ] I can delete a service; it disappears everywhere except in past and future appointments that already use it.

### US-M-05 Set weekly working hours with breaks (D-43)

- [ ] For each weekday I can mark «İstirahət» (non-working) or set working hours start–end on a 15-minute grid.
- [ ] For each working day I can add 0–3 breaks («Fasilə»), each inside the working hours, not overlapping each other.
- [ ] Start must be earlier than end, for working hours and for each break.
- [ ] Online slots never start inside a break, and a service never overlaps a break.
- [ ] Changing working hours does not change or cancel existing appointments; after saving, if existing future appointments fall outside the new schedule, I see their list (US-M-05b, conflicts).

### US-M-05b Set days off and vacations (D-43)

- [ ] I can add a day off for one date or for a date range (e.g. vacation 20.12–05.01), with an optional description visible only to me.
- [ ] I can edit and delete upcoming and ongoing days off; past days off are not shown.
- [ ] Two of my days-off ranges cannot overlap — message «Bu tarixlər artıq istirahət günlərinə daxildir».
- [ ] On days off the public page shows no free times (the date is disabled, no reason shown to the client).
- [ ] Given I already have scheduled appointments on the dates I make a day off, then the day off is saved, the appointments are **not** cancelled, and I see «{count} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın» with the list (date, time, client, service, «Zəng et»); tapping an item opens the appointment, where I can move or cancel it.
- [ ] The Work schedule screen shows «{count} qeyd qrafikdən kənardadır» while such appointments exist in the future.
- [ ] Days off are marked «İstirahət» in my calendar.

### US-M-06 Manage appointments in the calendar

- [ ] From SHEASY (tap) I can create an appointment: client (existing or new: name + optional phone), service (from list or custom name), date, start time, duration, price, notes.
- [ ] Given the new appointment overlaps a non-cancelled appointment, then I see «Bu vaxtda artıq qeyd var. Yenə də saxlansın?» and can save anyway or go back.
- [ ] I can create a manual appointment outside working hours, inside a break, or on a day off without a warning (the master decides).
- [ ] Appointments created online show a badge «Online».
- [ ] I can edit date, time, duration, service, price, client, notes of a scheduled appointment.
- [ ] I can mark a past or current appointment «Tamamlandı» or «Gəlmədi», and return it to «Gözlənilir».
- [ ] I can cancel a scheduled appointment; cancelled appointments are terminal and free the time for online booking immediately.
- [ ] Given I cancel an online appointment, then I see «Müştəriyə xəbər verin — Sheasy müştəriyə bildiriş göndərmir» with a «Zəng et» button (tel: link).

### US-M-07 Clients

- [ ] Each appointment with a phone number links to exactly one client per master (matched by phone); without a phone a new client is created by name.
- [ ] The Clients list shows name, phone, number of completed visits, last visit date; sorted by last activity, newest first.
- [ ] Search by any part of the name (case-insensitive) or by digits of the phone returns matching clients.
- [ ] Client detail shows all appointments of the client (newest first) and notes; I can edit name, phone, notes; «Zəng et» opens the phone dialer.
- [ ] There is no limit on the number of clients (D-45).

### US-M-08 Share my booking link

- [ ] Settings → «Online qeyd» shows my link `https://sheasy.az/<slug>` (from `{WEB_DOMAIN}`), buttons «Kopyala» and «Paylaş» (system share sheet).
- [ ] Given any prerequisite is missing (display name, at least 1 active service, at least 1 working day, switch ON), then the screen shows a checklist of missing items with shortcuts, and the public page shows «Usta hazırda online qeyd qəbul etmir».
- [ ] The screen shows «Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir» (D-44: the client calls the master to cancel or reschedule).
- [ ] I can change my slug (3–30 chars, `a–z`, `0–9`, `-`); availability is checked as I type; the old link keeps working and redirects to the new one.
- [ ] I can switch online booking OFF and ON.
- [ ] I can choose a buffer between appointments for online booking: 0, 5, 10, 15, 20, 30 min (default 0).

### US-M-09 Get notified about online bookings (D-32)

- [ ] Given notifications are allowed, when a client books online, then within 60 s (p95) every logged-in device of the master shows a push «Yeni online qeyd» with service, date, time, and client name.
- [ ] On an Android phone with a secure lock screen, the locked screen does not show the client name or service; they are visible after unlock (D-48).
- [ ] Tapping the push opens the appointment detail.
- [ ] Given notifications are denied, then «Online qeyd» screen shows «Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz» with a button to system settings; bookings still appear in the calendar.

### US-M-10 Delete my account (D-46)

- [ ] Settings → «Hesabı sil» → warning → password → «Hesabı həmişəlik sil» (one confirmation) → all my data (profile, services, schedule, days off, appointments, clients, devices) is deleted immediately and irreversibly, my link shows «Səhifə tapılmadı», local data on the phone is deleted, and I am logged out.

### US-C-01 Book online (D-31, D-33, D-44)

As a client, I want to book a master through their link without an app or account.

- [ ] Opening `https://sheasy.az/<slug>` shows the master's name, sectors, and active services with duration and price («45 dəq · 30 ₼»).
- [ ] After choosing a service, I see dates for the next 30 days; dates without free slots (incl. the master's days off, fully booked days, non-working weekdays) are disabled without a reason; for a chosen date I see free start times; times inside the master's breaks are never offered.
- [ ] I enter name and phone (`+994`), tick consent (which says that data goes to the master and is stored by Sheasy on servers in the EU), and tap «Qeydiyyatı təsdiqlə».
- [ ] Given the slot is still free, then I see the confirmation: «Qeydiyyatınız təsdiqləndi», master name, service, date, time, price, and the master's phone with the hint «Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin».
- [ ] There is no cancel or reschedule button or link anywhere for the client (D-44).
- [ ] Given someone took the slot in the meantime, then I see «Bu vaxt artıq tutulub. Başqa vaxt seçin» and the slot list refreshes.
- [ ] Given the master switched booking off or has no prerequisites, then I see «Usta hazırda online qeyd qəbul etmir» and no form.
- [ ] Given any booking limit is reached, then I see one generic message «Qeyd limiti keçilib. Əlavə qeyd üçün ustaya zəng edin», whatever the limit (D-48).
- [ ] Times are shown in Baku time; if my device time zone is not Asia/Baku, the label «Bakı vaxtı ilə» is shown next to times.
- [ ] Page language: AZ by default, switch AZ / RU / EN.

## 5. Key flows

### 5.1 Registration → onboarding

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  participant API as Backend
  participant SMS as SMS provider
  M->>API: POST /v1/auth/otp/request {phoneNumber, purpose=registration, locale}
  API->>API: prefix allow-list, per-phone / per-IP / global daily SMS cap
  API->>SMS: send 6-digit code (not logged)
  API-->>M: 202 {challengeId, expiresInSeconds=300, resendAvailableInSeconds=60}
  M->>API: POST /v1/auth/verify-otp {challengeId, code}
  API-->>M: 200 {verificationToken, expiresInSeconds=900, legal{termsVersion, privacyPolicyVersion}}
  M->>API: POST /v1/auth/register {verificationToken, password, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion}
  API-->>M: 201 {accessToken, refreshToken, ...}
  Note over API: user (+ terms_accepted_at, versions) + master_profile created, slug = usta-xxxxxx
  M->>API: PATCH /v1/me/profile {sectors}            (or skip)
  M->>API: PATCH /v1/me/profile {displayName}        (or skip) → slug regenerated from name
  M->>API: PUT /v1/me/working-hours {days}           (or skip)
  M->>API: PATCH /v1/me/profile {onboardingCompleted=true}
```

### 5.2 Setup → share → client books → push → calendar

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  actor C as Client (browser)
  participant W as Web sheasy.az (Next.js)
  participant API as Backend api.sheasy.az
  participant FCM as FCM
  M->>API: POST /v1/services (≥1)
  M->>API: PUT /v1/me/working-hours (hours + breaks)
  M->>API: POST /v1/me/days-off (optional)
  M->>API: POST /v1/devices {fcmToken, platform}
  M->>API: GET /v1/me → bookingReadiness.ready=true, publicUrl
  M-->>C: shares https://sheasy.az/<slug> (WhatsApp / Instagram)
  C->>W: GET /<slug>
  W->>API: GET /v1/public/masters/{slug} + X-Internal-Key (SSR, revalidate 60 s)
  C->>API: GET /v1/public/masters/{slug}/slots?serviceId&from&to (browser)
  C->>API: POST /v1/public/masters/{slug}/bookings + Idempotency-Key + X-Device-Id (+ captchaToken if captchaRequired)
  API->>API: per-master lock, re-check slot vs schedule, limits → appointment(source=online, status=scheduled), client find-or-create
  API-->>C: 201 confirmation (with master phone)
  API-)FCM: push to all master devices (async, after commit)
  FCM-)M: «Yeni online qeyd»
  M->>API: GET /v1/appointments/{id} (tap on push)
```

### 5.3 Master cancels an online booking

1. Master opens appointment (badge «Online») → «Ləğv et» → confirm.
2. `POST /v1/appointments/{id}/status {status: cancelled}` → 200.
3. Slot is free for online booking immediately.
4. No message is sent to the client (D-32). Mobile shows the hint and «Zəng et» (tel: client phone).

### 5.4 Master adds a vacation that has bookings (D-43)

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  participant API as Backend
  M->>API: POST /v1/me/days-off {startDate: 2026-12-20, endDate: 2027-01-05, label: "Məzuniyyət"}
  API->>API: per-master lock, validate, no overlap with other days off
  API-->>M: 201 DayOff
  Note over API: existing appointments untouched; slots on these dates disappear immediately
  M->>API: GET /v1/me/schedule-conflicts?from=2026-12-20&to=2027-01-05
  API-->>M: 200 {total: 3, items: [... reason=day_off]}
  M-->>M: conflicts sheet: list, «Zəng et», tap → appointment detail (edit / cancel)
```

The same `GET /v1/me/schedule-conflicts` (default range) is called after saving weekly working hours and when the Work schedule screen opens.

## 6. Rules

### 6.1 Phone numbers

1. Format everywhere in API and DB: E.164 `+994` + 9 digits, regex `^\+994[0-9]{9}$`. UI format: `+994 XX XXX-XX-XX`.
2. Master phone (registration, login, reset) must be an AZ mobile number: the 2 digits after `+994` are in the backend configuration list `ALLOWED_MOBILE_PREFIXES`, default `10,50,51,55,60,70,77,99` (D-48). Otherwise `400 PHONE_NOT_ALLOWED`. The list is configuration, not code: changing it needs no release. Observed: the default values match Leyla's knowledge (Azercell 10/50/51, Bakcell 55/99, Nar 70/77, Naxtel 60) but were **not verified against an official source**; Rufat verifies them with the operators' / regulator's published list before production (R1-06 checklist).
3. Client phone on online booking: the same mobile-prefix rule (needed for the master to call / WhatsApp). Client phone on manual appointment: any `+994` + 9 digits (landlines allowed), optional.
4. Web and mobile validate format and use the same prefix list only as a hint; the backend decides.
5. In logs phones are masked as `+99450***4567` (first 6 and last 4 characters kept).

### 6.2 OTP

1. 6 digits, generated with a CSPRNG, stored in Redis as a hash (SHA-256 with server pepper and challenge id), TTL **300 s**.
2. Max **3** wrong attempts per challenge; on the 3rd wrong attempt the challenge is deleted and OTP verification for this phone + purpose is locked for **300 s** (`429 OTP_ATTEMPTS_EXCEEDED`).
3. Resend: not earlier than **60 s** after the previous send for the same phone + purpose (`429 OTP_RESEND_TOO_EARLY`, `Retry-After`). A new request invalidates the previous challenge.
4. Max **3 SMS per phone per rolling 60 min** across purposes (`429 OTP_SEND_LIMIT`).
5. Max **10 OTP requests per IP per rolling 60 min** (`429 RATE_LIMITED`); `409` answers count too.
6. **Global daily SMS cap** (D-48): at most `SMS_DAILY_CAP` SMS per local day (Asia/Baku), default **300**. A request that would send an SMS when the cap is reached → `429 RATE_LIMITED` with `Retry-After` = seconds until the next local midnight (≥ 1). Alerts: one `WARN` event `sms_daily_cap{level=50}` when the counter reaches 50 % and one `ERROR` event `sms_daily_cap{level=100}` at 100 % per day; R1-06 routes them to the team alert channel.
7. `purpose=registration` for a registered phone → `409 PHONE_ALREADY_REGISTERED`, no SMS (accepted by Leyla, D-48). Metric `otp_request_total{purpose, result}` with `result ∈ {sent, registered_conflict, fake_reset, rejected}` allows watching the share of `409` (enumeration detection).
8. `purpose=password_reset` for an unregistered phone → `202` with a normal-looking `challengeId`, **no SMS sent** (does not count toward the global cap); any code then fails with `400 OTP_INVALID` (no enumeration).
9. Successful verification returns a one-time `verificationToken` (opaque, 256-bit, Redis TTL **900 s**) bound to phone + purpose, and the current legal document versions `legal {termsVersion, privacyPolicyVersion}`. The token is consumed by `/auth/register` or `/auth/password/reset`.
10. OTP code is never logged, never returned by API, never stored in plain text. In `dev` environment a fixed SMS stub logs only "OTP sent to +99450***4567".

### 6.3 Password (D-22, D-48)

1. Normalization: the password is converted to Unicode **NFC** before any check and before hashing — at registration, login, password reset and account deletion.
2. Policy (after NFC), checked in this order; the first failure → `400 PASSWORD_POLICY_VIOLATION` with `details.reason`:
   | Order | Rule | `details.reason` |
   |---|---|---|
   | 1 | ≥ 8 characters | `too_short` |
   | 2 | ≤ 64 characters | `too_long` |
   | 3 | ≤ 72 bytes in UTF-8 (Azerbaijani letters `ə ş ç ğ ı ö ü` take 2 bytes) | `too_many_bytes` |
   | 4 | ≥ 1 Unicode letter (`\p{L}`) | `missing_letter` |
   | 5 | ≥ 1 digit `0–9` | `missing_digit` |
   | 6 | not in the built-in common-password list (case-insensitive comparison) | `common` |
   | 7 | does not contain the 9 digits of the master's phone after `+994` (e.g. `501234567`) | `contains_phone` |
3. Common-password list: resource file in the backend (no network call), up to 1 000 entries that pass rules 1–5, compiled by Rufat from a public most-common-passwords list plus at least: `12345678a`, `a12345678`, `123456789a`, `qwerty123`, `qwerty12`, `1q2w3e4r`, `abc12345`, `password1`, `password123`, `parol123`, `sheasy123`, `sheasy2026`, `baku2026`, `azerbaijan1`. Reviewed by Leyla in the AUTH-02 PR.
4. Hash: bcrypt cost 12. Password is never logged or returned.
5. Mobile validates rules 1–5 and 7 locally (it knows the phone) and shows specific hints; rule 6 only on the server answer.
6. Strength indicator (mobile only, informational, does not block beyond rule 2). Character classes: lowercase, uppercase, digit, other.
   - **Zəif** — rules 1, 4, 5 not all met.
   - **Orta** — rules met, length 8–11, ≤ 2 classes.
   - **Yaxşı** — rules met and (length 8–11 with ≥ 3 classes, or length ≥ 12 with ≤ 2 classes).
   - **Güclü** — rules met, length ≥ 12, ≥ 3 classes.
   - RU: Слабый / Средний / Хороший / Сильный · EN: Weak / Fair / Good / Strong.

### 6.4 Sessions

1. Access token: JWT RS256, TTL **900 s**, claims `sub` (user id), `iat`, `exp`, `jti`. Key rotation via `kid` header.
2. The JWT filter loads the user on every authenticated request: unknown (deleted) user → `401 UNAUTHORIZED`; token with `iat` < `users.password_changed_at` (truncated to seconds) → `401 UNAUTHORIZED`.
3. Refresh token: opaque 256-bit random, stored in Redis as SHA-256 hash, TTL **30 days**, **rotated on every refresh**.
4. Reuse of a rotated refresh token: if presented within **30 s** after its rotation (network retry), the server rotates again — issues a new pair and revokes the pair issued at the previous rotation — without revoking the family. Presented later than 30 s → all sessions of the user are revoked → `401 INVALID_REFRESH_TOKEN`. ⚠️ Assumption (needs confirmation, Leyla): Leyla recommended returning "the same new pair", which is impossible because only hashes are stored — Q-60.
5. Max **10** active sessions per user; the 11th login revokes the oldest.
6. Login lockout: **5** failed attempts per phone in rolling 15 min → `429 LOGIN_LOCKED` for 15 min, even with the correct password; password reset by OTP removes the lock. **20** failed attempts per IP in 15 min → `429 RATE_LIMITED`.
7. Password reset revokes all refresh tokens of the user, deletes all devices, sets `password_changed_at`, and returns a new session.
8. Mobile stores tokens only in `flutter_secure_storage` (Keychain / Keystore).

### 6.5 Profile and onboarding

1. `displayName`: optional; when set, 2–60 chars after trim; letters, spaces, `-`, `'`, `.`; collapses multiple spaces. Empty string → `null` (cleared).
2. `sectors`: array of 0–10 unique codes: `manicure, hair_cut, hair_color, eyelash, cosmetology, massage, makeup, barber, tattoo, other` (D-41).
3. `locale`: `az | ru | en`, default `az`; set at registration from the app language, changed in Settings via `PATCH /v1/me`. Used for push texts.
4. `timezone`: always `Asia/Baku` in R1 (not editable).
5. `onboardingCompletedAt`: `null` until the client sends `onboardingCompleted=true`; cannot be reset.
6. Greeting rule (D-20): Home uses the first word of `displayName`; if `null`, greeting without a name.

### 6.6 Slug and public link

1. Public link format: `https://{WEB_DOMAIN}/<slug>` = `https://sheasy.az/<slug>`. Web redirects it to `https://sheasy.az/<locale>/<slug>` with 307 (locale from `NEXT_LOCALE` cookie, else `Accept-Language` among az/ru/en, else `az`). `/{locale}/{slug}` is the canonical URL (D-41).
2. Format: 3–30 chars, regex `^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$` (lowercase latin, digits, single hyphens, no leading / trailing hyphen). Input is lower-cased before validation.
3. Reserved (cannot be taken, `400 SLUG_RESERVED`): `az, ru, en, api, app, www, admin, root, blog, legal, privacy, terms, support, help, faq, about, contact, pricing, qiymet, tseny, login, logout, register, signup, signin, account, settings, booking, book, bookings, master, masters, usta, sheasy, static, assets, public, images, img, cdn, mail, status, docs, dashboard, null, undefined, birbank, kapitalbank, kapital, official, rasmi`, and any slug starting with `sheasy-` or `support-` (anti-impersonation, D-48).
4. Uniqueness: global, across current **and historical** slugs (a slug once used is never given to another master, even after account deletion).
5. Initial slug at registration: `usta-` + 6 random chars `[a-z0-9]` (e.g. `usta-k3f9x2`), flag `slugCustomized=false`.
6. Auto-regeneration: when `displayName` is set and the current slug is still the random initial one (`slugCustomized=false` and slug matches `^usta-[a-z0-9]{6}$`), backend generates a slug from the name: transliterate (AZ: `ə→e, ı→i, i̇→i, ö→o, ü→u, ş→s, ç→c, ğ→g`; RU Cyrillic: `а→a б→b в→v г→g д→d е→e ё→yo ж→zh з→z и→i й→y к→k л→l м→m н→n о→o п→p р→r с→s т→t у→u ф→f х→kh ц→ts ч→ch ш→sh щ→shch ъ→'' ы→y ь→'' э→e ю→yu я→ya`), lower-case, every other char → `-`, collapse hyphens, trim, cut to 30. If the result is invalid, reserved or taken, append `-2` … `-99`; if still taken or reserved, keep the random slug. Later name changes never change the slug automatically.
7. Manual change: `PUT /v1/me/profile/slug`; sets `slugCustomized=true`; max **3 changes per rolling 30 days** (`429 SLUG_CHANGE_LIMIT`); auto-regeneration does not count.
8. Old slugs keep working: public API returns the master with `slug` = current; web issues 308 redirect from old to current slug.
9. Availability check: `GET /v1/me/profile/slug-availability?slug=` → `{slug, available, reason}`; rate limit 30 requests / min / user.
10. Public page cache: after account deletion or switching booking off, the page may still be served from cache for up to 60 s (ISR revalidate); accepted (D-48 review, low). Booking POST always re-checks and fails correctly.

### 6.7 Booking readiness

The public page accepts bookings only when **all** are true (`bookingReadiness.ready`):

| Code in `missing[]` | Condition |
|---|---|
| `display_name` | `displayName` is not null |
| `services` | ≥ 1 service with `isActive=true` and not deleted |
| `working_hours` | ≥ 1 weekday with `isWorking=true` |
| `booking_disabled` | `bookingEnabled=true` (default `true`) |

Days off do not affect readiness (a master on vacation stays "ready"; the dates simply have no slots).

When not ready: public profile returns `200` with `bookingAvailable=false` and `services=[]`; slots and bookings return `409 BOOKING_UNAVAILABLE`.

### 6.8 Services

1. `name`: 1–60 chars after trim; unique per master, case-insensitive, among non-deleted services (`409 SERVICE_NAME_EXISTS`).
2. `durationMinutes`: integer 15–480, multiple of 5.
3. `priceAmount`: decimal string `^\d{1,5}(\.\d{1,2})?$`, value 0.00–10000.00; `currency` always `AZN`.
4. `isActive`: default `true`. Inactive → hidden from public page and from the create-appointment picker; still listed in Settings.
5. Delete = soft delete (`deleted_at`); hidden everywhere; appointments keep their snapshot.
6. No limit on the number of services per master (D-45). The error code `SERVICE_LIMIT_REACHED` does not exist.
7. Sorting: by `createdAt` ascending (public page and lists).

### 6.9 Work schedule (D-43)

The schedule has three parts: weekly working hours, breaks inside working hours, and days off by date. Effective working time of a local date `D`:

```
if D is inside any day-off range of the master → no working time
else if weekday(D) is not a working day → no working time
else → [start, end) of weekday(D) minus every break [bStart, bEnd) of weekday(D)
       = 1 to 4 disjoint working intervals
```

#### 6.9.1 Weekly working hours and breaks

1. Weekday `1`=Monday … `7`=Sunday; local time Asia/Baku. Each weekday is either non-working (`isWorking=false`) or working with one working period `start–end` and 0–3 breaks.
2. All times `HH:mm` on a 15-minute grid (`mm ∈ {00,15,30,45}`), `00:00 ≤ start < end ≤ 23:45`. No overnight periods.
3. Breaks: each `bStart < bEnd`; strictly inside the working period: `start < bStart` and `bEnd < end`; breaks of one day do not overlap (`prev.bEnd ≤ next.bStart` after sorting; touching breaks are allowed and stored separately). Max **3** breaks per day — ⚠️ Assumption (Nigar) Q-58.
4. Non-working day carries no times and no breaks.
5. `PUT /v1/me/working-hours` replaces the whole week atomically, under the per-master lock; weekdays missing from `days` = non-working. Response always has 7 days sorted, breaks sorted by start.
6. Onboarding default proposal shown in UI (not saved until the master confirms): Mon–Sat 10:00–19:00, no breaks, Sunday non-working.
7. Errors: `400 WORKING_HOURS_INVALID` with `details.weekday`, `details.reason`, and `details.breakIndex` (0-based, after sorting by start) for break errors. `reason ∈ {duplicate_weekday, not_on_grid, start_not_before_end, hours_required, hours_on_day_off, too_many_breaks, break_start_not_before_end, break_outside_hours, break_overlap}`.

#### 6.9.2 Days off

1. A day off is a date range `startDate..endDate` (local dates, inclusive); a single day has `startDate = endDate`. Optional `label` 0–60 chars after trim (e.g. «Məzuniyyət»), visible only to the master; empty → `null`.
2. On create: `startDate ≥ today`; `endDate ≥ startDate`; `endDate − startDate ≤ 365` days; `endDate ≤ today + 365`. Errors: `400 DAY_OFF_INVALID` with `details.reason ∈ {start_in_past, end_before_start, too_long, beyond_horizon}`.
3. On update (`PATCH`): the same rules apply to the resulting range, except that `startDate` may stay in the past if it is not changed (ongoing vacation). Changing `startDate` to a past date → `reason=start_in_past`.
4. Ranges of one master must not overlap (inclusive dates; adjacent ranges like 01–05 and 06–10 are allowed) → `409 DAY_OFF_OVERLAP` with `details.conflictingDayOffId`.
5. Technical cap (not commercial, D-45): at most **100** current or future ranges (`endDate ≥ today`) per master → `422 DAY_OFF_LIMIT`.
6. Ended ranges (`endDate < today`) are kept until account deletion but are not returned by `GET`, and `PATCH`/`DELETE` on them → `404 NOT_FOUND`.
7. Deleting an ongoing range is allowed (the master returns early); dates from today become working again by the weekly schedule.
8. All writes take the per-master lock (same as booking creation), so a booking cannot slip into a day off being created.

#### 6.9.3 Schedule conflicts (existing appointments vs. a changed schedule)

1. Schedule changes **never** cancel, move or modify existing appointments (D-43).
2. A **conflict** is an appointment with `status = scheduled`, `startsAt ≥ now`, whose local start date `D` is in the requested range, and which:
   - `reason = day_off` — `D` is inside a day-off range; or else
   - `reason = outside_working_hours` — the appointment `[startsAt, endsAt)` is not fully inside one effective working interval of `D` (non-working weekday, before start, after end, or overlapping a break).
3. Conflicts are computed on request by `GET /v1/me/schedule-conflicts?from&to` (default `from = today`, `to = today + 365`; `from ≥ today`, `to ≥ from`, `to − from ≤ 365`). Any source (manual and online) is included: manual appointments created on purpose outside working hours also appear — the list is informational, it has no "dismiss" in R1 (⚠️ Assumption, Nigar, Q-59).
4. Response: `total` (all conflicts in range) and `items` — the first 100 sorted by `startsAt` asc, each with appointment id, times, service name, source, client (id, name, phone) and `reason`.
5. Mobile calls it after a successful `PUT /v1/me/working-hours` (default range), after a successful create/update of a day off (range = the day off, `from` clipped to today), and when the Work schedule screen opens (default range, to show the banner).
6. No push and no message to clients about conflicts (D-32). Client contact is by the master («Zəng et»).
7. Manual appointment create/edit on a day off, in a break or outside working hours is allowed without warning (§6.10 rule 5).

### 6.10 Appointments

1. Statuses: `scheduled` («Gözlənilir»), `completed` («Tamamlandı»), `cancelled` («Ləğv edildi»), `no_show` («Gəlmədi»). New appointments are always `scheduled`.
2. Allowed transitions (`POST /v1/appointments/{id}/status`):

   | From \ To | scheduled | completed | no_show | cancelled |
   |---|---|---|---|---|
   | scheduled | — | yes, if `startsAt ≤ now` | yes, if `startsAt ≤ now` | yes |
   | completed | yes | — | yes | no |
   | no_show | yes | yes | — | no |
   | cancelled | no | no | no | — |

   Other → `409 INVALID_STATUS_TRANSITION`. No automatic status changes in R1 (a past `scheduled` stays `scheduled` until the master marks it) (D-41).
3. Snapshot fields copied at creation and editable only by the master: `serviceName`, `durationMinutes`, `priceAmount`. If `serviceId` is given, missing snapshot fields default from the service. If `serviceId` is absent, `serviceName` and `durationMinutes` are required, `priceAmount` defaults to `0.00`.
4. `endsAt = startsAt + durationMinutes`; `startsAt` must be on a 5-minute boundary (manual) and 15-minute grid (online).
5. Manual create / edit: overlap with any non-cancelled appointment of the master → `409 APPOINTMENT_OVERLAP` with `details.conflicts[]`, unless the request has `allowOverlap=true`. Outside working hours, inside a break or on a day off is allowed without warning.
6. Manual `startsAt` range: from now − 365 days to now + 365 days (`400 VALIDATION_ERROR`).
7. Edit (`PATCH`) only for `scheduled` (`409 APPOINTMENT_NOT_EDITABLE`).
8. Client on create: either `clientId` (must belong to the master) or `client {name, phoneNumber?}` → find-or-create (§6.11). Exactly one of them (`400 VALIDATION_ERROR`).
9. `notes`: 0–500 chars. Never included in push or logs.
10. `source`: `manual` (created in app) or `online` (created by public booking); immutable.
11. List range: `from`/`to` local dates (`YYYY-MM-DD`), `to − from ≤ 62 days`; default sort `startsAt` asc.
12. Appointments are never hard-deleted in R1 (except with account deletion). There is no client-side cancel (D-44).

### 6.11 Clients

1. Client = person in one master's book. Uniqueness: `(master_id, phone_number)` when phone is present.
2. Find-or-create on appointment create (manual and online): if phone given and a client with this phone exists → link it; **the existing client name is not overwritten**; for online bookings the entered name is stored on the appointment as `bookedName` when it differs. Otherwise create a client (name, phone or `null`).
3. Without phone: always a new client (no dedup by name).
4. Edit: `name` (2–60 chars), `phoneNumber` (nullable, `+994` + 9 digits, unique per master → `409 CLIENT_PHONE_EXISTS`), `notes` (0–1000 chars).
5. Derived fields: `visitsCount` = number of `completed` appointments; `lastVisitAt` = max `startsAt` of `completed`; `nextAppointmentAt` = min `startsAt` of `scheduled` in the future; `totalSpentAmount` = sum of `priceAmount` of `completed`.
6. List order: `lastActivityAt` desc = max(`lastVisitAt`, latest appointment `createdAt`). Search `query` (1–60 chars): case-insensitive substring of name, or, if `query` contains ≥ 3 digits, substring of phone digits. Pagination `page` (0-based), `size` default 20, max 100.
7. The query string of `GET /v1/clients` is never written to application access logs (it contains names / phone digits) (D-48).
8. No limit on the number of clients (D-45).

### 6.12 Free slot calculation (online booking)

Constants (R1, not configurable unless stated) (D-41):

| Name | Value |
|---|---|
| `SLOT_STEP` | 15 min |
| `MIN_LEAD_TIME` | 60 min |
| `BOOKING_HORIZON` | local dates from today to today + 30 days inclusive |
| `bufferMinutes` | master setting ∈ {0, 5, 10, 15, 20, 30}, default 0 |

Algorithm for service `s` (duration `d`) and local date `D` in master timezone `Asia/Baku`:

1. If `D` is outside the horizon → no slots.
2. If `D` is inside any day-off range of the master → no slots.
3. If weekday(`D`) is non-working → no slots. Otherwise take the **effective working intervals** of `D` = working period minus breaks (§6.9).
4. Take **blocking appointments**: all master appointments with `status ≠ cancelled` that intersect day `D` (any source, inside or outside working hours).
5. For each effective interval `[S, E)`: candidates `t = S, S+15, S+30, …` while `t + d ≤ E` (service must fit fully inside one interval — it never spans a break; buffer does not need to fit before `E` or before a break).
6. Candidate `t` is free iff `t ≥ now + MIN_LEAD_TIME` and for every blocking appointment `A`: **not** (`t < A.endsAt + b` and `A.startsAt < t + d + b`), where `b = bufferMinutes`. Breaks are not appointments: the buffer is not applied around breaks.
7. Result: sorted unique list of free `t`.

Booking creation repeats steps 1–6 for the requested `startsAt` **inside a transaction holding a per-master lock** (`SELECT … FROM master_profiles WHERE id = ? FOR UPDATE`). If `startsAt` is not one of the computed free candidates → `409 SLOT_UNAVAILABLE`.

Example 1: hours 10:00–14:00, no breaks, service 60 min, existing appointment 11:00–12:00, now far in the past. With buffer 15: free = `12:15, 12:30, 12:45, 13:00`. With buffer 0: free = `10:00, 12:00, 12:15, 12:30, 12:45, 13:00`.
Example 2: hours 10:00–18:00, break 13:00–14:00, service 60 min, no appointments: free = `10:00 … 12:00` (step 15, 9 slots) and `14:00 … 17:00` (13 slots); `12:15` is not offered because it would overlap the break. More test vectors are in BOOKING-01.

### 6.13 Public booking — validation, limits, anti-spam (D-48)

Request fields: `serviceId`, `startsAt`, `clientName`, `clientPhone`, `consentAccepted`, `locale`, `website` (honeypot), `captchaToken` (when required). Headers: `Idempotency-Key` (UUID, required), `X-Device-Id` (UUID, required; generated by the web page, kept in `localStorage` key `sheasy_device_id`).

1. `clientName`: 2–60 chars after trim, Unicode letters, spaces, `-`, `'`, `.`; no digits, no `http`, no `@`.
2. `clientPhone`: §6.1 rule 3 (mobile prefixes).
3. `consentAccepted` must be `true` (`400 CONSENT_REQUIRED`); backend stores consent time, `privacyPolicyVersion` (config `PRIVACY_POLICY_VERSION`) and the page `locale` (which language version of the text was shown). One version id covers the AZ, RU and EN texts of the policy. Consent text states: data goes to the master, the operator is Sheasy, data is stored on servers in the EU, with a link to the Privacy Policy (§9 `web_consent`; final wording by the lawyer, Q-56).
4. Honeypot `website` non-empty → `422 BOOKING_REJECTED`, nothing created, event counted in metrics.
5. Idempotency: same `Idempotency-Key` + same body within 24 h → same `201` response, no second appointment, no captcha re-check; same key + different body → `409 IDEMPOTENCY_CONFLICT`.
6. Limits (D-48):

   | # | Limit | Value | Counted |
   |---|---|---|---|
   | L1 | Active future online bookings per client phone (hash) per master | 2 | successful bookings, `status = scheduled`, `startsAt > now` |
   | L2 | Online bookings per client phone (hash), all masters, rolling 24 h | 5 | successful bookings |
   | L3 | Online bookings per `X-Device-Id` (hash), all masters, rolling 24 h | 5 | successful bookings |
   | L4 | Booking POSTs per IP | 10 / 60 min and 30 / 24 h | all attempts |
   | L5 | Online bookings per master, rolling 24 h | **20** | successful bookings; reaching it raises a `WARN` event `booking_master_daily_limit` (master id only) routed to the team alert channel |
   | L6 | Public GET (profile, slots) per IP | 120 / min | all requests (SSR requests with a valid internal key are counted separately, rule 11) |
   | L7 | Online bookings per (IP hash, master), rolling 24 h | **3** | successful bookings |

7. **One public answer for any booking limit**: L1, L2, L3, L4, L5, L7 on `POST …/bookings` → `429 BOOKING_LIMIT_REACHED`, **no `details`**, `Retry-After: 3600` (constant, so the header does not reveal the limit type), one generic text `web_limit_generic`. The limit type goes only to logs and metric `booking_limit_total{limit=L1…L7}`. L6 on GET → `429 RATE_LIMITED` with real `Retry-After`.
8. The client phone used for limits is stored only as `client_phone_hash` = HMAC-SHA256(`HMAC_SECRET`, E.164 phone), 64 hex chars; the raw phone is stored only in the master's `clients` row. IP and device id are stored only as HMAC-SHA256 hashes (`ip_hash`, `device_hash`), nulled after 90 days.
9. **CAPTCHA (Cloudflare Turnstile) is built in and off by default**: backend flag `BOOKING_CAPTCHA_ENABLED` (default `false`). When `true`: `PublicMaster.captchaRequired = true`, the web page renders the Turnstile widget, and `POST …/bookings` requires `captchaToken`; missing, invalid, expired or unverifiable (siteverify error or timeout 3 s) → `400 CAPTCHA_INVALID` (fail closed — ⚠️ Assumption, Leyla, Q-60). When `false`: `captchaToken` is ignored. Switching the flag needs no release (env change + restart); pages already open get `400 CAPTCHA_INVALID`, re-fetch the profile and show the widget.
10. Errors on the public API never reveal other clients' data, whether a phone exists in the master's book, or which limit was hit.
11. **Server-side web requests**: the Next.js server calls `GET /v1/public/masters/{slug}` with header `X-Internal-Key` = secret `WEB_INTERNAL_KEY` (≥ 32 random bytes). A matching key (constant-time compare) puts the request into a separate bucket of **600 / min** (whole web server, not per IP) instead of L6. A missing or wrong key → normal per-IP L6 (no error). The key exists only in server-side env (never `NEXT_PUBLIC_*`, never in the browser bundle) and is never logged. `X-Internal-Key` is not in the CORS allowed headers.
12. Client IP for all IP-based limits is derived per §8 rule 7 (trusted proxy).
13. No client self-cancel / reschedule endpoint or link (D-44); the confirmation shows the master's phone.

### 6.14 Push (D-32, D-48)

1. Only event in R1: `booking.created` (online booking created) → all registered devices of the master. No push for actions made by the master, no push about schedule conflicts.
2. Text in master `locale`; client name (≤ 30 chars) and service name only; no phone, no notes, no price in payload.
3. Android: `android.notification.visibility = PRIVATE`, channel `bookings` with lock-screen visibility private — on a secure lock screen the content is hidden until unlock. iOS: no change (system "Show Previews: When Unlocked" by default).
4. Delivery asynchronous after DB commit; FCM `ttl` 24 h, priority high; 3 retries with backoff 2 s / 10 s / 60 s on 5xx/timeouts; token removed on `UNREGISTERED` / `INVALID_ARGUMENT`. Booking success does not depend on push.
5. Full matrix: `specs/push-matrix.md`.

### 6.15 Account deletion (D-46)

1. `DELETE /v1/me` with `{password}` (NFC-normalized) → `204`. Wrong password → `401 INVALID_CREDENTIALS` (counts toward login lockout). One confirmation in the UI (warning + password + button), no second dialog.
2. Immediately and irreversibly deletes: user, master profile, services, working days and breaks, days off, appointments, clients, online booking metadata, devices; revokes all sessions. Slugs remain in `master_slugs` with `master_id = NULL` (reserved, never reused). No grace period, no restore, no export.
3. Phone can be registered again right after deletion.
4. Data remains only in encrypted database backups for ≤ 30 days (§8 rule 10); this period is stated in the Privacy Policy (D-46).
5. Mobile deletes local encrypted caches and the cache key (§8 rule 9).

### 6.16 Master acceptance of Terms and Privacy Policy (D-48)

1. Documents: Terms of Use and Privacy Policy, published at `https://{WEB_DOMAIN}/{locale}/legal/terms` and `/{locale}/legal/privacy` before public release (Q-56). Versions are backend config `TERMS_VERSION` and `PRIVACY_POLICY_VERSION`, format `YYYY-MM-DD` (date of the version), one version id per document for all three languages.
2. `POST /v1/auth/verify-otp` returns `legal {termsVersion, privacyPolicyVersion}`; mobile shows on the password step: «Davam etməklə İstifadə şərtləri və Məxfilik siyasəti ilə razılaşırsınız» with links (in-app browser).
3. `POST /v1/auth/register` requires `acceptedTermsVersion` and `acceptedPrivacyPolicyVersion` equal to the current config values; otherwise `400 LEGAL_VERSION_MISMATCH` with `details.termsVersion`, `details.privacyPolicyVersion` (current); mobile shows `err_legal_version` and the updated line, then the master taps «Davam et» again.
4. Stored on `users`: `terms_accepted_at`, `terms_version`, `privacy_policy_version`. Never changed in R1 (re-acceptance flow is out of scope).

## 7. Edge cases

| # | Case | Expected behaviour |
|---|---|---|
| E1 | Time zone | All timestamps stored as `timestamptz` (UTC). Server computes days, working hours, breaks, days off and slots in `Asia/Baku` (UTC+4, no DST). API responses use UTC `Z`; slots also return `localTime` (`HH:mm`) and `date`. Web and mobile render in Asia/Baku regardless of device time zone; web shows «Bakı vaxtı ilə» if device tz differs. |
| E2 | Day boundary | Local date `D` = `[D 00:00, D+1 00:00)` Asia/Baku = `[D-1 20:00Z, D 20:00Z)`. Calendar `from/to` and day-off dates are local dates. |
| E3 | Two clients take the same slot | Per-master lock: first gets `201`, second `409 SLOT_UNAVAILABLE`; web refetches slots. |
| E4 | Lead time passes while client fills the form | `409 SLOT_UNAVAILABLE`. |
| E5 | Double tap / network retry on booking | Same `Idempotency-Key` → same `201`, one appointment, one push. |
| E6 | Master cancels an online booking | Slot frees immediately; client not notified (D-32); app shows hint + «Zəng et». |
| E7 | Master edits time of an online booking | Allowed (agreed by phone); overlap rules as manual; client not notified. |
| E8 | Master changes working hours, breaks, or buffer after bookings exist | Existing appointments untouched; only future slots change; mobile shows the conflicts list (§6.9.3). |
| E9 | Service edited, deactivated or deleted after booking | Appointment snapshot unchanged; booking with an inactive/deleted service → `404 SERVICE_NOT_FOUND`. |
| E10 | Master switches booking off between page load and submit | `409 BOOKING_UNAVAILABLE`; page shows «Usta hazırda online qeyd qəbul etmir». |
| E11 | Slug changed after link was shared | Old link redirects (308) to new slug. |
| E12 | Account deleted | Public page and API: `404 MASTER_NOT_FOUND`; web page «Səhifə tapılmadı» (cached page may live ≤ 60 s, §6.6 rule 10). |
| E13 | Online client phone already in master's book with another name | Client name kept; appointment `bookedName` = entered name; app shows «Online adı: …» in detail. |
| E14 | Client books with the master's own phone (testing) | Allowed; counts in limits. |
| E15 | Manual appointment crossing midnight | Allowed; shown on the start date only in calendar. Online slots never cross midnight (periods end ≤ 23:45). |
| E16 | No push permission / no devices / FCM down | Booking succeeds; master sees it in the calendar on next refresh (pull-to-refresh and on app resume). |
| E17 | Master logged in on 2 devices | Both receive push; logout on one removes only its device token. |
| E18 | Refresh token expired (30 days idle) | `401 INVALID_REFRESH_TOKEN` → mobile clears tokens and encrypted caches and opens Login with phone prefilled. |
| E19 | Registration interrupted after OTP | `verificationToken` expires after 15 min; user restarts from phone step. |
| E20 | Onboarding interrupted | On next start, if `onboardingCompletedAt = null`, onboarding resumes at Sector step. |
| E21 | Slots requested for past date or > horizon | `400 VALIDATION_ERROR` for past `from`; dates beyond horizon return empty `slots`. |
| E22 | Master has manual appointment outside working hours, in a break, or on a day off | Still blocks overlapping online slots (§6.12 step 4); appears in schedule conflicts. |
| E23 | Status change to completed for a future appointment | `409 INVALID_STATUS_TRANSITION`. |
| E24 | Master adds many services | Allowed without limit (D-45). |
| E25 | Concurrent schedule update and booking | Booking transaction reads working hours, breaks and days off under the same per-master lock; `PUT /working-hours` and day-off writes also take the lock; the booking either sees the old schedule completely or the new one. |
| E26 | Day off created on dates with existing appointments | Day off saved (`201`); appointments stay `scheduled`; conflicts list shows them with `reason=day_off`; no message to clients. |
| E27 | Day off created for today | Allowed; today's remaining slots disappear immediately (slots are `no-store`). |
| E28 | Client loaded slots, master adds a day off, client submits | `409 SLOT_UNAVAILABLE` (re-check under lock). |
| E29 | Vacation covers the whole 30-day horizon | Page loads normally (`bookingAvailable=true`); all dates disabled; web shows «Yaxın 30 gündə boş vaxt yoxdur»; reason not shown. |
| E30 | Master deletes an ongoing vacation | Allowed (`204`); slots from today reappear by the weekly schedule. |
| E31 | Overlapping day-off ranges | `409 DAY_OFF_OVERLAP`; adjacent ranges allowed. |
| E32 | Break makes a long service impossible | E.g. hours 10:00–18:00, break 13:00–14:00, service 300 min: before break 3 h, after break 4 h → no slots that day; the page shows the date disabled. |
| E33 | Turnstile switched on during an attack while pages are open | Submit → `400 CAPTCHA_INVALID`; web re-fetches profile (`captchaRequired=true`), shows widget, keeps form data. |
| E34 | Any booking limit hit | Same `429 BOOKING_LIMIT_REACHED` body and `Retry-After: 3600` for every limit; text `web_limit_generic`. |
| E35 | Password typed with a different Unicode composition of «ə» / «İ» on another keyboard | NFC normalization → same hash → login succeeds. |
| E36 | Refresh retried after a network drop within 30 s | New pair issued, sessions not revoked (§6.4 rule 4). |

## 8. Non-functional and security requirements (D-48, `docs/SECURITY.md`)

1. API p95 latency ≤ 300 ms for reads, ≤ 500 ms for booking POST at 10 rps (R1 load target).
2. Public profile response cacheable: `Cache-Control: public, max-age=60`; slots: `no-store`; schedule conflicts: `no-store`.
3. CORS for public endpoints: `https://{WEB_DOMAIN}` (prod `https://sheasy.az`), the staging web host, `http://localhost:3000` (dev only). Allowed headers: `Content-Type, Idempotency-Key, X-Device-Id`. Authenticated endpoints: no CORS (mobile only).
4. All errors use `ErrorResponse` `{code, message, details?, traceId}`; no stack traces.
5. All IDs are UUIDv4.
6. Logging: never passwords, OTP codes, any tokens (access, refresh, verification, FCM, captcha), `X-Internal-Key`, `X-Device-Id`, `Idempotency-Key` values, notes, client names, raw IPs (only `ipHash`), query string of `/v1/clients`; phones only masked (§6.1 rule 5). Sentry: `sendDefaultPii=false`, scrubbing of the same fields, EU region if the plan allows (checked at account creation, D-39).
7. **Client IP behind proxies**: `TRUSTED_PROXY_HOPS` is required configuration in every environment (no default in `prod`/`stg` profiles; the app fails to start without it). The client IP is the entry of `X-Forwarded-For` at position (number of entries − `TRUSTED_PROXY_HOPS`). If Cloudflare proxy is in front, `CF-Connecting-IP` is used only when the request comes from a configured Cloudflare IP range. A test on each environment proves that a request with a spoofed `X-Forwarded-For: 1.2.3.4` is not attributed to `1.2.3.4` (R1-06).
8. HTTP headers — API: `Strict-Transport-Security: max-age=31536000; includeSubDomains`, `X-Content-Type-Options: nosniff`, `Cache-Control: no-store` on all authenticated responses. Web: CSP with nonces (no `unsafe-inline` for scripts; `script-src`/`frame-src` allow `https://challenges.cloudflare.com` for Turnstile), `frame-ancestors 'none'`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Content-Type-Options: nosniff`, HSTS; no third-party scripts or analytics collecting name or phone (Turnstile script is loaded only when `captchaRequired=true`).
9. **Data on the phone**: Hive boxes with client or appointment data are encrypted (`HiveAesCipher`, 256-bit key in `flutter_secure_storage`), deleted together with the key on logout, session expiry (`INVALID_REFRESH_TOKEN`) and account deletion. Android: `android:allowBackup="false"` and data-extraction rules excluding all app data from cloud backup and device transfer. iOS: default data-protection class `NSFileProtectionCompleteUntilFirstUserAuthentication` (⚠️ Assumption, Leyla, Q-60). Network logging only in debug builds; release builds have no `debugPrint` output and no Dio logging interceptor.
10. **Backups** (R1-06, Qabil): external database dumps are encrypted before upload (`age` or `gpg`; private key only in the secret store / password manager, never in the repo), never stored as CI artifacts and never printed to logs, stored in the EU, deleted automatically after ≤ 30 days. Provider PITR (3 days) is accepted. Redis has no persistent dumps outside the provider.
11. Idempotency records (`idem:booking:*`, 24 h) contain the client name and the master phone; their values are never logged.

### 8.1 Checklist for R1-06 (Qabil) — required before the first public deploy

- [ ] `TRUSTED_PROXY_HOPS` set per environment; spoofed `X-Forwarded-For` test green on staging and production.
- [ ] `SMS_DAILY_CAP` set (300); `sms_daily_cap` and `booking_master_daily_limit` events delivered to the team alert channel.
- [ ] `WEB_INTERNAL_KEY` generated (≥ 32 random bytes), stored in backend and web server-side secrets; absent from the browser bundle.
- [ ] `BOOKING_CAPTCHA_ENABLED=false`, `TURNSTILE_SECRET_KEY` and `NEXT_PUBLIC_TURNSTILE_SITE_KEY` configured (Cloudflare account — Tural, D-39); a staging run with the flag `true` passes the booking happy path.
- [ ] Backups encrypted, EU, ≤ 30 days retention, not in CI artifacts or logs.
- [ ] Whether the hosting platform's HTTP logs record query strings is checked; if yes, reported to Nigar (then `/v1/clients` search moves to a request body).
- [ ] `ALLOWED_MOBILE_PREFIXES` verified against an official operator / regulator source.
- [ ] Domains: `sheasy.az` (web), `api.sheasy.az` (API); `sheasy.com`, `www.sheasy.com`, `www.sheasy.az` → `308` to `https://sheasy.az` with path and query.
- [ ] Sentry: `sendDefaultPii=false`, scrubbing, EU region if available.

## 9. Localization — key user-facing texts

| Key | AZ | RU | EN |
|---|---|---|---|
| `err_phone_registered` | Bu nömrə artıq qeydiyyatdan keçib. Daxil olun | Этот номер уже зарегистрирован. Войдите | This number is already registered. Log in |
| `err_phone_not_allowed` | Yalnız Azərbaycan mobil nömrələri qəbul edilir | Принимаются только мобильные номера Азербайджана | Only Azerbaijani mobile numbers are accepted |
| `err_otp_invalid` | Kod yanlışdır | Неверный код | Incorrect code |
| `err_otp_expired` | Kodun vaxtı bitib. Yenidən göndərin | Срок действия кода истёк. Отправьте снова | The code has expired. Send again |
| `err_otp_attempts` | Çox sayda cəhd. 5 dəqiqə sonra yenidən cəhd edin | Слишком много попыток. Повторите через 5 минут | Too many attempts. Try again in 5 minutes |
| `err_otp_send_limit` | SMS limiti bitib. Bir saat sonra yenidən cəhd edin | Лимит SMS исчерпан. Повторите через час | SMS limit reached. Try again in an hour |
| `err_rate_limited` | Çox sayda sorğu. Sonra yenidən cəhd edin | Слишком много запросов. Попробуйте позже | Too many requests. Try again later |
| `err_invalid_credentials` | Nömrə və ya şifrə yanlışdır | Неверный номер или пароль | Incorrect number or password |
| `err_login_locked` | Çox sayda cəhd. 15 dəqiqə sonra yenidən cəhd edin | Слишком много попыток. Повторите через 15 минут | Too many attempts. Try again in 15 minutes |
| `err_password_policy` | Şifrə ən azı 8 simvol, 1 hərf və 1 rəqəmdən ibarət olmalıdır | Пароль: минимум 8 символов, 1 буква и 1 цифра | Password: at least 8 characters, 1 letter and 1 digit |
| `err_password_too_long` | Şifrə çox uzundur. Daha qısa şifrə seçin | Пароль слишком длинный. Выберите короче | The password is too long. Choose a shorter one |
| `err_password_common` | Bu şifrə çox sadədir. Başqa şifrə seçin | Этот пароль слишком распространён. Выберите другой | This password is too common. Choose another |
| `err_password_contains_phone` | Şifrədə telefon nömrəniz olmamalıdır | Пароль не должен содержать ваш номер телефона | The password must not contain your phone number |
| `legal_accept` | Davam etməklə {terms} və {privacy} ilə razılaşırsınız | Продолжая, вы принимаете {terms} и {privacy} | By continuing, you accept the {terms} and {privacy} |
| `legal_terms` | İstifadə şərtləri | Условия использования | Terms of Use |
| `legal_privacy` | Məxfilik siyasəti | Политику конфиденциальности | Privacy Policy |
| `err_legal_version` | Şərtlər yeniləndi. Zəhmət olmasa yenidən baxın | Условия обновились. Пожалуйста, ознакомьтесь снова | The terms have been updated. Please review them again |
| `strength_weak/fair/good/strong` | Zəif / Orta / Yaxşı / Güclü | Слабый / Средний / Хороший / Сильный | Weak / Fair / Good / Strong |
| `err_service_exists` | Bu adda xidmət artıq var | Услуга с таким названием уже есть | A service with this name already exists |
| `schedule_title` | İş qrafiki | График работы | Work schedule |
| `wh_break` | Fasilə | Перерыв | Break |
| `wh_break_outside` | Fasilə iş saatlarının içində olmalıdır | Перерыв должен быть внутри рабочего времени | The break must be within working hours |
| `wh_break_overlap` | Fasilələr üst-üstə düşür | Перерывы пересекаются | Breaks overlap |
| `days_off_title` | İstirahət günləri | Выходные дни | Days off |
| `err_day_off_overlap` | Bu tarixlər artıq istirahət günlərinə daxildir | Эти даты уже входят в выходные | These dates are already in your days off |
| `conflicts_body` | {count} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın | {count, plural, one{# запись не попадает} few{# записи не попадают} other{# записей не попадают}} в новый график. Они не отменены — свяжитесь с клиентами | {count, plural, one{# appointment falls} other{# appointments fall}} outside your new schedule. They are not cancelled — contact the clients |
| `conflicts_banner` | {count} qeyd qrafikdən kənardadır | {count, plural, one{# запись} few{# записи} other{# записей}} вне графика | {count, plural, one{# appointment} other{# appointments}} outside your schedule |
| `appt_overlap_confirm` | Bu vaxtda artıq qeyd var. Yenə də saxlansın? | На это время уже есть запись. Всё равно сохранить? | There is already an appointment at this time. Save anyway? |
| `appt_cancel_online_hint` | Müştəriyə xəbər verin — Sheasy müştəriyə bildiriş göndərmir | Сообщите клиенту — Sheasy не отправляет клиенту уведомлений | Let the client know — Sheasy does not notify clients |
| `badge_online` | Online | Онлайн | Online |
| `status_scheduled/completed/cancelled/no_show` | Gözlənilir / Tamamlandı / Ləğv edildi / Gəlmədi | Ожидается / Завершено / Отменено / Не пришёл | Upcoming / Completed / Cancelled / No-show |
| `booking_link_title` | Online qeyd | Онлайн-запись | Online booking |
| `booking_not_ready` | Online qeyd üçün tamamlayın: | Для онлайн-записи заполните: | To enable online booking, complete: |
| `phone_shown_to_client` | Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir | Ваш номер показывается клиенту после записи | Your number is shown to the client after booking |
| `push_disabled_warning` | Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz | Уведомления выключены — вы можете пропустить новые записи | Notifications are off — you may miss new bookings |
| `web_book_cta` | Qeydiyyatı təsdiqlə | Подтвердить запись | Confirm booking |
| `web_booking_confirmed` | Qeydiyyatınız təsdiqləndi | Ваша запись подтверждена | Your booking is confirmed |
| `web_call_to_change` | Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin | Чтобы отменить или перенести, позвоните мастеру | To cancel or reschedule, call the master |
| `web_slot_taken` | Bu vaxt artıq tutulub. Başqa vaxt seçin | Это время уже занято. Выберите другое | This time is already taken. Choose another |
| `web_booking_unavailable` | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
| `web_no_slots_horizon` | Yaxın 30 gündə boş vaxt yoxdur | В ближайшие 30 дней свободного времени нет | No free time in the next 30 days |
| `web_limit_generic` | Qeyd limiti keçilib. Əlavə qeyd üçün ustaya zəng edin | Превышен лимит записей. Для новой записи позвоните мастеру | Booking limit reached. Call the master to book |
| `web_captcha_failed` | Yoxlama alınmadı. Yenidən cəhd edin | Проверка не пройдена. Попробуйте снова | Verification failed. Try again |
| `web_baku_time` | Bakı vaxtı ilə | По бакинскому времени | Baku time |
| `web_not_found` | Səhifə tapılmadı | Страница не найдена | Page not found |
| `web_consent` | Adımın və telefon nömrəmin qeydiyyat üçün ustaya ötürülməsinə və Sheasy tərəfindən Avropa İttifaqındakı serverlərdə saxlanmasına razıyam ([Məxfilik siyasəti]) | Я согласен(на) на передачу моего имени и телефона мастеру для записи и их хранение Sheasy на серверах в Европейском союзе ([Политика конфиденциальности]) | I agree that my name and phone number are shared with the master for this booking and stored by Sheasy on servers in the European Union ([Privacy Policy]) |
| `push_booking_title` | Yeni online qeyd | Новая онлайн-запись | New online booking |
| `push_booking_body` | {clientName} · {serviceName} · {date}, {time} | {clientName} · {serviceName} · {date}, {time} | {clientName} · {serviceName} · {date}, {time} |

Removed in this version: `err_service_limit` (D-45), `web_limit_per_master` (D-48 — revealed another person's bookings).

## 10. Decisions applied and open questions

### 10.1 Closed — applied in this version

| Was | Closed by | Result in spec |
|---|---|---|
| Q-30, Q-36, Q-38, Q-40, Q-44…Q-47 | D-41 | Registration order and 10 sectors; short link + localized redirect; slot constants; no auto-complete; tab 4 = Clients; reset + deletion in R1; tel: in Free; `traceId` |
| Q-31, Q-32, Q-33, Q-39, Q-41, Q-42 | D-48 | §6.1–6.4, §6.13, §6.14, §6.16, §8 |
| Q-34 | D-43 | §6.9 work schedule, §6.12 |
| Q-35 | D-44 | §3.2, §6.13 rule 13, US-C-01 |
| Q-15, Q-37 | D-45 | §2, §6.8 rule 6 |
| Q-43 | D-46 | §6.15 |
| Q-48 | D-47 | header «Domains», §6.6, §8.1 |

### 10.2 Open (new)

| # | Topic | Chosen (recommended) | Confirms |
|---|---|---|---|
| Q-57 | Special hours on a specific date (e.g. short Saturday) | Not in R1: only full non-working dates; partial day → switch booking off or manual appointment | Nigar |
| Q-58 | Breaks: max per day, position | 0–3 breaks per working day, strictly inside working hours, 15-min grid, no buffer around breaks | Nigar |
| Q-59 | Schedule conflicts | Never auto-cancel; list after save + banner on the schedule screen; includes manual appointments created on purpose outside hours; no "dismiss"; manual appointments on days off allowed without warning | Nigar |
| Q-60 | Security details chosen by the analyst | (a) refresh grace = re-rotate, not "same pair" (only hashes stored); (b) Turnstile fail-closed on siteverify error; (c) L4 on booking POST also returns the unified `BOOKING_LIMIT_REACHED`; constant `Retry-After: 3600`; (d) L1 counted by `client_phone_hash` + master instead of `clients.phone_number`; (e) iOS data protection class `CompleteUntilFirstUserAuthentication` (background push refresh); (f) Android private push may render as "Contents hidden" instead of the title, depending on OS | Leyla |
