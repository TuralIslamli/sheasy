# Runbook эксплуатации Sheasy (R1)

Задача: R1-06 (часть без облака) и TECH-20 (`HMAC_SECRET`, Leyla BOOKING-02 F-5). Автор: Qabil (DevOps). Дата: 22.12.2026.
Основание: D-109 (пока без затрат и без облака), `docs/SECURITY.md`, ревью Leyla в `docs/security/` (BOOKING-01 F-1/F-3, BOOKING-02 F-5, NOTIFY-02 F-2, CLIENT-01, AUTH-01), `docs/infra/deploy-plan.md`, код `apps/backend` и `apps/web` на коммите `1dda51e`.

Цель: в день деплоя всё делается по этому документу механически. Облачных аккаунтов ещё нет, поэтому платформенные шаги написаны в общем виде (Render / Vercel / Cloudflare — по плану D-37, но подходит и для другого хостинга).

**Пометки в тексте:**
- **[проверено локально 22.12.2026]** — я запускал это сам (Docker 29, PostgreSQL 16.16, Redis 7, backend из `main` @ `1dda51e`, профиль `dev`).
- **[по коду]** — прочитано в коде, файл указан; отдельно не запускалось.
- **[допущение]** — моё знание или ожидание; проверить в день деплоя на реальной платформе.

Секретов в этом файле нет и не должно быть. Секреты не пишутся в чат, в issue, в PR, в логи CI.

---

## 1. Переменные окружения и секреты

### 1.1. Общие правила

1. **Каждое окружение (`dev`, `stg`, `prod`) — свои значения.** Окружения никогда не делят БД, Redis, ключи JWT, `HMAC_SECRET`, `OTP_PEPPER`, `WEB_INTERNAL_KEY`, ключ FCM.
2. **Где хранятся:** секреты backend — в secret store хостинга backend (Environment Group / Secrets на окружение). Секреты web — в server-side переменных Vercel. Секреты деплоя и бэкапа — в GitHub Environments `prod` и `backup`. Приватный ключ `age` — **только** в менеджере паролей Tural.
3. **Отдельно от бэкапов БД.** Ни один секрет из таблицы 1.2 не кладётся в бакет бэкапов, в дамп, в тот же архив или в ту же папку. Особенно `HMAC_SECRET`: с ним и дампом БД хеши телефонов (`online_bookings.client_phone_hash`) перебираются за минуты (Leyla BOOKING-02 F-5).
4. **Генерация — на Mac Tural**, значение сразу вставляется в поле secret store и нигде не сохраняется. Чтобы значение не попало в историю терминала и на экран, пишем его сразу в буфер обмена: `openssl rand -hex 32 | pbcopy`, вставили, затем очистили буфер (`pbcopy < /dev/null`).
5. Backend читает все секреты **только при старте**. Любая смена секрета = перезапуск (redeploy) backend.
6. При старте в `stg`/`prod` backend сам проверяет конфигурацию и падает с понятной ошибкой (имена переменных, без значений), если что-то не так — `RequiredConfigGuard`, `SheasyProperties`, `JwtKeys`, `PushSenderConfig` **[по коду]**. Значит, ошибку в секрете видно сразу по упавшему деплою, а не по жалобам пользователей.

### 1.2. Backend (`apps/backend`), профиль `prod`

Обязательные в `stg`/`prod` — список `RequiredConfigGuard.REQUIRED_IN_DEPLOYED` **[по коду]**. Без любой из них backend не стартует.

