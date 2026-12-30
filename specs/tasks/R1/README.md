# Release 1 — task breakdown

Source spec: `specs/release-1.md` · API: `specs/api.openapi.yaml` 0.9.2 · Data: `specs/data-models.md` · Push: `specs/push-matrix.md` · Security: `docs/SECURITY.md`
Author: Sergei · Created 2026-11-28 · Updated 2026-11-29 (D-43…D-48, D-56…D-60; security review F-01…F-14; Tural Q-64/65/66) · **32 tasks** (+ FB-02, 18.12.2026) (18 backend, 1 web, 13 mobile)

Complexity: **S** ≤ 1 day · **M** 2–3 days · **L** 4–6 days (agent-days, estimate; midpoints S = 1, M = 2.5, L = 5 used for the path below). Every junior task is reviewed by the senior of the same direction. Tasks marked with Leyla need security review before merge.

## What changed on 2026-11-29 (third update: security review of passwordless sign-in, Tural decisions)

Source: `docs/security/R1-auth-passwordless-review.md` (Leyla); all findings F-01…F-14 + logout-all accepted by Nigar. OpenAPI 0.4.0 → **0.5.0** (only auth, `/me/email/*`, `DELETE /v1/me` changed; mocks of other endpoints from 0.4.0 stay valid).

| Finding / decision | Effect on tasks |
|---|---|
| F-01 🔴 email change too easy | **AUTH-03 rewritten** (S → **M**): code to the current address, then to the new one (`verify-current`, `resend-new`), other sessions and devices revoked, new token pair in `confirm`; **UI-30** three-step flow |
| F-02 atomic code check | AUTH-01 rule 10a (Lua) + parallel AC (20 wrong / 2 correct); same tests in AUTH-03, PROFILE-04 |
| F-03 trusted-domain linking | AUTH-02 rule 5a, `409 EMAIL_SIGN_IN_REQUIRED`; UI-21 handling |
| F-04 limits as config, metric, cap without deploy | AUTH-01 rules 7, 19a, 19b; R1-06 runbook (release-1 §8.1) |
| F-05 superseded refresh pair | AUTH-01 rule 15 + AC; UI-20 single-flight note |
| F-06 log out on all devices | **New AUTH-04** (S, Ilgar); UI-30 «Bütün cihazlardan çıx» |
| F-07 Apple re-auth for deletion | PROFILE-04 (S → **M**), `DELETE /v1/me` Apple variant, `REAUTH_FAILED`; UI-30 «Apple ilə təsdiqlə» |
| F-08 Apple token AAD + `v1:` + key length | AUTH-02 rules 7, 7a, 7b; `data-models.md` §2 (column text only, no DDL change) |
| F-09 support runbook, F-14 Privacy / Data Safety / Apple email | release-1 §8.2 (Nigar), §8.1 blocker mark |
| F-10 Keychain `first_unlock_this_device` | UI-20 `SessionStore`, UI-21 rule 6 |
| F-11 no mocks in release | UI-20 rule 4 + CI AC, UI-21 AC, AUTH-02 rule 12a |
| F-12 «if not you» line | release-1 §9 `email_change_body`, new `email_change_current_*` |
| F-13 `azp` | AUTH-02 rule 1, new config `GOOGLE_AZP_CLIENT_IDS` (⚠️ Q-71) |
| Tural Q-65: personal Google Play | release-1 §11 rule 4: closed test ≥ 12 testers × 14 days as a separate stage parallel to R1-07 |
| Tural Q-66: accounts in advance, Apple personal | Blockers table below |
| UI-30 scope | M → **L** |

