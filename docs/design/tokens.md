# Дизайн-токены Sheasy (E0-08)

**Дата:** 28.11.2026 · **Автор:** Aleksandra (UX/UI) · **Статус:** черновик, ждёт ревью Nigar
**Файл токенов:** `packages/design-tokens/tokens.json` (формат близок к W3C Design Tokens: `$value`, `$type`, `$description`)
**Основание:** D-26 (цвета, единственный градиент), D-27 (Inter / Bricolage), код `apps/mobile/lib/core/theme/*`, аудит `docs/design/figma-audit.md`.

Метки: **[наблюдение]** — взято из кода или Figma-экспорта; **[решение A]** — моё решение в зоне дизайна (новое значение, которого нет ни в коде, ни в Figma); **[допущение]**.

## 1. Что в файле

| Группа | Что внутри | Откуда |
|---|---|---|
| `color.brand` | `blue600 #1A56DB`, `blue500 #3B82F6`, `blue400 #51A2FF`, `blue100 #DBEAFE`, `white`, `whiteA25` | BRAND_GUIDELINES + `AppColors` [наблюдение]; `whiteA25` — разделитель на градиенте [решение A] |
| `color.dark` | `bg.screen #030712`, `bg.surface #101828`, `bg.surfaceRaised #1E2939`, `bg.accentSubtle`, `bg.overlay`; `border.default #1E2939`, `border.strong #364153`, `border.focus`; `text.primary #F3F4F6`, `text.secondary #99A1AF`, `text.tertiary #6A7282`, `text.onAccent`, `text.onAccentDisabled #FFFFFF99`, `text.accent #51A2FF`; `accent.fill #1A56DB`, `accent.fillDisabled #1A56DB61`; `status.*`; `chart.*` | Figma = `AppColors` (D-26) [наблюдение]; `status.error #FF6467` и `chart.*` [решение A]; пара неактивной кнопки — нынешний вид `PrimaryButton` (TECH-117) [наблюдение] |
| `color.light` | `bg.screen/surface #FFFFFF`, `bg.surfaceRaised #F3F4F6`, `border.default #E5E7EB`, `border.strong #D1D5DB`, `text.primary #111827`, `text.secondary #6B7280`, `text.tertiary #9CA3AF`, `text.onAccentDisabled #566174`, `text.accent #1A56DB`; `accent.fillDisabled #E5E7EB`; `status.*` (тёмные оттенки); `chart.*` | `AppColors.light*` [наблюдение]; светлых макетов нет (Q-20); статусы и `border.strong` [решение A]; пара неактивной кнопки — TECH-117 [решение A] |
| `color.statusFill` | Заливки с белым текстом: `success #047857`, `error #DC2626` | [решение A]: белый на `#10B981` = 2.54:1 |
| `gradient.brand` | `#1A56DB → #3B82F6`, 135° — **единственный** акцентный градиент | D-26 |
| `font.family` | `ui`: Inter (+ SF Pro Text, Roboto, system-ui); `wordmark`: Bricolage Grotesque | D-27 |
| `font.weight` | 400 / 500 / 600 / 700, `wordmark` 800 | D-27, бренд-кит |
| `font.style` | 15 стилей: `wordmark`, `amountLg`, `titleXl`, `titleLg`, `titleMd`, `titleSm`, `labelLg`, `labelMd`, `bodyMd`, `bodySm`, `labelSmStrong`, `labelSm`, `caption`, `micro`, `navLabel` | `text_styles.dart` [наблюдение]; `titleXl` 24/32 — новый (заголовок вкладки, как «Analitika» в Figma) [решение A] |
| `spacing` | Шкала 0, 2, 4, 6, 8, 12, 16, 20, 24, 32, 40, 48 + семантика: `screenX 20`, `screenTop 32`, `cardPadding 16`, `cardPaddingLg 20`, `sectionGap 24`, `itemGap 12`, `scrollBottomInset 112` | Частотность `EdgeInsets`/`SizedBox` в коде [наблюдение] |
| `radius` | `xs 4`, `sm 8`, `md 12`, `lg 16` (карточки, поля, кнопки), `xl 20`, `2xl 24` (bottom sheet), `3xl 28`, `full 999` | Частотность `circular()` в коде [наблюдение] |
| `shadow` | `card` и `cardRaised` (dark/light), `elevated`, `fab` (старая «+», заменяет группа `fab`) | Код [наблюдение]; светлые тени [решение A] |
| `fab` | Центральная кнопка «+» «Linza» (FB-16): `size`, `motion`, `ring` и `shadow` (light/dark), `gloss`, `free`, `pro` (предварительно) | Выбор Tural 23.12.2026; спека `specs/screens/C-bottom-bar-fab.md`. `pro` [решение A] |
| `size` | `touchTargetMin 44`, иконки 16/20/22/26, `fab 56`, `navBarHeight 72`, `buttonHeight 56`, `buttonHeightSm 36`, `segmentedHeight 44`, аватары 36/48/64, `borderWidth 1`, `focusRingWidth 2` | Код [наблюдение]; 44 — HIG (Material рекомендует 48) |

