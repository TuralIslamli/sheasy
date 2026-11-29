# Release 1 — task breakdown

Source spec: `specs/release-1.md` · API: `specs/api.openapi.yaml` 0.4.0 · Data: `specs/data-models.md` · Push: `specs/push-matrix.md` · Security: `docs/SECURITY.md`
Author: Sergei · Created 2026-11-28 · Updated 2026-11-29 (D-43…D-48, D-56…D-60) · **31 tasks** (17 backend, 1 web, 13 mobile)

Complexity: **S** ≤ 1 day · **M** 2–3 days · **L** 4–6 days (agent-days, estimate; midpoints S = 1, M = 2.5, L = 5 used for the path below). Every junior task is reviewed by the senior of the same direction. Tasks marked with Leyla need security review before merge.

## What changed on 2026-11-29 (second update: D-56…D-60)

| Decision | Effect on tasks |
|---|---|
| D-56 sign-in by email code / Google / Apple, no SMS, no password | **AUTH-01 rewritten** (email code + account creation + sessions, refresh, logout), **AUTH-02 rewritten** (Google + Apple + linking + Apple token revocation), **AUTH-03 replaced** (change of email; password reset removed); old files in `docs/archive/specs-R1-sms-password/`. PROFILE-01 (`contactPhone`, `email`, `signInMethods`, readiness `contact_phone`), PROFILE-04 (deletion by email code + Apple revoke), BOOKING-01/02 (master phone = `contactPhone`), NOTIFY-01, UI-20, UI-21 (rewritten), UI-22 (phone field, name pre-fill), UI-28 (phone item), UI-30 (email, phone, deletion by code; S → M) |
| D-57 + D-60 «Zəng et» / «Mesaj» (WhatsApp with a reminder text) | **New UI-32** (Yuri); UI-25 card/detail slot; Aleksandra updates the card + detail prototype (dependency) |
| D-58 no beta, iOS + Android together | release-1 §11; Google Play rule for new personal accounts → Q-65; no task referred to a beta stage (checked) |
| D-59 business workspace, entitlements, events | **New PROFILE-06** (V1 rewrite, AUTH-00 follow-ups, `BusinessContext`, `EntitlementService`, `DomainEventPublisher`) before AUTH-01; `master_id` → `business_id` in all tasks; one event AC in PROFILE-01/02/03/05, SERVICE-01, APPT-01, BOOKING-02 |

## What changed on 2026-11-29 (first update: D-43…D-48)

| Decision | Effect on tasks |
|---|---|
| D-43 schedule | PROFILE-03 reworked (hours + breaks); **new PROFILE-05** (days off + schedule conflicts, Rufat); BOOKING-01 slot engine + vectors V11–V15; UI-24 reworked (S → M); **new UI-31** (days off, conflicts sheet, calendar marks); UI-22 API shape; new prototype `docs/design/prototypes/schedule/` (Aleksandra) |
| D-44 client never cancels | Checked: BOOKING-02, UI-10, push-matrix, release-1 — no cancel endpoint/link anywhere; UI-28 shows «Nömrəniz … müştəriyə göstərilir» |
| D-45 no commercial limits | SERVICE-01, UI-23: 50-services limit and `SERVICE_LIMIT_REACHED` removed; anti-spam limits kept |
| D-46 immediate deletion | PROFILE-04, UI-30: confirmed immediate, irreversible, one confirmation; backups ≤ 30 days |
| D-47 domains | `sheasy.az` / `api.sheasy.az` defaults in OpenAPI servers, release-1, PROFILE-01, UI-10, UI-20, UI-28; `sheasy.com` → 308 |
| D-48 Leyla review | AUTH-00 (trusted proxy, headers, logs, JWT vs `password_changed_at`), AUTH-01 (prefix config, daily SMS cap + alerts, metric), AUTH-02/03 (NFC, common list, phone digits, Terms/Privacy acceptance, refresh grace — SMS and password parts superseded by D-56), BOOKING-01 (internal key bucket, `captchaRequired`), BOOKING-02 (L5 = 20, L7, unified 429, phone hash, Turnstile), NOTIFY-02/UI-29 (Android private), PROFILE-02 (reserved slugs), CLIENT-01 (no query in logs), UI-10 (CSP, consent EU, generic limit text, Turnstile), UI-20/25/30 (encrypted Hive cache, no backup, wipe), R1-06 checklist in release-1 §8.1 |

