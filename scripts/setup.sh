#!/usr/bin/env bash
# Einmalige Einrichtung: .env und Zigbee2MQTT-Konfiguration anlegen.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f .env ]]; then
  cp .env.example .env
  echo "✓ .env angelegt – bitte prüfen und anpassen (ZIGBEE_ADAPTER, Ports)."
else
  echo "• .env existiert schon"
fi

mkdir -p zigbee2mqtt/data
if [[ ! -f zigbee2mqtt/data/configuration.yaml ]]; then
  cp zigbee2mqtt/configuration.example.yaml zigbee2mqtt/data/configuration.yaml
  echo "✓ zigbee2mqtt/data/configuration.yaml angelegt"
else
  echo "• Zigbee2MQTT-Konfiguration existiert schon"
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
  echo
  echo "Gefundene serielle USB-Geräte auf diesem Mac:"
  ls /dev/cu.usb* 2>/dev/null || echo "  (keins – steckt der Dongle?)"
  echo "→ Trage den passenden Pfad als MAC_SERIAL_PORT in .env ein."
  command -v socat >/dev/null || echo "→ socat fehlt: brew install socat"
else
  echo
  echo "Gefundene serielle USB-Geräte:"
  ls -l /dev/serial/by-id/ 2>/dev/null || echo "  (keins – steckt der Dongle?)"
  echo "→ Trage den passenden Pfad als ZIGBEE_DEVICE in .env ein."
fi
