# Trainer als iPhone-App: bauen und installieren (Windows)

Diese Anleitung führt dich vom Windows-PC bis zur fertigen App auf dem iPhone.
Gebaut wird mit **xtool** in WSL, installiert und dauerhaft gehalten mit **AltStore**.

Rechne für das erste Mal mit gut einer Stunde, das meiste ist Warten auf Downloads.
Danach dauert ein neuer Build ein paar Minuten.

---

## Abkürzung: fertige IPA von GitHub laden (ohne WSL und xtool)

Bei jeder Änderung baut ein Mac bei GitHub die App mit derselben xtool-Version, die du unter
Windows nutzen würdest. Die fertige IPA kannst du direkt herunterladen und **Schritt 1 bis 6
überspringen**:

1. Im Browser <https://github.com/SJS47/ios-biketrainer/actions> öffnen und anmelden.
2. Den obersten Lauf **„Build und Test“** mit grünem Haken antippen.
3. Ganz unten unter **Artifacts** auf **Trainer-IPA** tippen. Das lädt eine ZIP.
4. Die ZIP in der Dateien-App antippen, dann entpackt sie sich zu `Trainer.ipa`.
5. Weiter mit **Schritt 7**: erst AltStore einrichten (7.1), dann den Trainer installieren (7.2).

Die Artefakte bleiben 30 Tage erhalten. Danach unter Actions → „Build und Test“ →
**Run workflow** einen neuen Lauf starten.

Die Schritte 1 bis 6 brauchst du nur, wenn du lieber selbst auf dem PC baust.

---

## Was du brauchst

- **Windows 10 oder 11** mit Administratorrechten
- **Rund 40 GB freien Speicher**: Xcode allein ist etwa 3 GB groß, entpackt deutlich mehr
- **Eine Apple-ID für xtool**: Am besten nimmst du dieselbe Zweit-Apple-ID wie für AltStore.
  xtool meldet sich mit Benutzername und Passwort über inoffizielle Apple-Schnittstellen an.
- **AltStore auf dem iPhone.** Wie du es einrichtest, steht in Schritt 7.1.
- **Den Ordner `TrainerApp`** aus der ZIP

Die Versionen in dieser Anleitung passen zu **xtool 1.24.0**, der aktuellen stabilen Version.
xtool verlangt dafür **Swift 6.4** und **Xcode 27.1**.

---

## 1. WSL mit Ubuntu einrichten

1. **PowerShell als Administrator** öffnen: Startmenü → „PowerShell“ → Rechtsklick →
   „Als Administrator ausführen“.
2. Eingeben:

   ```powershell
   wsl --install -d Ubuntu-24.04
   ```

3. Den PC neu starten, wenn Windows danach fragt.
4. Danach öffnet sich Ubuntu von selbst, sonst im Startmenü „Ubuntu 24.04“ starten.
   Lege einen Benutzernamen und ein Passwort fest. Das Passwort brauchst du für `sudo`.

**Ab hier laufen alle Befehle im Ubuntu-Fenster**, nicht in PowerShell.

---

## 2. Pakete und Swift 6.4 installieren

**1. Pakete installieren.** Einmal kopieren und mit Enter ausführen:

```bash
sudo apt update
sudo apt install -y binutils git gnupg2 libc6-dev libcurl4-openssl-dev libedit2 libgcc-13-dev \
  libpython3-dev libsqlite3-0 libstdc++-13-dev libxml2-dev libncurses-dev libz3-dev pkg-config \
  tzdata unzip zlib1g-dev usbmuxd libfuse2t64
```

**2. Swift herunterladen und entpacken** (etwa 1 GB):

```bash
cd ~
curl -fLO https://download.swift.org/swift-6.4.1-release/ubuntu2404/swift-6.4.1-RELEASE/swift-6.4.1-RELEASE-ubuntu24.04.tar.gz
tar xzf swift-6.4.1-RELEASE-ubuntu24.04.tar.gz
rm swift-6.4.1-RELEASE-ubuntu24.04.tar.gz
```

**3. Swift dauerhaft in den Pfad legen:**

