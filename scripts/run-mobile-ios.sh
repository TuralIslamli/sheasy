#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="$ROOT_DIR/apps/mobile"

find_flutter() {
  if [[ -n "${FLUTTER_BIN:-}" ]]; then
    if [[ -x "$FLUTTER_BIN" ]]; then
      printf '%s\n' "$FLUTTER_BIN"
      return
    fi

    echo "FLUTTER_BIN is set but not executable: $FLUTTER_BIN" >&2
    exit 1
  fi

  if command -v flutter >/dev/null 2>&1; then
    command -v flutter
    return
  fi

  local candidates=(
    "$HOME/development/flutter/bin/flutter"
    "$HOME/Downloads/flutter/bin/flutter"
    "$HOME/flutter/bin/flutter"
    "/opt/homebrew/bin/flutter"
    "/usr/local/bin/flutter"
  )

  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return
    fi
  done

  echo "Flutter was not found. Set FLUTTER_BIN=/path/to/flutter or add flutter to PATH." >&2
  exit 1
}

extract_device_id() {
  sed -E 's/.*\(([0-9A-Fa-f-]{36})\).*/\1/'
}

booted_iphone_id() {
  xcrun simctl list devices booted | awk '/iPhone/ { print; exit }' | extract_device_id
}

device_id_for_name() {
  local name="$1"
  xcrun simctl list devices available \
    | awk -v name="$name" 'index($0, name " (") { print; exit }' \
    | extract_device_id
}

first_available_iphone_id() {
  xcrun simctl list devices available | awk '/iPhone/ { print; exit }' | extract_device_id
}

pick_device_id() {
  if [[ -n "${IOS_DEVICE_ID:-}" ]]; then
    printf '%s\n' "$IOS_DEVICE_ID"
    return
  fi

  if [[ -n "${IOS_SIMULATOR:-}" ]]; then
    device_id_for_name "$IOS_SIMULATOR"
    return
  fi

  local device_id
  device_id="$(booted_iphone_id)"
  if [[ -n "$device_id" ]]; then
    printf '%s\n' "$device_id"
    return
  fi

  local preferred_name
  for preferred_name in \
    "iPhone 17 Pro" \
    "iPhone 16 Pro" \
    "iPhone 15 Pro" \
    "iPhone 17" \
    "iPhone 16" \
    "iPhone 15"; do
    device_id="$(device_id_for_name "$preferred_name")"
    if [[ -n "$device_id" ]]; then
      printf '%s\n' "$device_id"
      return
    fi
  done

  first_available_iphone_id
}

if ! command -v xcrun >/dev/null 2>&1; then
  echo "xcrun was not found. Install Xcode and Xcode Command Line Tools." >&2
  exit 1
fi

FLUTTER="$(find_flutter)"
export PATH="$(dirname "$FLUTTER"):$PATH"

DEVICE_ID="$(pick_device_id)"
if [[ -z "$DEVICE_ID" ]]; then
  echo "No available iPhone simulator was found. Open Xcode and install an iOS simulator runtime." >&2
  exit 1
fi

echo "Using Flutter: $FLUTTER"
echo "Using iPhone simulator: $DEVICE_ID"

if ! xcrun simctl list devices booted | grep -q "$DEVICE_ID"; then
  xcrun simctl boot "$DEVICE_ID"
fi

xcrun simctl bootstatus "$DEVICE_ID" -b
open -a Simulator

cd "$APP_DIR"
"$FLUTTER" pub get
"$FLUTTER" run -d "$DEVICE_ID" "$@"
