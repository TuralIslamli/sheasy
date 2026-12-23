## 🎫 TASK: [UI-30] Mobile: Settings — profile, language sync, logout, delete account

Owner: **Yuri** (junior), review **Ivan** · Complexity: **L** (was M; three-step email change, logout-all, Apple confirmation) · Security review: **Leyla** (account deletion, email change, logout-all) · Updated 2026-11-29 (D-46, D-48, D-56: email, contact phone, deletion by code; security review F-01, F-06, F-07, F-12) · Updated 2026-12-23 (TECH-69 batch 5: hint after an uncertain result of the email change and an empty sign-in field, TECH-68, D-187, D-190, D-193; inactive back arrow while confirming, TECH-69 M-1)

### Context
Settings is a stub (only «Çıxış»). R1 needs entry points to profile (name, contact phone, sectors), account email and sign-in methods with email change, services, working hours, online booking, language synced to the server (push and email language), logout, log out on all devices (remote kill switch for a stolen phone, F-06) and account deletion confirmed by an email code or, for Apple users on iOS, by Sign in with Apple (store requirement, F-07).

### Figma reference
Not drawn (M11). Prototype by Aleksandra `docs/design/prototypes/mobile-r1/` — **update needed** (dependency): «Bütün cihazlardan çıx» row + dialog, three-step email change with the support hint, Apple confirmation on the delete screen (see `specs/screens/M11-settings.md` note). node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Groups: Profile (name, contact phone, sectors) · Business (Xidmətlər, İş qrafiki, Online qeyd) · App (Dil, Tema) · Legal (İstifadə şərtləri, Məxfilik siyasəti — open the in-app `LegalDocumentScreen` with bundled text, FB-02 / D-104) · Account (E-poçt, Çıxış, Bütün cihazlardan çıx, Hesabı sil).
- Profile edit: name (2–60), contact phone (`+994` + 9 digits, optional, `onb_phone_hint` under it), sectors multi-select (10).
- Account email (`AccountEmailScreen`): current email, `email_private_relay` note when `emailIsPrivateRelay`, linked methods from `signInMethods` (icons Google / Apple / email), «E-poçtu dəyiş» → (1) new email field (the example address from its placeholder is not accepted: `email_is_example` under the field at once, no request, TECH-119) → (2) code screen «current address» (`email_change_code_current` with the current email; the same code component as UI-21; resend = repeat step 1 after the countdown; under it the hint `email_change_no_access` with a `mailto:` link to `SUPPORT_EMAIL`) → (3) code screen «new address» (`email_change_code_new` with the new email; resend → `resend-new`) → success toast `email_changed_toast`; errors `err_email_taken`, `err_email_invalid`, `err_otp_*`, `err_otp_send_limit`, `err_rate_limited`, `err_email_send_failed`. Back from step 3 returns to step 1 (a new step-1 code is needed). While a request runs on step 3 (the code is being confirmed or a new code is being sent), Back — the app bar button and the system Back — does nothing; after the answer or a timeout (connect 10 s, receive 20 s) it works again. After a success the master is on the account email screen with the new address and `email_changed_toast` (TECH-64 M-20). While that request runs, the app bar arrow is drawn inactive (`text.tertiary`) and the screen reader calls it unavailable; after the answer it is `text.primary` and works again (TECH-69 M-1). Uncertain result of step 3 (TECH-68, D-187, D-190; release-1 §6.20 rule 8): `POST /v1/me/email/confirm` was sent and ended with no answer (no connection, a timeout), a status ≥ 500, an answer without a known error code, or an exception after the answer (an unreadable `200`, the new tokens not stored) → under the usual error line the persistent hint `email_change_maybe_done` (icon `info` `iconSm`, 4 pt gap, text `labelSm`, both `text.secondary`, 16 pt above; as built in `3ac00d9`, no design, Aleksandra checks screenshots). It is not a snackbar: it stays on every step of the screen until the screen is closed or a confirmation succeeds, and the screen reader announces it once when it appears. Clear refusals — any 4xx with an error code (`OTP_INVALID`, `OTP_EXPIRED`, `EMAIL_TAKEN`, `OTP_ATTEMPTS_EXCEEDED`, `VALIDATION_ERROR`, `RATE_LIMITED`) — add no hint; `401` → session-expired handling (UI-20). Sign-in after an uncertain result (D-193, `a133d7a`): the app keeps a mark in process memory only, nothing is written to the device; while it is set the email field of the sign-in opens empty (`sheasy_last_email` is not pre-filled) with the same hint under it, and the new address is never pre-filled. The mark clears on a successful sign-in, a successful email change and an app restart (as built, also on account deletion).
- Log out on all devices: row «Bütün cihazlardan çıx» → dialog `logout_all_confirm` / `logout_all_body` with «Bütün cihazlardan çıx» (danger) and «Geri» → loading → Sign-in with toast `logout_all_done`; offline / error → `err_network` / `error_generic` in the dialog, nothing wiped.
- Delete account (D-46, one confirmation): warning screen (`delete_warning`) with «Kodu göndər» → 6-digit code field (`delete_code_sent` with the email) → «Hesabı həmişəlik sil» enabled when 6 digits are entered — no second dialog; wrong code `err_otp_invalid` (attempts left); `OTP_ATTEMPTS_EXCEEDED` → `err_otp_attempts`; success → Sign-in with toast `account_deleted`.
- Delete account, iOS + `signInMethods` contains `apple` (F-07): the warning screen shows the primary button «Apple ilə təsdiqlə» (`delete_confirm_apple`, Apple HIG style, danger context text `delete_warning` above it) and the secondary «Kodu e-poçta göndər» (`delete_send_code_email`, opens the code flow above). The Apple sheet is the one confirmation — no code, no second dialog. States: Apple sheet open; deleting (spinner); user cancelled the sheet → back to the warning screen silently; `REAUTH_FAILED` → `err_reauth_failed`, nothing wiped; `PROVIDER_UNAVAILABLE` / `RATE_LIMITED` → `err_social_failed` / `err_rate_limited`. Android: code flow only.
- Light/dark.

