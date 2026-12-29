# TECH-117 · Inactive main button, light theme

**Date:** 23.12.2026 · **Author:** Aleksandra · **Spec:** `specs/tasks/R1/TECH-117-inactive-primary-button.md` · **Status:** accepted by PO 23.12.2026; Tural sees it at acceptance.

Each picture, left to right: before (1.46:1), after (5.05:1), active button for comparison. Light theme, AZ, width 393, text ×1.

| File | Screen | What is real |
|---|---|---|
| `form.png` | Appointment form, «Saxla» | App renders of TECH-107 (`92852c3`). In «after» only the button is recoloured |
| `client-sheet.png` | Client sheet, «Saxla» | The same |
| `signin.png` | Sign-in, e-mail step, «Kodu göndər» | **Sketch drawn from the code**, all three: there was no render of this screen. Take colours from it, not spacing |

No picture here comes from the finished code. Values: `color.*.accent.fillDisabled` and `color.*.text.onAccentDisabled` in `packages/design-tokens/tokens.json`.
