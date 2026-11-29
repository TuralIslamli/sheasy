## 🎫 TASK: [SERVICE-01] Implement services with prices (CRUD)

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **S** · Updated 2026-11-29 (D-45)

### Context
Services with duration and price in AZN are what clients pick on the public page and what the master picks when creating an appointment.

### Scope
`GET/POST /v1/services`, `PATCH/DELETE /v1/services/{serviceId}`.

### Flow
Create «Manikür + Örtük», 90 min, `55.00` → list → edit price → deactivate → delete.

### Business Rules
1. `name`: trimmed, 1–60 chars; unique per master case-insensitively among non-deleted → `409 SERVICE_NAME_EXISTS`.
2. `durationMinutes`: integer 15–480, multiple of 5 → else `400 VALIDATION_ERROR`.
3. `priceAmount`: string `^\d{1,5}(\.\d{1,2})?$`, 0–10000 → else `400 VALIDATION_ERROR`. Stored `numeric(10,2)`, returned with 2 decimals (`"55.00"`). `currency` always `AZN`.
4. `isActive` default `true`.
5. No limit on the number of services per master (D-45: no commercial limits). There is no `SERVICE_LIMIT_REACHED` error.
6. List: non-deleted, sorted by `createdAt` asc; `?active=true` → only active.
7. Delete = soft delete (`deleted_at = now()`); deleted services are not returned and their name can be reused; `appointments.service_id` stays (FK `SET NULL` only on hard delete).
8. Edits never change existing appointments (snapshot).
9. Another master's or deleted service id → `404 NOT_FOUND`.
10. Same rules for everyone; R1 is Free only and Free has no limits (D-25, D-45).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `name` = `"   "`, then `400 VALIDATION_ERROR` field `name`.
- [ ] When `durationMinutes` = 10, 481, or 47, then `400 VALIDATION_ERROR`.
- [ ] When `priceAmount` = `"10.555"`, `"-1"`, `"10001"`, or number `10`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When a service is created, then one `domain_events` row `service.created {durationMinutes, priceAmount}` with `entity_id` = service id exists; the name is not in `properties` (D-59).
- [ ] When a service is created with `priceAmount: "55"`, then `201` and `priceAmount = "55.00"`, `currency = "AZN"`, `isActive = true`.
- [ ] When `?active=true`, then inactive services are excluded.
- [ ] When a service is deleted, then it is absent from `GET /v1/services` and a new service with the same name → `201`.
- [ ] When price is edited, then an existing appointment with this service keeps the old `priceAmount`.

**Error Handling**
- [ ] When creating «manikür» while «Manikür» exists, then `409 SERVICE_NAME_EXISTS`.
- [ ] When a master already has 60 non-deleted services, then creating the 61st → `201` (no limit, D-45).
- [ ] When `PATCH` another master's service, then `404 NOT_FOUND`.
- [ ] When `PATCH {}` , then `400 VALIDATION_ERROR`.

**Security**
- [ ] Every query is scoped by the token's master id (test with two masters).

**API Contract**
- [ ] Responses validate against `Service`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/services | Yes |
| POST | /v1/services | Yes |
| PATCH | /v1/services/{serviceId} | Yes |
| DELETE | /v1/services/{serviceId} | Yes |

### 📎 Dependencies
AUTH-01, PROFILE-06.

### 🚫 Out of Scope
Service ordering, categories, multi-language names, photos, "price from".
