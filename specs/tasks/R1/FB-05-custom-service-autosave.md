## 🎫 TASK: [FB-05] Save a custom service («Başqa xidmət») to the services list on appointment create

Owner: backend **Ilgar** (junior), review **Rufat** · mobile **Yuri** (junior), review **Ivan** · QA **Idrak** · Complexity: **S** · 2026-12-18
Source: Tural's feedback from the iPhone test; product decision by Nigar (backlog FB-05).

### Context
A master who creates an appointment with «Başqa xidmət» (custom service name) expects to find that service in «Xidmətlər» next time. Today it is stored only as a snapshot on the appointment and never appears in the list, so the master types it again every time.

### User story
As a master, when I create an appointment with «Başqa xidmət», I want this service to be saved to my services with the price and duration I entered, so that next time I pick it with one tap; if I already have a service with that name, I do not want a duplicate.

### How it works today (observed in code, `main` 2026-12-18)
- Mobile (`apps/mobile/lib/features/appointment_form/presentation/appointment_form_sheet.dart`, UI-26): the chip «+ Başqa xidmət» sets `_custom = true`, `_serviceId = null` and shows the field «Xidmətin adı» (max 60). On create the body carries `serviceName` (trimmed) instead of `serviceId`, plus `durationMinutes` (picker 15–480, step 5) and `priceAmount` if entered. No offline queue: without network the form shows `err_network` and nothing is saved.
- Backend (`AppointmentService.create`, APPT-01 rule 2): without `serviceId` the request must carry `serviceName` (normalized by `PersonName.normalize`: whitespace collapsed incl. NBSP, trimmed, ‘ ’ ʼ → `'`; 1–60 chars) and `durationMinutes` (5–720, step 5); `priceAmount` defaults to `0.00`. The row in `appointments` gets `service_id = NULL` and the snapshot `service_name / duration_minutes / price_amount`. Nothing is written to `services`.
- `services` (SERVICE-01): name unique per business case-insensitively among non-deleted rows — index `services_business_name_uq ON services (business_id, lower(name)) WHERE deleted_at IS NULL`; duration `CHECK 15–480, step 5`; price 0–10000; `is_active` default true; list sorted by `created_at, id`; no count limit (D-45).

### Scope
- Backend: on `POST /v1/appointments` without `serviceId`, find-or-create the service in the same transaction and link the appointment to it.
- Mobile: refresh the services list after such a save.
- Contract: descriptions in `specs/api.openapi.yaml` (no schema change, no new error code, version stays 0.5.0); `specs/data-models.md` §9 note on `service_id`; cross-links in APPT-01 rule 2 and UI-26.

### Decision: where the service is created
**On the server, in the transaction of `POST /v1/appointments`** (recommended and chosen). Reasons:
- atomic: no service without an appointment (failed overlap / validation → nothing saved) and no appointment whose service silently failed;
- one request: no extra round-trip, no client-side handling of `409 SERVICE_NAME_EXISTS`, works the same for every client (mobile today, voice later);
- the per-business lock already taken by `AppointmentService.create` serialises parallel creates of the same business.
Rejected: mobile first calls `POST /v1/services`, then `POST /v1/appointments` — two requests, a service left behind when the second fails (e.g. `409 APPOINTMENT_OVERLAP` the master then cancels), duplicate-name handling on the client.

### Flow
1. Master: SHEASY → client → «+ Başqa xidmət» → «Saç boyama», 120 min, `80` → «Yadda saxla».
2. Mobile → `POST /v1/appointments` `{client…, serviceName:"Saç boyama", durationMinutes:120, priceAmount:"80", startsAt…}` (unchanged body).
3. Server, one transaction: lock business → validate → overlap check → find non-deleted service with the same name → none → insert service «Saç boyama», 120, 80.00, active → insert appointment with `service_id` = new service → `201` with `serviceId` = new service id.
4. Mobile invalidates the services list; «Xidmətlər» and the next appointment form show «Saç boyama» as a chip.

