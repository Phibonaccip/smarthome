#!/bin/bash
# Doppelklick im Finder startet den Smarthome-Server (UTM-VM mit Home Assistant).
cd "$(dirname "$0")" && ./scripts/ha-vm-start.sh
echo
read -n 1 -s -r -p "Taste drücken zum Schließen …"
