# План деплоя R1: dev и prod на Render + Vercel

Задача: R1-06, часть 2. Автор: Qabil (DevOps). Дата: 29.11.2026.
Основание: D-35, D-37 (Render Франкфурт + Vercel, потолок 150 AZN/мес), D-39 (аккаунты — в конце), D-47 (домены), D-48 (безопасность), `specs/release-1.md` §8, `docs/SECURITY.md`, `docs/infra/hosting-options.md`.
Статус: **план.** Ничего из этого ещё не создано. Аккаунты, оплату и подтверждение prod-деплоя делает только Tural. Деплой в production — только с явного согласия Tural (CLAUDE.md).

Пометки: **проверено** — по официальной документации в этой или прошлой сессии (дата); **не проверено** — моё знание или допущение, сверить при создании аккаунта.

## 1. Целевая схема

| | dev | prod |
|---|---|---|
| Назначение | автодеплой из `main`, проверки команды, чеклист §8.1 «staging» (см. §9, вопрос 1) | реальные мастера и клиенты |
| Backend | Render web service (Docker), Франкфурт, `dev-api.sheasy.az` | Render web service (Docker), Франкфурт, `api.sheasy.az` |
| PostgreSQL 16 | Render Postgres, Франкфурт, отдельная БД | Render Postgres, Франкфурт, отдельная БД |
| Redis | Render Key Value Free | Render Key Value платный (persistence AOF, `noeviction` — §6) |
| Web | Vercel preview-деплой ветки `main`, `dev.sheasy.az` | Vercel production, `sheasy.az` |
| Как попадает | push в `main` → Render сам собирает и деплоит | git-тег `v*` → workflow с ручным подтверждением Tural |
| Данные | только тестовые, никаких реальных телефонов | персональные данные (EU, Франкфурт) |
| E-mail / push | `EMAIL_PROVIDER=stub` (или Mailpit); Firebase dev-проект | реальный провайдер писем (`stub` в prod запрещён); Firebase prod-проект |

Окружения никогда не делят БД, Redis, ключи JWT, `HMAC_SECRET`, `OTP_PEPPER`, `WEB_INTERNAL_KEY`.

## 2. Backend-контейнер (готово в репозитории)

Файл `docker/backend/Dockerfile` (контекст сборки — `apps/backend`):
- двухэтапная сборка: JDK 21 Temurin собирает jar, в итоговом образе только JRE 21;
- **non-root**: пользователь `app` (uid 10001);
- секретов в образе нет, вся конфигурация — переменные окружения;
- `HEALTHCHECK` на `GET /actuator/health/liveness` (публичный по AUTH-00); Render этот `HEALTHCHECK` не использует — у него своя настройка `Health Check Path = /actuator/health/liveness` (задаём при создании сервиса). Не `/actuator/health`: при сбое Redis или БД он даёт `503`, и платформа перезапускала бы здоровый backend по кругу (`docs/ops/runbook.md` §3.2). `/actuator/health` — для uptime-чека (§8);
- `java` — PID 1 (exec-форма), получает SIGTERM → корректная остановка при деплое;
- память JVM — 75 % лимита контейнера, при OOM процесс завершается и платформа его перезапускает.

Проверка: `backend-ci.yml` собирает этот образ на каждом PR в backend (без публикации). **Пока не собирался ни разу** — нет `pom.xml` (AUTH-00 у Rufat). Первая реальная проверка — первый PR Rufat.

## 3. Как идёт деплой

### dev (автоматически)
1. PR в `main` → `backend-ci.yml` / `web-ci.yml` зелёные → Nigar мержит.
2. Render (dev-сервис связан с репозиторием, ветка `main`, build filter `apps/backend/**`, `docker/backend/**`) собирает образ по Dockerfile и деплоит. Новая версия получает трафик только после того, как health check ответил `200` (zero-downtime deploy у Render — не проверено для Hobby, сверить).
3. Vercel собирает `apps/web` как preview ветки `main`, домен `dev.sheasy.az` привязан к этой ветке.

Настройка Render «деплоить только после зелёных GitHub checks» (auto-deploy after CI checks pass) — **не проверено**, сверить при создании; если есть — включаем.