### Business Rules
1. Applies only to `POST /v1/appointments` (source `manual`) when `serviceId` is absent (or `null`). `PATCH /v1/appointments/{id}` and online bookings are unchanged (Out of Scope).
2. Name match: the normalized `serviceName` (APPT-01: `PersonName.normalize`, 1–60 chars) is compared with non-deleted services of the same business by `lower(name) = lower(:serviceName)` — exactly the rule of the unique index `services_business_name_uq`, so the check and the index never disagree. Active and inactive services both count; soft-deleted ones do not.
3. Match found → no service is created and the existing one is **not changed** (name, duration, price, `isActive` stay). The appointment gets `service_id` = that service; its snapshot keeps the values from the request (`serviceName` as typed after normalization, `durationMinutes`, `priceAmount` or `0.00`).
4. No match → a service is created with `name` = normalized `serviceName`, `duration_minutes` = request `durationMinutes`, `price_amount` = request `priceAmount` or `0.00`, `is_active = true`, `created_at = updated_at = now` (so it is last in the list, SERVICE-01 rule 6). The appointment gets `service_id` = new id.
5. If `durationMinutes` is outside the service range (less than 15 or more than 480; the appointment allows 5–720) → no service is saved, the appointment is created as today with `service_id = NULL`. No error, no warning. (Mobile cannot send such a value: its picker is 15–480.)
6. Atomic: the service insert and the appointment insert are in one transaction. Any failure of the request (`400`, `404`, `409 APPOINTMENT_OVERLAP` without `allowOverlap`) leaves `services` unchanged. With `allowOverlap = true` the appointment and the service are both saved.
7. Concurrency: the insert uses `INSERT … ON CONFLICT (business_id, lower(name)) WHERE deleted_at IS NULL DO NOTHING RETURNING id`; on no row returned, select the existing id. Never catch `DuplicateKeyException` inside this transaction (PostgreSQL aborts the transaction). Parallel `POST /v1/services` with the same name therefore cannot fail the appointment.
8. Event: only when a service is inserted, one `domain_events` row `service.created` with `entity_id` = service id and `properties` exactly `{durationMinutes, priceAmount}` — same as SERVICE-01, no name (D-59). The existing `appointment.created` event is unchanged.
9. Free / Pro: no difference. There is no plan limit on the number of services (D-45: no commercial limits), so the auto-save never fails for a limit. If a plan limit on services is introduced later, the rule must be revisited (a reached limit must not block the appointment).
10. Isolation: lookup and insert are scoped by `business_id`; a service of another business with the same name is never matched.
11. Logging: the service name is not logged (as the appointment's `serviceName` today).
12. Mobile: after a successful create that was sent with `serviceName` (custom), invalidate `servicesProvider` so «Xidmətlər» and the next form show the service. No new UI, no new texts, no snackbar.
13. Offline: unchanged — no offline queue; without network neither the appointment nor the service is saved and the form shows `err_network` (UI-26).
14. To change or remove the saved service the master uses «Xidmətlər» (UI-23: edit, deactivate, delete). Editing or deleting it never changes existing appointments (snapshot, SERVICE-01 rule 8).

### ⚠️ Discrepancies / Open Questions
- **⚠️ Assumption (needs confirmation) — Q-FB05-1: the saved service is visible on the public booking page.** `GET /v1/public/masters/{slug}` lists active services (`PublicMastersController`), so a custom service saved as active appears to clients at once with the entered price (also `0.00`). Saving it as inactive would hide it from the next appointment form too (the form shows only active services), which defeats the feature. **Recommendation:** save active (rule 4), as decided by Nigar; the master can deactivate it in «Xidmətlər». Tural to confirm that this is acceptable.
- **⚠️ Assumption (needs confirmation) — Q-FB05-2: only create, not edit.** Tural's case is «при записи». Switching an existing appointment to «Başqa xidmət» via edit (`PATCH`) does not save a service in this task. **Recommendation:** keep it so; add later if Tural asks.
- **Known limitation (not new):** matching is the PostgreSQL `lower()` of the DB locale (`postgres:16-alpine`); AZ letters like `Ş/ş`, `Ə/ə` are expected to match, `İ` vs `i` may not (same as the SERVICE-01 unique index; ICU collation is TECH-07). Apostrophe variants: the appointment name maps ‘ ’ ʼ to `'`, `POST /v1/services` does not, so «Qaş’a» created in «Xidmətlər» and «Qaş’a» typed in the form are two services. Not fixed here.
- Nigar's instruction not to edit `docs/product/*`: these questions are listed in the report for Nigar instead of `open-questions.md`.

### ✅ Acceptance Criteria
**Core Logic**
- [ ] AC1 — Given no service «Saç boyama», when `POST /v1/appointments` with `serviceName:"Saç boyama"`, `durationMinutes:120`, `priceAmount:"80"` and no `serviceId`, then `201`, the response `serviceId` is not null, and `GET /v1/services` contains exactly one service with that `id`, `name:"Saç boyama"`, `durationMinutes:120`, `priceAmount:"80.00"`, `isActive:true`, last in the list.
- [ ] AC2 — Given no matching service, when `serviceName` is sent without `priceAmount`, then the new service has `priceAmount:"0.00"`.
- [ ] AC3 — Given service «Manikür» 60 min `30.00`, when each of `"manikür"`, `"  Manikür  "`, `"Manikür\u00A0"` and `"MANIKÜR"` is sent as `serviceName` with 90 min `45`, then `201`, `serviceId` = the id of «Manikür», the service count does not change, and «Manikür» still has 60 min `30.00`; the appointment has `serviceName` as sent after normalization, `durationMinutes:90`, `priceAmount:"45.00"`.
- [ ] AC4 — Given an inactive service «Eski», when `serviceName:"eski"` is sent, then no service is created, `serviceId` = id of «Eski», and «Eski» stays `isActive:false`.
- [ ] AC5 — Given a soft-deleted service «Silinmiş», when `serviceName:"Silinmiş"` is sent, then a new service «Silinmiş» is created and linked (the deleted one is not reused).
- [ ] AC6 — Given another business has «Pedikür», when this master sends `serviceName:"Pedikür"`, then a service is created in this master's business; the other business's service is unchanged and never linked.
- [ ] AC7 — When `serviceName` is sent with `durationMinutes` 5, 10 or 485 (allowed for appointments), then `201`, the response `serviceId` is null and no service is created.
- [ ] AC8 — When `serviceName` is sent with `durationMinutes` 15 and, separately, 480, then the service is created with that duration.
- [ ] AC9 — When `serviceId` of an existing service is sent (with or without `serviceName` override), then no service is created or changed (APPT-01 rule 2 as before).
- [ ] AC10 — When a custom service is created, then exactly one `domain_events` row `service.created` with `entity_id` = new service id and `properties` exactly `{durationMinutes, priceAmount}` exists; when an existing service is linked (AC3/AC4) or no service is saved (AC7), no `service.created` row is written.

**Error Handling / Atomicity**
- [ ] AC11 — Given an appointment overlapping the slot, when a custom-service create is sent without `allowOverlap`, then `409 APPOINTMENT_OVERLAP` and no service is created; when resent with `allowOverlap:true`, then `201` and exactly one service is created.
- [ ] AC12 — When a custom-service create fails with `400 VALIDATION_ERROR` (e.g. `startsAt` missing) or `404 CLIENT_NOT_FOUND`, then no service is created.
- [ ] AC13 — When 10 parallel `POST /v1/appointments` with `serviceName:"Yeni"` (different free slots) and 1 parallel `POST /v1/services` `name:"yeni"` run for one business, then all appointment requests return `201`, exactly one non-deleted service with `lower(name) = 'yeni'` exists, and every appointment's `serviceId` equals its id; `POST /v1/services` returns `201` or `409 SERVICE_NAME_EXISTS`.

**Security**
- [ ] AC14 — When a custom service is created, then no log line contains the service name (extend `AppointmentsLoggingTest`).

**API Contract**
- [ ] AC15 — Request and response schemas of `POST /v1/appointments` are unchanged; no new error code; `specs/api.openapi.yaml` describes the behaviour in `createAppointment` and `Appointment.serviceId`.

**Mobile**
- [ ] AC16 — Given the form with «+ Başqa xidmət» → «Saç boyama», when the save succeeds, then `servicesProvider` is invalidated; opening a new appointment form shows the chip «Saç boyama» (widget test with a mocked repository returning the new service on the second `list()`).
- [ ] AC17 — Given the form with a service chip from the list, when the save succeeds, then `servicesProvider` is not invalidated (no extra request).
- [ ] AC18 — Given the saved appointment (now with `serviceId`), when it is opened for edit, then the chip «Saç boyama» is selected and «Xidmətin adı» is hidden (existing UI-26 behaviour for a listed service).
- [ ] AC19 — Given no network, when the master saves with «Başqa xidmət», then `err_network` is shown and nothing is saved (unchanged).

### Tests
**Backend (Ilgar)** — in `AppointmentsApiTest` / new `AppointmentsCustomServiceTest`, Testcontainers PostgreSQL:
- AC1–AC10 as API tests; AC11–AC12 atomicity; AC13 in `AppointmentsConcurrencyTest` style (latch, threads).
- Update existing tests that assert `serviceId` is null for a custom service: `aCustomServiceHasNoServiceIdAndTheDefaultPriceIsZero` (now: not null, service exists with `0.00`). `aNewServiceReappliesItsDefaults…AndNullMakesItCustom` stays valid (PATCH `serviceId:null` still gives null).
- Check tests that count services or list public services after creating custom-service appointments (`ServicesApiTest`, `PublicMastersApiTest`, `AppointmentsIsolationTest`, `AppointmentsQaBoundaryTest`, `BookingPushTest`): custom appointments now add services — adjust fixtures, not the rule.
**Mobile (Yuri)** — `test/features/appointment_form/appointment_form_test.dart`: AC16, AC17 (count calls to `ServicesRepository.list()`), AC18. No golden changes (no visual change).

### Implementation notes
- Backend: in `AppointmentService.create`, when `input.serviceId() == null` and `15 ≤ duration ≤ 480`, call a new `ServiceCatalogService.findOrCreateForAppointment(businessId, actorUserId, name, duration, price)` (`@Transactional(propagation = MANDATORY)`) after the overlap check and before `repository.insert`; pass the returned id as `serviceId`. `ServiceRepository`: `insertIfAbsent(...)` with `ON CONFLICT … DO NOTHING RETURNING id` (rule 7) and `findIdByName(businessId, name)` with `lower(name) = lower(?) AND deleted_at IS NULL`. No migration.
- Mobile: in `_save`, after a successful create with `_custom == true`, add `ref.invalidate(servicesProvider)` next to `ref.invalidate(appointmentsProvider)`. Nothing else.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | `/v1/appointments` | Yes (Bearer) |
| GET | `/v1/services` (read for verification, unchanged) | Yes (Bearer) |

### 📎 Dependencies
APPT-01, SERVICE-01, UI-23, UI-26 (all done). D-45 (no commercial limits), D-59 (event properties without names).

### 🚫 Out of Scope
- `PATCH /v1/appointments/{id}` with a custom name (Q-FB05-2).
- Online bookings (always use an existing service).
- Updating an existing service's price or duration from the appointment.
- A snackbar or other notice «added to services»; an «don't save» toggle in the form.
- Matching names across apostrophe variants or `İ/i` (known limitation, TECH-07).
- Hiding auto-saved services from the public page (Q-FB05-1).
