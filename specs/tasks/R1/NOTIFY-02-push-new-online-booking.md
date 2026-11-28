## 🎫 TASK: [NOTIFY-02] Send push to the master about a new online booking

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (PII in push, Q-42)

### Context
D-32: the master learns about a new online booking by push (FCM, Free). This is the only push in R1.

### Scope
Consumer of `booking.created` (from BOOKING-02), FCM HTTP v1 client, localized texts, retries, invalid-token cleanup. Full matrix: `specs/push-matrix.md`.

### Flow
`booking.created {appointmentId}` (after commit) → load appointment + master locale + devices → build message → send to each device → handle result.

### Business Rules
1. Trigger only on `booking.created`. No push for master actions.
2. Recipients: all `devices` of the master's user (≤ 10). None → nothing sent, no error.
3. Title by `users.locale`: AZ «Yeni online qeyd» · RU «Новая онлайн-запись» · EN «New online booking».
4. Body `{clientName} · {serviceName} · {date}, {time}`: `clientName` = name entered (bookedName if present, else client name), max 30 chars + `…`; `serviceName` max 30 chars + `…`; `date` in Asia/Baku — today: «bu gün» / «сегодня» / «today», tomorrow: «sabah» / «завтра» / «tomorrow», else AZ `2 dekabr`, RU `2 декабря`, EN `2 December`; `time` `HH:mm`.
5. Data: `type = booking.created`, `appointmentId`. Android: `priority=high`, `ttl=86400s`, `channel_id=bookings`. APNs: `apns-priority=10`, `apns-expiration=now+86400`, `sound=default`.
6. Never in payload: phones, notes, price, tokens.
7. Retries on 5xx / timeout / `UNAVAILABLE` / `INTERNAL`: 3 retries after 2 s, 10 s, 60 s; then log `push_failed` with `appointmentId`, device `id`, error code.
8. `UNREGISTERED` or token `INVALID_ARGUMENT` → delete the device row, no retry.
9. At most one successful send per (`appointmentId`, device `id`) — dedupe key in Redis 24 h.
10. Sending is asynchronous (does not block the booking response); target p95 from commit to FCM accept ≤ 10 s.
11. ⚠️ Assumption (Q-42): client name visible on lock screen.

### ✅ Acceptance Criteria
**Validation**
- [ ] When the event references a non-existing appointment (deleted meanwhile), then nothing is sent and no error is raised.

**Core Logic**
- [ ] When a booking for tomorrow 14:30 by «Aysel» for «Manikür + Örtük» is created and the master locale is `az`, then the FCM request has title «Yeni online qeyd» and body «Aysel · Manikür + Örtük · sabah, 14:30» (FCM mocked).
- [ ] When the master locale is `ru` and the date is 2 December (not today/tomorrow), then body ends with «2 декабря, 14:30».
- [ ] When the master has 2 devices, then 2 messages are sent.
- [ ] When the client name has 40 chars, then the body has the first 30 + `…`.
- [ ] When the same event is delivered twice, then each device gets one message.

**Error Handling**
- [ ] When FCM returns 503 twice then 200, then the message is sent once after 2 retries.
- [ ] When FCM returns `UNREGISTERED`, then the device row is deleted.
- [ ] When FCM is down for all retries, then the booking stays created and `push_failed` is logged.

**Security**
- [ ] Payload contains no `+994`, no notes, no price (assert on captured request).
- [ ] Logs contain no FCM token, no client name, no body text.
- [ ] FCM credentials only from env `FCM_CREDENTIALS`.

**API Contract**
- [ ] `data` keys exactly `type`, `appointmentId`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| — | (internal event consumer, FCM HTTP v1 outbound) | — |

### 📎 Dependencies
BOOKING-02, NOTIFY-01. Firebase project for dev/stg/prod (R1-06, Qabil; creation of the project is an external account — Tural's consent).

### 🚫 Out of Scope
Push to clients; reminders; SMS; notification centre in app; quiet hours.
