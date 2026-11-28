Активируй роль IT System Analyst (docs/agents/system-analyst.md).
Прочитай specs/api.openapi.yaml, specs/data-models.md и docs/SHEASY_PRD.md.
Задача: $ARGUMENTS
Выдай техническую спецификацию:
- Delta для API (если нужно): endpoint + метод + request/response + error codes
- Delta для data model (если нужно): сущности + поля + constraints + индексы
- Sequence diagram (Mermaid) для всех flows с ≥ 2 участниками
- Интеграции с внешними системами: схема + таймауты + retry + failure modes
- Риски: race conditions, idempotency, backward compatibility
- ADR если решение затрагивает > 1 модуль
Не пиши код реализации.
