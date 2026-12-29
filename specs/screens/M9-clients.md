# M9 / M10 — Clients tab: list, search, client card

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, phone check, failed page and deletion 23.12.2026, phone input, list refresh and the message about a deleted client 25.12.2026 (Sergei) · Tasks: UI-27, CLIENT-02, TECH-75, TECH-89, TECH-96, TECH-130, TECH-140, TECH-143, TECH-150 · Decisions: D-30, D-41, D-45, D-213, D-218, D-219, D-220, D-297, D-300, D-301
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=clients|client`.** Not in Figma. UI-27 mentions `prototypes/clients/`; it lives in `mobile-r1/`.

## List (4th bottom-nav tab «Müştərilər»)

Title «Müştərilər» (`titleXl`), search field (search icon; with a query → clear ✕ 44). List card rows: initials avatar 48, name, phone (or «Nömrə yoxdur»), «{n} vizit · son: 26 noyabr» (or «Hələ vizit yoxdur»), chevron. The name wraps by words, never «…»; with text larger than ×1.3 there is no chevron and no gap before it. The initials grow up to ×1.3 only. The search hint wraps up to 3 lines and the empty field grows with it; with text in it the field is one line high ([TECH-153](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-153)). Infinite scroll, 20 per page (skeleton row at the end while loading).
States: list · search «ley» · no results («Heç nə tapılmadı») · empty (no search field, text `clients_empty`) · loading · error (only when there is nothing to show: the first load or a new search failed) · **reload failed**: what is shown stays, one `StaleNotice` (`home_data_stale`, `cal_retry`) between the search field and the list; while the retry runs the notice stays and its button is inactive; if not all clients are loaded, the error line with `retry` also stands at the end of the list (TECH-143 rules 14–19) · next page failed: error line and `retry` at the end of the list, loaded clients stay (TECH-89).
Text next to a retry button names only the cause: `err_network`, `err_rate_limited_wait`, otherwise `cal_error_title` on the error state and `clients_more_failed` at the end of the list (TECH-153, [TECH-163](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-163)).
While a new search runs, the rows or the empty state shown before stay. After the error state the loading skeleton is shown instead, never the rows of an earlier search, until a good answer ([TECH-155](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-155)). «Empty» and the hidden search field belong only to the answer to an empty search, never to the text in the field ([TECH-150](../tasks/R1/TECH-150-clients-search-clear.md)).
A deleted client leaves the list at once, before the reload answers; the search text stays.
**Refresh** ([TECH-143](../tasks/R1/TECH-143-clients-refresh-search-hint.md)): pull down re-reads the first page as opening the tab does, also on a short or empty list, in a search and on the error state. On return to the app with this tab selected and only the first page loaded, that page is re-read once and silently: rows and scroll stay, a failure shows nothing. With the notice on the screen the return re-reads the first page too, and a failure keeps the notice.

## Client card

App bar: back + edit icon (44). Centre: avatar lg, name `titleXl`, phone, «Zəng et» (`btn sm`, `tel:`) or «+ Nömrə əlavə et» when there is no phone. Three stat tiles: Vizit · Ümumi məbləğ · Növbəti qeyd. «Şərh» card (`client_notes`, D-179) + «Redaktə et». «Tarixçə»: rows date/time, service · price, status pill; tap → appointment detail. Edit sheet: Ad, Telefon (+994, optional), Şərh (`client_notes`, counter /1000); the phone error is described below.

**Delete (CLIENT-02, D-213).** Last element of the scroll, after «Tarixçə» (or after the notes when there is no history): text button `client_delete`, Lucide `trash-2` 20, `status.error`, left aligned, min height 44, `space.5` above. Not shown while the card loads or failed.
- Tap → question dialog: `client_delete_confirm`, `client_delete_body`, red «Sil», grey «Geri» under it. While deleting: spinner on «Sil», the dialog cannot be closed.
- Deleted (also when the client was already gone) → dialog and card close, the list is shown without the client.
- Upcoming appointment → `err_client_has_appointments` in the dialog, the card and the history under it reload. No network, limit or other failure → its text in the dialog, «Sil» works again.
- The client's appointments stay everywhere with `client_deleted` instead of the name.
- The client turned out to be deleted elsewhere → the card closes with `client_already_deleted` (TECH-96). The message is shown only in the session the card was opened in: after a sign-out or a sign-in of another account there is none (TECH-96 rule 9).

**Phone input.** The common phone rule of the app (TECH-75 rules 33–42): a full number that comes at once (paste, autofill) replaces the whole field and takes `err_phone_not_az` off; any other paste or autofill that does not fit leaves the number as it was and shows `err_phone_not_az` until the next edit; the country code typed again digit by digit (`994…`, `00994…`) is dropped when the number is whole, until then the number is unfinished; «Saxla» is not blocked by it. TECH-107: the field looks as in the onboarding («+994», divider, number; «+994» on its own line above when the number does not fit); one line under it: error → `err_phone_incomplete` after blur or a tap on the disabled «Saxla» → `phone_starts_994_hint` → `phone_format_hint` → `client_phone_help`. A tap on the disabled «Saxla» moves the cursor to the first field in the way and shows the reason.

**Taken phone in the edit sheet (TECH-75, D-218).** 300 ms after the ninth digit of a changed number the app looks it up; only an exact match counts and the client being edited is left out.
- Taken → field in the error state with `err_client_phone_exists_name`; «Saxla» is disabled. There is no «choose» button here: clients cannot be merged. The error disappears as soon as the number changes.
- «Saxla» during the check → spinner on the button, the sheet is locked until the check ends.
- The check failed → nothing is shown and saving is allowed; if the server answers `409 CLIENT_PHONE_EXISTS`, `err_client_phone_exists` (without a name) is under the phone.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `clients_search` | Ad və ya nömrə ilə axtarın | Поиск по имени или номеру | Search by name or number |
| `err_client_phone_exists_name` (new, TECH-75) | Bu nömrə ilə başqa müştəri var: {name} | Клиент с этим номером уже есть: {name} | Another client has this number: {name} |
| `err_client_phone_exists` (in the app) | Bu nömrə ilə başqa müştəri var | Клиент с этим номером уже есть | Another client has this number |
| `err_phone_not_az` (new, TECH-75; AZ to be proofread) | Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm | Нужен номер Азербайджана: +994 и 9 цифр | Azerbaijani number needed: +994 and 9 digits |
| `client_delete` (CLIENT-02) | Müştərini sil | Удалить клиента | Delete client |
| `client_delete_confirm` (CLIENT-02) | Müştəri silinsin? | Удалить клиента? | Delete this client? |
| `client_delete_body` (CLIENT-02) | Ad, nömrə və şərhlər həmişəlik silinəcək, qeydlərdəki şərhlər də. Keçmiş qeydlər və məbləğlər adsız qalacaq. Bunu geri qaytarmaq olmaz. | Имя, номер и заметки удалятся навсегда, в том числе заметки в записях. Прошлые записи и суммы останутся без имени. Отменить это нельзя. | The name, number and notes will be deleted forever, including notes in appointments. Past appointments and amounts stay without a name. This cannot be undone. |
| `err_client_has_appointments` (CLIENT-02) | Müştərinin gələcək qeydi var. Əvvəlcə onu ləğv edin və ya başqa müştəri seçin | У клиента есть будущая запись. Сначала отмените её или выберите в ней другого клиента | This client has an upcoming appointment. Cancel it or choose another client for it first |
| `client_deleted` (CLIENT-02) | Silinmiş müştəri | Удалённый клиент | Deleted client |
| `client_no_phone` | Nömrə yoxdur | Нет номера | No number |
| `client_no_visits` | Hələ vizit yoxdur | Визитов пока нет | No visits yet |
| `clients_empty_title` | Hələ müştəri yoxdur | Клиентов пока нет | No clients yet |
| `client_add_phone` | Nömrə əlavə et | Добавить номер | Add number |
| `client_history` | Tarixçə | История | History |
| `client_edit_title` | Müştərini redaktə et | Редактировать клиента | Edit client |
| `client_notes_empty` | Şərh yoxdur (D-179: «Qeyd yoxdur» stays the empty state of the Calendar) | Заметок нет | No notes |

## Security note (Leyla, CLIENT-01 review, 2026-12-02)

Client notes are shown only as plain text (no Markdown or HTML rendering).
