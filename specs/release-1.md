# Release 1 (R1) — Specification

Status: draft for review · Author: Sergei (System & Business Analyst) · Date: 2026-11-28
Backlog: `docs/product/backlog.md` → R1-01
Decisions applied: D-20, D-22, D-25, D-28, D-29, D-30, D-31, D-32, D-33, D-34 (booking page: 30-second flow, no showcase), D-35 (`docs/product/decisions.md`)

Related contracts (must stay consistent with this document):

- API: `specs/api.openapi.yaml` (version 0.2.0)
- Data model: `specs/data-models.md`
- Push: `specs/push-matrix.md`
- Tasks: `specs/tasks/R1/README.md`

Domains: `{WEB_DOMAIN}` = public web host (booking page `https://{WEB_DOMAIN}/<slug>`), `{API_DOMAIN}` = API host (base `https://{API_DOMAIN}/v1`). ⚠️ Assumption (needs confirmation): the domain is not final — Tural chooses between `sheasy.az` and `sheasy.com` (most likely `sheasy.az` for booking links); `sheasy.app` will not be bought. Both values are backend/web configuration (`WEB_DOMAIN`, `API_DOMAIN` env vars), never hard-coded — Q-48.

Legend: `⚠️ Assumption (needs confirmation)` — chosen by the analyst, work continues on it, listed in `docs/product/open-questions.md` (Q-30…Q-48) with the person who must confirm it (Tural / Leyla / Nigar).

---

## 1. Goal

Put Sheasy in the hands of the first **100 masters** (D-28) with a product that is useful on day one:

1. The master runs their own appointment book on the phone (services, prices, working hours, calendar, clients).
2. The master shares one public link `{WEB_DOMAIN}/<slug>`; clients book themselves through it without any app or account, and the booking is confirmed automatically (D-29, D-31, D-33).
3. The master learns about each new online booking by push (D-32).

Success signal for R1 (product, not a release gate): a master registers, sets up at least one service and working hours, shares the link, and receives at least one online booking.

## 2. Tier model in R1

R1 ships **Free only** (D-25). There is no Pro, no paywall, no subscription check anywhere in R1.

| Capability | Free (R1) | Pro |
|---|---|---|
| Registration, login, password reset | Yes | not in R1 |
| Services with prices | Yes, max 50 active + inactive (not deleted) services per master | not in R1 |
| Working hours | Yes | not in R1 |
| Calendar (create / edit / cancel / statuses) | Yes, unlimited | not in R1 |
| Public booking link + online booking (auto-confirmed) | Yes (moved from Pro to Free by D-29) | not in R1 |
| Clients list (auto from appointments) | Yes, unlimited | not in R1 |
| Push to master about a new online booking | Yes (D-32) | not in R1 |
| Voice (STT), client reminders, SMS to client, analytics, expenses, payments | No | deferred (D-25, D-30) |

Backend still stores `users.subscription_tier = 'free'` (default) so Pro can be added later without a migration of existing rows. No endpoint in R1 reads it for gating.

## 3. Scope

### 3.1 In scope

| Area | What |
|---|---|
| Auth | Registration by phone `+994` → SMS OTP (6 digits) → password (D-22); login by phone + password; refresh; logout; password reset by OTP |
| Onboarding (D-20) | After password: sector (multi-select, skippable) → name «Adınız» (skippable) → working hours «İş saatları» (skippable) → welcome |
| Profile | Display name, sectors, language, public slug, online booking on/off, buffer between online bookings, account deletion |
| Services | Create / edit / deactivate / delete; name, duration, price in AZN |
| Working hours | Weekly schedule, up to 3 intervals per weekday |
| Calendar | Master creates, edits, cancels appointments, changes status (scheduled / completed / cancelled / no_show); week and month view (existing UI) |
| Public booking | Web page `{WEB_DOMAIN}/<slug>`: master name, services, free slots, form (name + phone, no OTP), auto-confirmation, confirmation screen |
| Clients | Auto-created from appointments (dedup by phone); list with search; detail with history; edit name / phone / notes |
| Push | FCM push to all master devices on a new online booking |

### 3.2 Out of scope (R1)

- Analytics, expenses, finance screen (release 2, D-30). Home weekly income card is hidden in R1 (see Q-44).
- Pro, paywall, subscriptions, payments, acquiring (D-25).
- Voice / STT, SHEASY long-press voice widget behaviour beyond the existing Free stub.
- SMS or push to clients; client reminders (D-32).
- Client self-cancel / reschedule via link (client calls the master) — ⚠️ Assumption, Q-35.
- Days off / holiday exceptions in working hours (master uses the «Online booking» switch instead) — ⚠️ Assumption, Q-34.
- Manual client creation without an appointment; client deletion; client merge.
- Profile photo / avatar upload (initials only).
- Phone number change, password change from Settings while logged in (reset by OTP covers it).
- Notification centre / bell list (bell is hidden in R1, see Q-44).
- Multi-employee salons, marketplace / master discovery, SEO landing, blog, pricing pages (web release is only the booking page + legal pages needed for consent).
- Service names in several languages; service ordering.
- CAPTCHA (kept as escalation option, see §9).

## 4. User stories and acceptance criteria

IDs: `US-M-NN` — master, `US-C-NN` — client. Each AC is binary. Detailed endpoint-level AC are in task files under `specs/tasks/R1/`.

### US-M-01 Register with phone

As a master, I want to register with my mobile number and a password, so that my data is protected and tied to my phone.

