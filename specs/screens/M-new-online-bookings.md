# M-new-online-bookings — new online bookings on Home and in «Təqvim»

Status: accepted by the PO (Nigar) on 25.12.2026 · Author: Aleksandra · 25.12.2026 · Task: BOOK-04b · Decisions: D-291 (Tural: B and К1), D-292, D-294 (PO)
**Source: prototype `docs/design/prototypes/book04-new-online-bookings/index.html`, section «Выбрано».** Not in Figma. Where this file and the prototype differ, this file wins.
Behaviour, data and texts: `specs/tasks/BOOK-04-new-online-bookings.md` (rules 1–41). This file only says how it looks; «rule N» below is a rule of that file.
«Measured» = in the prototype, Chromium, Inter, 25.12.2026. «Code» = read in `apps/mobile/lib` at `12ee7c2`. The app was not run.

Sizes are pt; colours, type and spacing are names from `packages/design-tokens/tokens.json`. No new tokens.
«Large text» = text scale above 1.2, the threshold of `day_hours_row.dart`.

## 1. Block on Home (variant B)

Order on Home: greeting → **block** → booking card (`ShareBookingBanner`) → `home_data_stale` → «Bağlanmamış qeydlər» → «Bu gün» → «Gözləyən qeydlər». Side margin `space.semantic.screenX` (20); `space.6` (24) under the block. The block is added above the booking card, outside `_Content`: it does not wait for today's list.

One card, all of it one button:

| Part | Look |
|---|---|
| Card | `bg.surface`, border 1 `border.default`, `radius.lg` (16), no shadow: the same surface as `UnclosedCard` |
| Padding | left 16, top, right and bottom 12 (`space.4`, `space.3`); parts centred by height |
| Plate | 36 × 36, `radius.md` (12), `bg.accentSubtle`; Lucide `globe` `size.icon.md` (20) `text.accent`; then `space.3` (12) |
| Line 1 | `home_new_online_title`, `titleSm`, `text.primary` |
| Line 2 | the day and time; for 2 and more inside `home_new_online_next`; `labelSmStrong`, `text.accent` |
| Line 3 | «{client} · {service}», `bodySm`, `text.secondary`; a deleted client → `client_deleted` |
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

**Needed in `calendar_card.dart`:** `AnimatedCrossFade` clips its children (`ClipRect`, checked in the source of Flutter 3.22.0), so a mark above the first row would be cut. The 4 above it (`SizedBox(height: 4)`) becomes a top padding of 6 **inside** both children. The calendar gets 2 taller. Nothing is needed at the sides: the mark never leaves its cell, also on Sunday at 320.

**Large text.** The date in the cell grows to 28 at 200 % (code: `FittedBox`) and would run into the mark. In a cell **with a mark** and a text scale above 1: the date is not larger than 22, and the date with its dots gets a top padding of 6. Cells without a mark do not change. The mark stays 11: at 16 it would cover the date. The same information is available larger: the block on Home and its screen grow with the text, and the screen reader reads the exact number.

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
| Error, never loaded | In the place of the block `StaleNotice` with `home_new_online_load_failed` and its retry; 24 under it. Shown only when today's list has loaded: not over the skeleton, not when all Home is an error (rule 34) | 7, 10 |
| Retry running | The button is off, as for the other notices of Home | — |
| Error, data shown | The block stays; `home_data_stale` once, where it is now: under the booking card, above «Bağlanmamış qeydlər» | 7 |
| All new: error, data shown | `home_data_stale` above the card, 16 between | 9 |
| All new: last row gone | Part 2 | 9 |
| «9+» on a day | Part 3 | 8, 10 |
| Free / Pro | No difference |  — |

`StaleNotice` is used as it is (`state_message.dart`): `bg.surfaceRaised`, `radius.md`, Lucide `cloud-off` 16 `text.secondary`, text `bodySm` `text.primary`, button `labelLg` `text.accent`, 48 high. Height with the new text, measured: 48–52 at 375 and wider, 88 at 320 AZ, 128–164 at 200 %.

Boards: `/mnt/project-files/acceptance/book04/6-…10-chosen-*.png`, light and dark.

## 6. Motion

| What | Motion | With «reduce motion» |
|---|---|---|
| The block (or its error notice) appears or goes | Height with its 24 gap and opacity, 200 ms, ease-out (as `work_hours_picker.dart`). What stands below slides | At once |
| A row of the screen goes | The same: height with its line, and opacity | At once |
| The last row goes | No motion of its own: the screen closes | The route follows the system |
| The number or the date in the block, the mark on a day, «Yeni» → «Online» | None, at once | The same |

- It starts when the detail closes, so the master sees where the booking went. While it goes, the row takes no taps.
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
- Focus: a row has gone → the next row, and if there is none, the one before; the block has gone → the next element of Home; the screen has closed → Home, its first element after the greeting. Appearing never takes the focus.
- `StaleNotice` announces itself (`liveRegion`, code). The block and the numbers do not.

## 8. What changes in the code

| Place | Change |
|---|---|
| `home_screen.dart` | The block or its notice, first after `HomeHeader` |
| New: block, screen, row | The surface of `UnclosedCard`, the frame of `UnclosedScreen`; `OneTap` |
| `appointment_card.dart` | «Yeni» instead of `OnlineBadge` when the booking is new; the label at the start |
| `online_badge.dart` | Unchanged for the detail sheet |
| `day_cell.dart`, `week_strip.dart`, `month_grid.dart` | The number of new bookings of the day; the limit of the date from part 3 |
| `calendar_card.dart` | Top padding inside the cross-fade; the third entry of the legend |

## Not in the prototype

The month arrows of the calendar header; the retry while it runs; the fade of the block (only the slide of what is below is shown); the scrolled Home. In the prototype the selected day is `accent.fill`; in the build it is `#155DFC` (known, `docs/design/tokens.md` T-12). The ring takes the colour of the circle in either case.

Check: `check.js`, 25.12.2026: 3744 phones (12 states × 2 themes × 3 languages × 4 widths × 2 text sizes), 0 problems. It covers console errors, network, width, 44 pt targets (day cells excepted), AA contrast of texts, and that the mark stays in its cell and does not cover the date.
