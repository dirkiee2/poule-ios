# Tweede Divisie Poule — iPhone-app

De iPhone-app (SwiftUI, Liquid Glass, iOS 26 en nieuwer) van de Tweede Divisie Poule.
Hij gebruikt dezelfde database als de webapp, zodat je beide door elkaar kunt gebruiken.

Deze repository is openbaar en bevat **geen** persoonlijke gegevens: geen namen, e-mailadressen of
voorspellingen van deelnemers, en geen sleutels. Die staan in de database of als geheim bij GitHub.

## Bouwen (zonder Mac)

- **iOS-app bouwen** (`.github/workflows/ios.yml`): draait vanzelf bij elke wijziging. Controleert de
  Liquid Glass-regels, draait de tests in de simulator en maakt schermafbeeldingen
  (download *Schermafbeeldingen* onderaan de run).
- **Naar TestFlight** (`.github/workflows/native-testflight.yml`): met de hand starten via
  Actions → *Naar TestFlight* → *Run workflow*. Vraagt de geheimen `ASC_KEY_ID`, `ASC_ISSUER_ID`,
  `ASC_KEY_P8` en `APPLE_TEAM_ID`.

Het Xcode-project wordt bij het bouwen gemaakt uit `apple/project.yml` (XcodeGen).

## Opbouw

| Pad | Wat |
|---|---|
| `apple/project.yml` | Projectinstellingen (bundel-ID `nl.tweededivisiepoule.app`, iOS 26) |
| `apple/Poule/` | De app |
| `apple/PouleTests/` | Tests |
| `scripts/simulator-screens.sh` | Schermafbeeldingen in de simulator |
| `tools/liquid-glass/` | Controle op de Liquid Glass-regels (MIT-licentie, zie `LICENSE` daar) |
