#!/bin/bash
# Startet den Smarthome-Server: die UTM-VM "Home Assistant" (Home Assistant OS)
# mit dem Sonoff Dongle Plus MG24 für Thread/Matter.
#
# Was das Skript macht (jeder Schritt wird übersprungen, wenn er schon erledigt ist):
#   1. UTM öffnen
#   2. VM "Home Assistant" starten
#   3. Sonoff-Dongle an die VM durchreichen
#   4. warten, bis Home Assistant im Browser erreichbar ist
#   5. OpenThread Border Router prüfen und notfalls starten
#
# Man kann es beliebig oft aufrufen; eine laufende VM wird nicht neu gestartet.
#
# Aufruf:  ./scripts/ha-vm-start.sh
# oder Doppelklick auf "Smarthome starten.command" im Repo-Ordner.

set -u

VM="${HA_VM_NAME:-Home Assistant}"
UTMCTL="/Applications/UTM.app/Contents/MacOS/utmctl"
DONGLE_ID="10C4:EA60"                 # Sonoff Dongle Plus MG24 (CP210x)
OTBR="core_openthread_border_router"
HA_URL="http://homeassistant.local"

ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
info() { printf '  … %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
fail() { printf '  \033[31m✗\033[0m %s\n' "$*"; exit 1; }

# Befehl mit Zeitlimit ausführen (macOS hat kein "timeout").
mit_limit() { local s="$1"; shift; perl -e 'alarm shift; exec @ARGV' "$s" "$@"; }

# Befehl im Home-Assistant-OS-Gast ausführen (über den QEMU-Gastagenten).
im_gast() { mit_limit 30 "$UTMCTL" exec "$VM" --cmd /bin/sh -c "$1" 2>/dev/null; }

vm_status() { mit_limit 20 "$UTMCTL" status "$VM" 2>/dev/null | tr -d '[:space:]'; }

echo "Smarthome starten (VM: $VM)"

[ -x "$UTMCTL" ] || fail "UTM ist nicht installiert (brew install --cask utm)."

# 1. UTM öffnen -------------------------------------------------------------
if ! pgrep -xq UTM; then
  info "UTM wird geöffnet"
  open -a UTM
fi
for _ in $(seq 1 30); do
  mit_limit 10 "$UTMCTL" list >/dev/null 2>&1 && break
  sleep 2
done
mit_limit 10 "$UTMCTL" list >/dev/null 2>&1 || fail "UTM antwortet nicht. Bitte UTM einmal selbst öffnen und das Skript erneut starten."
ok "UTM läuft"

# 2. VM starten -------------------------------------------------------------
status="$(vm_status)"
case "$status" in
  started)  ok "VM läuft schon" ;;
  paused)   info "VM ist pausiert, wird fortgesetzt"; mit_limit 60 "$UTMCTL" start "$VM" ;;
  stopped|"")
    [ -z "$status" ] && fail "VM \"$VM\" nicht gefunden. Name prüfen oder HA_VM_NAME setzen."
    info "VM wird gestartet"
    mit_limit 60 "$UTMCTL" start "$VM" || fail "VM ließ sich nicht starten."
    ;;
  *) info "VM-Status: $status, warte kurz"; sleep 10 ;;
esac
for _ in $(seq 1 30); do [ "$(vm_status)" = started ] && break; sleep 2; done
[ "$(vm_status)" = started ] || fail "VM ist nicht im Zustand \"started\"."

# Warten, bis Home Assistant OS hochgefahren ist (Gastagent antwortet).
warte_auf_gast() {
  info "warte auf Home Assistant OS (bis zu 3 Minuten)"
  gast_ok=no
  for _ in $(seq 1 36); do
    if [ "$(im_gast 'echo ja')" = ja ]; then gast_ok=yes; break; fi
    sleep 5
  done
  [ $gast_ok = yes ] && ok "Home Assistant OS ist gebootet" || warn "Gastagent antwortet nicht, mache trotzdem weiter"
}
warte_auf_gast

# Nach einem Mac-Neustart setzt UTM die VM aus dem gespeicherten Zustand fort.
# Der Dongle ist dann in der VM zwar sichtbar, antwortet aber nicht mehr
# ("cp210x … Unable to enable UART"). Abhilfe: VM sauber herunterfahren und neu starten.
dongle_haengt() { im_gast 'dmesg | grep cp210x | tail -1' | grep -qE 'failed|Unable'; }
if [ $gast_ok = yes ] && dongle_haengt; then
  info "Dongle hängt (VM wurde nach einem Mac-Neustart fortgesetzt), VM wird sauber neu gestartet"
  im_gast 'docker exec hassio_cli ha host shutdown' >/dev/null
  for _ in $(seq 1 60); do [ "$(vm_status)" = stopped ] && break; sleep 3; done
  [ "$(vm_status)" = stopped ] || fail "VM fährt nicht herunter. Bitte in UTM stoppen und das Skript erneut starten."
  mit_limit 60 "$UTMCTL" start "$VM" || fail "VM ließ sich nicht starten."
  for _ in $(seq 1 30); do [ "$(vm_status)" = started ] && break; sleep 2; done
  warte_auf_gast
