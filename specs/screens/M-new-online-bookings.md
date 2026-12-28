# M-new-online-bookings — new online bookings on Home and in «Təqvim»

Status: accepted by the PO (Nigar) on 25.12.2026 · Author: Aleksandra · 25.12.2026 · Task: BOOK-04b · Decisions: D-291 (Tural: B and К1), D-292, D-294, D-299, D-327, D-333, D-336 (PO)
Updated: 28.12.2026 by Sergei for the follow-up of BOOK-04b, from the look of Aleksandra at the build `22f153a` and the choice of the PO (D-336)
**Source: prototype `docs/design/prototypes/book04-new-online-bookings/index.html`, section «Выбрано».** Not in Figma. Where this file and the prototype differ, this file wins; the values of 28.12.2026 are not in the prototype.
Behaviour, data and texts: `specs/tasks/BOOK-04-new-online-bookings.md` (rules 1–45). This file only says how it looks; «rule N» below is a rule of that file.
«Measured» = in the prototype, Chromium, Inter, 25.12.2026. «Code» = read in `apps/mobile/lib` at `12ee7c2`. «Rendered» = the screens of the app at `22f153a`, drawn by a Flutter test with the font Inter, 28.12.2026 (Aleksandra). Nothing was checked on a phone.

Sizes are pt; colours, type and spacing are names from `packages/design-tokens/tokens.json`. No new tokens.
«Large text» = text scale above 1.2, the threshold of `day_hours_row.dart`.

## 1. Block on Home (variant B)

Order on Home: greeting → **block** → booking card (`ShareBookingBanner`) → the notice of Home (`home_data_stale` or `home_data_incomplete`, part 5) → «Bağlanmamış qeydlər» → «Bu gün» → «Gözləyən qeydlər». Side margin `space.semantic.screenX` (20); `space.6` (24) under the block. The block is added above the booking card, outside `_Content`: it does not wait for today's list.

One card, all of it one button:

| Part | Look |
|---|---|
| Card | `bg.surface`, border 1 `border.default`, `radius.lg` (16), no shadow: the same surface as `UnclosedCard` |
| Padding | left 16, top, right and bottom 12 (`space.4`, `space.3`); parts centred by height |
| Plate | 36 × 36, `radius.md` (12), `bg.accentSubtle`; Lucide `globe` `size.icon.md` (20) `text.accent`; then `space.3` (12) |
| Line 1 | `home_new_online_title`, `titleSm`, `text.primary`. For 2 and more: a no-break space (U+00A0) on both sides of «·», so the number never stands alone on a line and a line never starts with the dot (D-345); the same in the title of the screen with all new bookings. If the unbreakable part is wider than the line (seen only at EN, 320 pt, text 200 %: «bookings · 3» needs 176 of 174 pt), the text of this line scales down just enough to fit; it is never cut and the number is never split (D-348: PO decision without a designer round. Measured by QA at EN, 320 pt, text 200 %: 98 % of the usual size for 3 new bookings, 92 % for 12, 88 % for 60; the title stays larger than line 2. Accepted by the PO from the picture, D-350) |
| Line 2 | the day and time; for 2 and more inside `home_new_online_next`; `labelSmStrong`, `text.accent`. The time never stands alone on a line and is never split; the same in the rows of the screen with all new bookings at large text (D-348) |
| Line 3 | «{client} · {service}», `bodySm`, `text.secondary`; a deleted client → `client_deleted`. A no-break space (U+00A0) before «·», a usual one after it: a line never starts with the dot |
| Chevron | Lucide `chevron-right`, 20, `text.secondary`; `space.2` (8) after the text |
| Pressed | ripple of `InkWell` clipped by the card, as in the rows of `UnclosedCard` |

Cutting: line 3 takes one line and ends with «…»; with large text up to two lines. Lines 1 and 2 are never cut, they wrap; the time never breaks away from the weekday (no-break space before the time).

Height, measured (one new / three / long names / 21):

