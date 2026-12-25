# Push Matrix

Status: R1 (Release 1) · Updated 2026-12-22 by Sergei (TECH-25: two latency metrics, dedupe before send, truncation in code points) · Updated 2026-12-23 by Sergei (TECH-69 B-1: truncation in visible characters, a flag or a joined emoji is never split)
Decisions: D-25 (Free only now), D-32 (master gets a push about a new online booking; no SMS to the client in R1), D-40 (closes Q-10), D-43 (no push about schedule conflicts), D-44 (client never cancels), D-48 (Android private notifications; client name + service accepted).
Channel: Firebase Cloud Messaging (FCM) for iOS and Android. Device registration: `POST /v1/devices` (`specs/api.openapi.yaml`).

## Principle

Push goes only to the side that did **not** perform the action (PRD §5). In R1 the client has no app and no channel, so the only push is: client books online → master.

## R1 events

| Event | Actor | Recipient | Channel | Timing | Tier | In R1 |
|---|---|---|---|---|---|---|
| `booking.created` — online booking created | Client (web) | Master, all registered devices | Push (FCM) | Immediately after DB commit; target p95 ≤ 60 s to device | Free | **Yes** |
| Appointment created / edited / cancelled by master | Master | — | — | — | — | No push (actor is the master) |
| Status change by master | Master | — | — | — | — | No push |
| Master changes working hours / breaks / days off and existing appointments fall outside the schedule (D-43) | Master | — | — | — | — | No push; conflicts are shown in the app (release-1 §6.9.3); clients are not notified |

## Deferred (not in R1)

| Event | Recipient | Channel | Source | Reason deferred |
|---|---|---|---|---|
| Master created / cancelled / moved an appointment | Client | Push / SMS | PRD §5 (Pro) | D-32: no SMS to client in R1; client has no app |
| Reminder 24 h and 1 h before | Client | Push / SMS | PRD P-03 | D-25, D-32 |
| Client cancelled online booking | Master | Push | PRD §5 | The client cannot cancel or reschedule; only the master does (D-44) |
| Schedule change affects a client's booking | Client | Push / SMS | — | Client has no channel in R1 (D-32); the master calls |
| Subscription activated | Master | Push | old draft | Pro deferred (D-25) |

## `booking.created` payload

FCM message (HTTP v1 API):

| Field | Value |
|---|---|
| `notification.title` | by `users.locale`: AZ «Yeni online qeyd» · RU «Новая онлайн-запись» · EN «New online booking» |
| `notification.body` | `{clientName} · {serviceName} · {date}, {time}` |
| `data.type` | `booking.created` |
| `data.appointmentId` | appointment UUID |
| `android.priority` | `high` |
| `android.ttl` | `86400s` |
| `android.notification.channel_id` | `bookings` (name AZ «Online qeydlər» · RU «Онлайн-записи» · EN «Online bookings»); channel lock-screen visibility `private` (created by the app, UI-29) |
| `android.notification.visibility` | `PRIVATE` (D-48): on a secure lock screen the content (client name, service) is hidden until unlock |
| `apns.headers.apns-priority` | `10` |
| `apns.headers.apns-expiration` | now + 86 400 s |
| `apns.payload.aps.sound` | `default` |

Formatting:

- `clientName` = name entered by the client (`bookedName` if present, else the client name), at most 30 visible characters + `…`.
- `serviceName` at most 30 visible characters + `…`.
- Truncation counts visible characters, that is extended grapheme clusters (Unicode UAX #29; `java.text.BreakIterator.getCharacterInstance(Locale.ROOT)` on Java 21). Text of ≤ 30 visible characters is sent as is; longer text = the first 30 visible characters + `…`. A flag (🇦🇿, also the tag flag of England), an emoji joined by U+200D (👩‍🦰, 👨‍👩‍👧, 🙂‍↔️), an emoji with a skin tone (👍🏽) or with U+FE0F (❤️) and a letter with combining marks (s + U+0327) are one visible character: kept or dropped whole, never split. Flags in a row are cut between flags (TECH-69 B-1, `0444020`; replaces the code-point rule of TECH-25).
- `date` in master locale, Asia/Baku: AZ `2 dekabr`, RU `2 декабря`, EN `2 December`; if the date is today — AZ «bu gün» · RU «сегодня» · EN «today»; tomorrow — «sabah» · «завтра» · «tomorrow».
- `time` = `HH:mm` (24 h).
- Example AZ: «Aysel · Manikür + Örtük · sabah, 14:30».

Never included: client phone, notes, price, master data, any token, day-off labels.

Lock screen (D-48): Android — `visibility = PRIVATE`; the exact rendering on a secure lock screen is OS-dependent (title only, or app name with «Contents hidden»); in both cases the client name and service are not visible before unlock (⚠️ Assumption, Leyla, Q-60 f). iOS — the app does not hide the text: the system setting «Show Previews» decides. On an iPhone with Touch ID the text may be visible on the locked screen by default (⚠️ Assumption, Leyla, not checked on a phone); checked by hand on an iPhone with Touch ID and recorded (UI-29 criteria). ⚠️ Open question for the lawyer and Tural: if the text is visible, say so in the Privacy Policy or in the help. The Privacy Policy names Google FCM and Apple APNs as recipients of the notification text (Q-56).

## Rules

1. Send to every row in `devices` for the master's `user_id` (max 10) with `last_seen_at` in the last 35 days; older rows get no push and are deleted once a day (TECH-148, D-296; `specs/tasks/R1/UI-29-mobile-push.md`; not in the code yet).
2. Sending is asynchronous and after commit; booking response never waits for FCM. A failed push never rolls back a booking.
3. Retry on FCM 5xx / timeout / `UNAVAILABLE` / `INTERNAL`: 3 retries with delays 2 s, 10 s, 60 s; then drop and log `push_failed` (without token).
4. FCM `UNREGISTERED` or `INVALID_ARGUMENT` (token) → delete the device row, no retry.
5. Idempotency: at most one push per `appointmentId` per device (a replayed booking via `Idempotency-Key` does not push again). Dedupe (rule 9) is a Redis key `push:booking:{appointmentId}:{deviceId}` set with `SET NX`, TTL 24 h, **before** the first attempt, so two deliveries of one event racing each other send once. The key is not removed after `push_failed`: a second delivery of the same event within 24 h sends nothing, so «zero successful pushes» is possible when all 4 attempts failed. Accepted (TECH-25): in R1 the event is published once after commit (in memory, no broker), so a second delivery does not happen in normal work. Redis unavailable at the claim → the push is sent anyway and `WARN push_dedupe_unavailable` is logged (a missed booking is worse than a rare duplicate).
6. Logout (`POST /v1/auth/logout` with `deviceId`) and `DELETE /v1/devices/{id}` stop push to that device. Account deletion deletes all devices of the user (there is no password reset since D-56). At any sign-out the app also removes its shown notifications and deletes the FCM token on the phone, and repeats it if there was no network (UI-29 rule 9).
7. No quiet hours in R1; the OS notification settings apply.
8. Do not log FCM tokens, client names, or notification bodies. Log only `appointmentId`, device `id`, result code.
9. Mobile on tap: Calendar on the day of the appointment with its detail on top, for `data.appointmentId` (after auth). A cancelled or past appointment is found and opens too. `404` (another account signed in) → Calendar on today. No network or a server error → Home with the error message. Signed out → sign-in first, then the same. Opening the detail marks the booking as seen; showing the push does not. The payload needs no new fields. Full rules (36–40): `specs/tasks/BOOK-04-new-online-bookings.md`.
10. Mobile in foreground: shows an in-app banner with the same text and refreshes the calendar data and the new online bookings on Home (BOOK-04).
11. Latency targets (two metrics, both p95, measured on staging): **≤ 10 s from DB commit to FCM accept** (backend side: the FCM HTTP v1 call returned success; NOTIFY-02 rule 10) and **≤ 60 s from DB commit to the device** (end to end, includes FCM/APNs delivery which Sheasy does not control; push-matrix events table).

## Permission

- Mobile requests notification permission the first time the master opens Settings → «Online qeyd» (and after successful registration-onboarding Welcome if the master taps «Linki paylaş»), with a pre-prompt: AZ «Yeni online qeydlər haqqında dərhal xəbər tutun» · RU «Сразу узнавайте о новых онлайн-записях» · EN «Get notified about new online bookings right away».
- If denied: warning on «Online qeyd» screen with a button to system settings (release-1 US-M-09).