### prod (только вручную, с подтверждением Tural)
1. Nigar ставит тег `vX.Y.Z` на проверенный коммит `main` (после приёмки Tural).
2. Workflow `deploy-prod.yml` (будет написан после создания аккаунтов, нужны ID сервисов) запускается по тегу и ждёт **ручного подтверждения в GitHub Environment `prod`** (reviewer — Tural).
3. После подтверждения: вызов deploy hook prod-сервиса Render с параметром `ref=<SHA тега>` — Render собирает и деплоит именно этот коммит (поддержка `ref` у deploy hook — **проверено** 29.11.2026, docs Render «Deploy Hooks»). У prod-сервиса auto-deploy выключен.
4. Web prod: `vercel deploy --prod` из того же workflow (токен Vercel — секрет Environment `prod`). Автоматический production-деплой Vercel из Git выключаем (production branch указываем на ветку, в которую не пушим) — **не проверено**, настроить и проверить при подключении Vercel.
5. Smoke-проверка в workflow: `GET https://api.sheasy.az/actuator/health` = `200` и `GET https://sheasy.az/` = `200`. Нет `200` за 5 минут → workflow красный, Nigar делает откат.

### Откат
- **Backend:** в Render — Deploys → предыдущий успешный деплой → Rollback (откат на уже собранный образ, без пересборки). Альтернатива — deploy hook с `ref=<SHA предыдущего тега>`.
- **Web:** в Vercel — предыдущий production-деплой → Promote / Instant Rollback (**не проверено** для Hobby/Pro, сверить).
- **БД:** миграции Flyway только «вперёд» и обратно совместимые с предыдущей версией кода (правило для Rufat/Ilgar: сначала добавить колонку, удалять — в следующем релизе). Тогда откат кода не требует отката схемы. Откат данных — PITR Render (3 дня на Hobby, **проверено** 28.11.2026) или восстановление из нашего зашифрованного дампа (§6).
- Кто решает об откате prod: Nigar сообщает Tural; откат на предыдущую версию — не новый деплой, а возврат к уже одобренной, его можно делать без ожидания (предлагаю зафиксировать это решение у Tural, §9 вопрос 3).

## 4. GitHub Environments и секреты

| Environment | Защита | Что хранит |
|---|---|---|
| `dev` | только ветка `main` | (пока пусто: dev деплоит сам Render; понадобится для smoke-тестов) |
| `prod` | **required reviewer: Tural**, только теги `v*` | `RENDER_PROD_DEPLOY_HOOK`, `VERCEL_TOKEN`, `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID` |
| `backup` | только ветка `main`, **без** reviewer (иначе ночной бэкап ждал бы подтверждения) | `BACKUP_DATABASE_URL`, `BACKUP_S3_ACCESS_KEY_ID`, `BACKUP_S3_SECRET_ACCESS_KEY`; переменные `BACKUP_AGE_RECIPIENT`, `BACKUP_S3_ENDPOINT`, `BACKUP_S3_BUCKET` |

Переменная репозитория `DB_BACKUP_ENABLED=true` — включает ежедневный бэкап.

**Важно (не проверено, по памяти):** в **приватном** репозитории (наш — приватный, проверено через GitHub API) required reviewers для Environments на бесплатном GitHub Free, скорее всего, недоступны — нужен GitHub Pro (около $4/мес). Сверить в настройках репозитория. Если недоступно: prod-workflow только `workflow_dispatch`, плюс правило «запускает только Tural» — но это уже договорённость, а не техническая защита.

**Риск:** агенты команды работают через GitHub-аккаунт Tural. Технически они могут запустить workflow и, возможно, подтвердить deployment от его имени. Защита сейчас — правило CLAUDE.md (prod — только с согласия Tural) и то, что подтверждение Tural нажимает сам в интерфейсе GitHub. Надёжнее — отдельный бот-аккаунт для агентов (решение Tural, позже).

Секреты backend (`JWT_*`, `HMAC_SECRET`, `OTP_PEPPER`, `WEB_INTERNAL_KEY`, `DB_*`, `REDIS_URL`, `TURNSTILE_SECRET_KEY`, `FCM_CREDENTIALS`, `EMAIL_PROVIDER_API_KEY`) хранятся **в Render** (Environment Group на окружение), не в GitHub: CI они не нужны. Значение `WEB_INTERNAL_KEY` дополнительно — в server-side переменной Vercel **`SHEASY_INTERNAL_API_KEY`** (это имя читает web, `apps/web/src/lib/api-server.ts`; без префикса `NEXT_PUBLIC_`, чтобы не попал в бандл браузера). Полный список имён — `docs/ops/runbook.md` §1.2–1.3, локальные значения — `infra/.env.example`, `docs/infra/local-dev.md` §4.

