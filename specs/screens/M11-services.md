# M11a — Services (Settings → «Xidmətlər»)

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-23 · Decisions: D-45
**Source: prototype `docs/design/prototypes/mobile-r1/index.html?screen=services`.** Not in Figma. UI-23 mentions `prototypes/services/`; it lives in `mobile-r1/`.

- List card: row (56) = name (`labelLg`; inactive in `text.secondary`) + «45 dəq · 30 ₼» + pill «Gizli» for inactive + chevron. Below: «+ Xidmət əlavə et» (`btn secondary`). No limit (D-45).
- Empty: icon, «Hələ xidmət yoxdur», hint, CTA «İlk xidməti əlavə edin». Loading skeleton. Error block with retry.
- Edit sheet (`ServiceEditSheet`): «Xidmətin adı»; «Müddət» chips 30 dəq / 45 dəq / 1 saat / 1 saat 30 dəq / 2 saat + «Başqa…» (opens `DurationPicker` 15–480, step 5); «Qiymət» `MoneyField` with «₼», help «0 – 10 000 ₼»; switch «Online qeyddə göstər» with sub-line; «Sil» (ghost, error) → dialog `service_delete_confirm`. Errors: `err_service_exists` under the name.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `services_empty_hint` | Müştərilər online qeyddə bu siyahıdan seçəcək. | Клиенты выберут услугу из этого списка при онлайн-записи. | Clients pick from this list when booking online. |
| `service_new` | Yeni xidmət | Новая услуга | New service |
| `service_first` | İlk xidməti əlavə edin | Добавьте первую услугу | Add your first service |
| `duration_other` | Başqa… | Другое… | Other… |
| `service_visible_sub` | Söndürsəniz, xidmət siyahıda «Gizli» qalır | Если выключить, услуга останется в списке как «Скрыта» | If off, the service stays in the list as Hidden |
| `price_range_help` | 0 – 10 000 ₼ | 0 – 10 000 ₼ | 0 – 10,000 ₼ |
