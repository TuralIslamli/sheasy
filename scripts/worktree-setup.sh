#!/usr/bin/env bash
# Подготовка нового worktree Sheasy (запускать из корня worktree).
# Orca: укажите этот скрипт как setup-скрипт репозитория, если он есть в настройках;
# иначе запустите вручную сразу после создания worktree.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="$ROOT_DIR/apps/mobile"

if command -v flutter >/dev/null 2>&1; then
  FLUTTER="$(command -v flutter)"
elif [[ -x "$HOME/development/flutter/bin/flutter" ]]; then
  FLUTTER="$HOME/development/flutter/bin/flutter"
else
  echo "Flutter не найден. Добавьте flutter в PATH или задайте FLUTTER_BIN." >&2
  exit 1
fi
FLUTTER="${FLUTTER_BIN:-$FLUTTER}"

echo "Worktree: $ROOT_DIR"
cd "$APP_DIR"

# pub get также генерирует локализацию (flutter: generate: true в pubspec.yaml)
"$FLUTTER" pub get

# Кодогенерация freezed/json_serializable — только если в коде есть part-файлы
if grep -rqE "^part '.+\.(g|freezed)\.dart';" lib 2>/dev/null; then
  "$FLUTTER" pub run build_runner build --delete-conflicting-outputs
fi

"$FLUTTER" analyze --no-fatal-infos || echo "⚠️  flutter analyze нашёл проблемы — проверьте до начала задачи."
echo "✅ Worktree готов."
