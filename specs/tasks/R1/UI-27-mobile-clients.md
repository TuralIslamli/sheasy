## 🎫 TASK: [UI-27] Mobile: Clients tab — list, search, detail

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M**

### Context
Clients are filled automatically from appointments (D-30). The master needs to find a client, see history and call.

### Figma reference
Not drawn (M9). HTML prototype by Aleksandra `docs/design/prototypes/mobile-r1/`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- List: search field, items (initials avatar, name, phone, «{n} vizit · son: 2 dekabr»), infinite scroll (20 per page).
- Empty (no clients): «Müştərilər qeydlərdən avtomatik əlavə olunur».
- Empty search: «Heç nə tapılmadı».
- Loading / error with retry.
- Detail: name, phone + «Zəng et» (`tel:`), visits, total spent (₼), next appointment, notes (editable), history list (appointments, newest first), «Redaktə et» (name, phone, notes).
- `409 CLIENT_PHONE_EXISTS` on edit → `err_client_phone_exists`.
- Light/dark.

### Components
`ClientsScreen`, `ClientListItem`, `ClientDetailScreen`, `ClientEditSheet`. Bottom Nav 4th slot = «Müştərilər» in R1 (D-41; Analytics comes in R2).

### Business rules
1. Search debounce 300 ms, min 1 char; digits search the phone.
2. Phone edit: `+994` + 9 digits or empty.
3. Tap on a history item opens the appointment detail (UI-25).

### Data
`GET /v1/clients`, `GET/PATCH /v1/clients/{id}`, `GET /v1/clients/{id}/appointments`.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `nav_clients` | Müştərilər | Клиенты | Clients |
| `clients_empty` | Müştərilər qeydlərdən avtomatik əlavə olunur | Клиенты добавляются автоматически из записей | Clients are added automatically from appointments |
| `search_empty` | Heç nə tapılmadı | Ничего не найдено | Nothing found |
| `client_visits` | {n} vizit | {n} визит(ов) | {n} visits |
| `client_last_visit` | son: {date} | последний: {date} | last: {date} |
| `client_total` | Ümumi məbləğ | Общая сумма | Total spent |
| `client_next` | Növbəti qeyd | Следующая запись | Next appointment |
| `client_notes` | Şərh (D-179; «Qeyd» stays the word for an appointment) | Заметки | Notes |
| `client_notes_empty` | Şərh yoxdur (D-179) | Заметок нет | No notes |
| `err_client_phone_exists` | Bu nömrə ilə başqa müştəri var | Клиент с этим номером уже есть | Another client has this number |

### ✅ Acceptance Criteria
- [ ] When the Clients tab opens, then the first page (20) loads; scrolling loads the next page.
- [ ] When «ley» is typed, then the request has `query=ley` after 300 ms.
- [ ] When «Zəng et» is tapped, then the dialer opens with the number.
- [ ] When a phone used by another client is saved, then `err_client_phone_exists`.
- [ ] Bottom Nav shows «Müştərilər» as the 4th item.

### Definition of Done
analyze clean; widget tests; golden for list item light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Manual add without appointment, delete, merge, WhatsApp button, import contacts.
