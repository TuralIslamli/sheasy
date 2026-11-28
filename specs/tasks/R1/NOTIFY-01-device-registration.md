## 🎫 TASK: [NOTIFY-01] Implement device registration for push

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **S** · Security review: **Leyla** (tokens)

### Context
To push a new online booking to the master (D-32), the backend needs the FCM token of each logged-in device.

### Scope
`POST /v1/devices`, `DELETE /v1/devices/{deviceId}`; device cleanup on logout, password reset, account deletion (hooks in AUTH-02/03, PROFILE-04 call `DeviceService`).

### Flow
App start / login / token refresh → `POST /v1/devices {fcmToken, platform, appVersion}` → `200 {id, …}` → app stores `id` for logout.

### Business Rules
1. `fcmToken` 20–4096 chars; `platform ∈ {ios, android}`; `appVersion` ≤ 32 chars.
2. Upsert by `fcmToken`: exists for the same user → update `platform`, `app_version`, `last_seen_at`, return same `id`; exists for another user → reassign to the current user (same `id`), update fields.
3. Max 10 devices per user: on insert of the 11th, delete the one with the oldest `last_seen_at`.
4. `DELETE` own device → `204`; non-existing or another user's id → `204` (idempotent, does nothing for others).
5. Tokens are never logged or returned.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `platform = "web"`, then `400 VALIDATION_ERROR`.
- [ ] When `fcmToken` is 10 chars, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When the same token is registered twice, then the same `id` is returned and one row exists.
- [ ] When user B registers a token owned by user A, then the row belongs to B and A gets no push to it.
- [ ] When the 11th device is registered, then the least recently seen is deleted and the count is 10.
- [ ] When `DELETE` own device, then `204` and the row is gone.

**Error Handling**
- [ ] When `DELETE` another user's device, then `204` and the row still exists.
- [ ] Without Bearer → `401 UNAUTHORIZED`.

**Security**
- [ ] `Device` response has no `fcmToken`.
- [ ] Logs contain no FCM token (log-capture test).

**API Contract**
- [ ] Response validates against `Device`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/devices | Yes |
| DELETE | /v1/devices/{deviceId} | Yes |

### 📎 Dependencies
AUTH-02.

### 🚫 Out of Scope
Sending push (NOTIFY-02); notification preferences; web push.
