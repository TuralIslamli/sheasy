## 🎫 TASK: [UI-21] Mobile: sign-in by email code, Google and Apple on the real API

Owner: **Ivan** (senior) · Complexity: **M** · Security review: **Leyla** (new libraries, token handling) · Updated 2026-11-29 (D-56 — replaces the phone / SMS / password flow; security review F-03, F-10, F-11, verdict c), 2026-12-22 (DOC-03: mocks from OpenAPI 0.5.2, removal of old screens by D-74 / D-89, keys of A2-sign-in)

### Context
The existing auth screens (registration by phone in 5 steps, login by phone + password in 3 steps) are on mocks and no longer match the product: D-56 removes SMS and passwords. R1 needs one sign-in screen with Google, Apple (iOS only) and email code, one flow for new and returning masters, and the Terms/Privacy acceptance line.

### Figma reference
Existing frames (phone, OTP, password) are obsolete for content; the OTP 6-cell input component is reused. New screens: prototype by Aleksandra in `docs/design/prototypes/mobile-r1/` + spec `specs/screens/A2-sign-in.md` (replaces `A2-password-and-reset.md`) — **dependency**. Apple button follows Apple HIG (black on light, white on dark), Google button follows Google branding guidelines. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- **Sign-in** (`SignInScreen`): logo, slogan; buttons — iOS: «Apple ilə davam et», «Google ilə davam et», «E-poçt ilə davam et»; Android: «Google ilə davam et», «E-poçt ilə davam et»; under them `legal_accept` with links «İstifadə şərtləri» / «Məxfilik siyasəti» (in-app screen with bundled text, FB-02 / D-104). States: loading legal versions (buttons disabled, spinner), legal versions failed (`err_network` + «Yenidən cəhd et», buttons disabled), provider sheet open, signing in (button spinner, others disabled), `err_social_failed`, `err_social_email_unverified`, `err_email_sign_in_required` (→ Email screen pre-filled), `err_rate_limited` with countdown, `err_legal_version`.
- **Email** (`EmailEntryScreen`): field `email_title` / hint `email_hint`, keyboard `emailAddress`, autofill hint email, pre-filled with the last used email; CTA «Kodu göndər» disabled until the local format check passes; errors `err_email_invalid`, `err_otp_send_limit`, `err_rate_limited` (countdown from `Retry-After`), `err_email_send_failed`, `OTP_ATTEMPTS_EXCEEDED` → `err_otp_attempts`.
- **Code** (`EmailCodeScreen`): `code_title`, `code_sent_to` with the email, 6 cells, auto-submit, paste, iOS one-time-code autofill (`AutofillHints.oneTimeCode`); `code_check_spam`; resend link after `resendAvailableInSeconds` (`code_resend_in` countdown → `code_resend`); «E-poçtu dəyiş» back to Email. Errors: `OTP_INVALID` (shake + `err_otp_attempts_left` with `details.attemptsLeft`), `OTP_EXPIRED` (`err_otp_expired` + resend), `OTP_ATTEMPTS_EXCEEDED` (input disabled, 10:00 countdown, `err_otp_attempts`), `LEGAL_VERSION_MISMATCH` → back to Sign-in with `err_legal_version` (challenge stays valid: after the master taps «E-poçt ilə davam et» again the Code screen reopens with the same challenge if it has not expired).
- Light/dark (D-21).

### Components
New `SignInScreen`, `EmailEntryScreen`, `EmailCodeScreen`, `SocialSignInButton` (apple / google / email variants), `LegalAcceptLine`; reuse the OTP cell input from `Step2OtpScreen`. Removed in this PR (D-89; code and test files may be deleted inside a PR, D-74 — no separate consent): `Step1PhoneScreen`, `Step3PasswordScreen`, login phone/password screens, password strength widgets, and their tests and routes. Ivan lists the deleted files in the PR description. Design documents of the old flow are not deleted (they move to `docs/archive/` if needed).

