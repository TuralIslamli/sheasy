Активируй роль Release Manager (docs/agents/release-manager.md).
Версия релиза: $ARGUMENTS
Создай папку release/v$ARGUMENTS/ если не существует.
Создай в ней файлы по шаблону из docs/release-checklist.md:
- changelog.md
- store-description-az.txt
- store-description-ru.txt
- store-description-en.txt
- privacy-policy.md
- data-safety.md
- app-privacy-details.md
Перед созданием спроси: build number iOS, build number Android,
и попроси краткий changelog на AZ/RU/EN.
