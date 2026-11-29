# M1 Home — R1 version

> **Решение D-54 (29.11.2026):** баннер «Online qeyd linkinizi paylaşın» на Home — обязателен, показывается до первой онлайн-записи.

Status: draft for approval (Nigar) · Author: Aleksandra · 29.11.2026 · Task: UI-25 (Home part) · Decisions: D-20, D-41, D-26
**Source: Figma `docs/design/figma-export/home/home.png` (node `<TO_FILL_FROM_FIGMA_MCP>`) + changes in prototype `docs/design/prototypes/mobile-r1/index.html?screen=home`.** This file adds the R1 specifics to `M1-home.md` (the old stub stays as is).

## Changes vs Figma

1. Weekly income card and bell are removed (D-41). The theme button stays.
2. «Bu gün»: two tiles «Qeydlər» (count) and «Məbləğ» (sum ₼ of today's non-cancelled appointments). The Figma tiles «Maliyyə / Müştərilər» are replaced. Wallet plate = `status.successSubtle` as in Figma.
3. Appointment cards: initials avatar (no photos in R1), name, service, time (`text.accent`), pill «Online» (globe icon) when `source=online`. The ⋮ menu is removed: the whole card opens the detail. This fixes R-21 (17 pt target).
4. Bottom nav R1: Əsas · Təqvim · SHEASY · **Müştərilər** (users icon) · Ayarlar (D-41). The label shows only on the active tab (as in code; 💡 P-6 suggests showing all labels).
5. Banner «Online qeyd linkinizi paylaşın» (`bg.accentSubtle` card, CTA «Paylaş» → Online qeyd, «Sonra» hides it for the session). It shows until the first online booking arrives. UI-28 marks it ⚠️; I recommend keeping it, because it drives the R1 success signal.

## States

data · new master (banner + empty) · empty day («Bu gün qeyd yoxdur», «SHEASY düyməsi ilə qeyd əlavə edin.») · loading (skeleton tiles + cards) · foreground push banner (UI-29; tap → appointment detail). Greeting without a name: «Sabahınız xeyir!» (D-20).

## New texts

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `home_tile_count` / `home_tile_sum` | Qeydlər / Məbləğ | Записи / Сумма | Appointments / Amount |
| `home_share_title` | Online qeyd linkinizi paylaşın | Поделитесь ссылкой онлайн-записи | Share your booking link |
| `home_share_body` | Müştərilər linklə özləri qeyd olunsun — siz bildiriş alacaqsınız. | Пусть клиенты записываются сами по ссылке — вы получите уведомление. | Let clients book themselves via the link — you'll get a notification. |
| `home_empty_hint` | SHEASY düyməsi ilə qeyd əlavə edin. | Добавьте запись кнопкой SHEASY. | Add one with the SHEASY button. |
| `later` | Sonra | Позже | Later |
