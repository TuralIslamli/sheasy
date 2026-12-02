# QA-вердикт: NOTIFY-01: регистрация устройства для push (`POST /v1/devices`, `DELETE /v1/devices/{deviceId}`) (PR #77)

Проверил: Idrak (QA) · 2026-12-02
Worktree `/home/claude/wt/ilgar`, ветка `feat/NOTIFY-01`. Фича: Ilgar, `9da299e`, `4392c50`, `a8e4975`, approve Rufat. Leyla ⚠️ (`docs/security/NOTIFY-01-review.md`, `738c807`, `53be0cf`), F-1 и F-2 закрыты в `cd94c0a`. F-3 вынесен в TECH-23, F-4 в TECH-10. QA-тесты: `cec0bd2`. Этот отчёт: следующий коммит.
CI: на `cd94c0a` run 46909281601: 1231 тест, зелёный (со слов Nigar). На `cec0bd2` run 46910870755: **1234 теста, 0 упавших, 4 пропущены** (`@Disabled`, были и раньше; 1231 + 3 новых QA), `conclusion = success` (наблюдаемо через `gh api`, лог job). `DevicesApiTest` 33, `SessionFlowTest` 14. В логе run нет маркеров токенов `Qzx…`: 0 совпадений; строка `device_reassigned` есть, рядом нет ни токена, ни user id.
Как проверял: задача `specs/tasks/R1/NOTIFY-01-device-registration.md`, OpenAPI 0.5.0 (`RegisterDeviceRequest`, `Device`), `data-models.md` §11, `V1__baseline.sql` §11, отчёт Leyla, код `DevicesController`, `RegisterDeviceRequest`, `DeviceService`, `DeviceRepository`, `SessionService.revokeAll`, `AuthController.logout`, все тесты Ilgar. Локально не запускал: Maven Central закрыт, Docker-демона нет. Тесты прогонял в CI. Продакшен-код не трогал.

```
Вердикт: ✅ Готово к приёмке (после Tural — к merge).
Все AC NOTIFY-01 покрыты тестами и зелёные. Дефектов, нарушающих AC, нет.
F-1 (reuse → 0 устройств) и F-2 (метрика + лог без токена) Leyla на месте и покрыты тестами.
```

## AC → тест

Тесты Ilgar: `DevicesApiTest` (31 до QA), `SessionFlowTest` (+1, F-1), `SchemaMigrationTest` (схема `devices`, каскад). Тесты QA: +2 в `DevicesApiTest`, +1 в `SessionFlowTest`.

**Validation**
- [x] `platform = "web"` → 400 `VALIDATION_ERROR`, поле `platform:enum` (`platformWebIsRejected`).
- [x] `fcmToken` 10 символов → 400, `fcmToken:too_short` (`tokenOfTenCharactersIsRejected`; границы 19/20/4096/4097 — `tokenBoundaries`).

**Core Logic**
- [x] Тот же токен дважды → тот же `id`, одна строка, обновлены `platform`, `app_version`, `last_seen_at` (`sameTokenTwiceGivesTheSameIdAndOneRow`; параллельно — `twoParallelPostsOfTheSameToken…`, 5 раундов).
- [x] B регистрирует токен A → строка у B, тот же `id`, у A 0 строк, A не может её удалить (`tokenOfAnotherUserIsMovedToTheCaller`). «A не получает push» — следствие: строки у A нет; самой отправки нет до NOTIFY-02.
- [x] 11-е устройство → удалено с самым старым `last_seen_at`, осталось 10 (`theEleventhDeviceDeletesTheLeastRecentlySeen`; 14 параллельных → 10 — `parallelRegistrationsOfOneUserNeverExceedTen`).
- [x] `DELETE` своего → 204, пустое тело, строки нет; повтор → 204 (`deleteOwnDevice`).

**Error Handling**
- [x] `DELETE` чужого и несуществующего → 204, строки на месте (`deleteOfAnotherUsersOrUnknownDeviceIs204AndChangesNothing`).
- [x] Без Bearer и с мусорным Bearer → 401 `UNAUTHORIZED`, ничего не создано и не удалено (`endpointsRequireAuthentication`).

**Security**
- [x] В ответе `Device` нет `fcmToken`: каждый 200 сверяется со схемой без лишних полей и проверяется на отсутствие токена (`ok()` в `DevicesApiTest`).
- [x] В логах нет FCM-токена: успешные, невалидные, битые запросы и `DELETE` (`theTokenIsNeverLogged`, `toStringNeverPrintsTheToken`, `reassignmentIsCountedAndLogged…`). В логе CI маркеров нет.

**API Contract**
- [x] Каждый ответ 200 — `SpecSchemaContract.assertConforms("Device", …)`, каждая ошибка — `ErrorResponseContract`.

**Ревью Leyla**
- [x] F-1: reuse refresh-токена → у пользователя 0 устройств, у другого пользователя устройство на месте (`SessionFlowTest.refreshTokenReuseDeletesAllDevicesOfTheUserOnly`). По коду `revokeAll` сейчас вызывается только из reuse; `revokeAllExcept` (AUTH-03) устройства не трогает — это совпадает с data-models §11 («при смене email удаляются все, кроме `deviceId` вызывающего»: это задача AUTH-03).
- [x] F-2: переназначение → метрика +1 и `INFO device_reassigned` без токена и user id; новый токен и повтор своего → +0 (`reassignmentIsCountedAndLoggedWithoutTokenOrUserIds`).

