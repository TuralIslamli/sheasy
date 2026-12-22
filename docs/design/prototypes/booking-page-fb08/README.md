# Booking page `sheasy.az/<slug>` — before / after (FB-08)

**Date:** 18.12.2026 · **Author:** Aleksandra · **Basis:** FB-08 (Tural tested on iPhone), UI-10 variant B (3 steps), `specs/screens/W1-booking-page.md` · **Status:** awaiting OK (Nigar → Tural) · **Code:** `apps/web/src/components/booking/*`

Open `index.html`. Two screens in the right panel: «После» (proposal, 9 states) and «До» (as in code now, 3 states). Light is default (web), dark via the switch. In «После» tap days and times.

Colours stay as they are (tokens only). Changes:

1. **Main button always at hand.** Steps 2 and 3 get a sticky bar above the browser chrome: choice summary («Cümə, 18 dekabr · 14:30 · 60 ₼») + 56 px button. Disabled says what is missing («Yuxarıdan uyğun vaxtı seçin», «Telefon nömrəsini yazın və razılığı qeyd edin»).
2. **Time tap no longer jumps to step 3.** Now a tap on a time immediately opens the form, the choice is not visible and a mis-tap costs a «Geri». After: the time is highlighted, «Davam et» goes on. +1 tap, fewer mistakes. *This is the one real fork:* if Tural prefers the current speed, keep auto-advance and use only the visual changes.
3. **Less scrolling.** Days: 60×76 ribbon with a green dot «has free time», closed day = «Bağlı» (not a struck-through number), «Bu gün / Sabah». Times: grouped Səhər / Gündüz / Axşam, each a horizontal row with snap and an edge fade → step 2 fits one iPhone screen instead of a 4-column grid that grows down.
4. **Buttons and feedback.** One pressed rule for everything tappable (scale .97 + raised background; CTA → `accent.fillPressed`), bigger service cards (76 px) with price on the right, selected time has a halo, loading = skeleton chips by group.
5. **Spacing.** Compact sticky header with a 3-segment progress bar and «Addım n / 3»; service summary as a flat chip; 10–16 px gaps instead of mixed 12/20/24.

Benchmarks: Baymard on time-booking interfaces ([baymard.com](https://baymard.com/mcommerce-usability/benchmark/mobile-page-types/time-booking-interface)); Fresha client flow service → time → review ([Fresha help](https://www.fresha.com/help-center/knowledge-base/online-presence/101646-learn-how-clients-book-appointments-online)).

Found on the way (current code, not changed here): in `BookingForm.tsx` the summary line uses `text-secondary` on `bg-surface-raised` → 4.39:1 in light theme (below AA). Fix: `text-primary` there (tokens rule for surfaceRaised).

Check: `python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/booking-page-fb08/index.html` → 24 views, 0 console errors, 0 touch-target failures; 1 contrast failure, and it is in «До» (the bug above). Build: `python3 -I docs/design/prototypes/booking-page-fb08/build.py`.

## Master address (FB-11, 22.12.2026)

Screen «Адрес мастера» (`?screen=address`), 8 states: step 1 and the confirmation, each with an address, without it, with 200 characters, and with 200 characters at 360 px. One variant (a change of existing screens). Spec: `specs/screens/W1-booking-page.md` → «Master address». The confirmation repeats `apps/web/src/components/booking/Confirmation.tsx`; only the card «Ünvan» is new. Addresses are fictional.

Screenshots of every state: `screenshots/address_<state>[_light].png`, made with `python3 -I docs/design/prototypes/_lib/check.py --states=address docs/design/prototypes/booking-page-fb08/index.html` → 16 views, 0 problems.