- [ ] Given a valid AZ mobile number not yet registered, when I tap «Davam et», then an SMS with a 6-digit code is sent and the OTP screen opens with a 60 s resend countdown.
- [ ] Given a number that is already registered, when I tap «Davam et», then I see «Bu nömrə artıq qeydiyyatdan keçib. Daxil olun» with a link to Login, and no SMS is sent.
- [ ] Given a correct code within 5 minutes, when 6 digits are entered, then the password step opens.
- [ ] Given 3 wrong codes, then the code is invalidated, the input is locked for 5 minutes, and the message «Çox sayda cəhd. 5 dəqiqə sonra yenidən cəhd edin» is shown.
- [ ] Given a password that meets D-22 (≥ 8 chars, ≥ 1 letter, ≥ 1 digit, ≤ 64 chars) and matching confirmation, when I tap «Davam et», then the account is created and I am logged in.
- [ ] Given a password without a digit or without a letter, then the button stays disabled and the rule hint is highlighted.

### US-M-02 Onboarding (D-20)

As a new master, I want a short optional setup, so that the app and my booking page are ready quickly.

- [ ] After the password step, the steps are shown in this order: Sector → Name «Adınız» → Working hours «İş saatları» → Welcome.
- [ ] Each of the three steps has «Keç» (skip); skipping saves nothing for that step.
- [ ] Given I entered a name, then the welcome screen and Home greet me by first word of the name; given I skipped it, then Home greets without a name («Sabahınız xeyir!»).
- [ ] Given I set working hours, then they are saved as my weekly schedule.
- [ ] Given I close the app during onboarding, when I open it again, then onboarding resumes from the Sector step; after Welcome it never shows again.

### US-M-03 Log in / log out / reset password

- [ ] Given a correct phone and password, when I tap «Daxil ol», then Home opens.
- [ ] Given a wrong phone or password, then I see «Nömrə və ya şifrə yanlışdır» (same text for both cases).
- [ ] Given 5 wrong passwords in 15 minutes, then login for this number is locked for 15 minutes with «Çox sayda cəhd. 15 dəqiqə sonra yenidən cəhd edin».
- [ ] Given I tap «Şifrəni unutmusunuz?», when I confirm my number by OTP and set a new password, then I am logged in, and all my other sessions are logged out.
- [ ] Given I tap «Çıxış» and confirm, then the session is revoked on the server, the device stops receiving push, and the Login screen opens.

### US-M-04 Manage services

- [ ] I can add a service with name (1–60 chars), duration (15–480 min, step 5) and price (0–10 000 AZN, up to 2 decimals).
- [ ] Two active services cannot have the same name (case-insensitive) — message «Bu adda xidmət artıq var».
- [ ] I can edit a service; existing appointments keep their original name, duration, and price.
- [ ] I can deactivate a service: it disappears from my booking page and from the create-appointment picker, but stays in my list as inactive.
- [ ] I can delete a service; it disappears everywhere except in past and future appointments that already use it.
- [ ] Given I already have 50 services, when I try to add one more, then I see «Maksimum 50 xidmət əlavə etmək olar».

### US-M-05 Set working hours

- [ ] For each weekday I can mark «İstirahət» (day off) or set 1–3 time intervals on a 15-minute grid.
- [ ] Intervals inside one day cannot overlap; start must be earlier than end.
- [ ] Changing working hours does not change or cancel existing appointments.

### US-M-06 Manage appointments in the calendar

- [ ] From SHEASY (tap) I can create an appointment: client (existing or new: name + optional phone), service (from list or custom name), date, start time, duration, price, notes.
- [ ] Given the new appointment overlaps a non-cancelled appointment, then I see «Bu vaxtda artıq qeyd var. Yenə də saxlansın?» and can save anyway or go back.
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

### US-M-08 Share my booking link

- [ ] Settings → «Online qeyd» shows my link `{WEB_DOMAIN}/<slug>`, buttons «Kopyala» and «Paylaş» (system share sheet).
- [ ] Given any prerequisite is missing (display name, at least 1 active service, working hours, switch ON), then the screen shows a checklist of missing items with shortcuts, and the public page shows «Usta hazırda online qeyd qəbul etmir».
- [ ] I can change my slug (3–30 chars, `a–z`, `0–9`, `-`); availability is checked as I type; the old link keeps working and redirects to the new one.
- [ ] I can switch online booking OFF and ON.
- [ ] I can choose a buffer between appointments for online booking: 0, 5, 10, 15, 20, 30 min (default 0).

### US-M-09 Get notified about online bookings (D-32)

- [ ] Given notifications are allowed, when a client books online, then within 60 s (p95) every logged-in device of the master shows a push «Yeni online qeyd» with service, date, time, and client name.
- [ ] Tapping the push opens the appointment detail.
- [ ] Given notifications are denied, then «Online qeyd» screen shows «Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz» with a button to system settings; bookings still appear in the calendar.

### US-M-10 Delete my account

- [ ] Settings → «Hesabı sil» → password confirmation → all my data (profile, services, working hours, appointments, clients, devices) is deleted, my link shows «Səhifə tapılmadı», and I am logged out.

### US-C-01 Book online (D-31, D-33)

As a client, I want to book a master through their link without an app or account.

- [ ] Opening `{WEB_DOMAIN}/<slug>` shows the master's name, sectors, and active services with duration and price («45 dəq · 30 ₼»).
- [ ] After choosing a service, I see dates for the next 30 days; dates without free slots are disabled; for a chosen date I see free start times.
- [ ] I enter name and phone (`+994`), tick consent to personal data processing, and tap «Qeydiyyatı təsdiqlə».
- [ ] Given the slot is still free, then I see the confirmation: «Qeydiyyatınız təsdiqləndi», master name, service, date, time, price, and the master's phone with the hint «Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin».
- [ ] Given someone took the slot in the meantime, then I see «Bu vaxt artıq tutulub. Başqa vaxt seçin» and the slot list refreshes.
- [ ] Given the master switched booking off or has no prerequisites, then I see «Usta hazırda online qeyd qəbul etmir» and no form.
- [ ] Given I have already 2 upcoming online bookings with this master, then I see «Bu usta ilə artıq 2 aktiv qeydiniz var. Əlavə qeyd üçün ustaya zəng edin».
- [ ] Times are shown in Baku time; if my device time zone is not Asia/Baku, the label «Bakı vaxtı ilə» is shown next to times.
- [ ] Page language: AZ by default, switch AZ / RU / EN.