### Components
`SettingsScreen`, `ProfileEditScreen`, `AccountEmailScreen`, `DeleteAccountScreen`, reuse language/theme pickers and the code input of UI-21.

### Business rules
1. Language change: update app locale immediately and `PATCH /v1/me {locale}`.
2. Logout: confirm → `POST /v1/auth/logout {refreshToken, deviceId}` → `SecureCache.wipe()` (UI-20: delete encrypted Hive boxes and the cache key) → clear secure storage → Login. Works offline (clears locally even if the request fails).
3. Delete: `POST /v1/me/deletion-code {locale}` → `202` → `DELETE /v1/me {challengeId, code}` → `204` → `SecureCache.wipe()` + clear secure storage (also `sheasy_last_email`) → Sign-in with toast `account_deleted`. The deletion is immediate and irreversible (D-46); the warning text says so.
3a. Email change (F-01): `POST /v1/me/email/change {newEmail, locale}` → `202 {challengeId: c1}` (code to the **current** address) → `POST /v1/me/email/verify-current {challengeId: c1, code}` → `202 {challengeId: c2}` (code to the new address) → optional `POST /v1/me/email/resend-new {challengeId: c2}` → `202 {challengeId: c3}` (use the newest id) → `POST /v1/me/email/confirm {challengeId, code, refreshToken, deviceId}` (refresh token and device id from `SessionStore`) → `200 {me, tokens}` → `SessionStore.replaceTokens(tokens)` **before** any other request, update `meProvider` with `me`, update `sheasy_last_email` (a failure to write it is not an error: the change is done, TECH-64 M-8), toast `email_changed_toast` (other phones are signed out). `401 INVALID_REFRESH_TOKEN` from confirm → normal session-expired handling (UI-20).
3c. Log out on all devices (F-06): confirm → `POST /v1/auth/logout-all` (no body) → `204` → `SecureCache.wipe()` + clear secure storage (tokens, device id; `sheasy_last_email` is kept for pre-fill) → Sign-in with toast `logout_all_done`. Unlike rule 2 it does **not** clear locally when the request fails (the point is the remote revocation): error → message in the dialog, the user stays signed in. `429 RATE_LIMITED` → `err_rate_limited`.
3d. Apple confirmation of deletion (F-07, iOS only, user with `signInMethods` ∋ `apple`): generate `rawNonce` (32 random bytes base64url, CSPRNG) → Sign in with Apple with `nonce = sha256(rawNonce)` hex, scopes none → `DELETE /v1/me {appleIdentityToken, authorizationCode, rawNonce}` → `204` → same cleanup as rule 3. The token, code and nonce are never stored or logged.
3b. Profile: `PATCH /v1/me/profile {displayName?, contactPhone?, sectors?}`; clearing the phone sends `contactPhone: null` and shows the hint that online booking needs a phone (`missing_contact_phone`).
4. Pro toggle «Pro üzvlük» is not shown (D-25).

