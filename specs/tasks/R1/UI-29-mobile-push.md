## 🎫 TASK: [UI-29] Mobile: FCM push — permission, device registration, tap handling

Owner: **Ivan** (senior) · Complexity: **M** · Security review: **Leyla** (new library `firebase_messaging`, tokens) · Updated 2026-11-29 (D-48)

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
2. After login/register and on every app start (if permission granted): get FCM token → `POST /v1/devices`; store returned `id` in secure storage `sheasy_device_id`; on `onTokenRefresh` → `POST` again.
3. On logout: `POST /v1/auth/logout {refreshToken, deviceId}`; delete local FCM token.
4. Tap (background/terminated/foreground) with `data.type = booking.created` → ensure session → open Calendar on the appointment date + detail sheet for `data.appointmentId`; `404` → Calendar today. No network, no session, another account, an open form, an invalid id: rules 36–40 of `specs/tasks/BOOK-04-new-online-bookings.md` (updated 2026-12-25). The detail sheet marks the booking as seen by itself (BOOK-04).
5. Foreground: show banner and refresh calendar data and the list of new online bookings on Home (BOOK-04).
6. Android channel `bookings`, importance high, `lockscreenVisibility = VISIBILITY_PRIVATE`; name AZ «Online qeydlər» · RU «Онлайн-записи» · EN «Online bookings».
7. Foreground notifications shown through `flutter_local_notifications` use `visibility: NotificationVisibility.private` (D-48).
8. iOS: no change (system preview setting applies).
9. Any sign-out (logout, session end, account deletion): the app removes its own delivered notifications from the notification centre before the sign-in screen is shown — they carry a client's name (PO decision D-294, BOOK-04 question 2; to be confirmed by Leyla's review).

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
- [ ] P-AC1…P-AC7 of `specs/tasks/BOOK-04-new-online-bookings.md` pass on an iPhone and an Android phone.
- [ ] When a push arrives in foreground, then a banner is shown, the calendar and the new online bookings on Home refresh.
- [ ] When the master logs out, then logout is called with `deviceId` and no further pushes arrive (manual check on device).
- [ ] When the master logs out with booking notifications still in the notification centre, then they are gone when the sign-in screen is shown (manual check on an iPhone and an Android phone).
- [ ] FCM token is never printed in logs (release build).
- [ ] Android device with a PIN lock: on the locked screen the push does not show the client name or service; after unlock the full text is visible (manual check, result recorded by Idrak).
- [ ] Unit test: the `bookings` channel is created with private lock-screen visibility.

### Definition of Done
analyze clean; unit tests for routing of `data` payloads; manual test on iOS + Android device (push via dev Firebase project); AZ/RU/EN; Leyla review.

### 🚫 Out of Scope
Notification centre / bell; notification preferences; push to clients.
