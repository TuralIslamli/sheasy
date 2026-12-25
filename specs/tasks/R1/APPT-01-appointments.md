## 🎫 TASK: [APPT-01] Implement master appointments: create, edit, status, list

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **M** · Updated 2026-11-29 (D-43, D-44), 2026-12-22 (DOC-02: D-73, PATCH 404 codes, composite FKs, D-123 name rule), 2026-12-23 (TECH-56: `client` in PATCH)

### Context
The calendar is the core of R1: the master creates, edits and cancels appointments and marks visits (D-30). Online bookings land in the same table (BOOKING-02).

### Scope
`GET/POST /v1/appointments`, `GET/PATCH /v1/appointments/{appointmentId}`, `POST /v1/appointments/{appointmentId}/status`.

### Flow
1. `POST {client:{name, phoneNumber}, serviceId, startsAt}` → `201` (or `409 APPOINTMENT_OVERLAP` → user confirms → resend with `allowOverlap:true`).
2. `GET ?from=2026-12-01&to=2026-12-07` → calendar week.
3. `POST /{id}/status {status:"completed"}`.

### Business Rules
1. Exactly one of `clientId` / `client` → else `400 VALIDATION_ERROR` with `details.fields[0]`: neither → `{field: client, code: required}`; both → `{field: client, code: format}` (D-128). `clientId` of another master → `404 CLIENT_NOT_FOUND`. `client` → find-or-create (CLIENT-01); `client.name` follows the person-name rule of release-1 §6.11 rule 9 (D-123; errors on field `client.name`, invisible character → `code: format`); `client.phoneNumber` any `+994` + 9 digits, optional.
2. `serviceId` (active or inactive, not deleted, own) → defaults `serviceName`, `durationMinutes`, `priceAmount` from service; explicit values override. Unknown/deleted/foreign → `404 SERVICE_NOT_FOUND`. Without `serviceId`: `serviceName` and `durationMinutes` required (`400 VALIDATION_ERROR`), `priceAmount` default `"0.00"`. The custom service is saved to the master's services and linked to the appointment — rules in [FB-05](FB-05-custom-service-autosave.md).
3. `durationMinutes` 5–720, multiple of 5; `priceAmount` per Money pattern 0–10000; `notes` 0–500.
4. `startsAt` on a 5-minute boundary (seconds = 0) and within now − 365 d … now + 365 d → else `400 VALIDATION_ERROR`. `endsAt = startsAt + durationMinutes`.
5. Overlap: any non-cancelled appointment of the master with `A.startsAt < endsAt AND startsAt < A.endsAt` (excluding itself on edit) → `409 APPOINTMENT_OVERLAP`, `details.conflicts = [{id, startsAt, endsAt}]`, unless `allowOverlap = true`. Working hours, breaks and days off are not checked for manual appointments (no warning, D-43; they appear in `GET /v1/me/schedule-conflicts`, PROFILE-05).
6. New appointment: `status = scheduled`, `source = manual`.
7. PATCH only when `status = scheduled` → else `409 APPOINTMENT_NOT_EDITABLE`. Allowed fields: `clientId` or `client` (at most one; both → `400 VALIDATION_ERROR {field: client, code: format}`; find-or-create as in rule 1, details and repeat rule in [TECH-56](TECH-56-edit-appointment-new-client.md)), `serviceId`, `serviceName`, `durationMinutes`, `priceAmount`, `startsAt`, `notes`. Rules 3–4 apply to the values sent. `source` never changes. Details (D-73):
   1. `clientId` unknown or of another business → `404 CLIENT_NOT_FOUND`; `serviceId` unknown, deleted or of another business → `404 SERVICE_NOT_FOUND`; appointment unknown or of another business → `404 NOT_FOUND`.
   2. A **different** `serviceId` re-applies the service's `serviceName`, `durationMinutes`, `priceAmount`; values sent in the same request win. The **same** `serviceId` as now re-applies nothing. `serviceId: null` makes the appointment custom and **keeps** the current `serviceName`, `durationMinutes`, `priceAmount`.
   3. Overlap (rule 5) is checked only when `startsAt` or the duration (so `endsAt`) changes; editing only notes, price, name or client of an appointment saved with `allowOverlap` never returns `409 APPOINTMENT_OVERLAP`.
   4. Changing the client (`clientId`, or `client` linked by phone) does not change `last_activity_at` of either client.
   5. A PATCH whose values equal the current ones → `200`, `updated_at` is set to now.
   6. The composite FKs of `data-models.md` §9 (`(business_id, client_id)`, `(business_id, service_id)`) make a cross-business reference impossible in the database as well.
8. Status transitions: scheduled→completed|no_show only if `startsAt ≤ now`; scheduled→cancelled any time; completed↔no_show; completed|no_show→scheduled (no overlap check: the time is already taken by this appointment, D-73); cancelled → nothing. Else `409 INVALID_STATUS_TRANSITION` with `details.from`, `details.to`. Same status → `200` no change. Set `status_changed_at`; `cancelled_at` when cancelled. No automatic status changes (D-41).
9. List: `from`, `to` local dates (Asia/Baku), `to ≥ from`, `to − from ≤ 62` days → else `400 VALIDATION_ERROR`; includes appointments with `startsAt` in `[from 00:00, to+1 00:00)` local; `status` filter comma-separated valid values; sort `startsAt` asc. More than 5000 appointments after the filter → `400 VALIDATION_ERROR` `{field: to, code: range_too_large}` (TECH-44).
10. All writes take the per-business lock (`businesses FOR UPDATE`) so overlap checks are consistent with online bookings.
11. Response `client` = `{id, name, phoneNumber}`; `bookedName` returned as stored.