### Правила использования (то, что не видно из одних значений)

1. **Белый текст на `gradient.brand`.** Крупный текст (≥ 18 px regular или ≥ 14 px bold) — где угодно (минимум 3.68:1). Мелкий текст — **только в первой половине градиента** (t ≤ 0.5, ≥ 4.76:1). На практике: подписи и чипы — сверху слева, декор — снизу справа. В широкой карточке с 135° нижний левый угол тоже в зоне t < 0.5. Голубой `#DBEAFE` на градиенте не использовать (3.01:1).
2. **Белый текст на `#3B82F6` запрещён для обычного текста** (3.68:1). Заливка кнопок и выбранного сегмента — `accent.fill #1A56DB` (6.18:1), подпись на ней — `text.onAccent`. Исключение в коде до T-12: фильтр статусов «Təqvim», `#155DFC` (5.25:1).
3. **`text.tertiary` — только disabled и декор.** На тёмном фоне `#6A7282` не проходит AA: 3.67:1 на `surface`. Подписи дней недели, подписи полей и осей — `text.secondary`.
4. **Зелёный — только успех** (D-26): выполнено, подтверждено, пароль совпал. Рост выручки, «Cəmi», иконки — не зелёные.
5. **Статусы светлой темы темнее**, чем в бренд-гайде: `#10B981`, `#F59E0B`, `#EF4444` на белом не проходят AA (2.54 / 2.15 / 3.76). Для текста и иконок в light — `#047857`, `#B45309`, `#B91C1C`.
6. **Светлая тема, `text.secondary` на `bg.surfaceRaised`** = 4.39:1 — только для крупного текста. На сером (чипы, сегменты, поля) мелкий текст — `text.primary`. В тёмной теме подпись невыбранного сегмента — `text.secondary` (5.64:1), чтобы выбранный был заметнее (TECH-151).
7. **График.** `chart.bar` ≥ 3:1 к фону карточки в обеих темах (WCAG 1.4.11). `chart.barDimmed` (не выбранные столбцы, пока один выбран) — ниже 3:1 сознательно: значение выбранного столбца всегда есть текстом, и по HIG приглушение — вспомогательный приём.
8. **Touch target ≥ 44** — это область нажатия, а не размер визуала. Иконка 20 px получает padding до 44×44.
9. **Bricolage Grotesque 800** — только вордмарк «Sheasy». В UI — только Inter. Шрифт кладём в `assets/fonts`, а не грузим через `google_fonts` из сети.
10. **Неактивная главная кнопка** — `accent.fillDisabled` + `text.onAccentDisabled`, только вместе (TECH-117). На неё нажимают, чтобы узнать причину, поэтому надпись не ниже 4.5:1. `text.tertiary` для этой надписи не использовать.

