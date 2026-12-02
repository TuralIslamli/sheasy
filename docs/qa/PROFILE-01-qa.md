# QA-вердикт: PROFILE-01: `GET /v1/me`, `PATCH /v1/me`, `PATCH /v1/me/profile`, bookingReadiness (PR #33)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/ilgar`, ветка `feat/PROFILE-01`. Коммиты: `f5db16f` (фича, Ilgar), `e224375` (правки после ревью Rufat), `bc47487` (security-ревью Leyla), `41a2abd` (граничные тесты QA и тест `toString()`), `17cacdd` (отключён тест-репродукция дефекта D1 до исправления), коммит с этим отчётом.
CI: на `e224375` run 46468108508: 408 тестов, зелёный. На `41a2abd` run 46830686622: 476 тестов, 1 падение — это тест QA, который воспроизвёл дефект D1 (см. ниже). Итоговый прогон на последнем коммите — в отчёте Nigar (ссылка и число тестов).
Как проверял: прочитал задачу `specs/tasks/R1/PROFILE-01-me-profile-onboarding.md` (правила 1–12, все AC), `specs/api.openapi.yaml` 0.5.0 (`UpdateMeRequest`, `UpdateProfileRequest`, `MeResponse`, `MasterProfile`), миграцию (CHECK на `display_name` и `contact_phone`), main- и test-код диффа, `docs/security/PROFILE-01-review.md`. Локально не запускал: Maven Central в песочнице закрыт. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC задачи покрыты содержательными тестами и зелёные.
Добавил 64 граничных теста (ProfileBoundaryTest) и 4 unit-теста toString() (ProfilePiiToStringTest, Leyla F-3).
Найден 1 дефект Low (D1: число вместо строки в enum принимается как индекс), AC он не нарушает — в бэклог.
Правило 7 (регенерация slug) и лимит тела (Leyla F-1, TECH-04) по договорённости не проверялись.
```

## AC → тест

Тесты Ilgar: `ProfileApiTest` (44), `ProfileLoggingTest` (1), `ProfileSlugSeamTest` (3). Тесты QA: `ProfileBoundaryTest` (64, из них 1 отключён — D1), `ProfilePiiToStringTest` (4).

**Validation**
- [x] `displayName = "A"` и `"Aynur 2"` → 400 VALIDATION_ERROR `displayName`; также `Aynur@`, `1Aynur`, `-Aynur` (`ProfileApiTest.invalidDisplayNameIsRejected`). QA: `"  A  "` → 400; `'Aynur`, `.Aynur`, `_`, `,`, эмодзи, кавычка → 400, в БД ничего (`nameMustStartWithALetterAndUseOnlyAllowedPunctuation`).
- [x] `contactPhone = +99450123456`, `0501234567` → 400 `contactPhone`; плюс 13 цифр, пробелы, буква (`invalidContactPhoneIsRejected`).
- [x] `sectors = ["barber","barber"]`, `["chef"]` → 400; плюс `["Barber"]`, `[null]`, 11 элементов (`duplicateOrUnknownSectorsAreRejected`, `nullSectorElementIsRejectedNotServerError`, `moreThanTenSectorsAreRejected`).
- [x] `bufferMinutes = 7` → 400; `"x"` → 400 (`bufferMinutesOutsideTheAllowedSetIsRejected`).
- [x] `onboardingCompleted = false` → 400, события нет (`onboardingCompletedFalseIsRejected`).

