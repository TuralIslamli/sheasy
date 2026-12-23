## 🎫 TASK: [NOTIFY-02] Send push to the master about a new online booking

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (PII in push) · Updated 2026-11-29 (D-48), 2026-12-22 (TECH-25: rules 4, 9, 10), 2026-12-23 (TECH-69 B-1: rules 4 and 11 in visible characters, `0444020`)

### Context
D-32: the master learns about a new online booking by push (FCM, Free). This is the only push in R1.

### Scope
Consumer of `booking.created` (from BOOKING-02), FCM HTTP v1 client, localized texts, retries, invalid-token cleanup. Full matrix: `specs/push-matrix.md`.

### Flow
`booking.created {appointmentId}` (after commit) → load appointment + master locale + devices → build message → send to each device → handle result.

### Business Rules
1. Trigger only on `booking.created`. No push for master actions.
2. Recipients: all `devices` of every user who is a member of the business with role `owner` (R1: one user, ≤ 10 devices) (D-59). None → nothing sent, no error.
3. Title by `users.locale`: AZ «Yeni online qeyd» · RU «Новая онлайн-запись» · EN «New online booking».
4. Body `{clientName} · {serviceName} · {date}, {time}`: `clientName` = name entered (bookedName if present, else client name), max 30 visible characters + `…`; `serviceName` max 30 visible characters + `…` (TECH-69 B-1, replaces the code-point rule of TECH-25: a visible character is an extended grapheme cluster, Unicode UAX #29, as `java.text.BreakIterator.getCharacterInstance(Locale.ROOT)` splits it on Java 21; text of ≤ 30 visible characters is sent as is, longer text = the first 30 visible characters + `…`; a flag, an emoji joined by U+200D, an emoji with a skin tone or U+FE0F and a letter with combining marks are kept or dropped whole, never split; flags in a row are cut between flags); `date` in Asia/Baku — today: «bu gün» / «сегодня» / «today», tomorrow: «sabah» / «завтра» / «tomorrow», else AZ `2 dekabr`, RU `2 декабря`, EN `2 December`; `time` `HH:mm`.
5. Data: `type = booking.created`, `appointmentId`. Android: `priority=high`, `ttl=86400s`, `notification.channel_id=bookings`, `notification.visibility=PRIVATE` (D-48: content hidden on a secure lock screen). APNs: `apns-priority=10`, `apns-expiration=now+86400`, `sound=default`.
6. Never in payload: phones, notes, price, tokens.
7. Retries on 5xx / timeout / `UNAVAILABLE` / `INTERNAL`: 3 retries after 2 s, 10 s, 60 s; then log `push_failed` with `appointmentId`, device `id`, error code.
8. `UNREGISTERED` or token `INVALID_ARGUMENT` → delete the device row, no retry.
9. At most one send per (`appointmentId`, device `id`). Dedupe (rule 9) is a Redis key `push:booking:{appointmentId}:{deviceId}` set with `SET NX`, TTL 24 h, **before** the first attempt, so two deliveries of one event racing each other send once. The key is not removed after `push_failed`: a second delivery of the same event within 24 h sends nothing, so «zero successful pushes» is possible when all 4 attempts failed. Accepted (TECH-25): in R1 the event is published once after commit (in memory, no broker), so a second delivery does not happen in normal work. Redis unavailable at the claim → the push is sent anyway and `WARN push_dedupe_unavailable` is logged (a missed booking is worse than a rare duplicate).
10. Sending is asynchronous (does not block the booking response). Latency targets (two metrics, both p95, measured on staging): **≤ 10 s from DB commit to FCM accept** (backend side: the FCM HTTP v1 call returned success; NOTIFY-02 rule 10) and **≤ 60 s from DB commit to the device** (end to end, includes FCM/APNs delivery which Sheasy does not control; push-matrix events table).
11. Client name (≤ 30 visible characters) and service name in the body are accepted (D-48); on Android they are hidden on a secure lock screen by rule 5, on iOS by the default system preview setting.
12. No push about schedule changes or conflicts (D-43).

### ✅ Acceptance Criteria
**Validation**
- [ ] When the event references a non-existing appointment (deleted meanwhile), then nothing is sent and no error is raised.

**Core Logic**
- [ ] When a booking for tomorrow 14:30 by «Aysel» for «Manikür + Örtük» is created and the master locale is `az`, then the FCM request has title «Yeni online qeyd» and body «Aysel · Manikür + Örtük · sabah, 14:30» (FCM mocked).
- [ ] When the master locale is `ru` and the date is 2 December (not today/tomorrow), then body ends with «2 декабря, 14:30».
- [ ] When the master has 2 devices, then 2 messages are sent.
- [ ] When the client name has 40 visible characters, then the body has the first 30 visible characters + `…`.
- [ ] When the same event is delivered twice, then each device gets one message.
- [ ] When all 4 attempts for a device fail (`push_failed`) and the same event is delivered again within 24 h, then nothing is sent to that device (dedupe key kept).
- [ ] When Redis is unavailable at the dedupe claim, then the push is still sent and `WARN push_dedupe_unavailable` is logged.
- [ ] When the client name is 29 letters + «👨‍👩‍👧» (one visible character, 5 code points), then the name is sent whole (30 visible characters); 30 letters + «👨‍👩‍👧» → the 30 letters + `…`, the emoji is dropped whole (TECH-69 B-1).
- [ ] When the client name or the service name is 29 «a» + one of 🇦🇿, 👩‍🦰, 🙂‍↔️, 👍🏽, 👩🏽‍💻, the England tag flag, s + U+0327, e + U+0323 + U+0302, ❤️ + «b», then the text is the 29 «a» + that character + `…`; 31 such characters → 30 of them + `…`; 29 «a» + 🇦🇿🇹🇷 → 29 «a» + 🇦🇿 + `…` (`PushTextsTest`).

**Error Handling**
- [ ] When FCM returns 503 twice then 200, then the message is sent once after 2 retries.
- [ ] When FCM returns `UNREGISTERED`, then the device row is deleted.
- [ ] When FCM is down for all retries, then the booking stays created and `push_failed` is logged.

**Security**
- [ ] Payload contains no `+994`, no notes, no price (assert on captured request).
- [ ] Captured FCM request has `android.notification.visibility = "PRIVATE"`.
- [ ] Logs contain no FCM token, no client name, no body text.
- [ ] FCM credentials only from env `FCM_CREDENTIALS`.

**API Contract**
- [ ] `data` keys exactly `type`, `appointmentId`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| — | (internal event consumer, FCM HTTP v1 outbound) | — |

### 🔧 Notes from reviews
- Leyla F-2 (NOTIFY-01 review): the push payload has no URL; tapping the push opens only the master's own appointment screen in the app.

### 📎 Dependencies
BOOKING-02, NOTIFY-01. Firebase project for dev/stg/prod (R1-06, Qabil; creation of the project is an external account — Tural's consent).

### 🚫 Out of Scope
Push to clients; reminders; SMS; notification centre in app; quiet hours.