```bash
echo 'export PATH="$HOME/swift-6.4.1-RELEASE-ubuntu24.04/usr/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

**4. Prüfen:**

```bash
swift --version
```

Es muss `Swift version 6.4.1` erscheinen.

> **Wenn der Download abbricht:** Den `curl`-Befehl mit `-C -` wiederholen, dann lädt er dort weiter:
> `curl -fLO -C - https://download.swift.org/...` (dieselbe Adresse wie oben).

---

## 3. xtool installieren

```bash
curl -fL "https://github.com/xtool-org/xtool/releases/download/1.24.0/xtool-$(uname -m).AppImage" -o xtool
chmod +x xtool
sudo mv xtool /usr/local/bin/
xtool --help
```

Es muss eine Übersicht mit `OVERVIEW: Cross-platform Xcode replacement` erscheinen.

> **Fehlermeldung mit „FUSE“ oder „libfuse“:** `sudo apt install -y libfuse2t64` ausführen und
> `xtool --help` wiederholen.

---

## 4. Xcode 27.1 herunterladen

1. Diese Seite in deinem **Windows-Browser** öffnen und mit der Apple-ID anmelden:
   <https://developer.apple.com/download/all/?q=Xcode>
2. **Xcode 27.1** herunterladen. Die Datei heißt etwa `Xcode_27.1.xip`.
   Mit `curl` geht das nicht, weil die Seite eine Anmeldung braucht.
3. Die Datei nach Ubuntu kopieren. `DEINNAME` ersetzt du durch deinen Windows-Benutzernamen:

   ```bash
   cp /mnt/c/Users/DEINNAME/Downloads/Xcode_27.1.xip ~/
   file ~/Xcode_27.1.xip
   ```

   Die zweite Zeile muss `xar archive` melden. Ist die Datei kaputt oder unvollständig, hängt
   xtool im nächsten Schritt.

---

## 5. xtool einrichten

```bash
xtool setup
```

1. **Login mode:** `1` wählen (*Password*, für kostenlose Apple-IDs).
2. **Anmelden:** Apple-ID, Passwort und den Zwei-Faktor-Code eingeben.
3. **Path to Xcode.xip:** `~/Xcode_27.1.xip` eingeben.

Das Entpacken dauert eine Weile, 10 bis 30 Minuten sind normal.

Danach prüfen:

```bash
swift sdk list
```

Es muss `darwin` erscheinen.

---

## 6. Die App bauen

**1. Projekt nach Ubuntu kopieren.** Die ZIP liegt z. B. in deinen Windows-Downloads:

```bash
cd ~
cp /mnt/c/Users/DEINNAME/Downloads/Trainer-iOS.zip ~/
unzip -o Trainer-iOS.zip
cd TrainerApp
```

**2. IPA-Datei bauen:**

```bash
xtool dev build --ipa
```

- Der erste Build lädt nichts nach, dauert aber einige Minuten.
- Am Ende steht `Wrote to …/xtool/Trainer.ipa`.

**3. Die IPA nach Windows kopieren:**

```bash
cp xtool/Trainer.ipa /mnt/c/Users/DEINNAME/Desktop/
```

> **Wenn Fehler kommen:** Schick mir die **komplette Ausgabe ab der ersten Zeile mit `error:`**.
> Bei GitHub baut die App ohne Fehler, allerdings mit Xcode 26.3. Mit Xcode 27.1 bei dir kann
> trotzdem eine Meldung kommen. Die behebe ich dann und schicke dir geänderte Dateien.

---

## 7. Mit AltStore aufs iPhone

Mit einer kostenlosen Apple-ID läuft eine selbst installierte App 7 Tage, dann muss sie neu
signiert werden. Das übernimmt **AltStore Classic** zusammen mit **AltServer** auf deinem PC:
Sobald iPhone und PC im selben WLAN sind und AltServer läuft, frischt AltStore die Apps auf.

> **Warum nicht SideStore?** SideStore braucht auf dem iPhone die App LocalDevVPN. Apple hat
> LocalDevVPN am 10. Dezember 2026 aus dem App Store genommen, und die AltStore-PAL-Quelle dafür
> geht auch nicht mehr. Für die stabile SideStore-Version gibt es noch keinen offiziellen Ersatz.
> AltStore Classic braucht kein VPN, dafür den PC mit AltServer.

### 7.1 AltStore einrichten (einmalig, etwa 20 Minuten)