PROFILE-06 and `data-models.md` §16 are **not** changed: no table or column changes; new config keys (`OTP_*`, `SOCIAL_IP_15MIN`, `GOOGLE_AZP_CLIENT_IDS`) and checks are added by AUTH-01 / AUTH-02.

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
| [AUTH-01](AUTH-01-email-code-sign-in.md) | **Rewritten.** Sign-in by email code (one flow), account creation, legal versions, `EmailSender`, email caps + alerts; atomic code check (Lua); limits as config + metric + runtime cap; sessions, refresh rotation with 30 s grace + superseded pairs, logout | Rufat | M | PROFILE-06 | yes |
| [AUTH-02](AUTH-02-google-apple-sign-in.md) | **Rewritten.** Google Sign-In + Sign in with Apple, linking by verified email for trusted domains only (`EMAIL_SIGN_IN_REQUIRED`), `azp`, Apple token storage (AAD, `v1:`) + revoker | Rufat | M | AUTH-01 | yes |
| [AUTH-03](AUTH-03-change-email.md) | **Rewritten (F-01).** Change of the account email: code to the current, then to the new address; other sessions revoked | Ilgar | M | AUTH-01, PROFILE-01 | yes |
| [AUTH-04](AUTH-04-logout-all-devices.md) | **New (F-06).** Log out on all devices | Ilgar | S | AUTH-01 | yes |
| [PROFILE-01](PROFILE-01-me-profile-onboarding.md) | `/me` (email, sign-in methods), profile update (+ contact phone), onboarding flag, booking readiness | Ilgar | M | AUTH-01 | — |
| [PROFILE-02](PROFILE-02-slug.md) | Slug: random, from name, change, availability, history, reserved list | Rufat | M | AUTH-01, PROFILE-01 | yes |
| [PROFILE-03](PROFILE-03-working-hours.md) | Weekly working hours with breaks | Ilgar | S | AUTH-01 | — |
| [PROFILE-04](PROFILE-04-account-deletion.md) | Account deletion by email code or by Sign in with Apple (F-07), Apple revoke (immediate, irreversible) | Rufat | M | AUTH-02, PROFILE-02 | yes |
| [PROFILE-05](PROFILE-05-days-off-and-schedule-conflicts.md) | Days off (date ranges) + schedule conflicts + `effectiveIntervals` | Rufat | M | PROFILE-03 | — |
| [SERVICE-01](SERVICE-01-services-crud.md) | Services CRUD (no count limit) | Ilgar | S | AUTH-01 | — |
| [CLIENT-01](CLIENT-01-clients.md) | Clients: find-or-create, list, search, detail, edit | Ilgar | M | AUTH-01 | — |
| [APPT-01](APPT-01-appointments.md) | Appointments: create, edit, status, list, overlap | Ilgar | M | SERVICE-01, CLIENT-01 | — |
| [BOOKING-01](BOOKING-01-public-profile-and-slots.md) | Public profile + slot engine (hours, breaks, days off) + slots endpoint + internal-key bucket | Rufat | L | PROFILE-01/02/03/05, SERVICE-01, APPT-01 | yes |
| [BOOKING-02](BOOKING-02-create-online-booking.md) | Online booking creation, idempotency, anti-spam L1–L7, Turnstile behind flag | Rufat | L | BOOKING-01 | yes |
| [NOTIFY-01](NOTIFY-01-device-registration.md) | Device (FCM token) registration | Ilgar | S | AUTH-01 | yes |
| [NOTIFY-02](NOTIFY-02-push-new-online-booking.md) | Push to master on new online booking (Android private) | Rufat | M | BOOKING-02, NOTIFY-01 | yes |

Recommended Ilgar order: PROFILE-03 → PROFILE-01 → SERVICE-01 → CLIENT-01 → APPT-01 → AUTH-03 → AUTH-04 → NOTIFY-01 (the first five feed the critical path).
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
| [UI-30](UI-30-mobile-settings-account.md) | Settings: profile (+ phone), email + three-step change, language sync, legal links, logout, log out on all devices, delete account by code or Apple (wipe cache) | Yuri | L | UI-20, UI-21 (code input), PROFILE-01/04, AUTH-03, AUTH-04, **updated settings prototype (Aleksandra)** | yes |
| [UI-31](UI-31-mobile-days-off-and-conflicts.md) | Days off, vacations, conflicts sheet, calendar day-off marks | Yuri | M | UI-24, UI-25, PROFILE-05, prototype `schedule/` | — |
| [UI-32](UI-32-mobile-call-and-whatsapp.md) | **New.** «Zəng et» / «Mesaj» (WhatsApp + reminder text) on cards and in the detail | Yuri | S | UI-25, **updated card prototype (Aleksandra, D-60)** | — |

## Added on 2026-12-23