### Business rules
1. On opening Sign-in: `GET /v1/public/legal` (load gate). Every sign-in request sends the **bundled** versions `kTermsVersion`, `kPrivacyPolicyVersion` as `acceptedTermsVersion`, `acceptedPrivacyPolicyVersion` (FB-02 rules 9–12, D-104). If the server versions differ from the bundled ones, or on `400 LEGAL_VERSION_MISMATCH`, show `err_legal_version` («update the app»); the app never resends versions from `details`.
2. Email: local check = trim + lower-case + regex of release-1 §6.2 rule 1 (hint only; the server decides). `POST /v1/auth/email/start {email, locale}` → Code screen. `POST /v1/auth/email/verify {challengeId, code, locale, accepted*}`.
3. Google: package `google_sign_in` (Ivan pins the version; Leyla reviews) configured with the iOS client id and, on Android, `serverClientId` = server client id (so the ID token `aud` is in `GOOGLE_CLIENT_IDS`); request scopes `email`, `profile`; send only `idToken` to `POST /v1/auth/google`. User cancel → stay on Sign-in silently. Sign out of the Google SDK after the server answers (Sheasy keeps its own session). Nonce (Leyla, Q-68 c): Ivan checks whether the pinned `google_sign_in` version can pass a nonce to the ID token; result written in the PR; if yes → Nigar opens a follow-up (OpenAPI `GoogleSignInRequest.nonce` + AUTH-02 check), R1 does not wait for it. Ivan also records the pinned `sign_in_with_apple` version, publisher and last release date in the PR (Leyla could not verify them).
4. Apple (iOS only, hidden on Android): package `sign_in_with_apple`; generate `rawNonce` = 32 random bytes base64url (CSPRNG), pass `sha256(rawNonce)` hex as `nonce`; scopes `email`, `fullName`; send `identityToken`, `authorizationCode`, `rawNonce` to `POST /v1/auth/apple`. User cancel → silent.
5. Name pre-fill: keep the Google display name or the Apple `givenName + familyName` (Apple gives it only on the first authorization) in memory and pass it to onboarding (UI-22) as the initial value of «Adınız»; never send it to the auth endpoints; drop it after onboarding.
6. After any successful sign-in (`AuthSessionResponse`): store tokens through `SessionStore` (UI-20: `flutter_secure_storage`, iOS `KeychainAccessibility.first_unlock_this_device`, Android encrypted storage, F-10); store the email used (email flow) or `GET /v1/me` email (social) as `sheasy_last_email` in the same secure storage (not in SharedPreferences); register the device (UI-29); `GET /v1/me`; `isNewUser == true` or `profile.onboardingCompletedAt == null` → onboarding (UI-22); else Home.
7. Error mapping by `code`: `SOCIAL_TOKEN_INVALID`, `PROVIDER_UNAVAILABLE` → `err_social_failed`; `SOCIAL_EMAIL_UNVERIFIED` → `err_social_email_unverified` and focus on «E-poçt ilə davam et»; `RATE_LIMITED` → `err_rate_limited` with countdown; `EMAIL_SEND_FAILED` → `err_email_send_failed`; `OTP_SEND_LIMIT` → `err_otp_send_limit` with countdown; `409 EMAIL_SIGN_IN_REQUIRED` (Google or Apple; the account exists with this email, but the email is not trusted for automatic linking, release-1 §6.3 rule 5.2) → show `err_email_sign_in_required`, sign out of the provider SDK, open the Email screen pre-filled with the email from the provider SDK result (Google account email / Apple credential email if given, else `sheasy_last_email`, else empty).
8. No password field, no phone field, no «Qeydiyyat» / «Daxil ol» choice anywhere in auth.
9. Session expired (`401 INVALID_REFRESH_TOKEN`, UI-20) → Sign-in screen; «E-poçt ilə davam et» opens Email pre-filled with `sheasy_last_email`.
10. Logout is in UI-30.

### Data
`GET /v1/public/legal`, `POST /v1/auth/email/start`, `POST /v1/auth/email/verify`, `POST /v1/auth/google`, `POST /v1/auth/apple`, `GET /v1/me`. Mocks (until AUTH-01/02 are on dev): MSW-like Dio mock adapter generated from `specs/api.openapi.yaml` 0.5.2 (auth endpoints unchanged since 0.5.0); code `123456` is correct, `000000` → `OTP_INVALID` with `details.attemptsLeft`. Google/Apple on simulators need real OAuth clients (Q-66); until then the mock returns a session for a fake token in debug builds only: the fake-token path lives only in the mock adapter, which is registered only when `kDebugMode` (UI-20 rule 4), and there is no fake-token or «skip sign-in» switch in production code (F-11). Mock email `taken@salon.az` → `409 EMAIL_SIGN_IN_REQUIRED` for Google/Apple.

