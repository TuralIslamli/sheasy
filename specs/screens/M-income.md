# M-income — screen «Gəlir»: income for a day, a week, a month and own dates

Status: draft for the PO (Nigar) · Author: Aleksandra · 30.12.2026 · Task: FB-17 · Decisions: D-381, D-384 (Tural chose variant C), D-142, D-143
**Source: prototype `docs/design/prototypes/income-period/index.html`, variant C (`?solo=c`).** Not in Figma. Where this file and the prototype differ, this file wins.
Behaviour, data and texts: `specs/tasks/R1/FB-17-income-period.md`; «rule N» and «ACN» below are its rules and criteria. The card and the tile that open this screen, and the order of the blocks on Home: `specs/screens/M1-home-r1.md`.
«Measured» = in the prototype, Chromium, Inter, 30.12.2026. «Code» = read in `apps/mobile/lib` at `56c3944`. Nothing was checked on a phone.

Sizes are pt; colours, type and spacing are names from `packages/design-tokens/tokens.json`. No new tokens and no new components: the switch of «İstirahət günləri» (`_Segmented` with `SegmentLabel`), `DateRangePicker`, `StaleNotice`, `StateMessage`, `SecondaryButton`, `PrimaryButton`, the skeleton of Home. «Large text» = text scale above 1.3, the threshold of `StaleNotice`. The app stops at 200 % (TECH-187).

## 1. Composition

The frame of `UnclosedScreen`: `bg.screen`, no bottom bar; app bar at least 56 high, back button 48 × 48 (`chevron-left`, `a11y_back`), title `income_title` in `titleLg` `text.primary`. The content is a list with pull to refresh: side padding `space.semantic.screenX` (20), 8 on top, 24 and the safe area below. The switch scrolls with the content.

| Top → bottom | Look | Gap above |
|---|---|---|
| Switch | «Gün / Həftə / Ay / Tarix», 4 equal segments, `income_day` … `income_dates`. Track `bg.surfaceRaised`, `radius.md` (12), 44 high; selected: `accent.fill`, `text.onAccent`; not selected: `text.primary` in light, `text.secondary` in dark; `labelLg` | 8 |
| Period row | at least 56 high: arrow 44 × 44 · caption `labelLg` `text.primary`, centred · arrow 44 × 44. For «Tarix»: the date button instead, part 3 | 0 |
| `StaleNotice` | only with old data, part 4 | 12 |
| Sum card | `bg.surface`, border 1 `border.default`, `radius.lg` (16), no shadow, padding 20 (`space.semantic.cardPaddingLg`), full width | 12 |
| Rule line | Lucide `info` 16 and `income_rule`, `bodySm`, `text.secondary`, 8 between them; top aligned, wraps | 16 |

**Sum card:** `income_title` in `labelMd` `text.secondary` → the sum in `amountLg` `text.primary` → the count in `bodyMd` `text.secondary` (`cal_count_unit`). For «Tarix» the days follow: «5 qeyd · 10 gün» (`days_off_days`), a no-break space before «·». The count wraps, the sum never does.

**Arrows:** Lucide `chevron-left` / `chevron-right`, `size.icon.md` (20), `text.primary`; not available: `text.tertiary`, no ripple, the place stays, so the caption does not move.

**Caption** (rule 9): wraps between words and the row grows. A no-break space stands between the day and the month and before «–»: a line never starts with the dash and never splits «28 dekabr». «28 dekabr 2026 – 3 yanvar 2027» takes, in AZ, RU and EN (measured): at 100 % two lines at 320, one at 375 and 430; at 200 % three to four lines at 320, two to three at 375, two at 430.

**The sum gets smaller, not wrapped** (rule 21): `FittedBox` with `scaleDown`, aligned to the left, the height of the line stays. The other lines of the card do not shrink. Sizes for «60 000 000 ₼», measured:

| Width | 100 % | 130 % | 200 % |
|---|---|---|---|
| 320 | 30 | 34 | 34 |
| 375 | 30 | 39 | 42 |

Smallest: 30, that is, the size of `amountLg` itself, so at 100 % nothing shrinks. There is no lower limit in the code: a longer sum keeps shrinking and is never cut and never gets «…». The smallest size of all three places is 15, on the tile of Home at 320 (`M1-home-r1.md`).

## 2. States of the sum card

| State | Look |
|---|---|
| Sum | as in part 1 |
| Loading (rule 20) | `income_title` stays; a block 170 × 36 in place of the sum and 90 × 20 in place of the count, `bg.surfaceRaised`, `radius.sm`, 8 between them; the caption of the new period is already shown. Screen reader: `a11y_loading` |
| No completed appointments (rule 19) | «0 ₼», «0 qeyd», then 16 below `income_empty` in `labelLg` `text.primary` and 4 below it `income_empty_hint` in `bodySm` `text.secondary`, all aligned left inside the same card. The rule line stays |
| Appointments, sum 0 | «0 ₼» and «1 qeyd», nothing else |
| Old data (rule 27) | the card as usual; `StaleNotice` (`home_data_stale`, `cal_retry`) between the period row and the card |
| Error, no data (rule 28) | no card and no rule line. `StateMessage` on the background of the screen: Lucide `cloud-off` in a circle 64, the cause from `apiErrorCause` (`err_network` without a network, otherwise its text or `cal_error_title`), `SecondaryButton` `cal_retry` 20 below. The switch, the caption and the arrows stay and work |
| Repeating (rule 30) | the retry button is not available; the notice or the message stays until the answer. After the answer: the sum, or the same notice again |

