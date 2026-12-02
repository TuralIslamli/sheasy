# QA-вердикт: SERVICE-01: услуги с ценами, `GET/POST /v1/services`, `PATCH/DELETE /v1/services/{serviceId}` (PR #50)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/ilgar`, ветка `feat/SERVICE-01`. Коммиты: `9cce428` (фича, Ilgar, approve Rufat), `5e31f7a` (граничные тесты QA), `fa5a1ac` (отключён тест-репродукция дефекта D1, исправлены два теста QA), коммит с этим отчётом.
CI: на `9cce428` run 46833025817: 537 тестов, зелёный. На `5e31f7a` run 46834193495: 581 тест, 3 падения — тест-репродукция D1 и две ошибки в моих тестах (см. ниже). На `fa5a1ac` run 46835201909: 581 тест, 0 падений, 2 пропущено (D1 из PROFILE-01 и D1 из SERVICE-01), зелёный. Итоговый прогон на последнем коммите — в отчёте Nigar (ссылка и число тестов).
Как проверял: прочитал задачу `specs/tasks/R1/SERVICE-01-services-crud.md` (правила 1–10, все AC), миграцию `V1__baseline.sql` (таблица `services`, CHECK-ограничения, уникальный индекс `services_business_name_uq` на `(business_id, lower(name)) WHERE deleted_at IS NULL`), main- и test-код диффа. Локально не запускал: Maven Central в песочнице закрыт. Продакшен-код не трогал. Leyla (инфосек) не привлекалась: PII в задаче нет.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC задачи покрыты содержательными тестами и зелёные.
Добавил 44 граничных теста (ServiceBoundaryTest), 1 из них отключён — D1.
Найден 1 дефект Medium (D1: «Iş» и «ış» не считаются одним именем). AC не нарушает,
нарушает дух правила 1 для азербайджанского. Отдельная задача для Rufat.
Гипотеза Rufat про «MANİKÜR» на CI-БД не подтвердилась: это дубль, 409.
```

## AC → тест

Тесты Ilgar: `ServicesApiTest` (61). Тесты QA: `ServiceBoundaryTest` (44, из них 1 отключён — D1).

**Validation**
- [x] `name = "   "` → 400 `name`; также `""`, `" "`, без поля, `null`, число, массив (`blankNameIsRejected`, `nameThatIsNotAStringIsRejected`).
- [x] `durationMinutes` = 10, 481, 47 → 400; плюс 14, 0, −15, 500, `"60"`, `60.0`, `60.5`, `null`, `true`, `[60]` (`durationOutsideTheRulesIsRejected`). QA: коды ошибок `min`/`max`/`format` для 14, 481, 16, 479, −5, `2147483648`, `1e2` (`durationBoundaries`).
- [x] `priceAmount` = `"10.555"`, `"-1"`, `"10001"`, число `10` → 400; плюс ещё 14 значений (`priceOutsideTheRulesIsRejected`). QA: код ошибки и отсутствие строки в БД (`priceOutsideTheRulesIsRejectedWithItsCode`).

**Core Logic**
- [x] Создание → одна строка `domain_events` `service.created` с `entity_id` = id услуги, `properties` ровно `{durationMinutes, priceAmount}`, имени нет (`createWritesOneEventWithoutTheName`); неудачное создание (409, 400) событий не пишет (`failedCreateWritesNoEvent`).
- [x] `priceAmount: "55"` → 201, `"55.00"`, `AZN`, `isActive = true`, в БД `55.00` (`createWithIntegerPriceReturnsTwoDecimalsAznAndActive`).
- [x] `?active=true` исключает неактивные; `?active=false` и без параметра — все неудалённые (`listReturnsOwnNonDeletedServicesByCreationOrderAndActiveFilterExcludesInactive`).
- [x] Удалённая услуга пропадает из списка, `deleted_at` проставлен, имя (в другом регистре) снова свободно → 201 (`deletedServiceDisappearsAndItsNameCanBeReused`).
- [x] Правка цены, имени и длительности, затем удаление → строка записи (`appointments`) не меняется целиком, `service_id` остаётся (`priceEditDoesNotChangeAnExistingAppointment`).

**Error Handling**
- [x] «manikür» при существующем «Manikür» → 409 `SERVICE_NAME_EXISTS`, имени в теле ошибки нет; «MANIKÜR» → 409 (`sameNameInAnotherCaseIsAConflict`). Два параллельных создания → один 201 и один 409, одно событие (`parallelCreatesWithTheSameNameGiveOneCreatedAndOneConflict`).
- [x] 60 услуг → 61-я 201, в списке 61 (`masterCanHaveMoreThanSixtyServices`).
- [x] PATCH и DELETE чужой услуги → 404 `NOT_FOUND`, услуга не изменилась (`anotherMastersServiceIsNotFoundAndStaysUntouched`).
- [x] `PATCH {}` → 400 (`patchValidatesOnlyTheSentPropertiesAndAppliesTheSameRules`).

**Security**
- [x] Два мастера: списки раздельные, одно и то же имя у разных мастеров допустимо, чужая услуга — 404 (`listsAreScopedToTheCallersBusinessAndNamesAreUniquePerMaster`, `anotherMastersServiceIsNotFoundAndStaysUntouched`). Все SQL в `ServiceRepository` содержат `business_id = ?` и параметризованы (прочитал). Без Bearer → 401 на всех четырёх эндпоинтах (`endpointsRequireAuthentication`).
- [x] Ошибки без внутренностей: в каждом ответе-ошибке QA-тестов проверяется, что нет `Exception`, `app.sheasy`, `jackson`, строк stack trace, `SQL` и имени индекса `services_business_name_uq` (хелпер `error` в `ServiceBoundaryTest`).

**API Contract**
- [x] Все ответы 200/201 проверяются по схеме `Service` из OpenAPI 0.5.0 (`SpecSchemaContract.assertConforms("Service", …)` в обоих классах, включая каждый элемент списка), ошибки — по ErrorResponse.

## Граничные кейсы из запроса Nigar

| Кейс | Результат | Тест |
|---|---|---|
| Имя ровно 1 символ | `A` → 201; `"  ə  "` → 201, имя `ə` | `nameOfExactlyOneCharacterIsAccepted` |
| Имя ровно 60 | 60 × `a` → 201 (Ilgar); 60 букв из `əğşçöüıİ` → 201, в БД `varchar(60)` сохранено как есть; 61 → 400 `too_long`, в БД ничего | `nameLongerThanSixtyIsRejectedAndSixtyIsAccepted`, `sixtyAzerbaijaniLettersAreAcceptedAndSixtyOneAreNot` |
| ə/ğ/ş/ç/ö/ü | `Saç kəsimi + Ğ Ş Ç Ö Ü ı İ` → 201, сохранено как есть | `azerbaijaniLettersAreStoredAsSent` |
| Цена `"0"`, `"0.0"` | 201, `"0.00"` в ответе и в БД | `priceAtTheBoundariesIsAcceptedAndReturnedWithTwoDecimals` |
| `"10000"`, `"10000.00"` | 201, `"10000.00"` | то же |
| `"10000.01"` | 400 `max` | `priceOutsideTheRulesIsRejectedWithItsCode` |
| `"00055"` | 201, `"55.00"` — regex `^\d{1,5}…` ведущие нули разрешает (наблюдаемо). Устраивает, но см. бэклог п.3 | `priceAtTheBoundariesIsAcceptedAndReturnedWithTwoDecimals` |
| `".5"`, `"5."`, `" 5"` | 400 `pattern`; также `"5 "`, `"-0"`, `"+5"`, `"1e2"`, полноширинная и арабская цифра | `priceOutsideTheRulesIsRejectedWithItsCode` |
| `"99999"`, `"99999.99"` | 400 `max` (regex проходит, проверка 10000 ловит) | то же |
| duration 15 и 480 | 201 (Ilgar, QA); 20, 475 → 201; 14 → `min`, 481 → `max`, 16/479 → `format` | `durationBoundariesAreAccepted`, `durationBoundaries` |
| PATCH только `isActive` | `false` → 200, все остальные поля (id, имя, длительность, цена, валюта, `createdAt`) те же, `updatedAt` сдвинут; обратно `true` → 200 | `patchWithOnlyIsActiveChangesNothingElse` |
| PATCH, имя меняется только регистром | своя услуга: `saç kəsimi` → `SAÇ KƏSİMİ` → `Saç kəsimi` → 200, конфликта с собой нет (и повтор того же имени — 200). Чужое имя другим регистром (`PEDIKÜR`) → 409, услуга не изменилась (цена в том же запросе тоже не применена) | `patchThatOnlyChangesTheCaseOfTheOwnNameSucceeds`, `patchOfANameToAnotherOnlyByCaseIsAConflictAndChangesNothing`, `renameToAnotherServicesNameIsAConflictButChangingOwnCaseIsNot` |
| DELETE уже удалённой | 404 `NOT_FOUND`, `deleted_at` остаётся временем первого удаления; несуществующий id → 404 | `deleteOfAnAlreadyDeletedServiceIsNotFoundAndKeepsTheFirstDeletionTime`, `deletedServiceCannotBeDeletedOrUpdatedAgain` |
| Порядок при одинаковом `createdAt` | `ORDER BY created_at, id`: при равном времени порядок по id (UUID), то есть не порядок создания, но стабильный между запросами. Спека тай-брейк не определяет | `servicesWithTheSameCreatedAtAreListedInAStableOrder` |

## Азербайджанские İ/ı и уникальный индекс `lower(name)`

CI-БД (наблюдаемо, CI run 46835201909, вывод `probeLowerOfDottedAndDotlessI`): PostgreSQL 16.16 на `postgres:16-alpine` (musl), `datcollate/datctype = en_US.utf8`.

| Выражение | Результат PostgreSQL | По-азербайджански |
|---|---|---|
| `lower('MANİKÜR')` | `manikür` | `manikür` — совпадает |
| `lower('İş')` | `iş` | `iş` — совпадает |
| `lower('Iş')` | `iş` | `ış` — **не совпадает** |
| `lower('ış')` | `ış` | `ış` |

- **«Manikür», затем «MANİKÜR»** → 409 `SERVICE_NAME_EXISTS` (`dottedCapitalIIsTheSameNameAsLowercaseI`, зелёный). Гипотеза Rufat на CI-БД **не подтвердилась**: `İ` приводится к `i`.
- **«Iş», затем «ış»** → 201, у мастера две услуги с одним и тем же (для человека) именем. Это дефект D1 (`dotlessCapitalIIsTheSameNameAsDotlessLowercaseI`, отключён `@Disabled`).
- Обратная сторона того же: «MANIKÜR» (латинская `I` без точки) считается дублем «Manikür» (тест Ilgar). По азербайджанским правилам это «manıkür», но для пользователя такой 409 скорее полезен — дефектом не считаю.
- Продакшен-БД (Railway) я не проверял. Если там другой образ (Debian/glibc) или другая локаль/ICU, поведение `lower()` может отличаться от CI — это допущение, не наблюдение.

## Дефекты

**D1 [Medium, не нарушает AC, нарушает правило 1 для азербайджанского]: имена, отличающиеся только регистром `I`/`ı`, не считаются дублем.**
Шаги: `POST /v1/services` с `name = "Iş"`, затем `POST` с `name = "ış"` (или «SAÇ QIRXMA», затем «saç qırxma»).
Ожидаемо: второй запрос → 409 `SERVICE_NAME_EXISTS` (правило 1: уникально без учёта регистра; в азербайджанском заглавная от `ı` — `I`).
Фактически: 201, две услуги (наблюдаемо, CI run 46834193495, тело ответа с `"name":"ış"`).
Причина: уникальный индекс `lower(name)`; PostgreSQL не знает азербайджанского правила и даёт `lower('I') = 'i'`, а `lower('ı') = 'ı'`.
Влияние: реальный сценарий — мастер вводит название с Caps Lock («SAÇ QIRXMA») и получает дубль вместо 409. В списке и на публичной странице две одинаковые услуги. Данные не теряются, мастер может удалить лишнюю.
Тест-репродукция в ветке, отключён `@Disabled` со ссылкой на D1, чтобы CI был зелёным. Исправление — Rufat: например, ключ уникальности с явной свёрткой `I/İ/ı/i` (миграция индекса) или нормализация в Java с `Locale("az")` в отдельную колонку. Выбор способа — за Rufat; после исправления снять `@Disabled` и убедиться, что `dottedCapitalIIsTheSameNameAsLowercaseI` и тесты Ilgar с «MANIKÜR» остаются зелёными.

## Ошибки в моих тестах (исправлены, не дефекты продукта)

- `servicesWithTheSameCreatedAtAreListedInAStableOrder`: я полагал, что тестовые часы заморожены; `TestClock` идёт в реальном времени. Теперь одинаковый `created_at` выставляется SQL-ом.
- `probeLowerOfDottedAndDotlessI`: в PostgreSQL 16 нет параметра `lc_ctype`; читаю `datctype` из `pg_database`.

## Допущения, принятые Rufat: оценка

1. **Ручная проверка типов в `ServiceRequest`** до TECH-05. Работает: число вместо строки цены, строка вместо числа длительности, `60.0`, `1e2`, `2147483648` → 400 (проверено). ОК как временное решение.
2. **Коды ошибок**, «не кратно 5» → `format`. Проверил коды для длительности и цены. ОК.
3. **`isActive: null` → 400, без поля в POST → `true`.** Покрыто тестами Ilgar. ОК.
4. **`?active=false` → все услуги.** Покрыто. Соответствует правилу 6 (фильтр только `active=true`). ОК.
5. **Чужая или удалённая → `NOT_FOUND`.** Покрыто. ОК.
6. **Валидация раньше проверки существования.** Наблюдается в коде контроллера (`toChanges` до вызова сервиса): для чужого id с невалидным телом будет 400, а не 404. Отдельного теста нет. Утечки существования это не даёт (400 одинаков для любого id). ОК.
7. **Каждый PATCH обновляет `updated_at`.** Покрыто (`patchChangesOnlyTheSentPropertiesAndBumpsUpdatedAt`, `patchWithOnlyIsActiveChangesNothingElse`). Также при повторе того же значения — по коду да, отдельно не проверял. ОК.
8. **Событий на update/delete нет.** Соответствует AC (там только `service.created`). ОК.

## Не проверено

- **Локальный прогон.** Maven Central закрыт; опираюсь на логи CI.
- **Поведение `lower()` на продакшен-БД** (Railway) — см. раздел про İ/ı.
- **Лимит размера тела и длинный `name` в мегабайт** — задача TECH-04, по аналогии с PROFILE-01.
- **NFD-формы букв** (`s` + U+0327 вместо `ş`) и zero-width в имени: правила задачи их не описывают, по коду такое имя сохранится и не совпадёт с NFC-версией при проверке дубля. Клавиатуры шлют NFC — не тестировал (бэклог п.4).
- **Pro-бизнес: те же правила** (правило 10) — PRO-entitlement в тестовых фабриках ещё нет.
- **Экран услуг в приложении** — его ещё нет, ручная проверка вместе с ним.

## В бэклог (не блокирует)

1. Rufat: исправить D1 (свёртка `I/İ/ı/i` в ключе уникальности), снять `@Disabled` с `ServiceBoundaryTest.dotlessCapitalIIsTheSameNameAsDotlessLowercaseI`.
2. Qabil (devops): проверить, что продакшен-PostgreSQL даёт те же `lower('MANİKÜR')`/`lower('İş')`, что и CI (запрос из `probeLowerOfDottedAndDotlessI`), или привести образ к `postgres:16-alpine`.
3. Sergei (аналитик): зафиксировать в спеке, что ведущие нули в цене (`"00055"` → `55.00`) допустимы, и тай-брейк сортировки при равном `createdAt` (сейчас — по id).
4. Sergei: решить, нормализовать ли имя услуги в NFC и вырезать ли zero-width (как и для имени мастера, PROFILE-01 п.3).
5. Ivan (mobile): поле цены должно отправлять строку без пробелов и без завершающей точки (`"5."` → 400), с точкой, а не запятой (`"1,5"` → 400).

## Чеклист для Tural (3–5 мин, на телефоне)

Экрана услуг пока нет: эта задача только backend. Ручная проверка будет вместе с экраном «Xidmətlər». Тогда:

1. Добавь услугу «Manikür + Örtük», 90 мин, цена 55 → в списке «55.00 AZN», буквы ü и Ö на месте, услуга включена.
2. Добавь ещё одну с тем же названием, но маленькими буквами «manikür + örtük» → понятная ошибка на азербайджанском, что такая услуга уже есть; текст не обрезан.
3. Попробуй длительность 10 минут или цену 10001 → приложение не даёт сохранить или показывает понятную ошибку; 15 минут и цена 0 — сохраняются.
4. Измени цену услуги на 60 → в списке новая цена; запись, созданная раньше с этой услугой, осталась со старой ценой 55.
5. Выключи услугу → в списке она помечена неактивной, на публичной странице записи её нет; включи обратно.
6. Удали услугу → она пропала; создай новую с тем же названием → создаётся без ошибки.
7. Без интернета нажми «Сохранить» у услуги → понятное сообщение, услуга не задвоилась после возврата сети.
8. Открой список услуг в тёмной теме и на RU/EN → длинное азербайджанское название (до 60 символов) читается и не налезает на цену.
