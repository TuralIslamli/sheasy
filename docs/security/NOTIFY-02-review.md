# Security review: NOTIFY-02 — push мастеру о новой онлайн-записи (PR #80)

Ревьюер: Leyla (инфосек) · Дата: 2026-12-02 · Ветка `feat/NOTIFY-02`, head `4c0a8fb` · CI run 46915938492 — success, head_sha совпадает (проверено через `gh api`).
Источники: `specs/tasks/R1/NOTIFY-02-push-new-online-booking.md` (с заметкой F-2 из NOTIFY-01), `specs/push-matrix.md`, `docs/SECURITY.md` («Push devices», «Logs»), D-32, D-48, D-51, D-59, документация FCM HTTP v1 (коды ошибок) и Google Cloud IAM (роли FCM).

## Итог (повторное ревью, head `e7eb494`): 🟢 рисков в коде нет

Повторное ревью 2026-12-02: дифф `0293fde..e7eb494`, CI run 46918342331 — success, head_sha `e7eb494` совпадает (проверено через `gh api`).
- **F-1 закрыта.** Устройство удаляется только при `UNREGISTERED` или при `INVALID_ARGUMENT` с `google.rpc.BadRequest` → `fieldViolations[].field == "message.token"` (`FcmPushSender.tokenViolation`). Другой 400, в том числе без `details`, даёт `FAILED`: устройство остаётся, ретрая нет. Тесты: `invalidTokenDeletesTheDeviceWithoutRetry` (с `message.token`), `otherBadRequestKeepsTheDeviceAndFailsWithoutRetry`.
- **F-3 закрыта.** В stg/prod `PushSenderConfig` останавливает старт, если пусто само свойство `sheasy.push.fcm-credentials`, а также если URL не `https`, хост не `oauth2.googleapis.com` / `fcm.googleapis.com`, задан порт или user info. В сообщении об ошибке есть только имя свойства, значения нет. Тесты (`PushSenderConfigTest`, `DeployedProfileStartupTest`) покрывают `http`, суффикс-домен `…googleapis.com.evil.example`, чужой хост, порт и `user@`.
- **F-4 закрыта.** Отказ token endpoint даёт `OAUTH_FAILED`: при 4xx без ретрая, при 5xx с ретраем. Тело ответа не используется и не логируется. `THIRD_PARTY_AUTH_ERROR` даёт `FAILED` без сброса OAuth-токена. Тесты `refusedKeyIsOauthFailedWithoutRetry` и `thirdPartyAuthErrorFailsWithoutRetryOrTokenRefresh`.
- **D-82** (проверка статуса перед каждой попыткой) не добавляет рисков. Запрос параметризован, `appointmentId` берётся из нашего события, лог `push_skipped_cancelled` без PII. Отменённая запись не уходит ни при первой попытке, ни при ретрае (тесты `cancelledAppointmentIsNotPushed` и `appointmentCancelledBeforeARetryStopsTheRetries`). F-6 этим тоже снят.
- **F-2** — не код, а настройка. Её согласовала Nigar, делает Qabil (devops) в R1-06 до первой отправки push на stg. Требования F-1, F-2 и F-3 внесены в `docs/SECURITY.md`, раздел «Push sending».
- F-5 и F-7 — Info, без изменений.

Пункт 3 из блока «Для Tural» (Privacy Policy называет Google и Apple, Q-56) остаётся в чеклисте релиза.

## Итог первого ревью (head `4c0a8fb`): 🟡 есть замечания (критичного нет)

PR сделан аккуратно. В push уходят только имя клиента (до 30 символов), услуга, дата и время, как решено в D-48. Телефона, заметок, цены, ссылок и токенов в push нет. В логи не попадают ни токен, ни имя, ни текст уведомления. Ключ Google не печатается даже при ошибке. Новых библиотек нет.
Одну находку (F-1) советую исправить **до merge**: из-за неё ошибка в нашем коде может разом отключить уведомления у всех мастеров. Исправление небольшое. Остальное — до беты или без действий.

## Для Tural (простыми словами)

1. 🟡 **Одна ошибка в нашем коде может «отвязать» телефоны всех мастеров от уведомлений.**
   → Google отвечает одним и тем же кодом в двух случаях: «этот телефон больше не существует» и «вы прислали неправильное сообщение». Сейчас сервер в обоих случаях считает телефон мёртвым и удаляет его. Если мы когда-нибудь выпустим обновление с ошибкой в формате уведомления, сервер за несколько минут удалит телефоны всех мастеров, у которых была запись. Мастера перестанут узнавать о новых онлайн-записях, пока сами не откроют приложение. Данные при этом не утекают, но мастер может пропустить клиента.
   → Что делать: удалять телефон, только когда Google прямо пишет, что дело в токене телефона. Во всех остальных случаях просто записывать ошибку в лог. Стоимость: **мало**. Сделать до merge.