| Переменная | Секрет | Назначение | Формат и как получить |
|---|---|---|---|
| `SPRING_PROFILES_ACTIVE` | нет | профиль | `prod` (на облачном dev — `stg`, см. `deploy-plan.md` §9 вопрос 1). Ровно один из `dev, test, stg, prod`, иначе старт падает |
| `DB_URL` | нет* | JDBC-адрес PostgreSQL 16 | `jdbc:postgresql://<host>:5432/<db>?sslmode=require` (TLS — §3.1). *Если провайдер даёт URL с паролем внутри — это секрет, пароль выносим в `DB_PASSWORD` |
| `DB_USER` | нет | пользователь приложения | из панели БД; владелец схемы (Flyway создаёт и меняет таблицы) |
| `DB_PASSWORD` | **да** | пароль БД | генерирует провайдер БД или `openssl rand -hex 24` |
| `REDIS_URL` | **да** (содержит пароль) | Redis 7 | `rediss://default:<пароль>@<host>:<port>` — `rediss` с двумя `s` = TLS (§3.1). Redis — standalone, не Cluster (SECURITY.md, AUTH-01) |
| `JWT_PRIVATE_KEY` | **да** | подпись access-токенов RS256 | PKCS#8 PEM (`-----BEGIN PRIVATE KEY-----`), RSA ≥ 2048 бит. Переводы строк можно заменить на `\n` **[по коду, `JwtKeys`]**. Генерация — §2.3 |
| `JWT_PUBLIC_KEY` | нет (но хранится рядом) | проверка подписи | X.509 PEM (`-----BEGIN PUBLIC KEY-----`) из той же пары; несовпадение пары → старт падает |
| `JWT_KID` | нет | `kid` в заголовке токена | строка вида `prod-2026-12`; при каждой ротации новое значение |
| `HMAC_SECRET` | **да** | HMAC-SHA256 псевдонимы IP, device id, телефона и e-mail (лимиты, логи, Redis-ключи, `online_bookings`), ключ шифрования e-mail в Redis-челлендже, хеш тела идемпотентности | **32 случайных байта в hex = 64 символа**: `openssl rand -hex 32`. Код проверяет только длину ≥ 32 символа, случайность — на нас (Leyla BOOKING-02 F-5) |
| `OTP_PEPPER` | **да** | перец в SHA-256 хеше кода входа (Redis) | `openssl rand -hex 32` |
| `WEB_INTERNAL_KEY` | **да** | ключ `X-Internal-Key` от SSR сайта → общий бакет 600/мин вместо лимита по IP | ≥ 32 байт, иначе старт падает: `openssl rand -hex 32`. **То же значение** — в Vercel как `SHEASY_INTERNAL_API_KEY` (§1.3) |
| `FCM_CREDENTIALS` | **да** | JSON-ключ service account Firebase (текст JSON целиком) | §2.6. Невалидный ключ → старт падает |
| `TRUSTED_PROXY_HOPS` | нет | сколько прокси перед backend (для IP клиента) | число, подбирается на окружении тестом подмены `X-Forwarded-For` (`deploy-plan.md` §5) |
| `EMAIL_PROVIDER` | нет | провайдер писем с кодом входа | строка `[a-z][a-z0-9-]*`. В `prod` значение `stub` запрещено (D-66). Провайдер ещё не выбран — до выбора `prod` не стартует |
| `EMAIL_PROVIDER_API_KEY` | **да** | ключ API почтового провайдера | из аккаунта провайдера; обязателен, если `EMAIL_PROVIDER` ≠ `stub` |
| `SUPPORT_EMAIL` | нет | адрес поддержки в письмах/ответах | например `support@sheasy.az` |
| `SUPPORT_ACTORS` | нет | кто может вызывать инструменты поддержки (`/app/sheasy-support`, заголовок `X-Support-Actor`) | список через запятую, каждое имя `^[a-z][a-z0-9_-]{1,31}$`. Пока Render Hobby и Render-логин только у Tural — `tural` (S1). Второе имя — только вместе с личным Render-логином (Pro, S8). Пусто → старт падает |
| `TERMS_VERSION`, `PRIVACY_POLICY_VERSION` | нет | версии опубликованных текстов | дата `YYYY-MM-DD` версии (Q-56). Меняется одним деплоем вместе с текстом на сайте (Leyla BOOKING-02 F-6) |

Необязательные (есть значения по умолчанию в `application.yml`) **[по коду]**:

| Переменная | По умолчанию | Когда задавать |
|---|---|---|
| `WEB_DOMAIN`, `API_DOMAIN` | `sheasy.az`, `api.sheasy.az` | на `dev`/`stg` — свои домены |
| `CORS_ALLOWED_ORIGINS` | `https://${WEB_DOMAIN}` | если web на другом домене |
| `TRUSTED_PROXY_CLOUDFLARE`, `CLOUDFLARE_IP_RANGES` | `false`, пусто | `true` + официальный список диапазонов Cloudflare (IPv4 и IPv6), если перед API включён proxy Cloudflare (§3.4) |
| `ALLOWED_MOBILE_PREFIXES` | `10,50,51,55,60,70,77,99` | после сверки с официальным источником |
| `EMAIL_FROM`, `EMAIL_DAILY_CAP` | `Sheasy <no-reply@sheasy.az>`, `500` | по провайдеру |
| `EMAIL_HTTP_PROVIDER_NAME`, `EMAIL_HTTP_URL` | пусто | при подключении HTTP-провайдера писем (только `https` в `stg`/`prod`) |
| `OTP_ADDR_HOURLY`, `OTP_ADDR_DAILY`, `OTP_IP_HOURLY`, `OTP_IP_DAILY`, `OTP_VERIFY_IP_HOURLY`, `OTP_USER_DAILY`, `SOCIAL_IP_15MIN` | 5, 10, 10, 30, 30, 5, 20 | только по решению команды |
| `BOOKING_IP_MASTER_DAILY` | 8 | только по решению команды (Leyla). L7, записи к одному мастеру из одной сети за 24 ч: один человек забивает календарь мастера под разными номерами. `10` — только вместе с капчей (TECH-63); при выключении капчи вернуть значение по умолчанию. Должно быть меньше `BOOKING_MASTER_DAILY`. Не целое ≥ 1 — старт падает с именем переменной |
| `BOOKING_IP_HOURLY` | 30 | только по решению команды (Leyla). L4, попытки записи из одной сети за 60 мин ко всем мастерам, неудачные тоже: скрипты и всплески. `60` — только вместе с капчей (TECH-63); при выключении капчи вернуть значение по умолчанию. Не целое ≥ 1 — старт падает с именем переменной |
| `BOOKING_IP_DAILY` | 100 | только по решению команды (Leyla). L4, то же за 24 ч: медленные скрипты, которые не достигают часового лимита. `300` — только вместе с капчей (TECH-63); при выключении капчи вернуть значение по умолчанию. Не целое ≥ 1 — старт падает с именем переменной |
| `BOOKING_PHONE_MASTER_FUTURE` | 2 | только по решению команды (Leyla). L1, будущие записи одного номера к одному мастеру: клиент занимает много времени сразу. Не целое ≥ 1 — старт падает с именем переменной |
| `BOOKING_PHONE_DAILY` | 5 | только по решению команды (Leyla). L2, записи одного номера за 24 ч ко всем мастерам: массовые записи на один (или чужой) номер. Не целое ≥ 1 — старт падает с именем переменной |
| `BOOKING_DEVICE_DAILY` | 5 | только по решению команды (Leyla). L3, записи одного устройства за 24 ч ко всем мастерам: один браузер меняет номера. Не целое ≥ 1 — старт падает с именем переменной |
| `BOOKING_MASTER_DAILY` | 20 | только по решению команды (Leyla). L5, онлайн-записи одного мастера за 24 ч: календарь забивают из многих сетей. Не целое ≥ 1 — старт падает с именем переменной |
| `SLUG_RESERVED`, `SLUG_RESERVED_PREFIXES` | список в `application.yml` | значение **заменяет** весь список; без брендовых токенов старт падает |
| `BOOKING_CAPTCHA_ENABLED` | `false` | `true` только вместе с `TURNSTILE_SECRET_KEY` |
| `TURNSTILE_SECRET_KEY` | пусто | **секрет**; из Cloudflare Turnstile; обязателен при `BOOKING_CAPTCHA_ENABLED=true` |
| `GOOGLE_CLIENT_IDS` | пусто | OAuth client id из Google Cloud Console. Пока не обязателен: вход через Google (AUTH-02) ещё не в коде. Станет обязательным вместе с AUTH-02 |
| `APPLE_BUNDLE_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` (**секрет**, ключ `.p8`), `APPLE_TOKEN_ENC_KEY` (**секрет**, AES-256-GCM, `openssl rand -base64 32`, ровно 32 байта по спеке AUTH-02 п. 7a) | пусто | Sign in with Apple, из Apple Developer (D-64). Пока не обязательны: AUTH-02 ещё не в коде, аккаунта Apple нет (D-109). Станут обязательными вместе с AUTH-02 |
| `SUPPORT_ENABLED`, `SUPPORT_PORT` | `true`, `8081` | порт инструментов поддержки, слушает только `127.0.0.1` внутри контейнера. Нигде не публикуется (нет в `EXPOSE`, compose, Render). Выключать (`false`) только если нужно отключить инструменты поддержки |
| `SERVER_PORT` | `8080` (в Dockerfile) | платформа должна слать трафик на этот порт (на Render — `PORT=8080`) |

