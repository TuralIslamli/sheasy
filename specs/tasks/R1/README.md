# Release 1 — task breakdown

Source spec: `specs/release-1.md` · API: `specs/api.openapi.yaml` 0.3.0 · Data: `specs/data-models.md` · Push: `specs/push-matrix.md` · Security: `docs/SECURITY.md`
Author: Sergei · Created 2026-11-28 · Updated 2026-11-29 (D-43…D-48) · **29 tasks** (16 backend, 1 web, 12 mobile)

Complexity: **S** ≤ 1 day · **M** 2–3 days · **L** 4–6 days (agent-days, estimate; midpoints S = 1, M = 2.5, L = 5 used for the path below). Every junior task is reviewed by the senior of the same direction. Tasks marked with Leyla need security review before merge.

## What changed on 2026-11-29

| Decision | Effect on tasks |
|---|---|
| D-43 schedule | PROFILE-03 reworked (hours + breaks); **new PROFILE-05** (days off + schedule conflicts, Rufat); BOOKING-01 slot engine + vectors V11–V15; UI-24 reworked (S → M); **new UI-31** (days off, conflicts sheet, calendar marks); UI-22 API shape; new prototype `docs/design/prototypes/schedule/` (Aleksandra) |
| D-44 client never cancels | Checked: BOOKING-02, UI-10, push-matrix, release-1 — no cancel endpoint/link anywhere; UI-28 shows «Nömrəniz … müştəriyə göstərilir» |
| D-45 no commercial limits | SERVICE-01, UI-23: 50-services limit and `SERVICE_LIMIT_REACHED` removed; anti-spam limits kept |
| D-46 immediate deletion | PROFILE-04, UI-30: confirmed immediate, irreversible, one confirmation; backups ≤ 30 days |
| D-47 domains | `sheasy.az` / `api.sheasy.az` defaults in OpenAPI servers, release-1, PROFILE-01, UI-10, UI-20, UI-28; `sheasy.com` → 308 |
| D-48 Leyla review | AUTH-00 (trusted proxy, headers, logs, JWT vs `password_changed_at`), AUTH-01 (prefix config, daily SMS cap + alerts, metric), AUTH-02/03 (NFC, common list, phone digits, Terms/Privacy acceptance, refresh grace), BOOKING-01 (internal key bucket, `captchaRequired`), BOOKING-02 (L5 = 20, L7, unified 429, phone hash, Turnstile), NOTIFY-02/UI-29 (Android private), PROFILE-02 (reserved slugs), CLIENT-01 (no query in logs), UI-10 (CSP, consent EU, generic limit text, Turnstile), UI-20/25/30 (encrypted Hive cache, no backup, wipe), R1-06 checklist in release-1 §8.1 |

## Backend (Rufat / Ilgar) — backlog R1-03

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [AUTH-00](AUTH-00-backend-foundation.md) | Backend foundation: scaffold, Flyway baseline (11 R1 tables), errors, JWT filter, rate limiter, trusted-proxy IP, security headers, PII-safe logs | Rufat | L | R1-06 (dev DB/Redis) | yes |
| [AUTH-01](AUTH-01-otp-request-verify.md) | SMS OTP request + verify, prefix config, global daily SMS cap + alerts | Rufat | M | AUTH-00 | yes |
| [AUTH-02](AUTH-02-register-login-refresh-logout.md) | Register (+ Terms/Privacy acceptance), login, refresh rotation with 30 s grace, logout; shared password policy (NFC, common list, phone digits) | Rufat | M | AUTH-01 | yes |
| [AUTH-03](AUTH-03-password-reset.md) | Password reset by OTP | Ilgar | S | AUTH-02 | yes |
| [PROFILE-01](PROFILE-01-me-profile-onboarding.md) | `/me`, profile update, onboarding flag, booking readiness | Ilgar | M | AUTH-02 | — |
| [PROFILE-02](PROFILE-02-slug.md) | Slug: random, from name, change, availability, history, reserved list | Rufat | M | AUTH-02, PROFILE-01 | yes |
| [PROFILE-03](PROFILE-03-working-hours.md) | Weekly working hours with breaks | Ilgar | S | AUTH-02 | — |
| [PROFILE-04](PROFILE-04-account-deletion.md) | Account deletion (immediate, irreversible) | Rufat | S | PROFILE-02 | yes |
| [PROFILE-05](PROFILE-05-days-off-and-schedule-conflicts.md) | **New.** Days off (date ranges) + schedule conflicts + `effectiveIntervals` | Rufat | M | PROFILE-03 | — |
| [SERVICE-01](SERVICE-01-services-crud.md) | Services CRUD (no count limit) | Ilgar | S | AUTH-02 | — |
| [CLIENT-01](CLIENT-01-clients.md) | Clients: find-or-create, list, search, detail, edit | Ilgar | M | AUTH-02 | — |
| [APPT-01](APPT-01-appointments.md) | Appointments: create, edit, status, list, overlap | Ilgar | M | SERVICE-01, CLIENT-01 | — |
| [BOOKING-01](BOOKING-01-public-profile-and-slots.md) | Public profile + slot engine (hours, breaks, days off) + slots endpoint + internal-key bucket | Rufat | L | PROFILE-01/02/03/05, SERVICE-01, APPT-01 | yes |
| [BOOKING-02](BOOKING-02-create-online-booking.md) | Online booking creation, idempotency, anti-spam L1–L7, Turnstile behind flag | Rufat | L | BOOKING-01 | yes |
| [NOTIFY-01](NOTIFY-01-device-registration.md) | Device (FCM token) registration | Ilgar | S | AUTH-02 | yes |
| [NOTIFY-02](NOTIFY-02-push-new-online-booking.md) | Push to master on new online booking (Android private) | Rufat | M | BOOKING-02, NOTIFY-01 | yes |

