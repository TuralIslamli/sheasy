## 🎫 TASK: [UI-21] Mobile: registration, login, forgot password on real API

Owner: **Ivan** (senior) · Complexity: **M** · Security review: **Leyla** · Updated 2026-11-29 (D-48)

### Context
Auth screens exist on mocks (registration 5 steps, login 3 steps). They must call the API, apply the password policy D-22, and get a forgot-password flow.

### Figma reference
Existing frames: Auth flow (phone, OTP, password, sector), Login — `docs/design/figma-export/auth/`, `login/`. node ID = <TO_FILL_FROM_FIGMA_MCP>. Forgot-password screens are not drawn → reuse phone/OTP/password components; Aleksandra confirms in one prototype (D-19).

### Screen states
- Phone: default, invalid, loading, `409 PHONE_ALREADY_REGISTERED` (inline error + «Daxil olun» link), `400 PHONE_NOT_ALLOWED`, `429` with countdown.
- OTP: default with 60 s resend countdown, loading, `OTP_INVALID` (shake + «Kod yanlışdır», attempts left), `OTP_EXPIRED`, `OTP_ATTEMPTS_EXCEEDED` (input disabled 5 min countdown), `OTP_SEND_LIMIT`.
- Password: strength bar 4 levels Zəif/Orta/Yaxşı/Güclü (release-1 §6.3), rule hints (8+ simvol, hərf, rəqəm) turn green when met; hint `err_password_too_long` when > 72 bytes UTF-8 (after NFC); hint `err_password_contains_phone` when the password contains the 9 digits of the entered phone; server `reason=common` → `err_password_common` under the field; button disabled until local rules + match. Under the button: `legal_accept` with links «İstifadə şərtləri» and «Məxfilik siyasəti» (in-app browser, `https://{WEB_DOMAIN}/{locale}/legal/terms|privacy`).
- Login: `INVALID_CREDENTIALS`, `LOGIN_LOCKED` (countdown + link «Şifrəni unutmusunuz?»).
- Any step: `429 RATE_LIMITED` (incl. the global SMS cap) → `err_rate_limited` with countdown from `Retry-After`.
- Forgot password: phone → OTP (`purpose=password_reset`) → new password → Home.
- Light/dark (D-21).

### Components
Existing `Step1PhoneScreen`, `Step2OtpScreen`, `Step3PasswordScreen`, login screens, `StepIndicator` (login: 2 dots — fix R-03), new `ForgotPasswordFlow`.

### Business rules
1. Registration sequence: `otp/request(registration)` → `verify-otp` (keep `legal.termsVersion`, `legal.privacyPolicyVersion`) → password → `register(verificationToken, password, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion)` → onboarding (UI-22). On `400 LEGAL_VERSION_MISMATCH` → take the versions from `details`, show `err_legal_version`, master taps «Davam et» again (same token).
2. Phone: `+994` + 9 digits validated client-side; the prefix list `10,50,51,55,60,70,77,99` is only a hint (shown as `err_phone_not_allowed` before the request); the server answer `PHONE_NOT_ALLOWED` is authoritative (D-48).
3. OTP auto-submit on 6 digits; paste supported; resend enabled after `resendAvailableInSeconds`.
4. Password is NFC-normalized before local checks and before sending (Dart has no built-in NFC: Ivan picks a normalization package, e.g. `unorm_dart`, or a platform channel — Leyla reviews the choice); the server normalizes again, so the server result is authoritative; strength computed locally exactly per release-1 §6.3; server `PASSWORD_POLICY_VIOLATION` shown under the field by `details.reason` (`too_short`/`missing_letter`/`missing_digit` → `err_password_policy`, `too_long`/`too_many_bytes` → `err_password_too_long`, `common` → `err_password_common`, `contains_phone` → `err_password_contains_phone`).
5. After register/login: register device (UI-29), load `GET /v1/me`; if `onboardingCompletedAt == null` → onboarding; else Home.
6. Logout is in UI-30.

### Data
`POST /v1/auth/otp/request`, `/verify-otp`, `/register`, `/login`, `/password/reset`.

### Localization
Keys from release-1 §9: `err_phone_registered`, `err_phone_not_allowed`, `err_otp_invalid`, `err_otp_expired`, `err_otp_attempts`, `err_otp_send_limit`, `err_rate_limited`, `err_invalid_credentials`, `err_login_locked`, `err_password_policy`, `err_password_too_long`, `err_password_common`, `err_password_contains_phone`, `legal_accept`, `legal_terms`, `legal_privacy`, `err_legal_version`, `strength_weak/fair/good/strong` (replace `strength_very_weak` — D-22/D-23), plus:
| Key | AZ | RU | EN |
|---|---|---|---|
| `forgot_title` | Şifrəni bərpa edin | Восстановите пароль | Reset your password |
| `new_password_title` | Yeni şifrə yaradın | Создайте новый пароль | Create a new password |
| `rule_min_len` | Ən azı 8 simvol | Минимум 8 символов | At least 8 characters |
| `rule_letter` | Ən azı 1 hərf | Минимум 1 буква | At least 1 letter |
| `rule_digit` | Ən azı 1 rəqəm | Минимум 1 цифра | At least 1 digit |

### ✅ Acceptance Criteria
- [ ] When a registered number is entered on registration, then `err_phone_registered` with a link to Login; no OTP screen.
- [ ] When `+994 12 …` is entered, then the button is disabled with `err_phone_not_allowed`.
- [ ] When 3 wrong codes are entered, then the input is disabled with a 5:00 countdown.
- [ ] Strength: `abcdefg1` → Orta; `Abcdefg1!` → Yaxşı; `abcdefghijk1` → Yaxşı; `Abcdefghijk1` → Güclü; `abcdefgh` → Zəif and button disabled.
- [ ] When registration succeeds, then onboarding opens at the Sector step.
- [ ] When login succeeds for a user with completed onboarding, then Home opens; when `onboardingCompletedAt == null`, onboarding opens.
- [ ] When forgot password completes, then Home opens and old sessions on other devices are logged out (server).
- [ ] Login step indicator shows 2 dots.
- [ ] The password step shows `legal_accept` with two working links; `register` is sent with both versions received from `verify-otp`.
- [ ] When `register` returns `LEGAL_VERSION_MISMATCH`, then `err_legal_version` is shown and the next tap sends the versions from `details`.
- [ ] When the phone is `+994 50 123-45-67` and the password `a501234567`, then `err_password_contains_phone` and the button is disabled.
- [ ] When the password is 40 × `ə` + `1`, then `err_password_too_long` and the button is disabled (72-byte check).
- [ ] When the server returns `reason=common`, then `err_password_common` under the field.
- [ ] When login is locked, then the «Şifrəni unutmusunuz?» link opens the forgot-password flow.

### Definition of Done
analyze clean; widget tests for each state above; golden tests for password strength bar (4 levels) in light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Onboarding steps (UI-22); biometric login; change phone.
