# W1 — Public booking page `sheasy.az/<slug>`

Status: implemented (UI-10, FB-08, TECH-39, FB-15); the master address (FB-11) and the TECH-58 / TECH-64 tails (W-1…W-4, W-7…W-9, CAND3-1) are in the acceptance build, not accepted by Tural yet · Authors: Aleksandra (design), Fidan (update 22.12.2026)
Tasks: UI-10, FB-08, TECH-39, FB-15, FB-11, TECH-58, TECH-62, TECH-64, TECH-69 · Decisions: D-31, D-33, D-34, D-43, D-44, D-47, D-48, D-53, D-107, D-108, D-118, D-125, D-137, D-138, D-139, D-140, D-141, D-154, D-155, D-162, D-170, D-171, D-172, D-176, D-177, D-178, D-182, D-191, D-316, D-320, D-382, D-383
Updated 22.12.2026 by Aleksandra: the master address on step 1 and on the confirmation (FB-11). See «Master address».
Updated 23.12.2026 by Sergei (batch 5, TECH-69 W-1…W-3, Aleksandra's notes, PO decision D-191): header gaps 4 px below 360 px and the step caption on one line; 8 px under the title row of step 2; the master phone on the confirmation as `+994 XX XXX-XX-XX`, never wrapped, `tel:` compact.
Updated 22.12.2026 by Sergei: the client name is required and may contain any visible characters; server-error mapping on submit (Tural's decisions 22.12.2026, FB-15, web PR #199); on this page a name with a link, `@` or a phone number is rejected (D-140). See «Form validation and server errors (step 3)».
Updated 23.12.2026 by Sergei (DOC-04): the form is kept on Back / Forward and on a language switch (D-177); `BOOKING_REJECTED` has its own text (D-176); the CTA hint names the first missing thing (D-176); a gone master on step 2 (W-8); narrow-screen wrapping (D-182); the 404 tab title (CAND3-1); `data-nosnippet` on the address (D-171).
Updated 25.12.2026 by Sergei (TECH-142, **not implemented yet**; every such rule is marked «TECH-142»): consent tap, controls that are off while sending, 404 pages, no-break spaces, refused paste of a number, narrow screens and large text.
Updated 30.12.2026 by Sergei (FB-20, FB-21, TECH-188, TECH-189, **not in the build `56c3944`**): the policy opens over the page; a consent line instead of the checkbox; the header, the master name and the action bar in a narrow window (Safari «aA»); the two fields look the same. Rules and criteria: [FB-18-21-tural-remarks-30-12.md](../tasks/R1/FB-18-21-tural-remarks-30-12.md). The look (Aleksandra, 30.12.2026, awaiting the PO) is in the parts «Look» of the sections «Consent», «Privacy policy over the page» and «Narrow window».
**Visual source:** the policy over the page, the consent line, the header in two lines, the narrow window and the look of the two fields (FB-20, FB-21, TECH-188, TECH-189): prototype `docs/design/prototypes/booking-page/fixes-30-12/index.html`. The rest: prototype `docs/design/prototypes/booking-page-fb08/index.html` (screen «После», accepted by Tural for FB-08; screen «Адрес мастера» = `?screen=address` for FB-11). Older prototypes `docs/design/prototypes/booking-page/variant-a.html` / `variant-b.html` are history only. Not in Figma.
**Code:** `apps/web/src/components/booking/*`, `apps/web/src/components/LocaleSwitch.tsx`, `apps/web/src/lib/format.ts`.
This file is the screen spec that UI-10 calls `specs/web-pages/master-public-page.md`.

## Flow

Three short steps (D-53, variant B) plus a confirmation screen:

1. **Xidmət seçin** — tap a service card → step 2.
2. **Vaxt seçin** — tap a day, tap a time. The time is only **highlighted**; the client moves on with the sticky button **«Davam et»** (D-108, no auto-advance). A mis-tap costs nothing: the client taps another time.
3. **Məlumatlarınız** — name, phone → «Qeydiyyatı təsdiqlə»; the tap is the consent (D-382).
4. **Confirmation.**

Happy path: service 1 + day 0–1 + time 1 + «Davam et» 1 + name + phone + submit 1 = 6 taps (the first day with free time is selected automatically).

### Step in the URL and Back

- The step lives in the query string: `/<locale>/<slug>` = step 1, `?step=2`, `?step=3`. Moving forward pushes a history entry (`history.pushState`), so the browser Back button and the iOS swipe go to the previous step **without reloading the page** and without a server request (D-108).
- Back from step 3 returns to step 2 with the service, day and highlighted time kept; Back from step 2 returns to step 1.
- The back arrow in the header, «Dəyiş» on the service chip (step 2) and «Dəyiş» on the summary card (step 3) all do the same as browser Back.
- The shown step is capped by what is selected: `?step=3` without a service and a time shows step 2 or step 1. Such a stale `?step=` is replaced (not pushed) on the next move, so Back never lands on a step that cannot be shown.
- After `SLOT_UNAVAILABLE` on submit the page goes back to step 2 (history Back), clears only the taken time, keeps the chosen day and reloads the slots (TECH-136).

### Language switch keeps progress (TECH-39, D-177)

- AZ / RU / EN in the header switches the language on any step, except while the form is being sent: then the three buttons are disabled (opacity 50 %), so the answer is not lost (TECH-136). «Dəyiş», the policy link and the back arrow of the header are disabled in the same way (TECH-142). The switch keeps the client where they were: same step, same service, same day and highlighted time, and on step 3 the typed name and phone.
- How: the switch keeps the query string (`/az/<slug>?step=2` → `/ru/<slug>?step=2`) and replaces the current history entry. The selection (service id, slot `startsAt` + `localTime` and its date, the chosen day `day`) is kept in `sessionStorage` under `sheasy:booking:<slug>` and restored before paint after the page remounts in the new language. A reload of the same tab restores it too.
- Personal data (D-177, D-118): name and phone are kept **only in the page memory** (a map per master slug, `drafts` in `BookingFlow.tsx`), never in `sessionStorage`, `localStorage`, a cookie or the URL. They survive browser Back / Forward between steps and a language switch, because neither reloads the document (checked in Chromium, TECH-64 W-4). After a reload of the tab and after a successful booking (`201`) the form is empty. The honeypot `website` and the captcha token are not kept.
- The stored day and the date of the stored time are accepted only when each is a real date from today to today + 30 days (Asia/Baku). Any other value is dropped as if it had not been saved: no day → the first day with free time, no date of the time → no time; the service is kept. The stored time is also dropped when `startsAt` or `localTime` is not a string. Damaged day with a valid stored time → the day of that time (TECH-136). A stored time that is not in the loaded free times of its day (passed or taken) is dropped once the day loads; the service is kept and «Davam et» stays disabled until a new time is picked. A stored service that the master has removed is ignored (step 1). The entry is removed after a successful booking. If `sessionStorage` is unavailable (some private modes) the page works as before, only without keeping the selection across a language switch.
- History: each entry keeps the language it was shown in. Back after a switch shows the previous step in the language that step was last seen in. Accepted for release 1 (D-172): after a language switch and a refusal («time taken», «service unavailable») the first browser Back shows the same step in the previous language; «Back» and «Dəyiş» always in the chosen language — after release 1.

## Layout

Frame 390 × 844, mobile-first; desktop: same column, max width 480, centred. Light theme by default, dark via `prefers-color-scheme: dark`, no toggle. Colours, type and spacing only from `packages/design-tokens`.

- **Step 1 header** (min 56): wordmark «Sheasy» (`text.accent`) + language switch. Master block: initials avatar 64 (`bg.accentSubtle`), `displayName` (24 bold), sectors joined «·» (secondary); under it the address, if the master opened it to everyone (see «Master address»). No photo, reviews or embedded map (D-34). 3-segment progress bar (segment 1 filled).
- **Steps 2–3 header**: sticky, compact (min 56): back arrow (44 × 44), initials avatar 36, master name, «Addım n / 3», language switch; 3-segment progress bar below (segments ≤ n filled, decorative, `aria-hidden`). Gaps between the header items: 4 px on screens narrower than 360 px, 8 px from 360 px (D-191). The name wraps, a word longer than the line breaks: up to three lines in a window from 320 px, then «…» (PO decision, 30.12.2026); without a limit below 320 px, where the header is not sticky (TECH-188). The step caption «Addım n / 3» / «Шаг n / 3» / «Step n / 3» under it stays on one line and whole at 320 and 360 px, in light and dark (TECH-69 W-1). The 44 × 44 buttons never shrink.
- **Language switch**: three buttons AZ / RU / EN, each 44 × 44, selected = `accent.fill`; the choice is also saved in the `NEXT_LOCALE` cookie.
- **Step 1 «Xidmət seçin»**: one card per service from `PublicMaster.services` (active and shown online, D-107), min 76 high: name, «45 dəq», price on the right, chevron. Whole card = button.
- **Step 2 «Vaxt seçin»**:
  - Selected service as a flat chip (`surfaceRaised`): name, «duration · price», «Dəyiş».
  - Title row: «Vaxt seçin» + month range of the 30-day horizon («dekabr – yanvar 2027»); pill «Bakı vaxtı ilə» when the device time zone is not Asia/Baku. Narrow screens (D-182): the title never wraps; the pill and the month range never wrap inside; when they do not fit next to the title, they move to the line under it. No horizontal scroll at 320 px. 8 px under the title row, also when the pill and the range moved to the second line (D-191, TECH-69 W-3).
  - **Day ribbon**: 31 tiles (today + 30 days), each 60 × 76 at normal text size and equally larger with large text (TECH-142, see «Narrow screens and large text»), horizontal scroll with snap. Tile: «Bu gün» / «Sabah» / short weekday, day number, green dot when the day has free time. A day without free time (day off, full, break — no reason shown, D-43) is dashed, `text.tertiary`, label «Bağlı», disabled. Selected day = `accent.fill`. Default selection: the day the client chose or else the first day with free time. The chosen day survives «time taken», a language switch and Back from the form; the ribbon is scrolled so that it is visible; choosing a service on step 1 resets it (TECH-136). Slots load in 7-day windows: the first at once, the next ones as the ribbon scrolls, three tiles ahead, so a closed day looks closed before a tap; tapping a day outside the loaded range loads its window. On the selected tile «Bağlı» has the colour of the tile text (`text.onAccent` on `accent.fill`), contrast ≥ 4.5:1 in both themes.
  - Day title «22 dekabr, çərşənbə axşamı».
  - **Times grouped** Səhər (before 12:00) / Gündüz (12:00–16:59) / Axşam (17:00 and later), Baku time. Each group: icon + name + «n vaxt», then one horizontal row of chips with snap and an edge fade. Chip 48 high, min 84 wide. Empty groups are hidden. Selected time = `accent.fill` + halo ring.
  - **Sticky action bar** above the browser chrome: summary «27 dekabr, bazar · 11:00» + price, then the 56 px button «Davam et». Without a selected time the button is disabled and the hint «Yuxarıdan uyğun vaxtı seçin» is shown under it.
- **Step 3 «Məlumatlarınız»**: summary chip (`surfaceRaised`): «service · price», «date · time · duration», «Dəyiş» → step 2. Fields «Adınız» (`autocomplete=name`) and «Telefon nömrəsi» with fixed «+994» prefix, mask `XX XXX-XX-XX`, `inputmode=tel`; editing — see «Phone field». No consent checkbox: the consent line in the action bar (see «Consent», D-382). Turnstile 300 × 65 only when `captchaRequired=true`. Honeypot `website` off-screen. Sticky action bar: summary «date · time» + price, 56 px button «Qeydiyyatı təsdiqlə»; while the form is not valid the button is disabled and the hint under it names the first missing thing in field order (D-176, see «CTA hint»); the last line of the bar is always the consent line. Both fields look the same (TECH-189): the focus ring goes around the whole field, with «+994» inside it for the phone; while sending both whole fields are at 50 % opacity. Look: the ring is 2 `border.focus` with an offset of 2, outside the border and along its corners; with an error the border `status.error` stays inside the ring, so both are seen; the captions above and the error text are not faded, the phone in two lines (large text) has one ring around both.
- **Confirmation**: success circle 72 (`status.successSubtle` / `status.success`, D-26), «Qeydiyyatınız təsdiqləndi», «Sizi gözləyirik, {name}!». Details card: Usta, Xidmət, Tarix, Vaxt, Qiymət, «Nömrəniz» — the client's own number as it was sent to the master, `+994 XX XXX-XX-XX`, on one line (with large text it may wrap after `+994`, TECH-142), so a mistake is visible (TECH-136). It is taken from the sent request and kept only in the page memory (D-118). Card «Ünvan», if the master has an address (see «Master address»). Card «Ustanın nömrəsi»: the label on its own line, under it the phone + «Zəng et» (`tel:` link styled as a button) + hint `call_to_change`. A phone `+994` + 9 digits is shown as in the app, `+994 XX XXX-XX-XX` (`+994501234567` → «+994 50 123-45-67»); a phone of another form is shown as received; the `tel:` link keeps the compact number, `+` and digits only (`tel:+994501234567`) (D-191, TECH-69 W-2). Narrow screens (D-182, same rule as the title row of step 2): the button label never wraps, the phone wraps only after `+994` and only with large text (TECH-142); the button moves under the phone only when they do not fit side by side, and stays inside the 16 px card padding. With the grouped phone this happens up to 320 px in EN, 350 px in AZ and 375 px in RU; accepted from screenshots (D-191). No cancel or reschedule control (D-44).
- **Footer** (step 1, confirmation, «not accepting bookings», 404, legal pages): «Online qeyd: Sheasy» + «Məxfilik siyasəti» (44 high); the link opens the policy over the page (see «Privacy policy over the page»).
- **Pressed state**: everything tappable scales to .97 with a raised background; the CTA uses `accent.fillPressed`.

## Consent (FB-21, D-382)

- The line `form.consent_line` stands under the CTA of step 3 in every state of the form, after the hint. Its link «Məxfilik siyasəti» opens the policy over the page, never sends the form and is off while the form is sent.
- The tap on the CTA is the consent. Every submit sends `consentAccepted: true` and `locale`, the language in which the line is shown; the server stores the time, the policy version and that language, as before.
- For a screen reader the line is the description of the CTA and also plain text with a link.

Look (Aleksandra, 30.12.2026; «measured» here and below = prototype `fixes-30-12`, Chromium, Inter):

- `text-xs` (12) with a line height of 18, weight 400, `text.secondary`, centred, lines of even length (`text-wrap: balance`). 14 px below the CTA or below the hint, the bar keeps its bottom padding (12 or the safe area).
- Link: `text.accent`, underlined, `underline-offset-2`, the same weight. It is one block (`inline-block`): it moves to the next line whole and splits inside only when it is wider than the line. While sending 50 % opacity, like the other controls that are off.
- The zone of the link is 44 high: 14 above its line and 12 below. It ends exactly at the CTA or at the hint and does not go out of the bar.
- Lines at 100 %, measured: AZ and EN one from 375 px and two at 320 and 360 px; RU two on every width from 320 px; at 197 px AZ and EN three, RU four.
- Height of the bar of step 3 with the line at 100 %, measured, valid form / with a hint of one line: 320 px AZ 179 / 203, RU and EN 159 / 183; 375–430 px AZ and EN 141 / 165, RU 159 / 183. In the windows 390 × 664 and 320 × 568 the button and the line are whole without scrolling, and the bar is below 40 % of the height (227 at 568).
- Contrast at least 4.5:1 for the line and the link in both themes (measured).

## Privacy policy over the page (FB-20)

- The link in the form and in the footer of every page, except the policy page itself, opens the policy over the current page: title, version date, full text in the page language, the same as on `/<locale>/legal/privacy`. No navigation, no new tab, no request.
- A visible button `policy.close`, at least 44 × 44, stays on the screen while the text scrolls. Escape, browser and Android Back and the iOS swipe close the sheet too and leave the client on the same step.
- After closing everything is as before: step, service, day, time, name, phone, messages, confirmation, scroll position. Closing never leaves the booking page, also after a reload or browser Forward. The name and the phone are never put into storage, the address or the history entry.
- The page under it does not scroll and cannot be tapped or read; the focus goes into the dialog and back to the link.
- `/<locale>/legal/{privacy|terms}` stay for direct links, without a return button (PO decision, 30.12.2026). The link keeps that address, so «open in a new tab» works, and a browser without dialogs behaves as before FB-20.

Look (Aleksandra, 30.12.2026). One component, `<dialog>`; three sizes by the width of the window:

| Window | Place and size |
|---|---|
| 320–639 px | a sheet at the bottom: full width, 24 px of the dimmed page stay visible above it (height 100dvh − 24), top corners `radius.2xl` (24) |
| below 320 px (Safari «aA») | the whole window, no corners, no page around: every pixel is for the text |
| 640 px and wider | a window in the centre, 560 wide, as high as its text, at most 720 and 48 px from the top and the bottom; corners 24, border 1 `border.default` |

Why a sheet and not a full screen on a phone: the strip of the page above shows that the client has not left the booking, and it is the way the sheets of the app look.

- **Colours:** `bg.surface`, `text.primary`; the page under it is dimmed with `bg.overlay`. Both themes by the same tokens.
- **Top part**, always visible, does not scroll: title `legal.privacy` on the left (18 / 28, weight 700, wraps, «конфиденци-альности» with its soft hyphen; 16 / 24 below 320 px) and the button on the right. Padding 12, on the left 20 (below 320 px: 4 / 8 / 4 / 16). Height 69 with a title of one line, 81 with two (RU at 375 px), 109 with three (RU at 320 px), measured.
- **Button `policy.close`:** Lucide `x` 18 and the word «Bağla», both: the cross is known, the word says it without a guess. 14 / 600 `text.primary` on `bg.surfaceRaised`, `radius.md` (12), at least 44 high, padding 12 / 16, gap 6; the word never wraps; pressed as everything tappable. When the longest word of the title and the button do not fit side by side, the button takes the first line, on the right, and the title goes under it: the button is always on top.
- **Border:** a line 1 `border.default` between the top part and the text, always there, not only while scrolling.
- **Text:** `legal.version` first (`text-xs`, `text.secondary`), then the text with the sizes of the legal page: paragraphs and lists 14, line height 1.625, headings 16 / 600 with 24 above. Padding 16 / 20 / 24 (16 at the sides below 320 px), at the bottom not less than the safe area. Only this part scrolls and it does not pass the scroll on to the page.
- **A tap beside it** closes it, also on the 24 px strip; below 320 px there is nothing beside.
- **Motion:** opens in 200 ms, `ease-out`, from 24 px below with a fade; closes at once. With «reduce motion» it appears at once.
- **Focus:** on the button at opening, after closing on the link. The ring of focus is the usual one of the page and shows for the keyboard only.
- **Large text, 200 %:** the same rules; measured at 320 × 568 in RU: the button is on its own line, everything is whole and the text scrolls under it.

The pages `/<locale>/legal/{privacy|terms}` do not change, except their header (TECH-188).

## Narrow window: page zoom in Safari (TECH-188)

The button «aA» in Safari on iPhone most likely zooms the page, so the window becomes narrower (inferred from the code and the findings of 30.12.2026; to be measured before the change). Supported: iPhones 375–440 wide at 100–200 %, that is a window from 187 px.

- Every page header with the wordmark: when the wordmark and the language switch do not fit with 8 px between them, the switch goes whole to a second line, on the right, 4 px below. The three buttons stay 44 × 44 in one row.
- No page scrolls sideways; below 320 px a long word may break anywhere.
- **Below 320 px** the action bar and the header of steps 2–3 are not sticky: they stand in the flow of the page, the bar last and whole. From 320 px they are sticky and the bar covers at most 40 % of the window.
- The message after a failed submit (TECH-160) is brought into the visible part of the window whether the header and the bar are sticky or not.

Look (Aleksandra, 30.12.2026):

- **Header with the wordmark** (step 1, «not accepting bookings», temporary failure, 404, legal pages): a row that wraps, gap 8 between, 4 between the lines, at least 56 high. The wordmark is 20 / 28; the switch keeps its look and stands at the right edge, on the second line too. With the padding of 20 it stands beside from 254 px (measured with Inter 800 in place of Bricolage Grotesque, so the exact width may differ by a few px): at 262 px (150 %) beside, at 197 px (200 %) under.
- **Compact header of steps 2–3.** Order in the row as now: back 44 × 44 · avatar 36 · name and «Addım n / 3» · switch; all centred by height; gap 4, from 360 px 8; between the lines 4; 8 between the switch on its own line and the progress bar. Name 14 / 20, weight 600, padding 4 above and below the pair of texts; the row is at least 56 high and grows with the name.
- **Who gives way, in this order:**
  1. the name wraps between words;
  2. the avatar disappears when the longest word of the name or «Addım n / 3» does not fit beside it whole;
  3. below 320 px the switch goes whole to the second line when they still do not fit; the avatar comes back if there is room now. From 320 px the switch goes there only when «Addım n / 3» does not fit (large text), as now;
  4. a word wider than the line splits inside;
  5. from 320 px the name ends with «…» after the third line; below 320 px it has no limit.
- Height of the header at 100 %, measured (AZ): one line of the name 68, as now; two 76; three 96. Below 320 px, with the switch on the second line: at 262 px 112 for «Audit Test», 132 for «Gülnarə Məhəmmədəliyeva» and 172 for a name of 60 characters; at 197 px 112, 152 and 192.
- **«Gülnarə Məhəmmədəliyeva» at 100 %:** at 390, 393 and 430 px two lines and the avatar; at 360 and 375 px two lines without the avatar; at 320 px three lines, the surname splits («Məhəmmədəliy-eva» without a hyphen).
- **The bar below 320 px** is the last block of the page, with its line above, its colours and paddings; no shadow, nothing over the form. The page ends with it.
- Checked: windows 187 × 330 … 319 × 540, and 320–440 px at 100, 150 and 200 %, AZ, RU, EN, four names, 8 views, 2340 pictures in total: no sideways scroll, the switch and the back button whole, contrast at least 4.5:1 (measured). Safari was not run.

## Narrow screens and large text (TECH-142)

Width 320–440 px, text at 100 % and 200 %, AZ / RU / EN, every screen of the page:

1. The page never scrolls sideways; only the day ribbon and the rows of times scroll inside themselves.
2. No text is cut, covered or outside the screen, its button, tile or card. «…» is allowed only for the service name in the chip of steps 2–3 and after the third line of the master name in the compact header (TECH-188); the price, duration, date and time are always whole.
3. What does not fit side by side moves to the next line and the block grows. This also holds for the title «Vaxt seçin» and the month range, which stay on one line only while they fit (D-182).
4. A long word in the master name or a service name breaks inside; the page's own words do not, except three that move to a new line whole and split with a hyphen only when wider than the line: «Qeydiyya-tınız», «подтверж-дена» (title of the confirmation), «конфиденци-альности» (consent line).
5. The summary above the CTA wraps, so the time is always visible; the price goes under it, on the right, when there is no room beside. The bar is the last block of the page and sticks to the bottom. It covers at most 40 % of the window: a taller bar shows its top (the summary), the rest appears at the end of the page.
6. At 100 % the look does not change, except for the cases where the text was cut: the date summary and the price in the chip, a long word in the master name; and for line breaks: a duration is never split, «·» stays at the end of a line; and for the day number, which is now at one height in all tiles.
7. **Day tiles**: at least 60 × 76, then they grow with their content (2 px at the sides, 6 px above and below); all 31 are equal, the widest label sets the size. The number stands at the same height in every tile, with a dot or with «Bağlı», at 100 % too. The label is always one line, «Bağlı» / «Закрыто» / «Closed» stays a whole word. At 200 %: AZ 79, RU 97, EN 112 wide, 127 high; at 320 px at least two whole tiles and the edge of the next one are visible.
8. **Compact header**: when «Addım n / 3» does not fit, the initials avatar disappears; when that is not enough (320 px, AZ, 200 %), the language switch moves to a second line, on the right, at least 8 px above the progress bar, and the avatar stays. The initials do not grow with the text.
9. **Chip of steps 2–3**: «Dəyiş» moves under the text, on the right. On step 3 the price stands beside the service name only when both fit whole; otherwise it goes to the next line and the name takes the full line. Only the name gets «…». The text column is never narrower than 55 % of the chip.
10. **Phone field**: `+994` goes above the number, the field grows.
11. **Confirmation**: values stand either all beside their labels or all under them, aligned right: at 100 % all beside, at 200 % all under, on every width 320–440 px; sizes between may mix; a phone number wraps only after `+994`; the title keeps its size.
12. **Wordmark**: «Sheasy» in a page header is a logo and does not grow with the text anywhere on the site, the legal pages included. **Step 1, «not accepting bookings», 404**: the wordmark stands at least 8 px from the language switch. The 64 px avatar stands beside the master name while the longest word of the name fits there, otherwise above the name, on the left, on any width and at 100 % too (one long word like «beauty_studio_baku_center»); its initials do not grow. «Addım 1 / 3» is never split and goes under the title when there is no room beside. In a service card the price goes under the duration, on the right. A wrapped privacy link in the footer is centred.
13. Icons do not grow with the text.

Source of the look: `prototype: docs/design/prototypes/booking-large-text/index.html`. Exact rules: `specs/tasks/R1/TECH-142-booking-page-leftovers.md`, «Решает Aleksandra».

## Dates and times

- All dates are Asia/Baku calendar dates; times are the `localTime` the API returns. No conversion through the device time zone.
- AZ month and weekday names come from our own table in `apps/web/src/lib/format.ts`, not from `Intl` (Chrome and Android Chrome ship no `az` locale data and show «M12 22, Tue»). The strings are the same as full-ICU `az-AZ` (Node, Safari): «22 dekabr, çərşənbə axşamı», short weekdays «B., B.E., Ç.A., Ç., C.A., C., Ş.». RU and EN use `Intl`.
- Money: «30 ₼», «70,50 ₼», with U+00A0 before the sign.
- No-break spaces (TECH-142): U+00A0 between a number and its unit in a duration («45 dəq», «1 saat 30 dəq»; an ordinary space between hours and minutes) and between the day number and the month in a long date.

## States

| State | What the client sees |
|---|---|
| services (default) | Step 1 |
| slots loading | Skeleton: three groups of 4 chips |
| time | Step 2, first day with free time selected, «Davam et» disabled + hint |
| time selected | Chip highlighted, summary in the action bar, «Davam et» enabled |
| day empty | Card `no_slots_day` under the ribbon and the button `next_free_day` (44 high): the free day with the smallest distance in days from this one, before or after it, from today to today + 30 days; on a tie the later day. The button appears only when every day that could be nearer is loaded (the missing ones are loaded by the page). No other free day → no button; once all 30 days are loaded this is «horizon empty». A tap selects that day, scrolls the ribbon to it and moves the focus to its tile |
| next week not loaded | Same as «slots error»; the days and times already loaded stay |
| horizon empty | No ribbon; card `no_slots_horizon` + «Başqa xidmət seçin» (→ step 1); no reason |
| slots error | Banner `error_generic` + «Yenidən cəhd et». No new slot request until the client taps it; one tap = one request (also when the first week is empty and the next week fails, W-8) |
| unavailable on slots | `404 MASTER_NOT_FOUND` or `409 BOOKING_UNAVAILABLE` from `GET …/slots`: the day ribbon and times are hidden, only the banner `errors.unavailable` stays, no retry; «Davam et» disabled without a hint; no new slot requests (W-8) |
| tz | Pill `baku_time` |
| slot taken | Toast `slot_taken` (top, 5 s), back to step 2, the same day selected, times reloaded, no time selected; if the day has no free time left — «day empty» |
| form invalid | CTA «Qeydiyyatı təsdiqlə» disabled + hint until the name (trimmed, 2–60 Unicode code points, any visible characters) and the phone are valid. An inline error appears when the client leaves a field (or after a tap on the CTA): `err_name_required` (empty name), `err_name`, `err_phone`; field border `status.error`. Details: «Form validation and server errors (step 3)» |
| field error (server) | `400 VALIDATION_ERROR` naming `clientName` / `clientPhone`, or `400 PHONE_NOT_ALLOWED`: error under that field, values kept, CTA disabled until the field is edited |
| check fields | `400 VALIDATION_ERROR` naming no form field: banner `errors.check_fields`, values kept |
| unavailable on submit | `409 BOOKING_UNAVAILABLE` or `404 MASTER_NOT_FOUND` on submit: banner `errors.unavailable`, CTA disabled, no retry |
| rejected | `422 BOOKING_REJECTED` on submit: banner `errors.rejected` (D-176), no retry button, CTA disabled, values kept; the reason is never named. Back to step 2 and forward again, or a reload, clears the banner |
| phone paste refused (TECH-142) | `form.err_phone_not_az` under the phone field, the number unchanged; the CTA depends only on the number in the field |
| submitting | CTA spinner; inputs, the language switch, «Dəyiş», the policy link and the back arrow disabled |
| captcha / captcha failed | Turnstile; banner `captcha_failed`, form values kept |
| limit | Banner `limit_generic` (one text for every limit, D-48) |
| network | Banner `error_generic`, CTA label «Yenidən cəhd et» (same Idempotency-Key) |
| confirmed | Confirmation; with an address — card «Ünvan»; without — no card and no gap |
| address open to everyone | Step 1: address row and «Xəritədə aç» under the master block |
| no address, or only after booking | Step 1 without the row and without a gap; the client is not told that a hidden address exists |
| unavailable | Master block without the address (the server returns `null`, also with «Hamı görsün» on) + card `unavailable`, no form |
| not found | HTTP 404 page: wordmark, `not_found` + hint. Tab title «{`notFound.not_found`} — Sheasy» («Səhifə tapılmadı — Sheasy» / «Страница не найдена — Sheasy» / «Page not found — Sheasy»), with and without JavaScript, on every 404 under `/<locale>/…` including `/<locale>/legal` and an unknown legal document (CAND3-1). TECH-142: the same page, in the language of the address and with the language switch, for `/<locale>` itself (`sheasy.az` without a master) and any deeper path without a page; a reserved path without a language (`/legal`, `/blog`, `/pricing`) gets `307` to the same path with the language. An address with a dot and without a language shows a plain AZ page with the title «Səhifə tapılmadı — Sheasy» and no switch. No master name or address in the title or metadata |

## Master address (FB-11)

Source: prototype `docs/design/prototypes/booking-page-fb08/index.html?screen=address`, screenshots `docs/design/prototypes/booking-page-fb08/screenshots/address_<state>[_light].png`. Rules: `specs/tasks/FB-11-master-address.md`. The server decides who gets the address (D-138): `PublicMaster.address` is filled only when the master chose «Hamı görsün» **and** accepts online bookings (`bookingAvailable = true`); while booking is off, the page of the master («unavailable») has no address; `PublicBookingConfirmation.master.address` is filled whenever the master has an address. The page shows what it gets and adds no logic of its own.

**Step 1 (`PublicMaster.address ≠ null`).** A full-width row 12 px under the block «avatar + name + sectors», before the progress bar; not inside the column next to the avatar, where a long address would get only 240 px at 360 px. `map-pin` icon 20 (`text.secondary`, decorative, aligned to the first line), gap 8, then the address (`bodyMd`, `text.primary`) and under it the link `booking_map` (`labelMd`, `text.accent`, underlined, 44 high). The address wraps without a limit and is never cut. Steps 2–3 (compact header) have no address.

**Confirmation (`master.address ≠ null`).** Its own card between the details card and «Ustanın nömrəsi», gap 12: after booking the order of questions is when → where → how to reach. Label `booking_address` (`caption`, `text.secondary`), the address (`labelLg`, `text.primary`, wraps, never cut), then `booking_map` as a 44 px button-styled link (`surfaceRaised`, `map-pin` icon, semibold label like «Zəng et», D-171). It is secondary: the only blue button on the screen stays «Zəng et».

**Both places**
- Link: `https://www.google.com/maps/search/?api=1&query=` + `encodeURIComponent(address)`, `target="_blank" rel="noopener noreferrer"`. Accessible name: «Xəritədə aç» + the address (`aria-describedby` on the address), so the link makes sense in a list of links.
- The address is plain text (React escaping) in `<bdi>`, with `overflow-wrap: anywhere`, so a long string without spaces does not widen the page.
- `null` → nothing is rendered: no label, no placeholder, no margin.
- The address is not added to `<title>`, `description`, Open Graph or structured data (D-162): when the master closes it again, it must not stay in link previews and search results. The step 1 row has the attribute `data-nosnippet` (D-171), so a search result does not quote it.
- No page cache: the server of the page fetches the master profile with `cache: 'no-store'` (TECH-62), so a closed or removed address disappears at the next page load. Search engines may keep their own copy for a while; the master is warned by `address_vis_public` (D-170). Showing the address on a tap instead of in the HTML is decided before the public launch (TECH-63).
- It is not stored in `sessionStorage`.

| State | `state=` |
|---|---|
| Step 1: address open to everyone | `page_short` |
| Step 1: no address or it is closed | `page_none` |
| Step 1: 200 characters, 390 / 360 px | `page_long` / `page_360` |
| Confirmation: address | `conf_short` |
| Confirmation: no address | `conf_none` |
| Confirmation: 200 characters, 390 / 360 px | `conf_long` / `conf_360` |

With 200 characters at 360 px the address takes 6 lines; the first service cards are still on the first screen (844 px high).

## Link with capital letters (TECH-136)

A path with capital letters is brought to lower case by one `307`, together with the language prefix: `/Aysel` → `/<locale>/aysel`, `/az/Aysel?step=2` → `/az/aysel?step=2`, `/AZ/AYSEL` → `/az/aysel`. The query string is kept, the address bar shows the lower-case form. A path with `%` is left as it is.

## Phone field (step 3, TECH-136)

1. The cursor stays at the place of the edit: after Backspace or Delete the next digit goes where the removed one was. The same as in the app (`AzPhoneInputFormatter`).
2. A full number (9 digits) takes no more digits. Exception: a digit typed at the end of a number that starts with `994` goes on, because the client may be typing the country code. The page takes it for any such number, the app only for one typed digit by digit (TECH-75 rules 36–37).
3. A country code (`+994`, `994`, `00994`, `+994 (0)`) or a leading `0` is dropped when there are more than 9 digits. Nine digits that start with `99` are a real number.
4. **Paste of a complete number** — exactly 9 national digits, the first one not 0, after spaces, dashes, brackets, dots, invisible direction marks (iOS adds them) and the prefix of rule 3 are removed — replaces the whole content of the field, wherever the cursor is; the cursor goes to the end. The same when the number arrives in one piece without a paste event (clipboard suggestion of the keyboard, autofill).
5. **Refused paste (TECH-142).** Anything else that arrives in one piece is refused as a whole when more than 9 digits would result (without the country code and the leading 0), when it only adds digits to a full number, when it starts with `+` or `00` not followed by `994`, or when it has no digits. The number and the cursor stay, `form.err_phone_not_az` is shown under the field whatever the field holds, the same text as in the app (TECH-75 rules 38 and 40). It does not block the CTA, stays on blur and disappears with the next change of the number. The pasted text is not stored or logged. Until TECH-142 is done: `err_phone`, and only if the number in the field is not valid.
6. A tenth digit typed on the keyboard is refused silently.

## Form validation and server errors (step 3)

Source: Tural's decisions 22.12.2026 (client name required; client names may contain any visible characters), D-139, D-140, D-141, FB-15, web PR #199 (branch `fix/AUD-01-booking-page`). The local checks are hints; the server decides (OpenAPI `CreatePublicBookingRequest`, release-1 §6.11 rule 9b and 9c).

**Local checks**

| Field | Valid when | Error under the field |
|---|---|---|
| «Adınız» (required: `required`, `aria-required="true"`) | after trim, 2–60 Unicode code points (an emoji = 1 code point, `Array.from(name.trim()).length`); any visible characters: letters, digits, brackets, emoji | empty → `err_name_required`; otherwise → `err_name` |
| «Telefon nömrəsi» (required) | 9 digits after `+994`, mobile prefix (UI-10) | `err_phone` |

1. The CTA «Qeydiyyatı təsdiqlə» is active only when both are valid (and no server field error is pending, rule 4).
2. An error appears under a field when the client leaves it (blur) or after a tap on the CTA; not while the client types in a field for the first time. Errors are announced to screen readers (`role="alert"`, as built in PR #199).
3. Values are never cleared by an error.

**CTA hint (D-176).** Under the disabled CTA the hint names the first thing that is missing, in field order; only existing texts are used:
1. The name is empty → `form.err_name_required`; the name is not valid → `form.err_name`.
2. Else the phone is missing or not valid → `form.hint_phone`.
3. Else (the form is valid locally, a server field error keeps the CTA disabled) → the text of that error: the name first (`err_name_format` or `err_name`), then the phone (`err_phone`).
4. While submitting and with the banners `limit`, `unavailable`, `rejected`, `maybe_booked` there is no hint.

**Name rule of this page (D-140).** The name reaches the master's push and the text of the WhatsApp reminder, so on this page the server also rejects a name with a link (`://` or `www.`, any case), with `@`, or with a phone number: `400 VALIDATION_ERROR {field: clientName, code: format}`. A phone number is 7 or more decimal digits with only spaces or dashes between them: `\p{Nd}(?:[\s\p{Pd}]*\p{Nd}){6,}`. The check runs after NFKC (full-width «＠», «ｗｗｗ．», «７» count) and only when the name passed the base rule. Dots, brackets, colons and letters break the digit sequence:
- rejected: «Leyla 050 123 45 67», «Leyla 050-123-45-67», «(050) 123-45-67» (the part `123-45-67` has 7 digits), «Aysel 1234567»;
- allowed: «Leyla 15.30-16.00», «Aysel 12 34 56», «Leyla (3-cü mərtəbə) 2».

The page does not block these names locally: the CTA stays active and the server answer is shown under the field (rule 6). The master's app allows such names.

**Server answers to `POST /v1/public/masters/{slug}/bookings`**

| Answer | What the client sees | `Idempotency-Key` |
|---|---|---|
| `409 BOOKING_UNAVAILABLE` (the master switched booking off or is not ready), `404 MASTER_NOT_FOUND` (the master deleted the account while the page was open, W-8) | Banner `errors.unavailable`; CTA disabled; no retry button | not used again |
| `422 BOOKING_REJECTED` | Banner `errors.rejected` (D-176); CTA disabled; no retry button; the text never names the reason. Back to step 2 and forward again: no banner, the CTA is active, the hidden honeypot field is empty, name and phone kept | new key |
| `400 VALIDATION_ERROR`, `details.fields[].field` contains `clientName` and/or `clientPhone` | Error under that field: `clientName` → `err_name_format` or `err_name` (rule 6), `clientPhone` → `err_phone`; values kept | new key for the next attempt |
| `400 VALIDATION_ERROR` without `clientName` / `clientPhone` in `details.fields` | Banner `errors.check_fields`; values kept | new key |
| `400 PHONE_NOT_ALLOWED` | Error under the phone field `err_phone` | new key |
| `409 SLOT_UNAVAILABLE`, `429 BOOKING_LIMIT_REACHED`, `400 CAPTCHA_INVALID`, network / 5xx | Unchanged: states «slot taken», «limit», «captcha failed», «network» (D-125 for an attempt without an answer) | as in D-125 |

4. A server field error (rows 2 and 4) keeps the CTA disabled until the client edits that field; editing removes the error.
5. `details.fields` is read as an array of `{field, code}`; anything else is treated as «no field» (row 3).
6. `clientName` with `code: format` → `err_name_format` when the page finds a link, `@` or a phone number in the entered name: the same check as the server, after NFKC, `/:\/\/|www\.|@|\p{Nd}(?:[\s\p{Pd}]*\p{Nd}){6,}/iu` (PR #199 `hasContactInName`). Any other `format` (an invisible character, stacked combining marks), `too_short`, `too_long` → `err_name`.

## Texts (AZ / RU / EN)

All texts of the page. `sector` names: the same as in the app (`specs/screens/M11-settings.md` → Texts). Plural forms use the ICU syntax. All rows are in `apps/web/messages/{az,ru,en}.json` of the acceptance build (candidate 4). New texts go to Tural for the AZ proofreading.

| Key | AZ | RU | EN |
|---|---|---|---|
| `common.wordmark` | Sheasy | Sheasy | Sheasy |
| `common.powered_by` | Online qeyd: Sheasy | Онлайн-запись: Sheasy | Online booking: Sheasy |
| `common.privacy_policy` | Məxfilik siyasəti | Политика конфиденциальности | Privacy Policy |
| `common.baku_time` | Bakı vaxtı ilə | По бакинскому времени | Baku time |
| `common.back` | Geri | Назад | Back |
| `common.language` | Dil | Язык | Language |
| `steps.choose_service` | Xidmət seçin | Выберите услугу | Choose a service |
| `steps.choose_time` | Vaxt seçin | Выберите время | Choose a time |
| `steps.step_details` | Məlumatlarınız | Ваши данные | Your details |
| `steps.counter` | Addım {step} / 3 | Шаг {step} / 3 | Step {step} / 3 |
| `steps.change` | Dəyiş | Изменить | Change |
| `steps.continue` | Davam et | Продолжить | Continue |
| `steps.hint_pick_time` | Yuxarıdan uyğun vaxtı seçin | Выберите подходящее время выше | Pick a suitable time above |
| `time.today_short` | Bu gün | Сегодня | Today |
| `time.no_slots_day` | Bu tarix üçün boş vaxt yoxdur | На эту дату свободного времени нет | No free time on this date |
| `time.no_slots_horizon` | Yaxın 30 gündə boş vaxt yoxdur | В ближайшие 30 дней свободного времени нет | No free time in the next 30 days |
| `time.next_free_day` (`<day>` = the date on its own line) | Ən yaxın boş gün: <day>{date}</day> | Ближайший свободный день: <day>{date}</day> | Nearest free day: <day>{date}</day> |
| `time.choose_other_service` | Başqa xidmət seçin | Выберите другую услугу | Choose another service |
| `time.slot_taken` | Bu vaxt artıq tutulub. Başqa vaxt seçin | Это время уже занято. Выберите другое | This time is already taken. Choose another |
| `time.tomorrow` | Sabah | Завтра | Tomorrow |
| `time.closed` | Bağlı | Закрыто | Closed |
| `time.morning` | Səhər | Утро | Morning |
| `time.afternoon` | Gündüz | День | Afternoon |
| `time.evening` | Axşam | Вечер | Evening |
| `time.slots_count` | {count} vaxt | {count, plural, one {# слот} few {# слота} other {# слотов}} | {count, plural, one {# time} other {# times}} |
| `form.name` | Adınız | Ваше имя | Your name |
| `form.phone` | Telefon nömrəsi | Номер телефона | Phone number |
| `form.phone_placeholder` | 50 123-45-67 | 50 123-45-67 | 50 123-45-67 |
| `form.consent_line` (new, FB-21; `<link>` = the policy link; AZ to be proofread) | Qeydiyyatı təsdiqləməklə `<link>`Məxfilik siyasəti`</link>` ilə razılaşırsınız | Подтверждая запись, вы соглашаетесь с `<link>`Политикой конфиденциальности`</link>` | By confirming the booking, you agree to the `<link>`Privacy Policy`</link>` |
| `policy.close` (new, FB-20) | Bağla | Закрыть | Close |
| `form.cta` | Qeydiyyatı təsdiqlə | Подтвердить запись | Confirm booking |
| `form.retry` | Yenidən cəhd et | Повторить | Try again |
| `form.err_name` | Adınızı düzgün daxil edin | Введите имя корректно | Enter a valid name |
| `form.err_phone` | Mobil nömrəni düzgün daxil edin | Введите корректный мобильный номер | Enter a valid mobile number |
| `form.err_phone_not_az` (TECH-142) | Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm | Нужен номер Азербайджана: +994 и 9 цифр | Azerbaijani number needed: +994 and 9 digits |
| `form.hint_phone` | Telefon nömrəsini yazın | Введите номер телефона | Enter your phone number |
| `form.err_name_required` (FB-15) | Adınızı yazın | Введите имя | Enter your name |
| `form.err_name_format` (FB-15) | Adda link, @ işarəsi və ya telefon nömrəsi olmamalıdır | В имени не должно быть ссылки, знака @ или номера телефона | The name can't contain a link, @ or a phone number |
| `errors.limit_generic` | İndi online yazılmaq alınmadı. Ustaya özünüz bildiyiniz yolla yazın | Сейчас записаться онлайн не получилось. Свяжитесь с мастером привычным способом | Online booking didn't work this time. Contact the master the way you usually do |
| `errors.maybe_booked` | Bu vaxt artıq tutulub. Ola bilsin, qeydiniz artıq alınıb — dəqiqləşdirmək üçün ustaya özünüz bildiyiniz yolla yazın | Это время уже занято. Возможно, ваша запись уже прошла — чтобы уточнить, свяжитесь с мастером привычным способом | This time is already taken. Your booking may have gone through — to check, contact the master the way you usually do |
| `errors.captcha_failed` | Yoxlama alınmadı. Yenidən cəhd edin | Проверка не пройдена. Попробуйте снова | Verification failed. Try again |
| `errors.error_generic` | Xəta baş verdi. Yenidən cəhd edin | Произошла ошибка. Попробуйте снова | Something went wrong. Try again |
| `errors.unavailable` | Usta hazırda online qeyd qəbul etmir | Мастер сейчас не принимает онлайн-записи | The master is not accepting online bookings right now |
| `errors.check_fields` (FB-15) | Məlumatları yoxlayın və yenidən göndərin | Проверьте данные и отправьте снова | Check your details and send again |
| `errors.rejected` (D-176) | Qeyd alınmadı. Səhifəni yeniləyin və yenidən cəhd edin | Запись не прошла. Обновите страницу и попробуйте снова | The booking didn't go through. Reload the page and try again |
| `errors.service_unavailable` | Bu xidmət artıq mövcud deyil. Başqa xidmət seçin | Эта услуга больше недоступна. Выберите другую | This service is no longer available. Choose another one |
| `confirmation.confirmed` | Qeydiyyatınız təsdiqləndi | Ваша запись подтверждена | Your booking is confirmed |
| `confirmation.confirmed_sub` | Sizi gözləyirik, <bdi>{name}</bdi>! | Ждём вас, <bdi>{name}</bdi>! | See you soon, <bdi>{name}</bdi>! |
| `confirmation.conf_master` | Usta | Мастер | Master |
| `confirmation.conf_service` | Xidmət | Услуга | Service |
| `confirmation.conf_date` | Tarix | Дата | Date |
| `confirmation.conf_time` | Vaxt | Время | Time |
| `confirmation.conf_price` | Qiymət | Цена | Price |
| `confirmation.conf_phone` (TECH-136) | Nömrəniz | Ваш номер | Your number |
| `confirmation.master_phone` | Ustanın nömrəsi | Номер мастера | Master's number |
| `confirmation.call` | Zəng et | Позвонить | Call |
| `confirmation.call_to_change` | Ləğv etmək və ya vaxtı dəyişmək üçün ustaya zəng edin | Чтобы отменить или перенести, позвоните мастеру | To cancel or reschedule, call the master |
| `booking_address` (FB-11, confirmation) | Ünvan | Адрес | Address |
| `booking_map` (FB-11, step 1 and confirmation) | Xəritədə aç | Открыть на карте | Open in maps |
| `notFound.not_found` | Səhifə tapılmadı | Страница не найдена | Page not found |
| `notFound.not_found_hint` | Linki yoxlayın və ya ustadan yenisini istəyin | Проверьте ссылку или попросите у мастера новую | Check the link or ask the master for a new one |

If this table and `apps/web/messages/{az,ru,en}.json` differ for an implemented text, the message files win.

## Accessibility

- Touch targets ≥ 44 × 44 (language buttons, back arrow, «Xəritədə aç», «Dəyiş», day tiles at least 60 × 76, time chips at least 48 high, CTA 56). Text contrast WCAG AA in both themes.
- Day ribbon and each time group are `listbox` / `option` with `aria-selected`; disabled days carry «…, Bu tarix üçün boş vaxt yoxdur» in the label. The progress bar is decorative; «Addım n / 3» carries the text.
- Errors and hints are announced via `aria-live`.
- Known gap: focus is not moved to the step title after a step change yet.
- Lighthouse targets (mobile): Performance ≥ 90, Accessibility ≥ 95, SEO ≥ 95.

## 💡 Suggestions (not in scope, for Tural via Nigar)

1. «Təqvimə əlavə et» (.ics download) on the confirmation. Low cost, no server change. Fewer no-shows.
