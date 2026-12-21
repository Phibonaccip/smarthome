# Thread & Matter auf dem MacBook (Home Assistant OS in UTM)

Für Thread-Geräte wie den IKEA TIMMERFLOTTE läuft Home Assistant hier nicht im
Docker-Stack, sondern als **Home Assistant OS in einer VM** (UTM). Die VM hängt
per Netzwerk-Bridge direkt im Heimnetz, bekommt den Sonoff-Dongle per USB und
nutzt die offiziellen Apps „OpenThread Border Router“ und „Matter Server“.

> Wichtig: Nach dem Umflashen kann der Dongle Plus MG24 kein Zigbee mehr.
> Der Docker-Stack (Zigbee2MQTT) wird damit vorerst nicht gebraucht.
> Das Smarthome läuft nur, solange der Mac wach ist.

## 0. Vorbereitung

- Mac-Chip prüfen: `uname -m` → `arm64` = Apple Silicon (diese Anleitung).
  Bei `x86_64` (Intel) statt des aarch64-Images das `ova`/`qcow2` für
  „generic-x86-64“ nehmen.
- Docker-Stack stoppen, damit der Dongle frei ist:
  ```bash
  cd ~/smarthome   # bzw. dein Repo-Ordner
  ./scripts/start.sh down
  ```
- Am besten per **LAN-Kabel** ins Netz. Eine Bridge über WLAN klappt auf dem
  Mac oft nicht.

## 1. Dongle auf Thread-Firmware flashen

1. In **Chrome oder Edge** (Safari kann kein Web-Serial) öffnen:
   https://dongle.sonoff.tech/sonoff-dongle-flasher/
2. Dongle auswählen (**Dongle Plus MG24 / Dongle-PMG24**), verbinden,
   Firmware **OpenThread RCP** wählen und flashen.
3. Fertig, wenn der Flasher Erfolg meldet. Zurück auf Zigbee geht später
   genauso.

## 2. UTM installieren und Home Assistant OS laden

