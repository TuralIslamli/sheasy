# Release 1 — task breakdown

Source spec: `specs/release-1.md` · API: `specs/api.openapi.yaml` 0.2.0 · Data: `specs/data-models.md` · Push: `specs/push-matrix.md`
Author: Sergei · 2026-11-28 · 27 tasks (15 backend, 1 web, 11 mobile)

Complexity: **S** ≤ 1 day · **M** 2–3 days · **L** 4–6 days (agent-days, estimate). Every junior task is reviewed by the senior of the same direction. Tasks marked with Leyla need security review before merge (R1-02).

## Backend (Rufat / Ilgar) — backlog R1-03

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [AUTH-00](AUTH-00-backend-foundation.md) | Backend foundation: scaffold, Flyway baseline (all R1 tables), errors, JWT filter, rate limiter, PII-safe logs | Rufat | L | R1-06 (dev DB/Redis) | yes |
| [AUTH-01](AUTH-01-otp-request-verify.md) | SMS OTP request + verify, SMS abstraction (stub / LocalSMS) | Rufat | M | AUTH-00 | yes |
| [AUTH-02](AUTH-02-register-login-refresh-logout.md) | Register, login, refresh rotation, logout | Rufat | M | AUTH-01 | yes |
| [AUTH-03](AUTH-03-password-reset.md) | Password reset by OTP | Ilgar | S | AUTH-02 | yes |
| [PROFILE-01](PROFILE-01-me-profile-onboarding.md) | `/me`, profile update, onboarding flag, booking readiness | Ilgar | M | AUTH-02 | — |
| [PROFILE-02](PROFILE-02-slug.md) | Slug: random, from name, change, availability, history | Rufat | M | AUTH-02, PROFILE-01 | yes |
| [PROFILE-03](PROFILE-03-working-hours.md) | Weekly working hours | Ilgar | S | AUTH-02 | — |
| [PROFILE-04](PROFILE-04-account-deletion.md) | Account deletion | Rufat | S | PROFILE-02 | yes |
| [SERVICE-01](SERVICE-01-services-crud.md) | Services CRUD | Ilgar | S | AUTH-02 | — |
| [CLIENT-01](CLIENT-01-clients.md) | Clients: find-or-create, list, search, detail, edit | Ilgar | M | AUTH-02 | — |
| [APPT-01](APPT-01-appointments.md) | Appointments: create, edit, status, list, overlap | Ilgar | M | SERVICE-01, CLIENT-01 | — |
| [BOOKING-01](BOOKING-01-public-profile-and-slots.md) | Public profile + slot engine + slots endpoint | Rufat | L | PROFILE-01/02/03, SERVICE-01, APPT-01 | yes |
| [BOOKING-02](BOOKING-02-create-online-booking.md) | Online booking creation, idempotency, anti-spam | Rufat | L | BOOKING-01 | yes |
| [NOTIFY-01](NOTIFY-01-device-registration.md) | Device (FCM token) registration | Ilgar | S | AUTH-02 | yes |
| [NOTIFY-02](NOTIFY-02-push-new-online-booking.md) | Push to master on new online booking | Rufat | M | BOOKING-02, NOTIFY-01 | yes |

## Web (Fidan) — backlog R1-04

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [UI-10](UI-10-web-booking-page.md) | Public booking page `{WEB_DOMAIN}/<slug>` | Fidan | L | prototype (Aleksandra); on MSW mocks from OpenAPI → BOOKING-01/02 for integration; Privacy Policy page | yes |

## Mobile (Ivan / Yuri) — backlog R1-05

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [UI-20](UI-20-mobile-api-foundation.md) | API client, secure session, error mapping, generated models | Ivan | L | OpenAPI 0.2.0 (can start on mocks) | yes |
| [UI-21](UI-21-mobile-auth-integration.md) | Registration, login, forgot password on API; password strength D-22 | Ivan | M | UI-20, AUTH-01..03 | yes |
| [UI-22](UI-22-mobile-onboarding-name-hours.md) | Onboarding name + working hours (D-20, = MOB-05) | Yuri | M | UI-21, prototype, PROFILE-01/03 | — |
| [UI-23](UI-23-mobile-services.md) | Services screen | Yuri | M | UI-20, prototype, SERVICE-01 | — |
| [UI-24](UI-24-mobile-working-hours-settings.md) | Working hours editor | Yuri | S | UI-22 (`WorkHoursPicker`), PROFILE-03 | — |
| [UI-25](UI-25-mobile-calendar-home-integration.md) | Calendar + Home on API, detail, statuses, Online badge | Ivan | L | UI-20, APPT-01, prototype (detail) | — |
| [UI-26](UI-26-mobile-appointment-form.md) | Create/edit appointment (SHEASY tap) | Ivan | L | UI-25, CLIENT-01, SERVICE-01, prototype | — |
| [UI-27](UI-27-mobile-clients.md) | Clients tab: list, search, detail | Yuri | M | UI-20, CLIENT-01, prototype | — |
| [UI-28](UI-28-mobile-online-booking-link.md) | «Online qeyd»: share link, readiness, slug, buffer | Yuri | M | UI-20, PROFILE-01/02, prototype | — |
| [UI-29](UI-29-mobile-push.md) | FCM: permission, device registration, tap routing | Ivan | M | UI-20, NOTIFY-01 (NOTIFY-02 for e2e), Firebase project | yes |
| [UI-30](UI-30-mobile-settings-account.md) | Settings: profile, language sync, logout, delete account | Yuri | S | UI-20, PROFILE-01/04 | yes |