**Пустые значения лимитов.** Переменная `BOOKING_…`, которая задана, но пуста (например, `BOOKING_IP_HOURLY=`), останавливает старт так же, как неверное значение, и журнал называет её имя. Если своё значение не нужно, строку убирают из файла окружения целиком: тогда действует значение по умолчанию (проверено на живом сервере 24.12, TECH-137).

**Не читаются кодом:** `SMS_PROVIDER`, `SMS_DAILY_CAP` — остаток до перехода на вход по e-mail (D-56); из `infra/.env.example` и `deploy-plan.md` убраны. В облако не заводим.

### 1.3. Web (`apps/web`, Vercel) **[по коду, `apps/web/.env.example`, `src/lib/*.ts`]**

| Переменная | Секрет | Назначение |
|---|---|---|
| `SHEASY_INTERNAL_API_KEY` | **да** | значение `WEB_INTERNAL_KEY` backend этого же окружения. **Без префикса `NEXT_PUBLIC_`**, иначе попадёт в браузер |
| `WEB_DOMAIN` | нет | `sheasy.az` |
| `NEXT_PUBLIC_API_DOMAIN` | нет (публичный) | `api.sheasy.az` |
| `NEXT_PUBLIC_API_BASE_URL` | нет (публичный) | `https://api.sheasy.az/v1` |
| `NEXT_PUBLIC_TURNSTILE_SITE_KEY` | нет (публичный) | site key Turnstile |

### 1.4. GitHub Environments и вне платформ

| Где | Имя | Секрет | Назначение |
|---|---|---|---|
| Environment `prod` | `RENDER_PROD_DEPLOY_HOOK`, `VERCEL_TOKEN` | **да** | prod-деплой (`deploy-prod.yml`, пишется после аккаунтов) |
| Environment `prod` | `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID` | нет | идентификаторы проекта |
| Environment `backup` | `BACKUP_DATABASE_URL` | **да** | URL read-only пользователя БД (`sslmode=require`) для `db-backup.yml` |
| Environment `backup` | `BACKUP_S3_ACCESS_KEY_ID`, `BACKUP_S3_SECRET_ACCESS_KEY` | **да** | ключ R2 только на этот бакет |
| Environment `backup` (variables) | `BACKUP_AGE_RECIPIENT`, `BACKUP_S3_ENDPOINT`, `BACKUP_S3_BUCKET` | нет | публичный ключ `age1…`, endpoint и бакет |
| Repository variable | `DB_BACKUP_ENABLED` | нет | `true` включает ночной бэкап |
| Менеджер паролей Tural | приватный ключ `age` (`AGE-SECRET-KEY-1…`) | **да** | расшифровка бэкапов. **Никогда** не в GitHub, хостинге, репозитории, рядом с бэкапами |

---

## 2. Ротация ключей

### 2.1. Когда ротировать

- **Немедленно:** подозрение на утечку (секрет попал в чат, лог, скриншот, репозиторий, образ), ушёл человек с доступом к secret store.
- **Планово:** `FCM_CREDENTIALS` — каждые 90 дней (Leyla NOTIFY-02 F-2). Остальные — раз в год или при смене хостинга. Напоминание — в `docs/product/status.md` (ведёт Nigar).
- Ротация на `prod` — изменение production, поэтому делается с согласия Tural (CLAUDE.md). При утечке — сначала ротация, потом отчёт: ждать нельзя, а ротация ничего не публикует.

