# «İş qrafiki» — HTML prototype (UI-24, UI-31)

**Date:** 29.11.2026 · **Author:** Aleksandra · **Basis:** D-43, D-49, D-19, D-26 · **Status:** B chosen (D-50); FB-04 parts added 18.12.2026, awaiting Nigar's approval · **Spec:** `specs/screens/M-schedule.md`

Open `variant-a.html` or `variant-b.html` in a browser; no network needed. The right panel switches screen, state, dark/light theme and shows the AZ/RU/EN text table. URL: `?screen=schedule|day|common|editor|dayoff|conflicts|calendar&state=…&theme=light`.

**FB-04 (variant B only, 18.12.2026):** row «Ümumi fasilə» under the week (`screen=schedule`, states `data`, `nobreak`, `nodays`); sheet «Ümumi fasilə» (`screen=common`: `edit`, `new`, `picker`, `notfit`, `order`, `nodays`, `saving`, `error`); block «Digər günlərə də tətbiq et» in the day sheet (`screen=day&state=copy`). The common break value and the not-fit days are computed in `screens.js` by FB-04 rules 2 and 8, so mock states match the spec. Spec: `specs/screens/M-schedule.md`.

| File | Idea | Pros | Cons |
|---|---|---|---|
| `variant-a.html` | Days expanded inline (as UI-24 is written): switch, hours button, breaks, «+ Fasilə əlavə et» per day; one «Saxla» at the bottom | Everything editable without opening anything | ≈ 1 100 px for the week, days off off-screen; screen-level dirty state + unsaved dialog |
| `variant-b.html` | **Compact week list (7 rows) + day editor sheet**; «Saxla» in the sheet sends all 7 days | Whole schedule and days off on the first screen; focused validation; conflicts right after the change | One extra tap per day; UI-24 needs a small change (summary row + `DayEditorSheet`) |

**Recommendation: B.**

Same in both: days-off editor (full-height sheet, month range picker, ongoing range with locked start, overlap / >1 year errors, delete confirm), conflicts sheet (3 items, after-cancel, 120 = 100 + «və daha 20 qeyd»), calendar day-off marks (week + month, hatched cells, «İstirahət» pill in the day header).

Mock data: today = 29.11.2026; Be–Cü 10:00–19:00 with a 13:00–14:00 break (Cü has 2 breaks), Şə 10:00–16:00, Ba off; days off «28 noyabr – 1 dekabr · Ailə tədbiri» (ongoing), «15 dekabr», «20 dekabr – 5 yanvar · Məzuniyyət».

Build: `python3 -I docs/design/prototypes/schedule/build.py` (sources: `screens.js` + `../_lib/`). Check: see `../_lib/README.md`. Screenshots: `screenshots/` (`a_*` / `b_*`, dark and `_light`).