Not counted in the 32 tasks above and not on the critical path.

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [CLIENT-02](CLIENT-02-delete-client.md) | Delete a client: personal data erased, appointments and amounts stay (`client: null`), migration V10, OpenAPI 0.9.2 (D-211, D-219). Server and app done, review in progress | Rufat (server), Ivan (app) | L | CLIENT-01, TECH-56, TECH-77 | yes |
| [AUD-08](AUD-08-small-view-fixes.md) | Service chips by text width, one «+» in the Calendar, hint in the card before the start, button labels not cut, «tap +» only on «Hamısı» (D-218, D-220) | Yuri (review Ivan) | S | CLIENT-02 | — |
| [TECH-75](TECH-75-client-phone-and-new-client.md) | Taken phone shown before saving, new client from the typed name, one phone rule for all four phone fields (search, `00994…`, refused paste) (D-218, D-220) | Ivan | M | CLIENT-02, AUD-08 | yes |
| [TECH-88](TECH-88-appointments-auto-reload.md) | Open app re-reads appointments once a minute, a stale answer never returns a deleted client (D-217, D-220) | Ivan | S | CLIENT-02, AUD-08 | — |
| [TECH-89](TECH-89-load-error-looks-empty.md) | A load error must not look like «empty»: five places get a message with retry (D-218, D-220) | Yuri (review Ivan) | M | TECH-75, TECH-88 | — |
| [TECH-96](TECH-96-client-gone-elsewhere.md) | A client deleted elsewhere or after a lost answer: the card closes with a message, the list and the cache are cleaned (D-222) | Ivan | S | TECH-75, TECH-88 | — |
| [TECH-101](TECH-101-delete-account-resend-code.md) | Account deletion: resend the code with a countdown; the three screens with an emailed code behave the same, dead end in the email change fixed (D-225) | Yuri (review Ivan) | S–M | — | yes |
| [TECH-102](TECH-102-online-booking-switched-off.md) | «Online qeyd» with bookings switched off: the switch and the link stay, the screen says what clients see; no «turn it on» card on Home (D-226) | Yuri (review Ivan) | M | TECH-89 | — |
| [TECH-103](TECH-103-delete-asks-first.md) | Every deletion sent to the server asks first: a question for the common break; service and day off delete inside the dialog, like a client (D-225, D-226) | Yuri (review Ivan) | S–M | — | — |
| [TECH-105](TECH-105-off-day-hours-text.md) | Two texts on «İş qrafiki» promised what the server does not do: hours of a switched-off day, deleting a day off; new texts only (D-226) | Yuri (review Ivan) | S | — | — |
| [TECH-106](TECH-106-snackbar-position.md) | All bottom messages: one place clear of the «+» and pinned buttons, one at a time, the changed row stays visible (D-226) | Ivan (checked by Idrak and Aleksandra, no code review) | M | TECH-101, 102, 103, 107 | — |
| [TECH-107](TECH-107-phone-hint-and-inactive-button.md) | One look and one line of help for the four phone fields; a tap on the inactive main button shows what is missing (D-226) | Ivan (checked by Idrak and Aleksandra, no code review) | M | TECH-75, TECH-89 | — |
| [TECH-111](TECH-111-reload-pause-and-profile-probe.md) | Back online: screens reload with a 10 s pause; the background profile check never overlaps itself (D-228) | Ivan (a look by Leyla) | S | TECH-89 | yes |
| [TECH-113](TECH-113-clients-next-page-after-reload.md) | «Müştərilər»: the next page loads when the end of the list was reached during a reload (D-228) | Yuri (review Ivan) | S | TECH-89 | — |
| [TECH-114](TECH-114-repeat-tap-guard.md) | Every button with a write request: a repeated tap sends one request; inventory of 29 actions (D-228, D-230) | Ivan | M | TECH-107 | — |
| [TECH-116](TECH-116-unexpected-response-body.md) | A body outside the contract is an ordinary error, never an endless spinner or a false «saved» (D-230) | Ivan (a look by Leyla) | S–M | — | yes |
| [TECH-117](TECH-117-inactive-primary-button.md) | The label of the inactive main button is readable: two colour tokens, three places | Ivan (checked by Idrak and Aleksandra) | S | TECH-107 | — |
| [TECH-119](TECH-119-example-email-not-accepted.md) | The example address from the email hint is not accepted as input: sign-in and email change (Tural, 2026-12-23) | Ivan (a look by Leyla) | S | TECH-101, TECH-107 | yes |
| [TECH-122](TECH-122-portrait-only.md) | On phones the app is portrait only: iOS plists, Android manifest, CI checks; the iOS build is for iPhone only, no iPad (D-241, D-243) | Yuri (review Ivan) | S | TECH-121 (order only) | — |
| [FB-16](../../screens/C-bottom-bar-fab.md) | The «+» button of the bottom bar: «Linza», without a rim in the dark theme (D-229) | Ivan (checked by Idrak and Aleksandra) | S–M | — | — |
| [FB-10](../FB-10-partial-working-day.md), mobile | Custom hours for one date, opened from the Calendar (D-227). Code ready, branch `feat/FB-10-special-days-mobile` | Ivan | M | FB-10 backend | — |
| [FB-13b](../FB-13-unclosed-appointments-and-completed-price.md) | Home block «Bağlanmamış qeydlər», variant A «List» (D-227, D-230) | Ivan | M | FB-13a, TECH-114 | — |

