# M1 Home — R1 version

> **Решение D-54 (29.11.2026):** баннер «Online qeyd linkinizi paylaşın» на Home — обязателен, показывается до первой онлайн-записи. Когда показывать какой вариант, с 23.12.2026 решает таблица в пункте 5 (TECH-135).

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, quick actions 08.12.2026, income card and the order of the blocks 30.12.2026 (FB-17, not in the build `56c3944`) · Tasks: UI-25 (Home part), UI-32 (quick actions), FB-17 (income card) · Decisions: D-20, D-41, D-26, D-57, D-60, D-102, D-142, D-143, D-144 (block «Bağlanmamış qeydlər»: FB-13), D-291 (new online bookings: BOOK-04), D-381, D-384 (income card: FB-17)
**Source: Figma `docs/design/figma-export/home/home.png` (node `<TO_FILL_FROM_FIGMA_MCP>`) + changes in prototype `docs/design/prototypes/mobile-r1/index.html?screen=home`; the income card and the tappable tile: prototype `docs/design/prototypes/income-period/index.html?solo=c&view=home`.** This file adds the R1 specifics to `M1-home.md` (the old stub stays as is).

## Changes vs Figma

1. The weekly income card of Figma and the bell are removed (D-41). The theme button stays. Release 1 has its own income card, for the month (D-381, D-384), item 8.
2. «Bu gün»: two tiles «Qeydlər» (count of today's non-cancelled appointments) and «Məbləğ» (sum ₼ of `priceAmount` of today's appointments with status «Tamamlandı» only, Asia/Baku date; money appears after the appointment is completed, not when it is created — D-142, Tural 22.12.2026). The Calendar day total uses the same rule (D-143). The Figma tiles «Maliyyə / Müştərilər» are replaced. Wallet plate = `status.successSubtle` as in Figma.
3. Appointment cards: initials avatar (no photos in R1), name, service, time (`text.accent`), pill «Online» (globe icon) when `source=online`. The ⋮ menu is removed: the whole card opens the detail. This fixes R-21 (17 pt target).
4. Bottom nav R1: Əsas · Təqvim · SHEASY · **Müştərilər** (users icon) · Ayarlar (D-41). The label shows only on the active tab (as in code; 💡 P-6 suggests showing all labels).
5. Card about online booking (`bg.accentSubtle`; the button opens Online qeyd). Updated 2026-12-23 (D-54, D-196, TECH-69 M-6, TECH-102 / D-226, TECH-135 items 4 and 5). Three variants. «Steps» = `bookingReadiness.missing` without `booking_disabled`; «on / off» = `booking_disabled` is absent / present in `missing`:

   | Booking | Steps missing | Online bookings | Card |
   |---|---|---|---|
   | on | yes | any number | `home_blocked_title`, `home_blocked_body`, button `home_blocked_cta` |
   | on | no | 0 | `home_share_title`, `home_share_body`, button «Paylaş» |
   | on | no | 1 or more | none |
   | off | yes | 0 | `ob_readiness_title` «Online qeydi aktivləşdirin», `home_share_body`, button `home_activate_cta` «Aktiv et» / «Включить» / «Turn on» |
   | off | yes | 1 or more | none |
   | off | no | any number | none: the master switched bookings off on purpose |

   - The profile of this account is not loaded yet (loading, error, no network) → no card. A loaded profile that is being read again keeps the card.
   - «Sonra» hides only the variant it was tapped on, until the app is restarted.
   - Home reads `GET /v1/me` again on return to the app, on pull-down and on return from Online qeyd, with any number of online bookings; the card follows the new answer.
   - Without a master name the greeting has no trailing comma, there is no name line and the avatar circle shows a person icon (`user`, 20 pt).