## 2. Контраст (WCAG 2.x AA)

Посчитано скриптом `packages/design-tokens/scripts/contrast.py` прямо из `tokens.json`. Цвета с альфой (`#RRGGBBAA`) смешиваются с фоном. Повторить: `python3 -I packages/design-tokens/scripts/contrast.py`.
Норма: 4.5:1 — обычный текст, 3:1 — крупный текст (≥ 18 px или ≥ 14 px bold) и графика/UI (1.4.11). «—» = пара не для текста.

| Тема | Пара (текст / фон) | FG | BG | Контраст | Обычный текст 4.5 | Крупный / графика 3.0 |
|---|---|---|---|---|---|---|
| dark | text.primary / bg.screen | `#F3F4F6` | `#030712` | 18.30 | ✅ | ✅ |
| dark | text.secondary / bg.screen | `#99A1AF` | `#030712` | 7.74 | ✅ | ✅ |
| dark | text.tertiary / bg.screen | `#6A7282` | `#030712` | 4.16 | ❌ | ✅ |
| dark | text.accent / bg.screen | `#51A2FF` | `#030712` | 7.63 | ✅ | ✅ |
| dark | status.success / bg.screen | `#10B981` | `#030712` | 7.94 | ✅ | ✅ |
| dark | status.warning / bg.screen | `#F59E0B` | `#030712` | 9.37 | ✅ | ✅ |
| dark | status.error / bg.screen | `#FF6467` | `#030712` | 6.97 | ✅ | ✅ |
| dark | status.info / bg.screen | `#51A2FF` | `#030712` | 7.63 | ✅ | ✅ |
| dark | text.primary / bg.surface | `#F3F4F6` | `#101828` | 16.13 | ✅ | ✅ |
| dark | text.secondary / bg.surface | `#99A1AF` | `#101828` | 6.82 | ✅ | ✅ |
| dark | text.tertiary / bg.surface | `#6A7282` | `#101828` | 3.67 | ❌ | ✅ |
| dark | text.accent / bg.surface | `#51A2FF` | `#101828` | 6.73 | ✅ | ✅ |
| dark | status.success / bg.surface | `#10B981` | `#101828` | 7.00 | ✅ | ✅ |
| dark | status.warning / bg.surface | `#F59E0B` | `#101828` | 8.26 | ✅ | ✅ |
| dark | status.error / bg.surface | `#FF6467` | `#101828` | 6.14 | ✅ | ✅ |
| dark | status.info / bg.surface | `#51A2FF` | `#101828` | 6.73 | ✅ | ✅ |
| dark | text.primary / bg.surfaceRaised | `#F3F4F6` | `#1E2939` | 13.33 | ✅ | ✅ |
| dark | text.secondary / bg.surfaceRaised | `#99A1AF` | `#1E2939` | 5.64 | ✅ | ✅ |
| dark | text.tertiary / bg.surfaceRaised | `#6A7282` | `#1E2939` | 3.03 | ❌ | ✅ |
| dark | text.accent / bg.surfaceRaised | `#51A2FF` | `#1E2939` | 5.56 | ✅ | ✅ |
| dark | status.success / bg.surfaceRaised | `#10B981` | `#1E2939` | 5.78 | ✅ | ✅ |
| dark | status.warning / bg.surfaceRaised | `#F59E0B` | `#1E2939` | 6.83 | ✅ | ✅ |
| dark | status.error / bg.surfaceRaised | `#FF6467` | `#1E2939` | 5.08 | ✅ | ✅ |
| dark | status.info / bg.surfaceRaised | `#51A2FF` | `#1E2939` | 5.56 | ✅ | ✅ |
| dark | text.onAccent / accent.fill | `#FFFFFF` | `#1A56DB` | 6.18 | ✅ | ✅ |
| dark | text.onAccentDisabled / accent.fillDisabled (on screen) | `#FFFFFF99` | `#0C255E` | 6.11 | ✅ | ✅ |
| dark | text.onAccentDisabled / accent.fillDisabled (on surface) | `#FFFFFF99` | `#14306C` | 5.52 | ✅ | ✅ |
| dark | text.accent / bg.accentSubtle (on surface) | `#51A2FF` | `#142247` | 5.90 | ✅ | ✅ |
| dark | chart.bar / bg.surface | `#3B82F6` | `#101828` | 4.83 | — | ✅ |
| dark | chart.barSelected / bg.surface | `#51A2FF` | `#101828` | 6.73 | — | ✅ |
| dark | chart.barDimmed / bg.surface | `#234885` | `#101828` | 1.98 | — | ❌ |
| dark | chart.axisLabel / bg.surface | `#99A1AF` | `#101828` | 6.82 | ✅ | ✅ |
| dark | border.strong / bg.surface | `#364153` | `#101828` | 1.72 | — | ❌ |
| light | text.primary / bg.screen | `#111827` | `#FFFFFF` | 17.74 | ✅ | ✅ |
| light | text.secondary / bg.screen | `#6B7280` | `#FFFFFF` | 4.83 | ✅ | ✅ |
| light | text.tertiary / bg.screen | `#9CA3AF` | `#FFFFFF` | 2.54 | ❌ | ❌ |
| light | text.accent / bg.screen | `#1A56DB` | `#FFFFFF` | 6.18 | ✅ | ✅ |
| light | status.success / bg.screen | `#047857` | `#FFFFFF` | 5.48 | ✅ | ✅ |
| light | status.warning / bg.screen | `#B45309` | `#FFFFFF` | 5.02 | ✅ | ✅ |
| light | status.error / bg.screen | `#B91C1C` | `#FFFFFF` | 6.47 | ✅ | ✅ |
| light | status.info / bg.screen | `#1A56DB` | `#FFFFFF` | 6.18 | ✅ | ✅ |
| light | text.primary / bg.surface | `#111827` | `#FFFFFF` | 17.74 | ✅ | ✅ |
| light | text.secondary / bg.surface | `#6B7280` | `#FFFFFF` | 4.83 | ✅ | ✅ |
| light | text.tertiary / bg.surface | `#9CA3AF` | `#FFFFFF` | 2.54 | ❌ | ❌ |
| light | text.accent / bg.surface | `#1A56DB` | `#FFFFFF` | 6.18 | ✅ | ✅ |
| light | status.success / bg.surface | `#047857` | `#FFFFFF` | 5.48 | ✅ | ✅ |
| light | status.warning / bg.surface | `#B45309` | `#FFFFFF` | 5.02 | ✅ | ✅ |
| light | status.error / bg.surface | `#B91C1C` | `#FFFFFF` | 6.47 | ✅ | ✅ |
| light | status.info / bg.surface | `#1A56DB` | `#FFFFFF` | 6.18 | ✅ | ✅ |
| light | text.primary / bg.surfaceRaised | `#111827` | `#F3F4F6` | 16.12 | ✅ | ✅ |
| light | text.secondary / bg.surfaceRaised | `#6B7280` | `#F3F4F6` | 4.39 | ❌ | ✅ |
| light | text.tertiary / bg.surfaceRaised | `#9CA3AF` | `#F3F4F6` | 2.31 | ❌ | ❌ |
| light | text.accent / bg.surfaceRaised | `#1A56DB` | `#F3F4F6` | 5.62 | ✅ | ✅ |
| light | status.success / bg.surfaceRaised | `#047857` | `#F3F4F6` | 4.98 | ✅ | ✅ |
| light | status.warning / bg.surfaceRaised | `#B45309` | `#F3F4F6` | 4.56 | ✅ | ✅ |
| light | status.error / bg.surfaceRaised | `#B91C1C` | `#F3F4F6` | 5.88 | ✅ | ✅ |
| light | status.info / bg.surfaceRaised | `#1A56DB` | `#F3F4F6` | 5.62 | ✅ | ✅ |
| light | text.onAccent / accent.fill | `#FFFFFF` | `#1A56DB` | 6.18 | ✅ | ✅ |
| light | text.onAccentDisabled / accent.fillDisabled (on screen) | `#566174` | `#E5E7EB` | 5.05 | ✅ | ✅ |
| light | text.onAccentDisabled / accent.fillDisabled (on surface) | `#566174` | `#E5E7EB` | 5.05 | ✅ | ✅ |
| light | text.accent / bg.accentSubtle (on surface) | `#1A56DB` | `#DBEAFE` | 5.07 | ✅ | ✅ |
| light | chart.bar / bg.surface | `#3B82F6` | `#FFFFFF` | 3.68 | — | ✅ |
| light | chart.barSelected / bg.surface | `#1A56DB` | `#FFFFFF` | 6.18 | — | ✅ |
| light | chart.barDimmed / bg.surface | `#A7C7FB` | `#FFFFFF` | 1.72 | — | ❌ |
| light | chart.axisLabel / bg.surface | `#6B7280` | `#FFFFFF` | 4.83 | ✅ | ✅ |
| light | border.strong / bg.surface | `#D1D5DB` | `#FFFFFF` | 1.47 | — | ❌ |
| gradient | white / gradient.brand at t=0 | `#FFFFFF` | `#1A56DB` | 6.18 | ✅ | ✅ |
| gradient | white / gradient.brand at t=0.25 | `#FFFFFF` | `#2261E2` | 5.42 | ✅ | ✅ |
| gradient | white / gradient.brand at t=0.5 | `#FFFFFF` | `#2A6CE8` | 4.76 | ✅ | ✅ |
| gradient | white / gradient.brand at t=0.75 | `#FFFFFF` | `#3377EF` | 4.18 | ❌ | ✅ |
| gradient | white / gradient.brand at t=1 | `#FFFFFF` | `#3B82F6` | 3.68 | ❌ | ✅ |
| gradient | #DBEAFE (code blueLight) / gradient end | `#DBEAFE` | `#3B82F6` | 3.01 | ❌ | ✅ |
| fill | white / statusFill.success | `#FFFFFF` | `#047857` | 5.48 | ✅ | ✅ |
| fill | white / statusFill.error | `#FFFFFF` | `#DC2626` | 4.83 | ✅ | ✅ |
| fill | white / #10B981 (old success fill) | `#FFFFFF` | `#10B981` | 2.54 | ❌ | ❌ |