## Backend (Rufat / Ilgar) — backlog R1-03

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [AUTH-00](AUTH-00-backend-foundation.md) | Backend foundation (merged; schema follow-ups in PROFILE-06) | Rufat | L | R1-06 (dev DB/Redis) | yes |
| [PROFILE-06](PROFILE-06-business-workspace-baseline.md) | **New.** Rewrite V1 baseline: email accounts, `auth_identities`, businesses + members, entitlements, events; AUTH-00 code follow-ups; `BusinessContext`, `EntitlementService`, `DomainEventPublisher` | Rufat | M | AUTH-00, TECH-01 | yes |
| [AUTH-01](AUTH-01-email-code-sign-in.md) | **Rewritten.** Sign-in by email code (one flow), account creation, legal versions, `EmailSender`, email caps + alerts; sessions, refresh rotation with 30 s grace, logout | Rufat | M | PROFILE-06 | yes |
| [AUTH-02](AUTH-02-google-apple-sign-in.md) | **Rewritten.** Google Sign-In + Sign in with Apple, linking by verified email, Apple token storage + revoker | Rufat | M | AUTH-01 | yes |
| [AUTH-03](AUTH-03-change-email.md) | **Replaced.** Change of the account email | Ilgar | S | AUTH-01, PROFILE-01 | yes |
| [PROFILE-01](PROFILE-01-me-profile-onboarding.md) | `/me` (email, sign-in methods), profile update (+ contact phone), onboarding flag, booking readiness | Ilgar | M | AUTH-01 | — |
| [PROFILE-02](PROFILE-02-slug.md) | Slug: random, from name, change, availability, history, reserved list | Rufat | M | AUTH-01, PROFILE-01 | yes |
| [PROFILE-03](PROFILE-03-working-hours.md) | Weekly working hours with breaks | Ilgar | S | AUTH-01 | — |
| [PROFILE-04](PROFILE-04-account-deletion.md) | Account deletion by email code, Apple revoke (immediate, irreversible) | Rufat | S | AUTH-02, PROFILE-02 | yes |
| [PROFILE-05](PROFILE-05-days-off-and-schedule-conflicts.md) | Days off (date ranges) + schedule conflicts + `effectiveIntervals` | Rufat | M | PROFILE-03 | — |
| [SERVICE-01](SERVICE-01-services-crud.md) | Services CRUD (no count limit) | Ilgar | S | AUTH-01 | — |
| [CLIENT-01](CLIENT-01-clients.md) | Clients: find-or-create, list, search, detail, edit | Ilgar | M | AUTH-01 | — |
| [APPT-01](APPT-01-appointments.md) | Appointments: create, edit, status, list, overlap | Ilgar | M | SERVICE-01, CLIENT-01 | — |
| [BOOKING-01](BOOKING-01-public-profile-and-slots.md) | Public profile + slot engine (hours, breaks, days off) + slots endpoint + internal-key bucket | Rufat | L | PROFILE-01/02/03/05, SERVICE-01, APPT-01 | yes |
| [BOOKING-02](BOOKING-02-create-online-booking.md) | Online booking creation, idempotency, anti-spam L1–L7, Turnstile behind flag | Rufat | L | BOOKING-01 | yes |
| [NOTIFY-01](NOTIFY-01-device-registration.md) | Device (FCM token) registration | Ilgar | S | AUTH-01 | yes |
| [NOTIFY-02](NOTIFY-02-push-new-online-booking.md) | Push to master on new online booking (Android private) | Rufat | M | BOOKING-02, NOTIFY-01 | yes |

Recommended Ilgar order: PROFILE-03 → PROFILE-01 → SERVICE-01 → CLIENT-01 → APPT-01 → AUTH-03 → NOTIFY-01 (the first five feed the critical path).
Recommended Rufat order: TECH-01 → PROFILE-06 → AUTH-01 → AUTH-02 → PROFILE-05 (as soon as PROFILE-03 is merged) → PROFILE-02 → PROFILE-04 → BOOKING-01 → BOOKING-02 → NOTIFY-02.

## Web (Fidan) — backlog R1-04

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [UI-10](UI-10-web-booking-page.md) | Public booking page `sheasy.az/<slug>` (CSP, consent EU, generic limit text, Turnstile behind flag, internal key for SSR) | Fidan | L | prototype (Aleksandra); MSW mocks from OpenAPI 0.4.0 → BOOKING-01/02 for integration; Privacy Policy page (Q-56) | yes |