**Vorher:**
- iPhone mit Code-Sperre
- USB-Kabel
- iPhone und PC im selben WLAN
- Eine Apple-ID mit Zwei-Faktor-Anmeldung. Am besten die Zweit-Apple-ID, die du auch für xtool
  nimmst. Sie muss nicht die Apple-ID des iPhones sein.

**Auf dem PC:**
1. **iTunes** aus dem Microsoft Store installieren. iCloud brauchst du nicht.
   > **„Treiber nicht installiert“ in iTunes?** Unter Einstellungen → Windows Update →
   > Erweiterte Optionen → **Optionale Updates → Treiberupdates** nach Einträgen von „Apple, Inc.“
   > schauen und installieren. Hilft das nicht, iTunes aus dem Store deinstallieren und die
   > 64-Bit-Version direkt von Apple installieren: <https://www.apple.com/itunes/download/win64>
2. **AltServer** laden: <https://cdn.altstore.io/file/altstore/altinstaller.zip>
   (das ist der Windows-Download von altstore.io). Die ZIP entpacken und `Setup.exe` ausführen.
3. Im Startmenü „AltServer“ suchen → Rechtsklick → **Als Administrator ausführen**.
   Fragt Windows nach dem Netzwerkzugriff, **private Netzwerke** erlauben.
   AltServer erscheint als Symbol unten rechts in der Taskleiste (eventuell hinter dem Pfeil ^).
4. Das iPhone per Kabel anschließen und entsperren. Auf dem iPhone **Vertrauen** tippen und den
   Code eingeben.
5. **iTunes** öffnen und mit deiner Apple-ID anmelden.
6. In iTunes oben links auf das **iPhone-Symbol** klicken → **Übersicht** → ganz unten
   **„Mit diesem iPhone über WLAN synchronisieren“** anhaken → **Anwenden**.
   Das braucht AltServer, um das iPhone später ohne Kabel zu finden.
7. Auf das **AltServer-Symbol** in der Taskleiste klicken → **Install AltStore** → dein iPhone.
8. Apple-ID und Passwort eingeben. Sie gehen nur an Apple. Warten, bis AltServer meldet, dass
   AltStore installiert ist. Erscheint AltStore nicht auf dem Home-Bildschirm, das iPhone neu starten.

**Auf dem iPhone:**
9. **Einstellungen → Allgemein → VPN und Geräteverwaltung** öffnen.
   Deine Apple-ID antippen → **Vertrauen** → noch einmal **Vertrauen**.
10. **Einstellungen → Datenschutz & Sicherheit → Entwicklermodus** (ganz unten) einschalten und
    **Neustart** tippen. Nach dem Neustart **Aktivieren** tippen und den Code eingeben.
11. **AltStore** öffnen. Unter **Settings** mit **derselben Apple-ID** anmelden, falls es nicht von
    selbst fragt. Dort auch **Background Refresh** einschalten.

**AltServer muss laufen,** wenn AltStore installieren oder auffrischen soll. Nach jedem Neustart
des PCs startest du es wieder über das Startmenü als Administrator.

### 7.2 Den Trainer installieren

**1. Die IPA auf den PC holen.** Bei GitHub den obersten grünen Lauf öffnen, **Trainer-IPA**
laden und die ZIP entpacken (siehe Abkürzung oben). Baust du selbst, liegt sie schon auf dem PC.

**2. Vom PC aus installieren:**
1. iPhone per Kabel anstecken und entsperren. AltServer muss laufen.
2. **Shift gedrückt halten** und auf das **AltServer-Symbol** in der Taskleiste klicken
   (klappt es nicht, Shift + Rechtsklick). Jetzt gibt es zusätzlich **Sideload .ipa…**.
3. **Sideload .ipa… → dein iPhone → `Trainer.ipa`** wählen und warten, bis AltServer fertig meldet.

> **Warum nicht über AltStore auf dem iPhone?** Dort (**My Apps → +**) bricht die Installation
> mit **AltServer.ServerError 2005** ab („The given data was not valid JSON“). AltServer für
> Windows schickt AltStore dabei eine Antwort, die AltStore nicht lesen kann. Über das
> AltServer-Menü am PC klappt es.

**Wie viel Platz du hast:** Mit der kostenlosen Apple-ID sind pro Gerät höchstens **3 Apps** aktiv.
AltStore zählt mit, der Trainer auch, bleibt noch eine.