### Data
`GET /v1/me`, `PATCH /v1/me`, `PATCH /v1/me/profile`, `POST /v1/me/email/change`, `POST /v1/me/email/verify-current`, `POST /v1/me/email/resend-new`, `POST /v1/me/email/confirm`, `POST /v1/auth/logout`, `POST /v1/auth/logout-all`, `POST /v1/me/deletion-code`, `DELETE /v1/me` (code or Apple variant). Mocks from OpenAPI 0.5.0 (until AUTH-03, AUTH-04, PROFILE-04 are on dev). `SUPPORT_EMAIL` for the `mailto:` link: `--dart-define=SUPPORT_EMAIL` (same value as backend config).

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `settings_business` | Biznes | Бизнес | Business |
| `logout` | Çıxış | Выйти | Log out |
| `logout_confirm` | Hesabdan çıxılsın? | Выйти из аккаунта? | Log out? |
| `delete_account` | Hesabı sil | Удалить аккаунт | Delete account |
| `delete_warning` | Bütün məlumatlarınız — xidmətlər, qeydlər, müştərilər — həmişəlik silinəcək. Online qeyd linkiniz işləməyəcək | Все ваши данные — услуги, записи, клиенты — будут удалены навсегда. Ссылка онлайн-записи перестанет работать | All your data — services, appointments, clients — will be deleted permanently. Your booking link will stop working |
| `delete_confirm_btn` | Hesabı həmişəlik sil | Удалить навсегда | Delete permanently |
| `account_deleted` | Hesabınız silindi | Аккаунт удалён | Your account has been deleted |
| `settings_email` | E-poçt | E-mail | Email |
| `settings_sign_in_methods` | Giriş üsulları | Способы входа | Sign-in methods |
| `email_change_cta` | E-poçtu dəyiş | Изменить e-mail | Change email |
| `email_new_title` | Yeni e-poçt | Новый e-mail | New email |
| `email_changed_toast` | E-poçt dəyişdirildi. Digər cihazlarda hesabdan çıxış edildi | E-mail изменён. На других устройствах выполнен выход | Email changed. You were logged out on other devices |
| `email_change_code_current` | Təsdiq kodu hazırkı e-poçtunuza göndərildi: {email} | Код подтверждения отправлен на ваш текущий e-mail: {email} | A confirmation code was sent to your current email: {email} |
| `email_change_code_new` | İndi yeni e-poçta göndərilən kodu daxil edin: {email} | Теперь введите код, отправленный на новый e-mail: {email} | Now enter the code sent to your new email: {email} |
| `email_change_no_access` | Köhnə e-poçta girişiniz yoxdur? Dəstək xidmətinə yazın: {supportEmail} | Нет доступа к старому e-mail? Напишите в поддержку: {supportEmail} | No access to your old email? Write to support: {supportEmail} |
| `logout_all` | Bütün cihazlardan çıx | Выйти на всех устройствах | Log out on all devices |
| `logout_all_confirm` | Bütün cihazlardan çıxılsın? | Выйти на всех устройствах? | Log out on all devices? |
| `logout_all_body` | Bu telefon daxil olmaqla bütün telefonlarda hesabdan çıxış ediləcək. Yenidən daxil olmaq üçün e-poçt, Google və ya Apple istifadə edin. | Вы выйдете из аккаунта на всех телефонах, включая этот. Чтобы войти снова, используйте e-mail, Google или Apple. | You will be logged out on every phone, including this one. To sign in again, use email, Google or Apple. |
| `logout_all_done` | Bütün cihazlardan çıxış edildi | Выполнен выход на всех устройствах | Logged out on all devices |
| `delete_confirm_apple` | Apple ilə təsdiqlə | Подтвердить через Apple | Confirm with Apple |
| `delete_send_code_email` | Kodu e-poçta göndər | Отправить код на e-mail | Send code by email |
| `err_reauth_failed` | Təsdiq alınmadı. Yenidən cəhd edin və ya kodu e-poçta göndərin | Подтверждение не удалось. Попробуйте снова или получите код на e-mail | Confirmation failed. Try again or get a code by email |
| `delete_send_code` | Kodu göndər | Отправить код | Send code |
| `delete_code_sent` | Təsdiq kodu {email} ünvanına göndərildi | Код подтверждения отправлен на {email} | A confirmation code was sent to {email} |
| `profile_phone` | Telefon nömrəniz | Ваш номер телефона | Your phone number |
| `email_change_maybe_done` (TECH-68) | E-poçt artıq dəyişdirilmiş ola bilər. Tətbiq yenidən giriş istəsə, yeni ünvanla daxil olun | Возможно, e-mail уже изменён. Если приложение попросит войти, используйте новый адрес | Your email may already be changed. If the app asks you to sign in, use the new address (D-190 has «e-mail»; the build follows the EN glossary «email», see TECH-69) |

