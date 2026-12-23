## 🎫 TASK: [TECH-71] Тесты приложения сверяют каждый запрос с `specs/api.openapi.yaml`

Статус: сделано, проверить · Автор: Sergei · 23.12.2026 · Решения: D-198, п. 2; D-202 · Реализация: `e7e856a`, `58d17b9`; CI `84aee1f`
Free и Pro: не касается тарифов.

### Context

SLUG-01 (D-194): приложение слало `?value=` вместо `?slug=`, а тесты на подмене сервера были зелёными, потому что подмена отвечала на любой запрос. Нужна постоянная сверка: тест падает, если запрос, который приложение отправило подмене сервера в тестах, не сходится с контрактом.

### Scope

- Тестовая подмена сервера `apps/mobile/test/core/api/fake_backend.dart` (`FakeBackend`, `HttpClientAdapter`) и сверка `apps/mobile/test/core/api/openapi_contract.dart`.
- Источник правды — `specs/api.openapi.yaml` из репозитория (`flutter test` запускается в `apps/mobile`), без копии в тестах.

### Business Rules

1. Каждый запрос, дошедший до `FakeBackend`, сверяется с операцией OpenAPI по методу и пути. Точный путь важнее шаблона; параметр шаблона — один сегмент пути (`/v1/appointments/{appointmentId}` совпадает с `/v1/appointments/7f…`, но не с `/v1/appointments/7f…/status`).
2. Нет операции с таким методом и путём → ошибка.
3. Параметры запроса (`query`): имени нет в `parameters` операции или её пути → ошибка; нет обязательного → ошибка.
4. Тело, только имена верхнего уровня: поля нет в `properties` схемы (с учётом `$ref` и `allOf`; при `oneOf` и `anyOf` целиком подходит хотя бы один вариант) → ошибка; нет поля из `required` → ошибка.
5. Тело отправлено, а у операции нет `requestBody` → ошибка. Тела нет, а `requestBody.required: true` → ошибка; так ловится и `PATCH` без тела. Тело не JSON-объект → ошибка.
6. Типы, форматы, длины и значения `enum` не сверяются.
7. Ошибка сверки валит тест при его завершении: текст «OpenAPI contract:» и строки «метод путь: что не сошлось» с именем параметра или поля. Значения полей и заголовки в текст не попадают. Внутри запроса ошибка не бросается, чтобы приложение не приняло её за неудачный запрос.
8. Сбой самой сверки (спеки нет, её не прочитать, исключение в сверке) валит тест так же, с текстом «the check failed».
9. Исключения только явные: `FakeBackend(handler, checkContract: false)`, и только там, где тест шлёт придуманный запрос, а не запрос приложения (`auth_interceptor_test.dart`, `offline_flag_test.dart`).
10. Зависимость только для тестов: `yaml: ^3.1.3` в `dev_dependencies` (была в `pubspec.lock` как транзитивная).
11. Mobile CI запускается и на PR, где изменена только спека (D-202, `84aee1f`): тесты читают `specs/api.openapi.yaml`.

### ✅ Acceptance Criteria

- [ ] Тест шлёт `GET /v1/me/profile/slug-availability?value=abc` → тест падает с текстом об имени `value` и об отсутствии обязательного `slug`. На `f74917b` с `value` вместо `slug` падают 45 тестов с понятным текстом (проверила Idrak).
- [ ] `GET /v1/me/profile/slug-availability?slug=abc` → сверка проходит.
- [ ] Путь, которого нет в контракте (`GET /v1/me/unknown`), или другой метод (`DELETE /v1/me/profile/slug`) → тест падает.
- [ ] `POST /v1/appointments` с полем `foo` в теле → тест падает с именем `foo`. Без обязательного `startsAt` → тест падает с именем `startsAt`.
- [ ] Тело у операции без `requestBody`, `PATCH` без тела, тело не JSON-объект → тест падает.
- [ ] `oneOf`: целиком подходит один вариант → проходит; смесь вариантов или часть варианта → падает.
- [ ] Шаблон пути: `PATCH /v1/appointments/123` сверяется с `PATCH /v1/appointments/{appointmentId}`; вложенный путь не принимается за родительский.
- [ ] Спеку не прочитать или сверка бросила исключение → тест падает с текстом «the check failed».
- [ ] Весь набор `flutter test` зелёный со сверкой; `checkContract: false` только в тестах с придуманными запросами.
- [ ] Ни одно значение поля, токен или e-mail не попадает в текст ошибки сверки.

### Как проверить

`test/core/api/openapi_contract_test.dart`: «requests of the spec have no problems», «unknown path, unknown method», «nested path is not its parent; a parameter is one segment», «query: unknown and missing required (SLUG-01)», «body: unknown field, missing required, no body, unexpected body», «oneOf: one whole variant fits, a mix or a part does not», а также проверки `58d17b9` (тело отсутствует, сбой самой сверки). Прогон `cd apps/mobile && flutter test`.

### 🔗 Endpoints in Scope

Все операции `specs/api.openapi.yaml`, которые вызывают тесты приложения. Контракт не меняется.

### 📎 Dependencies

- SLUG-01 (`da7b062`) и ответ `400` у `slug-availability` в OpenAPI (TECH-69).

### 🚫 Out of Scope

- Сверка вложенных полей тела (`client.foo` в `CreateAppointmentRequest`) — TECH-72, после пакета 5.
- Сверка запросов, которые получает подмена сервера в приложении `apps/mobile/lib/core/api/mock/mock_adapter.dart`, — TECH-72, после пакета 5.
- Сверка ответов подмены с контрактом и с настоящим сервером — TECH-72 (D-198), после пакета 5.
- Сверка запросов страницы записи (`apps/web`).
- Проверка типов, форматов и значений полей.
