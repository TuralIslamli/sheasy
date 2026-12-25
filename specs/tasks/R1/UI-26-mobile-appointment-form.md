## 🎫 TASK: [UI-26] Mobile: create and edit appointment (SHEASY tap)

Owner: **Ivan** (senior) · Complexity: **L** · Updated 2026-12-23 (DOC-04: empty price D-175, note label «Şərh» D-179, price of a completed appointment D-146) · Updated 2026-12-23 (TECH-69 batch 5: the form stays locked until the overlap dialog is answered, CAND4-2, D-189, D-192, D-197; client at edit, AUD-05) · Updated 2026-12-23 (TECH-56: a new client at edit)

### Context
SHEASY tap opens the manual appointment form (PRD F-05). Today it is a stub sheet «Bu ekran tezliklə hazır olacaq». R1 makes it real.

### Figma reference
Not drawn (M4). HTML prototype by Aleksandra `docs/design/prototypes/mobile-r1/` + `specs/screens/M4-new-appointment.md`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Create / Edit (prefilled), saving, validation errors, overlap dialog, error.
- Client field: search existing (`GET /v1/clients?query=`, debounce 300 ms) or «Yeni müştəri» with name + optional phone.
- Service field: active services list + «Başqa xidmət» (custom name; saved to «Xidmətlər» by the server on create — [FB-05](FB-05-custom-service-autosave.md)).
- Date, start time (5-min step), duration (prefilled from service, editable), price (prefilled, editable, required — rule 6), notes (≤ 500).
- Long-press (2 s) behaviour unchanged (Free stub).
- Light/dark.

### Components
`AppointmentFormSheet`, `ClientPicker`, `ServicePicker`, reused `DurationPicker`, `MoneyField`.

### Business rules
1. Create body: `clientId` or `client{name, phoneNumber?}`, `serviceId` or `serviceName`+`durationMinutes`, `priceAmount`, `startsAt` (Asia/Baku → UTC), `notes`.
2. `409 APPOINTMENT_OVERLAP` → dialog `appt_overlap_confirm` «Yenə də saxla» (resend with `allowOverlap: true`) / «Geri». The dialog body is the time, client and service of the first appointment in `details.conflicts`, loaded with `GET /v1/appointments/{id}`; without `details.conflicts` the dialog has no body and nothing is loaded. The form stays locked as while saving (CAND4-1) from «Saxla» until the master answers the dialog (CAND4-2, D-189): «Saxla» inactive, fields read-only, system Back, a tap outside the sheet and ✕ do nothing, so the dialog opens once. «Yenə də saxla» → exactly one more request with `allowOverlap: true`, the form stays locked until it answers. «Geri», a tap outside the dialog or system Back → no request, the form is unlocked with the input kept. The conflicting appointment does not load (no answer, a server error, an unreadable answer or another exception) → the dialog still opens (D-197) with the time only, e.g. «10:00 – 10:45» (Baku time from `details.conflicts[0].startsAt` / `endsAt`), without the client and the service; the form stays locked until it is answered. At the start of saving an open time wheel or duration picker closes, and a late phone-contact search answer does not replace the selected client (CAND4-2). The «Yenə də saxla» button text is `text.onAccent`. Same for create and edit. A server key against a repeated create is not in R1 (D-192, TECH-70 after R1).
3. Edit only for scheduled; `PATCH` sends changed fields only. A completed appointment is not edited in this form: only its price changes, through «Məbləği dəyiş» (FB-13, D-146). The client can be replaced as at create (TECH-56, [spec](TECH-56-edit-appointment-new-client.md)): by an existing client (`clientId`) or a new one (`client{name, phoneNumber?}`), never both; an unchanged client is not sent. The search list ends with «Yeni müştəri: «{query}»», and a phone-book contact that is not a client yet opens the new-client card. A phone that already belongs to a client links that client and keeps its name, as at create. The note `appt_edit_existing_only` (AUD-05) is removed.
4. Client phone: `+994` + 9 digits, optional; landlines allowed.
5. After save: calendar day of the appointment is shown and refreshed.
6. Price is required, at create and at edit (D-175): an empty price field → `err_price_required` «Qiymət daxil edin» under the field after the master leaves it or taps «Saxla» (not while typing), field border `status.error`, «Saxla» sends nothing. `0 ₼` is entered explicitly, also for «Başqa xidmət», whose price field starts empty (before D-175 an empty field there meant 0 ₼). A price erased at edit is a change: closing the sheet asks «Dəyişikliklər saxlanılmasın?» (D-156). The service form and the price sheet of FB-13 work the same way.

