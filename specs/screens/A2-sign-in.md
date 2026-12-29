# A2 — Sign-in: SignInScreen, EmailEntryScreen, EmailCodeScreen

Status: for approval (Nigar → Tural) · Author: Aleksandra · 04.12.2026 · Task: UI-21 · Decisions: D-56 (sign-in by email code + Google + Apple), D-88 (variant A «Тихий центр»; email on a separate screen), D-89 (Google / Apple buttons ship after AUTH-02), D-21 (light + dark), D-26 (colours), D-27 (wordmark)
**Source: prototype `docs/design/prototypes/mobile-r1-signin/index.html`** (all states, iOS / Android, light / dark). Figma: none for these screens (new screens; Figma not required). node ID = `<TO_FILL_FROM_FIGMA_MCP>` only if frames are drawn later.
Replaces `specs/screens/A2-password-and-reset.md` (superseded by D-56). From that spec only the 6-cell code input and the legal line styles are reused.
Rejected variants B «Бренд-сцена» and C «Линия дня»: `docs/design/prototypes/archive/mobile-r1-signin-variants/` (history only).

Behaviour, API calls and error codes: `specs/tasks/R1/UI-21-mobile-auth-integration.md`. This spec defines layout, components, states and texts.
Updated 23.12.2026 by Sergei (DOC-04): the email field has a hint line with the format example and the reason why «Kodu göndər» is disabled (FB-14, D-165, D-183): §4, §8, §10.
Updated 29.12.2026 by Sergei (TECH-176): the app closed on the Code screen opens on it again while the code is valid: §1, §5, §7. No new texts, no change of look.

## 1. Flow

```
SignInScreen ──Apple / Google──► provider system sheet ──ok──► (UI-21 rule 6) onboarding UI-22 or Home
     │                                 └─cancel─► SignInScreen, no message
     │                                 └─409 EMAIL_SIGN_IN_REQUIRED─► EmailEntryScreen (pre-filled, info banner)
     └─«E-poçt ilə davam et»──► EmailEntryScreen ──«Kodu göndər»──► EmailCodeScreen ──6 digits──► onboarding or Home
                                      ▲                                   │
                                      └────────── «E-poçtu dəyiş» / Back ─┘
EmailCodeScreen ──LEGAL_VERSION_MISMATCH──► SignInScreen with err_legal_version (challenge stays valid, UI-21)
App start, no session, a started sign-in with a valid code ──► EmailCodeScreen (below it: EmailEntryScreen, SignInScreen)
```

No password field, no phone field, no «Qeydiyyat» / «Daxil ol» choice (UI-21 rule 8). New and returning masters use the same screens.

## 2. Tokens used

Colours: `bg.screen`, `bg.surface`, `bg.surfaceRaised`, `border.default`, `border.strong`, `border.focus`, `text.primary`, `text.secondary`, `text.tertiary`, `text.onAccent`, `text.accent`, `accent.fill`, `status.error`, `status.errorSubtle`, `status.warning`, `status.warningSubtle`, `status.infoSubtle`, gradient `brand` (app icon only). Provider colours (Apple, Google) are fixed by the providers, not tokens — §4.
Type: `wordmark` (Bricolage Grotesque 800; here 44 / 44, letter-spacing −1), `titleXl` 24/32, `titleLg` 18/28 (code digits), `bodyMd` 14/20, `bodySm` 13/18, `labelSm` 12/16, `labelSmStrong` 12/16, `labelLg` 14/20 (field label uses `labelSm` uppercase as in all forms).
Sizes: `size.buttonHeight` 56, `size.touchTargetMin` 44, `size.buttonHeightSm` 36 (inline retry is a `sm` button with min height 44), `size.borderWidth` 1, `size.focusRingWidth` 2, `size.icon.md`, `size.icon.sm`. Radius: `radius.lg` 16 (buttons, field, banner), `radius.md` 12 (code cells). Spacing: `space.screenX` horizontal padding, `space.3` 12 between buttons, `space.4` 16 above the legal line and between title block and field.
Bottom safe area: 34 pt on iOS (home indicator) — content is laid out in `SafeArea`; on Android with gesture nav use the system inset.

## 3. SignInScreen

