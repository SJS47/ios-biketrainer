#!/bin/bash
# Startet die App im iPhone-Simulator im Vorführmodus und macht Bildschirmfotos.
set -euo pipefail
mkdir -p screenshots logs

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
best = None
for runtime, items in devices.items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in items:
        n = re.fullmatch(r"iPhone (\d+) Pro", d["name"])
        if n:
            key = (version, int(n.group(1)))
            if best is None or key > best[0]:
                best = (key, d["udid"], d["name"], runtime)
if best is None:
    sys.exit("Kein passender iPhone-Simulator gefunden")
print(best[1])
print("Simulator:", best[2], best[3], file=sys.stderr)
')
echo "UDID: $UDID"
xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b

# Bauen für den Simulator und installieren (xtool erledigt beides)
xtool dev run -s 2>&1 | tee logs/build-simulator.log
APP=$(ls -d xtool/*.app | head -1)
BUNDLE=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Info.plist")
echo "App: $APP ($BUNDLE)"
/usr/libexec/PlistBuddy -c "Print" "$APP/Info.plist" > logs/Info.plist.txt || true

xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 || true
xcrun simctl privacy "$UDID" grant all "$BUNDLE" || true

SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"
echo "## Simulator" >> "$SUMMARY"
CRASHED=0

running() {
  local list
  list=$(xcrun simctl spawn "$UDID" launchctl list 2>/dev/null || true)
  echo "$list" | grep -i "$BUNDLE" >> logs/prozesse.txt || true
  [[ "$list" == *"$BUNDLE"* ]]
}

shot() { # name, sheet, scroll, wartezeit
  local name=$1 sheet=$2 scroll=$3 wait=$4
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
  sleep 1
  xcrun simctl launch --stdout="$PWD/logs/app-$name.log" --stderr="$PWD/logs/app-$name.log" \
    "$UDID" "$BUNDLE" -screenshots YES -sheet "$sheet" -scroll "$scroll"
  # Warten, bis die App wirklich bereit ist (der Simulator startet sie unterschiedlich schnell)
  for _ in $(seq 1 90); do
    grep -q "Vorführmodus: Beispieldaten geladen" "logs/app-$name.log" 2>/dev/null && break
    sleep 1
  done
  sleep "$wait"
  xcrun simctl io "$UDID" screenshot "screenshots/$name.png"
  if running; then
    echo "- $name: läuft" | tee -a "$SUMMARY" logs/zusammenfassung.txt
  else
    echo "- $name: App läuft nicht mehr (Absturz?)" | tee -a "$SUMMARY" logs/zusammenfassung.txt
    CRASHED=1
  fi
  echo "--- Protokoll $name (Ende) ---"
  tail -n 15 "logs/app-$name.log" || true
}

shot 01-cockpit none none 15
shot 02-diagramme none charts 10
# Live-Aktivität in der Dynamic Island: App läuft weiter, Einstellungen im Vordergrund
xcrun simctl launch "$UDID" com.apple.Preferences || true
sleep 6
xcrun simctl io "$UDID" screenshot screenshots/03-dynamic-island.png
shot 04-fahrt-gespeichert finish none 5
shot 05-statistik stats none 6
shot 06-fahrten rides none 6
shot 07-geraete devices none 6
shot 08-einstellungen settings none 6
shot 09-pulszone zone none 6
shot 10-protokoll log none 6

# Absturzberichte einsammeln
find ~/Library/Logs/DiagnosticReports -newer "$APP/Info.plist" \( -name "Trainer*" -o -name "*.ips" \) \
  -exec cp {} logs/ \; 2>/dev/null || true

if [ "$CRASHED" = 1 ]; then
  echo "Mindestens ein Bildschirm hat die App beendet. Siehe logs/." >&2
  exit 1
fi