Batch 8 order (D-220, D-222): AUD-08 → TECH-75 and TECH-88 in parallel → TECH-89 and TECH-96 in parallel.

### Batch 9: order and shared files

Base: `chore/acceptance-candidate-9` (`06319d8`): batch 8, TECH-101 and TECH-107 merged; TECH-103 with TECH-105 ready, in review. Yuri has one line, Ivan three parallel lines (PO, 2026-12-23, 15:06):

| Line | Order |
|---|---|
| Yuri | TECH-113 → TECH-102 → TECH-122 (after TECH-121) |
| Ivan 1 | TECH-114 → TECH-111 → FB-13b → **TECH-106, last of all** |
| Ivan 2 | review of TECH-103 → visual fixes → merge of FB-10 mobile → TECH-116 |
| Ivan 3 | FB-16 → TECH-117 → rule 23 of TECH-101 together with TECH-119 |

Shared files (`apps/mobile/lib/`; ● = the task changes the file):

| File | 101 | 102 | 103 | 105 | 106 | 107 |
|---|---|---|---|---|---|---|
| `l10n/intl_{az,ru,en}.arb` | | ● | ● | ● | | ● |
| `features/settings/presentation/email_change_screen.dart` | ● | | | | ● | |
| `features/online_booking/presentation/online_booking_screen.dart` | | ● | | | ● | |
| `features/home/presentation/home_screen.dart` | | ● | | | ● | |
| `features/schedule/presentation/day_off_editor_sheet.dart` | | | ● | | ● | |
| `features/onboarding/presentation/widgets/onboarding_shell.dart` | | | | | ● | ● |
| `features/profile/presentation/profile_edit_screen.dart` | | | | | ● | ● |
| `features/appointment_form/presentation/appointment_form_sheet.dart` | | | | | ● | ● |
| `test/features/schedule/days_off_test.dart` | | | ● | ● | ● | |
| `test/features/settings/account_test.dart` | ● | | ● | | | |

- Between the two parallel lines (101, 103, 105, 102 against 107) the only shared files are `intl_*.arb`: different keys, conflicts are resolved by keeping both sides, then `flutter gen-l10n`.
- TECH-107 also changes the shared `core/widgets/primary_button.dart`. The sheets of TECH-103 only use it: new parameters are optional, no conflict.
- TECH-111 and TECH-116 share `core/providers/api_providers.dart`; TECH-116 also changes `core/api/api_client.dart`, `core/api/api_error.dart` and all nine repositories.
- TECH-114 changes the shared `core/widgets/primary_button.dart`, `core/widgets/confirm_dialog.dart` and the forms of TECH-103 and FB-10: whichever merges second adds the tests for the new buttons.
- FB-13b rewrites the block in `home_screen.dart` (also TECH-102 and TECH-106) and adds a message with «Geri al». TECH-106 counts 17 calls without it: recount before the start.
- TECH-113 and TECH-114 both edit `test/features/batch8_qa_test.dart`: different tests.
- TECH-117 changes `core/theme/tokens.dart`, `core/widgets/primary_button.dart` (also TECH-114), `features/schedule/presentation/sheet_helpers.dart` (also TECH-114) and `features/settings/presentation/delete_account_screen.dart`.
- FB-16 changes `core/navigation/sheasy_fab.dart`, `core/navigation/main_shell.dart` (also TECH-111) and `core/theme/colors.dart`.
- TECH-119 changes `features/auth/domain/email_format.dart`, `features/auth/presentation/email_entry_screen.dart`, `features/settings/presentation/email_change_screen.dart` (also TECH-106) and `intl_*.arb`; it removes the key `email_placeholder`.
- TECH-122 changes `ios/Runner/Info.plist`, `ios/Runner/Info-Debug.plist`, `android/app/src/main/AndroidManifest.xml` (from `apps/mobile/`) and `.github/workflows/mobile-ci.yml`: no shared files with the other tasks of batch 9. Tural chose «iPhone only» (D-243), so also `ios/Runner.xcodeproj/project.pbxproj`.
- TECH-111 (line 1) and TECH-116 (line 2) now run in different lines: whichever merges second takes the other's `api_providers.dart` first.
- TECH-106 touches 14 files that call a message, so it goes last. If Ivan is free earlier, he can check assumption A1 of TECH-106 (test renders, no code to merge).
- Files changed by one task only are in the «Files» section of each spec.