<!-- pairs below target for their intended use: 15 -->

### Итог по контрасту

| Пара | Статус | Что делаем |
|---|---|---|
| Белый мелкий текст на конце градиента (t > 0.5, до 3.68:1) | ❌ для мелкого текста | Правило 1: мелкий текст — в зоне t ≤ 0.5. Прототипы Analytics это соблюдают |
| `#DBEAFE` на градиенте (сейчас «Keçən həftə» на Home) | ❌ 3.01 | Заменить на белый (`text.onAccent`) |
| `text.tertiary` dark `#6A7282` | ❌ 3.03–4.16 | Только disabled/декор; подписи — `text.secondary` |
| `text.tertiary` light `#9CA3AF` | ❌ 2.31–2.54 | Только disabled |
| light `text.secondary` на `surfaceRaised` | ❌ 4.39 | Правило 6 |
| Белый на `#10B981` (старая зелёная кнопка регистрации) | ❌ 2.54 | `statusFill.success #047857` или кнопка брендом |
| `chart.barDimmed`, `border.strong` | ❌ < 3:1 | Сознательно, см. правило 7. Рамки полей: граница поля опознаётся по заливке, подписи и placeholder. **Известное ограничение:** заливка поля `#1E2939` на фоне `#030712` — 1.4:1. Так делают почти все тёмные интерфейсы, но строго по 1.4.11 это не проходит |
| Все пары `text.primary` / `text.secondary` / `text.accent` / `status.*` на фонах своей темы | ✅ | — |

