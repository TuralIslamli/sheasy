## 🎫 TASK: [CLIENT-01] Implement clients auto-populated from appointments

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **M** · Updated 2026-12-22 (TECH-11 search details, TECH-47 / D-123 name rule)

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
3. `last_activity_at` = max(current, appointment `created_at`) on create; on status → `completed`, = max(current, `starts_at`). On status `completed` → `scheduled` or `no_show` (FB-13b, D-234) it is recomputed in the same transaction from what is left: max(`starts_at` of the client's last `completed` appointment, `created_at` of the client's last appointment); an appointment without a client changes nothing.
4. List: sort `last_activity_at` desc, then `name` asc; `page` ≥ 0 (default 0), `size` 1–100 (default 20).
5. Search `query` 1–60 UTF-16 code units (Bean Validation `@Size`: a character outside the Basic Multilingual Plane, e.g. an emoji, counts as 2, so 31 emoji → `400 VALIDATION_ERROR {field: query}`): the query is NFC-normalized first (names are stored in NFC). Then: if `query` has < 3 digits (counted after dropping one leading `0`), case-insensitive substring of `name` (`ILIKE`, `%` and `_` escaped; the whole `query`). If it has ≥ 3 digits and no letter: substring of `name` (the whole `query`) OR substring of `phone_number` digits (non-digits removed from query; one leading `0` is dropped first, so `055 111 22 33` finds `+994551112233` — D-71). If it has ≥ 3 digits **and** a letter, both must match (AND, D-128): the name part is the query with digits, `+`, `(` and `)` replaced by spaces, spaces collapsed, leading/trailing spaces and hyphens trimmed, matched as a substring of `name`; the digits are matched as a substring of `phone_number` as above. Other punctuation stays in the name part (`Aysel, 551` finds nothing). Examples: `Aysel 551` and `551 aysel` find «Aysel Quliyeva» `+994551212121` but not «Aysel» `+994709998877`; `Aysel (055) 121-21` finds «Aysel Quliyeva»; `Aysel 055` finds nothing (`55` after dropping `0` is < 3 digits, and no name contains `Aysel 055`); `a7b0c9` finds nothing (name part `a b c`). Search that ignores Azerbaijani diacritics and `I/ı` (`memmedova` finds `Məmmədova`) — TECH-07 (D-70), not in CLIENT-01.
6. Derived fields: `visitsCount` = count completed; `lastVisitAt` = max `startsAt` completed; `nextAppointmentAt` = min `startsAt` of scheduled with `startsAt > now`; `totalSpentAmount` = sum `priceAmount` completed (`"0.00"` if none); `currency = AZN`.
7. PATCH: `name` — client-name rule of release-1 §6.11 rule 9b (updated 2026-12-23, DOC-04; D-139, D-140; replaces the letters-only regex of D-123): NFC, whitespace collapse and trim, apostrophes → `'`; any visible characters (letters, digits, brackets, punctuation, emoji); an invisible character (U+200D only between two emoji, tag characters only in the flags of England, Scotland and Wales), five combining marks in a row, a lone surrogate or no visible character → `400 VALIDATION_ERROR {field: name, code: format}`; fewer than 2 visible characters → `too_short`; more than 60 code points → `too_long`; no `pattern` code; `phoneNumber` `^\+994[0-9]{9}$` or `null`; `notes` 0–1000 chars or `null` (U+200D and other `Cf` characters allowed). Phone used by another client of the same master → `409 CLIENT_PHONE_EXISTS` with `details.clientId`. The same name rule applies to `client.name` of a new appointment (field `client.name`, APPT-01) and to `clientName` of an online booking (BOOKING-02).
7a. Phone cleared (`phoneNumber: null`): the client keeps its history and has no phone. The number is free: another client may take it by PATCH, and the next appointment with that number links to whoever has it now — or, if nobody has it, creates a **new** client (rule 1), so the history of that person is split between two clients. Merging clients is not in R1.
8. Client appointments: sorted `startsAt` desc, paginated as rule 4.
9. Another master's client → `404 NOT_FOUND`.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `PATCH {phoneNumber:"0551112233"}`, then `400 VALIDATION_ERROR`.
- [ ] When `size = 101`, then `400 VALIDATION_ERROR`.
- [ ] When `PATCH {notes: 1001 chars}`, then `400 VALIDATION_ERROR`.
- [ ] When `PATCH {name: "Ley\u200Bla"}` (zero-width space) or `"\u3164"` (Hangul filler), then `400 VALIDATION_ERROR {field: name, code: format}`; when `PATCH {name: "Ays\u0065\u0301l"}` is sent, then `200` and the stored name is NFC (`Aysél`, one code point for `é`); when `notes` contain U+200D (emoji joiner), then `200`.
- [ ] When `query` is 31 emoji (62 UTF-16 code units), then `400 VALIDATION_ERROR {field: query}`; 30 emoji → `200`.

**Core Logic**
- [ ] When two appointments are created with the same phone and different names, then one client exists with the first name.
- [ ] When two appointments are created without phone and the same name, then two clients exist.
- [ ] When `query = "ley"`, then «Leyla Məmmədova» is returned; when `query = "111 22"`, then the client with `+994551112233` is returned.
- [ ] Given «Leyla» `+994551112233`, «Aysel» `+994707090909` and «Aysel Quliyeva» `+994551212121`, when `query = "Aysel 551"`, then only «Aysel Quliyeva» is returned (rule 5, D-128: name AND phone digits); when `query = "Leyla 999"` or `query = "a7b0c9"`, then nothing is returned.
- [ ] When «Leyla»'s phone is cleared by PATCH and a new appointment is created with that phone, then a new client is created and «Leyla» keeps her history (rule 7a); when «Aysel» takes the number by PATCH first, the new appointment links to «Aysel».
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
Manual client creation without an appointment; delete (CLIENT-02, `CLIENT-02-delete-client.md`); merge; import from contacts; tags.
