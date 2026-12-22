## 🎫 TASK: [FB-05] Save a custom service («Başqa xidmət») to the services list on appointment create

Owner: backend **Ilgar** (junior), review **Rufat** · mobile **Yuri** (junior), review **Ivan** · QA **Idrak** · Complexity: **S** · 2026-12-18 · Updated 2026-12-23 (DOC-04: names compared with `az_fold` since V6 (D-70, TECH-07); public page without cache, TECH-62 and TECH-65)
Addendum D-107 (2026-12-18): backend **Rufat**, mobile **Ivan** (Yuri may take the tile/sheet change, review Ivan), security review **Leyla**.
Source: Tural's feedback from the iPhone test; product decision by Nigar (backlog FB-05); **D-107** (Tural, on Leyla's review): an auto-saved service is hidden from the public booking page until the master turns it on.

### Context
A master who creates an appointment with «Başqa xidmət» (custom service name) expects to find that service in «Xidmətlər» next time. Today it is stored only as a snapshot on the appointment and never appears in the list, so the master types it again every time.

### User story
As a master, when I create an appointment with «Başqa xidmət», I want this service to be saved to my services with the price and duration I entered, so that next time I pick it with one tap; if I already have a service with that name, I do not want a duplicate. Because I sometimes type private notes there («Aysel xanım üçün», «endirimli»), clients must not see such a service online until I decide to show it.

