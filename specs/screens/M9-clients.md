# M9 / M10 — Clients tab: list, search, client card

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, phone check and failed page 23.12.2026 (Sergei) · Tasks: UI-27, TECH-75, TECH-89 · Decisions: D-30, D-41, D-45, D-218
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=clients|client`.** Not in Figma. UI-27 mentions `prototypes/clients/`; it lives in `mobile-r1/`.

## List (4th bottom-nav tab «Müştərilər»)

Title «Müştərilər» (`titleXl`), search field (search icon; with a query → clear ✕ 44). List card rows: initials avatar 48, name, phone (or «Nömrə yoxdur»), «{n} vizit · son: 26 noyabr» (or «Hələ vizit yoxdur»), chevron. Infinite scroll, 20 per page (skeleton row at the end while loading).
States: list · search «ley» · no results («Heç nə tapılmadı») · empty (no search field, text `clients_empty`) · loading · error · next page failed: error line and `retry` at the end of the list, loaded clients stay (TECH-89).

## Client card

App bar: back + edit icon (44). Centre: avatar lg, name `titleXl`, phone, «Zəng et» (`btn sm`, `tel:`) or «+ Nömrə əlavə et» when there is no phone. Three stat tiles: Vizit · Ümumi məbləğ · Növbəti qeyd. «Şərh» card (`client_notes`, D-179) + «Redaktə et». «Tarixçə»: rows date/time, service · price, status pill; tap → appointment detail. Edit sheet: Ad, Telefon (+994, optional), Şərh (`client_notes`, counter /1000); the phone error is described below.

**Taken phone in the edit sheet (TECH-75, D-218).** 300 ms after the ninth digit of a changed number the app looks it up; only an exact match counts and the client being edited is left out.
- Taken → field in the error state with `err_client_phone_exists_name`; «Saxla» is disabled. There is no «choose» button here: clients cannot be merged. The error disappears as soon as the number changes.
- «Saxla» during the check → spinner on the button, the sheet is locked until the check ends.
- The check failed → nothing is shown and saving is allowed; if the server answers `409 CLIENT_PHONE_EXISTS`, `err_client_phone_exists` (without a name) is under the phone.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `clients_search` | Ad və ya nömrə ilə axtarın | Поиск по имени или номеру | Search by name or number |
| `err_client_phone_exists_name` (new, TECH-75) | Bu nömrə ilə başqa müştəri var: {name} | Клиент с этим номером уже есть: {name} | Another client has this number: {name} |
| `err_client_phone_exists` (in the app) | Bu nömrə ilə başqa müştəri var | Клиент с этим номером уже есть | Another client has this number |
| `client_no_phone` | Nömrə yoxdur | Нет номера | No number |
| `client_no_visits` | Hələ vizit yoxdur | Визитов пока нет | No visits yet |
| `clients_empty_title` | Hələ müştəri yoxdur | Клиентов пока нет | No clients yet |
| `client_add_phone` | Nömrə əlavə et | Добавить номер | Add number |
| `client_history` | Tarixçə | История | History |
| `client_edit_title` | Müştərini redaktə et | Редактировать клиента | Edit client |
| `client_notes_empty` | Şərh yoxdur (D-179: «Qeyd yoxdur» stays the empty state of the Calendar) | Заметок нет | No notes |

## Security note (Leyla, CLIENT-01 review, 2026-12-02)

Client notes are shown only as plain text (no Markdown or HTML rendering).