## Added on 2026-12-24 (batch 10)

Not counted in the 32 tasks above and not on the critical path. Status and the build of each task are in its file.

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [TECH-133](TECH-133-schedule-week-reload.md) | «İş qrafiki» never overwrites newer hours: the week is re-read before editing | Ivan | M | — | — |
| [TECH-134](TECH-134-sheet-height.md) | The appointment card and the other bottom sheets fit the screen and can always be closed | Ivan (frames checked by Aleksandra) | M | — | — |
| [TECH-135](TECH-135-audit2-app-small-fixes.md) | Small app fixes from the second scenario audit | Yuri (review Ivan) | — | — | yes |
| [TECH-136](TECH-136-booking-page-audit2.md) | Booking page: phone field, own number on the confirmation, chosen day, nearest free day | Fidan | M | — | yes |
| [TECH-137](TECH-137-booking-limits-config.md) | Limits of online booking become settings with new values | Rufat | S | — | yes |
| [TECH-138](TECH-138-audit2-round2-app-small-fixes.md) | Small app fixes from the second round of the audit | Yuri (review Ivan) | — | — | yes |

## Added on 2026-12-25 (batch 11)

Not counted in the 32 tasks above and not on the critical path. TECH-140 and TECH-130 of the same batch have no file of their own: their rules are in [TECH-75](TECH-75-client-phone-and-new-client.md) (rules 36–38), [TECH-102](TECH-102-online-booking-switched-off.md) (rules 17–18) and [TECH-96](TECH-96-client-gone-elsewhere.md) (rule 9).

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [TECH-143](TECH-143-clients-refresh-search-hint.md) | «Müştərilər»: pull to refresh, a silent re-read on return to the app, a notice instead of an error screen when the reload fails; the client search of the appointment form says when only the first matches are shown (D-293, D-297, D-300) | Yuri (review Ivan) | S | — | — |
| [TECH-149](TECH-149-status-filter-large-text.md) | Labels of the status filter in the Calendar and of «Gün / Tarix aralığı» stay on one line and share one size with large text (D-299, D-302) | Yuri (review Ivan) | S | TECH-143 (order only) | — |
| [TECH-150](TECH-150-clients-search-clear.md) | «Müştərilər»: clearing a search that found nothing never shows «no clients yet» while the answer is on its way (D-301) | set by the PO | S | TECH-143 | — |

## Added on 2026-12-25 (batch 12)

Not counted in the 32 tasks above and not on the critical path.

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [TECH-142](TECH-142-booking-page-leftovers.md) | Booking page leftovers: the consent tap is never lost, «Dəyiş» and the consent are off while sending, every 404 page has a tab title and the language switch, a refused phone paste is explained, layout at 320–430 px with text at 100 % and 200 % | Fidan (day tiles: Aleksandra) | M | the choice of Aleksandra (item 6 only) | yes (phone, consent) |
| [TECH-160](TECH-160-booking-page-after-qa.md) | Booking page, findings of the batch 12 check: the reason of a failed submit is visible without scrolling, no sideways scroll on step 2 with a non-Baku time zone and on the legal pages at 200 % text, a number pasted with dashes other than the hyphen is accepted (D-323) | Fidan | S | TECH-142 | — |
| [TECH-166](TECH-166-booking-page-screen-from-top.md) | Booking page: after a move forward (service chosen, «Davam et», booking confirmed) the new screen is shown from its top, so the words «Qeydiyyatınız təsdiqləndi» are seen without scrolling (D-328) | Fidan | S | TECH-160 | — |
| [TECH-167](TECH-167-booking-page-js-headroom.md) | Booking page: win back headroom in the first-load JS (120 kB of 120 kB after TECH-166, goal 117 kB or less) with no change of behaviour or look (D-329) | Fidan | S | TECH-166 | — |
| [TECH-179](TECH-179-booking-page-timeout-and-return.md) | Booking page, findings of the third flow audit, part C: a request with no answer for 20 s ends with the usual error and retry instead of an endless spinner; on return to the page the time step counts «today» again and reloads the times (D-354) | Fidan | S | TECH-167 | — |