### 2.2. Общий порядок для любого секрета backend

1. Сгенерировать новое значение (§1.1 п. 4).
2. Заменить значение в secret store окружения.
3. Перезапустить backend (redeploy). Если новое значение неверного формата — деплой упадёт на старте и старая версия продолжит работать **[допущение: zero-downtime deploy платформы, сверить]**.
4. Проверить: `GET /actuator/health` = `200`, вход по коду работает, в логах нет всплеска ошибок.
5. Отозвать старое значение там, где оно выдано (IAM Google, панель провайдера).
6. Записать дату ротации (без значения) в журнал — строка в `status.md` через Nigar.

### 2.3. JWT (`JWT_PRIVATE_KEY`, `JWT_PUBLIC_KEY`, `JWT_KID`)

Генерация пары (на Mac Tural, файлы — во временной папке, удалить после вставки):

```bash
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out jwt.key   # PKCS#8 PEM
openssl rsa -in jwt.key -pubout -out jwt.pub                                 # X.509 PEM
pbcopy < jwt.key   # вставить в JWT_PRIVATE_KEY
pbcopy < jwt.pub   # вставить в JWT_PUBLIC_KEY
rm -P jwt.key jwt.pub; pbcopy < /dev/null
```

Порядок: заменить все три переменные **одновременно** (новый `JWT_KID`, например `prod-2027-01`) → redeploy.

**Последствия [по коду, `JwtKeys`, `JwtService`, `SessionService`]:** backend держит один ключ и принимает только свой `kid`. Все выданные access-токены (живут 15 мин) сразу получают `401`. Refresh-токены — случайные строки в Redis, от JWT-ключа не зависят: приложение обновляет access-токен через `POST /v1/auth/refresh` и пользователь **не разлогинивается** **[допущение: мобильное приложение на `401` делает refresh — по спеке AUTH-01, на устройстве не проверял]**. Если утёк именно приватный ключ, дополнительно сбросить сессии нельзя одной командой: refresh-токены не связаны с JWT-ключом, и атакующий мог выпускать access-токены только до ротации — ротации достаточно.

### 2.4. `HMAC_SECRET` (TECH-20, Leyla BOOKING-02 F-5)

Генерация: `openssl rand -hex 32`. Порядок — §2.2.

**Последствия [по коду, `PiiHasher`, `ChallengeEmailCipher`, `OnlineBookingRepository`, `BookingIdempotency`]:**
- Окна лимитов на хешах начинаются заново: Redis-лимиты по IP и e-mail (OTP, соц-вход, публичные GET/POST) — до 24 ч; лимиты онлайн-записи из БД L2, L3, L7 — до 24 ч.
- **L1** (не больше 2 будущих онлайн-записей одного телефона у мастера) перестаёт видеть записи, созданные до ротации, пока те не пройдут — это может быть несколько недель. Принято Leyla для R1.
- Коды входа, отправленные до ротации, не проверяются (e-mail в челлендже зашифрован ключом из `HMAC_SECRET`): пользователь запрашивает код ещё раз. Челлендж живёт 10 мин.
- Повтор онлайн-записи с тем же `Idempotency-Key`, начатой до ротации, получит конфликт, а не сохранённый ответ (окно до 24 ч). Практически не встречается.
- Старые `ipHash` в логах и хеши в `online_bookings` больше не связываются с новыми. Версия ключа в таблице не нужна (Leyla).
- Сессии, данные мастеров и клиентов не затрагиваются.

Хранение: только secret store. **Не** в бакете бэкапов, **не** в менеджере паролей рядом с ключом `age` (разные записи; лучше разные хранилища).

### 2.5. `WEB_INTERNAL_KEY` (Leyla BOOKING-01 F-3)

Backend держит **один** ключ, двухключевого периода нет **[по коду, `PublicGetLimit`]**. Поэтому между обновлением backend и web есть окно, когда ключи не совпадают.

Порядок (минимизирует окно):
1. `openssl rand -hex 32`.
2. Vercel: заменить `SHEASY_INTERNAL_API_KEY` в окружении (Production или Preview для dev) — **без** redeploy.
3. Backend: заменить `WEB_INTERNAL_KEY` → redeploy. Дождаться `200` на health.
4. Сразу redeploy web в Vercel (новое значение подхватывается при деплое **[допущение]**).
5. Проверить: страница мастера `https://sheasy.az/<slug>` открывается; метрика/счётчик `internal.key.invalid` перестал расти (до появления дашборда — в логах нет всплеска `429` на `/v1/public/masters/{slug}`).

**Последствия:** в окне (минуты) SSR-запросы сайта с неверным ключом не ломаются, а считаются в лимит по IP web-сервера — 120 запросов в минуту вместо 600. При малом трафике незаметно; при большом посетители увидят страницу «попробуйте через минуту». Мобильное приложение и данные не затрагиваются. Ротацию делать в тихие часы (ночь по Баку).

### 2.6. `FCM_CREDENTIALS` (Leyla NOTIFY-02 F-2)

Требования к ключу: свой Firebase/GCP-проект на каждое окружение; **отдельный** service account для backend (не автоматический `firebase-adminsdk-…`) с ролью `roles/firebasecloudmessaging.admin` или кастомной ролью только с `cloudmessaging.messages.create`; без Editor/Owner/Firebase Admin. Значение — только в secret store, не в репозитории, образе, build args, логах CI. У разработчиков prod-ключа нет.

