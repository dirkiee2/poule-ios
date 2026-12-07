#!/usr/bin/env bash
# Maakt de schermafbeeldingen voor de App Store: 8 van de iPhone Pro Max (1320×2868) en 2 van de iPad.
# De app draait in proefmodus (-pouleProef YES, verzonnen gegevens) in licht, zonder clublogo's en zonder beheerschermen.
# Gebruik: scripts/appstore-screens.sh <pad/naar/Poule.app> <uitvoermap>
set -euo pipefail
APP="$1"
OUT="$2"
mkdir -p "$OUT"
BUNDLE=nl.tweededivisiepoule.app

# kies <iphone|ipad>: de nieuwste iPhone Pro Max, of de nieuwste iPad
kies() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
soort = sys.argv[1]
devs = [(rt, d) for rt, ds in json.load(sys.stdin)["devices"].items() if "iOS" in rt for d in ds]
if soort == "iphone":
    pick = [(rt, d) for rt, d in devs if d["name"].startswith("iPhone") and "Pro Max" in d["name"]]
else:
    pick = [(rt, d) for rt, d in devs if d["name"].startswith("iPad")]
if not pick:
    sys.exit(1)
import re
pick.sort(key=lambda x: (tuple(int(n) for n in re.findall(r"\d+", x[0].split(".")[-1])), tuple(int(n) for n in re.findall(r"\d+", x[1]["name"]))))
rt, d = pick[-1]
print(d["udid"] + "|" + d["name"] + "|" + rt)
' "$1"
}

# start <toestel>: opstarten, statusbalk opruimen, app installeren, licht
start() {
  DEVICE="$1"
  xcrun simctl boot "$DEVICE" || true
  xcrun simctl bootstatus "$DEVICE" -b
  xcrun simctl status_bar "$DEVICE" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
  xcrun simctl install "$DEVICE" "$APP"
  xcrun simctl ui "$DEVICE" appearance light || true
}

# shot <naam> <tabblad> [extra opstartparameters...]
shot() {
  local name="$1" tab="$2"; shift 2
  xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$DEVICE" "$BUNDLE" -pouleProef YES -pouleZonderLogos YES -pouleTab "$tab" "$@"
  sleep 6
  xcrun simctl io "$DEVICE" screenshot "$OUT/$name.png"
  echo "Schermafbeelding: $name"
}

PHONE_INFO=$(kies iphone) || { echo "Geen iPhone Pro Max-simulator gevonden"; exit 1; }
IFS="|" read -r DEVICE DEVICE_NAME RUNTIME <<< "$PHONE_INFO"
echo "iPhone: $DEVICE_NAME ($DEVICE) · $RUNTIME"
start "$DEVICE"

shot 01-thuis thuis
shot 02-ronde-invullen ronde -pouleRonde 10
shot 03-ronde-gespeeld ronde -pouleRonde 8
shot 04-stand stand
shot 05-jouw-ronde thuis -pouleThuisBoven jouwronde
shot 06-terugblik thuis -pouleTerugblik 8
shot 07-competitie competitie
shot 08-zoeken zoeken

FOUT=0
for f in "$OUT"/0*.png; do
  B=$(sips -g pixelWidth "$f" | awk '/pixelWidth/ {print $2}')
  H=$(sips -g pixelHeight "$f" | awk '/pixelHeight/ {print $2}')
  if [ "$B" != "1320" ] || [ "$H" != "2868" ]; then
    echo "FOUT: $f is ${B}×${H}, verwacht 1320×2868"
    FOUT=1
  fi
done
xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
xcrun simctl shutdown "$DEVICE" || true
[ "$FOUT" = 0 ] || exit 1

PAD_INFO=$(kies ipad) || { echo "Geen iPad-simulator gevonden"; exit 1; }
IFS="|" read -r DEVICE DEVICE_NAME RUNTIME <<< "$PAD_INFO"
echo "iPad: $DEVICE_NAME ($DEVICE) · $RUNTIME"
start "$DEVICE"
shot ipad-login thuis -pouleScherm login
shot ipad-thuis thuis
for n in ipad-login ipad-thuis; do
  [ -s "$OUT/$n.png" ] || { echo "FOUT: $n.png ontbreekt"; exit 1; }
done
xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
echo "Klaar: $(ls "$OUT" | wc -l | tr -d ' ') afbeeldingen in $OUT"