### How it works today (observed in code, `main` 2026-12-18)
- Mobile (`apps/mobile/lib/features/appointment_form/presentation/appointment_form_sheet.dart`, UI-26): the chip «+ Başqa xidmət» sets `_custom = true`, `_serviceId = null` and shows the field «Xidmətin adı» (max 60). On create the body carries `serviceName` (trimmed) instead of `serviceId`, plus `durationMinutes` (picker 15–480, step 5) and `priceAmount` if entered. No offline queue: without network the form shows `err_network` and nothing is saved.
- Backend (`AppointmentService.create`, APPT-01 rule 2): without `serviceId` the request must carry `serviceName` (normalized by `PersonName.normalize`: whitespace collapsed incl. NBSP, trimmed, ‘ ’ ʼ → `'`; 1–60 chars) and `durationMinutes` (5–720, step 5); `priceAmount` defaults to `0.00`. The row in `appointments` gets `service_id = NULL` and the snapshot `service_name / duration_minutes / price_amount`. Nothing is written to `services`.
- Mobile «Xidmətlər» (UI-23, `service_edit_sheet.dart`, `service_tile.dart`): the switch «Online qeyddə göstər» is bound to `isActive`; the pill «Gizli» is shown for `isActive = false`. But `isActive = false` also removes the service from the appointment form (`appointment_form_sheet.dart`: chips only for `isActive` or the edited appointment's own service). So the switch already says «online» but does more.
- Public booking (`PublicMastersController`, `OnlineBookingWriter`): the page, the slots and the booking accept only `isActive` services; an inactive or unknown id → `404 SERVICE_NOT_FOUND`. Booking readiness (`ProfileRepository.hasActiveService`) needs ≥ 1 active service.
- `services` (SERVICE-01): name unique per business case-insensitively among non-deleted rows — index `services_business_name_uq ON services (business_id, az_fold(name)) WHERE deleted_at IS NULL` (migration V6; `az_fold` = lower case + Azerbaijani letters folded to Latin, D-70, TECH-07); duration `CHECK 15–480, step 5`; price 0–10000; `is_active` default true; list sorted by `created_at, id`; no count limit (D-45).

### Scope
- Backend: on `POST /v1/appointments` without `serviceId`, find-or-create the service in the same transaction and link the appointment to it.
- Mobile: refresh the services list after such a save.
- D-107: new column `services.public_visible` (migration `V2`); the auto-saved service gets `false`; public page, slots, booking and booking readiness use only services with `is_active AND public_visible`; field `publicVisible` in the API; the mobile switch «Online qeyddə göstər» and the pill «Gizli» move from `isActive` to `publicVisible`.
- Contract: `specs/api.openapi.yaml` 0.5.0 → **0.6.0** (new field `publicVisible`, no new error code); `specs/data-models.md` §7 (column, V2), §9 note on `service_id`; `specs/screens/M11-services.md`, `W1-booking-page.md`, `release-1.md` wording «active» → «active and shown online».

### Decision: where the service is created
**On the server, in the transaction of `POST /v1/appointments`** (recommended and chosen). Reasons:
- atomic: no service without an appointment (failed overlap / validation → nothing saved) and no appointment whose service silently failed;
- one request: no extra round-trip, no client-side handling of `409 SERVICE_NAME_EXISTS`, works the same for every client (mobile today, voice later);
- the per-business lock already taken by `AppointmentService.create` serialises parallel creates of the same business.
Rejected: mobile first calls `POST /v1/services`, then `POST /v1/appointments` — two requests, a service left behind when the second fails (e.g. `409 APPOINTMENT_OVERLAP` the master then cancels), duplicate-name handling on the client.

### Flow
1. Master: SHEASY → client → «+ Başqa xidmət» → «Saç boyama», 120 min, `80` → «Yadda saxla».
2. Mobile → `POST /v1/appointments` `{client…, serviceName:"Saç boyama", durationMinutes:120, priceAmount:"80", startsAt…}` (unchanged body).
3. Server, one transaction: lock business → validate → overlap check → find non-deleted service with the same name → none → insert service «Saç boyama», 120, 80.00, active, **not shown online** → insert appointment with `service_id` = new service → `201` with `serviceId` = new service id.
4. Mobile invalidates the services list; «Xidmətlər» shows «Saç boyama» with the pill «Gizli»; the next appointment form shows it as a chip. `sheasy.az/<slug>` does not show it.
5. Optional: master opens «Saç boyama» in «Xidmətlər» → turns on «Online qeyddə göstər» → `PATCH /v1/services/{id}` `{publicVisible:true}` → the pill disappears; the public page shows the service at its next load (no cache: `Cache-Control: no-store`, web `cache: 'no-store'`; TECH-62, TECH-65).

### Business Rules
1. Applies only to `POST /v1/appointments` (source `manual`) when `serviceId` is absent (or `null`). `PATCH /v1/appointments/{id}` and online bookings are unchanged (Out of Scope).
2. Name match: the normalized `serviceName` (APPT-01: `PersonName.normalize`, 1–60 chars) is compared with non-deleted services of the same business by `az_fold(name) = az_fold(:serviceName)` — exactly the rule of the unique index `services_business_name_uq`, so the check and the index never disagree. Active and inactive services both count; soft-deleted ones do not.
3. Match found → no service is created and the existing one is **not changed** (name, duration, price, `isActive` stay). The appointment gets `service_id` = that service; its snapshot keeps the values from the request (`serviceName` as typed after normalization, `durationMinutes`, `priceAmount` or `0.00`).
4. No match → a service is created with `name` = normalized `serviceName`, `duration_minutes` = request `durationMinutes`, `price_amount` = request `priceAmount` or `0.00`, `is_active = true`, **`public_visible = false`** (D-107), `created_at = updated_at = now` (so it is last in the list, SERVICE-01 rule 6). The appointment gets `service_id` = new id.
5. If `durationMinutes` is outside the service range (less than 15 or more than 480; the appointment allows 5–720) → no service is saved, the appointment is created as today with `service_id = NULL`. No error, no warning. (Mobile cannot send such a value: its picker is 15–480.)
6. Atomic: the service insert and the appointment insert are in one transaction. Any failure of the request (`400`, `404`, `409 APPOINTMENT_OVERLAP` without `allowOverlap`) leaves `services` unchanged. With `allowOverlap = true` the appointment and the service are both saved.
7. Concurrency (Leyla's review, same pattern as `ClientResolver.findOrCreate`): `findOrCreateForAppointment` makes **at most 2 attempts** of insert → select. Each attempt: `INSERT … ON CONFLICT (business_id, az_fold(name)) WHERE deleted_at IS NULL DO NOTHING` with a new UUID; update count 1 → done (created); no row → `findIdByName(businessId, name)` returns `Optional<UUID>`; present → done (linked); empty (the conflicting row was renamed or soft-deleted in between) → next attempt. After 2 empty attempts → `IllegalStateException` → `500 INTERNAL_ERROR`, transaction rolled back (nothing saved). `findIdByName` never throws on 0 rows (no `queryForObject`). Never catch `DuplicateKeyException` inside this transaction (PostgreSQL aborts the transaction). Parallel `POST /v1/services` with the same name therefore cannot fail the appointment.
8. Event: only when a service is inserted, one `domain_events` row `service.created` with `entity_id` = service id and `properties` exactly `{durationMinutes, priceAmount}` — same as SERVICE-01, no name (D-59). The existing `appointment.created` event is unchanged.
9. Free / Pro: no difference. There is no plan limit on the number of services (D-45: no commercial limits), so the auto-save never fails for a limit. If a plan limit on services is introduced later, the rule must be revisited (a reached limit must not block the appointment).
10. Isolation: lookup and insert are scoped by `business_id`; a service of another business with the same name is never matched.
11. Logging: the service name is not logged (as the appointment's `serviceName` today).
12. Mobile: after a successful create that was sent with `serviceName` (custom), invalidate `servicesProvider` so «Xidmətlər» and the next form show the service. No new UI, no new texts, no snackbar for the auto-save itself (visibility UI: rule 20).
13. Offline: unchanged — no offline queue; without network neither the appointment nor the service is saved and the form shows `err_network` (UI-26).
14. To change or remove the saved service the master uses «Xidmətlər» (UI-23: edit, show online, delete). Editing or deleting it never changes existing appointments (snapshot, SERVICE-01 rule 8).

**Public visibility (D-107)**

15. Column `services.public_visible boolean NOT NULL DEFAULT true`. Values: `true` for every service created by `POST /v1/services` (unless the request sends `publicVisible:false`) and for every service that existed before `V2`; `false` only for a service inserted by rule 4. Linking an existing service (rule 3) never changes its `public_visible`.
16. Public = `is_active AND public_visible AND deleted_at IS NULL`. Only public services are: listed in `GET /v1/public/masters/{slug}` `services`; accepted by `GET /v1/public/masters/{slug}/slots?serviceId=` and `POST /v1/public/masters/{slug}/bookings` `serviceId`. A non-public `serviceId` gets exactly the response of an inactive or unknown one: `404 SERVICE_NOT_FOUND`, same body, same message `Service not found`; the response never says the service exists or is hidden.
17. Booking readiness (`GET /v1/me` `booking.missing`, public `bookingAvailable`): the `services` item is missing when the business has no public service (rule 16). A master whose only services are hidden sees `services` in the checklist and the page shows «Usta hazırda online qeyd qəbul etmir».
18. Master side is not filtered by `public_visible`: `GET /v1/services` (with or without `active=true`), the appointment form, `POST/PATCH /v1/appointments` with `serviceId` work for hidden services exactly as for visible ones.
19. `publicVisible` is set only by the master: `POST /v1/services` (optional, default `true`) and `PATCH /v1/services/{serviceId}` (optional). `PATCH` with only `publicVisible` is valid (`minProperties: 1`). Changing it updates `updated_at` and does not change the list order (`created_at, id`). No event is written for `PATCH` (as today).
20. Mobile switch: «Online qeyddə göstər» in the service edit sheet controls `publicVisible` (it controlled `isActive` before). Mobile no longer writes `isActive`. «Gizli» pill and `text.secondary` name in the list: shown when `publicVisible = false` or `isActive = false`.
21. Migration `V2__services_public_visible.sql` (a new file; `V1` is already applied on Tural's test Mac, editing it would fail Flyway checksum validation):
    ```sql
    ALTER TABLE services ADD COLUMN public_visible boolean NOT NULL DEFAULT true;
    -- The mobile switch «Online qeyddə göstər» moves from is_active to public_visible (FB-05, D-107):
    -- a service the master switched off stays hidden online and comes back to the appointment form.
    UPDATE services SET public_visible = false, is_active = true WHERE NOT is_active;
    ```
22. No cache (TECH-62, TECH-65): the API answers the public profile with `Cache-Control: no-store` and the web server fetches it with `cache: 'no-store'`, so the next page load shows the new list. A client who loaded the page before the change and books the hidden service gets `404 SERVICE_NOT_FOUND` (rule 16), so a hidden service can never be booked.
23. Free / Pro: no difference for `publicVisible`.
24. Logging and events: `publicVisible` is not PII; the service name is still never logged; the `service.created` event properties stay exactly `{durationMinutes, priceAmount}`.

### ⚠️ Discrepancies / Open Questions
- **Q-FB05-1 — closed by D-107 (Tural):** the auto-saved service is hidden from the public page (`public_visible = false`) and stays in the appointment form. `is_active` cannot be reused: an inactive service disappears from the form.
- **⚠️ Assumption (needs confirmation, Nigar's zone) — Q-FB05-3: the existing switch is reused, not a second one added.** The edit sheet already has the switch «Online qeyddə göstər» (UI-23), bound to `isActive`, which also hides the service from the appointment form. Adding a second switch with the same meaning would give two «show online» switches. **Recommendation (chosen):** bind the existing switch to `publicVisible` (rule 20) and keep its approved text «Online qeyddə göstər» (not the new wording «Onlayn qeydiyyatda göstər» — «Online qeyd» is used across the app); update only the sub-line so it says the service stays in the form. Consequence: mobile has no control for `isActive` any more; the `V2` migration turns every inactive service into `active + hidden online` (rule 21), which is what the switch promised to the master. `isActive` stays in the API (and in the public filter) for compatibility. Alternative: two switches «Aktiv» + «Online qeyddə göstər» — more UI and texts, no user need found.
- **⚠️ Assumption (needs confirmation) — Q-FB05-4: migration `V2`, not an in-place edit of `V1`.** data-models §16 says «rewrite V1 in place, no V2», but `V1` is now applied on Tural's Mac with his test data; an in-place edit would stop the backend at start (Flyway checksum). **Recommendation (chosen):** `V2__services_public_visible.sql`; from now on schema changes go to new migrations.
- **Q-FB05-5 — readiness (rule 17).** If all services are hidden, online booking is «not ready» and the checklist shows «services». Recommended and chosen; otherwise the page would say «accepting bookings» with an empty list.
- **⚠️ Assumption (needs confirmation) — Q-FB05-2: only create, not edit.** Tural's case is «при записи». Switching an existing appointment to «Başqa xidmət» via edit (`PATCH`) does not save a service in this task. **Recommendation:** keep it so; add later if Tural asks.
- **Matching:** `az_fold` (V6, TECH-07): case and the Azerbaijani letters `İ I ı Ə ə Ş ş Ç ç Ğ ğ Ö ö Ü ü` are folded, so «Saç Boyama», «saç boyama» and «sac boyama» are one service, the same as the SERVICE-01 unique index. Known limitation (not new): apostrophe variants: the appointment name maps ‘ ’ ʼ to `'`, `POST /v1/services` does not, so «Qaş’a» created in «Xidmətlər» and «Qaş’a» typed in the form are two services. Not fixed here.
- Nigar's instruction not to edit `docs/product/*`: these questions are listed in the report for Nigar instead of `open-questions.md`.

### ✅ Acceptance Criteria
**Core Logic**
- [ ] AC1 — Given no service «Saç boyama», when `POST /v1/appointments` with `serviceName:"Saç boyama"`, `durationMinutes:120`, `priceAmount:"80"` and no `serviceId`, then `201`, the response `serviceId` is not null, and `GET /v1/services` contains exactly one service with that `id`, `name:"Saç boyama"`, `durationMinutes:120`, `priceAmount:"80.00"`, `isActive:true`, `publicVisible:false`, last in the list.
- [ ] AC2 — Given no matching service, when `serviceName` is sent without `priceAmount`, then the new service has `priceAmount:"0.00"`.
- [ ] AC3 — Given service «Manikür» 60 min `30.00`, when each of `"manikür"`, `"  Manikür  "`, `"Manikür\u00A0"` and `"MANIKÜR"` is sent as `serviceName` with 90 min `45`, then `201`, `serviceId` = the id of «Manikür», the service count does not change, and «Manikür» still has 60 min `30.00`; the appointment has `serviceName` as sent after normalization, `durationMinutes:90`, `priceAmount:"45.00"`.
- [ ] AC4 — Given an inactive service «Eski», when `serviceName:"eski"` is sent, then no service is created, `serviceId` = id of «Eski», and «Eski» stays `isActive:false`.
- [ ] AC4a — Given a service «Manikür» with `publicVisible:true`, when `serviceName:"manikür"` is sent, then it is linked and stays `publicVisible:true` (rule 15: linking never hides a visible service).
- [ ] AC5 — Given a soft-deleted service «Silinmiş», when `serviceName:"Silinmiş"` is sent, then a new service «Silinmiş» is created and linked (the deleted one is not reused).
- [ ] AC6 — Given another business has «Pedikür», when this master sends `serviceName:"Pedikür"`, then a service is created in this master's business; the other business's service is unchanged and never linked.
- [ ] AC7 — When `serviceName` is sent with `durationMinutes` 5, 10 or 485 (allowed for appointments), then `201`, the response `serviceId` is null and no service is created.
- [ ] AC8 — When `serviceName` is sent with `durationMinutes` 15 and, separately, 480, then the service is created with that duration.
- [ ] AC9 — When `serviceId` of an existing service is sent (with or without `serviceName` override), then no service is created or changed (APPT-01 rule 2 as before).
- [ ] AC10 — When a custom service is created, then exactly one `domain_events` row `service.created` with `entity_id` = new service id and `properties` exactly `{durationMinutes, priceAmount}` exists; when an existing service is linked (AC3/AC4) or no service is saved (AC7), no `service.created` row is written.

**Error Handling / Atomicity**
- [ ] AC11 — Given an appointment overlapping the slot, when a custom-service create is sent without `allowOverlap`, then `409 APPOINTMENT_OVERLAP` and no service is created; when resent with `allowOverlap:true`, then `201` and exactly one service is created.
- [ ] AC12 — When a custom-service create fails with `400 VALIDATION_ERROR` (e.g. `startsAt` missing) or `404 CLIENT_NOT_FOUND`, then no service is created.
- [ ] AC13 — When 10 parallel `POST /v1/appointments` with `serviceName:"Yeni"` (different free slots) and 1 parallel `POST /v1/services` `name:"yeni"` run for one business, then all appointment requests return `201`, exactly one non-deleted service with `az_fold(name) = 'yeni'` exists, and every appointment's `serviceId` equals its id; `POST /v1/services` returns `201` or `409 SERVICE_NAME_EXISTS`.

- [ ] AC13a — Given `ServiceRepository.findIdByName` stubbed to return `Optional.empty()` after a conflicting insert, when a custom-service create runs, then the insert → select is tried exactly 2 times, the request returns `500 INTERNAL_ERROR`, and neither a service nor an appointment is saved; when the second attempt inserts, then `201` (unit test of `findOrCreateForAppointment` with a mocked repository).
- [ ] AC13b — `ServiceRepository.findIdByName` returns `Optional<UUID>`; for 0 rows it returns `Optional.empty()` and does not throw (repository test).

**Public visibility (D-107)**
- [ ] AC20 — Given a service auto-saved by AC1, when `GET /v1/public/masters/{slug}` (booking otherwise ready, another visible service exists), then `200` and `services` does not contain its `id`.
- [ ] AC21 — Given the same hidden service, when `GET /v1/public/masters/{slug}/slots?serviceId=<id>&from=<today>&to=<today>` and when `POST /v1/public/masters/{slug}/bookings` with `serviceId:<id>` (otherwise valid), then both return `404 SERVICE_NOT_FOUND`; status, `code` and `message` are byte-equal to the responses for an inactive service and for a random UUID; no appointment, client or `online_bookings` row is created.
- [ ] AC22 — Given the hidden service, when `PATCH /v1/services/{id}` `{publicVisible:true}`, then `200` with `publicVisible:true`, `isActive:true`, unchanged `name/durationMinutes/priceAmount/createdAt`; then `GET /v1/public/masters/{slug}` (bypassing cache) lists it at its `createdAt` position, slots return `200`, and a booking on a free slot returns `201`.
- [ ] AC23 — When `PATCH /v1/services/{id}` `{publicVisible:false}` on a visible service, then it disappears from the public list and AC21 applies to it.
- [ ] AC24 — When `POST /v1/services` without `publicVisible`, then `201` with `publicVisible:true` and the service is in the public list (as before D-107); with `publicVisible:false` → `201`, `publicVisible:false`, not in the public list.
- [ ] AC25 — When `POST /v1/services` or `PATCH` sends `publicVisible` that is not a boolean (`"yes"`, `1`, `null`), then `400 VALIDATION_ERROR` with `details` field `publicVisible`.
- [ ] AC26 — Given the business's only services are hidden (`publicVisible:false`), then `GET /v1/me` has `booking.missing` containing `services`, `GET /v1/public/masters/{slug}` has `bookingAvailable:false` and `services: []`; after one is shown (`publicVisible:true`) `services` is gone from `missing`.
- [ ] AC27 — Given a hidden service, when `GET /v1/services` and `GET /v1/services?active=true`, then it is listed with `publicVisible:false`; when `POST /v1/appointments` with its `serviceId`, then `201` (master side not filtered, rule 18).
- [ ] AC28 — Migration: given a database at `V1` with services A (`is_active=true`) and B (`is_active=false`), when `V2` runs, then A is `is_active=true, public_visible=true` and B is `is_active=true, public_visible=false`; the backend starts on a database where `V1` was applied before (no checksum error).

**Security**
- [ ] AC14 — When a custom service is created, then no log line contains the service name (extend `AppointmentsLoggingTest`).
- [ ] AC29 — Isolation: given business A with hidden service S, when business B sends `PATCH /v1/services/<S.id>` `{publicVisible:true}`, then `404 NOT_FOUND` and S stays hidden; `GET /v1/public/masters/<slug of B>/slots?serviceId=<S.id>` → `404 SERVICE_NOT_FOUND`.
- [ ] AC30 — No public response (`getPublicMaster`, `getPublicSlots`, `createPublicBooking`, including error bodies and `details`) contains `publicVisible`, `isActive` or the name of a hidden service.

**API Contract**
- [ ] AC15 — Request and response schemas of `POST /v1/appointments` are unchanged; no new error code; `specs/api.openapi.yaml` 0.6.0 describes the behaviour in `createAppointment`, `Appointment.serviceId`, `Service.publicVisible` (required in the response), `CreateServiceRequest.publicVisible` (default `true`), `UpdateServiceRequest.publicVisible`, `PublicMaster.services`; the springdoc-generated contract matches (contract test).

**Mobile**
- [ ] AC16 — Given the form with «+ Başqa xidmət» → «Saç boyama», when the save succeeds, then `servicesProvider` is invalidated; opening a new appointment form shows the chip «Saç boyama» (widget test with a mocked repository returning the new service on the second `list()`).
- [ ] AC17 — Given the form with a service chip from the list, when the save succeeds, then `servicesProvider` is not invalidated (no extra request).
- [ ] AC18 — Given the saved appointment (now with `serviceId`), when it is opened for edit, then the chip «Saç boyama» is selected and «Xidmətin adı» is hidden (existing UI-26 behaviour for a listed service).
- [ ] AC19 — Given no network, when the master saves with «Başqa xidmət», then `err_network` is shown and nothing is saved (unchanged).
- [ ] AC31 — Given a service with `publicVisible:false` (any `isActive`), when «Xidmətlər» is shown, then its row has the pill «Gizli» and the name in `text.secondary`; the screen-reader label ends with «, Gizli»; a service with `publicVisible:true` and `isActive:true` has no pill.
- [ ] AC32 — Given a hidden service, when its edit sheet opens, then the switch «Online qeyddə göstər» is off; when the master turns it on and saves, then exactly `PATCH /v1/services/{id}` with body `{"publicVisible":true}` is sent (no `isActive`), the sheet closes and the pill disappears.
- [ ] AC33 — When a new service is created in the sheet with the switch untouched, then the request body has `publicVisible:true` and no `isActive`.
- [ ] AC34 — The sub-line under the switch reads `service_visible_sub` in AZ/RU/EN (table below); the switch title stays `service_visible`.
- [ ] AC35 — Given a hidden service, when the appointment form opens, then its chip is shown and selectable (form filters only by `isActive`, unchanged).

### Tests
**Backend (Ilgar)** — in `AppointmentsApiTest` / new `AppointmentsCustomServiceTest`, Testcontainers PostgreSQL:
- AC1–AC10 as API tests; AC11–AC12 atomicity; AC13 in `AppointmentsConcurrencyTest` style (latch, threads).
- Update existing tests that assert `serviceId` is null for a custom service: `aCustomServiceHasNoServiceIdAndTheDefaultPriceIsZero` (now: not null, service exists with `0.00`). `aNewServiceReappliesItsDefaults…AndNullMakesItCustom` stays valid (PATCH `serviceId:null` still gives null).
- Check tests that count services or list public services after creating custom-service appointments (`ServicesApiTest`, `PublicMastersApiTest`, `AppointmentsIsolationTest`, `AppointmentsQaBoundaryTest`, `BookingPushTest`): custom appointments now add services — adjust fixtures, not the rule.
**Backend, D-107 (Rufat)** — AC20–AC30 in `PublicMastersApiTest`, `PublicBookingApiTest` (or the existing booking test class), `ServicesApiTest`, `ProfileReadinessTest`/`MeApiTest`; AC13a unit test; AC28 as a Flyway test (migrate to `V1`, insert rows, migrate to `V2`). Update `ServicesApiTest` expectations for the new response field.
**Mobile (Yuri)** — `test/features/appointment_form/appointment_form_test.dart`: AC16, AC17 (count calls to `ServicesRepository.list()`), AC18, AC35.
**Mobile, D-107 (Ivan / Yuri)** — `test/features/services/…`: AC31–AC34; golden of the list item: states «visible» and «hidden» (was active/inactive), light + dark, AZ.

### Mobile UI (D-107) — no new design
- Reuse the existing row (`service_tile.dart`) and pill «Gizli» (`service_hidden_badge`, same tokens as today); only its condition changes to `!publicVisible || !isActive`.
- Reuse the existing `SwitchListTile` in `service_edit_sheet.dart`; bind it to `publicVisible`.
- Texts: `service_visible` unchanged; `service_visible_sub` new text:

| Key | AZ | RU | EN |
|---|---|---|---|
| `service_visible` (unchanged) | Online qeyddə göstər | Показывать в онлайн-записи | Show in online booking |
| `service_visible_sub` (changed) | Söndürsəniz, müştərilər onu görməyəcək. Qeyd formasında qalır. | Если выключить, клиенты её не увидят. В форме записи она останется. | If off, clients won't see it. It stays in the appointment form. |
| `service_hidden_badge` (unchanged) | Gizli | Скрыта | Hidden |

### Implementation notes
- Backend: in `AppointmentService.create`, when `input.serviceId() == null` and `15 ≤ duration ≤ 480`, call a new `ServiceCatalogService.findOrCreateForAppointment(businessId, actorUserId, name, duration, price)` (`@Transactional(propagation = MANDATORY)`) after the overlap check and before `repository.insert`; pass the returned id as `serviceId`. `ServiceRepository`: `insertIfAbsent(...)` with `ON CONFLICT … DO NOTHING` and `public_visible = false` (rules 4, 7) and `Optional<UUID> findIdByName(businessId, name)` with `az_fold(name) = az_fold(?) AND deleted_at IS NULL` (since V6, TECH-07) via `queryForList(...).stream().findFirst()`; the 2-attempt loop as in `ClientResolver.findOrCreate`.
- Backend, D-107 (Rufat): `V2__services_public_visible.sql` (rule 21); `ServiceView` + `publicVisible`; `COLUMNS`, `insert`, `update` (`COALESCE(?, public_visible)`); `ServiceRequest`/`ServiceResponse` + `publicVisible` (create default `true`); `PublicMastersController.master` and `.slots` and `OnlineBookingWriter.create`: filter `ServiceView::active` → `s.active() && s.publicVisible()` (one helper on `ServiceView`, e.g. `isPublic()`); `ProfileRepository.hasActiveService` SQL adds `AND public_visible`.
- Mobile, D-107: `api_models.dart` `ServiceModel` + `required bool publicVisible` (regenerate freezed/json); `mock_adapter.dart` adds `'publicVisible'`; `service_edit_sheet.dart` `_active` → `_visible` bound to `publicVisible`, create/patch send `publicVisible`, never `isActive`; `service_tile.dart` hidden = `!s.publicVisible || !s.isActive`; `.arb` (AZ/RU/EN) `service_visible_sub`.
- Web (Fidan): no code change in this task — the API filters. Updated 2026-12-23, observed in candidate 4 (`BookingFlow.tsx`, `TimeStep.tsx`): a `404 SERVICE_NOT_FOUND` on slots or booking (the service was hidden or deactivated after the page was loaded) takes the client back to step 1 with the reloaded services and the banner `errors.service_unavailable` «Bu xidmət artıq mövcud deyil. Başqa xidmət seçin».
- Mobile: in `_save`, after a successful create with `_custom == true`, add `ref.invalidate(servicesProvider)` next to `ref.invalidate(appointmentsProvider)`. Nothing else.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | `/v1/appointments` | Yes (Bearer) |
| GET | `/v1/services` (new response field `publicVisible`) | Yes (Bearer) |
| POST | `/v1/services` (optional `publicVisible`, default `true`) | Yes (Bearer) |
| PATCH | `/v1/services/{serviceId}` (optional `publicVisible`) | Yes (Bearer) |
| GET | `/v1/public/masters/{slug}` (filter) | No |
| GET | `/v1/public/masters/{slug}/slots` (filter) | No |
| POST | `/v1/public/masters/{slug}/bookings` (filter) | No |
| GET | `/v1/me` (readiness rule 17) | Yes (Bearer) |

### 📎 Dependencies
APPT-01, SERVICE-01, UI-23, UI-26, BOOKING-01, PROFILE readiness (all done). D-45 (no commercial limits), D-59 (event properties without names), D-107 (auto-saved service hidden online). Leyla's review of PR #137 (2-attempt find-or-create, `Optional` lookup).

### 🚫 Out of Scope
- `PATCH /v1/appointments/{id}` with a custom name (Q-FB05-2).
- Online bookings (always use an existing service).
- Updating an existing service's price or duration from the appointment.
- A snackbar or other notice «added to services»; an «don't save» toggle in the form.
- Matching names across apostrophe variants or `İ/i` (known limitation, TECH-07).
- A separate mobile control for `isActive` (Q-FB05-3).
- Showing hidden services to the master on the public page preview; a «shown online» filter in «Xidmətlər».
- A notice or snackbar «saved and hidden from clients» after the appointment save.
- Pushing a change to a page that is already open in a client's browser (rule 22: the next load or the booking answer shows it).
- Web code changes (W1): none required; a dedicated web state for `SERVICE_NOT_FOUND` (today: generic error banner).
