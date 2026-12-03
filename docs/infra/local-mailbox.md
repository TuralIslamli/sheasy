# Локальный почтовый ящик (Mailpit)

Для чего: локальная приёмка R1 на Mac (D-72). Backend не отправляет письма наружу — все письма (код входа, смена почты, удаление аккаунта) попадают в Mailpit, их видно в браузере. Автор: Rufat (backend). Дата: 03.12.2026.

## Как пользоваться

1. Один раз: `cp infra/.env.example infra/.env` (если ещё не делал). Нужен запущенный Docker Desktop.
2. Из корня репозитория: `./scripts/run-backend-local.sh` — поднимает PostgreSQL, Redis, Mailpit и запускает backend на `http://localhost:8080`. Окно не закрывать.
3. Во втором окне: `./scripts/run-mobile-ios.sh` — приложение на симуляторе.
4. В приложении введи любую почту и запроси код.
5. Открой `http://localhost:8025` — там письмо с кодом. Код вводишь в приложении.

Письма хранятся только в памяти Mailpit и пропадают после его перезапуска. Остановить всё: `Ctrl+C` в окне backend, затем `docker compose -f infra/docker-compose.dev.yml down`.

Если письма нет: проверь, что Mailpit запущен (`docker compose -f infra/docker-compose.dev.yml ps`). Если Mailpit не отвечает, backend вернёт ошибку отправки письма, как при сбое настоящего провайдера.

## Почему это безопасно

- Включается только профилем `mailpit` вместе с `dev` (`SPRING_PROFILES_ACTIVE=dev,mailpit`, это делает скрипт). С `prod`, `stg` или `test` backend не стартует (`RequiredConfigGuard`, тест `DeployedProfileStartupTest.mailpitProfileFailsStartupOutsideDev`).
- Адрес Mailpit зашит в код: `127.0.0.1:8025`. Отправить письмо куда-то ещё этим профилем нельзя.
- Новых эндпоинтов нет, коды не пишутся в лог. Письма видны только в Mailpit на этом Mac (порт открыт только для `127.0.0.1`).
- Секретов нет: Mailpit работает без ключей.
