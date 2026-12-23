## 🎫 TASK: [UI-23] Mobile: services and prices screen (Settings → «Xidmətlər»)

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M** · Updated 2026-11-29 (D-45: no service limit)

### Context
Masters set up what clients can book online and what they pick when creating an appointment (D-30).

### Figma reference
Not drawn (M11 Settings sub-screen). HTML prototype by Aleksandra `docs/design/prototypes/mobile-r1/`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- List: services (name, «45 dəq · 30 ₼», inactive badge «Gizli»), «+ Xidmət əlavə et».
- Empty: «Hələ xidmət yoxdur» + «İlk xidməti əlavə edin» button.
- Loading (skeleton), error with retry.
- Edit sheet: name, duration picker (15–480, step 5; quick chips 30/45/60/90/120), price (AZN, decimal keyboard, up to 2 decimals), switch «Online qeyddə göstər» (`isActive`), «Sil» with confirm.
- Light/dark.

### Components
`ServicesScreen`, `ServiceEditSheet`, `DurationPicker`, `MoneyField`.

### Business rules
1. Validation as API: name 1–60, duration 15–480 step 5, price 0–10000 with ≤ 2 decimals.
2. `409 SERVICE_NAME_EXISTS` → error under name.
3. Delete confirm: «Xidmət silinsin? Mövcud qeydlər dəyişməyəcək».
4. Price formatting `30 ₼` / `30,50 ₼` (D-23 «6 290 ₼» grouping).

### Data
`GET/POST /v1/services`, `PATCH/DELETE /v1/services/{id}`; mocks under `USE_MOCKS`.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `services_title` | Xidmətlər | Услуги | Services |
| `service_add` | Xidmət əlavə et | Добавить услугу | Add service |
| `services_empty` | Hələ xidmət yoxdur | Услуг пока нет | No services yet |
| `service_name` | Xidmətin adı | Название услуги | Service name |
| `service_duration` | Müddət | Длительность | Duration |
| `service_price` | Qiymət | Цена | Price |
| `service_visible` | Online qeyddə göstər | Показывать в онлайн-записи | Show in online booking |
| `service_hidden_badge` | Gizli | Скрыта | Hidden |
| `service_delete_title` (TECH-103; replaces `service_delete_confirm`) | Xidmət silinsin? | Удалить услугу? | Delete this service? |
| `service_delete_body` (TECH-103) | Mövcud qeydlər dəyişməyəcək. | Существующие записи не изменятся. | Existing appointments will not change. |
| `err_service_exists` | Bu adda xidmət artıq var | Услуга с таким названием уже есть | A service with this name already exists |

### ✅ Acceptance Criteria
- [ ] When a service «Pedikür», 60, `45` is saved, then the list shows «Pedikür · 1 saat · 45 ₼».
- [ ] When price `10,555` is typed, then input stops at 2 decimals.
- [ ] When a duplicate name is saved, then `err_service_exists` under the name field.
- [ ] When `isActive` is off, then the item shows «Gizli».
- [ ] When 60 services exist, then the add button is still enabled and a 61st can be created (no limit, D-45).
- [ ] Delete asks for confirmation and removes the item.

### Definition of Done
analyze clean; widget tests; golden for list item (active/inactive) light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Reordering, categories, photos.