### ✅ Acceptance Criteria
- [ ] When the language is switched to RU, then the UI re-renders and `PATCH /v1/me {locale:"ru"}` is sent.
- [ ] When logout is confirmed offline, then local session is cleared and Login opens.
- [ ] When delete is confirmed with a wrong code, then `err_otp_invalid` with attempts left and nothing is wiped; with the right code, Sign-in opens with `account_deleted`.
- [ ] When «Kodu göndər» is tapped on the delete screen, then `POST /v1/me/deletion-code` is sent and `delete_code_sent` shows the account email.
- [ ] When «E-poçtu dəyiş» is submitted with a new address, then `POST /v1/me/email/change` is sent and the next screen shows `email_change_code_current` with the **current** email and the `email_change_no_access` hint with the support address.
- [ ] When the current-address code is correct, then `POST /v1/me/email/verify-current` is sent and the next screen shows `email_change_code_new` with the new email; «Kodu yenidən göndər» there calls `POST /v1/me/email/resend-new` with the latest `challengeId`.
- [ ] When the new-address code is correct, then `POST /v1/me/email/confirm` carries `challengeId`, `code`, the stored `refreshToken` and `deviceId`; after `200` the stored tokens equal `tokens` from the response (secure-storage test), the next API call uses the new access token, the screen shows the new email and `email_changed_toast`.
- [ ] `409 EMAIL_TAKEN` in step 1 or 2 shows `err_email_taken`; `OTP_INVALID` in step 2 or 3 shows `err_otp_invalid` with attempts left.
- [ ] When `POST /v1/me/email/confirm` ends with no answer, a receive timeout, `500 INTERNAL_ERROR`, `503` without a body, an unreadable `200` or a failure to store the new tokens, then the error line and under it `email_change_maybe_done` are shown; after another code, a following `OTP_INVALID` and Back to step 1 the hint is still shown; after the screen is closed and opened again it is gone (TECH-68).
- [ ] When an uncertain result happened and the master later reaches the sign-in, then the email field is empty and the hint is under it; after a successful sign-in the mark is gone and the next sign-in pre-fills the last email again (TECH-68, D-193, `sign_in_flow_test.dart`).
- [ ] When `POST /v1/me/email/confirm` answers `400 OTP_INVALID`, `400 OTP_EXPIRED`, `409 EMAIL_TAKEN`, `429 OTP_ATTEMPTS_EXCEEDED` or `429 RATE_LIMITED` with no earlier uncertain result, then only the error line is shown, no hint (TECH-68).
- [ ] While the step-3 request runs, the app bar back button is disabled (no `onPressed`, the semantics node is not enabled) and drawn in `text.tertiary`; after the answer it is enabled and `text.primary` (TECH-69 M-1).
- [ ] When «Bütün cihazlardan çıx» is confirmed online, then `POST /v1/auth/logout-all` is sent, local data is wiped (same integration check as logout) and Sign-in opens with `logout_all_done`; when it fails (offline), then nothing is wiped and the dialog shows `err_network`.
- [ ] On iOS with `signInMethods` containing `apple`, the delete screen shows «Apple ilə təsdiqlə» and «Kodu e-poçta göndər»; on Android, or without Apple, only the code flow (widget test with `TargetPlatform`).
- [ ] When the Apple sheet succeeds, then `DELETE /v1/me` is sent with `appleIdentityToken`, `authorizationCode`, `rawNonce` and `sha256(rawNonce)` was passed to the SDK; `204` → Sign-in with `account_deleted`; `REAUTH_FAILED` → `err_reauth_failed` and nothing wiped; sheet cancelled → no request.
- [ ] When `emailIsPrivateRelay = true`, then the note «Apple-ın gizli ünvanı» is shown under the email.
- [ ] When the contact phone is saved as `50 123 45 67`, then `PATCH /v1/me/profile {contactPhone:"+994501234567"}` is sent.
- [ ] After logout and after account deletion, no Hive box with appointments or clients exists on disk and `sheasy_cache_key` is absent from secure storage (integration test).
- [ ] The delete flow has exactly one confirmation action («Hesabı həmişəlik sil» after the code, or the Apple sheet), no password field and no second dialog.
- [ ] `appleIdentityToken`, `authorizationCode`, `rawNonce`, codes and refresh tokens never appear in logs (logging-spy test).
- [ ] «Pro üzvlük» item is absent.

### Definition of Done
analyze clean; widget tests; golden for settings list light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Avatar upload; phone verification; linking / unlinking Google or Apple from Settings; list of active sessions / devices; Apple confirmation on Android; change of email through support (manual, release-1 §8.2); notification preferences; subscription; members and roles.
