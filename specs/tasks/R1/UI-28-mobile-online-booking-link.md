## 🎫 TASK: [UI-28] Mobile: «Online qeyd» screen — share link, readiness, slug, settings

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M**

### Context
The point of R1: the master shares `{WEB_DOMAIN}/<slug>` and gets bookings (D-29). The screen guides the master to readiness.

### Figma reference
Not drawn. HTML prototype by Aleksandra `docs/design/prototypes/online-booking/`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Ready: link card `{publicUrl}` with «Kopyala» and «Paylaş», switch «Online qeyd aktivdir», buffer picker (0/5/10/15/20/30 dəq), «Linki dəyiş».
- Not ready: checklist from `bookingReadiness.missing` with shortcuts: `display_name` → name edit, `services` → UI-23, `working_hours` → UI-24, `booking_disabled` → switch.
- Push disabled warning (`push_disabled_warning` + «Ayarları aç»).
- Slug edit sheet: input with live availability (debounce 400 ms) — available ✓ / `invalid` / `reserved` / `taken`; save; `429 SLUG_CHANGE_LIMIT` → `err_slug_limit`.
- Light/dark.
- Entry points: Settings → «Online qeyd»; Home banner «Online qeyd linkinizi paylaşın» while no online bookings exist ⚠️ (Aleksandra/Nigar may drop).

### Components
`OnlineBookingScreen`, `ReadinessChecklist`, `ShareLinkCard`, `SlugEditSheet`, `BufferPicker`.

### Business rules
1. Share text: AZ «Mənə online yazılın: {publicUrl}» · RU «Запишитесь ко мне онлайн: {publicUrl}» · EN «Book with me online: {publicUrl}».
2. Slug input lower-cases, allows `a–z 0–9 -`, 3–30.
3. Info under slug field: «Köhnə link də işləyəcək».
4. First open triggers the push permission pre-prompt (UI-29).

### Data
`GET /v1/me`, `PATCH /v1/me/profile {bookingEnabled|bufferMinutes|displayName}`, `PUT /v1/me/profile/slug`, `GET /v1/me/profile/slug-availability`.

### Localization
`booking_link_title`, `booking_not_ready`, `push_disabled_warning` (release-1 §9), plus:
| Key | AZ | RU | EN |
|---|---|---|---|
| `copy` | Kopyala | Копировать | Copy |
| `share` | Paylaş | Поделиться | Share |
| `copied` | Kopyalandı | Скопировано | Copied |
| `booking_enabled` | Online qeyd aktivdir | Онлайн-запись включена | Online booking is on |
| `buffer_title` | Qeydlər arasında fasilə | Перерыв между записями | Break between appointments |
| `slug_change` | Linki dəyiş | Изменить ссылку | Change link |
| `slug_old_works` | Köhnə link də işləyəcək | Старая ссылка тоже будет работать | The old link will keep working |
| `slug_taken` | Bu link artıq tutulub | Эта ссылка уже занята | This link is taken |
| `slug_invalid` | 3–30 simvol: latın hərfləri, rəqəmlər, «-» | 3–30 символов: латиница, цифры, «-» | 3–30 characters: latin letters, digits, “-” |
| `slug_reserved` | Bu link istifadə edilə bilməz | Эту ссылку нельзя использовать | This link cannot be used |
| `err_slug_limit` | Linki 30 gündə 3 dəfədən çox dəyişmək olmaz | Ссылку можно менять не чаще 3 раз за 30 дней | You can change the link up to 3 times in 30 days |
| `missing_display_name` | Adınızı yazın | Укажите имя | Add your name |
| `missing_services` | Ən azı 1 xidmət əlavə edin | Добавьте хотя бы 1 услугу | Add at least 1 service |
| `missing_working_hours` | İş saatlarını təyin edin | Укажите рабочие часы | Set working hours |
| `missing_booking_disabled` | Online qeydi aktiv edin | Включите онлайн-запись | Turn on online booking |
| `open_settings` | Ayarları aç | Открыть настройки | Open settings |

### ✅ Acceptance Criteria
- [ ] When `missing = ["services","working_hours"]`, then 2 checklist items with shortcuts are shown and the share card is hidden.
- [ ] When ready, then «Paylaş» opens the system share sheet with the AZ text and `publicUrl`.
- [ ] When typing a taken slug, then `slug_taken` appears; on an available slug ✓ appears.
- [ ] When the switch is turned off, then `PATCH {bookingEnabled:false}` is sent and the checklist shows `missing_booking_disabled`.
- [ ] Buffer selection sends `bufferMinutes`.

### Definition of Done
analyze clean; widget tests for ready / not ready / slug states; golden for share card light+dark; AZ/RU/EN.

### 🚫 Out of Scope
QR code; Instagram bio integration; booking statistics.
