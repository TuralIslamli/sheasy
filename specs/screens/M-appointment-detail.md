# M-appointment-detail — Appointment detail sheet

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-25 · Decisions: D-29, D-32, D-44, D-26
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=appt`.** Not in Figma. UI-25 mentions `prototypes/appointment-detail/`; it lives in `mobile-r1/` by Nigar's request.

Bottom sheet over the Calendar (radius `2xl`, max height = screen − 56). Opened from a calendar card, Home card, client history, conflicts sheet, or a push tap.

- Head: initials avatar, client name (`titleMd`), phone (`bodySm`), «Zəng et» (`btn secondary sm`, `tel:`; blue, not green — P-7, D-26).
- Pills: status (Gözlənilir = accent, Tamamlandı = success, Ləğv edildi = error, Gəlmədi = warning) + «Online». Line «Online adı: {name}» when `bookedName` exists.
- Rows (44): Xidmət, Tarix, Vaxt, Müddət («1 saat 30 dəq»), Qiymət, Qeyd (only if present).
- Footer actions by status: scheduled & not started → «Redaktə et» / «Ləğv et» (outline, `status.error` text); scheduled & started → plus «Tamamlandı» (`statusFill.success`, white 5.48:1) / «Gəlmədi»; completed → «Gözlənilir et» / «Gəlmədi»; no_show → «Gözlənilir et» / «Tamamlandı»; cancelled → none.
- Cancel: dialog «Qeyd ləğv edilsin?» + body «Vaxt online qeyd üçün dərhal boşalacaq.» → for online appointments the sheet shows a warning banner `appt_cancel_online_hint` with «Zəng et».

States in the prototype: scheduled (manual) · online future · online started · completed · no_show · cancelled · cancel confirm · cancelled online + hint.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `appt_title` | Qeyd | Запись | Appointment |
| `appt_cancel_body` | Vaxt online qeyd üçün dərhal boşalacaq. | Время сразу освободится для онлайн-записи. | The time becomes free for online booking right away. |
| `appt_row_*` | Xidmət · Tarix · Vaxt · Müddət · Qiymət · Qeyd | Услуга · Дата · Время · Длительность · Цена · Заметка | Service · Date · Time · Duration · Price · Note |
