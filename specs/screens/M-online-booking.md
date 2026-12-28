# M-online-booking — «Online qeyd» screen + push pre-prompt

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Tasks: UI-28, UI-29 (pre-prompt, foreground banner) · Decisions: D-29, D-32, D-44, D-47, D-48, D-226
Updated 2026-12-23 (TECH-102): the switch is always visible, four states, new texts. For these parts the source is this file and TECH-102, not the prototype.
Updated 2026-12-25 (TECH-130, D-297): opening after a failed load, an error after a sign-out.
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=online` (and `screen=home&state=push` for the foreground banner).** Not in Figma. UI-28/29 mention `prototypes/online-booking/`; it lives in `mobile-r1/`.

## States (TECH-102)

«Steps left» = `bookingReadiness.missing` without `booking_disabled`. The switch position = `profile.bookingEnabled`.

| Steps left | Bookings | Screen, top to bottom |
|---|---|---|
| none | on | «Ready» below, no sub-line under the switch |
| none | **off** | **the same blocks in the same places**; sub-line `ob_booking_off_sub`. The link stays active: copy, share and edit work; the break can be changed |
| some | on | «Not ready» below; sub-line `ob_booking_wait_sub` |
| some | off | the same; sub-line `ob_booking_off_missing_sub` |

**Switch row**: min height 56, the whole row toggles, no confirmation. Title `ob_booking_enabled` (`labelLg`, `text.primary`), `space.1`, sub-line (`labelSm`, `text.secondary`, wraps), `space.3`, switch centred by height. While the request runs, more taps are ignored. Error → snackbar, the switch keeps its place; after a sign-out or a sign-in of another account there is no snackbar and no re-read (TECH-102 rule 18). One semantics node: title, switch, position, sub-line; focus stays after the change.

**Opening the screen** (TECH-130): if the last load of the profile failed, it is loaded again at once; until the answer the old position is shown. After a good load nothing is requested (TECH-102 rule 17).

## Ready

Link card: link plate, caption «Sizin linkiniz», `publicUrl` exactly as returned by the API without `https://` (`titleSm`, `text.accent`, breaks anywhere, never cut). Text larger than ×1.3: the two buttons stand under each other, `space.2` between. Buttons «Kopyala» (secondary) / «Paylaş» (primary; share text from UI-28 rule 1). Info line with phone icon: `phone_shown_to_client` extended with why (new text below; D-44).
Settings card: switch «Online qeyd qəbulu» · «Qeydlər arasında fasilə» (value «10 dəq», sub «Yalnız online qeydlərə tətbiq olunur») → buffer sheet · «Linki dəyiş» → slug sheet · «İş qrafiki» (value «Be–Şə») → M-schedule.

## Not ready

The share card, the phone, the break and «İş qrafiki» are hidden. Checklist card «Online qeyd üçün tamamlayın» (`ob_checklist_title`) with **all four** items; under it, after `space.5`, the switch row. Updated 2026-12-23 (D-196, TECH-69 M-6): when `missing` has `services` but an active service exists (so every active service is hidden from clients), the services item reads «Ən azı 1 xidməti online qeyddə göstərin» / «Покажите в онлайн-записи хотя бы одну услугу» / «Show at least 1 service in online booking» (`ob_missing_services_hidden`); with no active service or when services do not load it stays `ob_missing_services`. Missing items have an icon and a chevron and act as shortcuts. Done items have a green check, secondary text and are not tappable (`aria-disabled`). Seeing progress motivates more than seeing only the gaps; the logic stays `bookingReadiness.missing`. The switched-off booking is never an item of this list.

## Sheets & other states

- Push disabled: warning banner `push_disabled_warning` + «Ayarları aç».
- Copied: toast «Kopyalandı».
- Buffer: chips «Yoxdur», 5 … 30 dəq (min 88 × 44) + «Saxla». The screen reader hears which chip is selected ([TECH-151](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-151)).
- Slug: field with fixed prefix «sheasy.az/», live check (✓ + «Bu link boşdur» / `slug_taken` / `slug_invalid` / `slug_reserved` / `err_slug_limit`; a failed check → `offline`, «Çox sayda sorğu. Sonra yenidən cəhd edin» or `error_generic` under the field, «Saxla» inactive — SLUG-01, D-194; `slug_invalid` «3–30 simvol: latın hərfləri, rəqəmlər və «-». «-» əvvəldə, sonda və ya iki dəfə yanaşı ola bilməz» — D-195), info `slug_old_works`, «Saxla». Sheet header as in the other form sheets: row 52 pt, padding left 20, right 12, top 8; ✕ (`x`, `text.primary`, tooltip «Bağla») at the same place from the top-right corner as in the service sheet (TECH-69 M-2). While saving the field is read-only (CAND4-3) and ✕, Back and a tap outside do nothing (CAND4-1).
- **Push pre-prompt (UI-29)**: bottom sheet, gradient bell tile 72, title `push_preprompt`, body (new), «İcazə ver» / «Sonra» (ghost). The system dialog appears only after «İcazə ver».
- **Foreground push**: in-app banner at top (`surfaceRaised`, radius `xl`): gradient bell plate, «Yeni online qeyd», «{client} · {service} · {date}, {time}», «indi»; tap → detail.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `booking_link_caption` | Sizin linkiniz | Ваша ссылка | Your link |
| `phone_shown_to_client_long` | Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir — ləğv və ya dəyişiklik üçün sizə zəng edəcək | Ваш номер показывается клиенту после записи — для отмены или переноса он позвонит вам | Your number is shown to the client after booking — they'll call you to cancel or reschedule |
| `ob_booking_enabled` (TECH-102) | Online qeyd qəbulu | Приём онлайн-записей | Accept online bookings |
| `ob_booking_off_sub` (TECH-102) | Söndürülüb. Linki açan müştəri «Usta hazırda online qeyd qəbul etmir» yazısını görür | Выключен. По ссылке клиент видит: «Мастер сейчас не принимает онлайн-записи» | Off. Clients who open the link see “The master is not accepting online bookings right now” |
| `ob_booking_wait_sub` (TECH-102) | Siyahını tamamlayanda qeyd qəbulu başlayacaq | Приём начнётся, когда всё из списка будет готово | Bookings start once everything on the list is done |
| `ob_booking_off_missing_sub` (TECH-102) | Söndürülüb. Qeyd qəbul etmək üçün siyahını tamamlayın və qəbulu aktiv edin | Выключен. Чтобы принимать записи, завершите список и включите приём | Off. To take bookings, finish the list and turn this on |
| `ob_checklist_title` (TECH-102) | Online qeyd üçün tamamlayın | Что нужно для онлайн-записи | Needed for online booking |
| `buffer_sub` | Yalnız online qeydlərə tətbiq olunur | Только для онлайн-записей | Online bookings only |
| `buffer_body` | Online qeydlər arasında hazırlıq üçün boş vaxt. Mövcud qeydlərə təsir etmir. | Свободное время на подготовку между онлайн-записями. Не влияет на существующие записи. | Free prep time between online bookings. Does not affect existing appointments. |
| `buffer_none` | Yoxdur | Нет | None |
| `slug_available` | Bu link boşdur | Ссылка свободна | This link is available |
| `push_preprompt_body` | Müştəri linkinizlə qeyd olunan kimi telefonunuza bildiriş gələcək. | Как только клиент запишется по вашей ссылке, придёт уведомление. | As soon as a client books via your link, you'll get a notification. |
| `push_now` | indi | сейчас | now |

Note: `phone_shown_to_client` from UI-28 is kept as the first part of the line. The longer text above is my proposal. If not accepted, use the UI-28 text alone.