### Layout (top → bottom)
1. Status bar. No app bar (root screen; Android back closes the app).
2. **Hero** — fills the free height, content centred vertically and horizontally:
   - app icon Two Anchors, gradient version, **80 × 80**, corner radius 22 % (as the app icon asset; use `sheasy-two-anchors-icon.svg`);
   - `space.3` + 12, wordmark «sheasy» (lower-case, as in the brand file) `text.primary`, 44 pt;
   - `space.3`, slogan `auth_slogan` `bodyMd` `text.secondary`, centred, max 2 lines.
   On small screens (height < 700) the icon shrinks to 64 and the wordmark to 36; the hero never pushes the buttons below the fold (Apple HIG: no scrolling to reach Sign in with Apple).
3. **Banner slot** (only in error / info states, §3 States) — full width, `space.4` below.
4. **Buttons** `SocialSignInButton`, full width, gap `space.3`:
   - iOS: Apple → Google → E-poçt;
   - Android: Google → E-poçt (Apple hidden, not disabled).
   - Until AUTH-02 is done (D-89) the build shows only «E-poçt ilə davam et»; the layout stays the same (hero takes the space).
5. **Legal line** `LegalAcceptLine`, `space.4` below the buttons, centred, `bodySm` `text.secondary`; links «İstifadə şərtləri», «Məxfilik siyasəti» in `text.primary`, underlined, open the in-app browser (`https://{WEB_DOMAIN}/{locale}/legal/terms|privacy`). Inline links are exempt from the 44 pt rule (WCAG 2.5.8); line height ≥ 18, the whole line min height 36. Each link is a separate semantics node (role link).
6. Bottom padding: safe area + 0 (buttons block sits on the safe area edge with 34 pt on iOS).

### States

| State | What changes | Prototype `state=` |
|---|---|---|
| Default | All buttons enabled | `default` |
| Loading legal versions (`GET /v1/public/legal`) | All buttons disabled (opacity 38 %, no ripple); legal line replaced by a 20 pt spinner `text.secondary` centred, semantics «Yüklənir» | `legal_loading` |
| Legal versions failed | Error banner: icon wifi-off, `err_network`, inside the banner a `secondary sm` button «Yenidən cəhd et» (refresh icon, min height 44) that reloads; buttons stay disabled; legal line shown (text without versions is fine — versions are what is sent) | `legal_error` |
| Provider sheet open | System UI of Apple / Google over the screen; our screen does not change. Cancel → back, no message, no request (UI-21 rule 3, 4) | `sheet` (schematic) |
| Signing in | The tapped button keeps its colours, title + logo hidden, 22 pt spinner in the button's text colour, semantics busy; other buttons disabled. Same for Apple and Google | `signing` |
| `err_social_failed` | Error banner (alert icon); buttons enabled | `social_failed` |
| `err_social_email_unverified` | Error banner; focus ring (`border.focus`, 2 pt, offset 3) on «E-poçt ilə davam et», screen reader focus moves to it | `email_unverified` |
| `err_email_sign_in_required` | Not shown here: the app opens EmailEntryScreen pre-filled with the info banner (§4 States) | — |
| `err_rate_limited` | Error banner (clock icon): `err_rate_limited` + second line `retry_in` with live countdown (§7); all buttons disabled until 0, then banner disappears and buttons enable | `rate_limited` |
| `err_legal_version` | Warning banner (`status.warningSubtle` bg, info icon `status.warning`): `err_legal_version`; buttons enabled; the next tap sends the new versions | `legal_version` |
| Session expired (UI-21 rule 9) | Same as Default; «E-poçt ilə davam et» opens EmailEntryScreen pre-filled with `sheasy_last_email` | `default` |

Only one banner at a time; a new error replaces the previous one. The banner appears with a 200 ms fade, announced as a live region (polite; `role=alert` for errors). Banner layout: `radius.lg`, padding 12 / 16, icon `size.icon.md` + text `bodySm` `text.primary`; countdown line `labelSmStrong`, tabular figures.

## 4. EmailEntryScreen