2. 🟡 **Ключ, которым сервер отправляет уведомления через Google, нужно правильно хранить и ограничить в правах.**
   → Чем грозит: если ключ утечёт (например, попадёт в логи сборки или в репозиторий), посторонний сможет слать уведомления «от Sheasy» на телефоны наших мастеров, например фишинговые. Если у ключа лишние права, он даст доступ и к другим частям проекта Google.
   → Что делать: отдельный ключ на каждое окружение, только право «отправлять уведомления», хранение в секретах хостинга, понятный порядок замены ключа. Это работа Qabil (devops) при настройке Firebase. Стоимость: **мало**.

3. 🟡 **Имя клиента и услуга проходят через серверы Google и Apple.** Так работают все push-уведомления, и это уже решено (D-48). Перед релизом это нужно указать в Privacy Policy (вопрос Q-56). Юридическую оценку по закону АР о персональных данных даёт юрист, не я.

Остальные пункты (F-3…F-7) — мелкие улучшения или осознанно принятые риски. Отдельного решения Tural они не требуют.

## Ответы на вопросы Nigar

| # | Вопрос | Ответ |
|---|---|---|
| 1 | `INVALID_ARGUMENT` всегда удаляет устройство | **Да, сужать** (F-1). По документации FCM, `INVALID_ARGUMENT` (HTTP 400) означает «неверные параметры запроса»: невалидный токен, но также превышение 4096 байт, зарезервированный ключ в `data`, неверный TTL и т.д. Поле, в котором ошибка, указывает деталь `google.rpc.BadRequest`. Удалять устройство только при `UNREGISTERED` или при `INVALID_ARGUMENT` с `fieldViolations[].field == "message.token"`. Хуже того, сейчас `errorCode()` при отсутствии `FcmError` берёт `error.status`, а это `INVALID_ARGUMENT` у **любого** 400. Значит, и «голый» 400 без деталей удалит устройство |
| 2 | Нужен ли `PUSH_PROVIDER` | **Не нужен.** `RequiredConfigGuard` отклоняет пустой `FCM_CREDENTIALS` в stg/prod (`isBlank`), невалидный ключ останавливает старт (`DeployedProfileStartupTest.invalidFcmCredentialsFailStartupWithoutPrintingThem`), значение ключа в ошибку не попадает. Явный флаг добавил бы ещё одну настройку, которую можно выставить неправильно. Одна теоретическая оговорка в F-3: guard проверяет переменную `FCM_CREDENTIALS`, а бин читает свойство `sheasy.push.fcm-credentials`. Его можно отдельно перебить переменной `SHEASY_PUSH_FCM_CREDENTIALS=""` и получить stub в prod. Это ошибка конфигурации, а не атака: у того, кто правит env, ключ и так есть |
| 3 | Fail-open дедупа при падении Redis | **Принимаю** (F-5). Дубль приходит на тот же телефон того же мастера с тем же текстом, ничего нового не раскрывается. На практике окно узкое: публичная запись идёт через fail-closed лимитер Redis, поэтому при упавшем Redis запись не создаётся и события нет. Лог `push_dedupe_unavailable` без PII — достаточно |
| 4 | Хранение и формат `FCM_CREDENTIALS` | Требования к Qabil (devops) — F-2. Формат «JSON-ключ как текст в env» приемлем. Из ключа код читает только `project_id`, `client_email` и `private_key` |
| 5 | Отмена записи до отправки | **Не риск безопасности** (F-6). Получатель — тот же мастер, текст — про его же запись, окно ≤ 72 с. Удалённая запись не отправляется (запрос к БД выполняется в момент отправки). Отменённая — уйдёт, потом при нажатии откроется запись со статусом или Calendar (push-matrix, правило 9). Фильтровать ли отменённые — продуктовый вопрос Nigar, не мой |
| 6 | OAuth к Google: TLS и `token_uri` | **Проверено, в порядке.** `token_uri` из ключа не читается: адрес берётся только из конфигурации (`sheasy.push.token-url`, по умолчанию `https://oauth2.googleapis.com/token`). JDK `HttpClient` по умолчанию проверяет цепочку сертификатов и имя хоста. В `apps/backend/src/main`, `infra/` и `.github/` нет своих `TrustManager`, `trustStore`, `disableHostnameVerification` или `JAVA_TOOL_OPTIONS`. Редиректы выключены (`Redirect.NEVER`), поэтому Bearer и assertion не уйдут на другой хост. `project_id` проверяется regex, подставить путь в URL отправки нельзя. Остаточный момент: оба URL можно переопределить конфигурацией без проверки `https`/хоста — F-3 |