Recommended Ilgar order: PROFILE-03 → PROFILE-01 → SERVICE-01 → CLIENT-01 → APPT-01 → AUTH-03 → NOTIFY-01 (the first five feed the critical path).
Recommended Rufat order after AUTH-02: PROFILE-05 (as soon as PROFILE-03 is merged) → PROFILE-02 → PROFILE-04 → BOOKING-01 → BOOKING-02 → NOTIFY-02.

## Web (Fidan) — backlog R1-04

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [UI-10](UI-10-web-booking-page.md) | Public booking page `sheasy.az/<slug>` (CSP, consent EU, generic limit text, Turnstile behind flag, internal key for SSR) | Fidan | L | prototype (Aleksandra, update for empty-horizon, consent text, captcha slot); MSW mocks from OpenAPI 0.3.0 → BOOKING-01/02 for integration; Privacy Policy page (Q-56) | yes |

## Mobile (Ivan / Yuri) — backlog R1-05

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [UI-20](UI-20-mobile-api-foundation.md) | API client, secure session, encrypted cache (`SecureCache`), no backup, error mapping, generated models | Ivan | L | OpenAPI 0.3.0 (can start on mocks) | yes |
| [UI-21](UI-21-mobile-auth-integration.md) | Registration (+ Terms/Privacy line), login, forgot password on API; password rules D-22/D-48 | Ivan | M | UI-20, AUTH-01..03 | yes |
| [UI-22](UI-22-mobile-onboarding-name-hours.md) | Onboarding name + working hours (D-20, = MOB-05) | Yuri | M | UI-21, prototype, PROFILE-01/03 | — |
| [UI-23](UI-23-mobile-services.md) | Services screen (no limit) | Yuri | M | UI-20, prototype, SERVICE-01 | — |
| [UI-24](UI-24-mobile-working-hours-settings.md) | Work schedule screen: weekly hours + breaks | Yuri | M | UI-22 (`WorkHoursPicker`), PROFILE-03, **prototype `schedule/` (Aleksandra)** | — |
| [UI-25](UI-25-mobile-calendar-home-integration.md) | Calendar + Home on API, detail, statuses, Online badge, encrypted cache | Ivan | L | UI-20, APPT-01, prototype (detail) | yes (cache) |
| [UI-26](UI-26-mobile-appointment-form.md) | Create/edit appointment (SHEASY tap) | Ivan | L | UI-25, CLIENT-01, SERVICE-01, prototype | — |
| [UI-27](UI-27-mobile-clients.md) | Clients tab: list, search, detail | Yuri | M | UI-20, CLIENT-01, prototype | — |
| [UI-28](UI-28-mobile-online-booking-link.md) | «Online qeyd»: share link, readiness, slug, buffer, master-phone notice | Yuri | M | UI-20, PROFILE-01/02, prototype | — |
| [UI-29](UI-29-mobile-push.md) | FCM: permission, device registration, tap routing, private lock-screen | Ivan | M | UI-20, NOTIFY-01 (NOTIFY-02 for e2e), Firebase project | yes |
| [UI-30](UI-30-mobile-settings-account.md) | Settings: profile, language sync, legal links, logout, delete account (wipe cache) | Yuri | S | UI-20, PROFILE-01/04 | yes |
| [UI-31](UI-31-mobile-days-off-and-conflicts.md) | **New.** Days off, vacations, conflicts sheet, calendar day-off marks | Yuri | M | UI-24, UI-25 (calendar widgets), PROFILE-05, **prototype `schedule/` (Aleksandra)** | — |

## Order and critical path

```mermaid
flowchart LR
  ENV[R1-06 env Qabil] --> A0[AUTH-00] --> A1[AUTH-01] --> A2[AUTH-02]
  A2 --> A3[AUTH-03]
  A2 --> P3[PROFILE-03] --> P5[PROFILE-05]
  A2 --> P1[PROFILE-01] --> P2[PROFILE-02] --> P4[PROFILE-04]
  A2 --> S1[SERVICE-01]
  A2 --> C1[CLIENT-01]
  A2 --> N1[NOTIFY-01]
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
  PS[Prototype schedule Aleksandra] --> U24
  PS --> U31
  P5 --> U31
  U20 --> U23[UI-23]
  U20 --> U27[UI-27]
  U20 --> U28[UI-28]
  U20 --> U29[UI-29]
  U20 --> U30[UI-30]
  U26 --> QA
  U29 --> QA
  U31 --> QA
```

