# M-appointment-detail — Appointment detail sheet

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026, contact row 08.12.2026, hint before the start and deleted client 23.12.2026, height, fades and «Şərh» 24.12.2026 (Sergei) · Tasks: UI-25, UI-32, AUD-08, CLIENT-02, TECH-134 · Decisions: D-29, D-32, D-44, D-26, D-57, D-60, D-102, D-213, D-218, D-220
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=appt`.** Not in Figma. The hint before the start, the button layout, the edge fades and the «Şərh» row are not in the prototype: this file wins (D-218). UI-25 mentions `prototypes/appointment-detail/`; it lives in `mobile-r1/` by Nigar's request.

Bottom sheet over the Calendar (radius `2xl`, max height = screen height − gap, gap = max(56, top inset of the screen + 44); PO, 24.12.2026, TECH-134). A tap on the scrim between the status bar and the sheet closes it. Opened from a calendar card, Home card, client history, conflicts sheet, or a push tap.

- **Handle and scrolling (TECH-134):** the handle (36 × 4) and the head stay fixed, the rest scrolls under them; dragging down by the handle or the head closes the sheet at any scroll position. No close button. A request error stays fixed under the scrolling part.
- **Edge fades (TECH-134):** where content continues past an edge, it fades out: height 24, from transparent `bg.surface` to full `bg.surface`, the full width of the scrolling part. The bottom fade is there from the first frame, before any touch, and goes at the end of the scroll. The top fade, under the head, appears only after scrolling starts. Everything fits → no fades. Fades let taps through; paddings do not change.
- Head: initials avatar, client name (`titleSm`), phone (`bodySm`, `text.secondary`; hidden when the client has no phone).
- **Deleted client (CLIENT-02, `client: null`):** `client_deleted` instead of the name, `titleSm` in `text.secondary`; «?» in the avatar, not read aloud. No phone line, no contact row, no «Online adı» line, no `appt_cancel_online_hint` after a cancel. Rows, pills, the hint before the start and the footer actions are the same.
- **Contact row (UI-32, D-60, D-102)**, `space.3` under the head: two buttons of the **same size** in one row, gap `space.2`, each `Expanded` (half of the width), `btn secondary sm` (min height 44, `radius.md`, `bg.surfaceRaised`, label `labelLg` `text.primary`, icon `size.icon.md`):
  - «Zəng et» — Lucide `phone`, `tel:+994…`;
  - «Mesaj» — Lucide `message-circle`, `https://wa.me/…` for `scheduled` with the reminder text before the start and with the greeting only (`wa_greeting`, `wa_greeting_no_name`) at or after the start, compared at the moment of the tap (TECH-135 item 6); without text for `completed`, `no_show`, `cancelled` (UI-32 rule 3; D-102). No WhatsApp logo and no WhatsApp green (trademark, Sheasy palette); blue / neutral, not green (P-7, D-26).
  - Semantics: «Zəng et: {client}», «Mesaj: {client}». Launch failure → error line `error_generic` inside the sheet (ACC-D1).
  - Client without phone → no phone line and **no contact row** (no disabled buttons); pills move up.
  - Shown in every status, including cancelled.
- Pills: status (Gözlənilir = accent, Tamamlandı = success, Ləğv edildi = error, Gəlmədi = warning) + «Online». Line «Online adı: {name}» when `bookedName` exists.
- Rows (44): Xidmət, Tarix, Vaxt, Müddət («1 saat 30 dəq»), Qiymət, then Şərh (only if there is a note). **«Şərh»** differs from the other rows at any length (TECH-134): the label on top, the text under it, both left-aligned; `space.3` (12) above and below, `space.1` (4) between; label `bodyMd` `text.secondary`, text `bodyMd` `text.primary`, full width; the bottom line stays. For `completed` the whole «Qiymət» row is a button: a pencil (`LucideIcons.pencil`, 16, `text.accent`) after the amount, screen reader label «Qiymət: 45 ₼. Qiyməti dəyiş»; it opens the price sheet «Qiyməti dəyiş» (FB-13a, D-213). In other statuses the row is plain text.
- **Hint before the start (AUD-08, D-218)**, between the rows and the buttons, where «Tamamlandı» and «Gəlmədi» will appear: Lucide `clock` 16 and `appt_not_started_hint` in `bodySm`, both `text.secondary` (4.83:1 light, 6.82:1 dark), gap `space.2`, `space.4` above, `space.3` below. Shown only for `scheduled` while the start has not come; it stays while an action is saving. Without it the gap to the buttons is 20. The text wraps and is read before the buttons, the icon is not announced.
- **At the start time** an open sheet updates by itself: the hint goes, both buttons appear. The time is checked again when the app returns to the screen.
- Footer actions by status: scheduled & not started → «Redaktə et» (Lucide `pencil` before the label) / «Ləğv et» (outline, `status.error` text); scheduled & started → plus «Tamamlandı» (`statusFill.success`, white 5.48:1) / «Gəlmədi»; completed → «Gözlənilir et» / «Gəlmədi»; no_show → «Gözlənilir et» / «Tamamlandı»; cancelled → none. «Tamamlandı» always opens the price sheet «Qeydi tamamla» with the button «Tamamla · 25 ₼» (FB-13a, D-212); the status changes after that button.
- **Button layout (AUD-08):** buttons stand in pairs, half of the width each. If either label of a pair does not fit on one line, both go one under the other at full width, same order, gap `space.2`; no label ends with «…». At 320 this happens for RU «Редактировать» and «Вернуть в ожидаемые», EN «Mark as upcoming».
- Cancel: dialog «Qeyd ləğv edilsin?» + body `appt_cancel_body`, or `appt_cancel_body_past` when `endsAt` is not later than the moment the dialog opens: a past time does not become free (TECH-135 item 3) → for online appointments the sheet shows a warning banner `appt_cancel_online_hint`; under the text the word «Zəng et» (`appt_call`, `labelSmStrong`, `text.accent`) stays **text, not a button** (D-102) — the call / message buttons are in the contact row above.
- 💡 Предложение: text in `text.accent` that is not tappable looks like a link. Either make it `text.primary` or drop it (the contact row is right above). Not applied — for Nigar.