6. Block «Bağlanmamış qeydlər» (FB-13b, D-144, D-145, D-227: variant A «List»): one card above «Bu gün», shown only when there are appointments that ended within the last 30 days and are still «Gözlənilir». Up to 3 rows (client; service · price; date, time) with «Tamamlandı» and «⋯»; more than three → «Hamısı ({n})» opens the full list. Rules 13–20 and 26–30, texts and states: `specs/tasks/FB-13-unclosed-appointments-and-completed-price.md`.
7. Block «Yeni online qeydlər» comes with BOOK-04 (branch `feat/BOOK-04-new-online-bookings`); its text is added there. Its place: «Order of the blocks».
8. Income card «Gəlir · bu ay» under the tiles, and the tile «Məbləğ» becomes a button (FB-17, D-384): section «Income card and tile».

## Order of the blocks

Top → bottom. A block that is not needed takes no room. Side margin `space.semantic.screenX` (20). The column «Gap» is the space below the block.

| № | Block | Shown | Gap |
|---|---|---|---|
| 1 | Greeting, theme button | always | 16 |
| 2 | «Yeni online qeydlər» (BOOK-04) | there is a new online booking | 24 |
| 3 | Card about online booking, item 5 | the table of item 5; the variant `home_share_title` not together with block 2 | 24 |
| 4 | Shared notice about old data, `StaleNotice` | today, the unclosed list or the month was not refreshed and has data | 16 |
| 5 | «Bağlanmamış qeydlər», item 6 | there are unclosed appointments | 24 |
| 6 | «Bu gün»: label, 12, two tiles | today has loaded | 12 |
| 7 | **«Gəlir · bu ay»** | together with the tiles | 24 |
| 8 | «Gözləyən qeydlər»: label, 12, cards | today has loaded | 40 and the bottom bar |

Only block 7 is new for FB-17; the order of the others is that of the build and of BOOK-04. Why this place: the tiles and the card are one group about money and today, 12 between them as between the tiles; above the tiles it would push down «Bağlanmamış qeydlər», which asks the master to act, and under the list it would not be seen.

**How far the first appointment moves.** The card and its gap take 82 at 100 % (70 + 12) and 95 at 130 % (measured); 107 at 320 and 200 %. At 320 × 568 without blocks 2–5 the first appointment starts at about 336 now and at about 418 with the card; the bottom bar starts at 496, so its first 78 points (client, price, service) stay visible (calculated from the paddings in the code, inset of the status bar 20). With one of blocks 2, 3 or 5 it is already below the bottom bar in that window today; the card moves it by the same 82.

## Income card and tile

Behaviour: `specs/tasks/R1/FB-17-income-period.md`, rules 21–30 and 36. The screen they open: `specs/screens/M-income.md`.

**Card «Gəlir · bu ay».** One button. The surface of the tiles beside it: `bg.surface`, `radius.lg` (16), the same shadow, border 1 `border.default` only in light. Padding 12 / 16; parts centred by height:

- circle 40 `status.successSubtle` with Lucide `wallet` 20 `status.success`, as on «Məbləğ»; 12 (`space.3`);
- `income_this_month` in `cardLabel` (12 / 500) `text.secondary`; under it the sum in `cardValue` (18 / 700, line 28) `text.primary`. The label wraps, the sum shrinks;
- Lucide `chevron-right` 20 `text.secondary`, 12 before it.

Height 68, with the border in light 70.

| State | In place of the sum |
|---|---|
| Loading only the month | block 110 × 28, `bg.surfaceRaised`, `radius.sm`; the card can be tapped |
| Sum, also «0 ₼» of a new master | the sum |
| Old data | the sum, no mark on the card: the one shared notice (block 4) speaks for the whole Home. «Yenidən cəhd et» there reads again everything that failed |
| Not loaded | `cal_error_title` «Yüklənmədi» in `labelLg` `status.error`; the card can be tapped |
| Skeleton or error of the whole Home | no card (rule 25). The skeleton does not get one more block |

**Tile «Məbləğ» is a button, «Qeydlər» is not.** «Məbləğ» gets the same Lucide `chevron-right` 20 `text.secondary` in its top right corner, on the line of the icon circle, 16 from the edge. A chevron means «opens» on every row of the app, so «Qeydlər» without one reads as plain text. Nothing else in the tile changes, both tiles stay equal in size.

