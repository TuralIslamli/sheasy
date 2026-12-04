# UI-21 · Sign-in by email code (D-56) — variants for choice

**Date:** 04.12.2026 · **Author:** Aleksandra · **Status:** awaiting Tural's choice (via Nigar). After the choice: full spec `specs/screens/A2-sign-in.md` with all states from `specs/tasks/R1/UI-21-mobile-auth-integration.md`.

Open `index.html`. The demo panel switches **variant** (A / B / C), **platform** (iOS: Apple + Google + email; Android: Google + email), **screen** and **theme**.
URL: `?screen=signin|email|code&v=a|b|c&os=ios|android&theme=dark|light`. Only the main state of each screen is drawn.

| Variant | Idea | Benchmarks |
|---|---|---|
| A · Тихий центр | Screen background, Two Anchors icon + wordmark + slogan centred, buttons at the bottom. Email / Code = regular app screens with app bar | Linear, Notion |
| B · Бренд-сцена | Brand gradient stage on top (white icon, wordmark, slogan as a large headline), buttons on a sheet. Email / Code reuse the existing `auth-head` gradient header | Revolut, Booksy |
| C · Линия дня | Illustration «route of the day»: 09:00 anchor → appointments → 19:00 anchor (Two Anchors story, logo not altered). Left-aligned text; Email / Code show a two-dot progress | brand storytelling |

Common to all variants:
- Button order iOS: Apple, Google, E-poçt; Android: Google, E-poçt (UI-21 AC). All 56 pt high, radius `lg`, equal width.
- Apple: black on light, white on dark (Apple HIG, Sign in with Apple). Google: light style `#FFFFFF` / stroke `#747775` / text `#1F1F1F`, dark style `#131314` / stroke `#8E918F` / text `#E3E3E3`, full-colour «G» (Google Sign-in branding guidelines). These colours are the providers', not Sheasy tokens.
- «E-poçt ilə davam et» = Sheasy primary (`accent.fill`).
- The logos in the prototype are copies for the mock only; production uses the official asset files (Apple Design Resources, Google branding bundle).
- 6-cell code input and the legal line follow `A2-password-and-reset.md`.

Check: `python3 -I docs/design/prototypes/mobile-r1-signin/build.py && python3 -I docs/design/prototypes/mobile-r1-signin/check_variants.py` — on 04.12.2026: 24 views (iOS: 3 variants × 3 screens × 2 themes; Android: Sign-in × 3 variants × 2 themes), 0 console errors, 0 touch-target failures, 0 contrast failures. Screenshots: `screenshots/<variant>_<screen>[_light].png` (iOS).

Open points for the full spec (not decided here):
1. Slogan «Siz — peşəkar. Qalanı bizdə.» is taken from the Splash code; release-1 §9 has no key for it (needs `auth_slogan`, Sergei).
2. Apple button title in AZ («Apple ilə davam et»): HIG lists only the English titles; iOS has no AZ system locale, so the system button cannot localise to AZ. A custom button with an AZ title goes through App Review — Leyla / Ivan to confirm the approach.
3. Google font: guidelines name Google Sans / Roboto Medium; the prototype uses Roboto 500.