| Width | AZ, 100 % | RU, 100 % | EN, 100 % | AZ, 200 % |
|---|---|---|---|---|
| 320 | 83 / 83 / 99 / 83 | 83 / 105 / 121 / 105 | 83 / 83 / 99 / 105 | 256 / 288 / 320 / 288 |
| 375 | 83 in all | 83 in all | 83 in all | 256 / 288 / 288 / 252 |
| 393 | 83 in all | 83 in all | 83 in all | 175 / 252 / 288 / 252 |
| 430 | 83 in all | 83 in all | 83 in all | 175 / 220 / 288 / 220 |

So the height does not depend on the number of bookings, but it grows when a line wraps (320, or large text). M-AC3 is checked at 100 % text and width 375 and more.

## 2. Screen with all new bookings

The frame of `UnclosedScreen`: no bottom bar, `bg.screen`; app bar min 56, back button (`a11y_back`), title = the title of the block in `titleLg`, wraps. List padding: 20 at the sides, 8 on top, 24 + the safe area below. The rows are in one card as in part 1, a 1 pt `border.default` line between them. No limit, no pages, the card scrolls with the screen.

Row, one button, padding 16 / 12 / 12 / 12 (left / top / right / bottom), 65 high (measured):

- left: client `titleSm` `text.primary`; service `bodySm` `text.secondary`; one line each, «…»;
- right, right-aligned, never cut: «Bu gün» / «Sabah» / «27 dekabr» in `labelLg` `text.accent`; under it the time in `labelSm` `text.secondary`, for a date with the weekday before it: «Ba, 12:00»;
- gap `space.3`; chevron 20 as in part 1.

Large text: the right column goes under the service as one line that wraps («27 dekabr, Ba, 12:00», `labelLg`, `text.accent`); client and service up to two lines each. Row height at 200 %: 145–266, measured.

**The last row has gone** (rule 18): the row disappears, the title stays «Yeni online qeyd» without a number («· 0» is never shown), and the screen closes with the usual transition of the route. No empty state, no extra pause. Home under it already has no block.

## 3. Number on the day (К1)

A small filled mark in the top right corner of the day cell, in the week strip and in the month grid.

| Part | Look |
|---|---|
| Size | height 16, min width 16, side padding 4, `radius.full`; «9+» is about 22 wide |
| Text | 11, weight 600, line 16, centred: `micro` with weight `semibold`, no letter spacing. Does not grow with the text size, see below |
| Colours | `accent.fill`, text `text.onAccent`. On the selected day the reverse: `brand.white`, text `brand.blue600` |
| Ring | 2, outside the 16: `bg.surface`; on the selected day the colour of its circle. Separates the mark from the circle, the border of today and the stripes of a day off |
| Place | right edge = right edge of the **cell** (not of the circle); top = 6 above the cell |
| Value | 1…9, then «9+» (rule 20) |

It takes no taps of its own: the whole cell stays the button.

**Room in `calendar_card.dart`** (D-336). `AnimatedCrossFade` clips its children (`ClipRect`, checked in the source of Flutter 3.22.0). The mark stands 6 above the cell and its ring takes 2 more; the shadow of the selected day goes below the circle. So the room is **inside** both children, the week and the month:

| Distance | Value | At `22f153a` |
|---|---|---|
| Top padding inside each child | 8 (`space.2`) | 6 |
| Bottom padding inside each child, in the month under the legend | 8 (`space.2`) | 0 |
| From the cross-fade to «Ayı göstər» / «Yığ» | 4 (`space.1`) | 12 |
| The mark above the cell, `NewBookingsMark.above` | 6; the 8 of the padding is a separate value | 6 |

The ring of the mark and the shadow of the selected day are whole in the week, in the first and in the last row of the month, in both themes. The calendar card is 2 taller than at `22f153a` (rendered: month at 393, 384 → 386) and 4 taller than before BOOK-04. Nothing is needed at the sides: the mark never leaves its cell, also on Sunday at 320.

