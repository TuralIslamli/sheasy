# A — Onboarding: Sector, «Adınız» (name + phone), «İş saatları», Welcome

Status: for approval (Nigar) · Author: Aleksandra · 04.12.2026, §3 rewritten 18.12.2026 (FB-03, variant C), §10 items 1–3 closed by Sergei 22.12.2026 (DOC-03), §5 rewritten 22.12.2026 (FB-12, common break) · Tasks: UI-22 (MOB-05), FB-12 · Decisions: D-20 (onboarding steps), D-56 (sign-in without password, contact phone not verified), D-88 (calm style of A2-sign-in), D-91 (onboarding in the A2-sign-in style, 3-dot progress, phone on the name step, Sector added), D-26 (gradient only for the brand), D-21 (light + dark)
**Source: prototype `docs/design/prototypes/onboarding-sector/variant-c.html` (Sector, §3, FB-03); prototype `docs/design/prototypes/mobile-r1/index.html?screen=onbname|onbhours|welcome`** (Name, Hours, Welcome) (all states, light / dark). Not in Figma. The old Figma registration frames (gradient header, 6 dots) are obsolete for these screens.
One variant: these screens already exist and are being changed (D-19, D-91).

Behaviour and API: `specs/tasks/R1/UI-22-mobile-onboarding-name-hours.md`, `specs/release-1.md` §6.1, §6.6. This spec defines the layout, components, states and texts.

## 1. Flow

```
(account created — UI-21: email code, Google or Apple)
  → Sector (1/3) → «Adınız» name + phone (2/3) → «İş saatları» (3/3) → Welcome → Home
```

- Every step has «Keç» (skip). Skip saves nothing for that step and goes to the next step.
- If the app is killed before Welcome, the next start opens Sector (`onboardingCompletedAt == null`); every step starts from what the server already holds (corrected 23.12.2026, TECH-138): saved sectors are selected, the name / phone are filled in, the saved working days, hours and common break are shown. Nothing saved yet → the defaults of the step. Hours that cannot be loaded → an error with «Yenidən cəhd et» in place of the picker, never the defaults (§5.6). A saved week that this step cannot show (hours or breaks differ between working days, or a day has more than one break) → the Hours step is left out: Name → Welcome (PO decision, 23.12.2026).
- The email and code screens are not part of the progress: the progress is the same 3 steps for every sign-in method (D-91). This replaces the «5 dots for email / 3 dots for Google and Apple» of UI-22 (Sergei to update the task).

## 2. Shell (shared by Sector, Name, Hours)

Same calm style as `specs/screens/A2-sign-in.md` (D-88): no gradient header, screen background `bg.screen`. The brand gradient is used only for the app icon on Welcome and the 4 pt brand strip of the Sector preview card (§3.2) (D-26).

Top → bottom:
1. Status bar.
2. **Bar** 56 pt: Back (44 × 44 icon button, `text.primary`, label «Geri») on the left; **progress** centred; a 44 pt spacer on the right. Sector has no Back (the account already exists; Android system back on Sector closes the app). Name → Back to Sector, Hours → Back to Name; Back keeps the values entered on the screen it leaves.
3. `space.4`: title `titleXl` `text.primary`.
4. `space.2`: subtitle `bodyMd` `text.secondary`, max 3 lines.
5. `space.6`: content (scrolls under the bottom bar).
6. **Bottom bar**: `bg.screen`, 1 pt top border `border.default`, padding `space.3` / `space.screenX` / safe area (34 pt on iOS). Primary button 56 full width; under it, `space.1`, ghost button «Keç» 44 high full width, `text.secondary`. When the keyboard is open the bar sits on the keyboard.

**Progress `StepIndicator` (3 steps):** dots 8 × 8, gap `space.1_5` (6). Done = `accent.fill`; current = pill 24 × 8 `accent.fill`; upcoming = `border.strong`. Semantics: one node «Addım {n} / 3» (`a11y_step`), not 3 separate dots. Animation of the current pill: 200 ms width change; none with reduced motion.

Tokens used across the screens: `bg.screen`, `bg.surface`, `bg.surfaceRaised`, `bg.accentSubtle`, `border.default`, `border.strong`, `border.focus`, `text.primary`, `text.secondary`, `text.tertiary`, `text.onAccent`, `accent.fill`, `status.error`, `status.success`, `status.infoSubtle`; type `titleXl`, `titleSm`, `labelLg`, `bodyMd`, `bodySm`, `labelSm`, `caption`; sizes `size.buttonHeight` 56, `size.touchTargetMin` 44, `size.icon.md`, `size.icon.sm`, `size.borderWidth`; radius `radius.lg` (fields, tiles, buttons), `radius.full` (chips, dots).

## 3. Sector «İxtisasınız nədir?» (step 1/3) — FB-03, variant C «live preview»

**Source: prototype `docs/design/prototypes/onboarding-sector/variant-c.html`** (states `empty`, `some`, `many`, `saving`, `error`; light / dark). Chosen by Tural for FB-03 on 18.12.2026 (variants A and B rejected, see the prototype README). Not in Figma. Replaces the 2-column tile grid of 04.12.2026 (`SectorTile`).
Current code: `apps/mobile/lib/features/onboarding/presentation/sector_step.dart` (the shell `OnboardingShell` from §2 stays as is).

