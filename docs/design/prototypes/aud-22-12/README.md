# AUD-07 · Variants after Tural's acceptance 22.12.2026

**Date:** 22.12.2026 · **Author:** Aleksandra · **Basis:** acceptance feedback 22.12 (items 1, 4, Tural's decisions 19:12 / 19:32) · **Status:** waiting for Tural's choice. Nothing here is in Figma; source of visuals = these prototypes.

Open `index.html` (overview + screenshots) or a page directly. Each page has a demo panel: screen (variant), state, theme (dark / light) and the AZ / RU / EN text table. URL: `?screen=<id>&state=<id>&theme=dark|light`.

| Page | Topic | Variants | Recommendation |
|---|---|---|---|
| `fab.html` | 1. Centre SHEASY button in the bottom nav (`SheasyFab`) | current + A «Təmiz» / B «Düz» / C «Kontur» | **A**: same brand gradient and 3 px ring, blue glow removed, neutral grey shadow |
| `unclosed.html` | 2. Home block «Bağlanmamış qeydlər» | A list block / B one card at a time | **A**: up to 3 rows, one-tap «Tamamlandı» + undo toast, ⋯ for the rest |
| `partial-day.html` | 3. Partial working day on one date | B from Calendar day / A from İş qrafiki | **B**: Təqvim → day → «İş saatları · Dəyiş» → the existing day editor sheet for that date |
| `signin-email.html` | 4. Sign-in e-mail: format hint, why «Kodu göndər» is off | 1 variant, 8 states | — (change of an existing screen) |

## Notes per topic

1. **Glow cause (code):** `apps/mobile/lib/core/navigation/sheasy_fab.dart` draws `BoxShadow(blue500 @ 55 %, blur 28, y 8)` (Pro: amber500) — it bleeds over the 3 px ring in `screenBg`. Token: `shadow.fab` in `tokens.json` ("Brand glow 55 % + contact shadow"). Variant A = replace it with a neutral shadow; proposed new token `shadow.fabNeutral` (light `#11182726 0 1 3` + `#1118271F 0 6 14`; dark `#00000099 0 1 3` + `#00000066 0 6 14`), defined in `aud.css` until Tural chooses. All other pages here already show the SHEASY button as A.
   Found while checking: the code fills the button with `AppColors.fabGradient` = blue300 → blue500 → blue700 (3 stops), while the tokens and the prototypes use `gradient.brand` `#1A56DB → #3B82F6`. Not decided here, sent to Nigar for `open-questions.md`.
2. **«Məbləğ»** counts only «Tamamlandı» (acceptance item 7), so closing a today's appointment raises it; yesterday's go to their own day. Undo («Geri al», 5 s) instead of a confirmation dialog. Price change on completion — Tural's decision 22.12.
3. **Assumptions for Sergei's spec:** one date at a time (ranges stay «Bütün gün bağlı» only); same limits as the weekly day (≤ 3 breaks inside hours); after saving — the existing conflicts check (appointments are not cancelled); hours are prefilled from the weekday; «Adi qrafikə qaytar» deletes the exception. In variant B the «İş günü» switch off = whole day closed for that date, so the day-off-for-one-date flow also gets a calendar entry.
4. **Hint logic** (client-side, same validity rule as now): empty → example; no «@» → add «@»; nothing after «@» → mail service; no dot in the domain → finish the ending; space → no spaces; valid → green «Ünvan düzgündür» and the button turns on. Neutral colour while typing, red only after leaving the field. The old example `ad@nümunə.az` is replaced: a domain with ü / ə confuses and may itself fail validation.

## 💡 Proposals (not part of the variants, separate decision)

- Sign-in: keep «Kodu göndər» always enabled and show the hint as an error on tap (disabled buttons hide the reason; NN/g, Smashing). Bigger change of A2 behaviour, so only a proposal.
- «Bağlanmamış qeydlər»: bulk «Hamısını tamamla» for 5+ items — risky for money totals, not included.

## Benchmarks (search results, pages not studied in depth)

- One-day hours from the calendar / shift: Fresha team shifts — https://www.fresha.com/help-center/knowledge-base/calendar/252-schedule-and-update-team-shifts ; MoeGo "date override" — https://help.moego.pet/en/articles/11774243-date-override ; Wix Bookings staff hours — https://support.wix.com/en/article/wix-bookings-editing-your-staff-members-working-hours
- FAB elevation (neutral shadow, no coloured glow by default): Compose Material 3 `FloatingActionButtonDefaults` — https://developer.android.com/reference/kotlin/androidx/compose/material3/FloatingActionButtonDefaults
- Disabled buttons and hints: NN/g — https://www.nngroup.com/videos/why-disabled-buttons-hurt-ux-and-how-to-fix-them/ ; Smashing — https://smashingmagazine.com/2021/08/frustrating-design-patterns-disabled-buttons/

## Build and check (from repo root)

```
python3 -I docs/design/prototypes/aud-22-12/build.py
python3 -I docs/design/prototypes/aud-22-12/shots.py          # all screen × state × theme, deviceScaleFactor 2
python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/aud-22-12/{fab,unclosed,partial-day,signin-email}.html
```

`shots.py` takes `PW_CHROMIUM=<path>` if Playwright's own Chromium is missing. Note: `check.py` also writes default-state screenshots into `screenshots/` under its own names; on 22.12 it was run on a copy so the folder holds only `shots.py` output.

22.12.2026: 90 views (fab 18, unclosed 28, partial-day 28, signin-email 16), 0 console errors, 0 touch-target failures, 0 contrast failures. Screenshots: `screenshots/<page>_<screen>[_<state>]_<dark|light>.png`.
