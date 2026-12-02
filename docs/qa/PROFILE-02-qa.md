# QA-вердикт: PROFILE-02: публичный slug, `PUT /v1/me/profile/slug`, `GET /v1/me/profile/slug-availability`, резолвер старых slug (PR #59)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/rufat`, ветка `feat/PROFILE-02`. Фича: Rufat; Leyla ✅ после F-1…F-4, F-7 (`docs/security/PROFILE-02-review.md`), запрет DELETE в `business_slugs` — `f2f3877`. QA-тесты: `96c12ef`. Этот отчёт: следующий коммит.
CI: на `f2f3877` run 46862197340: 920 тестов, зелёный. На `96c12ef` run 46863877202: **985 тестов, 0 упавших, 4 пропущены** (`@Disabled`; 920 + 65 новых QA), `conclusion = success` (наблюдаемо через `gh api`, лог job).
Как проверял: задача `specs/tasks/R1/PROFILE-02-slug.md`, решения D-75 (по F-7) и D-77 (бренд-токены, формулировка — `docs/SECURITY.md` «Public slug»), отчёт Leyla, код `SlugService`, `TextFold`, `ChangeSlugRequest`, `MeController`, триггеры `business_slugs` в `V1__baseline.sql`, все тесты Rufat. Локально не запускал: Maven Central закрыт, тесты скомпилировал и прогнал CI. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC, кроме переносимого HTTP-AC публичного эндпоинта (BOOKING-01), покрыты тестами, CI зелёный на 96c12ef.
Дефектов, нарушающих AC, нет. Есть продуктовая находка по бренд-токенам (ложные блокировки) — решение за Nigar/Tural.
```

## AC → тест

Тесты Rufat: `SlugApiTest` (59), `SlugReservedConfigTest`, `TextFoldTest`, `SchemaMigrationTest`. Тесты QA: `SlugQaBoundaryTest` (65, integration).

**Validation**
- [x] `ab`, `-aynur`, `aynur-`, `ay--nur`, `aynur_1`, 31 символ (+ `" aynur"`, `""`) → 400 `SLUG_INVALID`, availability `invalid` (`invalidFormatIsSlugInvalid`); `12`, `a-`, `-1-`, `a--1` (`twoCharactersOrBadHyphensAreInvalid`, QA).
- [x] `Aynur-Nails…` хранится в нижнем регистре (`slugIsStoredLowerCased`).
- [x] `blog`, `usta` → 400 `SLUG_RESERVED` (`reservedWordsAndPrefixesAreSlugReserved`).
- [x] `kapitalbank`, `rasmi`, `sheasy-support`, `support-team` → 400 `SLUG_RESERVED`, availability `reserved` (там же).
- [x] «Sheasy Team» → случайный slug остаётся (`tooShortOrReservedByPrefixNameKeepsTheRandomSlug`).

**Core Logic**
- [x] Ручная смена → одно событие `slug.changed {}`; регенерация по имени событий не пишет (`manualChangeWritesOneEvent…`, `azerbaijaniNameOnAFreshAccount…`; QA: `aLongBase…` проверяет 0 событий).
- [x] «Aynur Məmmədova» → `aynur-memmedova`, `source=name`, `slug_customized=false` (`azerbaijaniNameOnAFreshAccount…`).
- [x] «Айнур Мамедова» → `aynur-mamedova` (`russianNameIsTransliterated`).
- [x] Занят → `aynur-memmedova-2` (`takenNameSlugGetsANumberSuffix`).
- [x] Повторная смена имени slug не меняет (`secondNameChangeKeepsTheNameSlug`, также по F-7 `nameShapedLikeARandomSlug…`).
- [x] «Əə» → случайный slug остаётся (`tooShortOrReserved…`).
- [ ] → **перенос в BOOKING-01** (не дефект): «`GET /v1/public/masters/aynur-memmedova` возвращает `slug = aynur-nails`». Публичного эндпоинта ещё нет. Резолвер проверен напрямую: старые `aynur-memmedova`, `AYNUR-MEMMEDOVA`, случайный и текущий → тот же бизнес, текущий slug `aynur-nails` (`manualChangeWritesOneEventAndOldSlugsKeepResolving`). HTTP-проверку закрыть в QA BOOKING-01.
- [x] Свой текущий slug в availability → `available=true, reason=null` (`ownCurrentSlugAndAFreeSlugAreAvailable`); свой исторический → `true` по D-75 (`masterMaySwitchBack…`).

**Error Handling**
- [x] Текущий и исторический slug другого мастера → 409 `SLUG_TAKEN`, availability `taken` (`currentAndHistoricalSlugsOfAnotherMasterAreTaken`).
- [x] Slug удалённого аккаунта → 409, резолвер → 404 `MASTER_NOT_FOUND` (`slugOfADeletedAccountStaysTaken…`).
- [x] 4-я смена за 30 дней → 429 `SLUG_CHANGE_LIMIT` с `Retry-After` (`fourthChangeWithinThirtyDays…`; QA: точное значение, см. ниже).
- [x] 31-я проверка за минуту → 429 `RATE_LIMITED`, `Retry-After` 1–60, другой мастер не задет (`thirtyFirstAvailabilityCheck…`).

**Security**
- [x] Исторический slug не достаётся другому мастеру (`currentAndHistorical…`); в БД: PK по `slug`, триггер запрета переназначения и запрета DELETE (`SchemaMigrationTest`).
- [x] Два параллельных PUT одного slug → ровно один 200 и один 409 (`twoParallelPuts…`).
- [x] В логе CI нет имён из тестов (`Aynur`, `Щёкина`, `Lash` — 0 совпадений, наблюдаемо); тела ошибок проверяются по `ErrorResponse` без stack trace (хелпер `error`).

**API Contract**
- [x] Ответы проверяются по `MeResponse` и `SlugAvailabilityResponse` (OpenAPI 0.5.0) во всех тестах (`SpecSchemaContract`).

## Граничные кейсы из запроса Nigar

Все строки наблюдаемы: CI run 46863877202 зелёный.

| Кейс | Результат | Тест |
|---|---|---|
| ровно 3 и 30 символов | `a-1`, `123`, `1-2` → 200, у второго мастера `taken`; 30 символов → 200 | `threeCharacterSlugsAndDigitsOnlyAreValid` (QA), `thirtyCharactersAreValid` (Rufat) |
| только цифры `123` | валиден через PUT и availability; `{"slug":123}` (число) → 400 `VALIDATION_ERROR` | QA; Rufat `missingNullOrNonString…` |
| база 29 и 30 символов + `-99` | `-2…-98` заняты → `<первые 27>-99`, ровно 30 символов | `aLongBaseGetsSuffixMinus99…` (QA) |
| все `-2…-99` заняты | slug остаётся случайным, новой строки в `business_slugs` нет, событий нет | там же |
| обрезка оканчивается на `-` | `<26 букв>-abc`: при `-10` обрезка даёт `<26>-`, дефис снимается → `<26>-10` | `aCutEndingInAHyphenIsTrimmedBeforeTheSuffix` (QA) |
| имя без латиницы/кириллицы | «李娜», «ნინო», «Ə'-.», «Ъь» → случайный slug остаётся | `aNameWithoutTransliterableLetters…` (QA) |
| имя из эмодзи / спецсимволов / с цифрой | «💅 Nails», «!!!», «Aynur 2» → 400 `VALIDATION_ERROR` (правило имени PROFILE-01), slug не меняется | `emojiDigitsOrSymbolsInTheName…` (QA) |
| смешанное AZ+RU, `ё`, `щ`, `ъ`, `İ` | «Aynur Щёкина» → `aynur-shchyokina`; «Щёкина Подъячева» → `shchyokina-podyacheva`; «Gülnarə Объёмова» → `gulnare-obyomova`; «İlahə Şükürova» → `ilahe-sukurova`; «ЁЩЪ Ağa» → `yoshch-aga`; «O'Neil Ayan» → `o-neil-ayan` | `mixedAzerbaijaniAndRussianNames…` (QA) |
| смена на свой исторический slug | 200 и считается сменой (3 события, 4-я → 429) | `masterMaySwitchBack…` (Rufat) |
| лимит 3 смены, 4-я → 429, `Retry-After` | смены на днях 0/10/20, на 25-й → 429, `Retry-After` в границах, вычисленных из `occurred_at` в БД и часов до/после запроса (≈ 5 дней, в секундах); за 3 с до конца окна → 429 с `Retry-After` 1–3; после → 200; окно скользящее: следующая смена ждёт до дня 40 (≈ 9 дней). 429 не меняет slug и не пишет событие | `theLimitIsARollingWindowAndRetryAfterIsExactInSeconds` (QA) |
| отказы не тратят лимит | 409, 400 invalid, 400 reserved, no-op, регенерация по имени не считаются; 3 ручные → 200, 4-я → 429 | `refusedAttemptsNoOpsAndNameRegeneration…` (QA) |
| availability: регистр и пробелы | `UPPER` своего → `available`, чужого → `taken`, `BLOG` → `reserved`; `" x"`, `"x "`, `"ay nur"`, `"\tx"` → `invalid` (пробелы не обрезаются, в ответе echo в нижнем регистре); PUT с пробелом → 400 `SLUG_INVALID` | `availabilityLowerCasesButDoesNotTrim` (QA) |
| бренд-токены на границах | `asheasy`, `sheasyb`, `xbirbanky`, `s-h-e-a-s-y`, `kapitalbankaz`, `a-kapitalbank`, `b1rpay`, `kapita1bank`, `sh3a5y`, `bi-rp-ay`, `birpay1`, `k4pit4lb4nk`, `she4sy-nails` → reserved | `brandTokensAreReservedAnywhere…` (QA) |
| reserved только целиком | `pay-studio`, `paylas`, `payiz-nails`, `bankir`, `kapital-studio`, `blogger`, `admins`, `supporter`, `usta-aynur`, `api-nails`, `helpme`, `she-nails`, `easy-lash`, `lash-studio`, `aynur-easy` → не reserved; `pay-studio-…`, `kapital-nails-…` через PUT → 200 | `reservedWordsBlockOnlyAsAWholeSlug`, `reservedWholeWordsArePassable…` (QA) |

## Находка для продукта: ложные блокировки бренд-токенами (D-77)

Токен ищется в «скелете» без дефисов, поэтому он срабатывает на стыке слов. Блокируются (наблюдаемо, PUT → 400 `SLUG_RESERVED`; тест `realNamesBlockedByBrandTokensAcrossWords` фиксирует это как текущее правило):

- **`sheasy` = …sh + easy…**: `lash-easy`, `brow-lash-easy`, `polish-easy`, `fresh-easy` (также `brush-easy`, `wash-easy`, `cash-easy`). Самый вероятный случай: lash- и nail-мастера — наша целевая аудитория, а «Lash Easy» — типичное название студии. Имя «Lash Easy» тоже не даёт slug из имени: остаётся случайный (`aNameThatContainsABrandToken…`).
- **`sheasy` = …she + asy…**: `ayshe-asya` (Ayşə, набранная латиницей через `sh`, + Asya).
- **`birpay` / `birbank` = …bir + pay…/bank…**: мужские имена на `-bir` (Sabir, Cabir, Kəbir, Babir) + слово на `pay`/`bank`: `sabir-payizova`, `cabir-paytaxt`, `kebir-bank`. Также AZ «bir» («один») + `pay…`. Насколько часты такие фамилии (Payızov/Payızova), не проверял — допущение.
- Для `kapitalbank` реальных ложных срабатываний не нашёл.

Что видит мастер: «адрес занят/запрещён» без объяснения, при регистрации — случайный `usta-xxxxxx` вместо имени. Варианты для Nigar (решение по бренду — у Tural): (а) оставить как есть, но дать понятный текст в UI-28 («содержит защищённое слово») и подсказку; (б) искать токен только внутри одного слова или с началом на границе слова — Leyla должна оценить риск `lash-easy` ≈ `sheasy`.

## Дефекты

Нет (по AC).

## Не проверено

- **HTTP-AC публичного эндпоинта** — перенос в BOOKING-01 (см. выше).
- **Локальный прогон** — Maven Central закрыт; только CI (наблюдаемо зелёный).
- **`Retry-After` до секунды при замороженных часах** — `TestClock` идёт в реальном времени; значение проверено в точных границах `[до запроса, после запроса]` от `occurred_at` в БД.
- **Имена в NFD** (буквы с отдельным комбинирующим знаком, бывает при копировании с macOS) — `\p{M}` не проходит правило имени PROFILE-01, это вне PROFILE-02.
- **Free vs Pro, light/dark, AZ/RU/EN, без сети** — задача только backend, правила одинаковы для Free и Pro; UI будет в UI-28.

## В бэклог (не блокирует)

1. Nigar / Tural: решение по ложным блокировкам бренд-токенов (раздел выше).
2. Leyla (инфосек): скелет не покрывает `7→t`, `8→b`, `6→b` (`kapi7albank`, `8irbank` проходят) и опечатки-двойники `sheeasy`, `she-easy` (проходят; не проверялись тестом, вывод из правила скелета). По `docs/SECURITY.md` это вне определённого правила; оценить, нужно ли расширять.
3. Rufat: `reserveRandom` не проверяет reserved — `usta-sheasy`/`usta-birpay` теоретически могут выпасть случайно (вероятность ~1 к 2 млрд на регистрацию). Можно добавить `isReserved` в цикл попыток.
4. Rufat: устаревший комментарий в `IntegrationTest.createBusiness` («8 символов — не still random»): после F-7 «ещё случайный» = `source='random'`, а хелпер пишет `random`, значит смена имени у таких бизнесов регенерирует slug. Тесты зелёные, но комментарий вводит в заблуждение.
5. Ivan (mobile): API не обрезает пробелы в slug (`" aynur"` → `invalid`) — в UI-28 делать trim до запроса; показывать нормализованное значение из ответа availability.
6. Sergei (аналитик): availability отражает в ответе вход любой длины (`maxLength: 30` у параметра не применяется) — либо 400 на > 30, либо зафиксировать в OpenAPI.

## Чеклист для Tural (3–5 мин, на телефоне)

Экрана пока нет: эта задача только backend. Ручная проверка будет вместе с экраном «ссылка» (UI-28). Тогда:

1. Зарегистрируй новый аккаунт и впиши имя «Aynur Məmmədova» → ссылка стала `sheasy.az/aynur-memmedova`, буквы ə превратились в e.
2. Со второго аккаунта впиши то же имя → ссылка `…/aynur-memmedova-2`.
3. На экране «ссылка» набери `Aynur-Nails` → приложение показывает `aynur-nails` маленькими буквами и «свободно»; сохрани → старая ссылка `…/aynur-memmedova` в браузере всё ещё открывает твою страницу (когда будет BOOKING-01).
4. Набери `blog`, `sheasy-team`, `lash-easy` → «нельзя использовать», понятный текст на азербайджанском, не обрезан.
5. Со второго аккаунта набери `aynur-memmedova` (старая ссылка первого) → «занято».
6. Поменяй ссылку ещё 2 раза → 4-я смена не проходит, видно, когда можно снова (примерно через 30 дней), без технических кодов.
7. Без интернета попробуй сохранить ссылку → понятное сообщение, приложение не падает.
8. Экран в тёмной теме и на RU/EN → длинная ссылка в 30 символов помещается или переносится аккуратно.
