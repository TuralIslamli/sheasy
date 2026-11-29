# A2 — Registration password step, login password step, forgot password

> **Superseded on 2026-11-29 by D-56** (no password, no SMS): sign-in by email code, Google and Apple — `specs/release-1.md` US-M-01, §6.2–§6.3, task UI-21. Aleksandra replaces this spec with `specs/screens/A2-sign-in.md` and the prototype (sign-in, email, code screens). Only the 6-cell code input and the legal line styles below stay valid.

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-21 · Decisions: D-19, D-22, D-26, D-48
**Source: Figma for the existing auth frames (`docs/design/figma-export/auth/`, `login/`, node ID `<TO_FILL_FROM_FIGMA_MCP>`) + prototype `docs/design/prototypes/mobile-r1/index.html?screen=password|forgot|login` for the changes.** One variant (change of an existing screen, D-19).

## Changes vs Figma (with reasons)

1. Header gradient is the brand gradient `#1A56DB → #3B82F6` (D-26), not violet. Back button and icon plate use `brand.whiteA25`.
2. Subtitle «Minimum 8 simvol — rəqəm və hərflər» is removed from the header. Its rules move under the field as a live checklist «Ən azı 8 simvol / 1 hərf / 1 rəqəm» (info icon → green check when met, red alert when violated). Reason: UI-21 requires per-rule hints. Also, small white text in the lower-right part of the gradient fails AA (tokens.md rule 1).
3. Strength bar: 4 segments + label Zəif (`status.error`) / Orta (`status.warning`) / Yaxşı (`text.accent`) / Güclü (`status.success`), computed per release-1 §6.3.
4. Above the button: `legal_accept` with two inline links «İstifadə şərtləri», «Məxfilik siyasəti» (in-app browser). Inline links are exempt from the 44 pt target rule (WCAG 2.5.8). Each link still gets ≥ 24 pt line height.
5. Step dots: registration has **6** (phone, OTP, password, sector, name, hours); Welcome has no dots. Login has 2 dots (fixes R-03). Forgot password has 3.

## States

Password: empty · weak (no digit → digit rule red, button disabled) · fair · strong + confirm matches (✓, `status.success` border) · mismatch (✕ + «Şifrələr uyğun gəlmir») · contains phone (`err_password_contains_phone` under the field) · > 72 bytes (`err_password_too_long`) · server `common` (`err_password_common`) · `LEGAL_VERSION_MISMATCH` (warning banner `err_legal_version` above the fields; the next tap resends) · submitting (spinner).
Forgot: phone (title `forgot_title`, CTA «Kodu göndər») → OTP (6 cells 48 × 56, resend countdown) → new password (`new_password_title`, no legal line, CTA «Şifrəni yenilə») → Home.
Login password: default · `err_invalid_credentials` · `err_login_locked` (field disabled + hint that reset removes the lock) · link «Şifrəni unutmusunuz?» (ghost button 44) → forgot.

## New texts

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `err_password_mismatch` | Şifrələr uyğun gəlmir | Пароли не совпадают | Passwords don't match |
| `forgot_sub` | Qeydiyyatdan keçdiyiniz nömrəni daxil edin — SMS ilə kod göndərəcəyik | Введите номер, на который вы зарегистрированы, — мы отправим код по SMS | Enter the number you registered with — we'll send a code by SMS |
| `send_code` | Kodu göndər | Отправить код | Send code |
| `otp_sent_to` | {phone} nömrəsinə göndərilən 6 rəqəmli kodu daxil edin | Введите 6-значный код, отправленный на {phone} | Enter the 6-digit code sent to {phone} |
| `reset_submit` | Şifrəni yenilə | Обновить пароль | Update password |
| `login_password_title` | Şifrənizi daxil edin | Введите пароль | Enter your password |
| `login_locked_hint` | Şifrəni SMS kodu ilə bərpa etsəniz, kilid dərhal açılır. | Если восстановить пароль по SMS-коду, блокировка снимется сразу. | Resetting the password by SMS code removes the lock immediately. |

Other keys: UI-21 and release-1 §9.

## Accessibility

AA in dark and light, targets ≥ 44 (eye toggle 44), 0 failures in `_lib/check.py`. The strength label is text, not only colour. Rule items change icon + colour. Announce strength changes politely (`liveRegion`).
