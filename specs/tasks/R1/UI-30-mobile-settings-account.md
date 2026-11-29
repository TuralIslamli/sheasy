## 🎫 TASK: [UI-30] Mobile: Settings — profile, language sync, logout, delete account

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M** · Security review: **Leyla** (account deletion, email change) · Updated 2026-11-29 (D-46, D-48, D-56: email, contact phone, deletion by code)

### Context
Settings is a stub (only «Çıxış»). R1 needs entry points to profile (name, contact phone, sectors), account email and sign-in methods with email change, services, working hours, online booking, language synced to the server (push and email language), logout and account deletion confirmed by an email code (store requirement).

### Figma reference
Not drawn (M11). Prototype by Aleksandra `docs/design/prototypes/mobile-r1/`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Groups: Profile (name, contact phone, sectors) · Business (Xidmətlər, İş qrafiki, Online qeyd) · App (Dil, Tema) · Legal (İstifadə şərtləri, Məxfilik siyasəti — open `https://{WEB_DOMAIN}/{locale}/legal/terms|privacy` in in-app browser) · Account (E-poçt, Çıxış, Hesabı sil).
- Profile edit: name (2–60), contact phone (`+994` + 9 digits, optional, `onb_phone_hint` under it), sectors multi-select (10).
- Account email (`AccountEmailScreen`): current email, `email_private_relay` note when `emailIsPrivateRelay`, linked methods from `signInMethods` (icons Google / Apple / email), «E-poçtu dəyiş» → new email field → code screen (same component as UI-21) → success toast `email_changed_toast`; errors `err_email_taken`, `err_email_invalid`, `err_otp_*`, `err_otp_send_limit`, `err_rate_limited`, `err_email_send_failed`.
- Delete account (D-46, one confirmation): warning screen (`delete_warning`) with «Kodu göndər» → 6-digit code field (`delete_code_sent` with the email) → «Hesabı həmişəlik sil» enabled when 6 digits are entered — no second dialog; wrong code `err_otp_invalid` (attempts left); `OTP_ATTEMPTS_EXCEEDED` → `err_otp_attempts`; success → Sign-in with toast `account_deleted`.
- Light/dark.

### Components
`SettingsScreen`, `ProfileEditScreen`, `AccountEmailScreen`, `DeleteAccountScreen`, reuse language/theme pickers and the code input of UI-21.

### Business rules
1. Language change: update app locale immediately and `PATCH /v1/me {locale}`.
2. Logout: confirm → `POST /v1/auth/logout {refreshToken, deviceId}` → `SecureCache.wipe()` (UI-20: delete encrypted Hive boxes and the cache key) → clear secure storage → Login. Works offline (clears locally even if the request fails).
3. Delete: `POST /v1/me/deletion-code {locale}` → `202` → `DELETE /v1/me {challengeId, code}` → `204` → `SecureCache.wipe()` + clear secure storage (also `sheasy_last_email`) → Sign-in with toast `account_deleted`. The deletion is immediate and irreversible (D-46); the warning text says so.
3a. Email change: `POST /v1/me/email/change {newEmail, locale}` → `202` → `POST /v1/me/email/confirm {challengeId, code}` → `200 MeResponse` → refresh the screen, update `sheasy_last_email`.
3b. Profile: `PATCH /v1/me/profile {displayName?, contactPhone?, sectors?}`; clearing the phone sends `contactPhone: null` and shows the hint that online booking needs a phone (`missing_contact_phone`).
4. Pro toggle «Pro üzvlük» is not shown (D-25).

### Data
`GET /v1/me`, `PATCH /v1/me`, `PATCH /v1/me/profile`, `POST /v1/me/email/change`, `POST /v1/me/email/confirm`, `POST /v1/auth/logout`, `POST /v1/me/deletion-code`, `DELETE /v1/me`.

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
| `email_changed_toast` | E-poçt dəyişdirildi | E-mail изменён | Email changed |
| `delete_send_code` | Kodu göndər | Отправить код | Send code |
| `delete_code_sent` | Təsdiq kodu {email} ünvanına göndərildi | Код подтверждения отправлен на {email} | A confirmation code was sent to {email} |
| `profile_phone` | Telefon nömrəniz | Ваш номер телефона | Your phone number |

### ✅ Acceptance Criteria
- [ ] When the language is switched to RU, then the UI re-renders and `PATCH /v1/me {locale:"ru"}` is sent.
- [ ] When logout is confirmed offline, then local session is cleared and Login opens.
- [ ] When delete is confirmed with a wrong code, then `err_otp_invalid` with attempts left and nothing is wiped; with the right code, Sign-in opens with `account_deleted`.
- [ ] When «Kodu göndər» is tapped on the delete screen, then `POST /v1/me/deletion-code` is sent and `delete_code_sent` shows the account email.
- [ ] When the email is changed with the correct code, then the Account email screen shows the new email and `email_changed_toast`; `409 EMAIL_TAKEN` shows `err_email_taken`.
- [ ] When `emailIsPrivateRelay = true`, then the note «Apple-ın gizli ünvanı» is shown under the email.
- [ ] When the contact phone is saved as `50 123 45 67`, then `PATCH /v1/me/profile {contactPhone:"+994501234567"}` is sent.
- [ ] After logout and after account deletion, no Hive box with appointments or clients exists on disk and `sheasy_cache_key` is absent from secure storage (integration test).
- [ ] The delete flow has exactly one confirmation action («Hesabı həmişəlik sil»), no password field and no second dialog.
- [ ] «Pro üzvlük» item is absent.

### Definition of Done
analyze clean; widget tests; golden for settings list light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Avatar upload; phone verification; linking / unlinking Google or Apple from Settings; notification preferences; subscription; members and roles.
