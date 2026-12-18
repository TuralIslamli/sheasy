## 🎫 TASK: [FB-05] Save «Başqa xidmət» from an appointment into the master's services

Owners: backend **Ilgar** (review **Rufat**) · mobile **Yuri** (review **Ivan**) · QA **Idrak**
Complexity: backend **S**, mobile **XS**
OpenAPI: `specs/api.openapi.yaml` **0.5.1** (behaviour only; no schema change)

### Context

When a master creates an appointment with «+ Başqa xidmət» (custom service name), the name stays only in the appointment snapshot and never appears in «Xidmətlər». Masters then type the same custom service again and again and cannot pick it from the chips next time. Tural's feedback (FB-05): such a service must be saved to the master's services automatically, without duplicates by name.

### User story

As a master, when I save an appointment with «Başqa xidmət», I want that service (name, price, duration) to appear in my «Xidmətlər», so that next time I pick it with one tap. If I already have a service with the same name, the appointment uses it and no duplicate is created. I edit or delete the service in «Xidmətlər».

### Current state (observed in code, 18.12.2026)

- Mobile `AppointmentFormSheet` (`apps/mobile/lib/features/appointment_form/presentation/appointment_form_sheet.dart`): «Başqa xidmət» sends `serviceName` + `durationMinutes` (+ `priceAmount` if typed) and no `serviceId` on `POST /v1/appointments`; on edit it sends `serviceId: null` + `serviceName`. The duration wheel offers 15–480 min, step 5. The name field is limited to 60 characters.
- Backend `AppointmentService.create` / `update`: without `serviceId` the appointment is stored with `service_id = NULL`; `services` is not touched. Every write already takes the per-business lock (`lockBusiness`) and runs at READ COMMITTED.
- `services` has the unique index `services_business_name_uq ON services (business_id, lower(name)) WHERE deleted_at IS NULL`; `POST /v1/services` maps a conflict to `409 SERVICE_NAME_EXISTS`.
- Limits differ: appointment `durationMinutes` 5–720 (API), service `durationMinutes` 15–480; both multiples of 5. Price limits are equal (0.00–10000.00).
- No commercial limits on services (D-45). The mobile app has no offline queue for appointment writes: without network the save fails with `err_network` and nothing is stored.

### Decision: backend find-or-create inside the appointment transaction

The backend links or creates the service in the same transaction as the appointment. Mobile sends the same request as today and only refreshes the services list after save.

Why not mobile-orchestrated (`GET /v1/services` → `POST /v1/services` → `POST /v1/appointments` with `serviceId`):

| Concern | Mobile orchestrates | Backend in one transaction (chosen) |
|---|---|---|
| Orphan service | Service is created, then the appointment fails (`409 APPOINTMENT_OVERLAP` and master taps «Geri», network drop, `400`) → service exists without the appointment the master gave up | Appointment and service are committed together or not at all |
| Race / duplicate | Two devices or a double tap: both `GET` see no service, one `POST /v1/services` gets `409 SERVICE_NAME_EXISTS`, mobile needs a retry branch | Per-business lock + `INSERT … ON CONFLICT DO NOTHING` on the existing unique index; no error path |
| Offline / partial network | Three requests, each can fail between the others | One request, same as today |
| Other clients | Web or a future client must repeat the logic | Rule lives in one place |
| Code | New mobile flow + error mapping + tests | ~1 repository method + ~10 lines in `AppointmentService`, 1 line in mobile |

No API schema change: `CreateAppointmentRequest`, `UpdateAppointmentRequest` and `Appointment` stay the same; only the documented behaviour changes (response `serviceId` is now filled for a custom service).

### Scope

- Backend: `POST /v1/appointments` and `PATCH /v1/appointments/{appointmentId}` find-or-create the service when the appointment ends up without `serviceId` and the request carries `serviceName`.
- Mobile: refresh the services list after a successful save, so the new chip and the «Xidmətlər» list show the service.
- Docs: `specs/api.openapi.yaml` (0.5.1 changelog + descriptions), `specs/release-1.md` §6.10 rule 3, `specs/data-models.md` §9 `service_id` note.

### Flow

