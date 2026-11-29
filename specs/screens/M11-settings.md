# M11 — Settings, profile edit, account deletion

> **Update needed (D-56, 2026-11-29):** the profile has an editable contact phone (not verified); a new «E-poçt» row (email, Apple relay note, sign-in methods, change email); account deletion is confirmed by a 6-digit code sent to the email instead of a password (`delete_password`, `profile_phone_locked` are obsolete). Rules and texts: task UI-30, `specs/release-1.md` §6.15, §6.20. Aleksandra updates the prototype.

> **Update needed (security review F-01, F-06, F-07, 2026-11-29):** (1) Account group gets «Bütün cihazlardan çıx» between «Çıxış» and «Hesabı sil», with a confirmation dialog (`logout_all_confirm` / `logout_all_body`); (2) email change has three steps — new address → code from the **current** address (with the hint `email_change_no_access` + support link) → code from the new address; (3) on iOS for Apple users the delete screen offers «Apple ilə təsdiqlə» (primary) and «Kodu e-poçta göndər» (secondary). Rules and texts: UI-30, `specs/release-1.md` §6.4 rule 8, §6.15 rule 1a, §6.20, §9.

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-30 · Decisions: D-25, D-41, D-46, D-48
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=settings|profile|delete`.** Not in Figma. UI-30 mentions `prototypes/settings/`; it lives in `mobile-r1/`.

## Settings (5th tab «Ayarlar»)

Title `titleXl`. Profile card (avatar lg, name, sectors, phone, chevron → Profile). Groups with caps labels: **Biznes** (Xidmətlər «5», İş qrafiki «Be–Şə», Online qeyd «Aktiv»), **Tətbiq** (Dil «Azərbaycanca» → sheet with 3 languages, Tema «Sistem»), **Hüquqi** (İstifadə şərtləri, Məxfilik siyasəti — in-app browser), **Hesab** (Çıxış → dialog; «Hesabı sil» in `status.error`, danger plate). Footer: version. No «Pro üzvlük» (D-25).
Logout dialog body tells what happens on this phone (new text).

## Profile

«Ad və soyad» + help, «İxtisas» multi-select chips (10 sectors, ✓ when on), caption that the phone cannot be changed yet; sticky «Saxla».

## Delete account (D-46: one confirmation)

App bar «Hesabı sil». Danger plate, title, `delete_warning`, card listing what is deleted (red ✕ rows) + «Bərpa etmək mümkün olmayacaq.», password field «Təsdiq üçün şifrə», sticky `btn danger` «Hesabı həmişəlik sil» (`statusFill.error`, white 4.83:1) — disabled until a password is typed. No second dialog. States: empty · filled · wrong password (`err_invalid_credentials`) · locked (`err_login_locked`, field disabled) · deleting · done → Login with toast «Hesabınız silindi».

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `settings_app` / `settings_legal` / `settings_account` | Tətbiq / Hüquqi / Hesab | Приложение / Правовое / Аккаунт | App / Legal / Account |
| `settings_theme_system` | Sistem | Системная | System |
| `settings_booking_on` | Aktiv | Вкл. | On |
| `logout_body` | Bu telefondakı qeydlər və müştərilər silinəcək, serverdə qalacaq. | Записи и клиенты удалятся с этого телефона, на сервере останутся. | Appointments and clients are removed from this phone and stay on the server. |
| `profile_title` | Profil | Профиль | Profile |
| `profile_sectors` | İxtisas | Специализация | Specialisation |
| `profile_phone_locked` | Telefon nömrəsini dəyişmək hələ mümkün deyil. | Сменить номер телефона пока нельзя. | Changing the phone number is not available yet. |
| `delete_title` | Hesab həmişəlik silinəcək | Аккаунт будет удалён навсегда | Your account will be deleted permanently |
| `delete_items` | Profil və iş qrafiki · Xidmətlər və qiymətlər · Bütün qeydlər və müştərilər · Online qeyd linki | Профиль и график · Услуги и цены · Все записи и клиенты · Ссылка онлайн-записи | Profile and schedule · Services and prices · All appointments and clients · Booking link |
| `delete_irreversible` | Bərpa etmək mümkün olmayacaq. | Восстановить будет нельзя. | This cannot be undone. |
| `delete_password` | Təsdiq üçün şifrə | Пароль для подтверждения | Password to confirm |
