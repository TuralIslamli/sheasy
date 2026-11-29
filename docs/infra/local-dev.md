# Локальное окружение Sheasy

Задача: R1-06, часть 2. Автор: Qabil (DevOps). Дата: 29.11.2026.
Для кого: Tural (Mac), агенты команды (облачная сессия Claude), Rufat/Ilgar (backend), Fidan (web).

До создания облачных аккаунтов (D-39) вся разработка идёт локально и в CI. Ни одного реального секрета в репозитории нет и не должно быть.

## 1. Что поднимается

| Сервис | Версия | Порт (dev) | Порт (test) | Данные |
|---|---|---|---|---|
| PostgreSQL | 16 | `127.0.0.1:5432` | `127.0.0.1:5433` | dev — docker volume `sheasy_postgres_dev`; test — в памяти (tmpfs), пропадают после `down` |
| Redis | 7 | `127.0.0.1:6379` | `127.0.0.1:6380` | dev — без гарантий сохранности; test — без сохранения на диск |
| Backend (когда появится, AUTH-00) | Java 21 | `8080` | — | — |
| Web (когда появится, UI-10) | Node 24 LTS | `3000` | — | — |

Порты слушают только `127.0.0.1` — из локальной сети базу не видно.

## 2. Вариант A: Mac с Docker (Tural)

Нужно: Docker Desktop (или OrbStack).

```bash
# один раз
cp infra/.env.example infra/.env          # infra/.env в .gitignore; значения — только для локальной машины

# поднять
docker compose -f infra/docker-compose.dev.yml up -d --wait
docker compose -f infra/docker-compose.dev.yml ps        # оба сервиса должны быть "healthy"

# остановить (данные сохраняются)
docker compose -f infra/docker-compose.dev.yml down
```

Без `infra/.env` compose останавливается с подсказкой `copy infra/.env.example to infra/.env` — это намеренно: пароль БД не хранится в compose-файле.

Сбросить dev-базу полностью — `down -v` (удаляет volume с данными). Это необратимо для локальных данных, поэтому только осознанно.

Тестовые сервисы (интеграционные тесты против фиксированных портов, без Testcontainers):

```bash
docker compose -f infra/docker-compose.test.yml up -d --wait
docker compose -f infra/docker-compose.test.yml down     # данные исчезают
```

В CI `docker-compose.test.yml` не используется: backend-тесты сами поднимают контейнеры через Testcontainers.

Примечание: имя compose-проекта теперь `sheasy-dev`, образы — `postgres:16-alpine` / `redis:7-alpine`. Если у тебя раньше поднимался старый вариант (`postgres:16`, проект `infra`), его volume `infra_sheasy_postgres_dev` больше не используется; данных backend в нём не было (backend ещё не создан).

## 3. Вариант B: облачная сессия без Docker (агенты)

В облачной сессии Claude Docker-демона нет (проверено 29.11.2026: `docker` CLI есть, `/var/run/docker.sock` нет). Зато установлены системные `postgresql-16` и `redis-server` 7. Для них есть скрипт:

```bash
sudo scripts/local-services.sh start     # запустит Postgres 16 и Redis, создаст роль и БД из infra/.env (или .env.example)
scripts/local-services.sh status
sudo scripts/local-services.sh stop
```

Скрипт идемпотентный: повторный `start` ничего не ломает (проверено). Создаёт роль `POSTGRES_USER` с паролем `POSTGRES_PASSWORD` и БД `POSTGRES_DB` — те же значения, что и в Docker-варианте, поэтому `DB_URL` одинаковый.

Ограничение: Testcontainers в облачной сессии не работает (нет Docker). Backend-тесты с Testcontainers проверяются в CI (`backend-ci.yml`); локально в сессии — тесты против сервисов из скрипта, если Rufat добавит такой профиль. Это решение Rufat.

## 4. Переменные окружения

Полный список — `infra/.env.example` (имена из `specs/tasks/R1/AUTH-00-backend-foundation.md`). Загрузить в shell перед запуском backend:

```bash
set -a; . infra/.env; set +a
cd apps/backend && ./mvnw spring-boot:run
```