Create, new name:
1. Master opens SHEASY → picks client → «+ Başqa xidmət» → types «Kaş laminasiya», duration 90, price 40 → «Saxla».
2. Mobile `POST /v1/appointments` `{clientId, serviceName: "Kaş laminasiya", durationMinutes: 90, priceAmount: "40.00", startsAt}` (unchanged).
3. Backend: validate (unchanged) → `lockBusiness` → no `serviceId` → find non-deleted service with `lower(name) = lower("Kaş laminasiya")` → none → insert service `{name: "Kaş laminasiya", durationMinutes: 90, priceAmount: "40.00", isActive: true}` → overlap check → insert appointment with `service_id` = new id → commit.
4. `201` `Appointment` with `serviceId` = new service id, `serviceName: "Kaş laminasiya"`.
5. Mobile invalidates `appointmentsProvider` and `servicesProvider`, closes the form, shows the day (unchanged rule 5 of UI-26). «Xidmətlər» lists «Kaş laminasiya · 1 saat 30 dəq · 40 ₼».

Create, existing name: same request with `serviceName: "  manikür "` while the service «Manikür» (60 min, 25.00) exists → appointment gets `serviceId` of «Manikür», `serviceName: "Manikür"`, `durationMinutes` and `priceAmount` from the request; the service is not changed.

### Business Rules

1. **Trigger (create).** `POST /v1/appointments` without `serviceId` (absent or `null`) and with a valid `serviceName` → the backend resolves a service (rules 3–6) before the overlap check, inside the same transaction and after `lockBusiness`.
2. **Trigger (edit).** `PATCH /v1/appointments/{appointmentId}`: when the resulting appointment has no `serviceId` (request sent `serviceId: null`, or it was absent and the stored `service_id` is `NULL`) **and** the request contains `serviceName` → resolve the service (rules 3–6) with the resulting name, duration and price, and store its id as `service_id`. A `PATCH` without `serviceName` never creates or links a service (editing only notes/time of an old custom appointment changes nothing). ⚠️ Assumption A3.
3. **Name matching.** The name is the validated `serviceName` (trimmed, inner whitespace collapsed to one space, 1–60 characters — existing APPT-01 rule). Match = a service of the same business with `deleted_at IS NULL` and `lower(name) = lower(:serviceName)` — exactly the key of `services_business_name_uq`, so the match and the uniqueness of `POST /v1/services` can never disagree. Inactive services (`is_active = false`) match too. Soft-deleted services never match.
4. **Existing service found.** The appointment gets `service_id` = that service's id and `service_name` = that service's stored `name` (its casing wins: «manikür» → «Manikür»). `duration_minutes` and `price_amount` of the appointment are the request values (price absent → `0.00`). The service row is not modified: no change of name, duration, price, `is_active`, `updated_at`; no domain event.
5. **No service found.** Insert a service: `name` = validated `serviceName`, `duration_minutes` = appointment duration, `price_amount` = appointment price (request value, absent → `0.00`), `is_active = true`, `currency = 'AZN'`, `created_at = updated_at = now`. Publish `service.created` exactly as `POST /v1/services` does (`{durationMinutes, priceAmount}`, no name, D-59). The appointment gets the new `service_id` and `service_name` = the inserted name.
6. **Duration outside service limits.** If the appointment duration is not in 15–480 (possible only through the API: 5–10 or 485–720), no service is looked up or created; the appointment is saved as before with `service_id = NULL`. No error, no warning. (The mobile wheel offers only 15–480, so a master in the app never hits this.)
7. **Concurrency.** The insert is `INSERT … ON CONFLICT (business_id, lower(name)) WHERE deleted_at IS NULL DO NOTHING`, then the row is read back by the same key. Two appointment writes of one business are already serialised by `lockBusiness`; a parallel `POST /v1/services` with the same name is resolved by the conflict clause. Result in every interleaving: exactly one non-deleted service with that name; no `409 SERVICE_NAME_EXISTS`, no `500`, no aborted transaction.
8. **Atomicity.** Service resolution and the appointment insert/update are one transaction. If the request fails afterwards (`409 APPOINTMENT_OVERLAP` without `allowOverlap`, `404 CLIENT_NOT_FOUND`, `409 APPOINTMENT_NOT_EDITABLE`, any `5xx`), no service is created. The `409 APPOINTMENT_OVERLAP` → «Yenə də saxla» retry with `allowOverlap: true` creates the service once.
9. **With `serviceId`.** Requests with `serviceId` behave exactly as before (APPT-01 rules 2 and 7); FB-05 adds nothing there.
10. **Online bookings** (`POST /v1/public/...`) always carry a `serviceId`; not affected.
11. **Existing data.** No backfill: appointments created before FB-05 with `service_id = NULL` stay as they are (rule 2 links one only when the master edits its service name).
12. **Free / Pro.** Same for everyone. R1 is Free only and has no service count limit (D-45), so auto-created services are never refused for quota. No paywall.
13. **Mobile.** Request bodies do not change. After a successful `POST` or `PATCH` the form invalidates `servicesProvider` (in addition to `appointmentsProvider`). On any failure (`err_network`, `4xx`) the form stays open with its values, as today; nothing extra is shown. No new UI text, no confirmation dialog, no toast. ⚠️ Assumption A4.
14. **Errors.** No new error codes. Validation of `serviceName`, `durationMinutes`, `priceAmount` is unchanged (`400 VALIDATION_ERROR` with `details.fields`). `409 SERVICE_NAME_EXISTS` is never returned by appointment endpoints.
15. **Logs / privacy.** Service names are business data, not PII, but the service name is still not added to event properties (D-59). Nothing new is logged.

