# Gedeeld door simulator-screens.sh en appstore-screens.sh (met `source`). Verwacht DEVICE, BUNDLE en HIER (map scripts).

# klok24: Nederlandse tijdnotatie (19:11 in plaats van 7:11) in de statusbalk; die leest dat pas na een herstart
# van het beginscherm.
klok24() {
  xcrun simctl spawn "$DEVICE" defaults write -g AppleLocale -string nl_NL || true
  xcrun simctl spawn "$DEVICE" defaults write -g AppleICUForce24HourTime -bool true || true
  xcrun simctl spawn "$DEVICE" launchctl stop com.apple.SpringBoard || true
  sleep 15
  xcrun simctl bootstatus "$DEVICE" -b || true
}

# foto <bestand> [opstartparameters...]: app opnieuw starten, wachten tot er echt iets op het scherm staat en dan de
# foto bewaren. Een trage simulator gaf soms een leeg scherm; dan kijken we een paar keer opnieuw en starten we
# desnoods de app nog een keer. Geeft 1 terug als het scherm leeg blijft.
foto() {
  local bestand="$1"; shift
  local ronde poging
  for ronde in 1 2; do
    xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
    # de klok in beeld gelijk aan de echte tijd, zodat de groet en de wedstrijden erbij passen
    xcrun simctl status_bar "$DEVICE" override --time "$(TZ=Europe/Amsterdam date +%H:%M)" --batteryState charged \
      --batteryLevel 100 --wifiBars 3 --cellularBars 4 || true
    xcrun simctl launch "$DEVICE" "$BUNDLE" -pouleProef YES "$@"
    sleep 6
    for poging in 1 2 3 4; do
      xcrun simctl io "$DEVICE" screenshot "$bestand"
      if ! python3 "$HIER/leeg.py" "$bestand"; then
        # er staat iets, maar een venster of pagina kan nog open aan het gaan zijn: even wachten en de foto overdoen
        sleep 5
        xcrun simctl io "$DEVICE" screenshot "$bestand"
        return 0
      fi
      echo "Leeg scherm, nog even wachten ($ronde.$poging)"
      sleep 5
    done
  done
  return 1
}