Генерация секретов для облака — на машине Tural (`openssl rand -base64 32`, пара RSA для JWT), вставка сразу в Render/Vercel. Через чат с агентами секреты не передаются.

## 5. Чеклист безопасности R1-06 (`specs/release-1.md` §8.1) — как закрываю

| Пункт | Как | Когда |
|---|---|---|
| `TRUSTED_PROXY_HOPS` + тест подмены `X-Forwarded-For` | Значение подбираю на dev. Проверка 1 (подмена не работает): 21 запрос логина с разными несуществующими номерами и каждый раз другим поддельным `X-Forwarded-For` → 21-й получает `429` (лимит 20 на IP за 15 мин, SMS не отправляются). Проверка 2 (не завышено): с двух разных реальных сетей (Wi-Fi и мобильная) счётчики раздельные. Повторить на prod. | после аккаунтов |
| `EMAIL_DAILY_CAP` (по умолчанию 500), алерты по дневным лимитам и `booking_master_daily_limit` | Значение в Render. Канал алертов — предлагаю правило в Sentry (событие → email Tural и Nigar), см. §9 вопрос 2 | после аккаунтов |
| `WEB_INTERNAL_KEY` ≥ 32 байт, нет в бандле | генерация `openssl rand -base64 32`; проверка: поиск значения в `.next/static` после сборки = 0 совпадений | при подключении Vercel |
| Turnstile: `BOOKING_CAPTCHA_ENABLED=false`, ключи, прогон с `true` | ключи из аккаунта Cloudflare; на dev включить флаг, пройти happy path записи, выключить | после аккаунта Cloudflare |
| Бэкапы: шифрование, EU, ≤ 30 дней, не в артефактах и логах | **готово в коде:** `scripts/db-backup.sh`, `.github/workflows/db-backup.yml` (выключен), `scripts/db-restore-check.sh`; хранилище и lifecycle — §6 | включить после prod |
| Логи хостинга и query string | проверить, пишут ли HTTP-логи Render query string (`/v1/clients?query=…`); если да — сообщить Nigar (поиск переносится в тело запроса) | при создании Render |
| `ALLOWED_MOBILE_PREFIXES` по официальному источнику | сверить с сайтом регулятора/операторов, ссылку — в PR | до prod |
| Домены и `308` | §7 | при покупке доменов |
| Sentry: `sendDefaultPii=false`, scrubbing, EU | регион выбирается при создании организации Sentry (EU-регион существует — **не проверено** в этой сессии); настройки SDK — Rufat/Fidan/Ivan, проверка — Leyla | после аккаунта |

## 6. Бэкапы PostgreSQL

1. **Провайдер:** Render PITR 3 дня (Hobby) — принято (`specs/release-1.md` §8 п. 10).
2. **Свой ежедневный дамп** (`.github/workflows/db-backup.yml`, 04:17 по Баку):
   `pg_dump` (custom format) → сразу в `age` (шифрование публичным ключом) → загрузка в EU-хранилище. Незашифрованный дамп на диск не пишется, артефактом CI не сохраняется, в лог выводятся только имя файла и размер.
3. **Хранилище — рекомендация: Cloudflare R2 с jurisdiction `eu`** (данные остаются в ЕС; endpoint `https://<ACCOUNT_ID>.eu.r2.cloudflarestorage.com`; юрисдикцию нельзя сменить после создания бакета — **проверено** 29.11.2026, docs Cloudflare «Data location»). Аккаунт Cloudflare всё равно нужен (DNS, Turnstile). Lifecycle-правило «удалять объекты старше 30 дней» — функция R2 существует (по API-документации), шаги в интерфейсе **не проверены**. Бесплатный объём R2 (по памяти 10 ГБ) — **не проверено**; наш дамп при 100 мастерах — единицы мегабайт.
4. **Ключи:** пара `age` создаётся на Mac Tural (`age-keygen`). Публичный ключ (`age1…`) — переменная `BACKUP_AGE_RECIPIENT` (не секрет). **Приватный ключ — только в менеджере паролей Tural**, никогда в репозитории, GitHub или Render. Потеря приватного ключа = все внешние бэкапы нечитаемы.
5. **Доступ к БД для бэкапа:** отдельный пользователь Postgres только на чтение (`pg_read_all_data`), его URL — секрет `BACKUP_DATABASE_URL`. Внешнее подключение к Render Postgres с раннеров GitHub: IP раннеров меняются, поэтому IP-allowlist по ним не сделать — доступ по паролю + TLS (`sslmode=require`). Это риск, принимаемый осознанно; альтернатива — запускать дамп внутри Render (cron job, платно) — решим при создании.
6. **Проверка восстановления до запуска:** `scripts/db-restore-check.sh` — расшифровка, восстановление во временную локальную БД, подсчёт строк по таблицам, удаление временной БД. Запускается **локально** (приватный ключ не уходит в CI). До запуска R1 — один раз на реальном дампе prod; дальше — раз в месяц (напоминание в `status.md`).

