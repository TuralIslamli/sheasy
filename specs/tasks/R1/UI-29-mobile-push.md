## 🎫 TASK: [UI-29] Mobile: FCM push — permission, device registration, tap handling

Owner: **Ivan** (senior) · Complexity: **M** · Security review: **Leyla** (new library `firebase_messaging`, tokens) · Updated 2026-12-25 (D-294, D-296: sign-out, TECH-148)

### Context
D-32: the master is notified by push about each new online booking. Without the mobile part the backend push (NOTIFY-02) reaches no one.

### Figma reference
Pre-prompt sheet not drawn → prototype by Aleksandra (part of `docs/design/prototypes/mobile-r1/`). node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Pre-prompt sheet: title `push_preprompt`, «İcazə ver» / «Sonra».
- Foreground push: in-app banner with title/body, tap opens detail.
- Denied: handled in UI-28 warning.
- Light/dark.

### Components
`PushService` (firebase_messaging, flutter_local_notifications for Android channel `bookings` and foreground banners), `DeepLinkRouter`.

### Business rules
1. Pre-prompt shown on first open of «Online qeyd» (UI-28); «Sonra» → ask again after 7 days at the same entry; system dialog only after «İcazə ver».
2. After login/register and on every app start (if permission granted): get FCM token → `POST /v1/devices`; store returned `id` in secure storage `sheasy_device_id`; on `onTokenRefresh` → `POST` again. Also on return to the app, if the last successful `POST` in this run was more than 24 h ago (TECH-148 rule 5). No session → nothing is registered. A registration belongs to the session it was started in: the session is over → its result is dropped.
3. On logout: `POST /v1/auth/logout {refreshToken, deviceId}`, then rule 9. Logout works without network (as now); rule 9 finishes the rest.
4. Tap (background/terminated/foreground) with `data.type = booking.created` → ensure session → open Calendar on the appointment date + detail sheet for `data.appointmentId`; `404` → Calendar today. No network, no session, another account, an open form, an invalid id: rules 36–40 of `specs/tasks/BOOK-04-new-online-bookings.md` (updated 2026-12-25). The detail sheet marks the booking as seen by itself (BOOK-04).
5. Foreground: show banner and refresh calendar data and the list of new online bookings on Home (BOOK-04).
6. Android channel `bookings`, importance high, `lockscreenVisibility = VISIBILITY_PRIVATE`; name AZ «Online qeydlər» · RU «Онлайн-записи» · EN «Online bookings».
7. Foreground notifications shown through `flutter_local_notifications` use `visibility: NotificationVisibility.private` (D-48).
   The channel is created before the first registration of the token.
8. iOS: no change; the system preview setting decides what the locked screen shows (`push-matrix.md`, «Lock screen»).
9. **Any sign-out** — logout, log out on all devices, end of the session, account deletion (D-294, D-296):
   a. The app removes its own delivered notifications from the notification centre and deletes the FCM token on the phone, before the sign-in screen is shown.
   b. A failure of the cleaning (no network) never blocks the sign-out. For logout the cleaning runs alongside the request; the sign-out waits for both at most 4 s in total, as now. When the session has ended, the cleaning starts at once. For log out on all devices and account deletion it starts only after the server's success; a failure of that request changes nothing: the master stays signed in, no flag, the token and the notifications stay.
   c. The flag «turn notifications off» is stored before the first attempt and cleared after a success, so a failure or a closed app leaves it set. It is a yes / no only: no account id, device id, token or name. It survives the clearing of the session and of the caches.
   d. While the flag is set, 9a is repeated on every app start, on return to the app and when the network is back, until it succeeds or the next account is registered (`POST /v1/devices` → `200`); then the flag is cleared.
   e. App start without a session → 9a again, with or without the flag. If the app was started by a tap on a push, its `data.appointmentId` is read first and kept in memory (BOOK-04 rule 38).
   f. Cleaning and registering never run at the same time: the next account registers after the running attempt ends, with a new token if the old one was deleted.
10. The push text, its `data`, the client name, the service and the FCM token are never written to logs or crash reports (BOOK-04 rule 41).

### TECH-148 — registrations that went silent (server)

Owner: **Ilgar**, review **Rufat**, then **Leyla** and **Idrak** · Complexity: **S** · ships with UI-29 (D-296). The app part (rule 5) is done by Ivan in UI-29. No API change, no migration.

Why: a registration must not outlive its session. 35 days is longer than the 30 idle days after which a session ends (release-1 §6.4): a phone with a live session is not cut off.