| Переменная | Локально | Откуда в облаке |
|---|---|---|
| `SPRING_PROFILES_ACTIVE` | `dev` | секреты хостинга |
| `DB_URL`, `DB_USER`, `DB_PASSWORD` | `jdbc:postgresql://localhost:5432/sheasy_dev`, `sheasy`, из `infra/.env` | секреты хостинга (из управляемой БД) |
| `REDIS_URL` | `redis://localhost:6379` | секреты хостинга |
| `JWT_PRIVATE_KEY`, `JWT_PUBLIC_KEY`, `JWT_KID` | сгенерировать (ниже) | секреты хостинга; свой ключ на каждое окружение |
| `HMAC_SECRET`, `OTP_PEPPER`, `WEB_INTERNAL_KEY` | сгенерировать (ниже) | секреты хостинга; `WEB_INTERNAL_KEY` — также в server-side env Vercel |
| `WEB_DOMAIN`, `API_DOMAIN`, `CORS_ALLOWED_ORIGINS` | `localhost:3000`, `localhost:8080`, `http://localhost:3000` | prod: `sheasy.az`, `api.sheasy.az`, `https://sheasy.az` (D-47) |
| `TRUSTED_PROXY_HOPS` | `0` (адрес сокета) | замеряется на каждом окружении (deploy-plan §5) |
| `TRUSTED_PROXY_CLOUDFLARE`, `CLOUDFLARE_IP_RANGES` | `false`, пусто | `true` + диапазоны Cloudflare, если включён proxy Cloudflare |
| `ALLOWED_MOBILE_PREFIXES` | `10,50,51,55,60,70,77,99` | то же, после сверки с официальным источником (§8.1) |
| `SMS_PROVIDER`, `SMS_DAILY_CAP` | `stub`, `300` | `localsms` (после договора, Q-14), `300` |
| `TERMS_VERSION`, `PRIVACY_POLICY_VERSION` | `dev` | версии опубликованных текстов (Q-56) |
| `BOOKING_CAPTCHA_ENABLED`, `TURNSTILE_SECRET_KEY` | `false`, пусто | `false` на старте; ключ — из аккаунта Cloudflare |
| `FCM_CREDENTIALS` | пусто (push выключен) | секреты хостинга; формат (путь или JSON) определит Rufat |

Генерация локальных значений (каждый разработчик делает сам, в репозиторий не попадает):

```bash
# 32 случайных байта для HMAC_SECRET, OTP_PEPPER, WEB_INTERNAL_KEY
openssl rand -base64 32

# пара RS256 для JWT (формат передачи в переменную — по README backend от Rufat)
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out /tmp/jwt-dev.key
openssl rsa -in /tmp/jwt-dev.key -pubout -out /tmp/jwt-dev.pub
```

Turnstile локально: Cloudflare публикует тестовые ключи (всегда «пройдено»), их и используем, когда нужно проверить капчу без аккаунта. Конкретные значения — в документации Cloudflare Turnstile, раздел «Testing».

## 5. Как проверить, что окружение живое

```bash
pg_isready -h localhost -p 5432                     # accepting connections
PGPASSWORD=<из infra/.env> psql -h localhost -U sheasy -d sheasy_dev -c 'select version();'   # PostgreSQL 16.x
redis-cli -p 6379 ping                              # PONG
```

Проверено 29.11.2026 в облачной сессии через `scripts/local-services.sh` (PostgreSQL 16.15, Redis 7.0.15). Docker-вариант проверен только на уровне конфигурации (`docker compose config`): поднять контейнеры здесь нельзя — нет Docker-демона. **На Mac Tural compose не запускался — проверить при первом запуске.**

## 6. CI (GitHub Actions)

| Workflow | Когда | Что делает | Пока нет кода |
|---|---|---|---|
| `mobile-ci.yml` | PR/push в `apps/mobile/**` | analyze + тесты Flutter | — (рабочий, не менялся) |
| `backend-ci.yml` | PR/push в `apps/backend/**`, `docker/backend/**`, `specs/api.openapi.yaml` | JDK 21 Temurin, кеш Maven, `./mvnw -B clean verify` (Testcontainers на Docker раннера), сборка Docker-образа без push | нет `apps/backend/pom.xml` → job зелёный, шаги пропущены |
| `web-ci.yml` | PR/push в `apps/web/**` | Node 24, pnpm, `install --frozen-lockfile`, `lint`, `test`, `build` | нет `apps/web/package.json` → job зелёный, шаги пропущены |
| `db-backup.yml` | ежедневно 04:17 Баку + вручную | зашифрованный `pg_dump` prod в EU-хранилище | выключен, пока переменная репозитория `DB_BACKUP_ENABLED` ≠ `true` |

Требования к коду, чтобы CI заработал:
- Rufat: `apps/backend/mvnw` + `.mvn/wrapper/` в репозитории (`.mvn/wrapper/maven-wrapper.jar` в `.gitignore` — wrapper должен уметь скачать его сам, это поведение по умолчанию у Maven Wrapper 3.x). Проверка OpenAPI-diff (AUTH-00) — лучше как часть `mvn verify`, тогда workflow менять не нужно.
- Fidan: `apps/web/pnpm-lock.yaml` в репозитории, скрипты `lint`, `test`, `build` в `package.json`, поле `"packageManager": "pnpm@<версия>"` (без него CI берёт pnpm 10 и пишет предупреждение).