## 5. Key flows

### 5.1 Registration → onboarding

```mermaid
sequenceDiagram
  actor M as Master (mobile)
  participant API as Backend
  participant SMS as SMS provider
  M->>API: POST /v1/auth/otp/request {phoneNumber, purpose=registration}
  API->>SMS: send 6-digit code (not logged)
  API-->>M: 202 {challengeId, expiresInSeconds=300, resendAvailableInSeconds=60}
  M->>API: POST /v1/auth/verify-otp {challengeId, code}
  API-->>M: 200 {verificationToken, expiresInSeconds=900}
  M->>API: POST /v1/auth/register {verificationToken, password, locale}
  API-->>M: 201 {accessToken, refreshToken, ...}
  Note over API: user + master_profile created, slug = usta-xxxxxx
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
  participant W as Web {WEB_DOMAIN} (Next.js)
  participant API as Backend
  participant FCM as FCM
  M->>API: POST /v1/services (≥1)
  M->>API: PUT /v1/me/working-hours
  M->>API: POST /v1/devices {fcmToken, platform}
  M->>API: GET /v1/me → bookingReadiness.ready=true, publicUrl
  M-->>C: shares https://{WEB_DOMAIN}/<slug> (WhatsApp / Instagram)
  C->>W: GET /<slug>
  W->>API: GET /v1/public/masters/{slug} (SSR, revalidate 60 s)
  C->>API: GET /v1/public/masters/{slug}/slots?serviceId&from&to (browser)
  C->>API: POST /v1/public/masters/{slug}/bookings + Idempotency-Key + X-Device-Id
  API->>API: per-master lock, re-check slot, limits → appointment(source=online, status=scheduled), client find-or-create
  API-->>C: 201 confirmation
  API-)FCM: push to all master devices (async, after commit)
  FCM-)M: «Yeni online qeyd»
  M->>API: GET /v1/appointments/{id} (tap on push)
```

### 5.3 Master cancels an online booking

1. Master opens appointment (badge «Online») → «Ləğv et» → confirm.
2. `POST /v1/appointments/{id}/status {status: cancelled}` → 200.
3. Slot is free for online booking immediately.
4. No message is sent to the client (D-32). Mobile shows the hint and «Zəng et» (tel: client phone).

## 6. Rules

### 6.1 Phone numbers

1. Format everywhere in API and DB: E.164 `+994` + 9 digits, regex `^\+994[0-9]{9}$`. UI format: `+994 XX XXX-XX-XX`.
2. Master phone (registration, login, reset) must be an AZ mobile number: the 2 digits after `+994` are one of `10, 50, 51, 55, 60, 70, 77, 99`. Otherwise `400 PHONE_NOT_ALLOWED`. ⚠️ Assumption (needs confirmation): prefix list — Q-31.
3. Client phone on online booking: the same mobile-prefix rule (needed for the master to call / WhatsApp). Client phone on manual appointment: any `+994` + 9 digits (landlines allowed), optional.
4. In logs phones are masked as `+99450***4567` (first 5 and last 4 characters kept).

### 6.2 OTP

1. 6 digits, generated with a CSPRNG, stored in Redis as a hash (SHA-256 with server pepper), TTL **300 s**.
2. Max **3** wrong attempts per challenge; on the 3rd wrong attempt the challenge is deleted and OTP verification for this phone + purpose is locked for **300 s** (`429 OTP_ATTEMPTS_EXCEEDED`).
3. Resend: not earlier than **60 s** after the previous send for the same phone + purpose (`429 OTP_RESEND_TOO_EARLY`, `Retry-After`). A new request invalidates the previous challenge.
4. Max **3 SMS per phone per rolling 60 min** across purposes (PRD 3.3) (`429 OTP_SEND_LIMIT`).
5. Max **10 OTP requests per IP per rolling 60 min** (`429 RATE_LIMITED`). ⚠️ Assumption (needs confirmation, Leyla) — Q-32.
6. `purpose=registration` for a registered phone → `409 PHONE_ALREADY_REGISTERED`, no SMS. ⚠️ Assumption (needs confirmation, Leyla): this reveals registration status; accepted for UX, mitigated by limits — Q-32.
7. `purpose=password_reset` for an unregistered phone → `202` with a normal-looking `challengeId`, **no SMS sent**; any code then fails with `400 OTP_INVALID` (no enumeration).
8. Successful verification returns a one-time `verificationToken` (opaque, 256-bit, Redis TTL **900 s**) bound to phone + purpose. It is consumed by `/auth/register` or `/auth/password/reset`.
9. OTP code is never logged, never returned by API, never stored in plain text. In `dev` environment a fixed SMS stub logs only "OTP sent to +99450***4567".

### 6.3 Password (D-22)

1. Length 8–64 characters; at least 1 letter (any Unicode letter, incl. `ə ş ç ğ ı ö ü`) and at least 1 digit `0–9`. Server regex check: `^(?=.*\p{L})(?=.*\d).{8,64}$`. Otherwise `400 PASSWORD_POLICY_VIOLATION`.
2. Hash: bcrypt cost 12. Password is never logged or returned.
3. Strength indicator (mobile only, informational, does not block beyond rule 1). Character classes: lowercase, uppercase, digit, other.
   - **Zəif** — rule 1 not met.
   - **Orta** — rule 1 met, length 8–11, ≤ 2 classes.
   - **Yaxşı** — rule 1 met and (length 8–11 with ≥ 3 classes, or length ≥ 12 with ≤ 2 classes).
   - **Güclü** — rule 1 met, length ≥ 12, ≥ 3 classes.
   - RU: Слабый / Средний / Хороший / Сильный · EN: Weak / Fair / Good / Strong.
