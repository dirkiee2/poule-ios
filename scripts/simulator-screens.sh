#!/usr/bin/env bash
# Installeert de app in een iPhone-simulator en maakt schermafbeeldingen in licht en donker.
# De app draait daarbij in proefmodus (-pouleProef YES): verzonnen gegevens, geen database.
# Gebruik: scripts/simulator-screens.sh <pad/naar/Poule.app> <uitvoermap> [deel/aantal]
# Met "1/2" en "2/2" maken twee Macs elk de helft van de afbeeldingen.
set -euo pipefail
APP="$1"
OUT="$2"
DEEL="${3:-1/1}"
NR=0
mkdir -p "$OUT"
BUNDLE=nl.tweededivisiepoule.app
HIER="$(cd "$(dirname "$0")" && pwd)"
LEEG=""
source "$HIER/foto.sh"

DEVICE_INFO=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = [(rt, d) for rt, ds in json.load(sys.stdin)["devices"].items() if "iOS" in rt for d in ds]
pick = [(rt, d) for rt, d in devs if d["name"].startswith("iPhone") and "Plus" not in d["name"] and "Max" not in d["name"] and "SE" not in d["name"] and "Duo" not in d["name"]]
rt, d = (pick or devs)[-1]
print(d["udid"] + "|" + d["name"] + "|" + rt)
')
IFS="|" read -r DEVICE DEVICE_NAME RUNTIME <<< "$DEVICE_INFO"
echo "Simulator: $DEVICE_NAME ($DEVICE) · $RUNTIME"

{
  echo "Toestel: $DEVICE_NAME ($DEVICE)"
  echo "Runtime: $RUNTIME"
  xcodebuild -version 2>/dev/null || true
} > "$OUT/build-info.txt"

xcrun simctl boot "$DEVICE" || true
xcrun simctl bootstatus "$DEVICE" -b
klok24
xcrun simctl install "$DEVICE" "$APP"

