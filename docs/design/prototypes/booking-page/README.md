# Booking page `sheasy.az/<slug>` — HTML prototype (UI-10)

**Date:** 29.11.2026 · **Author:** Aleksandra · **Basis:** D-31, D-33, D-34, D-43, D-44, D-47, D-48 · **Status:** awaiting choice A / B (Nigar → Tural) · **Spec:** `specs/screens/W1-booking-page.md`

Open `variant-a.html` / `variant-b.html`. 18 states in the right panel (default: light, as UI-10 says; dark via the switch). URL: `?state=services|time|slotsloading|dayempty|horizon|tz|slottaken|formempty|invalid|form|submitting|captcha|captchafail|limit|network|confirmed|unavailable|notfound&theme=dark`. Tapping a service, a time or the CTA moves through the flow.

| File | Idea | Pros | Cons |
|---|---|---|---|
| `variant-a.html` | One page: sections 1–3 open in turn, done sections collapse with «Dəyiş», sticky summary + CTA | Everything visible | Long page, keyboard vs sticky bar, scroll jumps |
| `variant-b.html` | **3 short steps with auto-advance** (no «Next» buttons), «n/3», back = previous step | One decision per screen, big targets, easy recovery from «slot taken» | One more transition |

**Recommendation: B.** Both reach the happy path in 6 taps/inputs (UI-10 AC ≤ 6). Benchmark: Fresha's client booking is sequential — service → time → review → confirm ([Fresha help](https://www.fresha.com/help-center/knowledge-base/online-presence/101646-learn-how-clients-book-appointments-online)).

Covered: master not found (404), not accepting bookings, no slots for a day, no slots in 30 days (no reason shown), slot just taken (toast + refreshed grid), one generic limit message, Turnstile slot (dashed 300×65 placeholder, only when `captchaRequired=true`), Turnstile failed, network/5xx with retry, Baku-time label, consent with EU storage, confirmation with the master's phone and no cancel/reschedule control.

Mock: master «Aynur Məmmədova», slug `aynur-nails`, phone +994 50 000-00-07, today = Sun 29.11.2026 (Sundays disabled).

Build: `python3 -I docs/design/prototypes/booking-page/build.py`. Screenshots: `screenshots/` (`*_page.png` dark, `*_page_light.png` default, plus `time`, `form`, `confirmed`, `horizon`, `notfound`).

## Правки 30.12.2026: `fixes-30-12/`

FB-20 (политика поверх страницы), FB-21 (строка согласия), TECH-188 (узкое окно), TECH-189 (вид полей). Один вариант вида, автор Aleksandra, 30.12.2026; ждёт PO. Спецификация — `specs/screens/W1-booking-page.md`; при расхождении верна она.

Откройте `fixes-30-12/index.html`, сеть не нужна: сверху экран, окно (197, 262, 320, 375, 393, 430, компьютер), размер текста, язык, тема, имя мастера. Страница в рамке живая.

- `page.css` повторяет значения классов из `apps/web/src/components/booking/*` на `56c3944`; `NEW` в комментарии — то, что решает этот прототип. `policy.js` — снимок текста политики без пометок черновика (FB-21, правила 10 и 11).
- `python3 -I docs/design/prototypes/booking-page/fixes-30-12/build.py` собирает `index.html`; `NODE_PATH=$(npm root -g) node docs/design/prototypes/booking-page/fixes-30-12/shots.js` проверяет 2340 видов и снимает `screenshots/fixes-30-12/`.
- Упрощено: лента дней, карточка мастера, карточки услуг. Запись истории («назад» браузера) в прототипе не сделана.