### Data
`POST /v1/appointments`, `PATCH /v1/appointments/{id}`, `GET /v1/clients`, `GET /v1/services?active=true`.

### Localization
`appt_overlap_confirm` (release-1 §9), plus:
| Key | AZ | RU | EN |
|---|---|---|---|
| `appt_new` | Yeni qeyd | Новая запись | New appointment |
| `appt_edit` | Qeydi redaktə et | Редактировать запись | Edit appointment |
| `appt_client` | Müştəri | Клиент | Client |
| `appt_new_client` | Yeni müştəri | Новый клиент | New client |
| `appt_service` | Xidmət | Услуга | Service |
| `appt_other_service` | Başqa xidmət | Другая услуга | Other service |
| `appt_date` | Tarix | Дата | Date |
| `appt_time` | Vaxt | Время | Time |
| `appt_notes` | Şərh (D-179; «Qeyd» stays the word for an appointment) | Заметка | Note |
| `err_price_required` | Qiymət daxil edin | Укажите цену | Enter a price |
| `appt_save_anyway` | Yenə də saxla | Всё равно сохранить | Save anyway |
| `back` | Geri | Назад | Back |

### ✅ Acceptance Criteria
- [ ] When an existing client and a service are picked, then `POST` has `clientId`, `serviceId`, no `client`.
- [ ] When a new client without phone is entered, then `client.phoneNumber` is absent and save succeeds.
- [ ] When the client is replaced by a new one at edit, then `PATCH` has `client` and no `clientId`; the note `appt_edit_existing_only` is not shown (TECH-56).
- [ ] When a service is picked, then duration and price prefill from it and remain editable.
- [ ] When overlap is returned, then the dialog appears; «Yenə də saxla» resends with `allowOverlap: true`.
- [ ] When overlap is returned at create or edit, then until the dialog is answered a second «Saxla», system Back, a tap outside the sheet and ✕ do nothing; one «Yenə də saxla» gives exactly one request with `allowOverlap: true`; «Geri» unlocks the form with the input kept (CAND4-2, `overlap_lock_test.dart`).
- [ ] When the conflicting appointment fails to load (500, no answer, an unreadable answer), then the dialog opens with «10:00 – 10:45» only, without the client name; «Geri» unlocks the form with the input kept; «Yenə də saxla» sends one request with `allowOverlap: true` (CAND4-2, D-197).
- [ ] Date 2026-12-02 time 10:00 is sent as `2026-12-02T06:00:00Z`.
- [ ] Editing a completed appointment is not possible (no «Redaktə et»); its price changes only through «Məbləği dəyiş» (FB-13).
- [ ] When the price field is erased at create or edit and the master leaves the field or taps «Saxla», then `err_price_required` is shown, «Saxla» sends no request.
- [ ] When «0» is entered, then `"priceAmount": "0.00"` is sent at create and at edit.
- [ ] When «Başqa xidmət» is chosen, then the price field is empty and «Saxla» requires a price; `0` is accepted.
- [ ] AZ: the notes field label is «Şərh»; RU «Заметка», EN «Note».

### Definition of Done
analyze clean; widget tests (create, edit, overlap, validation); golden for form light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Voice/STT; recurring appointments; SMS to client.