4. ⚠️ Assumption (needs confirmation, Leyla): max length 64 (bcrypt limit is 72 bytes; Azerbaijani letters are 2 bytes in UTF-8 → 64 chars may exceed 72 bytes; backend rejects passwords whose UTF-8 length > 72 bytes with the same error) — Q-33.

### 6.4 Sessions

1. Access token: JWT RS256, TTL **900 s**, claims `sub` (user id), `iat`, `exp`, `jti`. Key rotation via `kid` header.
2. Refresh token: opaque 256-bit random, stored in Redis as SHA-256 hash, TTL **30 days**, **rotated on every refresh**. Reuse of an already rotated refresh token revokes all sessions of the user (`401 INVALID_REFRESH_TOKEN`).
3. Max **10** active sessions per user; the 11th login revokes the oldest.
4. Login lockout: **5** failed attempts per phone in rolling 15 min → `429 LOGIN_LOCKED` for 15 min. **20** failed attempts per IP in 15 min → `429 RATE_LIMITED`. ⚠️ Assumption (Leyla) — Q-32.
5. Password reset revokes all refresh tokens of the user and returns a new session.
6. Mobile stores tokens only in `flutter_secure_storage` (Keychain / Keystore).

### 6.5 Profile and onboarding

1. `displayName`: optional; when set, 2–60 chars after trim; letters, spaces, `-`, `'`, `.`; collapses multiple spaces. Empty string → `null` (cleared).
2. `sectors`: array of 0–10 unique codes: `manicure, hair_cut, hair_color, eyelash, cosmetology, massage, makeup, barber, tattoo, other` (as in mobile code and Figma; Flutter Spec list of 8 is outdated — Q-30).
3. `locale`: `az | ru | en`, default `az`; set at registration from the app language, changed in Settings via `PATCH /v1/me`. Used for push texts.
4. `timezone`: always `Asia/Baku` in R1 (not editable).
5. `onboardingCompletedAt`: `null` until the client sends `onboardingCompleted=true`; cannot be reset.
6. Greeting rule (D-20): Home uses the first word of `displayName`; if `null`, greeting without a name.

### 6.6 Slug and public link

1. Public link format: `https://{WEB_DOMAIN}/<slug>`. Web redirects it to `https://{WEB_DOMAIN}/<locale>/<slug>` with 307 (locale from `NEXT_LOCALE` cookie, else `Accept-Language` among az/ru/en, else `az`). `/{locale}/{slug}` is the canonical SEO URL. ⚠️ Discrepancy: D-30 says `{WEB_DOMAIN}/<slug>`, Web Spec routes `/{locale}/{masterSlug}`; both are supported this way — Q-36.
2. Format: 3–30 chars, regex `^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$` (lowercase latin, digits, single hyphens, no leading / trailing hyphen). Input is lower-cased before validation.
3. Reserved (cannot be taken, `400 SLUG_RESERVED`): `az, ru, en, api, app, www, admin, root, blog, legal, privacy, terms, support, help, faq, about, contact, pricing, qiymet, tseny, login, logout, register, signup, signin, account, settings, booking, book, bookings, master, masters, usta, sheasy, static, assets, public, images, img, cdn, mail, status, docs, dashboard, null, undefined`.
4. Uniqueness: global, across current **and historical** slugs (a slug once used is never given to another master, even after account deletion).
5. Initial slug at registration: `usta-` + 6 random chars `[a-z0-9]` (e.g. `usta-k3f9x2`), flag `slugCustomized=false`.
6. Auto-regeneration: when `displayName` is set and the current slug is still the random initial one (`slugCustomized=false` and slug matches `^usta-[a-z0-9]{6}$`), backend generates a slug from the name: transliterate (AZ: `ə→e, ı→i, i̇→i, ö→o, ü→u, ş→s, ç→c, ğ→g`; RU Cyrillic: `а→a б→b в→v г→g д→d е→e ё→yo ж→zh з→z и→i й→y к→k л→l м→m н→n о→o п→p р→r с→s т→t у→u ф→f х→kh ц→ts ч→ch ш→sh щ→shch ъ→'' ы→y ь→'' э→e ю→yu я→ya`), lower-case, every other char → `-`, collapse hyphens, trim, cut to 30. If the result is invalid, reserved or taken, append `-2` … `-99`; if still taken, keep the random slug. Later name changes never change the slug automatically.
7. Manual change: `PUT /v1/me/profile/slug`; sets `slugCustomized=true`; max **3 changes per rolling 30 days** (`429 SLUG_CHANGE_LIMIT`); auto-regeneration does not count.
8. Old slugs keep working: public API returns the master with `slug` = current; web issues 308 redirect from old to current slug.
9. Availability check: `GET /v1/me/profile/slug-availability?slug=` → `{slug, available, reason}`; rate limit 30 requests / min / user.

### 6.7 Booking readiness

The public page accepts bookings only when **all** are true (`bookingReadiness.ready`):

| Code in `missing[]` | Condition |
|---|---|
| `display_name` | `displayName` is not null |
| `services` | ≥ 1 service with `isActive=true` and not deleted |
| `working_hours` | ≥ 1 working interval in the week |
| `booking_disabled` | `bookingEnabled=true` (default `true`) |