Проверено 29.11.2026 (локально, PostgreSQL 16.15 + age 1.x, тестовая БД с 500 строками): бэкап создаётся (rc 0), в зашифрованном файле нет открытого текста телефонов (0 совпадений), восстановление даёт те же счётчики строк, временная БД удаляется; неверный ключ и недоступная БД → rc 1. На реальном Render и R2 — **не проверено** (нет аккаунтов).

Redis не бэкапим (`specs/release-1.md` §8 п. 10): там счётчики лимитов, refresh-токены сессий (`rt:*`, 30 дней) и idempotency-записи. Потеря данных Redis = все пользователи разлогинены (данные мастеров не теряются). Поэтому **prod Redis обязательно с persistence (AOF) и `maxmemory-policy noeviction`** (решение Nigar, PO; `docs/ops/runbook.md` §3.2, §4 п. 4). Render Key Value Free без persistence — для prod не подходит, нужен платный тариф (наличие AOF и настройки `noeviction` на тарифе — **не проверено**, сверить при создании).

## 7. Домены и DNS (D-47)

| Домен | Куда |
|---|---|
| `sheasy.az` | Vercel prod (web) |
| `api.sheasy.az` | Render prod (backend) |
| `dev.sheasy.az` | Vercel, ветка `main` |
| `dev-api.sheasy.az` | Render dev (одноуровневый поддомен — чтобы попадал под бесплатный сертификат Cloudflare при включённом proxy) |
| `sheasy.com`, `www.sheasy.com`, `www.sheasy.az` | `308` → `https://sheasy.az` с сохранением пути и query |

DNS — Cloudflare (бесплатный план). Редирект `308` — Redirect Rule в Cloudflare (с «preserve query string») или redirect домена в Vercel; выберу при настройке, проверка — `curl -sI https://www.sheasy.com/abc?x=1` → `308`, `location: https://sheasy.az/abc?x=1`.

**Не проверено:** Cloudflare Registrar, насколько я знаю, не продаёт `.az` — `sheasy.az` покупается у азербайджанского регистратора, затем у него меняются NS-серверы на Cloudflare (нужно уточнить у регистратора, что смена NS разрешена). `sheasy.com` можно купить в Cloudflare Registrar.

Если перед Render включён proxy Cloudflare (оранжевое облако): `TRUSTED_PROXY_CLOUDFLARE=true`, `CLOUDFLARE_IP_RANGES` — официальный список диапазонов Cloudflare, SSL/TLS mode — Full (strict).

## 8. Мониторинг

- **Ошибки:** Sentry (backend, web, mobile), EU-регион, `sendDefaultPii=false`.
- **Доступность:** внешний uptime-чек `https://api.sheasy.az/actuator/health` и `https://sheasy.az/` раз в 5 минут с уведомлением на email Tural. Кандидат — бесплатный план UptimeRobot или Better Stack (условия **не проверены**; это ещё один аккаунт — решение Tural). Запасной вариант без аккаунта — workflow GitHub Actions по cron каждые 15 минут (расписание GitHub не гарантирует точное время).
- **Алерты лимитов** (`sms_daily_cap` 50 %/100 %, `booking_master_daily_limit`) — через Sentry alert rule (§9 вопрос 2).
- **Большая выгрузка списков** (TECH-44, `WARN list_export_large`, метрика `sheasy.list.export.large`). Сейчас — ручной просмотр логов Render, `docs/ops/support-runbook.md` сценарий G. Алерт — тем же каналом, что и лимиты (§9 вопрос 2), когда он будет.

