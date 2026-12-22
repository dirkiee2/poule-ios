# Gedeeld door simulator-screens.sh en appstore-screens.sh (met `source`). Verwacht DEVICE, BUNDLE en HIER (map scripts).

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
      if ! python3 "$HIER/leeg.py" "$bestand"; then return 0; fi
      echo "Leeg scherm, nog even wachten ($ronde.$poging)"
      sleep 5
    done
  done
  return 1
}