### ✅ Acceptance Criteria
**Validation**
- [ ] When both `clientId` and `client` are sent, then `400 VALIDATION_ERROR {field: client, code: format}`; when neither, then `{field: client, code: required}`.
- [ ] When `PATCH` has a `clientId` of another business, then `404 CLIENT_NOT_FOUND`; a `serviceId` of another business or a deleted service → `404 SERVICE_NOT_FOUND`; nothing changes.
- [ ] When `PATCH {serviceId: <same as now>}` is sent after the service price changed, then the appointment keeps its old `priceAmount`; when `PATCH {serviceId: null}`, then `serviceId = null` and `serviceName`, `durationMinutes`, `priceAmount` are unchanged (D-73).
- [ ] Given an appointment saved with `allowOverlap = true`, when `PATCH {notes}` is sent, then `200` (no overlap check); when `PATCH {startsAt}` moves it onto another appointment without `allowOverlap`, then `409 APPOINTMENT_OVERLAP`.
- [ ] When a `completed` appointment is set back to `scheduled` while another appointment overlaps it, then `200` (no overlap check, D-73).
- [ ] When `PATCH {clientId}` moves an appointment to another client, then `last_activity_at` of both clients is unchanged.
- [ ] When no `serviceId` and no `serviceName`, then `400 VALIDATION_ERROR` field `serviceName`.
- [ ] When `startsAt` = `…T10:03:00Z` or 400 days ahead, then `400 VALIDATION_ERROR` field `startsAt`.
- [ ] When `to − from` = 63 days, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When a manual appointment is created, then one `domain_events` row `appointment.created {source: "manual", durationMinutes}`; on each status change one row `appointment.status_changed {from, to, source}`; `properties` never contain client name, phone or notes (D-59).
- [ ] When created with `serviceId` of «Pedikür» 60 min `45.00`, then `201` with `serviceName = Pedikür`, `durationMinutes = 60`, `priceAmount = "45.00"`, `endsAt = startsAt + 60 min`, `status = scheduled`, `source = manual`.
- [ ] When created with `serviceId` and `priceAmount: "40"`, then `priceAmount = "40.00"`.
- [ ] When `allowOverlap = true` with an overlapping slot, then `201`.
- [ ] When overlap is only with a cancelled appointment, then `201` without `allowOverlap`.
- [ ] When a manual appointment is created on a master's day off, inside a break, or on a non-working weekday, then `201` without any warning field.
- [ ] When `GET ?from=2026-12-01&to=2026-12-01`, then an appointment at `2026-11-30T20:30:00Z` (00:30 Baku, Dec 1) is included and one at `2026-11-30T19:30:00Z` is not.
- [ ] When status scheduled→cancelled, then `200`, `status = cancelled`.
- [ ] When a past scheduled → completed → scheduled, then each step `200`.

**Error Handling**
- [ ] When overlapping without `allowOverlap`, then `409 APPOINTMENT_OVERLAP` with `details.conflicts[0].id`.
- [ ] When PATCH a completed appointment, then `409 APPOINTMENT_NOT_EDITABLE`.
- [ ] When a future appointment → completed, then `409 INVALID_STATUS_TRANSITION`.
- [ ] When cancelled → scheduled, then `409 INVALID_STATUS_TRANSITION`.
- [ ] When `GET /v1/appointments/{id}` of another master, then `404 NOT_FOUND`.

**Security**
- [ ] `notes` and client data are not logged.
- [ ] Two-master isolation test for every endpoint.

**API Contract**
- [ ] Responses validate against `Appointment`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/appointments | Yes |
| POST | /v1/appointments | Yes |
| GET | /v1/appointments/{appointmentId} | Yes |
| PATCH | /v1/appointments/{appointmentId} | Yes |
| POST | /v1/appointments/{appointmentId}/status | Yes |

### 🔧 Notes from CLIENT-01 review (Rufat, 2026-12-02)
- Call `ClientResolver.findOrCreate` and then `ClientResolver.onAppointmentCreated` in the same transaction for every new appointment (also when an existing `clientId` is passed); call `onAppointmentCompleted` on the transition to `completed`. `ClientResolver` methods require a transaction (`MANDATORY`); keep READ COMMITTED (REPEATABLE READ breaks `ON CONFLICT` find-or-create).
- Leyla F-3 (CLIENT-01 security review): `clientId` from the request body must belong to the caller's business (else `404 CLIENT_NOT_FOUND`, rules 1 and 7.1); in the APPT-01 migration make the appointment→client FK composite `(business_id, client_id)` → `clients (business_id, id)` (needs a unique `(business_id, id)` on `clients`).
- First commit: `refactor` — move `AppointmentResponse`, `ClientRef`, `AppointmentPageResponse` from `clients.api` to `appointments.api`.

### 📎 Dependencies
AUTH-01, PROFILE-06, SERVICE-01, CLIENT-01.

### 🚫 Out of Scope
Online booking (BOOKING-02); schedule conflicts (PROFILE-05); recurring appointments; hard delete; push/SMS to clients; payments; any client-side cancel or reschedule (D-44).