**Month title** (D-336; month view only). One line, centred between the arrows, 8 (`space.2`) at each side; it scales down to the room it has: `Expanded` with `FittedBox(fit: BoxFit.scaleDown)`. No wrap, no «…», no short names. The arrows do not change and always stand at the edges. Rendered at 320 and 200 %, the longest names: «Sentyabr 2027» 25.2, «Сентябрь 2027» 23.8, «September 2027» 22.3 instead of 28; at 393 the size does not change. At `22f153a` the title does not fit at 320 and 200 % in any of the three languages, and in EN the next arrow cannot be tapped. The title of the week view does not change. This is part of the follow-up of BOOK-04b, not of TECH-164, which keeps only the tap zones.

**Weekday names.** Not larger than 16.5 (`maxScaleFactor: 1.5` on 11), one line, `FittedBox(fit: BoxFit.scaleDown)` as a reserve; the same in AZ, RU and EN. At `22f153a` EN breaks by letters at 200 %: «Mo/n», «We/d».

**Large text.** The date is not larger than 22 in **every** cell, with a mark or without: `maxScaleFactor: 22 / 14` on 14, reached at a text scale of 157 %. So all dates of a row have one size; at `22f153a` the days without a mark grow to 28. In a cell **with a mark** and a text scale above 1 the date with its dots gets a top padding of 5, and the gap between the date and the dots is 0; then the dots do not touch the border of today. In all other cells the top padding is 0 and this gap is 2. The mark stays 11: at 16 it would cover the date. The same information is available larger: the block on Home and its screen grow with the text, and the screen reader reads the exact number.

Combinations: selected, today, weekend, day off, special hours — the mark is the same, the rest of the cell does not change. A day that did not load → no mark (rule 21). A failed read of the list for the block does not touch the numbers: the Calendar counts its own appointments.

**Legend under the month grid:** a third entry after «Xüsusi saatlar»: the sample mark with «1» (no ring), 6, `home_new_online_title` for one booking («Yeni online qeyd»), `labelSm` `text.secondary`. It wraps to its own line at 393 and narrower. The sample is hidden from the screen reader. The legend is shown on the same condition as now (`isDayOff != null`), also when the month has no new bookings.

## 4. Pill «Yeni» in the appointment card

`AppointmentCard` in the day list and in «Gözləyən qeydlər»:

| | New | Not new |
|---|---|---|
| Text | `badge_new` «Yeni» | `badge_online` «Online» |
| Fill | `accent.fill` | `status.infoSubtle`, as now |
| Text and icon | `text.onAccent` | `text.accent`, as now |

The same for both: last in the row of pills, Lucide `globe` 10, gap 4, padding 8 / 2, `radius.full`, `micro` (11, medium). Width, measured: «Yeni» 53, «Новая» 64, «New» 54; «Online» 64, «Онлайн» 71. So the card never grows because of the pill.
Text wider than the room for pills is scaled down (`FittedBox`, as `_Pill`): at 320 and 200 % there is 84 (counted from the code), «Новая» needs 97.

**Does not change:** the rest of the card, its order, both contact buttons, the status, the coloured edge; the appointment detail (always «Online», no «Yeni»); client history, the conflicts sheet, «Bağlanmamış qeydlər»; dots, day off, special hours.

## 5. States

| State | What is seen | Board |
|---|---|---|
| One new | Title without a number; line 2 starts with the day: «Sabah, 14:30». Tap → the detail | 6 |
| Two and more, 12, 21 | «Yeni online qeydlər · {n}», «Ən yaxını: …» | 6 |
| Long names | Line 3 is cut, line 2 is whole | 6, 10 |
| With «Bağlanmamış qeydlər» | Block first, 24, then that block unchanged | 6 |
| With «Müştərilər online yazıla bilmir» | Block first, 24, then the card | 6 |
| No new ones | No block, no title, no gap: Home as today | 7 |
| First load | The same: nothing in its place, no skeleton. The skeleton of today's list is as now | 7 |
| Home: some lists did not load or are stale | One notice at most, by the table below (rule 34) | 7, 10; `look/2-one-notice.png` |
| Retry running | The button is off, as for the other notices of Home | — |
| Error, data shown | The block stays; which notice — the table below | 7 |
| All new: error, data shown | `home_data_stale` above the card, 16 between | 9 |
| All new: last row gone | Part 2 | 9 |
| «9+» on a day | Part 3 | 8, 10 |
| Free / Pro | No difference |  — |

