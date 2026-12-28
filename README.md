# Smarthome: Home Assistant + Zigbee (Sonoff-Dongle)

Home Assistant, Zigbee2MQTT und Mosquitto als Docker-Stack. Läuft jetzt auf dem
MacBook und später mit denselben Dateien auf einem Raspberry Pi.

| Dienst | Aufgabe | Adresse |
|---|---|---|
| Home Assistant | Zentrale, Automationen, App | http://localhost:8123 |
| Zigbee2MQTT | spricht mit dem Sonoff-Dongle und den Zigbee-Geräten | http://localhost:8080 |
| Mosquitto | MQTT-Broker, verbindet Zigbee2MQTT und Home Assistant | nur intern |

> **Thread/Matter (z. B. IKEA TIMMERFLOTTE):** Das geht im Docker-Stack auf dem
> Mac nicht zuverlässig. Dafür gibt es eine eigene Anleitung mit Home Assistant
> OS in einer VM: [docs/thread-auf-dem-mac.md](docs/thread-auf-dem-mac.md)

## Smarthome starten (Home Assistant OS in UTM)

Der Thread/Matter-Server läuft als UTM-VM „Home Assistant“. Zum Starten im
Finder auf **`Smarthome starten.command`** im Repo-Ordner doppelklicken, oder im
Terminal:

```bash
./scripts/ha-vm-start.sh
```

Das Skript öffnet UTM, startet die VM, reicht den Sonoff-Dongle durch, wartet,
bis Home Assistant unter http://homeassistant.local antwortet, und startet den
OpenThread Border Router. Hängt der Dongle nach einem Mac-Neustart, startet es
die VM einmal sauber neu. Man kann es jederzeit erneut aufrufen; eine laufende
VM bleibt unangetastet.

Beim ersten Doppelklick fragt macOS eventuell, ob das Terminal UTM steuern
darf: **OK** wählen.

## Welcher Adapter-Typ?

In `.env` muss `ZIGBEE_ADAPTER` zum Chip im Dongle passen (Modell steht auf dem Stick):

| Dongle | `ZIGBEE_ADAPTER` |
|---|---|
| ZBDongle-E, Dongle Plus MG24, Dongle Lite MG21, Dongle Max | `ember` |
| ZBDongle-P, Dongle Plus CC2674P10 | `zstack` |

## Start auf dem MacBook

Docker auf macOS kann USB-Sticks nicht direkt an Container weitergeben. Ein
kleines Skript (`socat`) stellt den Dongle deshalb per Netzwerk bereit.

1. [Docker Desktop](https://www.docker.com/products/docker-desktop/) oder
   [OrbStack](https://orbstack.dev) installieren und starten.
2. `brew install socat`
3. Repo klonen und einrichten:
   ```bash
   git clone https://github.com/Phibonaccip/smarthome.git
   cd smarthome
   ./scripts/setup.sh
   ```
   Das Skript zeigt den Port des Dongles an, z. B. `/dev/cu.usbserial-1420`.
4. `.env` öffnen und `MAC_SERIAL_PORT` und `ZIGBEE_ADAPTER` eintragen.
5. Starten: `./scripts/start.sh`
6. http://localhost:8123 öffnen und Konto anlegen.
7. In Home Assistant: **Einstellungen › Geräte & Dienste › Integration hinzufügen › MQTT**,
   Broker `mosquitto`, Port `1883`, ohne Benutzer/Passwort.
   Falls Home Assistant den Dongle als „ZHA“ vorschlägt: ignorieren.
8. http://localhost:8080 (Zigbee2MQTT) öffnen, **Anlernen aktivieren** klicken und
   das erste Gerät in den Kopplungsmodus bringen. Es erscheint danach
   automatisch in Home Assistant.

Stoppen: `./scripts/start.sh down` · Logs: `./scripts/start.sh logs -f`

Hinweis: Wenn das MacBook schläft oder zugeklappt ist, ist auch das Smarthome
aus. Für den Dauerbetrieb ist der Raspberry Pi gedacht.

## Umzug auf den Raspberry Pi

Empfohlen: Raspberry Pi 5 (4 oder 8 GB) mit SSD statt SD-Karte, Raspberry Pi
OS Lite 64-bit.

1. Docker installieren:
   ```bash
   curl -fsSL https://get.docker.com | sh
   sudo usermod -aG docker $USER   # danach neu einloggen
   ```
2. Auf dem Mac stoppen (`./scripts/start.sh down`) und die nicht versionierten
   Daten mitnehmen, damit Geräte nicht neu gekoppelt werden müssen:
   ```bash
   tar czf smarthome-daten.tgz .env homeassistant zigbee2mqtt/data
   scp smarthome-daten.tgz pi@<pi-adresse>:~
   ```
3. Auf dem Pi:
   ```bash
   git clone https://github.com/Phibonaccip/smarthome.git && cd smarthome
   tar xzf ~/smarthome-daten.tgz
   ls -l /dev/serial/by-id/        # Pfad des Dongles
   ```
4. In `.env` `ZIGBEE_DEVICE` auf den Pfad aus `/dev/serial/by-id/` setzen.
5. Dongle umstecken (am besten mit USB-Verlängerung, weg von USB-3-Ports und SSD)
   und `./scripts/start.sh` ausführen.
6. Home Assistant ist jetzt unter `http://<pi-adresse>:8123` erreichbar.
   In der MQTT-Integration den Broker von `mosquitto` auf `localhost` ändern
   (Home Assistant läuft auf dem Pi im Host-Netzwerk).

## Was liegt im Repo, was nicht?

Im Repo: Compose-Dateien, Skripte, `homeassistant/configuration.yaml`,
Automationen/Skripte/Szenen als YAML.

Nicht im Repo (`.gitignore`): `.env`, `homeassistant/.storage` (Konten, Tokens),
die Datenbank und `zigbee2mqtt/data` (enthält den Zigbee-Netzwerkschlüssel).
Diese Daten regelmäßig sichern, z. B. mit dem tar-Befehl oben.

## Tipps

- Zuerst Geräte mit Netzstrom koppeln (Steckdosen, Lampen). Sie verstärken das
  Zigbee-Netz für die batteriebetriebenen Sensoren.
- Den Zigbee-Kanal (`channel` in der Z2M-Konfiguration) nach dem Koppeln nicht mehr ändern.
- Updates: `./scripts/start.sh pull` und danach `./scripts/start.sh`.
