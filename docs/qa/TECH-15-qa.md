# QA-вердикт: TECH-15: бренд-токены в slug по словам (D-78, D-79), PR #67

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/rufat`, ветка `fix/TECH-15-brand-tokens`, голова до QA — `a715d85` (CI run 46876993837: 1058 тестов, зелёный). Leyla ⚠️ → правило D-79 (`docs/security/TECH-15-review.md`).
Как проверял: код `SlugService.isReserved`/`hasBrandToken`, `TextFold`, тесты `SlugQaBoundaryTest`, `SlugApiTest`. Локально не запускал (нет Docker и Maven Central), прогон — CI этого коммита (результат в PR #67). Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке.
Все кейсы из D-78/D-79 закреплены тестами. Дефектов нет. Ложные блокировки правилом 3 — редкие, без частых AZ/RU имён; закреплены как принятая цена D-79.
```

## Правило (D-78, D-79) → код

Токены `sheasy, birbank, kapitalbank, birpay`, цифры нормализуются (`0→o, 3→e, 4→a, 5→s, 1→i|l`). Блок, если:
1. токен внутри одного слова;
2. склейка двух и более соседних целых слов = токен;
3. такая склейка = токен + один символ в начале или в конце.

Код `hasBrandToken` реализует ровно это: склейка всегда начинается и кончается на границе слова, длина `token+1`, `startsWith`/`endsWith`.

## Кейсы → тест

Разрешены (`isReserved == false`; для имён ещё и `PUT` 200):
- [x] `lash-easy`, `brow-lash-easy`, `polish-easy`, `fresh-easy`, `ayshe-asya`, `sabir-payizova`, `cabir-paytaxt`, `kebir-bank`, `sabir-bank`, `sabir-pay`, `lash-easy-2` — `realNamesAcrossWordsAreNotBrandTokens` (+ `PUT` 200).
- [x] `akapital-banka` (принятый риск, +2 символа) — `reservedWordsBlockOnlyAsAWholeSlug`.
- [x] Имя «Lash Easy» → slug `lash-easy` — `aNameWithABrandTokenOnlyAcrossWordsGetsItsSlug`.

Заблокированы (400 `SLUG_RESERVED` или `isReserved == true`):
- [x] `official-sheasy`, `sheasyaz`, `kapital-bank`, `bir-bank`, `she4sy`, `kap1talbank` — `SlugApiTest.reservedWordsAndPrefixesAreSlugReserved` (HTTP 400 + availability `reserved`).
- [x] `she-asy`, `sh-e-asy`, `bi-rp-ay` — `brandTokensAreReservedAnywhereIncludingBoundaries`.
- [x] `kapital-banka`, `akapital-bank`, `ashe-asy`, `kapital-bank1`, `kapit-albanka`, `she-asya` — там же (блок D-79).

## Поиск новых ложных блокировок правилом 3

Метод: правило 3 срабатывает, только если крайнее слово склейки — кусок токена плюс одна буква. Перебрал все такие разбиения четырёх токенов и сверил с AZ/RU именами и словами (с учётом `TextFold`: AZ `ş→s`, `ə→e`, поэтому AZ-имена «Kəbir», «Səbir», «Cabir» дают 2+ буквы перед `bir` и не блокируются; `sh` дают только латиница и RU `ш`).

Итог: **частых AZ/RU имён мастеров в этом классе не нашёл.** Пограничные случаи, которые правило 3 теперь блокирует (закреплены тестом `namesThatAreABrandTokenPlusOneLetterAcrossWordsAreBlocked`, как принятая цена D-79):

| Slug | Откуда | Насколько реально |
|---|---|---|
| `ash-easy` | EN «Ash Easy» (ash blond — оттенок окрашивания) | низко-средне |
| `abir-pay`, `abir-bank` | имя Abir (араб.), редкое в AZ | низко |
| `bir-payi` | AZ «bir payı» («одна доля») | низко |
| `bir-banka` | AZ «bir banka»/RU «банка» | низко |

`kapital-banki` (AZ «Kapital Bankı») тоже блокируется — это истинный блок, бренд.

## Дефекты

Нет.

## Не проверено

- Локальный прогон: нет Docker/Maven, полагаюсь на CI.
- Пользовательского поведения на телефоне задача не меняет (только серверное правило), чеклист для Tural — один короткий сценарий ниже.

## В бэклог (не блокирует)

- Если мастер пожалуется на `ash-easy`-подобный блок — путь только через смену правила (решение Nigar/Tural), тест выше упадёт осознанно.

## Чеклист для Tural (2 мин, на телефоне)

1. Профиль → поменяй имя на «Lash Easy» на свежем аккаунте → ссылка `sheasy.az/lash-easy`.
2. Настройка ссылки → введи `kapital-bank` → «недоступно», сохранить нельзя.
3. Введи `kapital-banka` → тоже «недоступно».
4. Введи `sabir-pay` → доступно, сохраняется.