Außerdem gibt es nur **10 neue App-IDs pro Woche**. Der Trainer braucht beim ersten Installieren 2,
eine für die App und eine für die Live-Aktivität. Updates derselben App brauchen normalerweise keine
neuen. Meldet AltStore trotzdem, dass keine App-IDs mehr frei sind, musst du ein paar Tage warten.

**3. Beim ersten Start fragt die App nach:**
- **Bluetooth:** erlauben, sonst findet sie keine Geräte.
- **Lokales Netzwerk:** erlauben, wenn du Home Assistant über die Heimnetz-Adresse nutzt.

**4. Live-Aktivität prüfen:** In den iOS-Einstellungen → Trainer → **Live-Aktivitäten** muss an sein.

### 7.3 Alle 7 Tage auffrischen

Neben jeder App zeigt AltStore unter **My Apps**, wie viele Tage sie noch läuft.
- AltStore frischt im Hintergrund selbst auf, wenn das iPhone im selben WLAN ist wie der PC mit
  laufendem AltServer. Der PC muss also mindestens einmal in der Woche an sein.
- Von Hand: bei laufendem AltServer AltStore öffnen und unter **My Apps** auf **Refresh All** tippen.
- Bricht das Auffrischen ebenfalls mit Fehler 2005 ab, installierst du den Trainer einfach wie in
  7.2 noch einmal über **Sideload .ipa…** am PC. Die App wird überschrieben, Fahrten und
  Einstellungen bleiben erhalten.
- Ist eine App abgelaufen, startet sie nicht mehr. Deine Fahrten bleiben erhalten, nach dem
  Auffrischen geht sie wieder.
- Ist **AltStore selbst** abgelaufen: iPhone an den PC, AltServer-Symbol → **Install AltStore**.
  AltStore vorher **nicht löschen**, dann bleibt alles erhalten.

Ein VPN brauchst du dafür nicht. Die Tailscale-App stört also nicht.

### 7.4 Auf dem iPad

Es ist dieselbe IPA. Richte AltStore auf dem iPad genauso ein wie auf dem iPhone, mit derselben
Apple-ID und demselben PC. Danach installierst du dort `Trainer.ipa`. Die App erkennt das iPad und
zeigt ein eigenes Layout. Fahrten und Einstellungen liegen pro Gerät, iPhone und iPad teilen sie nicht.

### Updates

Wenn ich etwas ändere, liegt die neue IPA nach ein paar Minuten bei GitHub unter Actions
(siehe Abkürzung oben). Baust du selbst: Dateien aktualisieren, `xtool dev build --ipa`
ausführen. In beiden Fällen installierst du die neue IPA wie beim ersten Mal über
**Sideload .ipa…** am PC.

Die App bleibt dabei dieselbe, deine Fahrten und Einstellungen bleiben erhalten.
**Löschst du die App, sind die gespeicherten Fahrten auf dem iPhone weg.** In Garmin Connect
bleiben sie natürlich.

---

## 8. In der App einrichten

**1. Home Assistant verbinden.** Unter … → Einstellungen → **Home Assistant und Garmin Connect**:

- **Adresse:** deine Home-Assistant-Adresse mit `https://`, z. B. `https://dein-pi.tailXXXX.ts.net`.
  - Läuft dort **Tailscale Funnel**, geht der Upload überall, auch ohne Tailscale auf dem iPhone.
  - Bei **Tailscale serve** (nur im Tailnet) muss die Tailscale-App auf dem iPhone verbunden sein.
  - **Zu Hause** geht auch `http://homeassistant.local:8123`.
- **Token:** derselbe langlebige Token wie in der Web-App. Er liegt nur im Schlüsselbund des iPhones.
- **Verbindung testen** muss melden: „Alles bereit“.

Auf dem Pi ändert sich nichts. Die App ruft denselben Dienst `pyscript.trainer_upload` auf wie die Web-App.

**2. Fahrer und Rad prüfen.** Gewicht mit Rad, Kettenblatt (40) und Ritzel (Zwift Cog: 14) eintragen.

**3. Geräte verbinden.** Im Cockpit oben links auf das **Antennen-Symbol** tippen:
- **Rollentrainer → Verbinden:** kurz antreten, dann den D100 in der Liste antippen.
- **Zwift Click → Koppeln:** eine Taste am Click drücken. Erscheinen zwei Einträge, beide koppeln.
- **Puls → Verbinden:** an der Garmin-Uhr „Herzfrequenz übertragen“ einschalten.