## Added on 2026-12-28 (batch 13)

Not counted in the 32 tasks above and not on the critical path. All nine tasks are in one file, [TECH-151](TECH-151-app-fixes-batch13.md) (D-325, D-326, D-331, D-332, D-335, D-337, D-338). Eight of them are in the acceptance build since 28.12.2026 (PR #271); TECH-164 goes with BOOK-04.

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| TECH-151 | Switches: the status filter of the Calendar and «Gün / Tarix aralığı» get readable labels and a tap zone of at least 44 pt; the buffer chips tell the screen reader which one is selected | Yuri (review Ivan) | S | — | — |
| TECH-153 | «Müştərilər» and shared lines with large text: the name wraps, the search hint is shown in full, the icon grows with the text, the text next to a retry button names only the cause | Yuri (review Ivan) | S | TECH-155 (same file) | — |
| TECH-154 | Session data: nothing of an account is left on the screens or in the app's memory after sign-out, session expiry and account deletion | Ivan | S | — | yes |
| TECH-155 | A search after an error never shows the rows of an earlier search | Ivan | S | — | — |
| TECH-159 | A saved day never shows the old version of a changed appointment, nor the old name or phone of an edited client | Ivan | S | — | yes (data kept on the phone) |
| TECH-161 | A phone number pasted with dashes other than the hyphen is accepted in the app | Yuri (review Ivan) | S | — | — |
| TECH-163 | The two fixes of TECH-153 on the other screens: 23 error and hint lines, 13 texts next to a retry button | Yuri (review Ivan) | M | TECH-153 | — |
| TECH-164 | Tap zones of the calendar card («Ayı göstər / Yığ», month arrows) are at least 44 pt; done on the BOOK-04 feature branch | Ivan | S | BOOK-04b | — |
| TECH-168 | A screen that failed to load shows the same error card everywhere: «Profil», «E-poçt», the client card and «Onlayn qeyd»; the header keeps its colour on scroll | Ivan | S | TECH-163 | — |

## Added on 2026-12-28 (batch 14)

Not counted in the 32 tasks above and not on the critical path. Goes into the acceptance build before Tural's acceptance (D-150).

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [TECH-175](TECH-175-app-fixes-batch14.md) | Eleven small app fixes after the third flow audit: hours on a date beyond the 30-day booking window, a full link in the link field, limits and address hints of the email change, the real wait at the daily limit on sign-in and account deletion, the date when the link can be changed again, an error after the appointment card is closed, a lost answer to a status change, «Bağlanmamış qeydlər» at a new day and its title, the «Online» badge with large text | Yuri (1–5, 10, 11; review Ivan), Ivan (6–9) | M | — | yes (3, 4, 8, 11) |
| [TECH-181](TECH-181-limit-screens-one-wait.md) | Screens that show a code limit with a countdown (sign-in, email change, account deletion): the first line names only the reason, the wait is named once, by the countdown line (D-355) | Ivan | S | TECH-175 | — |

## Added on 2026-12-30 (Tural's remarks of 30.12)

Not counted in the 32 tasks above and not on the critical path.

| ID | Task | Owner | Size | Depends on | Leyla |
|---|---|---|---|---|---|
| [FB-18…FB-21, TECH-186, TECH-188, TECH-189](FB-18-21-tural-remarks-30-12.md) | New appointment without a preset time, day swipe in the Calendar, the policy over the booking page, consent without a checkbox, large text in Safari, equal form fields | Ivan, Yuri (app), Fidan (web) | see the file | — | — |
| [FB-17](FB-17-income-period.md) | Income for a period: card «Gəlir · bu ay» on Home and the screen «Gəlir» (D-381) | Ivan | M | view spec by Aleksandra | — |
| [TECH-187](TECH-187-text-scale-limit.md) | One text size limit of 200 % for the whole app and the places that break at 200 % | Ivan | S | together with FB-18, FB-19 | — |
| [TECH-190, TECH-191](TECH-190-191-pass-findings-30-12.md) | Texts about online booking are silent while the master has it switched off; a failed save with «Yenidən cəhd et» stays for 10 s | Ivan | S, XS | TECH-190 together with FB-18 | — |

## Order and critical path

```mermaid
flowchart LR
  A0[AUTH-00 merged] --> T1[TECH-01] --> P6[PROFILE-06] --> A1[AUTH-01]
  A1 --> A2[AUTH-02] --> P4[PROFILE-04]
  A1 --> P3[PROFILE-03] --> P5[PROFILE-05]
  A1 --> P1[PROFILE-01] --> P2[PROFILE-02] --> P4
  P1 --> A3[AUTH-03]
  A1 --> A4[AUTH-04]
  A4 --> U30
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
  QA --> CT[Google Play closed test: >= 12 testers x 14 days, parallel to R1-07, Q-65]
  CT --> PA[Play production access]
  PA --> REL[Store release iOS + Android]
  QA --> REL
```

**Critical path (backend), from now (AUTH-00 merged):** TECH-01 → PROFILE-06 (M) → AUTH-01 (M) → Ilgar chain PROFILE-03 (S) → PROFILE-01 (M) → SERVICE-01 (S) → CLIENT-01 (M) → APPT-01 (M) → BOOKING-01 (L) → BOOKING-02 (L) → NOTIFY-02 (M) → R1-07.

Calculation with midpoints (S = 1, M = 2.5, L = 5): PROFILE-06 + AUTH-01 = 5 days; Ilgar chain = 9.5 days; BOOKING-01 → BOOKING-02 → NOTIFY-02 = 12.5 days → **≈ 27 agent-days from TECH-01 to NOTIFY-02**. The security review (F-01…F-14) does not add a task to this path: AUTH-01 stays M (F-02, F-04, F-05 are inside it, at the upper end of M); AUTH-03 (S → M) and AUTH-04 (new S) are Ilgar's work after APPT-01, done in parallel with BOOKING-01/02 (Ilgar's load there: AUTH-03 2.5 + AUTH-04 1 + NOTIFY-01 1 = 4.5 of 12.5 days).
**Risk:** Rufat's parallel window grows: AUTH-02 (2.5) + PROFILE-05 (2.5) + PROFILE-02 (2.5) + PROFILE-04 (S → M, 2.5) = 10 days against the 9.5-day Ilgar chain → BOOKING-01 starts ≈ 0.5 day later (path ≈ 27.5 days) unless reassigned. Recommendation (Nigar decides): Rufat does AUTH-02 → PROFILE-05 → PROFILE-02 → BOOKING-01 and **Ilgar takes PROFILE-04** after AUTH-04 (Rufat reviews, Leyla reviews; AUTH-02 building blocks exist by then) → Rufat window 7.5 days (slack ≈ 2 days), path stays ≈ 27 days.