## 3. Что в коде сейчас расходится с токенами (для Ivan)

Код не правила, это только список. [наблюдение] — по чтению `apps/mobile/lib` на 28.11.2026.

| # | Где в коде | Сейчас | По токенам | Почему |
|---|---|---|---|---|
| T-01 | `app_theme.dart` `dark.scaffoldBackgroundColor` | `#000000` | `color.dark.bg.screen #030712` | Два источника цвета (R-17). Стандартные виджеты Material берут цвета из `AppTheme` |
| T-02 | `app_theme.dart` `dark.colorScheme.surface` | `#0A0A0A` | `bg.surface #101828` | R-17 |
| T-03 | `app_theme.dart` `colorScheme.primary` (обе темы) | `#3B82F6` | `accent.fill #1A56DB` | Белый на `#3B82F6` = 3.68:1 (кнопки Material, FilledButton, Switch) |
| T-04 | `app_theme.dart` `colorScheme.secondary` | `#06B6D4` (cyan) | удалить / = `accent.fill` | D-26: единственный акцент — бренд |
| T-05 | `app_theme.dart` `colorScheme.error` | `#EF4444` | dark `#FF6467`, light `#B91C1C` | AA на `surfaceRaised` |
| T-06 | `app_theme.dart` input dark | fill `#1F2937`, border `#374151` | fill `bg.surfaceRaised #1E2939`, border `border.strong #364153` | R-17 |
| T-07 | `app_theme.dart` `light.colorScheme.surface` | `#F9FAFB` | `bg.surface #FFFFFF` | Совпадение с `AppColors.lightSurface`. Нужно решение: в light поля белые с рамкой (как сейчас) или серые `surfaceRaised`. В токенах — `surfaceRaised` [решение A], можно вернуть белые |
| T-08 | `colors.dart` `weeklyGradient` | `#2B7FFF → #0092B8` | `gradient.brand` | D-26 |
| T-09 | `colors.dart` `fabGradient` | 3 стопа `#60A5FA / #3B82F6 / #1D4ED8` | группа `fab` | FB-16, выбор Tural 23.12.2026 |
| T-10 | `auth_gradients.dart` `blue / purple / green` | `#155DFC→#00B8DB`, `#7F22FE→#615FFF`, `#00BC7D→#00D5BE` | `gradient.brand` для всех шагов. Финальный «успех» — `statusFill.success` или бренд | D-26, контраст (белый на зелёном 1.9–2.5:1) |
| T-11 | `colors.dart` `proFabGradient` (amber) | есть | `fab.pro` (предварительно) | FB-16. D-25: Pro отложен; Q-08 открыт |
| T-12 | `colors.dart` `calendarSelectedBg` | `#155DFC` | `accent.fill #1A56DB` | Один синий бренда |
| T-13 | `colors.dart` `weekdayLabel` | `#6A7282` | `text.secondary #99A1AF` | 3.67:1 на карточке, не AA |
| T-14 | `colors.dart` `blueLight` как текст на градиенте (`weekly_stats_card`) | `#DBEAFE` | `text.onAccent #FFFFFF` | 3.01:1 на конце градиента |
| T-15 | `colors.dart` `red500`, `weekendText` | `#FB2C36`, `#FF637E` | `status.error` (dark `#FF6467`) | Один красный на тему. Для выходных отдельного токена нет; если нужен — скажите, заведу `calendar.weekend` |
| T-16 | `colors.dart` `callGreen` | `#00D492` | `status.success #10B981` | Один зелёный; «Zəng et» — это действие, а не успех, ему подходит `text.accent` (см. P-7) |
| T-17 | `colors.dart` `accentBlue` в light | `blue600 #2563EB` | `text.accent #1A56DB` | Бренд: «#1A56DB — text on light» |
| T-18 | `colors.dart` `avatarPlaceholder` | `#E5E7EB` в обеих темах | `bg.surfaceRaised` своей темы | R-12: светлое пятно в тёмной теме |
| T-19 | Статусы в light | те же, что в dark (`#10B981`, `#F59E0B`) | `#047857`, `#B45309`, `#B91C1C` | Не проходят AA на белом |
| T-20 | Тени в light | чёрные 20–30% (`0x33`, `0x4D`) | `shadow.card.light`, `shadow.cardRaised.light` | Тяжело на белом |
| T-21 | `text_styles.dart` | `GoogleFonts.inter` (загрузка из сети), `pubspec fonts: []` | Inter в `assets/fonts` | Офлайн и первый запуск; D-27 |
| T-22 | `text_styles.dart` `smallButton` | 12/18 | `labelSmStrong` 12/16 | Мелочь, свести к одному стилю |
| T-23 | `text_styles.dart` | нет | `titleXl` 24/32 (заголовок вкладки) | Новый токен для Analytics и остальных вкладок |
| T-24 | Радиус 14 (`weekly_stats_card` внутренняя плитка, кнопки `appointment_card`) | 14 | `md 12` или `lg 16` | Вне шкалы |
| T-25 | Touch targets: `_RoundIconButton` 38, ⋮ 17, `_ActionButton` ~34, `_AddButton` ~30 | < 44 | `size.touchTargetMin 44` | R-21 |
| T-26 | В `features/**` 107 мест с `Color(0x…)` напрямую | — | Через `AppColors` / `context.*`, сгенерированные из токенов | Иначе токены не дойдут до экранов |

