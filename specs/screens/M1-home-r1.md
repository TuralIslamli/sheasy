# M1 Home — R1 version

> **Решение D-54 (29.11.2026):** баннер «Online qeyd linkinizi paylaşın» на Home — обязателен, показывается до первой онлайн-записи.

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, quick actions 08.12.2026 · Tasks: UI-25 (Home part), UI-32 (quick actions) · Decisions: D-20, D-41, D-26, D-57, D-60, D-102, D-142, D-143, D-144 (block «Bağlanmamış qeydlər»: FB-13)
**Source: Figma `docs/design/figma-export/home/home.png` (node `<TO_FILL_FROM_FIGMA_MCP>`) + changes in prototype `docs/design/prototypes/mobile-r1/index.html?screen=home`.** This file adds the R1 specifics to `M1-home.md` (the old stub stays as is).

## Changes vs Figma

1. Weekly income card and bell are removed (D-41). The theme button stays.
2. «Bu gün»: two tiles «Qeydlər» (count of today's non-cancelled appointments) and «Məbləğ» (sum ₼ of `priceAmount` of today's appointments with status «Tamamlandı» only, Asia/Baku date; money appears after the appointment is completed, not when it is created — D-142, Tural 22.12.2026). The Calendar day total uses the same rule (D-143). The Figma tiles «Maliyyə / Müştərilər» are replaced. Wallet plate = `status.successSubtle` as in Figma.
3. Appointment cards: initials avatar (no photos in R1), name, service, time (`text.accent`), pill «Online» (globe icon) when `source=online`. The ⋮ menu is removed: the whole card opens the detail. This fixes R-21 (17 pt target).
4. Bottom nav R1: Əsas · Təqvim · SHEASY · **Müştərilər** (users icon) · Ayarlar (D-41). The label shows only on the active tab (as in code; 💡 P-6 suggests showing all labels).
5. Banner «Online qeyd linkinizi paylaşın» (`bg.accentSubtle` card, CTA «Paylaş» → Online qeyd, «Sonra» hides it for the session). It shows until the first online booking arrives. Updated 2026-12-23 (D-196, TECH-69 M-6): when `bookingReadiness.ready = false` the card asks to turn the page on — title «Online qeydi aktivləşdirin» (`ob_readiness_title`), CTA «Aktiv et» / «Включить» / «Turn on» (`home_activate_cta`) → Online qeyd with its checklist; body and «Sonra» as above. TECH-102 (D-226): when the only entry in `missing` is `booking_disabled`, the card is not shown: the master switched bookings off on purpose. Back from Online qeyd opened from the card → Home reads `GET /v1/me` once and the card follows the new readiness. Without a master name the greeting has no trailing comma, there is no name line and the avatar circle shows a person icon (`user`, 20 pt). UI-28 marks it ⚠️; I recommend keeping it, because it drives the R1 success signal.

6. Block «Bağlanmamış qeydlər» (FB-13b, D-144, D-145, D-227: variant A «List»): one card above «Bu gün», shown only when there are appointments that ended within the last 30 days and are still «Gözlənilir». Up to 3 rows (client; service · price; date, time) with «Tamamlandı» and «⋯»; more than three → «Hamısı ({n})» opens the full list. Rules 13–20 and 26–30, texts and states: `specs/tasks/FB-13-unclosed-appointments-and-completed-price.md`.

## Quick actions on appointment cards (UI-32, D-60, D-102)

Applies to every appointment card: Home «Gözləyən qeydlər» and the Calendar week / month day lists (same `AppointmentCard`). Prototype: `?screen=home&state=data` (3rd card «Aysel Hüseynova» has no phone) and the card list behind `?screen=appt`.

- **Widget:** `ContactActions` replaces `ContactActionsPlaceholder` in `AppointmentCard` (the slot under the service line, in the badges row).
- **Place:** the badges row (time, duration, «Online», status) becomes a row with two parts: badges on the left (`Expanded`, they wrap as before), actions on the right (`flex: none`), vertically centred with the badges. Gap between the two buttons `space.2` (8). The buttons may extend 4 pt into the card's right and bottom padding (negative margin `space.1`), so the card grows by about 20 pt, not 44.
- **Buttons:** two icon buttons, each **44 × 44** hit area and visual (circle, `radius.full`), fill `bg.surfaceRaised`, icon `size.icon.md` (24, stroke 2) in `text.accent`.
  - «Zəng et»: Lucide `phone` → `tel:+994…`.
  - «Mesaj»: Lucide `message-circle` → `https://wa.me/…` (D-102: no WhatsApp logo, no WhatsApp green — trademark, and it would break the Sheasy palette; the action colour is the same blue as «Zəng et», P-7).
  - Order: «Zəng et» first, «Mesaj» second (right edge).
  - Pressed: ripple / highlight in `text.accent` at 12 %; no disabled state (they are either there or not).
- **Semantics:** label `appt_call` / `appt_message` + client name («Zəng et: Könül Rəhimova»); tooltip on long-press with the same label. Each button consumes its tap; the rest of the card opens the detail (UI-32 rule 7, D-50).
- **Client without phone:** the buttons are **not rendered** (no disabled icons, no empty space): the card looks exactly as before UI-32 (UI-32 rule 1).
- **All statuses** show both buttons when there is a phone; only the WhatsApp link differs (text for `scheduled`, none for others — UI-32 rule 3, D-102).
- **Light / dark:** same tokens in both themes; contrast of the icon on `bg.surfaceRaised` ≥ 3:1 (non-text, WCAG 1.4.11).
- **Narrow width (320 pt) / text scale 1.3:** badges wrap to more lines; the action pair keeps its size and stays right-aligned on the first badges line.

## States

data · new master (banner + empty) · empty day («Bu gün qeyd yoxdur», ««+» düyməsi ilə qeyd əlavə edin.») · loading (skeleton tiles + cards) · foreground push banner (UI-29; tap → appointment detail). Greeting without a name: «Sabahınız xeyir!» (D-20).

## New texts

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `home_tile_count` / `home_tile_sum` | Qeydlər / Məbləğ | Записи / Сумма | Appointments / Amount |
| `home_share_title` | Online qeyd linkinizi paylaşın | Поделитесь ссылкой онлайн-записи | Share your booking link |
| `home_share_body` (TECH-84) | Müştərilər linklə özləri qeyd olunsun — qeydlər təqviminizdə görünəcək. | Пусть клиенты записываются сами по ссылке — записи появятся в вашем календаре. | Let clients book themselves via the link — bookings will appear in your calendar. |
| `home_empty_hint` (TECH-84) | «+» düyməsi ilə qeyd əlavə edin. | Добавьте запись кнопкой «+». | Add one with the “+” button. |
| `later` | Sonra | Позже | Later |
| `appt_call` (release-1 §9) | Zəng et | Позвонить | Call |
| `appt_message` (release-1 §9) | Mesaj | Написать | Message |