Sum, loading and old data have one card of nearly the same height, so nothing below jumps when the answer comes.

## 3. «Tarix»

**Date button** (rule 17), in place of the arrows and the caption: Lucide `calendar` 18 · the dates · Lucide `pencil` 18, gap 8, `labelLg`, `text.accent`, no fill, centred, at least 44 high, 6 above and below. It wraps like the caption, the icons stay in the middle of the height.

**Sheet `income_pick_title`**, the frame of the day-off sheet: `bg.surface`, top corners 24, no grab bar, scrim, as high as its content within the limit of the sheets of `M-schedule.md`; header at least 52: title `titleLg`, ✕ 48 × 48 (`close`). Between the header and the footer the content scrolls, padding 20 at the sides, 8 above, 20 below:

1. **Two fields** «Başlama» and «Bitmə» (`wh_start`, `wh_end`): `bg.surfaceRaised`, `radius.md`, padding 8 / 12; caption `labelSm` (`text.secondary` in dark, `text.primary` in light), date `labelLg` `text.primary`, with the year when it is not the current one. Side by side, 8 between them, while both dates fit in one line; otherwise one under the other. The field the next tap fills has a border 1.5 `border.focus`: first «Başlama», after the first tap «Bitmə». The other field has an unseen border of the same width. The fields show, they are not buttons.
2. 8 below: `DateRangePicker` with no change of its look: arrows 48, weekday row 28, cells 44 high, circle 40; first and last day `accent.fill` with `text.onAccent`, between them `bg.accentSubtle`, today a ring 1.5 `text.accent`. It opens on the month of the first day. `minDate` = 01.01.2025; `maxDate` = today, and while the last day is awaited the earlier of today and first day + 365.
3. 8 below: the hint, `bodySm` `text.secondary` (rule 15): `income_hint_first`, or `income_hint_last`, or `income_hint_last` and `income_max_year` on the next line. Room for one line is always kept, so the footer does not jump.

**Footer:** border 1 `border.default` above, padding 12 / 20 / 20, `PrimaryButton` `income_show`. It is always available (rule 13).

One tap: both fields show the same date, one filled circle, `income_hint_last`, «Göstər» shows that day. The second tap on an earlier day starts anew. Not available days: `text.tertiary`, no ripple.

At large text the fields stand one under the other, caption on the left and date on the right; day numbers stop at the circle, weekday names shrink to their cell (as in the code). At 320 and 200 % the grid with the hint is higher than the room between the header and the footer: it scrolls (measured in a window of 320 × 693).

## 4. Large text and narrow screens

Checked at 320, 375 and 430, text 100, 130 and 200 %, AZ, RU and EN, both themes, 11 views × 7 states: no text is cut, nothing is wider than the screen, contrast ≥ 4.5:1 for text except what is not available (measured).

- The labels of the switch are one line and one size (D-302). Measured at 200 %, where the full size is 28: AZ 21 at 320 and 27 at 375; RU 15 and 19; EN 18 and 22.
- `StaleNotice` puts the button under the text at large text, as in the code.
- Targets are at least 44 × 44. The exception is the days of the grid: 44 high and a seventh of the sheet wide, 40 at 320, the same as in «İstirahət günləri» (AC49).

## 5. Motion

- The screen opens and closes with the usual transition of a route, the sheet with the usual one of a sheet.
- A change of the period, of the switch and of the sum has no motion of its own: the new caption and the grey block appear at once.
- «Remove animations» / «Reduce motion»: the grey blocks do not pulse; the look is the same, nothing is hidden behind motion.

## 6. Screen reader

- Order: back, title, switch, previous arrow, caption, next arrow (or the date button), notice, sum card, rule line.
- Segment: a button with its label, selected or not. The arrows: `a11y_income_prev`, `a11y_income_next`; not available is announced as such.
- The sum card is one live region: «Dekabr 2026: 2 952,50 ₼, 85 qeyd»; with nothing completed `income_empty` and `income_empty_hint` follow. While loading `a11y_loading` once.
- The date button: the dates, then `income_pick_title`.
- Sheet: the title is a header; the fields are read as text «Başlama, 21 dekabr»; the hint is a live region; days as in `DateRangePicker` («30 dekabr, Bu gün», selected, not available).

## 7. Texts

All keys and texts are in `specs/tasks/R1/FB-17-income-period.md`, part «Localization»; this file adds none. In AZ, RU and EN they fit the places above; AZ is still to be proofread by a native speaker.