States not in the prototype: scheduled before the start, with the hint; an appointment without a client.

States in the prototype (`?screen=appt&state=`): scheduled (manual) · online future · online started · completed · no_show · cancelled · cancel confirm · **client without phone** (`nophone`) · cancelled online + hint (`cancel_hint`). Light and dark: `&theme=dark|light`.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `appt_title` | Qeyd | Запись | Appointment |
| `appt_not_started_hint` (new, AUD-08) | «Tamamlandı» və «Gəlmədi» düymələri qeydin vaxtı çatanda burada görünəcək | Кнопки «Завершено» и «Не пришёл» появятся здесь, когда наступит время записи | The “Completed” and “No-show” buttons will appear here at the start time |
| `client_deleted` (CLIENT-02) | Silinmiş müştəri | Удалённый клиент | Deleted client |
| `appt_cancel_body` | Vaxt online qeyd üçün dərhal boşalacaq. Ləğv edilmiş qeydi geri qaytarmaq olmur. | Время сразу освободится для онлайн-записи. Вернуть отменённую запись нельзя. | The time becomes free for online booking right away. A cancelled appointment can't be brought back. |
| `appt_cancel_body_past` (TECH-135) | Ləğv edilmiş qeydi geri qaytarmaq olmur. | Вернуть отменённую запись нельзя. | A cancelled appointment can't be brought back. |
| `appt_row_*` | Xidmət · Tarix · Vaxt · Müddət · Qiymət · Şərh | Услуга · Дата · Время · Длительность · Цена · Заметка | Service · Date · Time · Duration · Price · Note |
| `appt_change_price` (FB-13a) | Qiyməti dəyiş | Изменить цену | Change price |
| `appt_complete_sheet_title` (FB-13a) | Qeydi tamamla | Завершить запись | Complete appointment |
| `appt_price_hint` (FB-13a) | Dəyişiklik yalnız bu qeydə aiddir | Изменение касается только этой записи | The change applies to this appointment only |
| `appt_complete_cta` · `appt_complete_cta_amount` (FB-13a) | Tamamla · «Tamamla · {amount}» | Завершить · «Завершить · {amount}» | Complete · «Complete · {amount}» |
| `appt_call` (release-1 §9) | Zəng et | Позвонить | Call |
| `appt_message` (release-1 §9) | Mesaj | Написать | Message |
| `wa_reminder` (release-1 §9, `scheduled` before the start only; language = app locale, D-102) | Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! {masterName} | Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! {masterName} | Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! {masterName} |
| `wa_reminder_no_name` (no `displayName`) | Salam, {clientName}! Qeydinizi xatırladıram: {date}, saat {time}, {serviceName}. Görüşənədək! | Здравствуйте, {clientName}! Напоминаю о записи: {date}, в {time}, {serviceName}. До встречи! | Hi {clientName}! A reminder of your appointment: {date} at {time}, {serviceName}. See you! |
| `error_generic` (exists in `intl_*.arb`; not listed in release-1 §9 although UI-32 says so — Sergei) | Xəta baş verdi. Yenidən cəhd edin | Произошла ошибка. Попробуйте снова | Something went wrong. Try again |

`{date}` example: AZ «5 dekabr, şənbə», RU «5 декабря, суббота», EN «5 December, Saturday» (2026-12-05, Asia/Baku).

Accessibility check: `python3 -I docs/design/prototypes/_lib/check.py docs/design/prototypes/mobile-r1/index.html` — 08.12.2026: 202 views, 0 console errors, 0 touch-target failures, 0 contrast failures.