# shot <naam> <light|dark> <tabblad> [extra opstartparameters...]
shot() {
  local name="$1" mode="$2" tab="$3"; shift 3
  NR=$((NR + 1))
  if [ $(((NR - 1) % ${DEEL#*/} + 1)) -ne "${DEEL%/*}" ]; then return 0; fi
  xcrun simctl ui "$DEVICE" appearance "$mode" || true
  foto "$OUT/$name.png" -pouleTab "$tab" "$@" || LEEG="$LEEG $name"
  echo "Schermafbeelding: $name ($mode)"
}

shot 1-thuis light thuis
shot 1g-proefbalk dark thuis -poule.proefKnop YES
shot 2-ronde light ronde
shot 2b-ronde-gespeeld light ronde -pouleRonde 8
shot 2c-ronde-volgende light ronde -pouleRonde 10
shot 2j-opgeslagen light ronde -pouleRonde 10 -pouleOpslag vinkjes -pouleRondeSchuif 10-4
shot 2k-opgeslagen-donker dark ronde -pouleRonde 10 -pouleOpslag vinkjes -pouleRondeSchuif 10-4
shot 2l-opslaan-mislukt light ronde -pouleRonde 10 -pouleOpslag fout
shot 2m-geen-internet dark ronde -pouleRonde 10 -pouleOpslag offline
shot 3-stand light stand
shot 3b-stand-officieel light stand -pouleStand officieel
shot 3d-statistieken light stand -pouleStandDeel statistieken
shot 3e-weetjes light stand -pouleStandDeel weetjes
shot 4-competitie light competitie
shot 4d-club light competitie -pouleClub "FC Duinrand"
shot 4b-topscorers light competitie -pouleCompetitie topscorers
shot 4c-extra light competitie -pouleCompetitie extra
shot 3c-deelnemer light stand -pouleDeelnemer "Speler 2"
shot 2d-verslag light ronde -pouleRonde 8 -pouleVerslag 08-1
shot 2h-opstelling light ronde -pouleRonde 8 -pouleVerslag 08-1 -pouleVerslagTab opstelling
shot 2i-wedstrijdstats light ronde -pouleRonde 8 -pouleVerslag 08-1 -pouleVerslagTab statistieken
shot 4e-speler light competitie -pouleCompetitie topscorers -pouleSpeler auto
shot 4f-zoeken light zoeken
shot 4g-zoeken-donker dark zoeken
shot 2f-reacties light ronde -pouleRonde 8 -pouleReacties 08-1
shot 2g-vergelijk light ronde -pouleVergelijk 8
shot 3f-geluk light stand -pouleStandDeel weetjes -pouleGeluk "Speler 1"
shot 5-beheer light thuis -pouleInstellingen YES -pouleBeheer 8
shot 5b-beheer-controle light thuis -pouleInstellingen YES -pouleBeheer 9
shot 5c-inzicht light thuis -pouleInstellingen YES -pouleBeheerPlek inzicht
shot 5i-gemeld light thuis -pouleInstellingen YES -pouleBeheerPlek gemeld
shot 5k-fouten light thuis -pouleInstellingen YES -pouleBeheerPlek fouten
shot 5d-claude light thuis -pouleInstellingen YES -pouleBeheerPlek claude
shot 5e-vraag light thuis -pouleInstellingen YES -pouleBeheerPlek vraag
shot 5g-vraag-blokken light thuis -pouleInstellingen YES -pouleBeheerPlek vraag -pouleVraagProef YES
shot 5h-sorry light thuis -pouleSorry YES
shot 5f-extra light thuis -pouleInstellingen YES -pouleBeheerPlek extra
shot 5j-beheer-voorspellingen light thuis -pouleInstellingen YES -pouleBeheerPlek voorspellingen
shot 8-rondeoverzicht light ronde -pouleRonde 8 -pouleRondePlaatje 8
shot 1b-jouw-ronde light thuis -pouleThuisBoven jouwronde
shot 1c-jouw-ronde-donker dark thuis -pouleThuisBoven jouwronde
shot 1d-terugblik light thuis -pouleTerugblik 8
shot 1e-terugblik-blokken light thuis -pouleTerugblik 8 -pouleTerugblikBlok 2
shot 1f-terugblik-donker dark thuis -pouleTerugblik 8 -pouleTerugblikBlok 3
shot 6-donker-groen dark thuis -pouleThema dark -pouleAccent groen
shot 7-seizoen light thuis -pouleSeizoen half
shot 2e-verslag-live light ronde -pouleVerslag 09-4
shot 5-instellingen light thuis -pouleInstellingen YES
shot 5b-widgets light thuis -pouleWidgets YES
shot 5c-widgets-donker dark thuis -pouleWidgets YES
shot 5d-vergrendelscherm light thuis -pouleWidgets vergrendel
shot 6-thuis-donker dark thuis
shot 7-ronde-donker dark ronde
shot 8-inloggen light thuis -pouleScherm login
shot 9-inloggen-donker dark thuis -pouleScherm login
shot 10-wie-ben-jij light thuis -pouleScherm koppelen
shot 0-toestemming light thuis -pouleScherm toestemming
shot 0b-laadfout light thuis -pouleScherm laadfout
xcrun simctl ui "$DEVICE" appearance light || true
if [ -n "$LEEG" ]; then echo "::warning::Lege schermafbeeldingen:$LEEG"; fi

# Eerst in een variabele: met pipefail geeft "launchctl | grep -q" anders een vals alarm
# (grep stopt bij de eerste treffer, launchctl krijgt dan SIGPIPE).
RUNNING=$(xcrun simctl spawn "$DEVICE" launchctl list 2>/dev/null || true)
if printf '%s\n' "$RUNNING" | grep -q "$BUNDLE"; then
  echo "App draait nog."
else
  echo "LET OP: de app draait niet meer"
  exit 1
fi