### Layout
1. Status bar; app bar 56 with Back (44 × 44, «Geri») → SignInScreen. No title in the bar.
2. `space.4`, title `email_title` `titleXl` `text.primary`.
3. `space.2`, hint `email_hint` `bodyMd` `text.secondary`.
4. `space.6` (24), banner slot (states), then the field: label `email_label` (`labelSm`, uppercase, `text.secondary`), input 56 high, `radius.lg`, `bg.surface`, 1 pt `border.strong`; focus — `border.focus` + 1 pt ring; keyboard `TextInputType.emailAddress`, `autofillHints: [AutofillHints.email]`, `textInputAction: send` (keyboard «Send» = «Kodu göndər»), autocorrect off, capitalisation none; placeholder `email_placeholder` (`tural@sheasy.az`) when empty. Under the field, always: the hint line (`labelSm`) — the format example `email_example` when the address passes, otherwise the first failed reason of FB-14 rule 2 (`email_need_input`, `email_bad_char`, `email_bad_char_invisible`, `email_need_at`, `email_one_at`, `email_need_name`, `email_need_domain`, `email_too_long`, `err_email_invalid`, `email_is_example`). The example address itself is not accepted as input (TECH-119): the same states as for any invalid address. Neutral (`text.secondary`, info icon) until the master leaves the field or tries to send; then the same reason as an error (`status.error`, alert icon, field border `status.error`). The line is never cut and wraps to as many lines as needed (D-165).
5. Primary button «Kodu göndər» full width 56, pinned to the bottom above the keyboard (`space.screenX` sides, 16 above keyboard / safe area).
Field gets focus on open; keyboard opens.

### States

| State | What changes | `state=` |
|---|---|---|
| Pre-filled (last email `sheasy_last_email`, or provider email after 409) | Value shown, cursor at end; button enabled if the local check passes | `filled` |
| After an uncertain email change (TECH-68, D-193; updated 2026-12-23) | Field empty, nothing pre-filled; under the field the hint `email_change_maybe_done`: icon `info` `iconSm`, text `labelSm`, both `text.secondary`, 16 pt above, live region. Until a successful sign-in, a successful email change or an app restart | — |
| Empty | Placeholder; button disabled | `empty` |
| Invalid format (FB-14 rule 2, on every change; error style after the first blur or on «Send») | Field border `status.error` + 1 pt ring; the hint line shows the reason as an error (`labelSm`, alert icon `size.icon.sm`, `status.error`); button disabled; a tap on the disabled button or keyboard «Send» moves the focus to the field, switches the hint to the error style and gives a light haptic (`selectionClick`); no request | `invalid` |
| Sending (`POST /v1/auth/email/start`) | Field disabled; button spinner (title hidden), not tappable; Back stays enabled (cancels the request) | `sending` |
| From social sign-in: `err_email_sign_in_required` | Info banner (`status.infoSubtle`, info icon `text.accent`) above the field; field pre-filled | `sign_in_required` |
| `err_otp_send_limit` | Error banner (clock) + `retry_in` countdown from `Retry-After` (may be up to 24 h, §7); button disabled until 0 | `send_limit` |
| `err_rate_limited` | Same pattern, text `err_rate_limited` | `rate_limited` |
| `err_email_send_failed` | Error banner; button enabled (retry) | `send_failed` |
| `OTP_ATTEMPTS_EXCEEDED` on start | Error banner (lock icon) `err_otp_attempts` + `retry_in` countdown from 10:00; button disabled; the master can edit the email (lock is per address) — editing the email removes the banner and enables the button | `attempts` |

Editing the field clears a server error banner (except a running `rate_limited` countdown, which is per device).

## 5. EmailCodeScreen

### Layout
1. Status bar; app bar with Back → EmailEntryScreen (same as «E-poçtu dəyiş»).
2. `space.4`, title `code_title` `titleXl`.
3. `space.2`, `code_sent_to` `bodyMd` `text.secondary`, the email in `text.primary` weight 600 (not masked: the master just typed it).
4. `space.6`, **6 cells** (A2 component): each 48 × 56, `radius.md`, `bg.surface`, 1 pt `border.strong`, gap 8, row spread across the width; digit `titleLg` centred; active cell — `border.focus` + 1 pt ring + 2 × 24 caret. One hidden `TextField` drives the cells: `keyboardType: number`, `autofillHints: [AutofillHints.oneTimeCode]`, max 6 digits, paste of a 6-digit string fills all cells (non-digits stripped). Auto-submit once at 6 digits.
5. Message slot under the cells (`space.4`): errors `labelSm` `status.error` with icon.
6. `space.4`, `code_check_spam` `bodySm` `text.secondary`.
7. `space.2`, resend: countdown text `code_resend_in` (`bodySm` `text.secondary`, tabular figures) → when 0, ghost button «Kodu yenidən göndər» (`text.accent`, min height 44, left-aligned).
8. Bottom: ghost button «E-poçtu dəyiş» full width, min height 44 → EmailEntryScreen with the same email.