### Localization
Keys from release-1 §9: `auth_continue_apple`, `auth_continue_google`, `auth_continue_email`, `email_title`, `email_hint`, `email_send_code`, `code_title`, `code_sent_to`, `code_check_spam`, `code_resend`, `code_resend_in`, `code_change_email`, `auth_slogan`, `email_label`, `email_placeholder`, `retry_in`, `err_otp_attempts_left`, `a11y_loading`, `a11y_verifying` (from `specs/screens/A2-sign-in.md`; `err_otp_attempts_left` replaces `err_otp_invalid` on the Code screen, `retry_in` is the countdown line under `err_rate_limited`, `err_otp_send_limit`, `err_otp_attempts`), `err_email_invalid`, `err_otp_invalid`, `err_otp_expired`, `err_otp_attempts`, `err_otp_send_limit`, `err_email_send_failed`, `err_rate_limited`, `err_social_failed`, `err_social_email_unverified`, `err_email_sign_in_required`, `err_network`, `retry`, `legal_accept`, `legal_terms`, `legal_privacy`, `err_legal_version`. Remove from `.arb`: all password, phone-registration and SMS keys (`strength_*`, `err_password_*`, `err_invalid_credentials`, `err_login_locked`, `err_phone_registered`, `forgot_*`, `new_password_title`, `rule_*`).

### ✅ Acceptance Criteria
- [ ] On iOS the Sign-in screen shows Apple, Google, email buttons in this order; on Android only Google and email (widget test with `TargetPlatform`).
- [ ] While `GET /v1/public/legal` is loading or failed, all three buttons are disabled; after failure «Yenidən cəhd et» reloads it.
- [ ] When `aynur@` is typed, then «Kodu göndər» is disabled with `err_email_invalid`.
- [ ] When «Kodu göndər» succeeds, then the Code screen shows the email and a 60 s countdown; after it, «Kodu yenidən göndər» is enabled.
- [ ] When 6 digits are entered, verify is sent automatically once; with the mock code `000000` the cells shake and `err_otp_attempts_left` shows the attempts left.
- [ ] When 3 wrong codes are entered, then the input is disabled with a 10:00 countdown and `err_otp_attempts`.
- [ ] When verify returns `isNewUser = true`, then onboarding opens at the Sector step; when `false` and onboarding completed, Home opens.
- [ ] When Google sign-in returns an `idToken`, then `POST /v1/auth/google` is sent with `idToken`, `locale` and both versions from `/public/legal`, and no name field.
- [ ] When Apple sign-in is used, then `sha256(rawNonce)` was passed to the Apple SDK and `rawNonce`, `identityToken`, `authorizationCode` are sent to `/auth/apple`.
- [ ] When the user cancels the Google or Apple sheet, then no request is sent and no error is shown.
- [ ] When `/auth/google` returns `SOCIAL_EMAIL_UNVERIFIED`, then `err_social_email_unverified` is shown.
- [ ] When `/auth/google` or `/auth/apple` returns `409 EMAIL_SIGN_IN_REQUIRED`, then `err_email_sign_in_required` is shown and the Email screen opens with the provider email pre-filled; no session is stored.
- [ ] When any sign-in returns `LEGAL_VERSION_MISMATCH`, then `err_legal_version` is shown and the next attempt still sends the bundled versions (FB-02 AC-V3).
- [ ] When the session has expired, then Sign-in opens and the Email screen is pre-filled with the last email.
- [ ] The onboarding name field is pre-filled with the Google / Apple name when available.
- [ ] No auth screen contains a password or phone field (widget-tree test).
- [ ] Tokens and `sheasy_last_email` are written only to `flutter_secure_storage` (with the F-10 options of UI-20); `idToken`, `identityToken`, `authorizationCode`, `rawNonce` are never written to disk or logs (code review + test with a logging spy).
- [ ] In a release build the sign-in with a fake token is impossible: the mock adapter is absent (UI-20 CI check) and `POST /v1/auth/google` with the mock fake token against the dev backend → `401 SOCIAL_TOKEN_INVALID` (F-11).
- [ ] The PR states the pinned versions of `google_sign_in` and `sign_in_with_apple`, whether the Google nonce is supported, and the publisher and last release date of `sign_in_with_apple`.

### Definition of Done
`flutter analyze` without errors; widget tests for every state above; golden tests for `SocialSignInButton` (3 variants) and the Sign-in screen in light + dark, iOS and Android; AZ/RU/EN; iOS project has the Sign in with Apple capability; Android has the Google client configuration for debug and release.

### 🚫 Out of Scope
Onboarding steps (UI-22); change of email and account deletion (UI-30); biometric lock; magic links; linking providers from Settings.