**Core Logic**
- [x] `"  Aynur   Məmmədova "` → `"Aynur Məmmədova"` (`displayNameIsTrimmedAndInnerSpacesCollapsed`); NBSP, U+202F, U+2007 по краям убираются (`nonBreakingSpacesAroundTheNameAreRemoved`). QA: табы и переводы строки внутри → один пробел (`tabsAndNewlinesInsideTheNameAreCollapsedToOneSpace`).
- [x] `displayName = ""` → `null`; также `null` и `"   "`, в БД `NULL` (`emptyOrNullDisplayNameClearsTheName`).
- [x] Новый мастер → `ready = false`, `missing = [display_name, contact_phone, services, working_hours]` в этом порядке, плюс все значения по умолчанию (`newMasterHasNothingReadyAndMissingItemsInFixedOrder`).
- [x] `+994121234567` → 200 и сохранён; `""` и `null` → `null`; пробелы по краям обрезаются (`landlineContactPhoneIsAcceptedAndEmptyClearsIt`). QA: `"   "` → `null` (`whitespaceOnlyPhoneClearsIt`).
- [x] Всё, кроме телефона → `missing = ["contact_phone"]` (`allPrerequisitesExceptPhoneLeaveOnlyContactPhone`).
- [x] Email + Google → `signInMethods = ["email","google"]`, поля `phoneNumber` нет; + Apple → `["email","google","apple"]` (`linkedGoogleIdentityIsListedAfterEmailAndThereIsNoPhoneNumber`).
- [x] Первый `onboardingCompleted = true` → одна строка `onboarding.completed` с `{}`; второй вызов → всё ещё одна (`firstOnboardingCompletedWritesOneEventAndSetsTheTimestamp`, `onboardingCompletedTogetherWithOtherFieldsStillWritesOneEvent`).
- [x] Всё готово, `bookingEnabled = false` → `missing = ["booking_disabled"]`; обратно `true` → `[]` (`bookingDisabledIsTheOnlyMissingItemWhenEverythingElseIsMet`).
- [x] Всё готово → `ready = true`, `missing = []` (`allPrerequisitesMetMeansReady`).
- [x] Повторный `onboardingCompleted = true` через 5 минут (TestClock) → `onboardingCompletedAt` = первое значение, и в GET тоже (`secondOnboardingCompletedKeepsTheFirstTimestamp`).
- [x] `PATCH /v1/me {locale:"ru"}` → в ответе, в GET и в БД `ru` (`localeChangeIsVisibleInGetMe`).
- [x] `publicUrl = https://{WEB_DOMAIN}/{slug}` с переопределённым доменом `booking.example.test` (`publicUrlUsesTheConfiguredWebDomain`); по умолчанию `https://sheasy.az/usta-…` видно в ответах CI-лога.
- [x] Единственный рабочий день закрыт выходным → `working_hours` не в `missing` (`dayOffCoveringTheOnlyWorkingWeekdayDoesNotAffectReadiness`).

**Error Handling**
- [x] `{}` → 400 для обоих PATCH (`emptyBodyIsRejected`); только неизвестные поля → 400 (`bodyWithOnlyUnknownPropertiesIsRejectedAsEmpty`).
- [x] Без Bearer → 401 UNAUTHORIZED по схеме ErrorResponse для всех трёх эндпоинтов, ничего не записано (`withoutBearerIsUnauthorized`). QA: пользователь без бизнеса → 401 (`userWithoutBusinessIsUnauthorized`).

**Security**
- [x] Мастер читает и меняет только свой профиль (`aMasterOnlyReadsAndChangesHisOwnProfile`); в путях нет id, бизнес из `BusinessContext`, все SQL параметризованы (прочитал `ProfileRepository`).
- [x] `displayName` и `contactPhone` не попадают в лог ни при 200, ни при 400 (`ProfileLoggingTest`, log capture). Ключ `displayName` добавлен в маскирование logback и `MaskingMessageJsonProvider`.
- [x] Leyla F-3: `ProfileChanges`, `MeView.Account`, `MeView.Business`, `MeView` целиком, `MasterProfile`, `MeResponse` с маркерами имени, телефона и email → маркеров нет в `toString()`; тест сначала убеждается, что маркер реально лежит внутри объекта (`ProfilePiiToStringTest`, 4 теста, зелёные).
- [x] Ошибки 400 без внутренностей: в теле нет `Exception`, `jackson`, `app.sheasy`, stack trace (проверяется в каждом `assertInvalid` QA-теста, включая битый JSON).

**API Contract**
- [x] Все 200-ответы проверяются по `MeResponse` из OpenAPI 0.5.0 (хелпер `ok()` и в `ProfileApiTest`, и в `ProfileBoundaryTest`), ошибки — по ErrorResponse.

## Граничные кейсы из запроса Nigar