When not ready: public profile returns `200` with `bookingAvailable=false` and `services=[]`; slots and bookings return `409 BOOKING_UNAVAILABLE`.

### 6.8 Services

1. `name`: 1–60 chars after trim; unique per master, case-insensitive, among non-deleted services (`409 SERVICE_NAME_EXISTS`).
2. `durationMinutes`: integer 15–480, multiple of 5.
3. `priceAmount`: decimal string `^\d{1,5}(\.\d{1,2})?$`, value 0.00–10000.00; `currency` always `AZN`.
4. `isActive`: default `true`. Inactive → hidden from public page and from the create-appointment picker; still listed in Settings.
5. Delete = soft delete (`deleted_at`); hidden everywhere; appointments keep their snapshot.
6. Limit: **50** non-deleted services per master (`422 SERVICE_LIMIT_REACHED`). ⚠️ Assumption (Tural: Free limits, Q-15) — Q-37.
7. Sorting: by `createdAt` ascending (public page and lists).

### 6.9 Working hours

1. Weekly schedule: weekday `1`=Monday … `7`=Sunday; each weekday has 0–3 intervals `{start, end}` in `HH:mm`, local time Asia/Baku.
2. `start` and `end` on a 15-minute grid (`mm ∈ {00,15,30,45}`), `00:00 ≤ start < end ≤ 23:45`. No overnight intervals.
3. Intervals within a weekday must not overlap or touch-and-duplicate (`a.end ≤ b.start` after sorting).
4. `PUT /v1/me/working-hours` replaces the whole week atomically; missing weekdays = day off.
5. Onboarding default proposal shown in UI (not saved until the master confirms): Mon–Sat 10:00–19:00, Sunday off.

### 6.10 Appointments

1. Statuses: `scheduled` («Gözlənilir»), `completed` («Tamamlandı»), `cancelled` («Ləğv edildi»), `no_show` («Gəlmədi»). New appointments are always `scheduled`.
2. Allowed transitions (`POST /v1/appointments/{id}/status`):

   | From \ To | scheduled | completed | no_show | cancelled |
   |---|---|---|---|---|
   | scheduled | — | yes, if `startsAt ≤ now` | yes, if `startsAt ≤ now` | yes |
   | completed | yes | — | yes | no |
   | no_show | yes | yes | — | no |
   | cancelled | no | no | no | — |

   Other → `409 INVALID_STATUS_TRANSITION`. No automatic status changes in R1 (a past `scheduled` stays `scheduled` until the master marks it). ⚠️ Assumption (Nigar) — Q-40.
3. Snapshot fields copied at creation and editable only by the master: `serviceName`, `durationMinutes`, `priceAmount`. If `serviceId` is given, missing snapshot fields default from the service. If `serviceId` is absent, `serviceName` and `durationMinutes` are required, `priceAmount` defaults to `0.00`.
4. `endsAt = startsAt + durationMinutes`; `startsAt` must be on a 5-minute boundary (manual) and 15-minute grid (online).
5. Manual create / edit: overlap with any non-cancelled appointment of the master → `409 APPOINTMENT_OVERLAP` with `details.conflicts[]`, unless the request has `allowOverlap=true`. Outside working hours is allowed without warning.
6. Manual `startsAt` range: from now − 365 days to now + 365 days (`400 VALIDATION_ERROR`).
7. Edit (`PATCH`) only for `scheduled` (`409 APPOINTMENT_NOT_EDITABLE`).
8. Client on create: either `clientId` (must belong to the master) or `client {name, phoneNumber?}` → find-or-create (§6.11). Exactly one of them (`400 VALIDATION_ERROR`).
9. `notes`: 0–500 chars. Never included in push or logs.
10. `source`: `manual` (created in app) or `online` (created by public booking); immutable.
11. List range: `from`/`to` local dates (`YYYY-MM-DD`), `to − from ≤ 62 days`; default sort `startsAt` asc.
12. Appointments are never hard-deleted in R1 (except with account deletion).

### 6.11 Clients

1. Client = person in one master's book. Uniqueness: `(master_id, phone_number)` when phone is present.
2. Find-or-create on appointment create (manual and online): if phone given and a client with this phone exists → link it; **the existing client name is not overwritten**; for online bookings the entered name is stored on the appointment as `bookedName` when it differs. Otherwise create a client (name, phone or `null`).
3. Without phone: always a new client (no dedup by name).
4. Edit: `name` (2–60 chars), `phoneNumber` (nullable, `+994` + 9 digits, unique per master → `409 CLIENT_PHONE_EXISTS`), `notes` (0–1000 chars).
5. Derived fields: `visitsCount` = number of `completed` appointments; `lastVisitAt` = max `startsAt` of `completed`; `nextAppointmentAt` = min `startsAt` of `scheduled` in the future; `totalSpentAmount` = sum of `priceAmount` of `completed`.
6. List order: `lastActivityAt` desc = max(`lastVisitAt`, latest appointment `createdAt`). Search `query` (1–60 chars): case-insensitive substring of name, or, if `query` contains ≥ 3 digits, substring of phone digits. Pagination `page` (0-based), `size` default 20, max 100.

### 6.12 Free slot calculation (online booking)

Constants (R1, not configurable unless stated):

| Name | Value |
|---|---|
| `SLOT_STEP` | 15 min |
| `MIN_LEAD_TIME` | 60 min — ⚠️ Assumption (Nigar) Q-38 |
| `BOOKING_HORIZON` | local dates from today to today + 30 days inclusive — ⚠️ Assumption (Nigar) Q-38 |
| `bufferMinutes` | master setting ∈ {0, 5, 10, 15, 20, 30}, default 0 |

Algorithm for service `s` (duration `d`) and local date `D` in master timezone `Asia/Baku`:

1. If `D` is outside the horizon → no slots.
2. Take working intervals of weekday(`D`). If none → no slots.
3. Take **blocking appointments**: all master appointments with `status ≠ cancelled` that intersect day `D` (any source, inside or outside working hours).
4. For each interval `[S, E)`: candidates `t = S, S+15, S+30, …` while `t + d ≤ E` (service must fit fully inside one interval; buffer does not need to fit before `E`).
5. Candidate `t` is free iff `t ≥ now + MIN_LEAD_TIME` and for every blocking appointment `A`: **not** (`t < A.endsAt + b` and `A.startsAt < t + d + b`), where `b = bufferMinutes`.
6. Result: sorted unique list of free `t`.

Booking creation repeats steps 1–5 for the requested `startsAt` **inside a transaction holding a per-master lock** (`SELECT … FROM master_profiles WHERE id = ? FOR UPDATE`). If `startsAt` is not one of the computed free candidates → `409 SLOT_UNAVAILABLE`.

Example: hours 10:00–14:00, service 60 min, existing appointment 11:00–12:00, now far in the past. Candidates: 10:00, 10:15, …, 13:00. With buffer 15: conflict iff `t < 12:15` and `t > 09:45` → free = `12:15, 12:30, 12:45, 13:00`. With buffer 0: conflict iff `t < 12:00` and `t > 10:00` → free = `10:00, 12:00, 12:15, 12:30, 12:45, 13:00`. More test vectors are in BOOKING-01.

### 6.13 Public booking — validation, limits, anti-spam

Request fields: `serviceId`, `startsAt`, `clientName`, `clientPhone`, `consentAccepted`, `locale`, `website` (honeypot). Headers: `Idempotency-Key` (UUID, required), `X-Device-Id` (UUID, required; generated by the web page, kept in `localStorage` key `sheasy_device_id`).

1. `clientName`: 2–60 chars after trim, Unicode letters, spaces, `-`, `'`, `.`; no digits, no `http`, no `@`.
2. `clientPhone`: §6.1 rule 3 (mobile prefixes).
3. `consentAccepted` must be `true` (`400 CONSENT_REQUIRED`); backend stores consent time and `privacyPolicyVersion`. ⚠️ Assumption (Leyla): consent text and storage satisfy the AZ Law on Personal Data — Q-41.
4. Honeypot `website` non-empty → `422 BOOKING_REJECTED`, nothing created, event counted in metrics.
5. Idempotency: same `Idempotency-Key` + same body within 24 h → same `201` response, no second appointment; same key + different body → `409 IDEMPOTENCY_CONFLICT`.
6. Limits — all ⚠️ Assumption (needs confirmation, Leyla) — Q-39:

   | # | Limit | Value | Error |
   |---|---|---|---|
   | L1 | Active future online bookings per client phone per master | 2 | `429 BOOKING_LIMIT_REACHED` (`details.limit = "phone_per_master"`) |
   | L2 | Online bookings created per client phone, all masters, rolling 24 h | 5 | `429 BOOKING_LIMIT_REACHED` (`phone_daily`) |
   | L3 | Online bookings per `X-Device-Id`, all masters, rolling 24 h | 5 | `429 BOOKING_LIMIT_REACHED` (`device_daily`) |
   | L4 | Booking POSTs per IP | 10 / 60 min and 30 / 24 h | `429 RATE_LIMITED` |
   | L5 | Online bookings per master, rolling 24 h | 50 | `429 BOOKING_LIMIT_REACHED` (`master_daily`) |
   | L6 | Public GET (profile, slots) per IP | 120 / min | `429 RATE_LIMITED` |

7. Limit counters count only successful bookings (L1, L2, L3, L5) or all attempts (L4, L6).
8. IP and device id are stored only as HMAC-SHA256 hashes (`online_bookings.ip_hash`, `device_hash`), nulled after 90 days.
9. Escalation (not in R1): Cloudflare Turnstile on the booking form if abuse is observed; master-side phone block list.
10. Errors on the public API never reveal other clients' data or whether a phone exists in the master's book.

### 6.14 Push (D-32)

1. Only event in R1: `booking.created` (online booking created) → all registered devices of the master. No push for actions made by the master.
2. Text in master `locale`; no phone, no notes in payload. ⚠️ Assumption (Leyla): client name is shown on lock screen — Q-42.
3. Delivery asynchronous after DB commit; FCM `ttl` 24 h, priority high; 3 retries with backoff 2 s / 10 s / 60 s on 5xx/timeouts; token removed on `UNREGISTERED` / `INVALID_ARGUMENT`. Booking success does not depend on push.
4. Full matrix: `specs/push-matrix.md`.

### 6.15 Account deletion

1. `DELETE /v1/me` with `{password}` → `204`. Wrong password → `401 INVALID_CREDENTIALS`.
2. Immediately and irreversibly deletes: user, master profile, services, working hours, appointments, clients, online booking metadata, devices; revokes all sessions. Slugs remain in `master_slugs` with `master_id = NULL` (reserved, never reused).
3. Phone can be registered again right after deletion.
4. ⚠️ Assumption (Tural/Leyla): immediate hard delete, no 30-day grace period — Q-43.

## 7. Edge cases

