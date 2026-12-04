# UI-21 · Sign-in by email code (D-56) — prototype, variant A «Тихий центр» (D-88)

**Date:** 04.12.2026 · **Author:** Aleksandra · **Spec:** `specs/screens/A2-sign-in.md` · **Status:** for approval.

Open `index.html`. Demo panel: screen (SignInScreen / EmailEntryScreen / EmailCodeScreen), state (all UI-21 states), platform (iOS: Apple + Google + email; Android: Google + email), theme.
URL: `?screen=signin|email|code&state=<id>&os=ios|android&theme=dark|light`. Buttons «E-poçt ilə davam et», «Kodu göndər», Back, «E-poçtu dəyiş», «Kodu yenidən göndər» are clickable.

Google and Apple buttons appear in the app after AUTH-02 (D-89); they are designed here. Provider logos in the prototype are copies for the mock only — production uses the official assets (Apple Design Resources, Google branding bundle). The provider sheet state is a schematic of system UI.

Rejected variants B and C (and the email-field-on-first-screen proposal): `../archive/mobile-r1-signin-variants/`.

Build and check (from repo root):

```
python3 -I docs/design/prototypes/mobile-r1-signin/build.py
python3 -I docs/design/prototypes/mobile-r1-signin/check_variants.py
```

04.12.2026: 100 views (25 states × iOS / Android × light / dark), 0 console errors, 0 touch-target failures, 0 contrast failures. Screenshots: `screenshots/<screen>_<state>[_light].png` (iOS).