**Critical path (backend):** R1-06 → AUTH-00 (L) → AUTH-01 (M) → AUTH-02 (M) → Ilgar chain PROFILE-03 (S) → PROFILE-01 (M) → SERVICE-01 (S) → CLIENT-01 (M) → APPT-01 (M) → BOOKING-01 (L) → BOOKING-02 (L) → NOTIFY-02 (M) → R1-07.

Calculation with midpoints: AUTH-00…AUTH-02 = 10 days; Ilgar chain = 9.5 days (ends day 19.5); in parallel Rufat does PROFILE-05 (day 11–13.5), PROFILE-02 (13.5–16), PROFILE-04 (16–17) and waits ≈ 2.5 days; BOOKING-01 → BOOKING-02 → NOTIFY-02 = 12.5 days → **≈ 32 agent-days to NOTIFY-02** (range 27–37 with S/M/L bounds), then R1-07.

Impact of D-43/D-48 on the path: about +1.5 days (bigger PROFILE-03, more vectors and limits in BOOKING-01/02). PROFILE-05 itself is off the path (Rufat slack). The rest of the new work (~10 agent-days in total: PROFILE-05, UI-24 growth, UI-31, security AC across tasks) runs in parallel.

Option to shorten by ≈ 1 day (Nigar decides): Rufat takes SERVICE-01 in his slack after PROFILE-04; Ilgar chain becomes PROFILE-03 → PROFILE-01 → CLIENT-01 → APPT-01.

Mobile path (not critical): Ivan UI-20 (L) → UI-25 (L) → UI-26 (L) ≈ 15 days + UI-21, UI-29 ≈ 20 days total; Yuri ≈ 16 days; UI-24/UI-31 wait for the `schedule/` prototype, can be built on mocks before PROFILE-05 is deployed.

Parallel streams that start now (no backend needed):
1. Aleksandra: **new** prototype `docs/design/prototypes/schedule/` (weekly hours + breaks, days off list/editor, conflicts sheet, calendar day-off marker) and spec `specs/screens/M-schedule.md`; updates to booking-page prototype (empty 30-day state, consent text with EU, single limit message, Turnstile slot) and to the registration password step (Terms/Privacy line); plus the prototypes already planned (onboarding name/hours, services, appointment detail + form, clients, online booking screen, settings, forgot password).
2. Ivan: UI-20 on mocks generated from OpenAPI 0.3.0.
3. Fidan: UI-10 on MSW mocks after the booking-page prototype is approved.
4. Leyla: review of the D-48 changes in this spec set (optional before AUTH-00 starts; mandatory in PRs as listed).

Suggested sprint grouping:

| Sprint | Backend | Web | Mobile |
|---|---|---|---|
| 1 | AUTH-00, AUTH-01, AUTH-02, PROFILE-03, PROFILE-01 | prototype review, scaffold, CSP/headers | UI-20, UI-21 (mocks → API) |
| 2 | PROFILE-05, PROFILE-02, PROFILE-04, SERVICE-01, CLIENT-01, APPT-01, AUTH-03 | UI-10 on mocks | UI-22, UI-23, UI-24, UI-25 |
| 3 | BOOKING-01, BOOKING-02, NOTIFY-01, NOTIFY-02 | UI-10 integration | UI-26, UI-27, UI-28, UI-29, UI-30, UI-31 |
| 4 | fixes | fixes | fixes; R1-07 regression |

## Blockers outside the team

| Item | Needed by | Owner |
|---|---|---|
| Buying `sheasy.az` + `sheasy.com` (D-38, D-47; at the end, D-39) | UI-10 deploy, CORS, share texts on prod | Tural |
| SMS provider contract LocalSMS.az (Q-14) | AUTH-01 on staging/prod (dev uses stub) | Tural |
| Firebase project (FCM) for dev/stg/prod | NOTIFY-02, UI-29 | Tural (account) + Qabil |
| Cloudflare account for Turnstile keys (only to be able to switch `BOOKING_CAPTCHA_ENABLED` on; dev uses Cloudflare test keys) | BOOKING-02 / UI-10 on prod | Tural (account, D-39) + Qabil |
| Lawyer opinion on EU storage and US sub-processors (Q-55) | public release | Tural |
| Privacy Policy + Terms texts with versions (Q-56) | AUTH-02 / BOOKING-02 versions, UI-10, UI-21, store release | lawyer → Fidan publishes |
| Hosting accounts (D-35, D-37) | R1-06 | Tural (on Qabil's comparison) |
| R1-06 security checklist (`specs/release-1.md` §8.1) | first public deploy | Qabil |