### States

| State | What changes | `state=` |
|---|---|---|
| Entering + resend countdown (`resendAvailableInSeconds`, 60 s) | Cells, focus on the next empty cell; `code_resend_in` counting down | `default` |
| Opened after an app restart (TECH-176; the sign-in was started before, its code is still valid) | Right after the splash, SignInScreen does not flash. Same as Entering: the same email, empty cells, focus on the first, keyboard open; `code_resend_in` shows the real remaining time, or «Kodu yenidən göndər» if it has passed. No extra message. Back and «E-poçtu dəyiş» → EmailEntryScreen with the same email. Code no longer valid → the app opens on SignInScreen, no message | — |
| Verifying (`POST /v1/auth/email/verify`) | Cells read-only (`bg.surfaceRaised`, `border.default`); 16 pt spinner under the cells, semantics «Yoxlanılır» | `verifying` |
| `OTP_INVALID` | All cells `status.error` border + ring; **shake** 400 ms (±8 pt, 2 cycles); haptic `HapticFeedback.heavyImpact`; then cells cleared, focus on the first; message `err_otp_attempts_left` with `details.attemptsLeft`. With «Reduce motion» on: no shake, only colour + message + haptic. The message stays until the next digit is typed | `invalid` |
| `OTP_EXPIRED` | Cells cleared, no focus; message `err_otp_expired`; resend button enabled at once | `expired` |
| `OTP_ATTEMPTS_EXCEEDED` | Cells disabled (`bg.surfaceRaised`, digits hidden); message (lock icon) `err_otp_attempts` + countdown line from `Retry-After` (10:00, m:ss); spam hint and resend hidden; «E-poçtu dəyiş» enabled. At 0 → state Expired (new code needed) | `attempts` |
| Resend available | Ghost button «Kodu yenidən göndər» | `resend` |
| Resending | Resend button spinner; on success → Default with a new 60 s countdown, cells cleared | `resending` |
| `LEGAL_VERSION_MISMATCH` | Navigate back to SignInScreen with `err_legal_version` (UI-21); tapping «E-poçt ilə davam et» reopens this screen with the same challenge if not expired | — |
| Network error on verify / resend | Message `err_network` under the cells; cells keep the digits; retry by editing a digit or tapping resend | — |

## 6. SocialSignInButton (apple / google / email)