| # | Case | Expected behaviour |
|---|---|---|
| E1 | Time zone | All timestamps stored as `timestamptz` (UTC). Server computes days, working hours and slots in `Asia/Baku` (UTC+4, no DST). API responses use UTC `Z`; slots also return `localTime` (`HH:mm`) and `date`. Web and mobile render in Asia/Baku regardless of device time zone; web shows «Bakı vaxtı ilə» if device tz differs. |
| E2 | Day boundary | Local date `D` = `[D 00:00, D+1 00:00)` Asia/Baku = `[D-1 20:00Z, D 20:00Z)`. Calendar `from/to` are local dates. |
| E3 | Two clients take the same slot | Per-master lock: first gets `201`, second `409 SLOT_UNAVAILABLE`; web refetches slots. |
| E4 | Lead time passes while client fills the form | `409 SLOT_UNAVAILABLE`. |
| E5 | Double tap / network retry on booking | Same `Idempotency-Key` → same `201`, one appointment, one push. |
| E6 | Master cancels an online booking | Slot frees immediately; client not notified (D-32); app shows hint + «Zəng et». |
| E7 | Master edits time of an online booking | Allowed (agreed by phone); overlap rules as manual; client not notified. |
| E8 | Master changes working hours / buffer after bookings exist | Existing appointments untouched; only future slots change. |
| E9 | Service edited, deactivated or deleted after booking | Appointment snapshot unchanged; booking with an inactive/deleted service → `404 SERVICE_NOT_FOUND`. |
| E10 | Master switches booking off between page load and submit | `409 BOOKING_UNAVAILABLE`; page shows «Usta hazırda online qeyd qəbul etmir». |
| E11 | Slug changed after link was shared | Old link redirects (308) to new slug. |
| E12 | Account deleted | Public page and API: `404 MASTER_NOT_FOUND`; web page «Səhifə tapılmadı». |
| E13 | Online client phone already in master's book with another name | Client name kept; appointment `bookedName` = entered name; app shows «Online adı: …» in detail. |
| E14 | Client books with the master's own phone (testing) | Allowed; counts in limits. |
| E15 | Manual appointment crossing midnight | Allowed; shown on the start date only in calendar. Online slots never cross midnight (intervals end ≤ 23:45). |
| E16 | No push permission / no devices / FCM down | Booking succeeds; master sees it in the calendar on next refresh (pull-to-refresh and on app resume). |
| E17 | Master logged in on 2 devices | Both receive push; logout on one removes only its device token. |
| E18 | Refresh token expired (30 days idle) | `401 INVALID_REFRESH_TOKEN` → mobile clears tokens and opens Login with phone prefilled. |
| E19 | Registration interrupted after OTP | `verificationToken` expires after 15 min; user restarts from phone step. |
| E20 | Onboarding interrupted | On next start, if `onboardingCompletedAt = null`, onboarding resumes at Sector step. |
| E21 | Slots requested for past date or > horizon | `400 VALIDATION_ERROR` for past `from`; dates beyond horizon return empty `slots`. |
| E22 | Master has manual appointment outside working hours | Still blocks overlapping online slots (rule 6.12 step 3). |
| E23 | Status change to completed for a future appointment | `409 INVALID_STATUS_TRANSITION`. |
| E24 | 51st service | `422 SERVICE_LIMIT_REACHED`. |
| E25 | Concurrent working-hours update and booking | Booking transaction reads working hours under the same per-master lock; `PUT /working-hours` also takes the lock. |

## 8. Non-functional requirements

1. API p95 latency ≤ 300 ms for reads, ≤ 500 ms for booking POST at 10 rps (R1 load target).
2. Public profile response cacheable: `Cache-Control: public, max-age=60`; slots: `no-store`.
3. CORS for public endpoints: `https://{WEB_DOMAIN}` (prod), `https://dev.{WEB_DOMAIN}`, `http://localhost:3000` (dev only). Authenticated endpoints: no CORS (mobile only).
4. All errors use `ErrorResponse` `{code, message, details?, traceId}`; no stack traces.
5. All IDs are UUIDv4.
6. Logging: never passwords, OTP, tokens, FCM tokens, notes; phones masked (§6.1 rule 4); client names not logged.

## 9. Localization — key user-facing texts