**One notice on Home** (D-336, rule 34). Home has three lists: today, «Bağlanmamış qeydlər», new online bookings. «Failed» = the last read failed and there is nothing to show; «stale» = the last read failed, older or saved data are shown; «fresh» = the last read succeeded, or the first one is still running. The first row that fits:

| Case | What is shown | Where |
|---|---|---|
| Today is loading for the first time | The skeleton, no notice | as now |
| Today failed | The error of all Home (`StateMessage`), no notice | as now |
| «Bağlanmamış qeydlər» and the new bookings both failed | `home_data_incomplete` | under the block and the booking card, above «Bağlanmamış qeydlər» |
| One list failed and another one is stale | `home_data_incomplete` | the same place |
| Exactly one list failed, the rest is fresh | `home_new_online_load_failed` or `home_unclosed_load_failed` | in the place of that list |
| Nothing failed, something is stale | `home_data_stale` | under the block and the booking card, above «Bağlanmamış qeydlər» |
| All fresh | Nothing | — |

`home_data_incomplete`: AZ «Məlumatlar köhnə və ya natamam ola bilər», RU «Данные могут быть устаревшими или неполными», EN «Data may be out of date or incomplete».

Under any notice of Home there is 24 (`space.6`); at `22f153a` it is 16 under `home_data_stale`. The place of a failed list stays empty when the common notice is shown. A retry that succeeds in part changes the notice by the same table. The strip «no network» above the tabs is not a notice of Home.

`StaleNotice` is used as it is (`state_message.dart`): `bg.surfaceRaised`, `radius.md`, Lucide `cloud-off` 16 `text.secondary`, text `bodySm` `text.primary`, button `labelLg` `text.accent`, 48 high. Height with `home_new_online_load_failed`, measured: 48–52 at 375 and wider, 88 at 320 AZ, 128–164 at 200 %. `home_data_incomplete` takes two lines at 393 in AZ, rendered.

Boards: `/mnt/project-files/acceptance/book04/6-…10-chosen-*.png`, light and dark. Pictures of 28.12.2026: `/mnt/project-files/acceptance/book04/look/`.

## 6. Motion

| What | Motion | With «reduce motion» |
|---|---|---|
| The block (or its error notice) appears or goes | Height with its 24 gap and opacity, 200 ms, ease-out (as `work_hours_picker.dart`). What stands below slides | At once |
| A row of the screen goes | The same: height with its line, and opacity | At once |
| The last row goes | No motion of its own: the screen closes | The route follows the system |
| The number or the date in the block, the mark on a day, «Yeni» → «Online» | None, at once | The same |

- It starts when the appointment detail is completely gone, after the motion of the sheet itself (200 ms, rendered), so the master sees where the booking went. Until then the block and the row stay whole, wherever the detail was opened from. Rendered at `22f153a`: both motions run at the same time under the dimmed screen, and the master hardly sees the second one. With «reduce motion» the change is at once, also after the detail is gone. While it goes, the row takes no taps.
- The block appeared or went while Home is scrolled past it → what the master sees must not move: no animation, the scroll position is corrected by the height of the change (case 13 of the task).
- No pulsing, no colour flash, no sound.

## 7. Accessibility

- **Touch:** block 83 and more, rows 65 and more, retry 48, back 44. Day cells stay 40 high, as now; at 320 the cell is 35 wide.
- **Not only by colour:** the block has a title, the day has a number, the card has the word «Yeni».
- **Contrast**, computed from the tokens:

| Pair | Light | Dark |
|---|---|---|
| Text of the mark and of «Yeni» on its fill | 6.18 | 6.18 |
| `text.accent` on `bg.surface` | 6.18 | 6.73 |
| `text.secondary` on `bg.surface` | 4.83 | 6.82 |
| Retry: `text.accent` on `bg.surfaceRaised` | 5.62 | 5.56 |

  The fill of the mark against the dark card is 2.87. It is not the only sign: the number in it is white, 6.18.
- **Order on Home:** greeting → block → booking card → notice → … The block is one button; the plate, the chevron and the separate lines are not read. It is not a header.
- **Labels** (texts from the task, «Экранный диктор»):

| Where | AZ | RU | EN |
|---|---|---|---|
| Block, one | Yeni online qeyd. Sabah, 14:30, Leyla Məmmədova, Manikür | Новая онлайн-запись. Завтра, 14:30, Leyla Məmmədova, Manikür | New online booking. Tomorrow, 14:30, Leyla Məmmədova, Manikür |
| Block, three | Yeni online qeydlər, 3. Ən yaxını: sabah, 14:30, Leyla Məmmədova, Manikür | Новые онлайн-записи, 3. Ближайшая: завтра, 14:30, Leyla Məmmədova, Manikür | New online bookings, 3. Next: tomorrow, 14:30, Leyla Məmmədova, Manikür |
| Row | Leyla Məmmədova, Manikür, sabah, 14:30 | Leyla Məmmədova, Manikür, завтра, 14:30 | Leyla Məmmədova, Manikür, tomorrow, 14:30 |
| Day: the label of now, then | …, 11 yeni online qeyd | …, 11 новых онлайн-записей | …, 11 new online bookings |
| Appointment card, before everything else | Yeni online qeyd | Новая онлайн-запись | New online booking |
| Error notice | the text, then the button «Yenidən cəhd et» | the text, «Повторить» | the text, «Retry» |

- Full names are always in the label, also when they are cut on the screen. The pill «Yeni» itself is not read.
- Focus of the screen reader (rule 45; not done at `22f153a`): the row with the focus, or the one the detail was opened from, has gone → the next row, and if there is none, the one before; the block has gone → the next element of Home; the screen has closed → Home, its first element after the greeting. It moves once, after the motion. If the focus is on another element, it stays there. Appearing never takes the focus. Checked by M-AC43 and M-AC44.
- `StaleNotice` announces itself (`liveRegion`, code); on Home it is one line, not three. The block and the numbers do not.

## 8. What changes in the code

| Place | Change |
|---|---|
| `home_screen.dart` | The block or its notice, first after `HomeHeader`; one notice by the table of part 5, 24 under it; the block goes after the detail is gone |
| New: block, screen, row | The surface of `UnclosedCard`, the frame of `UnclosedScreen`; `OneTap` |
| `appointment_card.dart` | «Yeni» instead of `OnlineBadge` when the booking is new; the label at the start |
| `online_badge.dart` | Unchanged for the detail sheet |
| `day_cell.dart`, `week_strip.dart`, `month_grid.dart` | The number of new bookings of the day; the limit of the date for every day, the paddings of a day with a mark |
| `calendar_card.dart` | Padding 8 above and below inside the cross-fade, 4 under it; the month title; the weekday names; the third entry of the legend |
| `intl_az.arb`, `intl_ru.arb`, `intl_en.arb` | `home_data_incomplete` |

## Not in the prototype

The month arrows of the calendar header; the retry while it runs; the fade of the block (only the slide of what is below is shown); the scrolled Home; everything of 28.12.2026: the room in the calendar card, the month title, the weekday names, one size of the dates, one notice on Home. In the prototype the selected day is `accent.fill`; in the build it is `#155DFC` (known, `docs/design/tokens.md` T-12). The ring takes the colour of the circle in either case.

Check: `check.js`, 25.12.2026: 3744 phones (12 states × 2 themes × 3 languages × 4 widths × 2 text sizes), 0 problems. It covers console errors, network, width, 44 pt targets (day cells excepted), AA contrast of texts, and that the mark stays in its cell and does not cover the date.