## Mobile (Ivan / Yuri) — backlog R1-05

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [UI-20](UI-20-mobile-api-foundation.md) | API client, secure session, encrypted cache (`SecureCache`), no backup, error mapping, generated models | Ivan | L | OpenAPI 0.4.0 (can start on mocks) | yes |
| [UI-21](UI-21-mobile-auth-integration.md) | **Rewritten.** Sign-in screen: Apple (iOS), Google, email code; Terms/Privacy line | Ivan | M | UI-20, AUTH-01/02, **prototype A2-sign-in (Aleksandra)**, OAuth clients + Apple Developer (Q-66) | yes |
| [UI-22](UI-22-mobile-onboarding-name-hours.md) | Onboarding name + contact phone + working hours (D-20, = MOB-05) | Yuri | M | UI-21, prototype, PROFILE-01/03 | — |
| [UI-23](UI-23-mobile-services.md) | Services screen (no limit) | Yuri | M | UI-20, prototype, SERVICE-01 | — |
| [UI-24](UI-24-mobile-working-hours-settings.md) | Work schedule screen: weekly hours + breaks | Yuri | M | UI-22 (`WorkHoursPicker`), PROFILE-03, prototype `schedule/` | — |
| [UI-25](UI-25-mobile-calendar-home-integration.md) | Calendar + Home on API, detail, statuses, Online badge, encrypted cache, slot for quick actions | Ivan | L | UI-20, APPT-01, prototype (detail + card) | yes (cache) |
| [UI-26](UI-26-mobile-appointment-form.md) | Create/edit appointment (SHEASY tap) | Ivan | L | UI-25, CLIENT-01, SERVICE-01, prototype | — |
| [UI-27](UI-27-mobile-clients.md) | Clients tab: list, search, detail | Yuri | M | UI-20, CLIENT-01, prototype | — |
| [UI-28](UI-28-mobile-online-booking-link.md) | «Online qeyd»: share link, readiness (incl. phone), slug, buffer, master-phone notice | Yuri | M | UI-20, PROFILE-01/02, prototype | — |
| [UI-29](UI-29-mobile-push.md) | FCM: permission, device registration, tap routing, private lock-screen | Ivan | M | UI-20, NOTIFY-01 (NOTIFY-02 for e2e), Firebase project | yes |
| [UI-30](UI-30-mobile-settings-account.md) | Settings: profile (+ phone), email + change, language sync, legal links, logout, delete account by code (wipe cache) | Yuri | M | UI-20, UI-21 (code input), PROFILE-01/04, AUTH-03 | yes |
| [UI-31](UI-31-mobile-days-off-and-conflicts.md) | Days off, vacations, conflicts sheet, calendar day-off marks | Yuri | M | UI-24, UI-25, PROFILE-05, prototype `schedule/` | — |
| [UI-32](UI-32-mobile-call-and-whatsapp.md) | **New.** «Zəng et» / «Mesaj» (WhatsApp + reminder text) on cards and in the detail | Yuri | S | UI-25, **updated card prototype (Aleksandra, D-60)** | — |

## Order and critical path

```mermaid
flowchart LR
  A0[AUTH-00 merged] --> T1[TECH-01] --> P6[PROFILE-06] --> A1[AUTH-01]
  A1 --> A2[AUTH-02] --> P4[PROFILE-04]
  A1 --> P3[PROFILE-03] --> P5[PROFILE-05]
  A1 --> P1[PROFILE-01] --> P2[PROFILE-02] --> P4
  P1 --> A3[AUTH-03]
  A1 --> S1[SERVICE-01]
  A1 --> C1[CLIENT-01]
  A1 --> N1[NOTIFY-01]
  S1 --> AP[APPT-01]
  C1 --> AP
  P2 --> B1[BOOKING-01]
  P5 --> B1
  AP --> B1 --> B2[BOOKING-02] --> N2[NOTIFY-02]
  N1 --> N2
  N2 --> QA[R1-07 regression Idrak]
  PR[Prototypes Aleksandra] --> W[UI-10 web]
  B2 --> W --> QA
  U20[UI-20] --> U21[UI-21] --> U22[UI-22] --> U24[UI-24] --> U31[UI-31]
  U20 --> U25[UI-25] --> U26[UI-26]
  U25 --> U31
  U25 --> U32[UI-32]
  U21 --> U30[UI-30]
  PS[Prototype schedule] --> U24
  PS --> U31
  PC[Prototype card + sign-in, D-56/D-60] --> U21
  PC --> U32
  P5 --> U31
  U20 --> U23[UI-23]
  U20 --> U27[UI-27]
  U20 --> U28[UI-28]
  U20 --> U29[UI-29]
  U26 --> QA
  U29 --> QA
  U31 --> QA
  U32 --> QA
  GP[Google Play 14-day closed test if personal account, Q-65] -.-> REL[Store release]
  QA --> REL
```

**Critical path (backend), from now (AUTH-00 merged):** TECH-01 → PROFILE-06 (M) → AUTH-01 (M) → Ilgar chain PROFILE-03 (S) → PROFILE-01 (M) → SERVICE-01 (S) → CLIENT-01 (M) → APPT-01 (M) → BOOKING-01 (L) → BOOKING-02 (L) → NOTIFY-02 (M) → R1-07.