Ротация (каждые 90 дней и при утечке):
1. Google Cloud Console → IAM → Service accounts → наш аккаунт → Keys → Add key → JSON. Файл скачивается.
2. Содержимое JSON целиком → `FCM_CREDENTIALS` в secret store. Файл удалить (`rm -P`), корзину очистить.
3. Redeploy backend (ключ читается только при старте).
4. Проверить: тестовая онлайн-запись на тестового мастера → в логах `push_sent`; нет `push_failed` с `code=OAUTH_FAILED`.
5. Удалить старый ключ в IAM. На аккаунте не остаётся неиспользуемых ключей.

**Последствия:** между шагами 2–3 push уходят старым ключом (он ещё действует). Если удалить старый ключ раньше redeploy — push не уходят (`OAUTH_FAILED`) до перезапуска. Записи при этом создаются, теряются только уведомления.

Алерт: всплеск `push_failed` (Leyla) — правило в Sentry, когда будет аккаунт.

### 2.7. `OTP_PEPPER`

`openssl rand -hex 32`, порядок §2.2. **Последствия:** коды, отправленные до ротации (живут 10 мин), не подходят — пользователь запрашивает новый. Больше ничего.

### 2.8. Пароль БД (`DB_PASSWORD`, `BACKUP_DATABASE_URL`)

Hikari держит открытые соединения; новые соединения со старым паролем перестают открываться сразу после смены пароля в БД.

1. Сменить пароль пользователя приложения в панели провайдера (или `ALTER ROLE … PASSWORD …` от админа).
2. Сразу заменить `DB_PASSWORD` → redeploy.
3. Проверить health `200`.

**Последствия:** между шагами 1 и 2 возможны ошибки `500` и неудачный health (до 30 с ожидания соединения, §3.2) — простой порядка минут. Чтобы обойтись без простоя: создать второго пользователя с теми же правами, переключить `DB_USER`/`DB_PASSWORD`, после деплоя удалить старого **[допущение: на managed-провайдере может быть недоступно создание ролей — сверить]**. Пароль read-only пользователя бэкапа меняется так же, затем секрет `BACKUP_DATABASE_URL`; ночной бэкап до замены упадёт — запустить workflow вручную.

### 2.9. Пароль Redis (`REDIS_URL`)

Как §2.8: сменить пароль в панели → заменить `REDIS_URL` → redeploy. **Последствия:** в окне до redeploy все маршруты с лимитами и сессиями отвечают `500` (лимитер fail-closed, §3.2). Данные Redis (сессии) при смене пароля не теряются — пользователи остаются в системе **[допущение: провайдер меняет пароль без очистки данных]**.

### 2.10. Остальные секреты

| Секрет | Ротация | Последствия |
|---|---|---|
| `EMAIL_PROVIDER_API_KEY` | новый ключ в панели провайдера → secret store → redeploy → удалить старый | без ключа коды входа не уходят |
| `TURNSTILE_SECRET_KEY` | Cloudflare Turnstile → Rotate secret → secret store → redeploy | при включённой капче в окне записи получают `400 CAPTCHA_INVALID` |
| `APPLE_PRIVATE_KEY` | новый ключ в Apple Developer → `APPLE_PRIVATE_KEY` + `APPLE_KEY_ID` → redeploy → отозвать старый | когда AUTH-02 будет в коде |
| `APPLE_TOKEN_ENC_KEY` | **не ротировать без миграции.** По спеке AUTH-02 сохранённые Apple refresh-токены с другим ключом читаются как «нет токена» → при удалении аккаунта токен Apple не отзывается | при утечке — ротация + задача Rufat на перешифровку |
| `VERCEL_TOKEN`, `RENDER_PROD_DEPLOY_HOOK` | новый токен/хук → GitHub Environment `prod` → удалить старый | только деплой |
| `BACKUP_S3_*` | новый API-токен R2 → Environment `backup` → удалить старый | ночной бэкап до замены падает |
| Ключ `age` | новая пара; новый публичный ключ → `BACKUP_AGE_RECIPIENT`; **старый приватный хранить, пока живы бэкапы, зашифрованные им (30 дней)** | потеря приватного ключа = все внешние бэкапы нечитаемы |

---

## 3. Поведение и требования к инфраструктуре

### 3.1. TLS до БД и Redis

- PostgreSQL: в `DB_URL` параметр `sslmode=require` (шифрование) или `sslmode=verify-full` + сертификат CA провайдера (шифрование + проверка сервера). Цель для `prod` — `verify-full`, если провайдер даёт CA; иначе `require` **[допущение: способ получения CA зависит от провайдера]**. Внутренняя сеть провайдера без TLS допустима только если провайдер это явно гарантирует — записать решение здесь.
- Redis: схема `rediss://` в `REDIS_URL` включает TLS в Lettuce **[допущение по документации Spring Boot; локально не проверял — локальный Redis без TLS]**.
- Проверка в день деплоя: §4 пункт 3.

### 3.2. Health и отказ Redis/БД **[проверено локально 22.12.2026]**

Эндпоинты публичные (без токена): `/actuator/health`, `/actuator/health/liveness`, `/actuator/health/readiness`. Детали не показываются (`{"status":"UP"}`).

| Ситуация | `/actuator/health` | `/liveness`, `/readiness` | Остальное API |
|---|---|---|---|
| Всё работает | `200` | `200` | работает |
| Redis недоступен | **`503` через ≈ 2 с** | `200` | маршруты с лимитами/сессиями (вход, refresh, публичные страницы, запись) — `500 INTERNAL_ERROR` за ≈ 2 с (лимитер fail-closed); после возврата Redis всё восстанавливается без перезапуска |
| PostgreSQL недоступен | **`503` через ≈ 30 с** (таймаут пула Hikari) | `200` | запросы к БД падают; после возврата БД — восстанавливается без перезапуска |

