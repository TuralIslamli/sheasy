# Работа команды агентов в Orca

Orca (Stably AI) — рабочее пространство, где несколько сессий Claude Code работают параллельно, каждая в своём git worktree. Этот документ описывает, как команда Sheasy (`CLAUDE.md`, `.claude/agents/`) работает в Orca. Он дополняет `CLAUDE.md`, а не заменяет его.

## Раскладка сессий

| Где | Сессия | Что делает |
|---|---|---|
| Корень репозитория, `main` | **PO** (постоянная) | Общается с Tural, ведёт `docs/product/*`, вызывает `system-analyst` и `ux-ui-designer` как субагентов, открывает и мержит PR |
| Worktree `feat/<id>-<slug>` | **Dev** (`flutter-dev` или `backend-dev`) | Реализует одну задачу по спеке |
| Тот же worktree, вторая вкладка | **QA** | Новая сессия после завершения dev: проверяет дифф по критериям приёмки |

Анализ и дизайн остаются субагентами PO: они идут до разработки и параллелить их нет смысла. Параллельно работают только задачи реализации.

## Правила

1. **Одна задача = один worktree = одна ветка** `feat/<id>-<slug>` (или `fix/…`). Ветку создаёт Orca при создании worktree.
2. **Не больше 2 dev-worktree одновременно.** Все сессии делят лимит одной подписки Claude — следите за счётчиком использования в Orca.
3. **Файлы памяти проекта правит только PO** в корневой сессии: `docs/product/status.md`, `backlog.md`, `decisions.md`, `open-questions.md`. Сессии в worktree их не трогают — иначе конфликты при merge. Вместо этого они заканчивают работу отчётом (шаблон ниже), PO переносит его в файлы.
4. **Спека готова до создания worktree.** Нет критериев приёмки в `backlog.md`/`specs/` — worktree не создаём.
5. **QA — новая сессия.** Не продолжать dev-сессию: QA не должен видеть рассуждений разработчика.
6. **Ревью Tural — через аннотации диффа в Orca**, а не текстом в чате: комментарий к строке уходит агенту точно.
7. **Один симулятор.** Приложение запускать только из worktree, который сейчас проверяется: `./scripts/run-mobile-ios.sh`.
8. **После merge** PO удаляет ветку, Tural удаляет worktree в Orca.
9. Код Kapitalbank через Orca не запускаем — только Sheasy.

## Подготовка worktree

Сразу после создания: `./scripts/worktree-setup.sh` (pub get, генерация локализации и кода, analyze). Если в настройках репозитория в Orca есть setup-скрипт — укажите там этот файл.

## Стартовые промпты

Подставьте `<ID>` и вставьте первым сообщением в новую сессию.

### Dev (Flutter)

```
Ты в worktree Orca, роль — flutter-dev. Ты не PO: с Tural общаешься только по вопросам этой задачи.
Прочитай .claude/agents/flutter-dev.md и docs/agents/orca-workflow.md и следуй им.
Задача: <ID> из docs/product/backlog.md, спека — в specs/.
Не меняй docs/product/*. Работай только в apps/mobile/**.
Перед кодом: перечисли assumptions и план. Затем реализуй, запусти flutter analyze и flutter test, закоммить (Conventional Commits).
В конце — отчёт по шаблону из docs/agents/orca-workflow.md.
```

### Dev (Backend)

```
Ты в worktree Orca, роль — backend-dev. Ты не PO.
Прочитай .claude/agents/backend-dev.md и docs/agents/orca-workflow.md и следуй им.
Задача: <ID> из docs/product/backlog.md, спека и контракт — в specs/.
Не меняй docs/product/*. Работай только в apps/backend/**.
Перед кодом: assumptions и план. Затем реализуй, запусти ./mvnw clean test, закоммить.
В конце — отчёт по шаблону.
```

### QA

```
Ты в worktree Orca, роль — qa. Ты не PO и не видел, как писался этот код.
Прочитай .claude/agents/qa.md и docs/agents/orca-workflow.md.
Задача: <ID>. Посмотри изменения: git diff main...HEAD.
Проверь каждый критерий приёмки, допиши тесты, запусти flutter analyze и flutter test (или ./mvnw clean test).
Продакшен-код не правь. Вердикт: ✅ / ❌ с перечнем дефектов. Что не смог проверить — так и напиши.
Отчёт по шаблону.
```

## Шаблон отчёта (worktree → PO)

```
## Отчёт: <ID> — <роль>
Ветка: feat/<id>-<slug>
Сделано: …
Проверено (запускал сам): …
Не проверено / допущения: …
Тесты: analyze — …, test — … (X passed / Y failed)
Вердикт QA (если роль qa): ✅ / ❌
Вопросы к PO / Tural: …
```

PO берёт отчёт, обновляет `docs/product/status.md` и `backlog.md`, открывает PR в `main`.
