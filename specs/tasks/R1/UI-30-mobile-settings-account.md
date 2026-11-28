## 🎫 TASK: [UI-30] Mobile: Settings — profile, language sync, logout, delete account

Owner: **Yuri** (junior), review **Ivan** · Complexity: **S** · Security review: **Leyla** (account deletion)

### Context
Settings is a stub (only «Çıxış»). R1 needs entry points to profile, services, working hours, online booking, language synced to the server (push language), logout and account deletion (store requirement).

### Figma reference
Not drawn (M11). Prototype by Aleksandra `docs/design/prototypes/settings/`. node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Groups: Profile (name, sectors) · Business (Xidmətlər, İş saatları, Online qeyd) · App (Dil, Tema) · Account (Çıxış, Hesabı sil).
- Profile edit: name (2–60), sectors multi-select (10).
- Delete account: warning screen → password field → «Hesabı həmişəlik sil»; wrong password `err_invalid_credentials`; success → Login.
- Light/dark.

### Components
`SettingsScreen`, `ProfileEditScreen`, `DeleteAccountScreen`, reuse language/theme pickers.

### Business rules
1. Language change: update app locale immediately and `PATCH /v1/me {locale}`.
2. Logout: confirm → `POST /v1/auth/logout {refreshToken, deviceId}` → clear secure storage and Hive caches → Login. Works offline (clears locally even if the request fails).
3. Delete: `DELETE /v1/me {password}` → `204` → clear everything → Login with toast «Hesabınız silindi».
4. Pro toggle «Pro üzvlük» is not shown (D-25).

### Data
`GET /v1/me`, `PATCH /v1/me`, `PATCH /v1/me/profile`, `POST /v1/auth/logout`, `DELETE /v1/me`.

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

### ✅ Acceptance Criteria
- [ ] When the language is switched to RU, then the UI re-renders and `PATCH /v1/me {locale:"ru"}` is sent.
- [ ] When logout is confirmed offline, then local session is cleared and Login opens.
- [ ] When delete is confirmed with a wrong password, then `err_invalid_credentials`; with the right one, Login opens with `account_deleted`.
- [ ] «Pro üzvlük» item is absent.

### Definition of Done
analyze clean; widget tests; golden for settings list light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Avatar upload; phone change; password change while logged in; notification preferences; subscription.