**Pressed:** ripple of `InkWell` clipped by the corners, on the card and on «Məbləğ». «Qeydlər» does not react.

**The sum in one line** (rule 21): `FittedBox` with `scaleDown`, aligned left, the line keeps its height. «60 000 000 ₼», measured:

| Width | Tile 100 / 130 / 200 % | Card 100 / 130 / 200 % |
|---|---|---|
| 320 | 15 / 15 / 15 | 18 / 23 / 24 |
| 375 | 18 / 19 / 19 | 18 / 23 / 32 |

15 is the smallest size on the three places. There is no lower limit in the code: a longer sum shrinks further and is never cut («999 999 999,99 ₼» on the tile at 320 would be about 11, calculated); such a sum is not expected in a day. The full sum is always read by the screen reader and stands larger on the screen «Gəlir».

**Captions of the tiles** use `WholeWords`: at 320 in EN «Appointments» is wider than the tile from 130 % and would be split by letters.

**Screen reader:** the card is one button, «Gəlir · bu ay, 2 952,50 ₼, 85 qeyd»; loading — `a11y_loading`, not loaded — `cal_error_title`, both after the name of the card. «Məbləğ» is a button «Məbləğ, 85 ₼»; «Qeydlər, 5» is text. The chevrons are not read.

Targets: the card is at least 68 high, the tile at least 130. No motion of their own.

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
- **All statuses** show both buttons when there is a phone; only the WhatsApp link differs: `scheduled` before the start — the reminder; `scheduled` at or after the start — only the greeting (`wa_greeting`, `wa_greeting_no_name`); other statuses — no text (UI-32 rule 3, D-102, TECH-135 item 6). The start is compared with the moment of the tap.
- **Light / dark:** same tokens in both themes; contrast of the icon on `bg.surfaceRaised` ≥ 3:1 (non-text, WCAG 1.4.11).
- **Narrow width (320 pt) / text scale 1.3:** badges wrap to more lines; the action pair keeps its size and stays right-aligned on the first badges line.

## States

data · data with the month still loading, not loaded or old (section «Income card and tile») · new master (banner, «0 ₼» on the tile and on the income card, empty) · empty day («Bu gün qeyd yoxdur», ««+» düyməsi ilə qeyd əlavə edin.») · loading (skeleton tiles + cards) · foreground push banner (UI-29; tap → appointment detail). Greeting without a name: «Sabahınız xeyir!» (D-20).

## New texts

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `home_tile_count` / `home_tile_sum` | Qeydlər / Məbləğ | Записи / Сумма | Appointments / Amount |
| `home_share_title` | Online qeyd linkinizi paylaşın | Поделитесь ссылкой онлайн-записи | Share your booking link |
| `home_share_body` (TECH-84) | Müştərilər linklə özləri qeyd olunsun — qeydlər təqviminizdə görünəcək. | Пусть клиенты записываются сами по ссылке — записи появятся в вашем календаре. | Let clients book themselves via the link — bookings will appear in your calendar. |
| `home_blocked_title` (TECH-135) | Müştərilər online yazıla bilmir | Клиенты не могут записаться онлайн | Clients can't book online |
| `home_blocked_body` (TECH-135) | Online qeyd səhifəniz tam hazır deyil. Çatışmayanları tamamlayın — müştərilər linklə yazıla biləcək. | Страница записи не до конца готова. Завершите настройку — и клиенты смогут записываться по ссылке. | Your booking page isn't fully set up. Finish it and clients will be able to book via the link. |
| `home_blocked_cta` (TECH-135) | Səbəbinə bax | Узнать причину | See why |
| `home_empty_hint` (TECH-84) | «+» düyməsi ilə qeyd əlavə edin. | Добавьте запись кнопкой «+». | Add one with the “+” button. |
| `later` | Sonra | Позже | Later |
| `appt_call` (release-1 §9) | Zəng et | Позвонить | Call |
| `appt_message` (release-1 §9) | Mesaj | Написать | Message |
| `income_this_month` (FB-17) | Gəlir · bu ay | Доход · этот месяц | Income · this month |