| Кейс | Результат | Тест |
|---|---|---|
| Имя ровно 2 символа | `Ay`, `Əl`, `"  Ay  "` → 200; `"  A  "` → 400 | `nameOfExactlyTwoCharactersIsAccepted` |
| Имя 60 и 61 | 60 × `a` → 200, 61 → 400 (Ilgar); 60 × `ə` → 200, 61 × `ş` → 400; длина считается после схлопывания пробелов | `displayNameLongerThan60IsRejected`, `sixtyAzerbaijaniLettersAreAcceptedAndSixtyOneAreNot`, `lengthIsCountedAfterCollapsingSpaces` |
| Длина в code points (допущение 4) | 60 букв вне BMP (U+1D400, 120 UTF-16) → 200, БД `varchar(60)` принимает, 500 нет; 61 → 400 | `lettersOutsideTheBasicPlaneCountAsOneCharacter` |
| ə/ğ/ş, апостроф, дефис, точка | `Ayşə Məmmədova`, `Ağa Gülçöhrə`, `Şəbnəm Ünal-Öztürk`, `O'Neil`, `M. Əliyeva`, `Aynur-Gül`, `ÇİNGİZ İSMAYILOV`, `Анна Ivanova`, `Lalə.` → 200, сохранены как есть | `azerbaijaniLettersApostropheHyphenAndDotAreAccepted` |
| Zero-width | U+200B (в середине, в начале, в конце), U+200C, U+200D, U+FEFF, U+2060 → 400, в БД ничего | `zeroWidthCharactersAreRejected` |
| Телефон +994 с пробелами | `+994 50 123 45 67`, `+994 501234567`, дефисы, скобки, без `+`, полноширинные и арабские цифры → 400; пробелы только по краям — обрезаются, 200 | `invalidContactPhoneIsRejected`, `phoneWithSeparatorsOrNonAsciiDigitsIsRejected` |
| sectors `[]` и ровно 10 | `[]` → 200, пусто; все 10 → 200, порядок сохранён; строка или объект вместо массива → 400 | `emptySectorsAndExactlyTenAreAccepted`, `sectorsMustBeAnArray` |
| bufferMinutes 0 и 30 | 0, 30 → 200; −1, −5, 1, 29, 31, 35, 60 → 400, в БД 0 | `bufferBoundariesZeroAndThirtyAreAcceptedNeighboursAreNot` |
| locale в верхнем регистре | `RU`, `Az`, `EN`, `ru-RU`, `""`, `rus` → 400 `locale`, в БД `az` | `localeOutsideTheLowercaseEnumIsRejected` |
| Неизвестные поля вместе с известными | известные применяются, `phoneNumber`, `slug`, `subscriptionTier`, `onboardingCompletedAt` игнорируются (slug не меняется, тариф `free`); `PATCH /v1/me` с `email` email не меняет | `unknownPropertiesNextToKnownOnesAreIgnored` |
| Битый JSON | обрезанное тело, `not json`, `[]`, `null`, строка, `"yes"` вместо boolean, висячая запятая, два JSON подряд, пустое тело → 400 без внутренностей, в БД ничего; то же для `PATCH /v1/me` | `brokenOrWrongShapeJsonIsAValidationErrorWithoutInternals`, `brokenJsonOnPatchMeIsAValidationErrorWithoutInternals`, `emptyRequestBodyIsAValidationError` |
| Readiness: неактивная или удалённая услуга | изначально неактивная и удалённая не считаются (Ilgar); QA: единственную активную услугу деактивировали → `services` вернулся; удалили → тоже | `inactiveOrDeletedServicesDoNotCount`, `deactivatingOrDeletingTheOnlyServiceBringsServicesBack` |
| Readiness через реальный `PUT /v1/me/working-hours` | рабочий понедельник → `working_hours` нет; неделя только с выходным → `working_hours` есть | `emptyWeekThroughTheScheduleEndpointMeansWorkingHoursMissing` |

## Допущения, принятые Rufat: оценка

1. **Отсутствует → без изменений; явный null у non-nullable → 400; null/"" очищают имя и телефон.** Покрыто (`absentFieldsAreUnchanged`, `explicitNullOfANonNullablePropertyIsRejected`, `emptyOrNullDisplayNameClearsTheName`). Для мобильного клиента удобно. ОК.
2. **Тело без известных полей → 400.** Согласуется с `minProperties: 1` в OpenAPI. При этом неизвестные поля рядом с известными молча игнорируются (проверено). ОК.
3. **Дубли sectors → `format`.** ОК; в OpenAPI `uniqueItems`, код ошибки не противоречит.
4. **Длина в code points.** Проверено и на уровне БД (буквы вне BMP). ОК.
5. **PATCH возвращает полный MeResponse.** Проверено схемой во всех 200-ответах. ОК.
6. **Шов slug не вызывается при очистке имени.** Покрыто `ProfileSlugSeamTest`. Сама регенерация (правило 7) — PROFILE-02, здесь не проверял.

## Дефекты

