## 🎫 TASK: [UI-32] Mobile: «Zəng et» and «Mesaj» (WhatsApp with a reminder text) on appointment cards and in the detail

Owner: **Yuri** (junior), review **Ivan** · Complexity: **S** · Created 2026-11-29 (D-57, D-60)

### Context
Masters remind clients by WhatsApp today, typing by hand. R1 gives one tap from any appointment: call the client or open WhatsApp with a ready reminder that the master can edit and send. Free, no SMS, nothing is sent by Sheasy. Automated reminders are a separate future decision (D-61, pending) and are not part of this task.

### Figma reference
Not in Figma. Appointment card: `docs/design/prototypes/mobile-r1/` (Home and Calendar cards) and `specs/screens/M1-home-r1.md`; detail: `specs/screens/M-appointment-detail.md`. **Dependency:** Aleksandra updates the card prototype with the two quick-action buttons (D-60) and the detail sheet with «Mesaj». node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- Card (Home «Gözləyən qeydlər» list, Calendar week and month day lists): client with phone → «Zəng et» + «Mesaj» icon buttons; client without phone → no buttons, card layout as before.
- Detail sheet: next to the existing «Zəng et» a «Mesaj» button (same size); without phone → neither.
- Statuses: `scheduled` → «Mesaj» with reminder text, once started or passed — with the greeting only (rule 3); `completed`, `no_show`, `cancelled` → «Mesaj» without text.
- Launch failure (no handler for `https` — practically never): `error_generic`. On a screen: toast. Inside a bottom sheet (appointment detail, schedule conflicts sheet): an error line inside the sheet, because a snackbar is drawn under the open sheet (ACC-D1, `b2ac51e`; `ContactActions.onResult`).
- Light/dark (D-21).

### Components
- `ContactActions` widget (`phone`, `status`, reminder data) → two `IconButton`s, each ≥ 44 × 44 pt, with semantics labels `appt_call` / `appt_message`; used by the card and by `AppointmentDetailSheet` (UI-25).
- `WhatsAppLink.build(phoneE164, text?)` → `Uri` — pure function, unit-tested.
- `ReminderText.build(locale, clientName, serviceName, startsAt, masterName?)` → `String` — pure function, unit-tested.

### Business rules
1. Buttons are rendered only if `appointment.client.phoneNumber != null` (release-1 §6.17 rule 2).
2. «Zəng et» → `tel:+994XXXXXXXXX` via `url_launcher`.
3. «Mesaj» → `https://wa.me/994XXXXXXXXX` (digits of E.164 without `+`); `text` is appended as `?text=` + `Uri.encodeComponent(…)` and depends on the moment of the tap (corrected 2026-12-23, TECH-135 item 6): `scheduled` and `startsAt` is later than now → `ReminderText…`; `scheduled` and already started or passed → the greeting only (`wa_greeting`, or `wa_greeting_no_name` for a name that looks like a contact); other statuses — no `text` (D-102).
4. Open with `launchUrl(uri, mode: LaunchMode.externalApplication)`: the WhatsApp app if installed (universal / app link), otherwise the browser. No `whatsapp://` scheme, no `LSApplicationQueriesSchemes` / `<queries>` entries needed.
5. Reminder text: `wa_reminder` when `profile.displayName != null`, else `wa_reminder_no_name`; language = current app locale (⚠️ Q-69); `{date}` = `DateFormat('d MMMM, EEEE', locale)` of the local date in Asia/Baku (AZ «5 dekabr, şənbə» for 2026-12-05); `{time}` = `HH:mm` Asia/Baku; `{clientName}` = `client.name`; `{serviceName}` = appointment `serviceName`; `{masterName}` = `displayName`.
6. The master edits the text in WhatsApp; Sheasy has no in-app editor and stores nothing about the message.
7. Tapping a button does not open the detail (the button consumes the tap); tapping elsewhere on the card opens the detail (D-50).
8. No network call and no analytics event in R1.

### Data
No new endpoint. Uses `Appointment.client.phoneNumber`, `client.name`, `serviceName`, `startsAt`, `status` from `GET /v1/appointments` / `GET /v1/appointments/{id}` and `profile.displayName` from `GET /v1/me` (already cached by UI-25). Mocks: existing appointment fixtures + one client without phone.

### Localization
Keys from release-1 §9: `appt_call`, `appt_message`, `wa_reminder`, `wa_reminder_no_name`, `error_generic`.

| Key | AZ | RU | EN |
|---|---|---|---|
| `appt_call` | Zəng et | Позвонить | Call |
| `appt_message` | Mesaj | Написать | Message |
| `wa_reminder` | Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! {masterName} | Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! {masterName} | Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! {masterName} |
| `wa_reminder_no_name` | Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! | Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! | Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! |

### ✅ Acceptance Criteria
- [ ] When a card's client has phone `+994501234567`, then the card shows «Zəng et» and «Mesaj», each with a hit area ≥ 44 × 44 pt (widget test on `size`).
- [ ] When the client has no phone, then neither button exists on the card nor in the detail.
- [ ] When «Zəng et» is tapped, then `launchUrl` receives `tel:+994501234567`.
- [ ] When «Mesaj» is tapped before the start of a `scheduled` appointment (AZ, client «Aysel», service «Manikür», `2026-12-05T10:30:00Z`, master «Aynur»), then `launchUrl` receives `https://wa.me/994501234567?text=` + the URL-encoded «Salam, Aysel! Qeydinizi xatırladıram: 5 dekabr, şənbə, saat 14:30, Manikür. Görüşənədək! Aynur» with `mode = externalApplication`.
- [ ] When the app language is RU / EN, then the text is the RU / EN template with the date «5 декабря, суббота» / «5 December, Saturday».
- [ ] When `displayName` is null, then the text ends with «Görüşənədək!» (no signature).
- [ ] When «Mesaj» is tapped on a `completed`, `no_show` or `cancelled` appointment, then the URL is `https://wa.me/994501234567` without `text`.
- [ ] When a button on a card is tapped, then the detail sheet does not open; when the card body is tapped, it opens.
- [ ] The detail sheet shows «Mesaj» next to «Zəng et» with the same rules.
- [ ] `WhatsAppLink.build` encodes `&`, `?`, `#`, spaces, newlines and Azerbaijani letters (`ə ş ç ğ ı ö ü`) correctly (unit test, decode equals input).
- [ ] With device time zone ≠ Asia/Baku, `{time}` is still Baku time.

### Definition of Done
`flutter analyze` without errors; widget tests for card (with / without phone, 4 statuses) and detail; unit tests for `WhatsAppLink` and `ReminderText` (AZ/RU/EN, with / without master name); golden tests for the card with quick actions in light and dark; AZ/RU/EN texts.

### 🚫 Out of Scope
- Automated or scheduled reminders, WhatsApp Business Platform / Cloud API, any server-side sending (D-61, pending).
- In-app text editor or template settings; choosing the message language per client.
- Quick actions on the client detail screen (UI-27 keeps «Zəng et» only) and in the clients list.
- Telegram / SMS / other messengers.