Выводы для настройки платформы:
- **Health check платформы (решение «перезапустить / пустить трафик») — `/actuator/health/liveness`.** Если поставить `/actuator/health`, то при сбое Redis или БД платформа будет перезапускать здоровый backend по кругу и не пустит в работу новый деплой, хотя перезапуск не помогает. Liveness `200` означает, что приложение стартовало, а старт включает Flyway-миграции и проверку конфигурации.
- **Uptime-мониторинг (алерт людям) — `/actuator/health`** с таймаутом ≥ 35 с или «не `200` за 10 с = тревога». Он ловит и Redis, и БД.
- `HEALTHCHECK` в `docker/backend/Dockerfile` смотрит `/actuator/health/liveness` (Render его не использует, у него своя настройка Health Check Path — тоже `/liveness`).

Redis хранит **refresh-токены сессий** (`rt:*`, 30 дней) **[по коду, `SessionService`]**, а не только счётчики. Потеря данных Redis = **все пользователи разлогинены** (вход заново по коду из e-mail). Данные мастеров не теряются. Отсюда требования к Redis на `prod`:
- persistence **AOF обязательна** (решение Nigar, PO): тариф без persistence (например, Render Key Value Free) для `prod` не берём;
- `maxmemory-policy noeviction` **обязательно**: вытеснение ключей разлогинит людей и ослабит лимиты; при нехватке памяти лучше ошибка записи и алерт **[допущение: проверить настройку у провайдера]**;
- standalone, не Cluster.

### 3.3. WAF / лимит перед web (Leyla BOOKING-01 F-1)

В коде web (Fidan) уже есть проверка формата slug; кэша страницы нет (`cache: 'no-store'`, TECH-62). Перед публичным запуском страницы записи нужен **лимит по IP клиента до SSR**:
- Vercel Firewall rate limit или Cloudflare WAF rate limiting rule на `sheasy.az/*`, например 60 запросов в минуту с одного IP на пути страниц мастеров, действие — challenge/block на 1 мин **[допущение: доступность rate limiting на бесплатных планах Vercel/Cloudflare не проверена]**.
- Проверка: скрипт 100 запросов за минуту к `https://sheasy.az/no-such-slug-<n>` с одного IP → после порога ответы WAF (`429`/challenge), страница существующего мастера с другого IP открывается.

### 3.4. CDN / proxy перед API

Если перед `api.sheasy.az` включён proxy Cloudflare:
- `TRUSTED_PROXY_CLOUDFLARE=true`, `CLOUDFLARE_IP_RANGES` — официальный список IPv4 **и** IPv6 диапазонов Cloudflare; `TRUSTED_PROXY_HOPS` — по замеру. Backend берёт `CF-Connecting-IP` только если соединение пришло из этих диапазонов **[по коду, `ClientIpResolver`]**.
- SSL/TLS mode — Full (strict).
- **API не кешируется на CDN.** Ответы с токеном — `Cache-Control: no-store`, публичные `404`/`429` — без `public` (тесты backend). Правило Cloudflare «Cache Level: Bypass» для `api.sheasy.az/*`, без «Cache Everything».
- Проверка: два одинаковых `GET /v1/public/masters/<slug>` → заголовок `cf-cache-status` не `HIT`.

Если proxy не включён — `TRUSTED_PROXY_CLOUDFLARE=false`, остальное по замеру `TRUSTED_PROXY_HOPS`.

### 3.5. IPv6

Лимиты по IP считают IPv6 по префиксу `/64`, IPv4-mapped IPv6 — как IPv4 (тест backend, SECURITY.md). На окружении проверить: есть ли AAAA-запись у `api.sheasy.az` и `sheasy.az`; запрос по IPv6 (`curl -6 https://api.sheasy.az/actuator/health`) проходит; тест подмены `X-Forwarded-For` (`deploy-plan.md` §5) повторить и с IPv6-клиента (мобильный интернет обычно даёт IPv6), если он доступен.

### 3.6. Логи PostgreSQL (Leyla CLIENT-01)

На `stg`/`prod`: `log_error_verbosity = terse`, `log_parameter_max_length = 0`, `log_parameter_max_length_on_error = 0`, `log_statement = none` (или `ddl`); хранение логов сервера ≤ 30 дней. Проверка: вызвать нарушение уникальности (например, создать клиента с уже существующим телефоном у того же мастера) → в логе сервера БД нет телефона.

---

## 4. Чеклист дня деплоя

Отмечать по ходу, результат — в PR/отчёт Nigar (без значений секретов).