## 9. Вопросы к Nigar

1. **Staging.** `specs/release-1.md` §8.1 и AUTH-00 говорят о профиле `stg` и проверках «на staging», а правила DevOps — окружения `dev` и `prod`, staging «когда понадобится». Предлагаю: облачный `dev` запускается с Spring-профилем `stg` (строгая конфигурация: обязательный `TRUSTED_PROXY_HOPS`, HSTS, без дефолтов секретов) и считается staging для чеклиста §8.1. Отдельное третье окружение — не создаём (экономия ≈ $13/мес). Нужно решение (Nigar/Sergei).
2. **Канал алертов** для `sms_daily_cap` и `booking_master_daily_limit`: предлагаю Sentry alert → email Tural + Nigar. Альтернатива — Telegram-бот (ещё одна интеграция).
3. **Откат prod без нового подтверждения** (возврат к ранее одобренной версии) — подтвердить у Tural.

## 10. Стоимость (оценка, курс 1 USD ≈ 1,70 AZN)

Цены Render и Vercel — проверены 28.11.2026 (`hosting-options.md`). Остальное — отмечено.

| Этап | Состав | $/мес | AZN/мес |
|---|---|---|---|
| Сейчас (до аккаунтов) | только GitHub Actions (бесплатные минуты для приватного репо, лимит — не проверено) | 0 | 0 |
| dev + закрытое тестирование | backend Starter $7 + Postgres 256 МБ $6 + Key Value Free + Vercel Hobby + R2 (в бесплатном объёме, не проверено) | ≈ 13 | ≈ 22 |
| Публичный R1, 100 мастеров | **prod:** backend 2 ГБ $25 + Postgres $6–19 + Key Value ≈ $10 (платный, ради persistence; цена не проверена) + диск ≈ $1,5 + Vercel Pro $20; **dev ужимаем:** backend Free (засыпает — для dev допустимо) + Postgres $6 | ≈ 68–82 | ≈ 116–139 |
| + GitHub Pro (если нужен для required reviewers) | | + 4 (не проверено) | + 7 |

Итого при 100 мастерах ≈ **123–146 AZN/мес** — в пределах потолка 150 AZN (D-37), но верхняя граница близко к нему. Домены — отдельно, раз в год. Если упрёмся в потолок: Postgres 1 ГБ ($19) брать только по факту нагрузки. Key Value в prod — только платный (persistence, §6).

## 11. Что Tural делает руками в конце (D-39), по шагам

Порядок важен: шаги 1–3 нужны для всех остальных. Секреты никому не отправлять в чат.

1. **GitHub.** Settings → Environments → создать `dev`, `prod`, `backup`.
   - `prod`: Required reviewers → Tural; Deployment branches and tags → только теги `v*`. Если пункта Required reviewers нет — сообщить Nigar (нужен GitHub Pro, §4).
   - `dev`, `backup`: Deployment branches → только `main`; без reviewers.
2. **Cloudflare.** Аккаунт, 2FA. Купить `sheasy.com` (Registrar). Добавить сайты `sheasy.com` и `sheasy.az`.
3. **`sheasy.az`.** Купить у азербайджанского регистратора; в его панели заменить NS-серверы на два NS, которые покажет Cloudflare. Сообщить Nigar, когда Cloudflare покажет «Active».
4. **Render.** Аккаунт через GitHub, 2FA, workspace Hobby, карта для оплаты. Доступ GitHub-приложения Render — **только** к репозиторию `sheasy`. Регион везде — **Frankfurt**. Создать (по инструкции, которую я дам с точными настройками в части 3):
   - dev: Postgres (Basic 256 МБ), Key Value (Free), web service Docker (Starter), Dockerfile `docker/backend/Dockerfile`, контекст `apps/backend`, health check `/actuator/health/liveness`, auto-deploy с `main`;
   - prod — позже, перед публичным запуском: те же сервисы, auto-deploy **выключен**; Key Value — **платный** тариф с persistence (AOF) и `maxmemory-policy noeviction` (§6).
   - Включить email-уведомления о счетах.