What does not change: multi-select; the 13 sectors in the order below (FB-09, 22.12.2026: Tural added `fitness`, `yoga`, `pilates`; OpenAPI `Sector` must get the same 3 codes — Sergei); save `PATCH /v1/me/profile {sectors}` (codes in display order, as now); «Keç» saves nothing; 3-dot progress; no Back on this step. A generic «Məşqçi» (trainer) sector is **not** added — Tural chose the three specialties instead (FB-09).

### 3.1 Layout (top → bottom, inside the §2 shell)

1. Bar + progress (step 1, no Back) — §2.
2. `space.4`: title `onb_sector_title` (`titleXl`, `text.primary`).
3. `space.2`: subtitle `onb_sector_hint` (`bodyMd`, `text.secondary`, max 3 lines).
4. `space.6` (shell): **Preview card** `BookingPagePreview` (§3.2).
5. `space.5` (20): **section row** — left «Sahələr» `onb_sectors_label` (`labelLg`, `text.primary`); right the counter (`caption`, `text.secondary`): `onb_sectors_multi` «Çoxlu seçim» when 0 selected, else `onb_sectors_count` «{count} seçilib».
6. `space.3` (12): **chips** `SectorChip` × 13 in a `Wrap`, spacing `space.2` (8), run spacing `space.2`, left-aligned, width by content (§3.3).
7. Bottom bar (shell): primary button + «Keç» (§3.4).

Everything from the title down scrolls under the bottom bar (the preview is **not** sticky). On iPhone 14 (390 × 844) the preview and the first 8–9 chips are visible without scrolling; at 320 pt or text scale 1.3 the last rows need a scroll. Accepted for this task; a sticky / collapsing preview would be a separate 💡.

### 3.2 Preview card `BookingPagePreview`

Shows how the header of the master's public booking page (W1) will look. Mock content only, nothing is loaded.

