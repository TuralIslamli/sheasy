# M-online-booking — «Online qeyd» screen + push pre-prompt

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Tasks: UI-28, UI-29 (pre-prompt, foreground banner) · Decisions: D-29, D-32, D-44, D-47, D-48
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=online` (and `screen=home&state=push` for the foreground banner).** Not in Figma. UI-28/29 mention `prototypes/online-booking/`; it lives in `mobile-r1/`.

## Ready

Link card: link plate, caption «Sizin linkiniz», `publicUrl` exactly as returned by the API without `https://` (`titleSm`, `text.accent`, breaks anywhere). Buttons «Kopyala» (secondary) / «Paylaş» (primary; share text from UI-28 rule 1). Info line with phone icon: `phone_shown_to_client` extended with why (new text below; D-44).
Settings card: switch «Online qeyd aktivdir» · «Qeydlər arasında fasilə» (value «10 dəq», sub «Yalnız online qeydlərə tətbiq olunur») → buffer sheet · «Linki dəyiş» → slug sheet · «İş qrafiki» (value «Be–Şə») → M-schedule.

## Not ready

The share card is hidden. Checklist card «Online qeyd üçün tamamlayın:» with **all four** items. Updated 2026-12-23 (D-196, TECH-69 M-6): when `missing` has `services` but an active service exists (so every active service is hidden from clients), the services item reads «Ən azı 1 xidməti online qeyddə göstərin» / «Покажите в онлайн-записи хотя бы одну услугу» / «Show at least 1 service in online booking» (`ob_missing_services_hidden`); with no active service or when services do not load it stays `ob_missing_services`. Missing items have an icon and a chevron and act as shortcuts. Done items have a green check, secondary text and are not tappable (`aria-disabled`). Seeing progress motivates more than seeing only the gaps; the logic stays `bookingReadiness.missing`. Caption: what clients currently see on the link. Switch off → item «Online qeydi aktiv edin» + switch sub-line.

## Sheets & other states

- Push disabled: warning banner `push_disabled_warning` + «Ayarları aç».
- Copied: toast «Kopyalandı».
- Buffer: chips «Yoxdur», 5 … 30 dəq (min 96 × 44) + «Saxla».
- Slug: field with fixed prefix «sheasy.az/», live check (✓ + «Bu link boşdur» / `slug_taken` / `slug_invalid` / `slug_reserved` / `err_slug_limit`; a failed check → `offline`, «Çox sayda sorğu. Sonra yenidən cəhd edin» or `error_generic` under the field, «Saxla» inactive — SLUG-01, D-194; `slug_invalid` «3–30 simvol: latın hərfləri, rəqəmlər və «-». «-» əvvəldə, sonda və ya iki dəfə yanaşı ola bilməz» — D-195), info `slug_old_works`, «Saxla». Sheet header as in the other form sheets: row 52 pt, padding left 20, right 12, top 8; ✕ (`x`, `text.primary`, tooltip «Bağla») at the same place from the top-right corner as in the service sheet (TECH-69 M-2). While saving the field is read-only (CAND4-3) and ✕, Back and a tap outside do nothing (CAND4-1).
- **Push pre-prompt (UI-29)**: bottom sheet, gradient bell tile 72, title `push_preprompt`, body (new), «İcazə ver» / «Sonra» (ghost). The system dialog appears only after «İcazə ver».
- **Foreground push**: in-app banner at top (`surfaceRaised`, radius `xl`): gradient bell plate, «Yeni online qeyd», «{client} · {service} · {date}, {time}», «indi»; tap → detail.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `booking_link_caption` | Sizin linkiniz | Ваша ссылка | Your link |
| `phone_shown_to_client_long` | Nömrəniz qeydiyyatdan sonra müştəriyə göstərilir — ləğv və ya dəyişiklik üçün sizə zəng edəcək | Ваш номер показывается клиенту после записи — для отмены или переноса он позвонит вам | Your number is shown to the client after booking — they'll call you to cancel or reschedule |
| `booking_not_ready_hint` | Hazır olana qədər müştərilər linkdə «Usta hazırda online qeyd qəbul etmir» görür. | Пока всё не готово, клиенты видят по ссылке «Мастер сейчас не принимает онлайн-записи». | Until ready, clients see “The master is not accepting online bookings right now”. |
| `booking_off_sub` | Söndürülüb — link işləyir, amma qeyd qəbul etmir | Выключена — ссылка открывается, но записи не принимаются | Off — the link opens but takes no bookings |
| `buffer_sub` | Yalnız online qeydlərə tətbiq olunur | Только для онлайн-записей | Online bookings only |
| `buffer_body` | Online qeydlər arasında hazırlıq üçün boş vaxt. Mövcud qeydlərə təsir etmir. | Свободное время на подготовку между онлайн-записями. Не влияет на существующие записи. | Free prep time between online bookings. Does not affect existing appointments. |
| `buffer_none` | Yoxdur | Нет | None |
| `slug_available` | Bu link boşdur | Ссылка свободна | This link is available |
| `push_preprompt_body` | Müştəri linkinizlə qeyd olunan kimi telefonunuza bildiriş gələcək. | Как только клиент запишется по вашей ссылке, придёт уведомление. | As soon as a client books via your link, you'll get a notification. |
| `push_now` | indi | сейчас | now |

Note: `phone_shown_to_client` from UI-28 is kept as the first part of the line. The longer text above is my proposal. If not accepted, use the UI-28 text alone.
