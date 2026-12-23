# M4 — New / edit appointment (SHEASY tap)

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-26 · Decisions: D-30, D-43
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=form`.** Not in Figma. UI-26 mentions `prototypes/appointment-form/`; it lives in `mobile-r1/`.

Full-height sheet over the Calendar (title «Yeni qeyd» / «Qeydi redaktə et», close ✕, footer «Saxla»).

1. **Müştəri** — search field (debounce 300 ms) with a results card: avatar sm, name, phone; last row «+ Yeni müştəri: «{query}»». Selected client = chip-like row with ✕. New client: card with name + phone (`+994`, optional) and «Mövcuddan seç».
2. **Xidmət** — chips of active services + «+ Başqa xidmət» (shows a name field). Picking a service fills duration and price (editable).
3. **Tarix / Vaxt** (two columns): selects → date picker / time wheel with a 5-min step (manual appointments, release-1 §6.10 rule 4).
4. **Müddət / Qiymət**: duration select (15–480, step 5) and money field with «₼» suffix, decimal keyboard.
5. **Qeyd** — textarea, counter «n/500».

States: empty (Saxla disabled) · client search · new client · filled · custom service · validation (client / service missing) · overlap dialog `appt_overlap_confirm` with the conflicting appointment as body + «Yenə də saxla» / «Geri» · edit (prefilled) · saving. No warning for outside hours, a break or a day off (D-43).

Updated 23.12.2026 by Sergei (TECH-69 batch 5):
- Saving and the overlap dialog are one locked state (CAND4-2, D-189): from «Saxla» until the master answers the dialog the sheet looks and works as while saving — spinner on «Saxla», fields read-only, ✕, system Back and a tap outside do nothing. After «Yenə də saxla» it stays locked until the server answers; after «Geri» it is unlocked with the input kept. If the conflicting appointment does not load, the dialog shows the time only («10:00 – 10:45»), without the client (D-197). Rules: UI-26 rule 2.
- Edit: the client can be replaced by an existing or a new one, exactly as at create (TECH-56, `specs/tasks/R1/TECH-56-edit-appointment-new-client.md`): the results card ends with «+ Yeni müştəri: «{query}»», the new-client card has name + phone and «Mövcuddan seç»; the card is read-only while the form is locked. The note `appt_edit_existing_only` (AUD-05) is removed. Builds without TECH-56 still show the note.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `appt_client_search` | Ad və ya nömrə ilə axtarın | Поиск по имени или номеру | Search by name or number |
| `appt_new_client_q` | Yeni müştəri: «{query}» | Новый клиент: «{query}» | New client: “{query}” |
| `appt_pick_existing` | Mövcuddan seç | Выбрать из списка | Pick existing |
| `appt_phone_optional` | Telefon (istəyə görə) | Телефон (необязательно) | Phone (optional) |
| `appt_duration` / `appt_price` | Müddət / Qiymət | Длительность / Цена | Duration / Price |
| `err_appt_client` | Müştəri seçin | Выберите клиента | Choose a client |
| `err_appt_service` | Xidmət seçin və ya adını yazın | Выберите услугу или введите название | Choose a service or type its name |
| `appt_notes_placeholder` | Məs.: rəng seçimi, istək | Напр.: выбор цвета, пожелание | E.g.: colour choice, request |