Danach verbinden sich alle drei beim Öffnen der App von selbst.

**4. Rundentaste festlegen (optional).** In den Einstellungen unter „Schalten“ auf
**Rundentaste festlegen** tippen und eine freie Taste am Click drücken.

---

## Was neu ist gegenüber der Web-App

| | |
|---|---|
| **Bluetooth** | CoreBluetooth statt Web Bluetooth. Funktioniert direkt auf dem iPhone, kein Bluefy und kein WebBLE mehr. |
| **Hintergrund** | Die Aufzeichnung läuft weiter, wenn das iPhone gesperrt ist oder du die App wechselst. |
| **Live-Aktivität** | Watt, Gang, Puls, Zeit und Zonenfarbe auf dem Sperrbildschirm und in der Dynamic Island. |
| **Cockpit** | Der Hintergrund leuchtet in der Farbe deiner Leistungszone oder Pulszone. Im Querformat gibt es ein eigenes Layout. |
| **iPad** | Eigenes Layout ohne Scrollen. Im Querformat links Leistung und Kennzahlen, in der Mitte große Diagramme, rechts Gang und Steuerung. Im Hochformat Leistung und Gang oben, Diagramme darunter. |
| **Schaltgefühl** | Animierte Kassette. Hoch und runter fühlen sich unterschiedlich an, am Anschlag gibt es einen Doppel-Ruck. Klick-Ton optional. |
| **Sprach-Coach** | Zwischenstände, Pulszone, Runden, Auto-Pause und Rekorde werden angesagt. Abschalten über das Lautsprecher-Symbol im Cockpit. |
| **Warnton** | Kommt auch bei Stumm-Schalter und gesperrtem iPhone. Musik wird kurz leiser. |
| **Statistik** | Bestwerte (5 s, 1, 5, 20, 60 min), Leistungskurve, FTP-Schätzung, Wochenübersicht. Konfetti bei neuem Rekord. |
| **Automatik** | Auto-Pause und optional Auto-Start, Runden per Click-Taste. Die Runden landen in Garmin Connect. |
| **Fahrten** | Die FIT-Dateien liegen in der Dateien-App unter „Auf meinem iPhone → Trainer → Fahrten“. |

---

## Was getestet ist und was nicht

**Getestet:**
- **Kern:** FIT-Datei, Physik, Click- und Trainer-Protokoll, Zonen, Bestwerte und Auto-Pause.
  18 Tests, unter Linux und bei jedem Build auf GitHub. Die FIT-Datei ist **Byte für Byte
  identisch** mit der aus der Web-App. Die Version mit Runden liest Garmins offizielles FIT SDK
  ohne Fehler.
- **Kompilieren:** Die ganze App einschließlich Live-Aktivität baut bei jeder Änderung auf einem
  Mac bei GitHub mit Xcode 26.3 ohne Fehler, mit xtool wie unter Windows.
- **Simulator:** Auf einem iPhone 17 Pro und einem iPad Pro 13 Zoll mit iOS 26.2 startet die
  App im Demo-Modus. Auf Bildschirmfotos geprüft sind:
  - Cockpit im Hoch- und Querformat
  - Diagramme, Fahrten, Statistik, Geräte, Einstellungen und Pulszone
  - die Live-Aktivität in der Dynamic Island
  - das iPad-Layout im Hoch- und Querformat

  Die Fotos liegen im Branch `ergebnisse`.

**Nicht getestet,** weil der Simulator es nicht kann oder dein Pi dafür nötig ist:
- **Bluetooth:** D100, Zwift Click und der Puls der Garmin-Uhr über CoreBluetooth.
  Der Simulator hat kein Bluetooth.
- **Haptik, Warnton und Sprachansagen** auf dem echten iPhone
- **Hintergrundbetrieb** bei gesperrtem iPhone und die Sperrbildschirm-Ansicht der Live-Aktivität
- **AltStore:** ob die Signatur mit Live-Aktivität klappt
- **Upload:** zu deinem Home Assistant

Wenn etwas nicht geht, schick mir das **Bluetooth-Protokoll** (… → Bluetooth-Protokoll →
Teilen-Symbol oben rechts).
