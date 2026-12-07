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
  `scripts/instellen.py` zet ook `webadres` (`https://<PROJECT_ID>.web.app`) en `codeHash` (sha256 van de uitnodigingscode uit het optionele geheim `POULE_CODE`, in kleine letters, zonder spaties aan de kanten) in `PouleInstellingen.json`; de code zelf staat nooit in de app. In Swift: `Instellingen.webadres`, `.link(.privacy|.voorwaarden|.contact)`, `.codeHash` (opstartparameter `pouleCodeHash` gaat voor, voor tests) en `.hash(_:)`.
- **Privacy-manifest**: `apple/Poule/PrivacyInfo.xcprivacy` (geen tracking; UserDefaults met reden `CA92.1`; verzamelde gegevens precies gelijk aan de App Privacy-antwoorden in App Store Connect, bijlage B van het plan) en `apple/PouleWidgets/PrivacyInfo.xcprivacy` (leeg: de widgets gebruiken geen UserDefaults). `ios.yml` controleert ze met `plutil -lint` en kijkt of ze in de app en in de widget-extensie zitten. Verandert er iets aan wat de app verzamelt, pas dan ook de manifesten en App Privacy aan.
- Versie: `MARKETING_VERSION` 1.0 in `apple/project.yml`.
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
| `Views/AppShell.swift` | Tabbalk (vier hoofdtabbladen met badge op Ronde voor open wedstrijden + los iOS 26-zoektabblad `role: .search`), zwevende live-onderbalk (`LiveBalkModifier` via `.tabViewBottomAccessory(isEnabled:)` achter `#available(iOS 26.1, *)`) en `Navigatie` (tabblad, rondeverzoek, vensters van deelnemer/verslag/club). Rechtsboven jouw letter/foto met tandwieltje (`EigenKnop`) naar Instellingen. |
| `Views/Stijl.swift` | Vormgeving in **Apple-stijl** (december 2026: de app leidt, niet meer een kopie van de webapp): `pouleAchtergrond()` = gegroepeerde systeemachtergrond (zoals Instellingen), `KaartHoek` (`buiten = 26`, `binnen = 14`, `klein = 10`, `.continuous`), `kaartStijl()` = effen kaart (`secondarySystemGroupedBackground`, hoek `KaartHoek.buiten`, geen rand of schaduw), `Color.vlak` (= `tertiarySystemFill`) voor vakjes/chips **binnen** een kaart (nooit `Color.kaart` op een kaart), `RijKnopStijl` voor subtiele lijst-drukfeedback op klikbare rijen/vakken. Knoppen: systeemstijlen (`.bordered`/`.borderedProminent` met `.capsule`), aan/uit-keuzes als `Toggle(...).toggleStyle(.button)`; geen zelfgetekende knopjes. Kopjes (`Bovenkop`) als gewone zin, geen hoofdletters. Verder `LiveStipje` (pulserend rood stipje met respect voor Minder beweging), `LiveLabel`, `WvddTag`, `ClubNaam`, `ClubLogo`, `PouleStapel`/`LosVenster`, `scrollTitel`. Clublogo's staan **niet** in deze (openbare) repository: `ClubLogos` haalt ze bij gebruik op van de webapp zelf (`https://<projectID>.web.app/logos/<slug>.png`), verkleint ze tot 120 px en bewaart ze in Caches; zonder logo een rondje met beginletters. Glas alleen voor balken en knoppen erboven. Tests `StijlTests`. |
| `Views/ThuisScherm.swift`, `RondeScherm.swift`, `StandScherm.swift` (+ `StatistiekScherm.swift`), `CompetitieScherm.swift` | De vier hoofdtabbladen, elk met een grote systeemtitel. Thuis: titel = groet + naam, ondertitel "Tweede Divisie Poule · 2026/27" (`navigationSubtitle`); kaart Volgende ronde met ronde meter (`Gauge`, `.accessoryCircularCapacity`) voor je eigen voortgang. Ronde: grote kop "Ronde 9 ⌄" is zelf een keuzemenu (`RondeTitel`, titel klein in de balk na scrollen via `scrollTitel`), vorige/volgende ronde als glazen pijltjes linksboven in de balk; opslagbalk (`OpslagBalk`) klapt na 3 s in tot een glazen rondje rechtsonder (`glassEffectID`, blijft open bij een fout), tik = weer uitklappen; aftelling en "x van 8 klaar" + info-knop (uitleg punten) in één kaart bovenaan (`RondeKop`); invulvakjes effen (`Color.vlak`) met accentrand alleen op het actieve vakje en een tikje (`sensoryFeedback`) per cijfer; trilling bij opgeslagen/fout. **Geen draaiwieltje** voor de score (Dirk vindt dat omslachtig). Stand: lang indrukken op een rij = Bekijk / Vergelijk met mij (`contextMenu`). Competitie: knop "Live" klein naast Totaal/Thuis/Uit; vorm van de laatste 5 wedstrijden als bolletjes onder de clubnaam (`VormBolletjes`). |
| `Views/ZoekScherm.swift`, `State/ZoekGegevens.swift` | Los iOS 26-zoektabblad (`Tab(..., role: .search)`): bij leeg zoekveld snelle tik-chips, deelnemers en top 5 topscorers; bij typen directe treffers op deelnemers (naam + bijnaam), clubs, voetballers en wedstrijden (ook via `"ronde X"` of rondenummer). |
| `Views/DeelnemerVenster.swift`, `VerslagVenster.swift`, `ClubVenster.swift` | Deelnemer en club zijn **pagina's** (geen eigen NavigationStack, geen Sluiten-knop; `scrollTitel` zet de naam pas in de balk na wegscrollen van de grote kop). Verdeling van de voorspellingen als ringgrafiek (Swift Charts, `SectorMark`). Wedstrijdverslag blijft een venster (systeemvel). Clubpagina: Overzicht / Uitslagen / Programma / Selectie, zoals `clubModal`. |
| `Views/SpelerVenster.swift`, `State/SpelerGegevens.swift` | Venster van een voetballer (`squadPlayerModal`): minuten, goals, assists, kaarten per wedstrijd uit de opstellingen en verslagen (`spelerSeizoen`). |
| Pagina's openen | Tik op een club/voetballer/deelnemer via `@Environment(\.vensters)` (`ClubKnop`, `VensterKnop`, `vensters.deelnemer?(p)`). Elk tabblad en elk venster gebruikt `PouleStapel { … }` in plaats van `NavigationStack`: die heeft een `NavigationPath` en zet club/speler/deelnemer als pagina erop (`Bestemming`), zodat "terug" bij het vorige scherm uitkomt. Vanuit een melding of opstartparameter opent het als los venster met Sluiten (`LosVenster`, in `AppShell`). Lees `vensters` in een subview binnen de stapel. Wedstrijdverslag: tabbladen Verslag/Opstelling (veld, `VeldKaart`)/Statistieken. |
| `State/ReactieGegevens.swift`, `Views/ReactieVenster.swift` | Reacties bij begonnen wedstrijden (`reacties/08_<naam>`: emoji's `e`, opmerkingen `c`), balk onder `WedstrijdKaart`. `-pouleReacties 08-1` opent het venster. |
| `State/VergelijkGegevens.swift`, `Views/VergelijkVenster.swift` | Twee spelers vergelijken (`vH2H`), knop onderaan Ronde en "Vergelijk met mij" in het deelnemersvenster. `-pouleVergelijk 8`. |
| `State/VerloopGegevens.swift`, `Views/VerloopKaart.swift` | Verloop van de ronde (`roundTimeline`/`tlCard`), in Ronde en op Thuis zolang een ronde bezig is. X-as = momenten (geen klok), zodat een nacht geen gat geeft. |
| `State/NieuwsGegevens.swift`, `Views/NieuwsScherm.swift` | Nieuws (`season/nieuws`): kaart op Thuis, venster met alle berichten, nieuws in het clubvenster; clublogo's per bericht (`NieuwsLogos`, hooguit twee); bericht opent met een zoom-overgang. Alleen kop, samenvatting, bron en link. |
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
| `Gedeeld/` (app én widgets), `PouleWidgets/`, `State/Buitenkant.swift` | Widgets en Live Activity. De app rekent alles uit (`widgetMoment`, `rondeLiveStaat`, `speeldag`) en zet een momentopname in de **gedeelde sleutelhanger** (`GedeeldeOpslag`, groep `<Team ID>.nl.tweededivisiepoule.gedeeld`, eerste in `keychain-access-groups` van beide; geen App Group nodig). Widgets: Volgende ronde, Jouw stand, Wedstrijd van de Dag (haalt tijdens een wedstrijd zelf `season/live-fs` op via REST met het verversbewijs in `WidgetToegang`, `LiveOphalen`). Live Activity `RondeLiveAttributes` (vergrendelscherm met donkere tint voor hoog contrast + Dynamic Island): start op een speeldag als de app open is, of door poule-hulp (push-to-start); sleutels in `liveact/<FCM-token>`; poule-hulp (`cloudflare/liveact.mjs` in poule-app) stuurt dezelfde `ContentState` (korte sleutels, pas ze samen aan). Schakelaar in Instellingen (`pouleLiveActivity`). Widgets openen `poule://ronde|stand|thuis`. `-pouleWidgets YES` toont alle widgets in de app (schermafbeelding 5b/5c). `native-testflight.yml` ondertekent de extensie apart (Team ID ingevuld in de entitlements). |
| `Intents/PouleIntents.swift` | Siri & Opdrachten (`AppIntents`): `HoeStaIkIntent` (leest plek en punten voor uit `GedeeldeOpslag`, via `PouleSiriTekst`), `OpenRondeIntent` (opent Ronde) en `PouleShortcuts` (`AppShortcutsProvider`). |
| `State/Meldingen.swift`, `Views/MeldingenSectie.swift`, `PouleApp.swift`, `Poule.entitlements` | Pushmeldingen en weblinks: toestemming, token in `pushapp/<token>` (webapp-repo stuurt via FCM), schakelaars `profiles.notif`, link uit melding, widget (`poule://…`) of weblink (`LinkVerzoek.vanURL`, Universal Links via `NSUserActivityTypeBrowsingWeb` op bekende parameters `tab`/`r`/`tb`/`vb`/`pz`) → `LinkVerzoek` → `Navigatie.voerUit`. Knoppen bij herinneringen (categorie `invullen`: Invullen, Herinner me over 1 uur = lokale melding), tijdgevoelig recht (`time-sensitive`). `scripts/push-capability.mjs` zet bij Apple Push Notifications aan (in `native-testflight.yml`); het archief krijgt de rechten via ad-hoc ondertekening van het programma. |

**Proef via de knop** ("Probeer de app" op het inlogscherm, voor de keurder van Apple): `Sessie.startProef()`/`stopProef()`, `Proef.viaKnop`/`zetKnop` (`poule.proefKnop`, wordt bij een nieuwe start weer uitgezet), `Proef.aan` = opstartparameter of knop (`Proef.opstart` = alleen de parameter, zonder balk). `ProefBalk` (`Views/ProefBalk.swift`, effen, geen glas) staat bovenaan `AppShell` als `Proef.viaKnop`; Stoppen gaat terug naar de echte inlogstand. Tijdens de proef negeert `accountVeranderd` het Firebase-account. Test `PouleUITests/KeurderTests.swift` (`testProberenVanafInloggen`).

Opstartparameters voor de schermafbeeldingen (`scripts/simulator-screens.sh`): `-pouleProef YES`,
`-pouleTab`, `-pouleRonde`, `-pouleStand officieel`, `-pouleStandDeel statistieken|weetjes`,
`-pouleCompetitie topscorers|extra`, `-pouleDeelnemer "Speler 2"`, `-pouleVerslag 08-1`, `-pouleClub "<club>"`,
`-pouleInstellingen YES`, `-pouleScherm login|koppelen`.

Swift-compiler bij GitHub: houd uitdrukkingen klein (geen geneste `?:` in tekst, geen gemengde
getallen in één som, geen gemengde woordenboeken zonder type), anders "unable to type-check".

Video's in het wedstrijdverslag (`VideoKaart` in `VerslagVenster.swift`): groot voorbeeldplaatje (`thumb` uit `season/video-rXX`, `width=720`) met glazen afspeelknop en duur, overige video's als kleine rijen; afspelen in de app (`VideoSpeler`, SwiftUI `WebView` van `eyecons.com/videos/<slug>/embed`, zoom-overgang). Proefdata heeft nepvideo's zonder plaatje (donkere reserve).

**Jouw ronde** (generatieve UI, `State/JouwRondeGegevens.swift`, `Views/JouwRonde.swift`): na een complete ronde stelt Claude in poule-app (`scripts/jouwronde.mjs`) per deelnemer een kop + blokken samen → `season/jouwronde-rXX` {`spelers` {echte naam: {`kop`, `blokken`}}}. De app tekent elk blok zelf (`JouwBlokWeergave`): `tekst`, `citaat` (toon = kleur), `cijfer`, `wedstrijd` (uitslag, jouw voorspelling, puntenbolletje), `stand` (plek + stijging), `verloop` (Swift Charts, plek per ronde), `duel` (rondepunten naast een andere deelnemer). Onbekende soort = overslaan. Nieuwe bouwsteen: in beide lijsten toevoegen. Op Thuis direct na Vorige ronde en onderaan Ronde; blokken komen na elkaar binnen (veer, uit bij Minder beweging). Proefdata: nepkaarten voor ronde 8; schermafbeelding `-pouleThuisBoven jouwronde`.

**Terugblik als rijk artikel** (`TerugblikBlok` in `State/ThuisGegevens.swift`, `Views/TerugblikBlok.swift`): `season/terugblik-rXX.blokken` = [{`na` (na welke alinea van de inleiding), `soort`, …}], gekozen door Claude in `scripts/terugblik.mjs` (`BLOKKEN`); de cijfers vult de taak in. Soorten: `wedstrijd` (uitslag + `exact` = wie hem exact had), `stand` (`rijen` competitie rond `club`, `was` = vorige plek), `klassement` (`rijen` poule met `ronde` = rondepunten), `verloop` (`VerloopKaart`), `cijfer` (`getal`, `label`). Onbekende soort = overslaan; een nieuwe bouwsteen ook in `tbBlok` (webapp) en de taak. `TekstScherm` zet ze na de juiste alinea. Schermafbeelding `-pouleTerugblik 8` (`-pouleTerugblikBlok 2` scrolt naar dat blok).

**Vraag het de poule als blokken** (`VraagBlok` in `State/VraagGegevens.swift`, `Views/VraagBlok.swift`, alleen beheerder): de app stuurt `vorm: "blokken"` mee; poule-hulp (`cloudflare/antwoord.mjs` in poule-app) geeft `blokken` [{`soort` `tekst`/`getal`/`tabel`/`staaf`/`lijn`, …}] plus `antwoord` als gewone tekst. Staaf en lijn met Swift Charts, tabel met `Grid`; namen die bij een deelnemer horen krijgen letter en kleur. Onbekende soort = overslaan. Oude antwoorden zonder blokken tonen de tekst. Schermafbeelding `-pouleVraagProef YES` (proefantwoord).

## Crashes voorkomen en vinden (december 2026)
- **Kleuren die met licht/donker meegaan** altijd via `UIColor.lichtDonker(_:_:)` (in `Gedeeld/PouleGedeeld.swift`), nooit
  `UIColor { … }` in een `@MainActor`-type: iOS vraagt zo'n kleur bij animaties buiten de hoofddraad op en dan crasht de app
  (`dispatch_assert_queue`). Test `KleurDraadTests`.
- **Rondgang** (`PouleUITests/RondgangTests.swift`, stap "Rondgang" in `ios.yml`): tikt in de simulator door alle tabbladen
  (eerst "Vergelijk met mij"); alleen een crash laat de bouw mislukken; crasht de app, dan staan de tik en het crashrapport (`scripts/crashtekst.mjs`) in de uitvoer.
- **Crashmelder** (`State/Foutmelder.swift`): laatste 20 stappen, vlag "op de voorgrond" → na een crash de melding
  "Sorry, de app liep vast" en een melding via poule-hulp `POST /fout` naar `beheer/fouten`; crashrapporten van Apple via
  MetricKit. Lijst in Beheer → Inzicht (`FoutenSectie`). `-pouleSorry YES` toont de melding (schermafbeelding 5h).
- `scripts/crashes.mjs` / `crashes.yml`: crashrapporten die testers via TestFlight deelden (alleen technisch deel; repository is openbaar).