**До деплоя**
1. [ ] Все переменные §1.2 заведены в secret store окружения, значения свои для окружения; `SPRING_PROFILES_ACTIVE=prod`. В web — §1.3.
2. [ ] Регион БД, Redis, backend, бэкапов — ЕС (Франкфурт) или по решению Tural/юриста (Q-55). Записать фактические регионы.
3. [ ] TLS до БД: в `DB_URL` `sslmode=require|verify-full`; проверка с машины, где есть доступ: `psql "<url>&sslmode=require" -c 'select ssl from pg_stat_ssl where pid = pg_backend_pid()'` → `t`. TLS до Redis: `REDIS_URL` начинается с `rediss://`; `redis-cli --tls -u "$REDIS_URL" ping` → `PONG`.
4. [ ] Redis `prod` (хранит refresh-токены `rt:*`): standalone, persistence **AOF** включена, `maxmemory-policy noeviction` — обязательно (§3.2). Проверка: в панели провайдера или `redis-cli --tls -u "$REDIS_URL" CONFIG GET appendonly` → `yes`, `CONFIG GET maxmemory-policy` → `noeviction` (если `CONFIG` закрыт провайдером — скриншот настроек).
5. [ ] Логи PostgreSQL по §3.6.
6. [ ] Health check платформы → `/actuator/health/liveness` (§3.2).

**Деплой**
7. [ ] Prod-деплой — только после явного «да» Tural (CLAUDE.md). Тег `vX.Y.Z` → `deploy-prod.yml` → подтверждение Tural.
8. [ ] Старт backend без ошибок `RequiredConfigGuard`; Flyway применил миграции.

**После деплоя**
9. [ ] `curl -sS -o /dev/null -w '%{http_code}' https://api.sheasy.az/actuator/health` → `200`; `https://sheasy.az/` → `200`.
10. [ ] Сбой Redis на `dev`/`stg` (остановить или сменить пароль на неверный): `/actuator/health` → `503`, `/liveness` → `200`, платформа **не** перезапускает backend по кругу; после возврата — `200` без перезапуска.
11. [ ] Тест подмены `X-Forwarded-For` и подбор `TRUSTED_PROXY_HOPS` (`deploy-plan.md` §5), в том числе с IPv6 (§3.5).
12. [ ] CDN перед API не кеширует (§3.4); `curl -sI https://api.sheasy.az/actuator/health` содержит `strict-transport-security`.
13. [ ] WAF/лимит перед web работает (§3.3) — до публичного запуска страницы записи.
14. [ ] `WEB_INTERNAL_KEY` не в бандле: после сборки web поиск значения в `.next/static` = 0 совпадений; страница мастера открывается (ключ совпадает).
15. [ ] Push: тестовая запись → `push_sent` (ключ FCM верный, §2.6).
16. [ ] Вход по коду из e-mail на реальный адрес проходит (`EMAIL_PROVIDER` не `stub`).
17. [ ] Бэкапы: `DB_BACKUP_ENABLED=true`, ручной запуск `db-backup.yml` зелёный, файл в бакете; **restore drill на этом файле (§5.3) до запуска R1**; PITR провайдера включён.
18. [ ] Мониторинг: uptime-чек `https://api.sheasy.az/actuator/health` и `https://sheasy.az/` раз в 5 мин → email Tural; Sentry (EU, `sendDefaultPii=false`) — по решению Tural и после ревью Leyla; алерты `push_failed`, лимиты.
19. [ ] Записать в `status.md` (через Nigar): дату деплоя, версию, регионы, что из чеклиста не сделано.

**Откат:** `deploy-plan.md` §3 «Откат». Миграции только вперёд и обратно совместимые, поэтому откат кода не требует отката схемы.

---

## 5. Бэкап и восстановление PostgreSQL

### 5.1. Что есть

| Слой | Что | Срок |
|---|---|---|
| Провайдер | PITR/снапшоты managed Postgres (у Render Hobby — 3 дня, `deploy-plan.md` §6) | по тарифу |
| Наш дамп | `.github/workflows/db-backup.yml` каждый день 04:17 по Баку: `scripts/db-backup.sh` → `pg_dump -Fc` сразу в `age` (публичный ключ) → R2 (EU), lifecycle 30 дней. Незашифрованный дамп не касается диска, не попадает в артефакты и логи | 30 дней |
| Redis | не бэкапится; потеря = все разлогинены (§3.2) | — |

Приватный ключ `age` — только в менеджере паролей Tural. `HMAC_SECRET` и прочие секреты — **не** в бакете и не рядом с ключом `age` (§1.1 п. 3).

### 5.2. Восстановление при аварии (prod)

Кто решает: Nigar сообщает Tural; восстановление `prod` — с согласия Tural. Порядок выбора источника: сначала PITR провайдера (точнее по времени), наш дамп — если PITR недоступен или провайдер потерян.

**Вариант A — PITR провайдера:** восстановить в **новую** БД на нужный момент (не поверх рабочей) → проверить её (шаг 5 ниже) → переключить `DB_URL`/`DB_USER`/`DB_PASSWORD` backend на неё → redeploy.

**Вариант B — наш дамп (на Mac Tural, приватный ключ не покидает машину):**

```bash
# 1. Скачать нужный файл из R2 (через панель Cloudflare или aws-cli с endpoint R2) в папку вне репозитория.
# 2. Создать пустую БД у провайдера (или новый сервер), получить её URL. Пользователь — будущий DB_USER приложения.
# 3. Восстановить: дамп расшифровывается в поток, на диск не пишется.
age --decrypt --identity <файл ключа из менеджера паролей> sheasy-prod-<дата>.dump.age \
  | pg_restore --no-owner --no-acl --exit-on-error --dbname="postgresql://<user>:<pwd>@<host>:5432/<db>?sslmode=require"
# 4. Удалить файл ключа и дамп с диска (rm -P), очистить корзину.
```

