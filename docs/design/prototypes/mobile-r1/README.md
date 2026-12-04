# Mobile R1 — HTML prototype (UI-21 … UI-30)

**Date:** 29.11.2026 · **Author:** Aleksandra · **Basis:** D-19, D-20, D-22, D-25, D-26, D-27, D-41, D-44…D-48 · **Status:** awaiting approval (Nigar)

Open `index.html`. One variant per screen: these are additions to the existing flow (D-19). Dark is the main theme, light via the switch. `?screen=<id>&state=<id>&theme=light`. Bottom nav and many buttons are clickable.

| Screen id | Task | Spec |
|---|---|---|
| `password`, `forgot`, `login` | UI-21 | `specs/screens/A2-password-and-reset.md` |
| `sector`, `onbname`, `onbhours`, `welcome` | UI-22 (D-91: calm A2-sign-in shell, 3-dot progress, phone on the name step) | `specs/screens/A-onboarding.md` |
| `home` | UI-25 (Home R1, D-41) | `specs/screens/M1-home-r1.md` |
| `appt` | UI-25 (detail) | `specs/screens/M-appointment-detail.md` |
| `form` | UI-26 | `specs/screens/M4-new-appointment.md` |
| `services` | UI-23 | `specs/screens/M11-services.md` |
| `clients`, `client` | UI-27 | `specs/screens/M9-clients.md` |
| `online` (incl. `preprompt`), `home&state=push` | UI-28, UI-29 | `specs/screens/M-online-booking.md` |
| `settings`, `profile`, `delete` | UI-30 | `specs/screens/M11-settings.md` |

«İş qrafiki» (UI-24, UI-31) is a separate prototype: `../schedule/`.

Paths: UI-22…UI-30 name separate folders (`onboarding/`, `services/`, `appointment-detail/`, `appointment-form/`, `clients/`, `online-booking/`, `settings/`). By Nigar's request they are all in this one folder; task files need a path update.

Build: `python3 -I docs/design/prototypes/mobile-r1/build.py`. Screenshots: `screenshots/<screen>.png` (dark) and `<screen>_light.png` — default state of each screen.