| Part | Spec |
|---|---|
| Container | full width; `radius.xl` (20); padding `space.4` (16); `bg.surface`; 1 pt `border.strong`; shadow `shadow.cardRaised` (tokens.json, dark / light values); clip |
| Brand strip | 4 pt high, full width, at the top edge, `gradient.brand` (#1A56DB → #3B82F6). It is the brand mark of the public page — the only gradient on this step (D-26) |
| URL pill | text `onb_preview_url` «sheasy.az/sizin-adiniz» (`caption`, `text.primary`); leading `LucideIcons.lock` 12; gap `space.1`; padding 2 / `space.2`; `radius.full`; `bg.surfaceRaised`. Static text: the slug does not exist yet at this step |
| Row (margin-top `space.3`, gap `space.3`, top-aligned) | **Avatar** 48 × 48 circle, `bg.accentSubtle`, `LucideIcons.user` 24 `text.accent`. **Column**: name `onb_preview_title` «Sizin səhifəniz» (`titleMd` = Dart `emptyTitle`, `text.primary`); under it (`space.1_5`) the **tags** area |
| Tags area | `Wrap`, spacing / run spacing `space.1` (4), min height 26. **0 selected:** placeholder `onb_preview_empty` «İxtisas seçin — burada görünəcək» (`bodyMd`, `text.secondary`). **≥ 1 selected:** one tag per selected sector, in the **fixed sector order** of the table below (not in tap order) |
| Tag | icon (§3.5) 14 + label `sector_*`; gap 4; padding 3 / `space.2`; `radius.full`; `bg.accentSubtle`; text and icon `text.accent`; style `labelSmStrong`; one line, no truncation (long labels wrap the `Wrap` to a new row) |

### 3.3 Sector chip `SectorChip` (replaces `SectorTile`)

| Property | Not selected | Selected |
|---|---|---|
| Height | min 44 (`size.touchTargetMin`), grows with text scale | same |
| Padding | left `space.3` (12), right `space.4` (16) | same |
| Shape | `radius.full`, 1 pt border | same |
| Background / border | `bg.surface` / `border.strong` | `accent.fill` / `accent.fill` |
| Icon (§3.5) 22, gap `space.2` | `text.accent` | `text.onAccent` |
| Label `labelLg`, one line | `text.primary` | `text.onAccent` |
| Pressed | scale 0.96 (§3.6) | same |
| Disabled (saving) | as is, taps ignored, no opacity change | same |

The label is one line, width by content; at text scale ≥ 1.3 on 320 pt the longest AZ label «Saç kəsmə / Düzəltmə» still fits one row of the screen width (no ellipsis); if not, the chip may wrap the label to 2 lines (`maxLines: 2`, chip grows) — never truncate.
Selected vs not selected is shown by fill (solid vs outline), not by hue only; contrast `accent.fill` vs `bg.screen` ≥ 3:1 in both themes (prototype check).

| Code | Label key | AZ | RU | EN | Icon (§3.5) |
|---|---|---|---|---|---|
| `manicure` | `sector_manicure` | Manikür / Pedikür | Маникюр / Педикюр | Manicure / Pedicure | `paintbrushVertical` |
| `hair_cut` | `sector_hair_cut` | Saç kəsmə / Düzəltmə | Стрижка / Укладка | Haircut / Styling | `scissors` |
| `hair_color` | `sector_hair_color` | Saç boyama | Окрашивание волос | Hair coloring | `droplet` |
| `eyelash` | `sector_eyelash` | Kirpik / Qaş | Ресницы / Брови | Eyelashes / Brows | `eye` |
| `cosmetology` | `sector_cosmetology` | Kosmetologiya | Косметология | Cosmetology | `pipette` |
| `massage` | `sector_massage` | Masaj / SPA | Массаж / СПА | Massage / SPA | `stone` |
| `makeup` | `sector_makeup` | Makiyaj / Vizaj | Макияж / Визаж | Makeup / Visage | `brush` |
| `barber` | `sector_barber` | Bərbər | Барбер | Barber | `armchair` |
| `tattoo` | `sector_tattoo` | Döymə / Piersinq | Тату / Пирсинг | Tattoo / Piercing | `anchor` |
| `fitness` | `sector_fitness` | Fitnes | Фитнес | Fitness | `dumbbell` |
| `yoga` | `sector_yoga` | Yoqa | Йога | Yoga | `flower2` |
| `pilates` | `sector_pilates` | Pilates | Пилатес | Pilates | `personStanding` |
| `other` | `sector_other` | Digər | Другое | Other | `sparkle` |

### 3.4 Buttons

- **Primary** (56, full width): label `onb_sector_cta` «Davam et · {count} seçilib» when ≥ 1 selected → `PATCH /v1/me/profile {sectors}` → Name. When 0 selected: **disabled**, label `onb_sector_cta_none` «Ən azı birini seçin» (the label tells what to do instead of a dead «Davam et»).
- **«Keç»** (`skip`, ghost 44, `text.secondary`) → Name, nothing sent. Disabled while saving.

### 3.5 Icons and assets (Flutter)

All icons are from `lucide_icons_flutter` (already in `pubspec.yaml`, locked 3.1.14+2): `LucideIcons.<name>`; names checked against the package on 18.12.2026. **No new dependency, no new asset files.**

| Use | `LucideIcons.` | Matches prototype glyph? |
|---|---|---|
| `hair_cut` | `scissors` | yes |
| `hair_color` | `droplet` | yes (prototype adds a small highlight arc — not needed) |
| `tattoo` | `anchor` | yes |
| `other` | `sparkle` | yes |
| `manicure` | `paintbrushVertical` | stand-in (prototype: nail polish bottle) |
| `eyelash` | `eye` | stand-in (prototype: eye with lashes) |
| `cosmetology` | `pipette` | stand-in (prototype: pump bottle) |
| `massage` | `stone` | close (prototype: stacked stones) |
| `makeup` | `brush` | stand-in (prototype: lipstick) |
| `barber` | `armchair` | stand-in (prototype: barber pole; Lucide has none — a barber chair, chosen so it differs from `hair_cut` scissors) |
| `fitness` | `dumbbell` | FB-09, no prototype glyph |
| `yoga` | `flower2` | FB-09, no prototype glyph (lotus-like flower; Lucide has no lotus) |
| `pilates` | `personStanding` | FB-09, no prototype glyph (body / posture) |
| URL pill | `lock` | yes |
| Avatar | `user` | yes |

Stroke as the package default; colour from the chip / tag state; sizes: chip 22, tag 14, lock 12, avatar 24.
The 5–6 custom glyphs of the prototype (24-grid, stroke 2; SVG path data in `docs/design/prototypes/onboarding-sector/screens.js`, object `G`) are **not** part of this task: in Flutter they need either `flutter_svg` (new library → Leyla review) or an icon font build. 💡 Separate asset task if Tural wants the exact glyphs; the code keeps one `sectorIcon(code)` switch so the swap touches one place.

### 3.6 Motion

| What | Animation | Reduced motion |
|---|---|---|
| Chip select / deselect | background, border, text, icon colour: 150 ms `Curves.easeOut` (`AnimatedContainer` / `AnimatedDefaultTextStyle`) | instant |
| Chip press | scale 1 → 0.96 while pressed, 150 ms `easeOut` | none |
| Chip icon on **select** (not on deselect) | scale 0.6 → 1.18 → 1, 300 ms, `Curves.easeOutBack` (prototype: `cubic-bezier(.34,1.56,.64,1)`) | none |
| Preview tag appears | translateY 6 → 0 and scale 0.8 → 1, 300 ms `Curves.easeOutBack`; only the new tag animates | appears instantly |
| Preview tag removed | removed at once; the `Wrap` reflows without animation (as in the prototype) | same |
| Placeholder ↔ first tag | swap without cross-fade | same |
| Primary label change («Ən azı birini seçin» ↔ «Davam et · N seçilib») | no animation | same |

Reduced motion = `MediaQuery.disableAnimationsOf(context)` (iOS «Reduce Motion», Android «Remove animations»). No haptics in this task.

### 3.7 States

| State | Preview | Counter | Chips | Primary | «Keç» | Prototype `state=` |
|---|---|---|---|---|---|---|
| Nothing selected (default; nothing saved yet — saved sectors are selected, §1) | placeholder `onb_preview_empty` | «Çoxlu seçim» | all not selected | disabled, «Ən azı birini seçin» | enabled | `empty` |
| 2 selected (e.g. Manikür, Kirpik) | 2 tags in fixed order | «2 seçilib» | 2 selected | enabled, «Davam et · 2 seçilib» | enabled | `some` |
| 5 selected incl. «Digər» | 5 tags, wrap to 2–3 rows; card grows | «5 seçilib» | 5 selected | «Davam et · 5 seçilib» | enabled | `many` |
| 13 selected (all) | 13 tags (card grows, content scrolls) | «13 seçilib» | all selected | «Davam et · 13 seçilib» | enabled | — |
| Saving | unchanged | unchanged | taps ignored, look unchanged | spinner (label hidden), disabled | disabled | `saving` |
| No network / 5xx | unchanged, selection kept | unchanged | enabled again | enabled, «Davam et · N seçilib» | enabled | `error` |

No network / 5xx uses the existing `showRetrySnack`: text `err_network` «İnternet bağlantısı yoxdur» (offline) or the API error text (5xx and unknown → `save_failed` «Saxlanmadı», 429 → `err_rate_limited_wait`; [TECH-163](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-163)), action `retry` «Yenidən cəhd et» → repeats the same PATCH. The snackbar sits above the bottom bar.
`400 VALIDATION_ERROR` should not happen (codes come from the fixed list); if it does — same snackbar with the API text.

### 3.8 Accessibility

- **Chip:** one semantics node: `button: true`, `selected: true/false`, label = sector label (the icon is decorative, `excludeSemantics`). Screen reader reads e.g. «Manikür / Pedikür, seçilib, düymə» (platform wording). Toggle announces itself — no extra announcement.
- **Preview card:** one node, **not** a live region (the chip already announces the change; a live region would say it twice). Label `a11y_preview` «Online qeyd səhifənizin önbaxışı» + value: the selected labels joined by «, », or `onb_preview_empty` when 0. Children excluded.
- **Counter** is part of the visible text only; the primary button label already carries the count.
- **Primary** semantics label = its visible text (label in name, WCAG 2.5.3). Disabled state exposed.
- Targets: chips ≥ 44 high, width ≥ 44; «Keç» 44; primary 56.
- Contrast (both themes, prototype check 18.12.2026: 0 failures): `text.onAccent` on `accent.fill`; `text.accent` on `bg.accentSubtle` (tags); `text.primary` on `bg.surfaceRaised` (URL pill — not `text.secondary`, see tokens note).
- Text scale up to 2.0: chips wrap / grow, preview grows, nothing truncated; the screen scrolls.
- Focus order: title → subtitle → preview → «Sahələr» → chips in table order → primary → «Keç».

## 4. «Adınız» — name + contact phone (step 2/3)

**Layout:** title `onb_name_title` «Adınız», subtitle `onb_name_sub`. Two fields, gap `space.5` (20):

1. **Name** — label `onb_name_label` (`labelSm`, upper-case, `text.secondary`), input 56, placeholder `onb_name_placeholder`, help `onb_name_hint`. Keyboard text, capitalisation `words`, `autofillHints: [AutofillHints.name]`, `textInputAction: next`. Local rule: 2–60 characters, letters / space / `-'.` (UI-22). The field **may come pre-filled** (name from the sign-in provider — implemented in the social sign-in PR after AUTH-02, D-89 / D-91); in that case the value is shown and nothing is sent until «Davam et».
2. **Contact phone** — label `onb_phone_label`, input 56 with a **fixed prefix** `+994` (`text.primary`, separated by a 1 pt `border.strong` divider; not editable, not deletable), the editable part has mask `XX XXX-XX-XX` (e.g. `50 123-45-67`), placeholder `50 123-45-67` in `text.secondary`; help `onb_phone_hint`. Keyboard `TextInputType.phone` (digits only accepted), `autofillHints: [AutofillHints.telephoneNumberNational]`, `textInputAction: done`. Paste and typing follow the common phone rule of the app (TECH-75 rules 33–42): a full number that comes at once, with or without `+994`, `994`, `00994` or `0`, replaces the whole field; a paste that does not fit is refused, never cut, the field stays as it was and `err_phone_not_az` is shown; the country code typed again digit by digit is dropped when the number is whole. Any operator / city code is accepted (landlines allowed, release-1 §6.1 rule 2); not verified (D-56).

**Buttons:** «Davam et» → `PATCH /v1/me/profile {displayName, contactPhone}` with the non-empty fields (`contactPhone` = `+994` + 9 digits) and, for a field that held a saved value and was cleared, an empty string, which removes the value (corrected 23.12.2026, TECH-138) → Hours. «Keç» → Hours, nothing sent.
«Davam et» is enabled when at least one field is filled and every filled field passes its local rule. Both empty → disabled («Keç» is the way).
**A tap on the disabled «Davam et»** (TECH-107) sends nothing: the cursor goes to the first field in the way, the field is scrolled into view and the reason is shown. Both empty → the name field with `onb_name_or_phone` instead of the help (`labelSm`, `text.secondary`, no icon, no red) until a character is typed in either field.
**One line under the phone field** (TECH-107), the first that fits: error → unfinished number after blur or a tap on the button: `err_phone_incomplete` → digits start with 994: `phone_starts_994_hint` → unfinished number: `phone_format_hint` (`labelSm`, `text.secondary`, no icon) → `onb_phone_hint`. When «+994» and the widest full number do not fit in one line, «+994» stands on its own line above the field.

### States

| State | Name field | Phone field | «Davam et» | `state=` |
|---|---|---|---|---|
| Empty | placeholder | placeholder | disabled | `empty` |
| Name pre-filled (provider) | value, focus at the end | empty | enabled | `prefilled` |
| Name invalid (on blur or on «Davam et») | error border `status.error` + 1 pt ring; `err_name_invalid` under it (icon + text, replaces the help) | — | disabled | `name_error` |
| Phone typing, < 9 digits (e.g. 8: `50 123-45`) | — | focus border `border.focus`; `phone_format_hint` instead of the help; **no error while typing** | disabled | `phone_typing` |
| Phone incomplete after blur / on a tap on the disabled «Davam et» | — | error border; `err_phone_incomplete` replaces the help | disabled | `phone_incomplete` |
| Phone complete (9 digits) | — | success border `status.success` + check icon at the end (`size.icon.md`, `status.success`) | enabled | `filled` |
| Server `400 VALIDATION_ERROR` on a field | message under that field: name → `err_name_invalid`; phone → `err_phone_invalid` | | disabled until the field is edited | `phone_server` |
| Saving | read-only, value stays `text.primary` | read-only | spinner | `saving` |
| Network / 5xx | values kept; snackbar `err_network` / `save_failed` with «Yenidən cəhd et» | | enabled | — (pattern) |

Errors are text + icon + colour; the error text is announced (live region) once when it appears. Editing a field clears its error.

## 5. «İş saatları» — `WorkHoursPicker` (step 3/3), with the common break (FB-12)

**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=onbhours`** (all states, light / dark); screenshots `docs/design/prototypes/mobile-r1/screenshots/onbhours_<state>[_light].png`. Not in Figma. Behaviour: `specs/tasks/FB-12-onboarding-common-break.md` (Tural, D-147: the common break is in the onboarding, on by default 13:00–14:00).

The break block uses the parts of «Ümumi fasilə» in «İş qrafiki» (`specs/screens/M-schedule.md`, FB-04): same name, same coffee plate, same card under the hours, same «Başlama – Bitmə» pair and wheel. The one difference: a switch instead of the chevron, because the block is edited in place and not in a sheet.

### 5.1 Layout (top → bottom, inside the §2 shell)

1. Bar + progress (step 3, Back → Name) — §2.
2. Title `onb_hours_title`, subtitle `onb_hours_hint` — §2.
3. **«İş günləri»** `onb_days_label` (`labelSm`, upper-case, `text.secondary`), `space.2`: 7 day chips 44 × 44 «Be Ça Çə Ca Cü Şə Ba» (each tap selects or deselects the day), spread over the width, `radius.full`; selected = `accent.fill` + `text.onAccent`, not selected = `bg.surface` + 1 pt `border.strong`. Default Be–Şə. If the row is narrower than 7 × 44 = 308 pt (320 pt screens), the chips wrap to a second line, gap 6; they never shrink below 44. The defaults of items 3–5 apply only when no hours are saved (§1).
4. `space.5` (20): **«Saatlar»** `onb_hours_label`, `space.2`: two select fields «Başlama» / «Bitmə» (`onb_hours_start` / `onb_hours_end`), min height 56, flex 1, dash between; caption + value `titleSm`. Default 10:00 – 19:00. Tap → time wheel (15-minute step, 00–23 h) under the pair; the active field has `border.focus`.
5. `space.5`: **«Ümumi fasilə» card** — §5.2.
6. `space.5`: info banner `onb_hours_later` (`status.infoSubtle`, info icon, `bodySm`).
7. Bottom bar (shell, pinned): «Saxla» `onb_hours_save` + «Keç» `skip`.

### 5.2 Card «Ümumi fasilə»

| Part | Spec |
|---|---|
| Card | full width, `radius.lg`, `bg.surface`, 1 pt `border.default`, `shadow.card`; horizontal padding `space.4`; top `space.2`; bottom `space.3` when on, `space.2` when off |
| Switch row | min height 44, the whole row toggles: coffee plate 40 × 40 (`radius.md`, `bg.accentSubtle`, `text.accent`), gap `space.3`, title `onb_break_label` (`labelLg`), switch at the right |
| Pair (on only) | `space.2` under the row; «Başlama» / «Bitmə», the same fields as in §5.1 item 4. Default 13:00 / 14:00 |
| Hint (on, no error) | `space.1_5` under the pair: `onb_break_hint` (`caption`, `text.secondary`) |
| Error (on) | **replaces the hint**: alert icon + text (`labelSm`, `status.error`), live region |
| Wheel | under the hint, inside the card. Only one wheel is open on the screen: opening a break field closes the hours wheel and the other way round |

Switch off: the pair, the hint and the wheel are removed, the card is one row. The times are kept until the step ends and come back when the switch is turned on. Turning off with an error removes the error.
The size change of the card: 200 ms; instant with reduced motion.

### 5.3 Checks

Recalculated at once on every change of hours, days or break; the break is never moved or turned off automatically.

| Check | Text | Where | Red border |
|---|---|---|---|
| No day selected | `err_no_days` | under the chips | — |
| Hours: start ≥ end | `err_hours_order` | under the hours pair | hours «Bitmə» |
| Break: start ≥ end | `err_break_order` | in the break card | break «Bitmə» |
| Break not strictly inside the hours (`start < breakStart`, `breakEnd < end`) | `err_break_outside` | in the break card | the field that is outside: «Başlama», «Bitmə» or both |

One cause, one message: with no day selected or with wrong hours, the break is not checked (its card shows the hint); `err_break_order` goes before `err_break_outside`.
Any error → «Saxla» disabled; «Keç» always works (except while saving).
Server `400 WORKING_HOURS_INVALID` with `reason` `break_outside_hours` / `break_start_not_before_end` → `err_break_outside` / `err_break_order` in the same place. Other errors: snackbar with «Yenidən cəhd et» (`retry`).

### 5.4 Buttons

«Saxla» → `PUT /v1/me/working-hours` with the selected weekdays only; each day has the same hours and `breaks: [{start, end}]`, or `breaks: []` when the switch is off → Welcome. «Keç» → Welcome, nothing sent. Back → Name; days, hours, the switch and the break times are kept.

### 5.5 Small screens

- «Saxla» and «Keç» are pinned in the bottom bar and are **always visible, no scroll needed** (checked at 360 × 640).
- At 360 × 640 the content is longer than the free area: the switch and both break times are visible at once, the lower ≈ 60 px of the card (hint) and the info banner need a scroll. The cut card shows that there is more below. All defaults are valid, so the master can tap «Saxla» without scrolling.
- An error must not be hidden under the bar: when a break error **appears**, or a wheel opens, the block is scrolled until its lower edge is 12 pt above the bottom bar (`Scrollable.ensureVisible`, 200 ms; a jump with reduced motion). Do not scroll again while the same error stays.

### 5.6 States

| State | What changes | `state=` |
|---|---|---|
| Default: no hours saved yet (Be–Şə, 10:00–19:00, break on 13:00–14:00) | «Saxla» enabled | `default` |
| Hours saved earlier (§1, TECH-138) | the saved days, hours and break; no break saved → the switch is off; «Saxla» enabled | — |
| Saved hours loading (TECH-138) | a spinner (`a11y_loading`) in place of days, hours and break; «Saxla» disabled, «Keç» works | — |
| Saved hours not loaded (TECH-138) | `StateMessage` with `err_network`, `err_rate_limited_wait`, the API error text or, if unknown, `cal_error_title` (TECH-163) and «Yenidən cəhd et» in the same place; «Saxla» disabled, «Keç» works | — |
| Break off | card is one row; «Saxla» enabled | `break_off` |
| Break wheel open | wheel in the card, «Başlama» focused, screen scrolled | `break_picker` |
| Break outside the hours (14:00–20:00 and 13:00–14:00) | `err_break_outside`; «Saxla» disabled | `break_outside` |
| Break start ≥ end (14:00–13:00) | `err_break_order`; «Saxla» disabled | `break_order` |
| One day selected (Cü) | same card, same hint; the break goes to this day only | `oneday` |
| 360 × 640, top of the screen | §5.5 | `small` |
| 360 × 640, break error | scrolled to the error | `small_error` |
| Hours wheel open | wheel under the hours pair; the break card moves down | `picker` |
| Hours: start ≥ end | `err_hours_order`; break not checked; «Saxla» disabled | `order` |
| No day selected | `err_no_days`; break not checked; «Saxla» disabled | `none` |
| Saving | «Saxla» spinner; chips, fields and the switch disabled | `saving` |

### 5.7 Accessibility

- Break switch: one node, role switch, label «Ümumi fasilə», on / off. The plate is decorative.
- Break fields are read with the block name: «Ümumi fasilə, başlama 13:00» — otherwise the screen has two «Başlama». Hours fields: «Saatlar, başlama 10:00».
- Day chips: each chip is one semantics node, like the sector chip: `button: true`, `enabled: true`, `selected: true/false`, a tap action, label = the full weekday name in the app language (`weekday_full_names`: «Bazar ertəsi» … «Bazar»; RU «Понедельник» …; EN «Monday» …). No toggled (switch) state: iOS reads a `toggled` node as a switch and calls it unavailable without `enabled` (TECH-64 M-14, MAC-02). While the step is saving, the chips are disabled (`enabled: false`, no tap action).
- Errors: icon + text + border, not colour only; announced once when they appear.
- Focus order: days → hours → break switch → break fields → banner → «Saxla» → «Keç».

## 6. Welcome

No bar, no progress, no Back (system back → Home after completion is sent).
Centred block: **app icon Two Anchors 88 × 88** (gradient version — the only gradient on these screens, D-26 / D-91; replaces the earlier gradient tile with sparkles), `space.6`, title `welcome_named` «Xoş gəlmisiniz, {firstName}!» or `welcome_no_name` «Xoş gəlmisiniz!» (`titleXl`, centred), `space.2`, `welcome_body` (`bodyMd` `text.secondary`, max width 300). Bottom: primary «Başlayaq» → `PATCH /v1/me/profile {onboardingCompleted: true}` once → Home.
`{firstName}` = first word of `displayName` (UI-22 rule 5).

| State | `state=` |
|---|---|
| With name | `named` |
| Without name | `noname` |
| Sending `onboardingCompleted` (button spinner; a second tap does nothing) | `saving` |

The confetti of the current code may stay (one burst, ≤ 1.5 s, no loop); with reduced motion it does not play.

## 7. Texts

Existing keys used: `skip` «Keç», `retry` «Yenidən cəhd et», `err_network`, `err_hours_order`, `welcome_no_name`, `onb_name_title`, `onb_name_hint`, `onb_hours_title`, `onb_hours_hint`, `onb_phone_label`, `onb_phone_hint`, `sector_*` (§3) — AZ / RU / EN as in UI-22 / release-1 §9 / the `.arb` files.

All keys of these screens (new ones marked):

| Key | AZ | RU | EN |
|---|---|---|---|
| `a11y_step` (new) | Addım {n} / {total} | Шаг {n} из {total} | Step {n} of {total} |
| `onb_sector_title` (new; replaces `reg_title_step4`) | İxtisasınız nədir? | Ваша специализация? | Your specialization? |
| `onb_sector_hint` (**value changed** 18.12.2026, FB-03) | Lazım olan qədər sahə seçin. Müştərilər bunu səhifənizdə görəcək | Выберите сколько нужно. Клиенты увидят это на вашей странице | Pick as many as you need. Clients will see this on your page |
| `onb_preview_url` (new, FB-03) | sheasy.az/sizin-adiniz | sheasy.az/vashe-imya | sheasy.az/your-name |
| `onb_preview_title` (new, FB-03) | Sizin səhifəniz | Ваша страница | Your page |
| `onb_preview_empty` (new, FB-03) | İxtisas seçin — burada görünəcək | Выберите специализацию — она появится здесь | Pick a specialization — it will show here |
| `a11y_preview` (new, FB-03) | Online qeyd səhifənizin önbaxışı | Предпросмотр вашей страницы онлайн-записи | Preview of your booking page |
| `onb_sectors_label` (new, FB-03) | Sahələr | Сферы | Areas |
| `onb_sectors_multi` (new, FB-03) | Çoxlu seçim | Можно несколько | Multiple choice |
| `onb_sectors_count` (new, FB-03; `{count}` int) | {count} seçilib | Выбрано: {count} | {count} selected |
| `onb_sector_cta` (new, FB-03; `{count}` int; replaces `onb_sector_save`) | Davam et · {count} seçilib | Продолжить · выбрано {count} | Continue · {count} selected |
| `onb_sector_cta_none` (new, FB-03) | Ən azı birini seçin | Выберите хотя бы одну | Pick at least one |
| `sector_fitness` (new, FB-09) | Fitnes | Фитнес | Fitness |
| `sector_yoga` (new, FB-09) | Yoqa | Йога | Yoga |
| `sector_pilates` (new, FB-09) | Pilates | Пилатес | Pilates |
| `skip` | Keç | Пропустить | Skip |
| `onb_name_title` | Adınız | Ваше имя | Your name |
| `onb_name_sub` (new) | Online qeyd səhifənizdə və salamlamada göstərilir | Показывается на странице онлайн-записи и в приветствии | Shown on your booking page and in the greeting |
| `onb_name_label` (new) | Ad və soyad | Имя и фамилия | Full name |
| `onb_name_placeholder` (new) | Məs.: Aynur Məmmədova | Напр.: Айнур Мамедова | E.g.: Aynur Mammadova |
| `onb_name_hint` | Müştərilər sizi bu adla görəcək | Клиенты увидят вас под этим именем | Clients will see you by this name |
| `err_name_invalid` (new) | Ad 2–60 hərfdən ibarət olmalıdır | Имя: от 2 до 60 букв | Name must be 2–60 letters |
| `onb_phone_label` | Telefon nömrəniz | Ваш номер телефона | Your phone number |
| `onb_phone_hint` | Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək | Клиенты будут звонить на этот номер после записи | Clients will call this number after booking |
| `err_phone_incomplete` (text changed by TECH-107) | Nömrə tam deyil. Nümunə: 50 123-45-67 | Номер неполный. Пример: 50 123-45-67 | The number is incomplete. Example: 50 123-45-67 |
| `phone_format_hint` (TECH-107) | 9 rəqəm yazın. Nümunə: 50 123-45-67 | Введите 9 цифр. Пример: 50 123-45-67 | Enter 9 digits. Example: 50 123-45-67 |
| `onb_name_or_phone` (TECH-107) | Adınızı və ya nömrənizi yazın, ya da «Keç» düyməsinə basın | Введите имя или номер либо нажмите «Пропустить» | Enter your name or number, or tap “Skip” |
| `err_phone_invalid` (new) | Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin | Не удаётся сохранить этот номер. Проверьте и попробуйте снова | This number can't be saved. Check it and try again |
| `onb_continue` (new) | Davam et | Продолжить | Continue |
| `onb_hours_title` | İş saatları | Рабочие часы | Working hours |
| `onb_hours_hint` | Müştərilər yalnız bu saatlarda online qeyd edə biləcək | Клиенты смогут записаться онлайн только в эти часы | Clients can book online only during these hours |
| `onb_days_label` (new) | İş günləri | Рабочие дни | Working days |
| `onb_hours_label` (new) | Saatlar | Часы | Hours |
| `onb_hours_start` / `onb_hours_end` (new) | Başlama / Bitmə | Начало / Конец | Start / End |
| `err_no_days` (new) | Ən azı 1 iş günü seçin | Выберите хотя бы 1 рабочий день | Choose at least 1 working day |
| `err_hours_order` | Başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало должно быть раньше окончания | Start must be before end |
| `onb_break_label` (new, FB-12) | Ümumi fasilə | Общий перерыв | Common break |
| `onb_break_hint` (new, FB-12) | Bütün iş günlərinə tətbiq olunur. Bu vaxt online qeyd bağlıdır | Применяется ко всем рабочим дням. В это время онлайн-запись закрыта | Applies to all working days. Online booking is closed at this time |
| `err_break_order` (new, FB-12) | Fasilənin başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало перерыва должно быть раньше окончания | Break start must be before its end |
| `err_break_outside` (new, FB-12) | Fasilə iş saatlarının içində olmalıdır | Перерыв должен быть внутри рабочих часов | The break must be within working hours |
| `onb_hours_later` (**value changed** 22.12.2026, FB-12) | İstirahət günlərini və ayrı günlər üçün fasiləni sonra Ayarlar → İş qrafiki bölməsində dəyişə bilərsiniz. | Выходные и перерыв для отдельных дней можно изменить позже: Настройки → График работы. | You can change days off and breaks for single days later in Settings → Work schedule. |
| `onb_hours_save` (new) | Saxla | Сохранить | Save |
| `welcome_named` (new) | Xoş gəlmisiniz, {firstName}! | Добро пожаловать, {firstName}! | Welcome, {firstName}! |
| `welcome_no_name` | Xoş gəlmisiniz! | Добро пожаловать! | Welcome! |
| `welcome_body` (new) | Hesabınız hazırdır. Xidmətlərinizi əlavə edin və online qeyd linkinizi müştərilərlə paylaşın. | Аккаунт готов. Добавьте услуги и поделитесь ссылкой онлайн-записи с клиентами. | Your account is ready. Add your services and share your booking link with clients. |
| `welcome_cta` (new) | Başlayaq | Начнём | Let's start |

Weekday short / full names: existing AZ formatters (`Be Ça Çə Ca Cü Şə Ba`, `Bazar ertəsi` …); RU `Пн Вт Ср Чт Пт Сб Вс`, EN `Mon Tue Wed Thu Fri Sat Sun`.
Keys to drop from `.arb` with this change (Yuri, with UI-22): `reg_title_step4`, `reg_subtitle_step4`, `reg_subtitle_step4_badge`, `complete_registration_btn`, `skip_btn` («Keç →» — the arrow is removed; use `skip`).
FB-03: drop `onb_sector_save` (replaced by `onb_sector_cta` / `onb_sector_cta_none`). The counts need no ICU plural: AZ has none, RU «выбрано {count}» / «Выбрано: {count}» and EN «{count} selected» read correctly for any number.
Length: the longest AZ strings (`onb_sector_hint`, `onb_hours_later`, `err_phone_invalid`, `onb_preview_empty`) wrap to 2–3 lines at 320 pt with text scale 1.3; sector chips grow (§3.3); nothing is truncated.

## 8. Light / dark, platforms

All colours from tokens in both themes (prototype `theme=dark|light`). iOS and Android use the same layout; Android system back follows §2; the numeric keyboard on Android is `phone` (shows `+`, ignored by the input filter).

## 9. Accessibility

- WCAG AA in both themes; targets ≥ 44 (day chips 44 × 44, sector chips ≥ 44 high, «Keç» 44). Sector step: §3.8, check `python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/onboarding-sector/variant-*.html` — 18.12.2026: 36 views, 0 console errors, 0 touch-target failures, 0 contrast failures. Other steps. Check: `python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/mobile-r1/index.html` — 04.12.2026: 200 views (whole mobile-r1 prototype, all states × 2 themes), 0 console errors, 0 touch-target failures, 0 contrast failures; 22.12.2026 (FB-12, FB-11): 232 views, 0 / 0 / 0.
- Progress is one semantics node «Addım 2 / 3». The `+994` prefix is read together with the field label («Telefon nömrəniz, +994»). Selected chips expose `selected`.
- Reduced motion: no pill animation, no confetti.

## 10. Open questions

1. ~~UI-22 5 dots for the email flow~~ — **closed** 22.12.2026: UI-22 updated to 3 dots for every method (D-91).
2. `err_phone_not_allowed` in release-1 §9 («Yalnız Azərbaycan mobil nömrələri qəbul edilir») conflicts with the contact-phone rule «landlines allowed» (§6.1 rule 2) if it were used here. This screen does not use it (uses `err_phone_incomplete` / `err_phone_invalid`). **Closed** 22.12.2026: `err_phone_not_allowed` is only for client phones (`PHONE_NOT_ALLOWED` exists only on the online booking `clientPhone`, OpenAPI 0.4.0+); release-1 §9 key notes and UI-22 rule 6 say so.
3. ~~New keys in release-1 §9 and UI-22~~ — **closed** 22.12.2026: added (DOC-03).
4. FB-03: 6 sector icons are Lucide stand-ins (§3.5), not the custom glyphs shown in `variant-c.html`. Exact glyphs = separate asset task (`flutter_svg` or icon font) — Nigar / Tural to decide whether it is needed.
5. FB-09: Tural decided (22.12.2026) — no generic «Məşqçi»; three sectors `fitness`, `yoga`, `pilates` added (§3.3). OpenAPI 0.6.0 `Sector` enum has 13 codes and `sectors.maxItems` is 13 (PR #152, merged before this screen).
