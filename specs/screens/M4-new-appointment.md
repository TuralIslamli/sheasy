# M4 — New / edit appointment (SHEASY tap)

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, date sheet and overlap dialog rewritten 23.12.2026 (TECH-77) · Tasks: UI-26, TECH-77 · Decisions: D-30, D-43, D-189, D-197, D-208
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=form`.** Not in Figma. For the date sheet and the overlap dialog the source is this file and `specs/tasks/R1/TECH-77-visual-consistency.md` items 1 and 4 (D-208). UI-26 mentions `prototypes/appointment-form/`; it lives in `mobile-r1/`.

Full-height sheet over the Calendar (title «Yeni qeyd» / «Qeydi redaktə et», close ✕, footer «Saxla»).

1. **Müştəri** — search field (debounce 300 ms) with a results card: avatar sm, name, phone; last row «+ Yeni müştəri: «{query}»». Selected client = chip-like row with ✕. New client: card with name + phone (`+994`, optional) and «Mövcuddan seç».
2. **Xidmət** — chips of active services + «+ Başqa xidmət» (shows a name field). Picking a service fills duration and price (editable).
3. **Tarix / Vaxt** (two columns): selects. «Tarix» → own sheet with a month grid (section «Date sheet»), never the system date window; «Vaxt» → time wheel with a 5-min step (manual appointments, release-1 §6.10 rule 4).
4. **Müddət / Qiymət**: duration select (15–480, step 5) and money field with «₼» suffix, decimal keyboard.
5. **Qeyd** — textarea, counter «n/500».

States: empty (Saxla disabled) · client search · new client · filled · custom service · validation (client / service missing) · date sheet · overlap dialog (section «Overlap dialog») · edit (prefilled) · saving. No warning for outside hours, a break or a day off (D-43).

Updated 23.12.2026 by Sergei (TECH-69 batch 5):
- Saving and the overlap dialog are one locked state (CAND4-2, D-189): from «Saxla» until the master answers the dialog the sheet looks and works as while saving — spinner on «Saxla», fields read-only, ✕, system Back and a tap outside do nothing. After «Yenə də saxla» it stays locked until the server answers; after «Geri» it is unlocked with the input kept. If the conflicting appointment does not load, the dialog shows the time only («10:00 – 10:45»), without the client (D-197). Rules: UI-26 rule 2.
- Edit: the client can be replaced by an existing or a new one, exactly as at create (TECH-56, `specs/tasks/R1/TECH-56-edit-appointment-new-client.md`): the results card ends with «+ Yeni müştəri: «{query}»», the new-client card has name + phone and «Mövcuddan seç»; the card is read-only while the form is locked. The note `appt_edit_existing_only` (AUD-05) is removed. Builds without TECH-56 still show the note.

## Date sheet «Tarix»

Code: `_pickDate` in `apps/mobile/lib/features/appointment_form/presentation/appointment_form_sheet.dart`; the grid is `DateRangePicker` from the day-off sheet, with one day as start and end.

**Why not the system window:** in Azerbaijani Flutter's window heads the columns with the digits 1–7, which read as dates, and its colours are not from our tokens.

Layout, top → bottom:
1. Bottom sheet over the form: `bg.surface`, top corners 24, as high as its content, below the status bar and above the home indicator.
2. Header: `appt_date` (`titleLg`, `text.primary`) and ✕ on the right.
3. Month row: ‹ · month and year (`labelLg`, centred) · ›. An arrow is disabled when there is no allowed day in that direction.
4. Weekdays from `cal_weekday_short`, Monday first, `labelSm`, `text.secondary` (4.83:1 light, 6.82:1 dark).
5. Day grid: row 44 high, circle 40, number `labelLg`. No button at the bottom.

| Day | Look |
|---|---|
| Chosen | circle `accent.fill`, number `text.onAccent` (6.18:1), both themes |
| Today, not chosen | ring 1.5 pt `text.accent` (6.18:1 light, 6.73:1 dark), number `text.primary` |
| Today, chosen | as Chosen, no ring |
| Other | `text.primary` |
| Out of range | `text.tertiary`, cannot be tapped |

Saturday and Sunday look like the other days here: the red weekend belongs to the Calendar tab.

Behaviour:
- Opens on the month of the chosen day. «Today» is the date in Baku.
- Allowed: today − 364 … today + 364 days, both ends included (the API takes ± 365 days).
- A tap on a day chooses it and closes the sheet. ✕, system Back and a tap outside close it and keep the old date. The rest of the form is not touched.
- While the form saves or waits for the overlap answer, «Tarix» does not open the sheet.
- No typing of a date and no jump to a year: a far month is reached with the arrows.

Accessibility: each day is a button with day and month as its label and the selected / disabled state; arrows are `a11y_prev_month` / `a11y_next_month`. Large text: day numbers grow, weekday letters grow only up to their cell and are never cut; if the sheet is higher than the screen, the grid scrolls and the header stays. A cell is 44 high; its width is a seventh of the screen without the side margins: 50 at 393, 40 at 320.

## Overlap dialog

The common question dialog: title `appt_overlap_confirm` (`titleSm`, centred), body with the conflicting appointment — time · client · service (`bodySm`, `text.secondary`, wraps). Main button «Yenə də saxla» in `accent.fill` with white text (6.18:1), because saving over another appointment is allowed and destroys nothing. `space.2` under it a grey «Geri» of the same size (`bg.surfaceRaised`, `text.primary`). Both at least 56 high, full width. A tap outside and system Back act as «Geri».

## Observed and assumed (date sheet and overlap dialog, 23.12.2026)

- **Observed, Flutter render (Inter, not a device), build `5395df7`:** the date sheet in AZ and RU, both themes, 393 × 852 and 320 × 568, text scale 1.0 and 2.0; the overlap dialog in AZ and RU, both themes, 393 and 320. Nothing is cut.
- **Observed in widget tests of the build:** EN weekdays, first and last allowed day, every way of closing, the lock while saving.
- **Not in this build yet:** the ring of today is `border.strong` there (1.47:1 / 1.72:1); `text.accent` comes with TECH-77 item 10.
- **Assumed:** a far date is rare in a manual appointment, so arrows are enough; not measured with masters.
- **Not checked:** a real iPhone or Android phone, VoiceOver and TalkBack.

## Texts

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `appt_date` (in the app) | Tarix | Дата | Date |
| `cal_weekday_short` (in the app) | Be, Ça, Çə, Ca, Cü, Şə, Ba | Пн, Вт, Ср, Чт, Пт, Сб, Вс | Mon, Tue, Wed, Thu, Fri, Sat, Sun |
| `a11y_prev_month` / `a11y_next_month` (in the app) | Əvvəlki ay / Növbəti ay | Предыдущий месяц / Следующий месяц | Previous month / Next month |
| `appt_overlap_confirm` (in the app) | Bu vaxtda artıq qeyd var. Yenə də saxlansın? | На это время уже есть запись. Всё равно сохранить? | There is already an appointment at this time. Save anyway? |
| `appt_save_anyway` (in the app) | Yenə də saxla | Всё равно сохранить | Save anyway |
| `appt_client_search` | Ad və ya nömrə ilə axtarın | Поиск по имени или номеру | Search by name or number |
| `appt_new_client_q` | Yeni müştəri: «{query}» | Новый клиент: «{query}» | New client: “{query}” |
| `appt_pick_existing` | Mövcuddan seç | Выбрать из списка | Pick existing |
| `appt_phone_optional` | Telefon (istəyə görə) | Телефон (необязательно) | Phone (optional) |
| `appt_duration` / `appt_price` | Müddət / Qiymət | Длительность / Цена | Duration / Price |
| `err_appt_client` | Müştəri seçin | Выберите клиента | Choose a client |
| `err_appt_service` | Xidmət seçin və ya adını yazın | Выберите услугу или введите название | Choose a service or type its name |
| `appt_notes_placeholder` | Məs.: rəng seçimi, istək | Напр.: выбор цвета, пожелание | E.g.: colour choice, request |