### Assumptions

- **A1** Existing service is used as is: its duration and price are **not** updated from the appointment; the appointment keeps the values the master typed (snapshot). Matches "если услуга уже есть — используется она".
- **A2** An inactive service with the same name is linked and stays inactive (it will not reappear as a chip). Alternative: reactivate it. Recommendation: link without reactivating — reactivation silently changes what the public page shows.
- **A3** Edit (`PATCH`) gets the same behaviour, because the edit form has the same «Başqa xidmət» chip. Can be dropped (create only) without touching the rest.
- **A4** No message «Xidmət siyahıya əlavə olundu» — the chip appears next time; less UI, no new l10n keys.
- **A5** Name casing of an existing service wins in the appointment snapshot (rule 4).
- **A6** Azerbaijani dotted/dotless I («İ/i», «I/ı») is matched as PostgreSQL `lower()` does for the DB collation — same behaviour as today's `SERVICE_NAME_EXISTS` check. Not changed in FB-05.

### ⚠️ Discrepancies / Open Questions

For Nigar (product details within her autonomy, no Tural decision needed unless she wants one):

- **Q-FB05-1 (A2)** Inactive service with the same name: link without reactivating (recommended) or reactivate?
- **Q-FB05-2 (A3)** Apply to edit too (recommended) or create only?
- **Q-FB05-3 (A4)** Silent save (recommended) or a small note under the name field «Xidmətlərə əlavə olunacaq» before saving?

Document inconsistency (fixed in this task): `specs/release-1.md` §6.10 rule 3 and `specs/data-models.md` §9 said `service_id` is `NULL` for custom services; updated to the new behaviour.

### ✅ Acceptance Criteria

Format: Given / When / Then. Backend ACs assume an authenticated master `M` with business `B`; "service" = non-deleted row of `B`.

**Validation (unchanged rules, must still hold)**
- [ ] AC-V1 Given no `serviceId`, When `POST /v1/appointments` with `serviceName: "   "`, Then `400 VALIDATION_ERROR` with `details.fields` containing `{field: "serviceName", code: "too_short"}`, and the count of services of `B` is unchanged.
- [ ] AC-V2 Given no `serviceId`, When `POST /v1/appointments` with a 61-character `serviceName`, Then `400 VALIDATION_ERROR` `{field: "serviceName", code: "too_long"}`, no service created.
- [ ] AC-V3 Given no `serviceId`, When `POST /v1/appointments` with `serviceName` and without `durationMinutes`, Then `400 VALIDATION_ERROR` `{field: "durationMinutes", code: "required"}`, no service created.
- [ ] AC-V4 Given no `serviceId`, When `priceAmount: "10000.01"`, Then `400 VALIDATION_ERROR` `{field: "priceAmount", code: "max"}`, no service created.
- [ ] AC-V5 Given no `serviceId`, When `durationMinutes: 10` (valid for appointments, below the service minimum), Then `201`, `serviceId` is `null` in the response, no service created (rule 6).
- [ ] AC-V6 Given no `serviceId`, When `durationMinutes: 600`, Then `201`, `serviceId: null`, no service created (rule 6).
- [ ] AC-V7 Mobile: Given «Başqa xidmət» with an empty name, When «Saxla», Then `err_appt_service` is shown and no request is sent (existing test stays green).

