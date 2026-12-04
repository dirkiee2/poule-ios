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

## Opbouw van de app
| Pad | Wat |
|---|---|
| `State/PouleData.swift` | Alle gegevens uit Firestore (zoals `subscribe` in de webapp) en het opslaan van voorspellingen. |
| `State/Klassement.swift` | Stand, rondewinnaars, rondes die bezig zijn (punten uit `punten.mjs`). |
| `State/ThuisGegevens.swift`, `CompetitieGegevens.swift`, `DeelnemerGegevens.swift`, `VerslagGegevens.swift`, `StatistiekGegevens.swift` | Rekenwerk per scherm (namen van de webapp-functies staan erbij). |
| `State/Proefdata.swift` | Verzonnen gegevens voor `-pouleProef YES` (tests en schermafbeeldingen). |
| `Views/AppShell.swift` | Tabbalk, `Navigatie` (tabblad, vensters van deelnemer/verslag/club). Rechtsboven jouw letter/foto met tandwieltje (`EigenKnop`) naar Instellingen. |
| `Views/Stijl.swift` | Vormgeving zoals de webapp ("rustig en strak"): `pouleAchtergrond()` (achtergrond met gloed in de accentkleur, `applyLook`), `kaartStijl()` (dekkende kaart, dunne rand, zachte schaduw), kleuren `Color.kaart`/`lijn`/`vlak`/`pouleZacht`, `LiveLabel`, `WvddTag`, `ClubNaam` en `ClubLogo`. Clublogo's staan **niet** in deze (openbare) repository: `ClubLogos` haalt ze bij gebruik op van de webapp zelf (`https://<projectID>.web.app/logos/<slug>.png`, projectID uit GoogleService-Info), verkleint ze tot 120 px en bewaart ze in Caches; zonder logo een rondje met beginletters (`initials`). Glas blijft alleen voor balken en knoppen erboven. Tests `StijlTests`. |
| `Views/ThuisScherm.swift`, `RondeScherm.swift`, `StandScherm.swift` (+ `StatistiekScherm.swift`), `CompetitieScherm.swift` | De vier tabbladen. Thuis: eigen kop "Seizoen 2026/27" (`seizoenJaren`) + "Tweede Divisie **Poule**". Ronde: rondekiezer met pijltjes, aftelling en "x van 8 klaar" in één kaart bovenaan (`RondeKop`, zoals `roundNav`/`deadline` in de webapp); gespeelde wedstrijden ingeklapt met "Alles uitklappen". Competitie: knop "Live stand" over de hele breedte. Weetjes: eerst de weetjes, dan groep/wedstrijden, extra weetjes, geluk en club. |
| `Views/DeelnemerVenster.swift`, `VerslagVenster.swift`, `ClubVenster.swift` | Vensters (systeemvellen). Kop links met letter/logo en losse cijfertegels (`Tegel`). Clubvenster heeft Overzicht (vorm, laatste uitslagen, komende wedstrijden, topscorers, nieuws) / Uitslagen / Programma / Selectie, zoals `clubModal`. |
| `Views/SpelerVenster.swift`, `State/SpelerGegevens.swift` | Venster van een voetballer (`squadPlayerModal`): minuten, goals, assists, kaarten per wedstrijd uit de opstellingen en verslagen (`spelerSeizoen`). |
| Vensters openen | Tik op een club/voetballer/deelnemer via `@Environment(\.vensters)` (`ClubKnop`, `VensterKnop`). Elk venster zet `.vensterLaag()` binnen zijn NavigationStack, zodat een nieuw venster erbovenop opent; lees `vensters` dus in een subview, niet in het venster-struct zelf. Wedstrijdverslag: tabbladen Verslag/Opstelling (veld, `VeldKaart`)/Statistieken (`season/stats-rXX`, `wedstrijdStats`). |
| `State/ReactieGegevens.swift`, `Views/ReactieVenster.swift` | Reacties bij begonnen wedstrijden (`reacties/08_<naam>`: emoji's `e`, opmerkingen `c`), balk onder `WedstrijdKaart`. `-pouleReacties 08-1` opent het venster. |
| `State/VergelijkGegevens.swift`, `Views/VergelijkVenster.swift` | Twee spelers vergelijken (`vH2H`), knop onderaan Ronde en "Vergelijk met mij" in het deelnemersvenster. `-pouleVergelijk 8`. |
| `State/VerloopGegevens.swift`, `Views/VerloopKaart.swift` | Verloop van de ronde (`roundTimeline`/`tlCard`), in Ronde en op Thuis zolang een ronde bezig is. X-as = momenten (geen klok), zodat een nacht geen gat geeft. |
| `State/NieuwsGegevens.swift`, `Views/NieuwsScherm.swift` | Nieuws (`season/nieuws`): kaart op Thuis, venster met alle berichten, nieuws in het clubvenster. Alleen kop, samenvatting, bron en link. |
| `State/PrijzenGegevens.swift`, `Views/PrijzenScherm.swift` | Seizoensprijzen (`season/prijzen-half`/`-eind`): kaart op Thuis en in Statistieken, venster per soort; melding `pz=half` opent het venster. |
| `State/GelukGegevens.swift`, `Views/GelukKaart.swift` | Luck-index in Weetjes (`luckStats`/`luckCard`/`luckModal`): gelukstreffers uit de wedstrijdverslagen, punten via `PouleKern` (`base`). `-pouleGeluk "Speler 1"` opent het venster. |
| `State/FotoGegevens.swift`, `Letter`/`FotoVenster` in `Views/StandScherm.swift` | Profielfoto's (`fotoOf`/`fotoGroot`/`pickFoto`): klein 240×240 in `profiles/<naam>.foto` (≤ 18.000 tekens), groot 720×720 in `fotos/<naam>` {f, k = `fotoSleutel`}. Kiezen en weghalen in Instellingen (`FotoSectie`). |
| `State/BeheerGegevens.swift`, `Views/BeheerScherm.swift` | Beheer → Uitslagen (`beheerUitslagen`/`saveAdmin`/`syncPredKickoffs`), via Instellingen. Beheerder = mag `beheer/claude` lezen (geen e-mailadres in de app). Bewaart onbekende velden van een wedstrijd (`ruweWedstrijden`). `-pouleBeheer 8`. |
| `State/BeheerMeldingGegevens.swift`, `BeheerMeldingen`/`ControleSectie` in `Views/BeheerScherm.swift` | Herinnering en testmelding via `hulpUrl/melding` (inlogbewijs van Firebase), controle met VI.nl (`season/controle`: Overnemen / Klopt zo). |
| `State/Weergave.swift` | Thema (automatisch/licht/donker) en accentkleur (`ACCENTS` van de webapp) uit `profiles/<naam>.theme`/`.accent`, ook op het toestel bewaard. Gebruik `Color.poule` in plaats van `Color.accentColor`. |
| `State/SeizoenGegevens.swift`, `Views/SeizoenVerhaal.swift` | "Jouw seizoen" (`wrAvail`/`wrData`/`wrTitel`/`wrSlides`): schermvullende verhalen (8 s, tikken, vasthouden = pauze), kaart op Thuis onder het belangrijkste blok, knop in het deelnemersvenster, delen als plaatje. `-pouleSeizoen half`. |
| `State/WatAlsGegevens.swift`, `Views/WatAlsKaart.swift` | "Als het seizoen nu stopt" onder het klassement (`watAls`/`watAlsCard`): vaste stand + extra punten met de competitiestand en topscorer(s) van nu; weg zodra `season/final` een eindstand heeft. |
| `Views/PuntenUitleg.swift` | Uitleg van de puntenbolletjes bovenaan Ronde (`legendTop`, eerste 14 dagen open) en het venster Puntentelling (`rulesBlock`). |
| `State/InzichtGegevens.swift`, `Views/InzichtScherm.swift` | Beheer → Inzicht (`betrokkenheid`, `feitenCard`, `kostenCard`) en Claude en de teksten (`claudeCard`, `beheer/claude`). Ook "laatst actief": de app schrijft hooguit eens per uur `gezien/<naam>` met toestel `iPhone-app` (`markSeen`). `-pouleBeheerPlek inzicht|claude`. |
| `State/GezondheidGegevens.swift`, `State/VraagGegevens.swift` | Gezondheid van de automatische taken bovenaan Inzicht (`season/auto`, `live-cf`, `start-cf`, zoals `gezondheidCard`) en Vraag het de poule (`vraagData`/`askPoule`: csv + JSON naar `hulpUrl/vraag`, eerdere vragen alleen op het toestel). `-pouleBeheerPlek vraag`. |
| `State/BeheerExtraGegevens.swift`, `Views/BeheerExtraScherm.swift` | Beheer → Extra voorspellingen van iedereen aanpassen en de werkelijke eindstand/topscorer invullen (`saveExtra` → `extras/<naam>` of `season/final`), en Selecties bewerken (`saveSquad` → `squads/<slug>`). `-pouleBeheerPlek extra|selecties`. |
| `State/RondePlaatjeGegevens.swift`, `Views/RondePlaatje.swift` | Rondeoverzicht delen (`recapData`/`recapCanvas`): SwiftUI-plaatje van 360 pt (×3) met ImageRenderer en ShareLink, knop onder de rondepunten. `-pouleRondePlaatje 8`. |
| `State/TussenstandGegevens.swift`, `Views/TussenstandVenster.swift` | Tussenstand zelf invullen als `season/app.manualLive` aanstaat (`canLive`/`saveLive` → `live/rXX`), en de schakelaar daarvoor in Beheer. |
| `State/SpelersBeheerGegevens.swift`, `Views/SpelersBeheerScherm.swift` | Beheer → Spelers en accounts (`beheerSpelers`/`lastSaved`/`unclaim`: koppeling losmaken = `players/<naam>` + `users/<uid>` weg) en Topscorers plakken (`parseTops`/`saveTops` → `season/topscorers`). `-pouleBeheerPlek spelers`. |
| `Gedeeld/` (app én widgets), `PouleWidgets/`, `State/Buitenkant.swift` | Widgets en Live Activity. De app rekent alles uit (`widgetMoment`, `rondeLiveStaat`, `speeldag`) en zet een momentopname in de **gedeelde sleutelhanger** (`GedeeldeOpslag`, groep `<Team ID>.nl.tweededivisiepoule.gedeeld`, eerste in `keychain-access-groups` van beide; geen App Group nodig). Widgets: Volgende ronde, Jouw stand, Wedstrijd van de Dag (haalt tijdens een wedstrijd zelf `season/live-fs` op via REST met het verversbewijs in `WidgetToegang`, `LiveOphalen`). Live Activity `RondeLiveAttributes` (vergrendelscherm + Dynamic Island): start op een speeldag als de app open is, of door poule-hulp (push-to-start); sleutels in `liveact/<FCM-token>`; poule-hulp (`cloudflare/liveact.mjs` in poule-app) stuurt dezelfde `ContentState` (korte sleutels, pas ze samen aan). Schakelaar in Instellingen (`pouleLiveActivity`). Widgets openen `poule://ronde|stand|thuis`. `-pouleWidgets YES` toont alle widgets in de app (schermafbeelding 5b/5c). `native-testflight.yml` ondertekent de extensie apart (Team ID ingevuld in de entitlements). |
| `State/Meldingen.swift`, `Views/MeldingenSectie.swift`, `Poule.entitlements` | Pushmeldingen: toestemming, token in `pushapp/<token>` (webapp-repo stuurt via FCM), schakelaars `profiles.notif`, link uit de melding (`url`, bijv. `./?tab=thuis&tb=9`) → `LinkVerzoek` → `Navigatie.voerUit`. Knoppen bij herinneringen (categorie `invullen`: Invullen, Herinner me over 1 uur = lokale melding), tijdgevoelig recht (`time-sensitive`). `scripts/push-capability.mjs` zet bij Apple Push Notifications aan (in `native-testflight.yml`); het archief krijgt de rechten via ad-hoc ondertekening van het programma. |

Opstartparameters voor de schermafbeeldingen (`scripts/simulator-screens.sh`): `-pouleProef YES`,
`-pouleTab`, `-pouleRonde`, `-pouleStand officieel`, `-pouleStandDeel statistieken|weetjes`,
`-pouleCompetitie topscorers|extra`, `-pouleDeelnemer "Speler 2"`, `-pouleVerslag 08-1`, `-pouleClub "<club>"`,
`-pouleInstellingen YES`, `-pouleScherm login|koppelen`.

Swift-compiler bij GitHub: houd uitdrukkingen klein (geen geneste `?:` in tekst, geen gemengde
getallen in één som, geen gemengde woordenboeken zonder type), anders "unable to type-check".