fi

# 3. Dongle durchreichen ----------------------------------------------------
dongle_in_vm() { im_gast 'ls /dev/serial/by-id/ 2>/dev/null' | grep -qi sonoff; }

if ! ioreg -p IOUSB -l 2>/dev/null | grep -q '"USB Product Name" = "SONOFF'; then
  warn "Sonoff-Dongle steckt nicht am Mac. Ohne ihn gibt es kein Thread (Temperatursensor)."
elif dongle_in_vm; then
  ok "Dongle ist mit der VM verbunden"
else
  info "Dongle wird mit der VM verbunden"
  mit_limit 30 "$UTMCTL" usb connect "$VM" "$DONGLE_ID" >/dev/null 2>&1
  for _ in $(seq 1 10); do dongle_in_vm && break; sleep 2; done
  if dongle_in_vm; then
    ok "Dongle ist mit der VM verbunden"
  else
    warn "Dongle konnte nicht automatisch verbunden werden."
    warn "Bitte im UTM-Fenster der VM oben auf das USB-Symbol klicken"
    warn "und \"SONOFF Dongle Plus MG24\" anhaken. Danach das Skript erneut starten."
    warn "(Fragt macOS nach einer Erlaubnis für UTM, bitte \"Erlauben\" wählen.)"
  fi
fi

# 4. Auf Home Assistant warten ---------------------------------------------
ha_antwortet() {
  local code
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$1/" 2>/dev/null)"
  [ "${code:0:1}" = 2 ] || [ "${code:0:1}" = 3 ]
}
info "warte auf Home Assistant (bis zu 5 Minuten)"
ha_ok=no
for _ in $(seq 1 60); do
  if ha_antwortet "$HA_URL"; then ha_ok=yes; break; fi
  sleep 5
done
if [ $ha_ok = no ]; then
  # Fallback: IP-Adresse direkt von UTM holen (falls .local nicht auflöst).
  ip="$(mit_limit 20 "$UTMCTL" ip-address "$VM" 2>/dev/null | grep -E '^[0-9]+\.' | head -1)"
  if [ -n "$ip" ] && ha_antwortet "http://$ip"; then HA_URL="http://$ip"; ha_ok=yes; fi
fi
[ $ha_ok = yes ] && ok "Home Assistant antwortet" || warn "Home Assistant antwortet noch nicht. Ein paar Minuten warten und $HA_URL im Browser öffnen."

# 5. OpenThread Border Router ----------------------------------------------
otbr_state() {
  im_gast "docker exec hassio_cli ha apps info $OTBR 2>/dev/null || docker exec hassio_cli ha addons info $OTBR" \
    | awk '/^state:/ {print $2}'
}
if [ $gast_ok = yes ]; then
  state="$(otbr_state)"
  if [ "$state" = started ]; then
    ok "OpenThread Border Router läuft"
  elif dongle_in_vm; then
    info "OpenThread Border Router wird gestartet (Status: ${state:-unbekannt})"
    # Direkt nach dem Booten ist der Supervisor oft noch beschäftigt und lehnt
    # den Start ab. Deshalb mehrere Versuche; ein Start dauert gut 30 Sekunden.
    for versuch in 1 2 3 4 5; do
      antwort="$(mit_limit 150 "$UTMCTL" exec "$VM" --cmd /bin/sh -c \
        "docker exec hassio_cli ha apps start $OTBR 2>&1 || docker exec hassio_cli ha addons start $OTBR 2>&1" 2>&1)"
      for _ in $(seq 1 6); do [ "$(otbr_state)" = started ] && break 2; sleep 5; done
      info "Versuch $versuch noch ohne Erfolg, neuer Versuch"
    done
    if [ "$(otbr_state)" = started ]; then
      ok "OpenThread Border Router läuft"
    else
      warn "OpenThread Border Router startet nicht. Letzte Meldung:"
      printf '      %s\n' "$antwort" | tail -3
      warn "In Home Assistant unter Einstellungen › Apps nachsehen."
    fi
  else
    warn "OpenThread Border Router wartet auf den Dongle (Status: ${state:-unbekannt})"
  fi
fi

echo
echo "Fertig. Home Assistant: $HA_URL"