**Core Logic**
- [ ] AC-C1 Given `B` has no service named «Kaş laminasiya», When `POST /v1/appointments` `{serviceName: "Kaş laminasiya", durationMinutes: 90, priceAmount: "40.00", …}`, Then `201`; response `serviceId` is a UUID; `GET /v1/services` contains exactly one item with that `id`, `name: "Kaş laminasiya"`, `durationMinutes: 90`, `priceAmount: "40.00"`, `currency: "AZN"`, `isActive: true`.
- [ ] AC-C2 Given no service «Qaş», When `POST /v1/appointments` with `serviceName: "Qaş"`, `durationMinutes: 30` and no `priceAmount`, Then the created service has `priceAmount: "0.00"` and the appointment has `priceAmount: "0.00"`.
- [ ] AC-C3 (duplicate, case and spaces) Given service «Manikür» (60, `"25.00"`, id `S`), When `POST /v1/appointments` with `serviceName: "  manikür  "`, `durationMinutes: 45`, `priceAmount: "30.00"`, Then `201`; response `serviceId: S`, `serviceName: "Manikür"`, `durationMinutes: 45`, `priceAmount: "30.00"`; `GET /v1/services` still has exactly one service whose lower-case name is «manikür», with `durationMinutes: 60`, `priceAmount: "25.00"` and unchanged `updatedAt`.
- [ ] AC-C4 (inner whitespace) Given service «Saç boyama», When `serviceName: "Saç   boyama"`, Then the appointment links to it and no service is created.
- [ ] AC-C5 (inactive) Given service «Pedikür» with `isActive: false`, When `POST /v1/appointments` with `serviceName: "pedikür"`, Then the appointment links to it, the service stays `isActive: false`, no service is created.
- [ ] AC-C6 (deleted) Given service «Masaj» was deleted (`DELETE /v1/services/{id}`), When `POST /v1/appointments` with `serviceName: "Masaj"`, Then a new service «Masaj» is created (new id ≠ deleted id) and linked.
- [ ] AC-C7 (two appointments, one service) Given no service «Kirpik», When two sequential `POST /v1/appointments` with `serviceName: "Kirpik"` and `"kirpik"`, Then both responses have the same `serviceId` and `B` has exactly one service «Kirpik» (name of the first request).
- [ ] AC-C8 (with serviceId) Given service `S`, When `POST /v1/appointments` with `serviceId: S` and `serviceName: "Other name"`, Then behaviour is as APPT-01 (snapshot name «Other name», `serviceId: S`) and no service is created or renamed.
- [ ] AC-C9 (edit to custom) Given a scheduled appointment linked to «Manikür», When `PATCH` `{serviceId: null, serviceName: "Kaş laminasiya", durationMinutes: 90, priceAmount: "40.00"}` and no such service exists, Then `200`, response `serviceId` = id of a newly created service «Kaş laminasiya» (90, `"40.00"`).
- [ ] AC-C10 (edit, legacy custom) Given a scheduled appointment with `serviceId: null` and `serviceName: "Köhnə"` created before FB-05, When `PATCH` `{notes: "x"}`, Then `200`, `serviceId` stays `null`, no service created; When `PATCH` `{serviceName: "Köhnə xidmət"}`, Then `serviceId` is the id of service «Köhnə xidmət» (created with the appointment's duration and price, or the existing one).
- [ ] AC-C11 (event) Given a new name, When the appointment is created, Then exactly one `service.created` domain event with properties `{durationMinutes, priceAmount}` and no name is written; Given an existing name, Then no `service.created` event is written.
- [ ] AC-C12 Mobile: Given «Başqa xidmət» «Kaş laminasiya», 90 min, 40, When «Saxla» succeeds, Then the `POST /v1/appointments` body is unchanged (`serviceName`, `durationMinutes: 90`, `priceAmount: "40.00"`, no `serviceId`) and `GET /v1/services` is requested again after the save.
- [ ] AC-C13 Mobile: Given the same flow, When the form is opened again, Then a chip «Kaş laminasiya» is shown (from the refreshed list).

**Error Handling**
- [ ] AC-E1 (overlap, no orphan) Given no service «Kirpik» and an overlapping appointment, When `POST /v1/appointments` with `serviceName: "Kirpik"` without `allowOverlap`, Then `409 APPOINTMENT_OVERLAP` with `details.conflicts[]` and **no** service «Kirpik» exists.
- [ ] AC-E2 Given the same, When resent with `allowOverlap: true`, Then `201` and exactly one service «Kirpik» exists.
- [ ] AC-E3 Given `clientId` of another business, When `POST /v1/appointments` with a new `serviceName`, Then `404 CLIENT_NOT_FOUND` and no service is created.
- [ ] AC-E4 Given a `completed` appointment, When `PATCH` `{serviceId: null, serviceName: "Yeni"}`, Then `409 APPOINTMENT_NOT_EDITABLE` and no service is created.
- [ ] AC-E5 No appointment request returns `409 SERVICE_NAME_EXISTS` (covered by AC-C3, AC-C7, AC-S2).
- [ ] AC-E6 Mobile: Given the network is off, When «Saxla» with «Başqa xidmət», Then `err_network` is shown, the form keeps its values, and `servicesProvider` is not invalidated.

**Concurrency / Security**
- [ ] AC-S1 Given no service «Kirpik», When 2 `POST /v1/appointments` with `serviceName: "Kirpik"` (non-overlapping times) run in parallel, Then both return `201` with the same `serviceId`, and exactly one service «Kirpik» exists.
- [ ] AC-S2 Given no service «Kirpik», When `POST /v1/appointments` (`serviceName: "Kirpik"`) and `POST /v1/services` (`name: "kirpik"`) run in parallel, Then the appointment returns `201` linked to the one existing service, `POST /v1/services` returns either `201` or `409 SERVICE_NAME_EXISTS`, and exactly one non-deleted service with lower-case name «kirpik» exists; no `500`.
- [ ] AC-S3 (isolation) Given business `B2` of another master has service «Manikür» and `B` has none, When `M` creates an appointment with `serviceName: "Manikür"`, Then a new service is created in `B`; `B2`'s service is not linked and not changed.
- [ ] AC-S4 Given no `Authorization`, When `POST /v1/appointments`, Then `401` and no service created (existing behaviour).

**API Contract**
- [ ] AC-A1 `OpenApiContractTest` passes against `specs/api.openapi.yaml` 0.5.1 (no schema change).
- [ ] AC-A2 `POST /v1/appointments` and `PATCH` responses validate against `Appointment`; `serviceId` is a UUID for every custom service with duration 15–480.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| POST | `/v1/appointments` | Yes |
| PATCH | `/v1/appointments/{appointmentId}` | Yes |
| GET | `/v1/services` (mobile refresh only, unchanged) | Yes |

### Implementation notes (non-binding)

Backend:
- `ServiceRepository`: one method, e.g. `UUID findOrInsertByName(businessId, name, duration, price, now)` → `INSERT … ON CONFLICT (business_id, lower(name)) WHERE deleted_at IS NULL DO NOTHING RETURNING id`; if no row returned, `SELECT id, name … WHERE business_id = ? AND deleted_at IS NULL AND lower(name) = lower(?)`. Return whether it was inserted (for the event) and the stored name.
- `ServiceCatalogService`: public `ServiceView findOrCreateByName(businessId, actorUserId, name, duration, price)` (`@Transactional(propagation = MANDATORY)`), publishes `service.created` only on insert.
- `AppointmentService.create` / `update`: call it when rules 1/2 apply and 15 ≤ duration ≤ 480; use returned id and name.
- No migration: the unique index already exists.

Mobile:
- `appointment_form_sheet.dart` `_save`: add `ref.invalidate(servicesProvider);` next to `ref.invalidate(appointmentsProvider);`.

### Tests

Backend (`apps/backend/src/test/java/app/sheasy/appointments/`):
- `AppointmentsApiTest`: AC-V1…V6 (service count unchanged), AC-C1…C11, AC-E1…E4, AC-S3.
- `AppointmentsConcurrencyTest`: AC-S1 (2 parallel creates, same new name), AC-S2 (create appointment ∥ `POST /v1/services`).
- `OpenApiContractTest`: green (AC-A1).
- Existing `ServicesApiTest`, `ServiceBoundaryTest`, `AppointmentsQaBoundaryTest` stay green.

Mobile (`apps/mobile/test/features/appointment_form/appointment_form_test.dart`):
- New: «custom service → POST body unchanged, services list refetched after save» (AC-C12).
- New: «custom service save fails offline → no services refetch, form keeps values» (AC-E6).
- Existing «custom service needs a name → err_appt_service» stays green (AC-V7).

Manual (Idrak → Tural checklist): create an appointment with «Başqa xidmət» → open «Xidmətlər» → the service is there with the typed price and duration; create another with the same name in other casing → still one service.

### 📎 Dependencies

- APPT-01 (appointments API), SERVICE-01 (services API, unique index `services_business_name_uq`), UI-26 (appointment form), UI-23 (services screen) — all done.
- No migration, no new library, no new l10n keys.

### 🚫 Out of Scope

- Backfill of existing custom appointments into services.
- Updating an existing service's price or duration from an appointment.
- Reactivating inactive services (see Q-FB05-1).
- Any UI change in the form or «Xidmətlər» (no toast, no hint, no "save as service" checkbox).
- Online booking (always uses `serviceId`).
- Azerbaijani-specific case folding for İ/ı beyond PostgreSQL `lower()` (A6).
- Client picker from phone contacts (FB-06).
