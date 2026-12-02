## 🎫 TASK: [CLIENT-01] Implement clients auto-populated from appointments

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **M**

### Context
Masters should not type clients twice: every appointment (manual or online) adds or links a client automatically (D-30). The list shows who comes and how often.

### Scope
- `ClientResolver.findOrCreate(masterId, name, phone?)` used by APPT-01 and BOOKING-02.
- `GET /v1/clients`, `GET/PATCH /v1/clients/{clientId}`, `GET /v1/clients/{clientId}/appointments`.
- Maintenance of `clients.last_activity_at`.

### Flow
Appointment with `client {name:"Leyla", phoneNumber:"+994551112233"}` → client created → second appointment with the same phone and name «Leyla M.» → linked to the same client, name unchanged.

### Business Rules
1. find-or-create: phone present → existing `(business_id, phone_number)` client is linked, name not overwritten; else new client. Phone absent → always new client.
2. Concurrency: unique index `(business_id, phone_number)`; on unique violation re-read and link.
3. `last_activity_at` = max(current, appointment `created_at`) on create; on status → `completed`, = max(current, `starts_at`).
4. List: sort `last_activity_at` desc, then `name` asc; `page` ≥ 0 (default 0), `size` 1–100 (default 20).
5. Search `query` 1–60 chars: case-insensitive substring of `name` (`ILIKE`, `%` and `_` escaped) OR, if `query` has ≥ 3 digits, substring of `phone_number` digits (non-digits removed from query; one leading `0` is dropped first, so `055 111 22 33` finds `+994551112233` — D-71; ≥ 3 digits are counted after dropping). Search that ignores Azerbaijani diacritics and `I/ı` (`memmedova` finds `Məmmədova`) — TECH-07 (D-70), not in CLIENT-01.
6. Derived fields: `visitsCount` = count completed; `lastVisitAt` = max `startsAt` completed; `nextAppointmentAt` = min `startsAt` of scheduled with `startsAt > now`; `totalSpentAmount` = sum `priceAmount` completed (`"0.00"` if none); `currency = AZN`.
7. PATCH: `name` 2–60 chars (same regex as display name); `phoneNumber` `^\+994[0-9]{9}$` or `null`; `notes` 0–1000 chars or `null`. Phone used by another client of the same master → `409 CLIENT_PHONE_EXISTS` with `details.clientId`.
8. Client appointments: sorted `startsAt` desc, paginated as rule 4.
9. Another master's client → `404 NOT_FOUND`.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `PATCH {phoneNumber:"0551112233"}`, then `400 VALIDATION_ERROR`.
- [ ] When `size = 101`, then `400 VALIDATION_ERROR`.
- [ ] When `PATCH {notes: 1001 chars}`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When two appointments are created with the same phone and different names, then one client exists with the first name.
- [ ] When two appointments are created without phone and the same name, then two clients exist.
- [ ] When `query = "ley"`, then «Leyla Məmmədova» is returned; when `query = "111 22"`, then the client with `+994551112233` is returned.
- [ ] When a client has 2 completed (30.00, 45.00), 1 cancelled, 1 future scheduled, then `visitsCount=2`, `totalSpentAmount="75.00"`, `nextAppointmentAt` = the future one.
- [ ] When an appointment is created for an old client, then that client moves to the top of the list.
- [ ] When 2 concurrent find-or-create calls use the same new phone, then exactly one client row exists.

**Error Handling**
- [ ] When the phone belongs to another client of the master, then `409 CLIENT_PHONE_EXISTS`.
- [ ] When `GET` another master's client, then `404 NOT_FOUND`.

**Security**
- [ ] Client names, phones and notes are not logged.
- [ ] The query string of `GET /v1/clients` is not present in access logs (log-capture test with `query=Aysel`; AUTH-00 rule 7, D-48).
- [ ] When a master has 1 500 clients, then list and search work without any count limit (D-45).
- [ ] All queries scoped by master id (two-master test).

**API Contract**
- [ ] Responses validate against `ClientPage`, `Client`, `AppointmentPage`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/clients | Yes |
| GET | /v1/clients/{clientId} | Yes |
| PATCH | /v1/clients/{clientId} | Yes |
| GET | /v1/clients/{clientId}/appointments | Yes |

### 📎 Dependencies
AUTH-01, PROFILE-06. Used by APPT-01, BOOKING-02.

### 🚫 Out of Scope
Manual client creation without an appointment; delete; merge; import from contacts; tags.