## Для разработчиков

- **F-1 [Medium] — Rufat, до merge** · `apps/backend/src/main/java/app/sheasy/notify/FcmPushSender.java:92-95` (`send`) и `:113-131` (`errorCode`). `INVALID_ARGUMENT` → `Outcome.INVALID_TOKEN` → `DeviceService.deleteInvalid`. FCM отдаёт `INVALID_ARGUMENT` и при ошибке в нашем payload. Ошибка в `body()` после очередного изменения (TTL, ключ `data`, размер) удалит каждое устройство, на которое пытались отправить, то есть устройства всех мастеров с новыми записями. Fallback на `error.status` расширяет это на любой 400.
  Рекомендация: `INVALID_TOKEN` только при (а) `UNREGISTERED` или (б) `INVALID_ARGUMENT` и в `error.details` есть `@type` с окончанием `google.rpc.BadRequest`, где одно из `fieldViolations[].field` равно `message.token`. Иначе — `FAILED` с кодом (`push_failed … code=INVALID_ARGUMENT`), без удаления. В тесте `invalidTokenDeletesTheDeviceWithoutRetry` для `INVALID_ARGUMENT` добавить в ответ `BadRequest` с `message.token`. Новый тест: 400 `INVALID_ARGUMENT` с `fieldViolations[].field = "message.android.ttl"` (и 400 без `details`) → устройство остаётся, лог `push_failed`. Правку правила 8 в спеке («token `INVALID_ARGUMENT`» = field violation `message.token») — Sergei.
- **F-2 [Low] — Qabil (devops), до первой отправки push на stg; Nigar — внести в `SECURITY.md` после согласования** · Требования к `FCM_CREDENTIALS`:
  1. Отдельный Firebase/GCP-проект (и ключ) на dev, stg и prod. Ключ stg не работает в prod и наоборот.
  2. Отдельный service account только для backend. Не использовать автоматически созданный `firebase-adminsdk-…`: у него широкие права Admin SDK. Роль — `roles/firebasecloudmessaging.admin` («Firebase Cloud Messaging API Admin») на проект или, ещё уже, custom role с одним разрешением `cloudmessaging.messages.create`. Никаких Editor/Owner/Firebase Admin.
  3. Значение — только в секретах хостинга/CI (masked). Не в репо, не в образе Docker, не в `docker inspect`-видимых build args, не в логах CI. Локально у разработчиков ключа prod нет; dev работает на stub или на dev-ключе.
  4. Ротация: сразу при подозрении на утечку и при уходе человека с доступом; плановая — раз в 90 дней. Порядок: создать новый ключ → обновить секрет → перезапустить backend (ключ читается только при старте) → убедиться в `push_sent` → удалить старый ключ в IAM. Неиспользуемых ключей у service account не держать.
  5. Алерт на всплеск `push_failed` (после F-4 он отличит отозванный ключ от недоступности Google).
- **F-3 [Low] — Rufat, до беты** · `PushSenderConfig.java:20-24`. `sheasy.push.token-url` и `sheasy.push.fcm-url` переопределяются конфигурацией (relaxed binding: `SHEASY_PUSH_TOKEN_URL`) без проверки схемы и хоста. Подменивший их получил бы подписанный assertion и тексты push. Чтобы это сделать, нужен доступ к env, а с ним и ключ, поэтому это не повышение прав, а защита от ошибочной конфигурации. Рекомендация — как для email-адаптера (`SECURITY.md`): в stg/prod принимать только `https` и хосты `oauth2.googleapis.com` / `fcm.googleapis.com`, иначе старт падает. Там же в stg/prod отказывать в stub, если пусто именно свойство `sheasy.push.fcm-credentials` (закрывает оговорку из ответа 2). Стоимость: несколько строк + тест в `DeployedProfileStartupTest`.
- **F-4 [Low] — Rufat, до беты** · `FcmPushSender.java:96-99, 144-146`. (а) Любая ошибка token endpoint (например, `400 invalid_grant` после отзыва или ротации ключа) превращается в `IOException` → `RETRY`/`UNREACHABLE`. Отозванный ключ в логах выглядит как «Google недоступен», и алерт из F-2 не отличит одно от другого. Рекомендация: отдельный код, например `TOKEN_ENDPOINT_<status>`, без тела ответа. (б) Любой 401 считается протухшим OAuth-токеном, включая `THIRD_PARTY_AUTH_ERROR` (это тоже HTTP 401: в Firebase нет или неверен APNs-ключ). Тогда на каждый push на iOS сбрасывается токен и идут 3 бесполезных ретрая. Рекомендация: `THIRD_PARTY_AUTH_ERROR` → `FAILED` без `dropAccessToken`.
- **F-5 [Info] — без действий** · `BookingPushNotifier.java:104-113` — fail-open дедупа принят (ответ 3).
- **F-6 [Info] — без действий (продуктовое решение — Nigar)** · Отменённая до отправки запись всё равно уходит push (ответ 5).
- **F-7 [Info] — Rufat, при росте нагрузки** · `BookingPushNotifier.java:45` — очередь `ThreadPoolTaskScheduler` в памяти без ограничения, 2 потока. Если FCM зависнет, каждая попытка держит поток до ~20 с (connect и request к token endpoint и FCM по 5 с). Задачи копятся в памяти вместе с текстами push. В R1 объём ограничен лимитом 20 онлайн-записей на мастера в сутки, поэтому это не риск, а заметка к уже помеченному `shortcut:`. При переходе на устойчивую очередь — ограничить её размер.

### Проверено и в порядке
- **Payload** (`FcmPushSender.body`): в `data` ровно `type` и `appointmentId`; `android.notification.visibility = PRIVATE`, `channel_id = bookings`, `ttl = 86400s`; APNs `apns-priority = 10`, `apns-expiration`. Телефона, заметок, цены, URL и токенов нет. Это проверяют тесты по перехваченному запросу (маркеры `+994…`, notes). F-2 из NOTIFY-01 (без URL) соблюдён. Обрезка имени и услуги — по code points, суррогатная пара не разрывается (`PushTextsTest`).
- **Логи**: только `appointmentId`, `device` (id) и `code`. Код ошибки FCM проходит regex `^[A-Z_]{1,40}$`, поэтому тело ответа и инъекция в лог невозможны. Исключения — через `SafeThrowable` (только классы). `toString()` у `PushMessage`, `PushTarget` и `Booking` → `[***]`, есть тест. Log-capture-тест с маркером имени есть (`onlineBookingPushesAzTextAfterTheResponseAndLogsNoPii`). Stub пишет только `appointmentId`.
- **Секреты**: ключ берётся только из `FCM_CREDENTIALS`. Ошибка парсинга выбрасывается без cause, чтобы сообщение не процитировало ключ (тест с маркером). В тестах ключ RSA генерируется на лету (`TestFcmCredentials`), реального ключа и `google-services`/service-account JSON в репозитории нет. Actuator открывает только `health` без деталей, поэтому `/actuator/env` значение не покажет.
- **OAuth**: assertion RS256, `aud` = адрес token endpoint из конфигурации, срок 1 ч (максимум Google), scope только `firebase.messaging`. Access-токен кешируется в памяти и нигде не пишется.
- **Изоляция**: выборка записи — по `a.id AND a.business_id`, join клиента — по композитному ключу. Получатели — устройства владельцев этого бизнеса (`business_members.role = 'owner'`, D-59). `deleteById` берёт id только из нашей же выборки.
- **Booking не зависит от push**: listener только ставит задачу в планировщик, исключение при публикации события не меняет 201 (`PublicBookingService`, тест `fcmDownForAllRetriesKeepsTheBookingAndLogsPushFailed`).
- **NOTIFY-01 F-1 исправлен**: `SessionService.revokeAll` удаляет устройства пользователя. `device_reassigned_total` (F-2a) на месте.
- Новых зависимостей нет (`pom.xml` не менялся; jjwt уже был).

## Не проверено
- Реальный FCM: все ответы в тестах смоделированы локальным HTTP-сервером. Формат `BadRequest.fieldViolations` для невалидного токена я взяла из документации FCM, живым ответом не подтверждала. Перед правкой F-1 Rufat стоит один раз отправить на stg-проект заведомо битый токен и посмотреть фактическое тело ответа (без логирования токена).
- JVM-флаги и truststore финального Docker-образа и хостинга (деплоя ещё нет). Qabil должен убедиться, что там нет отключения проверки TLS/hostname.
- Как ОС показывает уведомление на заблокированном экране (Android `PRIVATE`, настройка превью на iOS) — это проверка на устройствах при mobile-интеграции push (Q-60 f).
- Mobile-часть (обработка нажатия: открыть только свою запись, нет PII в логах Dio/Crashlytics) в этот PR не входит.
- `revokeAllExcept` (AUTH-03) устройства не удаляет. Это вне PR, напоминание по NOTIFY-01 F-7 для спеки AUTH-03.
- Юридическое соответствие закону АР о персональных данных (передача имени клиента в Google и Apple) — вопрос к юристу.