```bash
brew install --cask utm
```
(oder von https://mac.getutm.app)

Image von https://github.com/home-assistant/operating-system/releases/latest
laden: `haos_generic-aarch64-<version>.qcow2.xz`, dann entpacken:
```bash
cd ~/Downloads && xz -d haos_generic-aarch64-*.qcow2.xz
```

## 3. VM anlegen

1. UTM → **Neue virtuelle Maschine** → **Virtualisieren** → **Andere**.
2. Kein Boot-Image auswählen („Überspringen“). 4 GB RAM, 2 CPU-Kerne.
   **Display aktiviert lassen** und unter QEMU › USB die USB-Freigabe einschalten,
   sonst fehlt später das USB-Symbol.
3. Vor dem Fertigstellen **„VM-Einstellungen öffnen“** anhaken.
4. In den Einstellungen:
   - **Netzwerk:** Modus **Bridged (Erweitert)**, Schnittstelle = dein
     LAN-Adapter (meist `en0`; welcher aktiv ist, zeigt `ifconfig`).
   - **Laufwerke:** Das automatisch angelegte Laufwerk **löschen**, dann
     **Neu → Importieren** und die entpackte `.qcow2` wählen.
     Danach die Größe auf **32 GB** erhöhen.
5. Speichern und VM starten. Nach 1–3 Minuten ist Home Assistant unter
   http://homeassistant.local:8123 erreichbar → Konto anlegen. Neuere Versionen
   laufen danach auf Port 80, also http://homeassistant.local ohne Port.

## 4. Dongle an die VM geben

Während die VM läuft: in der UTM-Symbolleiste auf das **USB-Symbol** klicken
und den Sonoff-Dongle auswählen (macOS fragt evtl. nach Erlaubnis).
In Home Assistant prüfen: **Einstellungen › System › Hardware › Alle Hardware**
→ der Dongle taucht als `/dev/ttyUSB0` oder `/dev/ttyACM0` auf.

## 5. Thread Border Router einrichten

1. **Einstellungen › Apps** (früher „Add-ons“) › **App-Store** →
   **OpenThread Border Router** installieren.
2. Reiter **Konfiguration**:
   - Gerät: der Sonoff-Dongle
   - Baudrate: **115200** (so antwortete die Sonoff-RCP-Firmware im Dez. 2026 auf dem
     MG24; Sonoff nennt teils 460800. Wenn der Border Router keine Antwort bekommt,
     den anderen Wert probieren.)
   - Hardware-Flusskontrolle: **aus**
3. Reiter **Info**: „Beim Start starten“ und „Watchdog“ an → **Starten**.
4. Unter **Einstellungen › Geräte & Dienste** die Integrationen
   **OpenThread Border Router** und **Thread** bestätigen.
   Unter **Einstellungen › Thread** sollte ein Netz `ha-thread-…` stehen.
   Falls nicht: die ganze VM einmal neu starten.

## 6. Matter einrichten

**Einstellungen › Geräte & Dienste › Integration hinzufügen › Matter**.
Home Assistant installiert den Matter Server dabei automatisch.

## 7. TIMMERFLOTTE koppeln (mit dem Handy)

1. **Home-Assistant-App** auf dem Handy installieren, mit deinem Home
   Assistant verbinden. Bluetooth am Handy an, Handy im selben WLAN.
2. Thread-Zugangsdaten ans Handy geben:
   - iPhone: App › Einstellungen › Companion App › Fehlerbehebung ›
     **Thread-Zugangsdaten synchronisieren**
   - Android: **Einstellungen › Thread** › Netz `ha-thread-…` als bevorzugt
     setzen bzw. „An Gerät senden“.
3. TIMMERFLOTTE zurücksetzen (Taste gedrückt halten, bis die LED blinkt),
   Batterie drin lassen, nah ans Handy legen.
4. In der App: **Einstellungen › Geräte & Dienste › Gerät hinzufügen ›
   Matter-Gerät** → QR-Code auf dem TIMMERFLOTTE scannen.

### Falls das iPhone nicht koppeln kann: über das Mac-Bluetooth

So hat es im Dezember 2026 geklappt, als die iPhone-Kopplung immer mit
„Home konnte keine Verbindung zu diesem Gerät herstellen“ abbrach (der Sensor trat
dem Thread-Netz zwar bei, das iPhone erreichte ihn danach aber nicht):

1. Apple-Profil **EnableBluetoothCentralMatterClientDeveloperMode** mit der
   Apple-ID von developer.apple.com laden, unter Systemeinstellungen ›
   Datenschutz & Sicherheit › Profile installieren, Mac neu starten.
   Ohne Profil blockiert macOS Matter-Bluetooth („The specified UUID is not
   allowed for this operation“).
2. Vorübergehend einen Matter-Controller auf dem Mac (matter.js per npm in
   eigenem Ordner) starten, den Sensor mit seinem 11-stelligen Code per
   Bluetooth koppeln und dabei das Thread-Dataset von Home Assistant
   (Einstellungen › Thread) mitgeben. macOS muss dem Programm Zugriff aufs
   lokale Netzwerk erlauben.
3. Am Mac ein Kopplungsfenster öffnen und den Sensor damit in Home Assistant
   (Matter › Gerät hinzufügen mit Code) übernehmen.
4. Mac-Kopplung vom Sensor entfernen, Hilfsprogramm löschen. Das Profil kann
   danach wieder weg.

## 8. Mac wach halten

Systemeinstellungen › Batterie (bzw. Energie) › „Automatischen Ruhezustand
bei ausgeschaltetem Display verhindern“ aktivieren, Mac am Netzteil lassen.
UTM kann die VM beim Login automatisch starten.

## Später: Umzug auf den Raspberry Pi

Auf dem Pi Home Assistant OS installieren, in der VM unter
**Einstellungen › System › Backups** ein vollständiges Backup erstellen und
beim Einrichten des Pi „Aus Backup wiederherstellen“ wählen. Dongle umstecken,
fertig. Thread-Netz und Geräte bleiben erhalten.

## Wenn etwas hakt

- **„cannot create vmnet interface“ beim Start:** falsche Bridge-Schnittstelle.
  LAN-Adapter wählen (nicht WLAN), Namen per `ifconfig` prüfen.
- **Kopplung bleibt hängen:** Thread-Zugangsdaten am Handy neu
  synchronisieren, Gerät zurücksetzen, nochmal versuchen. IPv6 im Router
  (z. B. FRITZ!Box: Heimnetz › Netzwerk › IPv6) eingeschaltet lassen.
- **Dongle fehlt in HA:** in UTM erneut übers USB-Symbol verbinden (nach jedem
  VM-Neustart nötig). Vorher den Flasher-Tab in Chrome schließen.
- **Border Router startet immer neu:** Firmware prüfen. Antwortet der Stick noch
  im Zigbee-Protokoll, hat das Flashen nicht gegriffen → erneut OpenThread RCP flashen.
