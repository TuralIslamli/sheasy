#!/usr/bin/env bash
# MOB-09: debug build on a cable-connected iPhone against the backend on this Mac.
# Docs: docs/infra/device-run.md. Optional: IOS_DEVICE_ID=<id>, MAC_IP=<ip>.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="$ROOT_DIR/apps/mobile"

FLUTTER="${FLUTTER_BIN:-$(command -v flutter || true)}"
[[ -x "$FLUTTER" ]] || { echo "Flutter not found. Add it to PATH or set FLUTTER_BIN." >&2; exit 1; }

IP="${MAC_IP:-$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || true)}"
[[ -n "$IP" ]] || { echo "No LAN IP on en0/en1. Connect the Mac to Wi-Fi or set MAC_IP." >&2; exit 1; }

# First physical iPhone that Flutter sees (cable or same network).
DEVICE_ID="${IOS_DEVICE_ID:-$("$FLUTTER" devices --machine 2>/dev/null | python3 -c '
import json, sys
for d in json.load(sys.stdin):
    if d.get("targetPlatform") == "ios" and not d.get("emulator") and d.get("isSupported", True):
        print(d["id"]); break
')}"
[[ -n "$DEVICE_ID" ]] || {
  echo "No iPhone found. Connect it by cable, unlock it, tap «Trust» and check 'flutter devices'." >&2
  exit 1
}

cat <<EOF
Mac IP:   $IP
iPhone:   $DEVICE_ID
API:      http://$IP:8080

Backend and web must allow this IP (dev only). In two other terminals:
  CORS_ALLOWED_ORIGINS=http://localhost:3000,http://$IP:3000 ./scripts/run-backend-local.sh
  cd apps/web && NEXT_PUBLIC_API_BASE_URL=http://$IP:8080/v1 pnpm dev -H 0.0.0.0

Booking page on the iPhone (Safari): http://$IP:3000/az/<slug>
Sign-in codes on the Mac:            http://localhost:8025
EOF

cd "$APP_DIR"
"$FLUTTER" pub get
"$FLUTTER" run -d "$DEVICE_ID" --dart-define=API_BASE_URL="http://$IP:8080" "$@"