1. A push goes only to devices with `last_seen_at` ≥ now − **35 days** (checked when the recipients are read). Older → no push, also before the row is deleted.
2. A daily job at 04:10 Asia/Baku deletes `devices` rows with `last_seen_at` < now − 35 days. A failed run is repeated the next day; rule 1 does not depend on it.
3. `last_seen_at` moves only by `POST /v1/devices`, as now. 35 days is a constant, not a setting.
4. A phone whose row was deleted registers again as usual and gets a new `id`; logout with the old `id` still succeeds. The log has the number of deleted rows, no tokens and no user ids.
5. App: `POST /v1/devices` on start (rule 2) and on return to the app, not more than once in 24 h after a success. A failed one is repeated at the next return or start. The time of the last success is kept in memory.

### Known limitations

- Cleaning on the phone (rule 9) needs the app and the network. The server limit of TECH-148 covers the rest. For a lost phone use «Bütün cihazlardan çıx»: the server sends no push about bookings made after it. A push about a booking made just before it can still arrive within a day; the rule that closes this is TECH-157.
- Session ended from another phone: the server stops new pushes at once; notifications already shown are removed at the next start of the app.
- Android notification history, if the owner turned it on, is not under the control of the app.

### Data
`POST /v1/devices`, `DELETE /v1/devices/{id}`, `POST /v1/auth/logout`, `GET /v1/appointments/{id}`.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `push_preprompt` | Yeni online qeydlər haqqında dərhal xəbər tutun | Сразу узнавайте о новых онлайн-записях | Get notified about new online bookings right away |
| `allow` | İcazə ver | Разрешить | Allow |
| `later` | Sonra | Позже | Later |
| `channel_bookings` | Online qeydlər | Онлайн-записи | Online bookings |

### ✅ Acceptance Criteria
- [ ] When permission is granted, then `POST /v1/devices` is sent with `platform` and token.
- [ ] When FCM rotates the token, then `POST /v1/devices` is sent again.
- [ ] When a push is tapped from terminated state, then the app opens the appointment detail.
- [ ] P-AC1…P-AC8 of `specs/tasks/BOOK-04-new-online-bookings.md` pass on an iPhone and an Android phone.
- [ ] When a push arrives in foreground, then a banner is shown, the calendar and the new online bookings on Home refresh.
- [ ] When the master logs out, then logout is called with `deviceId` and no further pushes arrive (manual check on device).
- [ ] When any sign-out of rule 9 happens with booking notifications in the notification centre, then they are gone when the sign-in screen is shown (manual check on an iPhone and an Android phone).
- [ ] Given flight mode, when the master logs out, then the sign-in screen opens within 5 s; when the network is on and the app is opened, then a new online booking shows no notification on this phone (manual check, iPhone and Android).
- [ ] The same after the end of the session: given the session has ended on the server, when the app is opened and shows sign-in, then a new online booking shows no notification.
- [ ] Given no network, when the master taps «Bütün cihazlardan çıx» or deletes the account and the request fails, then the master stays signed in, the flag is not set, the token is kept and a new online booking still shows a notification (manual check, iPhone and Android).
- [ ] When deleting the token fails, then the sign-out is complete, the flag stays set and holds no personal data, and the next start, return or network repeats the cleaning; when it succeeded, then no more repeats.
- [ ] Given the flag is set, when another master signs in and registers, then the pushes of the new account arrive, those of the previous one do not, and the flag is cleared.
- [ ] When the app starts without a session, then its notifications are removed and the token is deleted.
- [ ] No push text, `data`, client name or service in logs and crash reports, also when `data` cannot be parsed.
- [ ] iPhone with Touch ID, default notification settings, locked: record whether the text of the push is visible (manual check, result recorded by Idrak; it answers the question in `push-matrix.md`, «Lock screen»).

TECH-148:
- [ ] T-AC1 — Given `last_seen_at` 35 days and 1 minute ago, when an online booking is created, then no push is sent to this device; given 34 days 23 h, then it is sent.
- [ ] T-AC2 — When the daily job runs, then the row older than 35 days is deleted, the younger one stays; the log has a count only.
- [ ] T-AC3 — Given the row was deleted, when the app registers again, then `200` with a new `id` and pushes arrive; when it logs out with the old `id`, then the logout succeeds.
- [ ] T-AC4 — Given the last `POST /v1/devices` succeeded 25 h ago in this run, when the master returns to the app, then one `POST /v1/devices` is sent; 23 h ago → none; without a session → none.
- [ ] FCM token is never printed in logs (release build).
- [ ] Android device with a PIN lock: on the locked screen the push does not show the client name or service; after unlock the full text is visible (manual check, result recorded by Idrak).
- [ ] Unit test: the `bookings` channel is created with private lock-screen visibility.

### Definition of Done
analyze clean; unit tests for routing of `data` payloads; manual test on iOS + Android device (push via dev Firebase project); AZ/RU/EN; Leyla review.

### 🚫 Out of Scope
Notification centre / bell; notification preferences; push to clients.
