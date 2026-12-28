# Booking page at 320–440 px with large text (TECH-142, item 6)

**Date:** 28.12.2026 · **Author:** Aleksandra · **Status:** accepted by Nigar with three corrections, included here · **Spec:** `specs/tasks/R1/TECH-142-booking-page-leftovers.md`, «Решает Aleksandra»; `specs/screens/W1-booking-page.md`

Open `index.html` with a window 320–440 px wide. The yellow line on top (not part of the design) switches step, language, text size and «variant / current». Markup and classes are those of `apps/web/src/components/booking/*`; every difference is written as `n(new, old)`. Data are fictional.

- `build.sh` rebuilds `tailwind.css` with the config of `apps/web`. Run it after a change of classes.
- `node shots.js <folder>` checks 6 widths × 3 languages × 100 / 200 % × 8 views, by `text-size-adjust` and by doubling the font size (576 views), then writes the pictures. `node shots.js ""` only checks; `node shots.js "" was` checks the current look.

Step 1 was added after the look at the built page (`30b7264`); its «current» is that build. `&name=` sets the master name, `&err=1` shows the load error on step 2.

Not here: «not accepting bookings», 404, banners of step 3, the captcha.