## Order and critical path

```mermaid
flowchart LR
  ENV[R1-06 env Qabil] --> A0[AUTH-00] --> A1[AUTH-01] --> A2[AUTH-02]
  A2 --> A3[AUTH-03]
  A2 --> P1[PROFILE-01] --> P2[PROFILE-02] --> P4[PROFILE-04]
  A2 --> P3[PROFILE-03]
  A2 --> S1[SERVICE-01]
  A2 --> C1[CLIENT-01]
  A2 --> N1[NOTIFY-01]
  S1 --> AP[APPT-01]
  C1 --> AP
  P2 --> B1[BOOKING-01]
  P3 --> B1
  AP --> B1 --> B2[BOOKING-02] --> N2[NOTIFY-02]
  N1 --> N2
  N2 --> QA[R1-07 regression Idrak]
  PR[Prototypes Aleksandra] --> W[UI-10 web]
  B2 --> W --> QA
  U20[UI-20] --> U21[UI-21] --> U22[UI-22] --> U24[UI-24]
  U20 --> U25[UI-25] --> U26[UI-26]
  U20 --> U23[UI-23]
  U20 --> U27[UI-27]
  U20 --> U28[UI-28]
  U20 --> U29[UI-29]
  U20 --> U30[UI-30]
  U26 --> QA
  U29 --> QA
```

**Critical path (backend, sequential):** R1-06 → AUTH-00 → AUTH-01 → AUTH-02 → CLIENT-01 ∥ SERVICE-01 → APPT-01 → BOOKING-01 → BOOKING-02 → NOTIFY-02 → R1-07. Rough length: L + M + M + M + M + L + L + M ≈ 22–28 agent-days of Rufat/Ilgar if not parallelized; with Ilgar running PROFILE-01/03, SERVICE-01, CLIENT-01, NOTIFY-01 in parallel to Rufat, the path is AUTH-00 → AUTH-01 → AUTH-02 → PROFILE-02 → BOOKING-01 → BOOKING-02 → NOTIFY-02 (Rufat) waiting on APPT-01 (Ilgar).

Parallel streams that start now (no backend needed):
1. Aleksandra: prototypes for booking page, onboarding name/hours, services, working hours, appointment detail + form, clients, online booking screen, settings, forgot password.
2. Ivan: UI-20 on mocks generated from OpenAPI 0.2.0.
3. Fidan: UI-10 on MSW mocks after the booking-page prototype is approved.
4. Leyla (R1-02): review of `specs/release-1.md` §6.2–6.4, §6.13, §6.15 and Q-31…Q-33, Q-39, Q-41…Q-43 **before** AUTH-01 and BOOKING-02 implementation.

Suggested sprint grouping:

| Sprint | Backend | Web | Mobile |
|---|---|---|---|
| 1 | AUTH-00, AUTH-01, AUTH-02, PROFILE-01, PROFILE-03, SERVICE-01 | prototype review, scaffold | UI-20, UI-21 (mocks → API) |
| 2 | AUTH-03, PROFILE-02, CLIENT-01, APPT-01, NOTIFY-01 | UI-10 on mocks | UI-22, UI-23, UI-24, UI-25 |
| 3 | BOOKING-01, BOOKING-02, NOTIFY-02, PROFILE-04 | UI-10 integration | UI-26, UI-27, UI-28, UI-29, UI-30 |
| 4 | fixes | fixes | fixes; R1-07 regression |

## Blockers outside the team

| Item | Needed by | Owner |
|---|---|---|
| Domain choice `sheasy.az` / `sheasy.com` (Q-48) | UI-10 deploy, push/share texts, CORS | Tural |
| SMS provider contract LocalSMS.az (Q-14) | AUTH-01 on staging/prod (dev uses stub) | Tural |
| Firebase project (FCM) for dev/stg/prod | NOTIFY-02, UI-29 | Tural (account) + Qabil |
| Privacy Policy + Terms pages, with version | BOOKING-02 consent, UI-10, store release | Tural + Leyla + Fidan |
| Hosting (D-35) | R1-06 | Tural (on Qabil's comparison) |
