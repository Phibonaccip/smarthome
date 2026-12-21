#!/usr/bin/env bash
# Nur MacBook: stellt den USB-Dongle per TCP bereit, damit Zigbee2MQTT im
# Docker-Container ihn erreicht (Docker auf macOS kann kein USB durchreichen).
# Läuft im Vordergrund; Terminal offen lassen oder mit ./scripts/start.sh starten.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; source .env; set +a

: "${MAC_SERIAL_PORT:?MAC_SERIAL_PORT in .env setzen (ls /dev/cu.usb*)}"
PORT="${MAC_BRIDGE_PORT:-6638}"
BAUD="${MAC_BAUDRATE:-115200}"

if [[ ! -e "$MAC_SERIAL_PORT" ]]; then
  echo "Dongle nicht gefunden unter $MAC_SERIAL_PORT. Verfügbar:"; ls /dev/cu.usb* 2>/dev/null || true
  exit 1
fi
command -v socat >/dev/null || { echo "socat fehlt: brew install socat"; exit 1; }

echo "Bridge: $MAC_SERIAL_PORT ($BAUD Baud) → tcp://0.0.0.0:$PORT"
# macOS-socat kennt keine "b115200"-Optionen, die Baudrate geht dort über
# ispeed/ospeed. clocal=1 ignoriert Modem-Steuerleitungen, Flusskontrolle bleibt aus.
exec socat -d TCP-LISTEN:"$PORT",reuseaddr,fork,nodelay \
  OPEN:"$MAC_SERIAL_PORT",rawer,ispeed="$BAUD",ospeed="$BAUD",clocal=1,crtscts=0