## Граничные кейсы из запроса Nigar

| Кейс | Результат | Тест |
|---|---|---|
| 10 устройств, повтор уже существующего | повторил самый старый, средний и самый новый → набор `id` тот же, ничего не удалено | `reRegisteringAnExistingTokenAtTheLimitDeletesNothing` (QA) |
| 10 устройств, одно получило новый `last_seen_at`, затем 11-е | удалено следующее по старости (d1), обновлённое d0 и новое остались, всего 10 | `theEleventhDeviceDeletesTheLeastRecentlySeen` |
| перенос токена пользователю с 10 устройствами | `id` тот же, у B 10, удалено самое старое B (b0), у A 0 | `movingATokenToAUserWithTenDevices…` |
| logout с `deviceId` другого пользователя | 204, устройство и сессия жертвы на месте | `SessionFlowTest.logoutDoesNotTouchAnotherUsersSessionOrDevice` |
| logout без `deviceId` | 204, сессия отозвана, оба устройства пользователя на месте | `SessionFlowTest.logoutWithoutDeviceIdKeepsTheDevices` (QA) |
| logout со своим `deviceId` | 204, устройство удалено, другая сессия жива | `SessionFlowTest.logoutRevokesTheSessionAndDeletesTheDevice` |
| reuse refresh-токена | 0 устройств у пользователя, у постороннего 1 | `SessionFlowTest.refreshTokenReuseDeletesAllDevicesOfTheUserOnly` |
| `appVersion` 32 и 33 символа | 32 → 200, 33 → 400 `appVersion:too_long`; 34 с тройным пробелом → после схлопывания 32 → 200 | `appVersionIsCollapsedThenStrippedThenMeasured` |
| `appVersion` из эмодзи | 32 × 🚀 (64 UTF-16) → 200, в БД сохранено без искажений; 33 × 🚀 → 400, строки нет. Лимит считается в code points, как `varchar(32)` в PostgreSQL | `appVersionOfEmojiIsMeasuredInCodePoints` (QA) |
| `platform = "IOS"` | 400 `platform:enum` (регистр не нормализуется; совпадает с enum OpenAPI и `CHECK` в БД) | `nullAndWrongTypesAre400` |
| удаление аккаунта | PROFILE-04 нет. Через SQL `DELETE FROM users` → `devices` пользователя 0 строк (FK `ON DELETE CASCADE`) | `SchemaMigrationTest.userDeletionRemovesIdentitiesDevicesMembership…` |
| метрика: переназначение / повтор своего | +1 / +0 (новый токен тоже +0) | `reassignmentIsCountedAndLogged…` |

## Дефекты

Нет (по AC).

## Не проверено

- **Имя метрики в Prometheus `device_reassigned_total`.** В коде счётчик `device.reassigned`; имя в Prometheus выведено из соглашения Micrometer, `/actuator/prometheus` не смотрел.
- **Удаление аккаунта через API.** PROFILE-04 ещё нет; каскад проверен только на уровне SQL.
- **Реальный FCM.** Отправки нет до NOTIFY-02.
- **Лимит на частоту `POST`** (F-3, TECH-23) и **NUL → 500** (F-4, TECH-10): вне scope, приняты Nigar.
- **Локальный прогон**: Maven Central закрыт, Docker-демона нет, только CI.
- **Free vs Pro, light/dark, AZ/RU/EN, без сети**: задача только backend, правила одинаковы для Free и Pro. Проверка — вместе с UI-29 (чеклист ниже).

## В бэклог (не блокирует)

1. Sergei (аналитик): эмодзи и составные символы считаются по code points, а не по видимым символам (семейный эмодзи = 7). Для `appVersion` это неважно, но стоит записать в спеке правило «длина = code points», раз так уже сделано в коде.
2. Ivan (mobile), UI-29: после reuse refresh-токена backend удаляет все устройства, поэтому приложение после повторного входа обязано заново вызвать `POST /v1/devices` (иначе push перестанут приходить и на собственный телефон мастера). Проверить в UI-29.
3. Ivan (mobile), UI-29: `platform` отправлять строго `ios`/`android` в нижнем регистре.

## Чеклист для Tural (3–5 мин, на телефоне, вместе с UI-29)

1. Установи приложение, войди → разреши уведомления → в настройках телефона у Sheasy уведомления включены.
2. Создай себе онлайн-запись со страницы `sheasy.az/<твой slug>` → на телефон приходит push о новой записи.
3. Закрой и снова открой приложение 2–3 раза, создай ещё одну запись → push приходит **один** раз, не дублируется.
4. Выйди из аккаунта → создай запись со страницы → push на этот телефон **не** приходит.
5. Войди снова → создай запись → push снова приходит.
6. Войди на этом же телефоне другим аккаунтом (тестовым) → запись к первому мастеру → на телефон push **не** приходит.
7. Включи авиарежим, открой приложение, выключи авиарежим → создай запись → push приходит.
8. Проверь на AZ, RU и EN: текст уведомления не обрезан и на нужном языке.