**Store release (Q-65, personal Google Play):** after NOTIFY-02 and the RC → R1-07 regression **in parallel with** the mandatory Google Play closed test (≥ 12 testers × 14 consecutive days, release-1 §11 rule 4) → Play production access (≥ 7 days planned, Q-73) → release. The closed test, not the code, sets the earliest release date: release ≥ RC + 14 days + production-access decision. The first production deploy (Tural's consent) must happen before the closed test starts.

Mobile (not critical): UI-30 grows S → M → **L** (D-56, then F-01/F-06/F-07: +2.5 days), new UI-32 (S, +1 day) — Yuri ≈ 21 days; Ivan unchanged (UI-21 stays M: three sign-in methods replace phone + OTP + password + strength + forgot-password).

**Release-date risks outside the code (D-58):** (1) Google Play personal account (Tural, Q-65) → mandatory closed test, ≥ 12 testers × 14 days, before production access — a separate stage in parallel with R1-07; testers = masters Tural knows (list ready ≥ 7 days before); (2) Apple Developer Program (personal) and Google OAuth clients are created in advance, when AUTH-02 staging tests / UI-21 on real devices need them; the email provider before staging; Nigar warns Tural beforehand (Tural, Q-66); hosting at the end (D-39).

Parallel streams that start now (no backend needed):
1. Aleksandra: **updated** prototypes — sign-in screen (Apple / Google / email, legal line, `err_email_sign_in_required`), email + code screens, onboarding name step with phone, appointment card and detail with «Zəng et» / «Mesaj», Settings email with the three-step change + support hint, «Bütün cihazlardan çıx», deletion by code or «Apple ilə təsdiqlə»; spec `specs/screens/A2-sign-in.md` (replaces `A2-password-and-reset.md`); plus those already planned.
2. Ivan: UI-20 on mocks generated from OpenAPI 0.5.0 (regenerate if 0.4.0 was used: only auth, `/me/email/*`, `DELETE /v1/me` differ).
3. Fidan: UI-10 on MSW mocks (no change from D-56…D-60 except `master.phoneNumber` = contact phone).
4. Leyla: review of D-56 auth design — **done** (`docs/security/R1-auth-passwordless-review.md`, Q-68 closed); open for Leyla: Q-71 (`GOOGLE_AZP_CLIENT_IDS`).

Suggested sprint grouping:

| Sprint | Backend | Web | Mobile |
|---|---|---|---|
| 1 | TECH-01, PROFILE-06, AUTH-01, PROFILE-03, PROFILE-01 | prototype review, scaffold, CSP/headers | UI-20, UI-21 (mocks → API) |
| 2 | AUTH-02, PROFILE-05, PROFILE-02, PROFILE-04, SERVICE-01, CLIENT-01, APPT-01, AUTH-03, AUTH-04 | UI-10 on mocks | UI-22, UI-23, UI-24, UI-25 |
| 3 | BOOKING-01, BOOKING-02, NOTIFY-01, NOTIFY-02 | UI-10 integration | UI-26, UI-27, UI-28, UI-29, UI-30, UI-31, UI-32 |
| 4 | fixes | fixes | fixes; R1-07 regression; Google Play closed test (14 days, Q-65) |

## Blockers outside the team

| Item | Needed by | Owner |
|---|---|---|
| Buying `sheasy.az` + `sheasy.com` (D-38, D-47; at the end, D-39) | UI-10 deploy, CORS, share texts on prod, `no-reply@sheasy.az` sender domain | Tural |
| Email provider account (choice by Qabil, R1-06) | AUTH-01 on staging/prod (dev uses stub) | Tural (account) + Qabil |
| Apple Developer Program account (**personal**, Q-66); Sign in with Apple key; bundle id; `sheasy.az` registered for Email Communication (blocker for App Store review, F-14) | AUTH-02 staging, UI-21 on device, store release — created in advance when needed | Tural (account) + Qabil |
| Google Cloud project with OAuth clients (iOS, Android, server) | AUTH-02 staging, UI-21 on device (Q-66) | Tural (account) + Qabil |
| Google Play developer account — **personal** (Q-65); ≥ 15 testers for the 14-day closed test (masters Tural knows) | store release on Android | Tural (account, testers) + Nigar (list, Play Console) |
| Support runbook with identity check (F-09); Privacy Policy / App Privacy / Data Safety items (F-14) — release-1 §8.2 | store submission | Nigar (+ Leyla review, lawyer for the Policy) |
| Firebase project (FCM) for dev/stg/prod | NOTIFY-02, UI-29 | Tural (account) + Qabil |
| Cloudflare account for Turnstile keys (only to be able to switch `BOOKING_CAPTCHA_ENABLED` on; dev uses Cloudflare test keys) | BOOKING-02 / UI-10 on prod | Tural (account, D-39) + Qabil |
| Lawyer opinion on EU storage and US sub-processors (Q-55) — now incl. the email provider, Google and Apple sign-in | public release | Tural |
| Privacy Policy + Terms texts with versions (Q-56) | AUTH-01 versions, UI-10, UI-21, store release | lawyer → Fidan publishes |
| Hosting accounts (D-35, D-37) | R1-06 | Tural (on Qabil's comparison) |
| R1-06 security checklist (`specs/release-1.md` §8.1) | first public deploy | Qabil |
