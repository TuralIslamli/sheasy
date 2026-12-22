# Onboarding step 1 «İxtisasınız nədir?» — HTML prototype (FB-03)

**Date:** 18.12.2026 · **Author:** Aleksandra · **Basis:** FB-03 (Tural tested on iPhone: the step looks dull), D-91 (calm onboarding shell, 3-dot progress) · **Status:** decided 18.12.2026 — Tural chose **C**; A and B rejected · **Current screen:** `apps/mobile/lib/features/onboarding/presentation/sector_step.dart` · **Spec after choice:** `specs/screens/A-onboarding.md` §3

**Source of truth for Flutter: `variant-c.html` + `specs/screens/A-onboarding.md` §3.** `variant-a.html` and `variant-b.html` are kept for history only (rejected), do not implement them.

Open `variant-a.html`, `variant-b.html`, `variant-c.html`. Each has the variant and the current screen («Сейчас») for comparison. Tap sectors to toggle. States: nothing selected (default), 2 selected, 5 incl. «Digər», saving, no network (snackbar with «Yenidən cəhd et»). Dark is default (mobile), light via the switch.

What does not change: multi-select, the 10 sectors of OpenAPI `Sector` in the same order, saving to `PATCH profile.sectors`, «Keç», 3-dot progress, AZ labels from `intl_az.arb`.

| File | Status | Idea | Pros | Cons |
|---|---|---|---|---|
| `variant-a.html` | rejected | Big 2-column cards, each with an illustration (brand plate + line pictogram); selected card fills with the brand gradient, pictogram tilts | Most "visual"; stays in brand palette | 5 rows → scrolling; real illustrations need 10 assets × 2 themes |
| `variant-b.html` | rejected | Colour tiles, one hue per sector; on select the tile fills with its colour, icon and tick pop (350 ms), a soft circle spreads | Most lively and playful | Hues are outside the brand palette (BRAND_GUIDELINES §11) and not in tokens; 10 colours on one screen can feel noisy |
| `variant-c.html` | **chosen** | **Live preview** of the master's booking page on top: chosen sectors appear there as tags at once. Below: icon chips | Explains why the step matters; instant feedback; cheapest to build (chips + Lucide icons exist) | Less "illustrated" than A |

**Recommendation was C; chosen by Tural.** It answers "why am I doing this?" (the hint already says sectors go to the booking page) and gives immediate visible feedback — the pattern of personalization steps in Duolingo/Headspace-type onboarding. It needs no new colours and no illustration assets. If Tural wants more "picture", A's pictograms can be added to C's chips (already there) — no extra cost.

Notes for implementation (any variant):
- Pictograms: 24-grid line art, Lucide style. In Flutter all 10 sectors use `lucide_icons_flutter` icons (exact or stand-in) — mapping in `specs/screens/A-onboarding.md` §3.5. The custom glyphs here are a possible later asset task.
- Animations respect "reduce motion" (`MediaQuery.disableAnimations` / `prefers-reduced-motion`) — no pop, no ripple.
- CTA text shows the count: «Davam et · 2 seçilib»; disabled: «Ən azı birini seçin».
- AZ labels are long («Saç kəsmə / Düzəltmə»): cards and tiles allow 2 lines; chips are one line, width by content.
- There is no «Məşqçi» (trainer) sector in the API — not added (question with Tural).

Check: `python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/onboarding-sector/variant-*.html` → 36 views, 0 console errors, 0 touch-target failures, 0 contrast failures (18.12.2026). Build: `python3 -I docs/design/prototypes/onboarding-sector/build.py`. Screenshots: `screenshots/`.