5. **Секреты Render.** На Mac: `openssl rand -base64 32` (три раза: `HMAC_SECRET`, `OTP_PEPPER`, `WEB_INTERNAL_KEY`) и пара RSA для JWT — команды в `local-dev.md` §4. Вставить в Environment Group `dev` (позже — отдельные новые значения для `prod`). Остальные значения (`DB_URL` и т. д.) — по списку из `infra/.env.example`, я подготовлю таблицу «переменная → значение/откуда».
6. **Vercel.** Аккаунт через GitHub, 2FA, проект из `apps/web`, регион функций — Франкфурт (`fra1`, если доступен). Домены: `sheasy.az` — production, `dev.sheasy.az` — ветка `main`. Server-side переменная `SHEASY_INTERNAL_API_KEY` = значение `WEB_INTERNAL_KEY` backend этого же окружения (без префикса `NEXT_PUBLIC_`). **Перед публичным запуском** — план Pro ($20/мес) и Spend Management.
7. **Firebase.** Проекты `sheasy-dev` и `sheasy-prod` (бесплатно). Service account JSON — сразу в секреты Render, не в чат и не в репозиторий.
8. **Sentry.** Организация с регионом данных **EU** (выбирается только при создании), 2FA, проекты backend / web / mobile.
9. **Turnstile.** В Cloudflare → Turnstile → виджет для `sheasy.az` и `dev.sheasy.az`; secret — в Render, site key — в Vercel (`NEXT_PUBLIC_TURNSTILE_SITE_KEY`).
10. **Бэкапы** (когда появится prod):
    - на Mac: `age-keygen -o sheasy-backup.key` → **содержимое файла сохранить в менеджер паролей**, файл удалить; строку `age1…` (публичный ключ) передать Nigar — это не секрет;
    - Cloudflare → R2 → Create bucket `sheasy-backups`, Location → Specify jurisdiction → **EU**; Lifecycle rule: удалять объекты старше **30** дней;
    - R2 → API token с правом только на запись/чтение этого бакета → в секреты Environment `backup`;
    - в prod Postgres создать read-only пользователя (SQL дам) → его URL в секрет `BACKUP_DATABASE_URL`;
    - переменная репозитория `DB_BACKUP_ENABLED=true`;
    - вместе с Nigar один раз запустить `db-restore-check.sh` на свежем дампе — до запуска R1.
11. **Uptime-чек** — по решению (§8).
12. Сообщить Nigar: что создано, какие регионы выбраны (скриншот или текст), какие пункты не получились.

После шагов 1–6 я: пишу `deploy-prod.yml` и таблицу переменных, Nigar мержит, первый dev-деплой, прогон чеклиста §5 на dev. Prod-деплой — только после явного «да» Tural.

## 12. Риски

- Dockerfile и CI backend/web ещё не прогонялись на реальном коде (нет `pom.xml` и `package.json`) — первые PR Rufat и Fidan могут потребовать мелких правок workflow.
- Docker-compose проверен только как конфигурация; запуск на Mac Tural не проверен.
- GitHub Free и required reviewers в приватном репо (§4) — может понадобиться GitHub Pro.
- Агенты действуют от GitHub-аккаунта Tural — подтверждение prod защищено правилом, а не технически (§4).
- Внешний доступ к prod Postgres для бэкапа без IP-allowlist (§6 п. 5).
- Потеря приватного ключа `age` делает внешние бэкапы бесполезными (остаётся PITR 3 дня).
- Регион данных — ЕС (Франкфурт), заключение юриста по хранению вне АР ещё не получено (Q-55).
- Стоимость при 100 мастерах близко к потолку 150 AZN (§10).

## 13. Источники

- Render Deploy Hooks (параметры `ref`, `imgURL`), проверено 29.11.2026: https://render.com/docs/deploy-hooks
- Cloudflare R2 Data location (jurisdiction `eu`, endpoint), проверено 29.11.2026: https://developers.cloudflare.com/r2/reference/data-location/
- Цены и бэкапы Render, Vercel — `docs/infra/hosting-options.md` §7 (28.11.2026).

## Before the first shared database (APPT-01 review, 2026-12-02)

- `V1__baseline.sql` has been edited in place until now. From the first `dev`/`stg` database on, it is frozen: every schema change is a new `V2+` migration.
- Local databases created before the last V1 edit must be recreated (`docker compose -f infra/docker-compose.dev.yml down -v`), or Flyway fails on the checksum.
