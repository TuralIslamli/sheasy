# M11a — Services (Settings → «Xidmətlər»)

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-23 · Decisions: D-45
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=services`.** Not in Figma. UI-23 mentions `prototypes/services/`; it lives in `mobile-r1/`.

- List card: row (56) = name (`labelLg`; hidden in `text.secondary`) + «45 dəq · 30 ₼» + pill «Gizli» when `publicVisible = false` or `isActive = false` (D-107) + chevron. Below: «+ Xidmət əlavə et» (`btn secondary`). No limit (D-45).
- Empty: icon, «Hələ xidmət yoxdur», hint, CTA «İlk xidməti əlavə edin». Loading skeleton. Error block with retry; its text is only the cause: `err_network`, `err_rate_limited_wait`, otherwise `cal_error_title` ([TECH-163](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-163)).
- Edit sheet (`ServiceEditSheet`): «Xidmətin adı»; «Müddət» chips 30 dəq / 45 dəq / 1 saat / 1 saat 30 dəq / 2 saat + «Başqa…» (opens `DurationPicker` 15–480, step 5); «Qiymət» `MoneyField` with «₼», help «0 – 10 000 ₼»; switch «Online qeyddə göstər» with sub-line — bound to `publicVisible` (D-107, FB-05; was `isActive`); a hidden service stays in the appointment form; «Sil» (ghost, error) → dialog with the title `service_delete_title` and the body `service_delete_body` (TECH-103; one key `service_delete_confirm` before it). Errors: `err_service_exists` under the name.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `services_empty_hint` | Müştərilər online qeyddə bu siyahıdan seçəcək. | Клиенты выберут услугу из этого списка при онлайн-записи. | Clients pick from this list when booking online. |
| `service_new` | Yeni xidmət | Новая услуга | New service |
| `service_first` | İlk xidməti əlavə edin | Добавьте первую услугу | Add your first service |
| `duration_other` | Başqa… | Другое… | Other… |
| `service_visible_sub` | Söndürsəniz, müştərilər onu görməyəcək. Qeyd formasında qalır. | Если выключить, клиенты её не увидят. В форме записи она останется. | If off, clients won't see it. It stays in the appointment form. |
| `price_range_help` | 0 – 10 000 ₼ | 0 – 10 000 ₼ | 0 – 10,000 ₼ |
