# C — Bottom bar and the central «+» button

Status: look chosen by Tural, ready for development · Author: Aleksandra · 23.12.2026 · Tasks: FB-16, TECH-121 · Decisions: D-16, D-25, D-26, D-149, D-215, D-227 and D-229 (Tural's choice of 23.12.2026: «Linza», no bezel in the dark theme)
**Source: prototype `docs/design/prototypes/mobile-fab-linza/index.html`.** Not in Figma. Token values: group `fab` in `packages/design-tokens/tokens.json`.

FB-16 changes only the button. The bar is described as it is in the code after FB-16. TECH-121 (section «Bottom inset») changes the height of the bar on phones with a bottom inset; it is proposed and waits for the choice of the PO.

## Bottom bar (no change)

- Height 72, fill `surface`, 1 px top border `surfaceBorder`. The content scrolls under it (`extendBody`). No bottom safe area is added (TECH-121 changes this).
- Four tabs of equal width around an 80 px gap: Home, Calendar, gap, Clients, Settings. Icon 22; only the active tab shows its label (`navLabel`, grows with the system text up to ×1.3). Active `accentBlue`, others `textSecondary`.

## Bottom inset (TECH-121)

Status: accepted by the PO on 23.12.2026 (D-240): one variant by Aleksandra, as D-149 asks for findings of a review; Tural sees it at acceptance. Task TECH-121, batch 9. Prototype: `mobile-fab-linza/index.html`, screens `inset34`, `inset0`, `inset24`, `inset48`.

**Problem.** The bar ignores the bottom inset. On an iPhone with the home indicator (390 × 844, inset 34) the indicator covers the bottom 3 px of the active label: «Təqvim» by 4.7 px of its width, «Müştərilər» by 11.3 px.

**Rule.** The whole content of the bar, the button included, moves up so that the label ends at the top of the inset. The 10 px under the label today become part of the inset and are not added on top of it.

- `inset` = `MediaQuery.viewPaddingOf(context).bottom`. Not `padding`: that one falls to 0 while the keyboard is open, and the bar would jump.
- Height of the bar = **62 + max(10, inset)**, the 1 px top border included. Space under the label = max(10, inset).
- The strip under the label has the fill of the bar (`surface`) down to the edge of the screen. No line, no other colour.

| Phone | Inset | Bar | Moves up by |
|---|---|---|---|
| iPhone with a home button, Android without an inset | 0 | 72 | 0, nothing changes |
| Android, gesture navigation | from the system, 24 as an example | 86 | 14 |
| iPhone with the home indicator, upright | 34 | 96 | 24 |
| Android, three buttons, drawn edge to edge | from the system, 48 as an example | 110 | 38 |

The app takes the number from the system and has no branches by platform. On Android 15 and later an app with a current target SDK is always drawn edge to edge; on older versions the system may keep its own bar outside the app, the inset is then 0 and the bar stays 72. The system may put its own light veil behind the three buttons, we leave it.

**Inside the bar.** Everything keeps its distance from the **top** edge of the bar: icon 24 below it, label 48 below it, the button 18 above the inner edge. Sizes, colours and the text limit ×1.3 do not change. The button follows the top edge by itself (it is already tied to it), no change in `sheasy_fab.dart`.

At inset 34 on a screen 844 high: bar from 748, icon 772–794, label 796–810, button 731–791, indicator from about 831. 21 px stay free between the label and the indicator.

**Taps.** A tab takes taps on the 71 px between the top border and 10 px below the label at inset 0; with an inset its area ends at the most 10 px inside the inset. The rest of the strip does nothing and passes nothing to the list under it.

**Content above the bar.** The end of every tab list is counted from the bar, not from the screen.
- Home and Calendar have a fixed 112 at the end of the list, that is 40 above a bar of 72. At 96 only 16 would be left and the last card would end under the button. New value: bar height + 40, in the code `MediaQuery.paddingOf(context).bottom + 40` (inside the body of `MainShell` this padding is the height of the bar).
- Clients and Settings already count from the bar (88 + padding): no change.
- Screens opened over the tabs have no bar: no change.

**Bottom messages (TECH-106).** The rule stays: 24 above the top edge of the bar, so messages move up together with it. The gap to the button stays 7 in the light theme and 10 in the dark one, on every phone.

**Not chosen.** Bar 72 + inset (106 on the iPhone): the 10 px under the label would come on top of the inset, 44 px of empty bar. Lifting only the labels: they would run into the icons.

### Acceptance criteria (TECH-121)

- [ ] **T1. iPhone.** Given 390 × 844 and a bottom inset of 34, When each tab is opened in turn, Then the bar is 96 high, the label ends 34 above the screen edge and the home indicator covers no label (`inset34_after_<theme>.png`).
- [ ] **T2. No inset.** Given an inset of 0, Then the bar is 72 high and icons, labels and the button are where they are now (`inset0_after_<theme>.png`).
- [ ] **T3. Android.** Given insets of 24 and 48, Then the bar is 86 and 110 high and the label ends 24 and 48 above the screen edge (`inset24_…`, `inset48_…`).
- [ ] **T4. Button.** Given insets 0, 24, 34 and 48, Then `SheasyFab` is `Size(60, 60)`, its top is 17 above the outer top edge of the bar, and all 60 rows of its centre line open the form.
- [ ] **T5. End of the list.** Given an inset of 34 and lists longer than the screen, When Home and Calendar are scrolled to the end, Then the last card ends 40 above the bar and the button does not cover it; at inset 0 the same 40.
- [ ] **T6. Message.** Given insets 0 and 34, When a tab shows a bottom message, Then it is 24 above the bar and does not touch the button (`inset34_message_<theme>.png`). Checked together with TECH-106.
- [ ] **T7. Keyboard.** Given an inset of 34 and the Clients search, When the keyboard opens and closes, Then the bar keeps its height and does not jump.
- [ ] **T8. Narrow and large text.** Given width 320, text ×2, inset 34, AZ, RU and EN, Then no label is cut and none enters the inset.
- [ ] **T9. Strip.** Given an inset of 34, When the strip under the labels is tapped in the middle, Then nothing under the bar opens.
- [ ] **T10. By hand.** On an iPhone with the home indicator, both themes: the label is clear of the indicator, and the swipe up from the edge does not open a tab.

## The button

One round glossy lens «Linza». Light theme: it sits in a light metal bezel. Dark theme: no bezel, a 2 px black gap around the lens. No coloured glow in either theme.

**Size and place.** Box 60 × 60, centred in the gap. Its top is 18 above the inner edge of the bar (under the 1 px border), its bottom 29 above the bottom of the screen while the bar is 72 high. The bar's top edge is the reference, not the screen (TECH-121). Visible circle: 60 in light, 54 in dark. It does not grow with the system text and is the same on every width; at 320 the tabs are 60 wide and 10 px stay free on each side.

**Layers, bottom to top.** All are circles in the 60 × 60 box except the gloss. Inset = distance from the box. Linear gradients run top to bottom.

| # | Layer | Inset | Light | Dark | Token |
|---|---|---|---|---|---|
| 1 | Ring + shadow | light 0, dark 3 | `#FFFFFF → #AEB7C6` | `#030712` | `fab.ring.{theme}.top / bottom / inset`, `fab.shadow.{theme}` |
| 2 | Groove | 4 | `#6B7689` | not needed (same colour as the ring) | `fab.ring.{theme}.groove` |
| 3 | Lens | 5 | radial, see below | same | `fab.free.rest / pressed` |
| 4 | Reflection | 5 | radial, centre `Alignment(0, 1.08)`, radius .4: `#7DB4FF` 80 % → 0 % | same | `fab.free.reflection` |
| 5 | Gloss | oval 30 × 13, left 15, top 7 | white 85 % → 8 % | same | `fab.gloss.top / bottom` |
| 6 | Icon | centre | `LucideIcons.plus`, 26, `#FFFFFF`, shadow `#0B2C7C` 50 %, y 1, blur 1 | same | `fab.free.icon / iconShadow` |

**Lens.** `RadialGradient`, radius .7, stops 0 / .5 / 1.

| | Centre | Colours |
|---|---|---|
| Rest | `Alignment(0, -.3)` | `#2B6CEB`, `#1A56DB`, `#0B2C7C` |
| Pressed | `Alignment(0, .4)` | `#1F5CDF`, `#174CC2`, `#0A2768` |

**Shadow of the ring.**

| | Rest | Pressed |
|---|---|---|
| Light | `#111827` 25 %, y 2, blur 4 + `#111827` 20 %, y 8, blur 16 | `#111827` 25 %, y 1, blur 2 |
| Dark | black 70 %, y 2, blur 4 + black 60 %, y 8, blur 16 | black 70 %, y 1, blur 2 |

No `BackdropFilter`, no images, no new package.

## States

| State | What changes |
|---|---|
| Rest | as above |
| Pressed | lens and icon scale to .94; pressed lens colours; reflection hidden; gloss at 25 % of its opacity and 1 px lower; shadow «pressed». The ring does not move |
| Pro (`isProProvider`) | same shape and motion, amber lens and `LucideIcons.mic`. **Preliminary**, see below |

There is no disabled, loading, badge or selected state.

**Motion.** 90 ms, `Curves.easeOut`, down and back. The button goes down on touch and comes back when the finger lifts, leaves the button or the tap is cancelled. A quick tap still plays the full way down before the way back. The form opens on release, without waiting for the animation.

**Reduce Motion** (`MediaQuery.disableAnimationsOf`): no scale, no shift, no transition. Colours and shadow still change at once, so the press stays visible.

**Pro, preliminary.** Pro is postponed (D-25), its accent colour is open (Q-08) and Tural has not seen this look. The code branch stays, so it needs values that match the new shape:

| | Values | Token |
|---|---|---|
| Lens, rest | `#FBBF24`, `#F59E0B`, `#B45309` | `fab.pro.rest` |
| Lens, pressed | `#F59E0B`, `#E08A0A`, `#92400E` | `fab.pro.pressed` |
| Reflection | `#FDE68A` 80 % → 0 % | `fab.pro.reflection` |
| Icon | `#451A03`, shadow `#FDE68A` 50 % | `fab.pro.icon / iconShadow` |

The icon is dark because white on `#F59E0B` is 2.15:1. The amber glow of the current button goes away as well.

## Touch area

- The whole 60 × 60 box takes taps, **including the part above the bar**.
- Today it does not: in a widget test on `06319d8` only 40 of the 56 rows of the button react, the top 16 are dead. The button sticks out of its `Stack`, and Flutter does not pass a tap to a child outside its parent. 40 is also below the 44 minimum.
- Next to the button, above the bar, taps still go to the content.
- The button adds nothing to the height of the bar, so list insets and bottom messages do not move.
- Suggestion, the choice is Ivan's: put the button in a `Stack` over the `Scaffold` of `MainShell`, not inside the bar. In a small test this gave 60 live rows of 60, and a tap beside the button reached the content. Making the bar itself taller would move the bottom messages.

## Behaviour and accessibility (no change)

- Tap opens the new appointment form: on the Calendar tab for the selected day, on the other tabs for today (D-215).
- Screen reader: button `appt_new` — «Yeni qeyd» / «Новая запись» / “New appointment”; on the Calendar with the day, «Yeni qeyd, 24 dekabr». Label, role and tap action stay as they are. No new texts.
- Icon contrast (worst pixel under the icon, both themes): rest 4.72:1, pressed 5.91:1, Pro 7.17:1, Pro pressed 4.80:1. The current button measured 3.41:1.

## What it touches

- `core/navigation/sheasy_fab.dart`, `core/navigation/main_shell.dart`, `core/theme/colors.dart`. `AppColors.fabGradient` and `proFabGradient` are used only by the button and go away with it.
- `test/core/navigation/main_shell_test.dart`: the expected size is now **`Size(60, 60)`** instead of `Size(56, 56)`.
- Bottom messages (TECH-106): the offset stays 24. The air above the button becomes about 6 instead of 8, because the button is 2 px higher.

## Acceptance criteria

- [ ] **AC1. Light.** Given the light theme, When any tab is open, Then the button has the light bezel, the dark groove, the blue lens with gloss and a white «+», as in `w390_default_light.png`, and no blue glow around it.
- [ ] **AC2. Dark.** Given the dark theme, When any tab is open, Then there is no bezel, only a black gap around the lens, as in `w390_default_dark.png`, and no blue or grey ring.
- [ ] **AC3. Theme switch.** Given Home is open, When the theme is switched with the header button, Then the button changes its look at once, without a restart.
- [ ] **AC4. Press.** Given either theme, When a finger is held on the button, Then the lens sinks and darkens and the gloss fades, as in `w390_pressed_<theme>.png`; When the finger lifts, Then the form opens and the button returns to rest.
- [ ] **AC5. Cancel.** Given the button is held, When the finger slides off and lifts, Then the button returns to rest and no form opens.
- [ ] **AC6. Reduce Motion.** Given Reduce Motion is on, When the button is held, Then nothing moves or scales and the colours still change.
- [ ] **AC7. Top of the button.** Given any tab, When the button is tapped 1 px below its top edge, in the middle and 1 px above its bottom edge, Then the form opens each time. Widget test: all 60 rows on the vertical centre line react.
- [ ] **AC8. Beside the button.** Given a card lies under the area next to the button and above the bar, When this area is tapped outside the 60 × 60 box, Then the card gets the tap, not the button.
- [ ] **AC9. Size and place.** Given widths 320 and 390 and text scale 1 and 2, Then `SheasyFab` is `Size(60, 60)`, centred, covers no tab icon or label, and with a bottom inset of 0 the bar is still 72 high.
- [ ] **AC10. Tabs.** Given width 320 and text scale 2 in AZ, RU and EN, When each tab is tapped, Then it opens and its label is not cut (the existing test stays green).
- [ ] **AC11. Screen reader.** Given VoiceOver or TalkBack, When the button is focused, Then it reads as a button: «Yeni qeyd» on Home, Clients and Settings, «Yeni qeyd, 24 dekabr» on the Calendar with that day selected; a double tap opens the form.
- [ ] **AC12. Day.** Given 24 December is selected in the Calendar, When «+» is tapped, Then the form opens for 24 December; Given another tab, Then for today.
- [ ] **AC13. Bottom message.** Given a tab shows a bottom message, Then the message does not touch the button.
- [ ] **AC14. Pro branch.** Given `isProProvider` is true in a test, Then the lens is amber, the icon is a dark `mic`, the size is the same and there is no amber glow.

### Frames to compare

Reference: `docs/design/prototypes/mobile-fab-linza/screenshots/`. Compare the button and the space around it; the content of Home is mock data, and the prototype bar is 20 px taller than in the app.

| Theme | State | Width 390 | Width 320 |
|---|---|---|---|
| Light | Rest | `w390_default_light.png` | `w320_default_light.png` |
| Light | Pressed | `w390_pressed_light.png` | `w320_pressed_light.png` |
| Dark | Rest | `w390_default_dark.png` | `w320_default_dark.png` |
| Dark | Pressed | `w390_pressed_dark.png` | `w320_pressed_dark.png` |
| Both | Pro, rest and pressed (test only) | `w390_pro[-pressed]_<theme>.png` | `w320_pro[-pressed]_<theme>.png` |

Close-up ×3, rest and pressed: `x3_default_light.png`, `x3_default_dark.png`.

## Checked and not checked

- Checked: prototype in both themes and widths; the layer values drawn once in Flutter (test render, rest and pressed, both themes) look the same as the prototype.
- Not checked: a real phone. The smoothness of the press and the look of the dark gap on an OLED screen are expectations.