Предложение для Ivan по процессу (не обязательно сейчас): генерировать `output/tokens.dart` из `tokens.json` (скрипт или Style Dictionary), а `AppColors` и `AppTextStyles` сделать тонкой обёрткой над ним.

## 4. 💡 Предложения (вне задачи E0-08, решение — Tural через Nigar)

| # | 💡 Предложение | Почему | Стоимость | Риск |
|---|---|---|---|---|
| P-6 | Подписи нижней навигации: 9 → 11 px (`micro`) и показывать у всех вкладок, а не только у активной | 9 px меньше минимума HIG для tab bar (10 pt). Подписи у всех вкладок рекомендуют HIG и Material 3 (см. P-5 в аудите) | Низкая | Нужно проверить, что «Analitika» / «Аналитика» влезают в ширину вкладки (≈ 62 px) |
| P-7 | «Zəng et» в Calendar — синий (`text.accent`), а не зелёный | D-26: зелёный только для успеха. Звонок — действие | Низкая | Нет |

## 5. Противоречия — для `open-questions.md` (пишет Nigar)

1. **Вес вордмарка.** `BRAND_GUIDELINES.md` §3: «Logo/Wordmark — 700 (Bold)», шрифт вордмарка не назван. Бренд-кит `docs/brand/sheasy-brand-kit.html` и мой промпт: Bricolage Grotesque **800**. В `decisions.md` у D-27 стоит «BRAND_GUIDELINES — да», но в самом файле Bricolage не упоминается. В токенах — 800 (по D-27 и бренд-киту).
2. **Тёмная тема в `BRAND_GUIDELINES.md` §2** — всё ещё `#111827 / #1F2937 / #F9FAFB`. По D-26 — `#030712 / #101828 / #1E2939`. Документ нужно обновить (E0-07).
3. **Статусные цвета в `BRAND_GUIDELINES.md`** (`#10B981 / #F59E0B / #EF4444`) в светлой теме не проходят AA. В токенах для light — тёмные оттенки. Нужно «ок» на то, что это не нарушение бренда.
