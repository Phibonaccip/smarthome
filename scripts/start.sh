#!/usr/bin/env bash
# Startet/stoppt den ganzen Stack mit den richtigen Compose-Dateien.
#   ./scripts/start.sh          starten
#   ./scripts/start.sh down     stoppen
#   ./scripts/start.sh logs     Logs ansehen
#   ./scripts/start.sh pull     Updates holen (danach erneut starten)
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -f .env ]] || ./scripts/setup.sh

if [[ "$(uname -s)" == "Darwin" ]]; then
  OVERRIDE=docker-compose.mac.yml
else
  OVERRIDE=docker-compose.pi.yml
fi
COMPOSE=(docker compose -f docker-compose.yml -f "$OVERRIDE")

case "${1:-up}" in
  up)
    if [[ "$OVERRIDE" == docker-compose.mac.yml ]]; then
      if ! pgrep -f "socat.*TCP-LISTEN" >/dev/null; then
        echo "Starte Dongle-Bridge im Hintergrund (Log: bridge.log) …"
        nohup ./scripts/mac-serial-bridge.sh > bridge.log 2>&1 &
        sleep 1
      fi
    fi
    "${COMPOSE[@]}" up -d
    echo
    echo "Home Assistant: http://localhost:8123"
    echo "Zigbee2MQTT:    http://localhost:${Z2M_FRONTEND_PORT:-8080}"
    ;;
  down)
    "${COMPOSE[@]}" down
    pkill -f "socat.*TCP-LISTEN" 2>/dev/null || true
    ;;
  *)
    "${COMPOSE[@]}" "$@"
    ;;
esac