Common: full width, height `size.buttonHeight` 56, `radius.lg` 16 (allowed by Apple HIG and Google guidelines — corner radius may match the app's buttons), logo 20 pt at 16 pt from the leading edge, title centred in the button, 16 / 20. All three buttons have the same size (Apple: «no smaller than other sign-in buttons»; Google: «at least as prominently as other third-party options»). Disabled: 38 % opacity. Busy: §3. Pressed: platform ripple (Android) / 0.8 opacity highlight (iOS).
**Shipping:** Apple and Google buttons appear in the app only after AUTH-02 (D-89). The email variant ships first.

| Variant | Light theme | Dark theme | Title (key) | Rules |
|---|---|---|---|---|
| `apple` (iOS only) | fill `#000000`, logo + title `#FFFFFF` | fill `#FFFFFF`, logo + title `#000000` | `auth_continue_apple` | Apple HIG «Sign in with Apple»: black on light, white on dark; logo and title same colour; logo only from Apple Design Resources (SVG, not redrawn); title weight may follow our font; min height 30, min width 140, margin around ≥ 1/10 of height. Prefer the system button (`SignInWithAppleButton` of the package) if it can render the AZ title — see Open question 1 |
| `google` | fill `#FFFFFF`, 1 pt inside stroke `#747775`, title `#1F1F1F` | fill `#131314`, 1 pt inside stroke `#8E918F`, title `#E3E3E3` | `auth_continue_google` | Google Sign-in branding guidelines: full-colour «G» from the official bundle on its own (not recoloured, not monochrome), title font Roboto Medium (Android) / Google Sans or Roboto Medium, 14–16; localized title allowed. Padding from the guidelines (iOS 16 / 12 / 16, Android 12 / 10 / 12) is the minimum; ours is larger because of the 56 height |
| `email` | `accent.fill` bg, icon + title `text.onAccent` | same | `auth_continue_email` | Sheasy primary; Lucide «mail» icon `size.icon.md`, stroke 2 |

Golden tests: 3 variants × light / dark × default / disabled / busy (UI-21 DoD).

## 7. Countdowns

- Source: `Retry-After` (seconds) or `resendAvailableInSeconds` / 600 for the lock. Count on the device clock from the moment of the response; on app resume recompute from the stored deadline. The resend deadline also survives an app restart (TECH-176); the deadlines of limits and of the lock do not: the next request returns the real one.
- Format of `{time}` in `retry_in`: < 60 min → `m:ss` (`0:42`, `9:59`, `41:20`); ≥ 60 min → `{h} saat {m} dəq` / `{h} ч {m} мин` / `{h} h {m} min` (global cap until midnight).
- `{seconds}` in `code_resend_in`: whole seconds, no leading zero (`42`).
- Screen readers: announce the countdown only when it starts and when the action becomes available (not every second).

## 8. Texts

Existing keys (release-1 §9): `auth_continue_apple`, `auth_continue_google`, `auth_continue_email`, `email_title`, `email_hint`, `email_send_code`, `code_title`, `code_sent_to`, `code_check_spam`, `code_resend`, `code_resend_in`, `code_change_email`, `err_email_invalid`, `err_otp_invalid`, `err_otp_expired`, `err_otp_attempts`, `err_otp_send_limit`, `err_email_send_failed`, `err_rate_limited`, `err_social_failed`, `err_social_email_unverified`, `err_email_sign_in_required`, `err_network`, `retry`, `legal_accept`, `legal_terms`, `legal_privacy`, `err_legal_version` — AZ / RU / EN as in release-1 §9 (the prototype shows them per screen).

New keys (to add to release-1 §9 and the `.arb` files — Sergei / Yuri):

| Key | AZ | RU | EN |
|---|---|---|---|
| `auth_slogan` | Siz — peşəkar. Qalanı bizdə. | Вы — профессионал. Остальное — на нас. | You're the pro. We handle the rest. |
| `email_label` | E-poçt | E-mail | Email |
| `email_placeholder` (changed 22.12.2026, FB-14: the old `ad@nümunə.az` does not pass release-1 §6.2 rule 1, ASCII only; the example address was chosen by Tural on 23.12.2026, D-227) | tural@sheasy.az | tural@sheasy.az | tural@sheasy.az |
| `email_example` (FB-14) | Nümunə: tural@sheasy.az | Пример: tural@sheasy.az | Example: tural@sheasy.az |
| `email_need_input` (FB-14) | E-poçt ünvanınızı yazın. Nümunə: tural@sheasy.az | Введите e-mail. Пример: tural@sheasy.az | Enter your email. Example: tural@sheasy.az |
| `email_bad_char` (FB-14) | «{char}» simvolu ünvanda ola bilməz. Yalnız latın hərfləri, rəqəmlər və . _ - + | Символ «{char}» нельзя использовать. Только латинские буквы, цифры и . _ - + | «{char}» can't be used. Only Latin letters, digits and . _ - + |
| `email_char_space` (FB-14) | boşluq | пробел | space |
| `email_bad_char_invisible` (D-183; new, added by TECH-64 M-12, `f6ebbcc`) | Ünvanda görünməyən simvol var. Silib yenidən yazın | В адресе есть невидимый символ. Сотрите и введите заново | The address has an invisible character. Delete it and type again |
| `email_need_at` (FB-14) | Ünvanda @ işarəsi olmalıdır | В адресе должен быть знак @ | The address needs an @ |
| `email_one_at` (FB-14) | Ünvanda yalnız bir @ ola bilər | В адресе может быть только один @ | The address can have only one @ |
| `email_need_name` (FB-14) | @ işarəsindən əvvəl adı yazın | Введите имя перед @ | Enter the name before @ |
| `email_need_domain` (FB-14) | @ işarəsindən sonra domeni yazın, məsələn: gmail.com | После @ введите домен, например: gmail.com | After @ enter the domain, e.g. gmail.com |
| `email_too_long` (FB-14; also for more than 64 characters before `@`, D-165) | Ünvan çox uzundur | Адрес слишком длинный | The address is too long |
| `email_is_example` (TECH-119) | Bu ünvan nümunədir. Öz e-poçtunuzu yazın | Это адрес из примера. Введите свой e-mail | This is the example address. Enter your own email |
| `retry_in` | {time} sonra yenidən cəhd edin | Повторите через {time} | Try again in {time} |
| `err_otp_attempts_left` | Kod yanlışdır. {count} cəhd qaldı | Неверный код. Осталось попыток: {count} | Incorrect code. {count, plural, one{1 attempt} other{# attempts}} left |
| `a11y_loading` | Yüklənir | Загрузка | Loading |
| `a11y_verifying` | Yoxlanılır | Проверяем | Checking |

After TECH-119 the example address is one constant in the code: the key `email_placeholder` is removed, `email_example` and `email_need_input` take the address as `{email}`. The visible texts stay as in the table.

`auth_slogan` replaces the hard-coded tagline in `splash_screen.dart` (the Splash shows it upper-case; here sentence case). `err_otp_attempts_left` replaces the use of `err_otp_invalid` on this screen (`err_otp_invalid` stays for other flows). RU form «Осталось попыток: {count}» avoids plural forms.

Length check: the longest AZ strings (`err_social_email_unverified`, `err_otp_send_limit`, `code_sent_to` with a 40-char email) fit in 2–3 lines at 390 pt and at 320 pt width with text scale 1.3; banners and messages wrap, never truncate. Button titles: the longest AZ title «E-poçt ilə davam et» fits at 320 pt with text scale 1.3; above that the title wraps to 2 lines and the button grows (min height stays 56).

## 9. Light / dark, platforms

- Light / dark: all colours from tokens except provider buttons (§6). Theme follows the system (D-21).
- iOS: Apple button present. With `AutofillHints.oneTimeCode` iOS 17+ can suggest the code from Apple Mail above the keyboard; with other mail apps the master copies the code — paste fills all cells. (Assumption: not checked on a device yet — Idrak to verify.)
- Android: Apple hidden; Google shows the system account picker (`google_sign_in`); back gesture on SignInScreen closes the app, on Email / Code goes back.

## 10. Accessibility

- Contrast WCAG AA in both themes; touch targets ≥ 44 (inline legal links exempt). Prototype check: `python3 -I docs/design/prototypes/mobile-r1-signin/check_variants.py` — 04.12.2026: 100 views (25 states × iOS / Android × light / dark), 0 console errors, 0 target failures, 0 contrast failures. Disabled buttons are skipped (WCAG 1.4.3 exception).
- Semantics: buttons have their titles as labels (logos are decorative); the app icon has label «Sheasy»; code cells are one field «6 rəqəmli kod», current value read as digits; errors are live regions.
- Errors are text + icon + colour, never colour only. Shake respects «Reduce motion».
- Dynamic type up to 1.3 without clipping (§8).
- Email hint line (FB-14): one live region; it is announced only when the reason changes, not on every letter. The disabled «Kodu göndər» reads «Kodu göndər, deaktiv» + the reason. The line is never truncated: it wraps to as many lines as the text needs at 320 pt and text scale 1.3 (D-165).

## 11. Open questions

1. **AZ title of the Apple button** («Apple ilə davam et»). Apple HIG lists only «Sign in / Sign up / Continue with Apple», and the system button localizes to the device language; iOS has no Azerbaijani system language, so the system button cannot show AZ. Options: (a) custom button with the AZ title following HIG custom-button rules (risk: App Review); (b) system button — title follows the device language (EN / RU on most AZ devices), our other buttons stay AZ. **Leyla (security) and Ivan (Flutter senior) decide**; until then the prototype shows (a).
2. `429 OTP_RESEND_TOO_EARLY` (AUTH-01 rule 4) is not mapped in UI-21. Proposal: on the Code screen restart the resend countdown from `Retry-After` without an error message; on the Email screen open the Code screen of the current challenge. For Sergei / Nigar.
3. New keys in §8 need to be added to `specs/release-1.md` §9 (outside the design write zone) — Sergei.

## 12. Changes vs the variants prototype (04.12.2026)

Variant A kept unchanged in composition. Added: all states (§3–§5), banner slot above the buttons, field label `email_label`, platform switch, `retry_in` countdown line, attempts-left message.