5. Проверка новой БД: число строк в `businesses`, `clients`, `appointments` сопоставимо с ожидаемым; `select max(installed_rank), max(version) from flyway_schema_history` совпадает с версией кода.
6. Переключить `DB_*` backend на новую БД → redeploy. Flyway при старте проверяет checksum миграций: если схема не та — backend не стартует, старая версия продолжает работать.
7. Health `200`, вход, открытие записи мастера. Сообщить Tural, какой момент времени восстановлен (данные после него потеряны — мастера вносят заново).
8. Пароль, использованный при восстановлении, — ротировать (§2.8), если он проходил через чужие машины.

`pg_restore` версии ≥ 16 (как сервер). На Mac: `brew install postgresql@16 age`.

### 5.3. Restore drill (учение)

Когда: до запуска R1 — один раз на реальном дампе prod; дальше — раз в месяц и после смены хостинга или версии PostgreSQL. Где: только локально (Mac Tural), приватный ключ в CI не уходит.

Быстрая проверка файла (создаёт временную БД, считает строки, удаляет её):

```bash
docker compose -f infra/docker-compose.test.yml up -d --wait          # локальный Postgres 16 на 5433
AGE_IDENTITY_FILE=<файл ключа> \
RESTORE_DATABASE_URL=postgresql://sheasy:sheasy_test@127.0.0.1:5433/postgres \
  scripts/db-restore-check.sh sheasy-prod-<дата>.dump.age
docker compose -f infra/docker-compose.test.yml down                   # данные в tmpfs, исчезают
```

Полное учение (как авария, вариант B, плюс запуск приложения на восстановленной БД):

```bash
docker run -d --name sheasy-drill-pg -e POSTGRES_DB=sheasy_restored -e POSTGRES_USER=sheasy_app \
  -e POSTGRES_PASSWORD=drill_only -p 127.0.0.1:5434:5432 --tmpfs /var/lib/postgresql/data postgres:16-alpine
age --decrypt --identity <файл ключа> <файл>.dump.age \
  | pg_restore --no-owner --no-acl --exit-on-error \
      --dbname=postgresql://sheasy_app:drill_only@127.0.0.1:5434/sheasy_restored
# backend на восстановленной БД (Redis — из docker-compose.test.yml на 6380)
SPRING_PROFILES_ACTIVE=dev DB_URL=jdbc:postgresql://127.0.0.1:5434/sheasy_restored DB_USER=sheasy_app \
  DB_PASSWORD=drill_only REDIS_URL=redis://127.0.0.1:6380 SERVER_PORT=18080 \
  java -jar apps/backend/target/sheasy-backend-*.jar
curl -s http://127.0.0.1:18080/actuator/health                  # {"status":"UP"}
docker rm -f sheasy-drill-pg                                     # данные в tmpfs, исчезают
```

Критерии успеха: `pg_restore` без ошибок; счётчики строк совпадают с исходной БД; backend стартует (Flyway «Successfully validated»), health `200`, публичная страница мастера отвечает `200`; неверный ключ `age` → ошибка, временные БД удалены. Записать дату, размер файла, время восстановления, результат — в `status.md` через Nigar. Учение на реальном дампе prod делается с реальными персональными данными: только на Mac Tural, контейнер с `tmpfs`, после — удалить файлы.

**Журнал учений**

| Дата | Источник | Результат |
|---|---|---|
| 22.12.2026 | Синтетическая БД (20 мастеров, 20 slug, 500 клиентов с телефонами `+99450…`) на `docker-compose.test.yml`, схема из Flyway V1 текущего `main`. Ключ `age` создан на время учения и удалён | **[проверено локально]** `db-backup.sh`: rc 0, 76 662 байт, 0,45 с; открытого текста телефонов в файле 0. `db-restore-check.sh`: восстановление без ошибок, счётчики 20/20/500 совпали, временная БД удалена. Неверный ключ → rc ≠ 0. Полное учение: восстановление в новый контейнер Postgres 16.16 под другим владельцем (`--no-owner`) → те же счётчики; backend стартовал на нём (Flyway validated, health `200`, `GET /v1/public/masters/drill-master-7` → `200`) |
| до запуска R1 | реальный дамп prod из R2 | **не проверено** — нет облака (D-109) |

---

## 6. Что проверено и что нет

**Проверено локально 22.12.2026:** поведение health при отказе Redis и БД (§3.2); бэкап, проверка восстановления и полное восстановление с запуском backend (§5.3); неверный ключ `age` даёт ошибку.

**По коду (не запускалось):** список и форматы переменных (§1.2–1.3); последствия ротаций JWT, `HMAC_SECRET`, `WEB_INTERNAL_KEY`, `OTP_PEPPER` (§2); refresh-токены в Redis; доверие к `CF-Connecting-IP` только из диапазонов Cloudflare.

**Допущения (проверить в облаке):** `rediss://` и `sslmode` на реальном провайдере; zero-downtime deploy и откат платформы; поведение мобильного приложения на `401` после ротации JWT; rate limiting на бесплатных планах Vercel/Cloudflare; смена пароля Redis/БД без потери данных; создание ролей на managed Postgres; настройки persistence и `maxmemory-policy` Redis у провайдера; выгрузка из R2 и lifecycle 30 дней.

## 7. Что ждёт облака (D-109)

Аккаунты, регионы, заведение секретов, `deploy-prod.yml`, health check платформы, TLS до БД/Redis на реальном провайдере, WAF/rate limit перед web, CDN и IPv6, логи PostgreSQL, включение ночного бэкапа и restore drill на реальном дампе, uptime-чек и Sentry — пункты 1–19 чеклиста §4. Пошаговые действия Tural — `docs/infra/deploy-plan.md` §11.
