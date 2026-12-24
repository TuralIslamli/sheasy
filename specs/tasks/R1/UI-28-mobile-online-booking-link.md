## 🎫 TASK: [UI-28] Mobile: «Online qeyd» screen — share link, readiness, slug, settings

> **Решение D-54 (29.11.2026):** баннер «Online qeyd linkinizi paylaşın» на Home — обязателен, показывается до первой онлайн-записи.

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M** · Updated 2026-11-29 (D-43, D-44, D-47, D-56 contact phone)

### Context
The point of R1: the master shares `https://sheasy.az/<slug>` (`{WEB_DOMAIN}`, D-47) and gets bookings (D-29). Clients cannot cancel or reschedule themselves — they call the master, whose phone is shown after booking (D-44). The screen guides the master to readiness.

### Figma reference
Not drawn. HTML prototype by Aleksandra `docs/design/prototypes/mobile-r1/`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Ready: link card `{publicUrl}` with «Kopyala» and «Paylaş», info line `phone_shown_to_client` followed by `profile.contactPhone` (formatted `+994 XX XXX-XX-XX`, tap → Profile edit), switch «Online qeyd aktivdir», buffer picker (0/5/10/15/20/30 dəq), «Linki dəyiş», row «İş qrafiki» → UI-24.
- Not ready: checklist from `bookingReadiness.missing` with shortcuts: `display_name` → name edit, `contact_phone` → Profile edit (phone field focused), `services` → UI-23, `working_hours` → «İş qrafiki» (UI-24), `booking_disabled` → switch.
- Push disabled warning (`push_disabled_warning` + «Ayarları aç»).
- Slug edit sheet: input with live availability (debounce 400 ms; `GET /v1/me/profile/slug-availability?slug=…`, SLUG-01, D-194) — available ✓ / `invalid` / `reserved` / `taken`; save; `429 SLUG_CHANGE_LIMIT` → `err_slug_limit`. A failed check shows its error under the field and keeps «Saxla» inactive: no answer → `offline`, `429` → «Çox sayda sorğu. Sonra yenidən cəhd edin», `400`, `5xx` or an unreadable answer → `error_generic`; the time from `Retry-After` is not shown (D-195). An answer about a previous text is ignored. `slug_invalid` text and the app's format check follow D-195 (TECH-69, SLUG-01 part B). While saving: the input is read-only (CAND4-3), ✕, Back and a tap outside do nothing (CAND4-1); a failure, also one that is not an `ApiError`, unlocks the sheet with the typed address kept. Header like the other form sheets, ✕ 12 pt from the right edge (TECH-69 M-2; `specs/screens/M-online-booking.md`).
- Light/dark.
- Entry points: Settings → «Online qeyd»; Home banner «Online qeyd linkinizi paylaşın» while no online bookings exist ⚠️ (Aleksandra/Nigar may drop).

### Components
`OnlineBookingScreen`, `ReadinessChecklist`, `ShareLinkCard`, `SlugEditSheet`, `BufferPicker`.

### Business rules
1. Share text: AZ «Mənə online yazılın: {publicUrl}» · RU «Запишитесь ко мне онлайн: {publicUrl}» · EN «Book with me online: {publicUrl}».
2. Slug input (corrected 2026-12-23, TECH-135 item 11): typed and pasted text (its first 200 characters, the rest is dropped) is turned into a link the way the server does it from a name — `İ` → `i`, lower case, `ə→e ı→i ö→o ü→u ş→s ç→c ğ→g`, Russian letters by the server's table (`а→a б→b в→v г→g д→d е→e ё→yo ж→zh з→z и→i й→y к→k л→l м→m н→n о→o п→p р→r с→s т→t у→u ф→f х→kh ц→ts ч→ch ш→sh щ→shch ы→y э→e ю→yu я→ya`; `ъ` and `ь` give nothing), spaces → one `-` (none at the start); any other character outside `a–z 0–9 -` is dropped. Length 3–30, counted on the result. While the text equals the current link there is no check request, no ✓, no `slug_old_works`, and «Saxla» is inactive. The placeholder is `ob_slug_hint`.
3. Info under slug field: «Köhnə link də işləyəcək».
4. First open triggers the push permission pre-prompt (UI-29).
5. `publicUrl` is shown exactly as returned by `GET /v1/me` (never built in the app).

### Data
`GET /v1/me`, `PATCH /v1/me/profile {bookingEnabled|bufferMinutes|displayName}`, `PUT /v1/me/profile/slug`, `GET /v1/me/profile/slug-availability`.

### Localization
`booking_link_title`, `booking_not_ready`, `push_disabled_warning` (release-1 §9), plus:
| Key | AZ | RU | EN |
|---|---|---|---|
| `phone_shown_to_client` | Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir | Ваш номер показывается клиенту после записи | Your number is shown to the client after booking |
| `copy` | Kopyala | Копировать | Copy |
| `share` | Paylaş | Поделиться | Share |
| `copied` | Kopyalandı | Скопировано | Copied |
| `booking_enabled` | Online qeyd aktivdir | Онлайн-запись включена | Online booking is on |
| `buffer_title` | Qeydlər arasında fasilə | Перерыв между записями | Break between appointments |
| `slug_change` | Linki dəyiş | Изменить ссылку | Change link |
| `slug_old_works` | Köhnə link də işləyəcək | Старая ссылка тоже будет работать | The old link will keep working |
| `slug_taken` | Bu link artıq tutulub | Эта ссылка уже занята | This link is taken |
| `slug_invalid` (D-195, 2026-12-23) | 3–30 simvol: latın hərfləri, rəqəmlər və «-». «-» əvvəldə, sonda və ya iki dəfə yanaşı ola bilməz | 3–30 символов: латиница, цифры и «-». «-» не может стоять в начале, в конце и дважды подряд | 3–30 characters: Latin letters, digits and «-». «-» cannot be first, last or doubled |
| `slug_reserved` | Bu link istifadə edilə bilməz | Эту ссылку нельзя использовать | This link cannot be used |
| `err_slug_limit` | Linki 30 gündə 3 dəfədən çox dəyişmək olmaz | Ссылку можно менять не чаще 3 раз за 30 дней | You can change the link up to 3 times in 30 days |
| `missing_display_name` | Adınızı yazın | Укажите имя | Add your name |
| `missing_contact_phone` | Telefon nömrənizi yazın | Укажите номер телефона | Add your phone number |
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
- [ ] In the ready state `phone_shown_to_client` and the contact phone are visible under the link card.
- [ ] When `missing = ["contact_phone"]`, then one checklist item `missing_contact_phone` is shown; its shortcut opens Profile edit with the phone field focused.
- [ ] The share text contains `https://sheasy.az/<slug>` when the API returns that `publicUrl`.

### Definition of Done
analyze clean; widget tests for ready / not ready / slug states; golden for share card light+dark; AZ/RU/EN.

### 🚫 Out of Scope
QR code; Instagram bio integration; booking statistics.