| Key | AZ | RU | EN |
|---|---|---|---|
| `err_phone_registered` | Bu nömrə artıq qeydiyyatdan keçib. Daxil olun | Этот номер уже зарегистрирован. Войдите | This number is already registered. Log in |
| `err_phone_not_allowed` | Yalnız Azərbaycan mobil nömrələri qəbul edilir | Принимаются только мобильные номера Азербайджана | Only Azerbaijani mobile numbers are accepted |
| `err_otp_invalid` | Kod yanlışdır | Неверный код | Incorrect code |
| `err_otp_expired` | Kodun vaxtı bitib. Yenidən göndərin | Срок действия кода истёк. Отправьте снова | The code has expired. Send again |
| `err_otp_attempts` | Çox sayda cəhd. 5 dəqiqə sonra yenidən cəhd edin | Слишком много попыток. Повторите через 5 минут | Too many attempts. Try again in 5 minutes |
| `err_otp_send_limit` | SMS limiti bitib. Bir saat sonra yenidən cəhd edin | Лимит SMS исчерпан. Повторите через час | SMS limit reached. Try again in an hour |
| `err_invalid_credentials` | Nömrə və ya şifrə yanlışdır | Неверный номер или пароль | Incorrect number or password |
| `err_login_locked` | Çox sayda cəhd. 15 dəqiqə sonra yenidən cəhd edin | Слишком много попыток. Повторите через 15 минут | Too many attempts. Try again in 15 minutes |
| `err_password_policy` | Şifrə ən azı 8 simvol, 1 hərf və 1 rəqəmdən ibarət olmalıdır | Пароль: минимум 8 символов, 1 буква и 1 цифра | Password: at least 8 characters, 1 letter and 1 digit |
| `strength_weak/fair/good/strong` | Zəif / Orta / Yaxşı / Güclü | Слабый / Средний / Хороший / Сильный | Weak / Fair / Good / Strong |
| `err_service_exists` | Bu adda xidmət artıq var | Услуга с таким названием уже есть | A service with this name already exists |
| `err_service_limit` | Maksimum 50 xidmət əlavə etmək olar | Можно добавить не больше 50 услуг | You can add up to 50 services |
| `appt_overlap_confirm` | Bu vaxtda artıq qeyd var. Yenə də saxlansın? | На это время уже есть запись. Всё равно сохранить? | There is already an appointment at this time. Save anyway? |
| `appt_cancel_online_hint` | Müştəriyə xəbər verin — Sheasy müştəriyə bildiriş göndərmir | Сообщите клиенту — Sheasy не отправляет клиенту уведомлений | Let the client know — Sheasy does not notify clients |
| `badge_online` | Online | Онлайн | Online |
| `status_scheduled/completed/cancelled/no_show` | Gözlənilir / Tamamlandı / Ləğv edildi / Gəlmədi | Ожидается / Завершено / Отменено / Не пришёл | Upcoming / Completed / Cancelled / No-show |
| `booking_link_title` | Online qeyd | Онлайн-запись | Online booking |
| `booking_not_ready` | Online qeyd üçün tamamlayın: | Для онлайн-записи заполните: | To enable online booking, complete: |
| `push_disabled_warning` | Bildirişlər söndürülüb — yeni qeydləri qaçıra bilərsiniz | Уведомления выключены — вы можете пропустить новые записи | Notifications are off — you may miss new bookings |
| `web_book_cta` | Qeydiyyatı təsdiqlə | Подтвердить запись | Confirm booking |
| `web_booking_confirmed` | Qeydiyyatınız təsdiqləndi | Ваша запись подтверждена | Your booking is confirmed |
| `web_call_to_change` | Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin | Чтобы отменить или перенести, позвоните мастеру | To cancel or reschedule, call the master |
| `web_slot_taken` | Bu vaxt artıq tutulub. Başqa vaxt seçin | Это время уже занято. Выберите другое | This time is already taken. Choose another |
| `web_booking_unavailable` | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
| `web_limit_per_master` | Bu usta ilə artıq 2 aktiv qeydiniz var. Əlavə qeyd üçün ustaya zəng edin | У вас уже 2 активные записи к этому мастеру. Для новой записи позвоните мастеру | You already have 2 upcoming bookings with this master. Call the master to book more |
| `web_limit_generic` | Qeyd limiti keçilib. Sonra yenidən cəhd edin | Превышен лимит записей. Попробуйте позже | Booking limit reached. Try again later |
| `web_baku_time` | Bakı vaxtı ilə | По бакинскому времени | Baku time |
| `web_not_found` | Səhifə tapılmadı | Страница не найдена | Page not found |
| `web_consent` | Şəxsi məlumatlarımın qeydiyyat üçün ustaya ötürülməsinə razıyam ([Məxfilik siyasəti]) | Я согласен(на) на передачу моих данных мастеру для записи ([Политика конфиденциальности]) | I agree to share my data with the master for this booking ([Privacy policy]) |
| `push_booking_title` | Yeni online qeyd | Новая онлайн-запись | New online booking |
| `push_booking_body` | {clientName} · {serviceName} · {date}, {time} | {clientName} · {serviceName} · {date}, {time} | {clientName} · {serviceName} · {date}, {time} |

## 10. ⚠️ Discrepancies and assumptions (summary)

Full list with recommendations: `docs/product/open-questions.md` Q-30…Q-48.

| # | Topic | Chosen (recommended) | Confirms |
|---|---|---|---|
| Q-30 | Registration order: PRD (phone+password → OTP) vs code/Figma/Flutter Spec (phone → OTP → password); sectors 8 (Flutter Spec) vs 10 (code, Figma) | Code/Figma order; API reworked (`otp/request` → `verify-otp` → `register`); 10 sectors | Nigar (doc update E0-07) |
| Q-31 | Allowed mobile prefixes | `10, 50, 51, 55, 60, 70, 77, 99` | Leyla / Tural |
| Q-32 | Auth limits + phone enumeration on registration | §6.2, §6.4 | Leyla |
| Q-33 | Password max length / bcrypt 72 bytes | 64 chars and ≤ 72 bytes | Leyla |
| Q-34 | Days off / exceptions not in R1 | switch «Online qeyd» OFF | Tural |
| Q-35 | Client cannot cancel online; calls the master; master phone shown on confirmation | as stated | Tural |
| Q-36 | Link format `{WEB_DOMAIN}/<slug>` vs `/{locale}/{slug}` | both, redirect to localized | Nigar |
| Q-37 | Free service limit 50 | 50 | Tural |
| Q-38 | Lead time 60 min, horizon 30 days, slot step 15, buffer setting | as stated | Nigar |
| Q-39 | Public booking limits L1–L6 | as stated | Leyla |
| Q-40 | No auto-complete of past appointments | manual only | Nigar |
| Q-41 | Consent checkbox and privacy policy for client data | required checkbox | Leyla |
| Q-42 | Client name in push on lock screen | include | Leyla |
| Q-43 | Account deletion immediate hard delete | immediate | Tural / Leyla |
| Q-44 | Bottom nav slot 4 in R1 and Home without analytics | slot 4 = Clients; weekly card and bell hidden | Nigar |
| Q-45 | Password reset and account deletion included in R1 | included (store requirement) | Nigar |
| Q-46 | Calling the client (tel:) in Free; was Pro in Flutter Spec | Free | Nigar |
| Q-48 | Domain for booking links and API (`sheasy.az` / `sheasy.com`) | placeholders `{WEB_DOMAIN}`, `{API_DOMAIN}`; config only | Tural |
| Q-47 | Backend `ErrorResponse` gets `traceId`; API version bump 0.2.0 with changed auth schemas | as stated | Nigar |