Calculation with midpoints (S = 1, M = 2.5, L = 5): PROFILE-06 + AUTH-01 = 5 days (the old plan had AUTH-01 + AUTH-02 = 5 days at the same place, because AUTH-02 created accounts; now AUTH-01 does, and AUTH-02 moved off the path); Ilgar chain = 9.5 days; BOOKING-01 → BOOKING-02 → NOTIFY-02 = 12.5 days → **≈ 27 agent-days from TECH-01 to NOTIFY-02** — **unchanged** by D-56…D-60. Rufat in parallel with the Ilgar chain: AUTH-02 (2.5) + PROFILE-05 (2.5) + PROFILE-02 (2.5) + PROFILE-04 (1) = 8.5 of 9.5 days → slack shrinks from ≈ 2.5 to ≈ 1 day; if Rufat slips, BOOKING-01 waits. Option (Nigar): Ilgar takes SERVICE-01 later and Rufat takes PROFILE-04 after BOOKING-01 (it is not needed by booking).

Mobile (not critical): UI-30 grows S → M (+1.5 days), new UI-32 (S, +1 day) — Yuri ≈ 18.5 days; Ivan unchanged (UI-21 stays M: three sign-in methods replace phone + OTP + password + strength + forgot-password).

**Release-date risks outside the code (D-58):** (1) Google Play personal account → mandatory closed test, 12 testers × 14 days, before production access (Q-65) — must start ≥ 14 days before launch, in parallel with R1-07; (2) Apple Developer Program and Google OAuth clients are needed for UI-21 on real devices and for AUTH-02 staging tests, i.e. earlier than D-39 (Q-66).

Parallel streams that start now (no backend needed):
1. Aleksandra: **updated** prototypes — sign-in screen (Apple / Google / email, legal line), email + code screens, onboarding name step with phone, appointment card and detail with «Zəng et» / «Mesaj», Settings email + deletion by code; spec `specs/screens/A2-sign-in.md` (replaces `A2-password-and-reset.md`); plus those already planned.
2. Ivan: UI-20 on mocks generated from OpenAPI 0.4.0.
3. Fidan: UI-10 on MSW mocks (no change from D-56…D-60 except `master.phoneNumber` = contact phone).
4. Leyla: review of D-56 auth design (Q-68) before AUTH-01 starts.

Suggested sprint grouping:

| Sprint | Backend | Web | Mobile |
|---|---|---|---|
| 1 | TECH-01, PROFILE-06, AUTH-01, PROFILE-03, PROFILE-01 | prototype review, scaffold, CSP/headers | UI-20, UI-21 (mocks → API) |
| 2 | AUTH-02, PROFILE-05, PROFILE-02, PROFILE-04, SERVICE-01, CLIENT-01, APPT-01, AUTH-03 | UI-10 on mocks | UI-22, UI-23, UI-24, UI-25 |
| 3 | BOOKING-01, BOOKING-02, NOTIFY-01, NOTIFY-02 | UI-10 integration | UI-26, UI-27, UI-28, UI-29, UI-30, UI-31, UI-32 |
| 4 | fixes | fixes | fixes; R1-07 regression; Google Play closed test running if needed (Q-65) |

## Blockers outside the team

| Item | Needed by | Owner |
|---|---|---|
| Buying `sheasy.az` + `sheasy.com` (D-38, D-47; at the end, D-39) | UI-10 deploy, CORS, share texts on prod, `no-reply@sheasy.az` sender domain | Tural |
| Email provider account (choice by Qabil, R1-06) | AUTH-01 on staging/prod (dev uses stub) | Tural (account) + Qabil |
| Apple Developer Program account; Sign in with Apple key; bundle id | AUTH-02 staging, UI-21 on device, store release (Q-66) | Tural (account) + Qabil |
| Google Cloud project with OAuth clients (iOS, Android, server) | AUTH-02 staging, UI-21 on device (Q-66) | Tural (account) + Qabil |
| Google Play developer account type (personal vs organization) — closed-test rule (Q-65) | store release on Android | Tural |
| Firebase project (FCM) for dev/stg/prod | NOTIFY-02, UI-29 | Tural (account) + Qabil |
| Cloudflare account for Turnstile keys (only to be able to switch `BOOKING_CAPTCHA_ENABLED` on; dev uses Cloudflare test keys) | BOOKING-02 / UI-10 on prod | Tural (account, D-39) + Qabil |
| Lawyer opinion on EU storage and US sub-processors (Q-55) — now incl. the email provider, Google and Apple sign-in | public release | Tural |
| Privacy Policy + Terms texts with versions (Q-56) | AUTH-01 versions, UI-10, UI-21, store release | lawyer → Fidan publishes |
| Hosting accounts (D-35, D-37) | R1-06 | Tural (on Qabil's comparison) |
| R1-06 security checklist (`specs/release-1.md` §8.1) | first public deploy | Qabil |
