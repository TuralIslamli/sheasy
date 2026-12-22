# _lib — shared code for the R1 prototypes

Used by `schedule/`, `booking-page/`, `mobile-r1/`, `onboarding-sector/` (FB-03), `booking-page-fb08/` (FB-08). Same idea as `analytics/build.py`: every colour, size, radius and font comes from `packages/design-tokens/tokens.json` as CSS variables. Prototypes cannot drift from the tokens.

| File | Purpose |
|---|---|
| `tokens.py` | tokens.json → CSS variables + `.t-*` type classes; `build_page()` writes a self-contained HTML |
| `base.css` | Components: device frame, app bar, cards/lists, buttons, fields, switch, chips, segmented, pills, banners, sheet/dialog/toast, skeleton, bottom nav R1 + SHEASY, auth header, strength bar, time wheel, month grid |
| `base.js` | Lucide icons (ISC), AZ formatters (`30 ₼`, `1 saat 30 dəq`), router `?screen=&state=&theme=`, demo panel (screen / state / theme + AZ/RU/EN table) |
| `check.py` | Headless Chromium check of every screen × state × theme: console errors, touch targets ≥ 44, WCAG AA text contrast; writes default-state screenshots, or every state of chosen screens with `--states=<screen>[,<screen>]` |

Rebuild everything and check (from repo root):

```
for p in schedule booking-page mobile-r1; do python3 -I docs/design/prototypes/$p/build.py; done
python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/schedule/variant-*.html docs/design/prototypes/booking-page/variant-*.html docs/design/prototypes/mobile-r1/index.html
```

Result on 29.11.2026: 364 views, 0 console errors, 0 touch-target failures, 0 contrast failures. Contrast is measured against the effective background colour; gradients against their lightest stop `#3B82F6`. Disabled text is skipped (WCAG 1.4.3 exception).
