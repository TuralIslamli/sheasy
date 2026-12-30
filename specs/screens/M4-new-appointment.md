# M4 — New / edit appointment (SHEASY tap)

Status: draft for approval (Nigar) · Author: Aleksandra, Sergei · 29.11.2026, date sheet and overlap dialog 23.12.2026 (TECH-77), service and client blocks 23.12.2026 (D-218), phone rule and deleted client 23.12.2026 (D-220), country code typed again, replacing paste and search hint 25.12.2026 (D-297), empty time 30.12.2026 (D-382, FB-18, not in the build `56c3944`) · Tasks: UI-26, FB-18, CLIENT-02, TECH-56, TECH-75, TECH-77, TECH-89, TECH-140, TECH-143, AUD-08 · Decisions: D-30, D-43, D-175, D-189, D-197, D-208, D-218, D-219, D-220, D-297, D-382
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=form`,** except these parts, where this file wins: the client and service blocks (D-218; Aleksandra's document and renders are in the shared project folder, `/mnt/project-files/design/batch8/`), the date sheet and the overlap dialog (D-208). Not in Figma. UI-26 mentions `prototypes/appointment-form/`; it lives in `mobile-r1/`.

Bottom sheet over the Calendar: title «Yeni qeyd» / «Qeydi redaktə et», close ✕, footer «Saxla». It is as high as its content; the highest is screen height − max(56, top inset of the screen + 44), that is 64 free above at an inset of 20 and 103 at 59 (TECH-134; read in the code of `42ab8b2`). The rest scrolls between the title and the footer, also with the keyboard. No grab bar, no drag to close; ✕, the scrim above the sheet and Back ask `unsaved_confirm` when there are changes. Free and Pro are the same (D-45). Builds without AUD-08, TECH-75 and TECH-89 still show the older look; the tasks say which rule comes with which.

Fields, top → bottom:
1. **Müştəri** — section «Client block».
2. **Xidmət** — section «Service block».
3. **Tarix / Vaxt** (two columns): selects. «Tarix» → own sheet with a month grid (section «Date sheet»), never the system date window; «Vaxt» → time wheel with a 5-min step (manual appointments, release-1 §6.10 rule 4), empty in a new appointment (section «Time»).
4. **Müddət / Qiymət**: duration select (15–480, step 5) and money field with «₼» suffix, decimal keyboard. An empty price is an error; 0 ₼ is typed (D-175).
5. **Qeyd** — textarea, counter «n/500».

No warning for outside hours, a break or a day off (D-43).

## Client block

**Search field.** Hint `appt_client_search`; it wraps up to 3 lines and the empty field grows with it, with text in it the field is one line high ([TECH-153](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-153)). Permanent screen-reader label: `appt_client`, comma, `appt_client_search`. Below it «Kontaktlardan seç» (not on web). Search starts 300 ms after the last edit.

**List card**, shown while the field has text:
1. First row, always directly under the field: Lucide `plus` and `appt_new_client_q`, `text.accent`, min height 52, a long name wraps.
2. Found clients: avatar sm, name, phone. Divider `border.default` between rows.
3. Search failed: error line and `retry` right under the first row instead of found clients (TECH-89). The text is only the cause: `err_network`, `err_rate_limited_wait`, otherwise `client_search_failed` (TECH-153). A new text after the error shows neither the line nor earlier clients until the answer (TECH-155). «Failed» is never shown as «nobody found».
4. More clients match than are shown (`totalItems` is greater than the number of client rows): after the last row the hint `appt_client_more_hint`, component `InfoLine`, like the other explanations. Not tappable, read after the rows. Not shown while the search runs, after an error, with nobody found or with an empty field ([TECH-143](../tasks/R1/TECH-143-clients-refresh-search-hint.md), rules 8–13).

**Chosen client**: row with avatar, name, phone and ✕.

**New client card**: name (2–60 characters), phone (`+994`, 9 digits, optional), then «Mövcuddan seç», which puts the name (or, without a name, the number) back into the field and searches again.
- **From the search field to the card** (a tap on the first row or «Saxla»). Text of digits, `+`, spaces, hyphens, round brackets and dots with 3 digits or more is a number, other text is a name. A full Azerbaijani number (9 digits, or `+994` / `994` / `00994` / `0` and 9 digits) or an unfinished one without a country code goes to the phone. Any other number (longer, foreign code) is never cut to fit: name and phone stay empty, `err_phone_not_az` under the phone.
- **Phone input**, the same in all four phone fields of the app (TECH-75 rules 33–42): a tenth typed digit is refused silently. Exception: the country code typed again digit by digit after «+994» (`994…`, `00994…`); the number stays unfinished from the tenth digit until it is whole, then the code is dropped. A full number that comes at once (paste, autofill) replaces the whole field, the cursor goes to the end and `err_phone_not_az` disappears. Any other paste, autofill or contact number that does not fit leaves the field as it was and shows `err_phone_not_az` in the usual error look until the next edit of the number. It does not block «Saxla».
- **Look and the line under the phone** (TECH-107), the same in all four fields: «+994», divider, number on one baseline; when the widest full number does not fit, «+994» goes to its own line above the field. One line under the field, the first that fits: error → unfinished number after blur or «Saxla»: `err_phone_incomplete` → `phone_starts_994_hint` → unfinished number: `phone_format_hint` → nothing. An unfinished number brought from the search shows `phone_format_hint`.
- Phone taken: 300 ms after the ninth digit the app looks the number up; only an exact match counts. Field in the error state (border `status.error` 2, icon and `labelSm`), text `err_client_phone_exists_name`. Under it the button `appt_use_client`: Lucide `user-check` 20, `labelLg`, `text.accent`, min height 44. It replaces the card with that client's row and closes the keyboard; the typed name is dropped, the client's own name stays.
- The error disappears as soon as the number changes. Fewer than 9 digits, a free number or a failed check show nothing.
- Check line `appt_new_client_check`: Lucide `info` 16 `text.accent`, text `labelSm` `text.primary`, `space.1` above. Only after the card opened by itself; gone after an edit of name or phone, or when a field has an error.

**«Saxla» without a chosen client**

| In the field | Result |
|---|---|
| Empty | `err_appt_client` |
| Text, search finished, nobody found | the new client card opens with that name or number and the check line; nothing is saved; the second «Saxla» saves |
| Text, clients found | not saved, list open, `err_appt_client_pick` under it |
| Text, search running or failed | as «clients found» |

- «Saxla» with a taken number does not save, it scrolls to the error. During the check the button shows a spinner and the form is locked.
- If the server still puts the appointment on a client with another name, the Calendar shows `appt_saved_to_client` after the form closes.
- Editing works the same.

**Deleted client (CLIENT-02)**
- An appointment whose client was deleted opens with an empty, optional client field. Left empty, it is saved without a client and is not an unsaved change. Text in the field without a choice follows the table above.
- The chosen client was deleted meanwhile (`404 CLIENT_NOT_FOUND`): the block starts anew — no choice, empty search field, no found clients — with `err_client_gone` under it. The other fields keep their values.
- In the overlap dialog an appointment without a client shows `client_deleted` instead of the name.

## Service block

Chips of active services, then «Başqa xidmət», always last. Order as in the services list.
- Width = text + padding, chips flow and wrap; min 44 × 44; padding 16 / 8; gaps 8; radius `radius.xl` (20). A long name wraps inside the chip, never «…».
- Service: `bg.surfaceRaised`, border `border.strong`, `labelLg` `text.primary`. Chosen: `accent.fill`, `text.onAccent`.
- «Başqa xidmət»: no fill, border `border.strong`, Lucide `plus` 16 and text `text.accent`, gap 6; chosen looks like a chosen service. The plus is an icon and is not read aloud. It opens the name field.
- Picking a service fills duration and price; both stay editable.
- No services: only «Başqa xidmət». Loading: spinner 20 before it. Failed: error line (`err_network`, `err_rate_limited_wait`, otherwise `services_load_failed`; TECH-153) and `retry` above it; «Başqa xidmət» still works (TECH-89).

## Time

FB-18, D-382; criteria: [FB-18](../tasks/R1/FB-18-21-tural-remarks-30-12.md#fb-18).
- **New appointment:** no time is chosen. The field has its usual border and caption; in place of the value `appt_time_empty` in `text.secondary`, the colour of the hints in the other empty fields. The height is the same as with a time.
- **A tap** opens the wheel under the row. The value it opens on is chosen at once: the wheel has no empty position, and a chosen time cannot be emptied again.
- **The wheel opens on:** the chosen time; without one, on today (Baku) the next 5 minutes from the moment of the tap (14:02 → 14:05, 14:05 → 14:05, after 23:55 → 23:55), on any other day 10:00, the start of the standard working day. ⚠️ Assumption (needs confirmation): 10:00.
- A change of the date keeps a chosen time and does not choose one.
- **«Saxla» without a time** sends nothing: `err_appt_time` stands under the date and time row, in the look of `err_appt_date_range`, without an error border. One line at a time: the date error first. It disappears when the wheel is opened.
- A chosen time alone is not an unsaved change.
- **Edit:** the time of the appointment is in the field.
- Screen reader: a button, «Vaxt, Seçin» or «Vaxt 14:05».

## Form states

Empty («Saxla» disabled; a tap on it shows `err_appt_client`, `err_appt_service`, `err_appt_time` and `err_price_required` and scrolls to the client, the keyboard stays closed — TECH-107) · client search · client search with more matches than shown · search failed · new client · new client opened by «Saxla» · phone taken · phone refused · client deleted meanwhile · edit without a client · filled · custom service · services loading / failed · validation · date sheet · overlap dialog · edit (prefilled) · saving.

- **Unsaved input.** Text in the client field counts: «Saxla» is active and closing asks «Dəyişikliklər saxlanılmasın?».
- **Validation.** All errors show at once; the form scrolls to the first one (client, service, date and time, price). The keyboard does not open by itself.
- **Saving** and the overlap dialog are one locked state (D-189): from «Saxla» until the master answers the dialog there is a spinner on «Saxla», fields are read-only, ✕, system Back and a tap outside do nothing. After «Yenə də saxla» it stays locked until the server answers; after «Geri» it is unlocked with the input kept. If the conflicting appointment does not load, the dialog shows the time only («10:00 – 10:45»), without the client (D-197).
- **Edit** (TECH-56): the client can be replaced by an existing or a new one, exactly as at create.
- **Accessibility.** Errors and the check line are live regions, announced once. When the card opens by itself, screen-reader focus goes to the name; after `appt_use_client`, to the client row, and the button reads «Bu müştərini seç: {name}».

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

## Observed and assumed (client and service blocks, 23.12.2026)

- **Observed, Aleksandra's test renders of a draft:** chip layout, the first row, the card opened by «Saxla», the taken phone; 393 and 320, text ×1 and ×2, AZ and RU, both themes.
- **Described only, no render:** scrolling to an error, the spinner during the check, the message in the Calendar, failed search and failed services.
- **Not checked:** a real phone, VoiceOver and TalkBack, the open keyboard; the AZ texts were not proofread by a native speaker.

## Texts

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `appt_date` (in the app) | Tarix | Дата | Date |
| `cal_weekday_short` (in the app) | Be, Ça, Çə, Ca, Cü, Şə, Ba | Пн, Вт, Ср, Чт, Пт, Сб, Вс | Mon, Tue, Wed, Thu, Fri, Sat, Sun |
| `a11y_prev_month` / `a11y_next_month` (in the app) | Əvvəlki ay / Növbəti ay | Предыдущий месяц / Следующий месяц | Previous month / Next month |
| `appt_time` (in the app) | Vaxt | Время | Time |
| `appt_time_empty` (new, FB-18) | Seçin | Выберите | Choose |
| `err_appt_time` (new, FB-18) | Vaxtı seçin | Выберите время | Choose a time |
| `appt_overlap_confirm` (in the app) | Bu vaxtda artıq qeyd var. Yenə də saxlansın? | На это время уже есть запись. Всё равно сохранить? | There is already an appointment at this time. Save anyway? |
| `appt_save_anyway` (in the app) | Yenə də saxla | Всё равно сохранить | Save anyway |
| `appt_client` (in the app) | Müştəri | Клиент | Client |
| `appt_client_search` (text changed, TECH-75) | Ad və ya nömrə yazın | Введите имя или номер | Type a name or number |
| `appt_new_client_q` | Yeni müştəri: «{query}» | Новый клиент: «{query}» | New client: “{query}” |
| `appt_client_more_hint` (new, TECH-143; AZ to be proofread) | İlk {count} müştəri göstərilir. Adı və ya nömrəni dəqiqləşdirin | Показаны первые {count}. Уточните имя или номер | Showing the first {count}. Refine the name or number |
| `appt_pick_existing` | Mövcuddan seç | Выбрать из списка | Pick existing |
| `appt_phone_optional` | Telefon (istəyə görə) | Телефон (необязательно) | Phone (optional) |
| `appt_duration` / `appt_price` | Müddət / Qiymət | Длительность / Цена | Duration / Price |
| `err_appt_client` | Müştəri seçin | Выберите клиента | Choose a client |
| `err_appt_client_pick` (new, TECH-75) | Siyahıdan müştəri seçin və ya «Yeni müştəri» sətrinə basın | Выберите клиента из списка или нажмите строку «Новый клиент» | Choose a client from the list or tap “New client” |
| `appt_new_client_check` (new, TECH-75) | Yeni müştəri kimi əlavə olunacaq. Yoxlayın və yenidən «Saxla» düyməsinə basın | Будет добавлен как новый клиент. Проверьте и нажмите «Сохранить» ещё раз | Will be added as a new client. Check the details and tap “Save” again |
| `err_client_phone_exists_name` (new, TECH-75) | Bu nömrə ilə başqa müştəri var: {name} | Клиент с этим номером уже есть: {name} | Another client has this number: {name} |
| `err_phone_not_az` (new, TECH-75; AZ to be proofread) | Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm | Нужен номер Азербайджана: +994 и 9 цифр | Azerbaijani number needed: +994 and 9 digits |
| `err_client_gone` (in the app) | Bu müştəri silinib. Başqasını seçin | Этот клиент удалён. Выберите другого | This client was deleted. Choose another one |
| `client_deleted` (CLIENT-02) | Silinmiş müştəri | Удалённый клиент | Deleted client |
| `appt_use_client` (new, TECH-75) | Bu müştərini seç | Выбрать этого клиента | Choose this client |
| `appt_saved_to_client` (new, TECH-75) | Qeyd mövcud müştəriyə yazıldı: {name} | Запись сохранена на существующего клиента: {name} | Saved to an existing client: {name} |
| `appt_other_service` (in the app) | Başqa xidmət | Другая услуга | Other service |
| `retry` (in the app) | Yenidən cəhd et | Повторить | Try again |
| `err_appt_service` | Xidmət seçin və ya adını yazın | Выберите услугу или введите название | Choose a service or type its name |
| `appt_notes_placeholder` | Məs.: rəng seçimi, istək | Напр.: выбор цвета, пожелание | E.g.: colour choice, request |