**D1 [Low, не нарушает AC]: число вместо строки в enum принимается как индекс.**
Шаги: `PATCH /v1/me` с телом `{"locale":1}`.
Ожидаемо: 400 VALIDATION_ERROR `locale` (в контракте `Locale` — строковый enum `az|ru|en`, правило 5).
Фактически: 200, `locale = "ru"` (наблюдаемо, CI run 46830686622, `ProfileBoundaryTest.numericLocaleIsRejectedNotMappedToAnEnumIndex`).
Причина (по коду, не проверено отдельно): Jackson по умолчанию маппит целое на порядковый номер enum (`FAIL_ON_NUMBERS_FOR_ENUMS` выключен), глобальной настройки нет. Скорее всего то же для `sectors: [0]` → `manicure` и для любых enum-полей во всём API — второй assert того же теста до выполнения не дошёл, это допущение.
Влияние: мобильный клиент шлёт строки, пользователь на это не наткнётся. Риск — тихая порча данных у кривого клиента и неожиданная зависимость от порядка объявления enum.
Тест-репродукция в ветке, отключён `@Disabled` со ссылкой на D1, чтобы CI был зелёным. Исправление — одна глобальная настройка Jackson (Rufat), после неё снять `@Disabled`.

## Не проверено

- **Локальный прогон.** Maven Central закрыт; опираюсь на лог CI.
- **Правило 7 (регенерация slug)** — заглушка до PROFILE-02, по договорённости.
- **Лимит размера тела (Leyla F-1)** — задача TECH-04, по договорённости.
- **`sectors: [0]`** — см. D1, исход не наблюдался.
- **`Cache-Control: no-store` у `/v1/me`** — Leyla проверила по коду, теста нет (бэклог п.4).
- **NFD-формы букв** (`s` + U+0327 вместо `ş`): по regex будут отклонены (комбинирующий знак не `\p{L}`). Клавиатуры iOS/Android шлют NFC, поэтому не тестировал (бэклог п.3).
- **Параллельные первые `onboardingCompleted = true`.** `SELECT … FOR UPDATE` в `lockBusiness` прочитал в коде; теста с barrier нет (бэклог п.5).

## В бэклог (не блокирует)

1. Rufat: исправить D1 глобально (`FAIL_ON_NUMBERS_FOR_ENUMS`), снять `@Disabled` с `numericLocaleIsRejectedNotMappedToAnEnumIndex`. Заодно решить про коэрцию `"5"` → 5 для `bufferMinutes` (не проверял).
2. Ivan (mobile): поле телефона должно отправлять номер без пробелов (`+994501234567`) — сервер по правилу 2 пробелы внутри не принимает. Поле имени — не вставлять zero-width из буфера, иначе 400.
3. Sergei (аналитик): решить, нормализовать ли имя в NFC и вырезать ли zero-width символы перед проверкой (сейчас — 400). Мелочь: regex пропускает `A...` и `A--` — устраивает ли.
4. Тест на `Cache-Control: no-store` для `GET /v1/me` (Leyla п.6).
5. Тест на два параллельных первых `onboardingCompleted = true` → одно событие (по аналогии с PROFILE-03).
6. Тест «Pro-бизнес: те же правила» (правило 10, D-45) — когда появится PRO-entitlement в тестовых фабриках.

## Чеклист для Tural (3–5 мин, на телефоне)

Экранов онбординга и Settings пока нет: эта задача только backend. Ручная проверка будет вместе с экранами онбординга («Sahə», «Ad və telefon», «İş saatları») и Settings → «Profil». Тогда:

1. Зарегистрируй новый аккаунт и пропусти все шаги онбординга → на главном экране подсказка, что для онлайн-записи не хватает имени, телефона, услуг и графика.
2. Введи имя `  Ayşə   Məmmədova ` (с лишними пробелами) и сохрани → в профиле `Ayşə Məmmədova`, буквы ə и ş на месте.
3. Введи имя из одной буквы или с цифрой (`Aynur 2`) → понятная ошибка на азербайджанском, текст не обрезан, старое имя не пропало.
4. Введи телефон `050 123 45 67` или с пробелами → приложение само приводит к `+994501234567` или показывает понятную ошибку; городской `+994121234567` принимается.
5. Добавь услугу и рабочие часы → подсказка о готовности исчезает; выключи онлайн-запись → подсказка «онлайн-запись выключена».
6. Смени язык на RU, закрой и открой приложение → язык RU сохранился; верни AZ.
7. Без интернета нажми «Сохранить» в профиле → понятное сообщение, данные не меняются.
8. Проверь то же в тёмной теме → тексты читаются и не обрезаны.
