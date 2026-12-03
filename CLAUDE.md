# Tweede Divisie Poule — iPhone-app: uitleg voor Claude

iPhone-app (SwiftUI) naast de webapp van de poule. Dirk is de eigenaar. Hij is geen programmeur:
**praat Nederlands met hem, leg dingen simpel uit en houd technische details kort.**

Het plan staat in de privé-repository `dirkiee2/poule-app`: `docs/superpowers/plans/2026-12-03-iphone-app.md`.
Daar staan ook de webapp, de database-regels (`firestore.rules`), de meldingentaak en de uitleg over de
database (`CLAUDE.md`). Werk je aan deze app, vraag dan om allebei de repositories.

## Spelregels (altijd)
- Deze repository is **openbaar**. Zet er **nooit** persoonlijke gegevens in: geen namen, e-mailadressen,
  voorspellingen of foto's van deelnemers, en geen echte back-ups. Testgegevens zijn verzonnen
  ("Speler 1" t/m "Speler 8").
- **Geen geheimen** in de code of in commits. Sleutels staan alleen in GitHub → Settings → Secrets.
  Het Firebase-bestand `GoogleService-Info.plist` en de spelersnamen worden bij het bouwen ingevoegd
  vanuit GitHub, en staan in `.gitignore`.
- Vormgeving volgens de liquid-glass-skill: glas alleen voor bediening die boven de inhoud zweeft
  (tabbalk, bovenbalk, zwevende balken, vensters), nooit voor kaarten. `tools/liquid-glass/check_glass.py`
  moet schoon blijven (`--target 26.0 --strict`).
- Minimaal iOS 26. Wat alleen in iOS 27 bestaat, altijd achter `if #available(iOS 27.0, *)`.
- Alle teksten in de app in gewoon Nederlands.
- De puntentelling komt uit `scripts/punten.mjs` van `poule-app` (letterlijke kopie, uitgevoerd met
  JavaScriptCore). Nooit zelf in Swift overtypen.
- Uploaden naar TestFlight alleen als Dirk erom vraagt.

## Bouwen en testen
Er is hier geen Mac. Alles bouwt bij GitHub:
- `ios.yml` bij elke push: Liquid Glass-controle, tests in de simulator, schermafbeeldingen
  (artefact *Schermafbeeldingen*, bekijk ze na elke wijziging aan de schermen).
- `native-testflight.yml` met de hand: naar TestFlight.
Lokaal kan alleen de Liquid Glass-controle draaien:
`python3 tools/liquid-glass/check_glass.py apple --target 26.0 --strict`.
