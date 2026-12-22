## 🎫 TASK: [UI-26] Mobile: create and edit appointment (SHEASY tap)

Owner: **Ivan** (senior) · Complexity: **L**

### Context
SHEASY tap opens the manual appointment form (PRD F-05). Today it is a stub sheet «Bu ekran tezliklə hazır olacaq». R1 makes it real.

### Figma reference
Not drawn (M4). HTML prototype by Aleksandra `docs/design/prototypes/mobile-r1/` + `specs/screens/M4-new-appointment.md`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Create / Edit (prefilled), saving, validation errors, overlap dialog, error.
- Client field: search existing (`GET /v1/clients?query=`, debounce 300 ms) or «Yeni müştəri» with name + optional phone.
- Service field: active services list + «Başqa xidmət» (custom name; saved to «Xidmətlər» by the server on create — [FB-05](FB-05-custom-service-autosave.md)).
- Date, start time (5-min step), duration (prefilled from service, editable), price (prefilled, editable), notes (≤ 500).
- Long-press (2 s) behaviour unchanged (Free stub).
- Light/dark.

### Components
`AppointmentFormSheet`, `ClientPicker`, `ServicePicker`, reused `DurationPicker`, `MoneyField`.

### Business rules
1. Create body: `clientId` or `client{name, phoneNumber?}`, `serviceId` or `serviceName`+`durationMinutes`, `priceAmount`, `startsAt` (Asia/Baku → UTC), `notes`.
2. `409 APPOINTMENT_OVERLAP` → dialog `appt_overlap_confirm` «Yenə də saxla» (resend with `allowOverlap: true`) / «Geri».
3. Edit only for scheduled; `PATCH` sends changed fields only.
4. Client phone: `+994` + 9 digits, optional; landlines allowed.
5. After save: calendar day of the appointment is shown and refreshed.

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
| `appt_notes` | Qeyd | Заметка | Note |
| `appt_save_anyway` | Yenə də saxla | Всё равно сохранить | Save anyway |
| `back` | Geri | Назад | Back |

### ✅ Acceptance Criteria
- [ ] When an existing client and a service are picked, then `POST` has `clientId`, `serviceId`, no `client`.
- [ ] When a new client without phone is entered, then `client.phoneNumber` is absent and save succeeds.
- [ ] When a service is picked, then duration and price prefill from it and remain editable.
- [ ] When overlap is returned, then the dialog appears; «Yenə də saxla» resends with `allowOverlap: true`.
- [ ] Date 2026-12-02 time 10:00 is sent as `2026-12-02T06:00:00Z`.
- [ ] Editing a completed appointment is not possible (no «Redaktə et»).

### Definition of Done
analyze clean; widget tests (create, edit, overlap, validation); golden for form light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Voice/STT; recurring appointments; SMS to client.
