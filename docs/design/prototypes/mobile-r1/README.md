# Mobile R1 — HTML prototype (UI-21 … UI-30)

**Date:** 29.11.2026, updated 22.12.2026 (FB-11 address in `profile`, FB-12 common break in `onbhours`) · **Author:** Aleksandra · **Basis:** D-19, D-20, D-22, D-25, D-26, D-27, D-41, D-44…D-48 · **Status:** awaiting approval (Nigar)

Open `index.html`. One variant per screen: these are additions to the existing flow (D-19). Dark is the main theme, light via the switch. `?screen=<id>&state=<id>&theme=light`. Bottom nav and many buttons are clickable.

| Screen id | Task | Spec |
|---|---|---|
| `password`, `forgot`, `login` | UI-21 | `specs/screens/A2-password-and-reset.md` |
| `sector`, `onbname`, `onbhours`, `welcome` | UI-22 (D-91: calm A2-sign-in shell, 3-dot progress, phone on the name step), FB-12 (common break in `onbhours`) | `specs/screens/A-onboarding.md` |
| `home` | UI-25 (Home R1, D-41) | `specs/screens/M1-home-r1.md` |
| `appt` | UI-25 (detail) | `specs/screens/M-appointment-detail.md` |
| `form` | UI-26 | `specs/screens/M4-new-appointment.md` |
| `services` | UI-23 | `specs/screens/M11-services.md` |
| `clients`, `client` | UI-27 | `specs/screens/M9-clients.md` |
| `online` (incl. `preprompt`), `home&state=push` | UI-28, UI-29 | `specs/screens/M-online-booking.md` |
| `settings`, `profile` (address: FB-11), `delete` | UI-30, FB-11 | `specs/screens/M11-settings.md` |

«İş qrafiki» (UI-24, UI-31) is a separate prototype: `../schedule/`.

Paths: UI-22…UI-30 name separate folders (`onboarding/`, `services/`, `appointment-detail/`, `appointment-form/`, `clients/`, `online-booking/`, `settings/`). By Nigar's request they are all in this one folder; task files need a path update.

Build: `python3 -I docs/design/prototypes/mobile-r1/build.py`. Screenshots: `screenshots/<screen>.png` (dark) and `<screen>_light.png` — default state of each screen; `onbhours_<state>[_light].png` and `profile_<state>[_light].png` — every state (FB-11, FB-12), made with `python3 -I docs/design/prototypes/_lib/check.py --states=onbhours,profile docs/design/prototypes/mobile-r1/index.html`. `small.css` holds only the 360 px demo frames. `profile_addr_360_row` is a rejected layout, kept for comparison.

Check 22.12.2026: 238 views, 0 console errors, 0 touch-target failures, 0 contrast failures.
