import XCTest

/// Wat de keurder van de App Store doet: de app proberen zonder account.
final class KeurderTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    private func start(_ extra: [String]) -> XCUIApplication {
        let a = XCUIApplication()
        a.launchArguments = extra
        a.launch()
        return a
    }

    @MainActor
    private func leeft(_ a: XCUIApplication, _ stap: String) -> Bool {
        if a.state == .runningForeground { return true }
        XCTFail("CRASH na: \(stap)")
        return false
    }

    /// Lijsten tekenen alleen wat in beeld is: veeg omhoog tot het element bestaat.
    @MainActor
    private func scrollNaar(_ el: XCUIElement, _ a: XCUIApplication, _ pogingen: Int = 8) -> Bool {
        if el.waitForExistence(timeout: 2) && el.isHittable { return true }
        var n = 0
        while !(el.exists && el.isHittable) && n < pogingen {
            a.swipeUp()
            n += 1
        }
        return el.exists
    }

    /// Kiest "Nee, noem mij niet bij naam" (of met `claudeMag` "Ja, dat is goed") en tikt op Verder.
    @MainActor
    private func rondToestemmingAf(_ a: XCUIApplication, claudeMag: Bool = false) {
        let keuze = a.buttons[claudeMag ? "aiJa" : "aiNee"]
        XCTAssertTrue(scrollNaar(keuze, a), "keuze over Claude ontbreekt")
        keuze.tap()
        let verder = a.buttons["tmVerder"]
        XCTAssertTrue(scrollNaar(verder, a), "knop Verder ontbreekt")
        XCTAssertTrue(verder.isEnabled, "Verder blijft uitgeschakeld")
        verder.tap()
    }

    /// Eerste keer openen: het toestemmingsscherm, Verder pas na een keuze, daarna de app.
    @MainActor
    func testToestemming() {
        let a = start(["-pouleProef", "YES", "-pouleScherm", "toestemming"])
        XCTAssertTrue(a.staticTexts["Voordat je begint"].waitForExistence(timeout: 20), "kop Voordat je begint ontbreekt")
        let verder = a.buttons["tmVerder"]
        XCTAssertTrue(scrollNaar(verder, a), "knop Verder ontbreekt")
        XCTAssertFalse(verder.isEnabled, "Verder moet uit staan zonder keuzes")
        // terug naar boven: de keuzes over Claude staan boven Verder
        for _ in 0..<4 { a.swipeDown() }
        rondToestemmingAf(a)
        guard leeft(a, "Verder op het toestemmingsscherm") else { return }
        XCTAssertTrue(a.tabBars.firstMatch.waitForExistence(timeout: 10), "geen tabbalk na Verder")
    }

    /// Inlogscherm → Probeer de app → toestemming → voorbeeldgegevens met balk → Stoppen → weer het inlogscherm.
    @MainActor
    func testProberenVanafInloggen() {
        let a = start(["-pouleProef", "YES", "-pouleScherm", "login"])
        let probeer = a.buttons["probeer"]
        XCTAssertTrue(probeer.waitForExistence(timeout: 20), "knop Probeer de app ontbreekt")
        probeer.tap()
        guard leeft(a, "Probeer de app") else { return }
        XCTAssertTrue(a.staticTexts["Voordat je begint"].waitForExistence(timeout: 10), "toestemmingsscherm ontbreekt")
        rondToestemmingAf(a)
        XCTAssertTrue(a.staticTexts["Voorbeeldgegevens"].waitForExistence(timeout: 10), "balk Voorbeeldgegevens ontbreekt")
        XCTAssertTrue(a.tabBars.firstMatch.waitForExistence(timeout: 10), "geen tabbalk")
        let stop = a.buttons["Stoppen"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "knop Stoppen ontbreekt")
        stop.tap()
        guard leeft(a, "Stoppen") else { return }
        XCTAssertTrue(a.buttons["probeer"].waitForExistence(timeout: 10), "inlogscherm niet terug")
    }

    /// Ophalen mislukt bij het starten: geen namenlijst, maar opnieuw proberen.
    @MainActor
    func testOpnieuwProberen() {
        let a = start(["-pouleProef", "YES", "-pouleScherm", "laadfout"])
        let knop = a.buttons["probeerOpnieuw"]
        XCTAssertTrue(knop.waitForExistence(timeout: 20), "knop Probeer opnieuw ontbreekt")
        XCTAssertTrue(a.buttons["Uitloggen"].exists, "knop Uitloggen ontbreekt")
        knop.tap()
        guard leeft(a, "Probeer opnieuw") else { return }
        XCTAssertTrue(a.tabBars.firstMatch.waitForExistence(timeout: 10), "geen tabbalk na Probeer opnieuw")
    }

    /// Een cijfer verbeteren: tik op een ingevuld vakje en typ het nieuwe cijfer (niet 1 → 12).
    @MainActor
    func testCijferVerbeteren() {
        let a = start(["-pouleProef", "YES", "-pouleTab", "ronde", "-pouleRonde", "10"])
        let vakjes = a.textFields.matching(NSPredicate(format: "label BEGINSWITH %@", "Doelpunten "))
        XCTAssertTrue(vakjes.firstMatch.waitForExistence(timeout: 20), "geen invulvakjes in ronde 10")
        let eerste = vakjes.element(boundBy: 0), tweede = vakjes.element(boundBy: 1)
        eerste.tap()
        eerste.typeText("1")
        sleep(1)
        tweede.tap()
        sleep(1)
        eerste.tap()
        sleep(1)
        eerste.typeText("2")
        sleep(1)
        guard leeft(a, "cijfer verbeteren") else { return }
        XCTAssertEqual(eerste.value as? String, "2", "het oude cijfer hoort vervangen te worden")
    }

    /// Opslaan mislukt: melding met de knop Opnieuw; lukt het daarna, dan verdwijnt de melding vanzelf.
    @MainActor
    func testOpslaanMislukt() {
        let a = start(["-pouleProef", "YES", "-pouleTab", "ronde", "-pouleRonde", "10", "-pouleOpslag", "fout"])
        let opnieuw = a.buttons["Opnieuw opslaan"]
        XCTAssertTrue(opnieuw.waitForExistence(timeout: 20), "knop Opnieuw ontbreekt")
        opnieuw.tap()
        guard leeft(a, "opnieuw opslaan") else { return }
        XCTAssertTrue(opnieuw.waitForNonExistence(timeout: 10), "de melding hoort te verdwijnen")
    }

    /// Op het inlogscherm staat de knop van Apple (regel 4.8 van de App Store).
    @MainActor
    func testAppleKnopOpInlogscherm() {
        let a = start(["-pouleProef", "YES", "-pouleScherm", "login"])
        XCTAssertTrue(a.buttons["appleLogin"].waitForExistence(timeout: 20), "knop Inloggen met Apple ontbreekt")
    }

    /// Proefmodus → Instellingen → Account verwijderen → bevestigen: terug op het inlogscherm met de melding.
    @MainActor
    func testAccountVerwijderenInProef() {
        let a = start(["-pouleProef", "YES"])
        let instellingen = a.buttons["Instellingen"]
        XCTAssertTrue(instellingen.waitForExistence(timeout: 20), "knop Instellingen ontbreekt")
        instellingen.tap()
        let verwijder = a.buttons["Account verwijderen"]
        XCTAssertTrue(verwijder.waitForExistence(timeout: 10) || scrollNaar(verwijder, a), "knop Account verwijderen ontbreekt")
        verwijder.tap()
        let definitief = a.buttons["Verwijder mijn account"]
        XCTAssertTrue(definitief.waitForExistence(timeout: 10) || scrollNaar(definitief, a), "knop Verwijder mijn account ontbreekt")
        definitief.tap()
        let ja = a.buttons["Ja, verwijder mijn account"]
        XCTAssertTrue(ja.waitForExistence(timeout: 10), "bevestiging ontbreekt")
        ja.tap()
        guard leeft(a, "Account verwijderen") else { return }
        XCTAssertTrue(a.staticTexts["Je account is verwijderd."].waitForExistence(timeout: 10), "melding op het inlogscherm ontbreekt")
        XCTAssertTrue(a.buttons["probeer"].exists, "inlogscherm niet getoond")
    }

    /// Nieuw account: eerst de uitnodigingscode (geen namen), met altijd een uitweg; na de goede code de namen.
    @MainActor
    func testKoppelschermZonderCode() {
        let a = start(["-pouleProef", "YES", "-pouleScherm", "koppelen", "-pouleCodeHash", Self.hashTest])
        let veld = a.textFields["Uitnodigingscode"]
        XCTAssertTrue(veld.waitForExistence(timeout: 20), "veld Uitnodigingscode ontbreekt")
        XCTAssertTrue(a.buttons["probeer"].exists, "knop Probeer de app ontbreekt")
        XCTAssertTrue(a.buttons["Account verwijderen"].exists, "knop Account verwijderen ontbreekt")
        XCTAssertTrue(a.buttons["Uitloggen"].exists, "knop Uitloggen ontbreekt")
        XCTAssertFalse(a.buttons["Speler 2"].exists, "namen staan er al zonder code")
        veld.tap()
        veld.typeText("test")
        a.buttons["Verder"].tap()
        XCTAssertTrue(a.buttons["Speler 2"].waitForExistence(timeout: 10), "namen ontbreken na de goede code")
        XCTAssertTrue(a.buttons["probeer"].exists, "knop Probeer de app ontbreekt bij de namen")
        XCTAssertTrue(a.buttons["Account verwijderen"].exists, "knop Account verwijderen ontbreekt bij de namen")
    }

    /// Het hele pad van de keurder van Apple: inlogscherm → Probeer de app → toestemming (Ja) → tabbalk →
    /// Instellingen (Privacybeleid, Contact, Account verwijderen) → tabblad Ronde met een opmerking (Meer).
    @MainActor
    func testKeurderPad() {
        let a = start(["-pouleProef", "YES", "-pouleScherm", "login", "-pouleWebadres", "https://voorbeeld.web.app",
                       "-pouleRonde", "8", "-pouleReacties", "08-1"])
        XCTAssertTrue(a.buttons["appleLogin"].waitForExistence(timeout: 20), "knop Inloggen met Apple ontbreekt")
        let probeer = a.buttons["probeer"]
        XCTAssertTrue(probeer.exists, "knop Probeer de app ontbreekt")
        probeer.tap()
        guard leeft(a, "Probeer de app") else { return }
        XCTAssertTrue(a.staticTexts["Voordat je begint"].waitForExistence(timeout: 10), "toestemmingsscherm ontbreekt")
        rondToestemmingAf(a, claudeMag: true)
        guard leeft(a, "Verder op het toestemmingsscherm") else { return }
        XCTAssertTrue(a.tabBars.firstMatch.waitForExistence(timeout: 10), "geen tabbalk na Verder")
        let instellingen = a.buttons["Instellingen"]
        XCTAssertTrue(instellingen.waitForExistence(timeout: 10), "knop Instellingen ontbreekt")
        instellingen.tap()
        guard leeft(a, "Instellingen openen") else { return }
        // in volgorde van boven naar beneden: Account staat boven Privacy (een lijst tekent alleen wat in beeld is)
        for naam in ["Account verwijderen", "Privacybeleid", "Contact"] {
            let knop = a.buttons[naam]
            var pogingen = 0
            while !knop.exists && pogingen < 6 {
                a.swipeUp()
                pogingen += 1
            }
            XCTAssertTrue(knop.waitForExistence(timeout: 5), "\(naam) ontbreekt in Instellingen")
            guard leeft(a, naam) else { return }
        }
        let klaar = a.buttons["Klaar"]
        XCTAssertTrue(klaar.waitForExistence(timeout: 5), "knop Klaar in Instellingen ontbreekt")
        klaar.tap()
        guard leeft(a, "Instellingen sluiten") else { return }
        let ronde = a.tabBars.buttons["Ronde"]
        XCTAssertTrue(ronde.waitForExistence(timeout: 10), "tabblad Ronde ontbreekt")
        ronde.tap()
        guard leeft(a, "tabblad Ronde") else { return }
        XCTAssertTrue(a.buttons.matching(identifier: "Meer").firstMatch.waitForExistence(timeout: 20), "menu Meer ontbreekt bij een opmerking in ronde 8")
        _ = leeft(a, "Meer zoeken")
    }

    /// Een opmerking van een ander melden: Meer → Melden → bedankvenstertje (proefmodus, geen netwerk).
    @MainActor
    func testMelden() {
        let a = start(["-pouleProef", "YES", "-pouleTab", "ronde", "-pouleRonde", "8", "-pouleReacties", "08-1"])
        let alle = a.buttons.matching(identifier: "Meer")
        XCTAssertTrue(alle.firstMatch.waitForExistence(timeout: 20), "menu Meer ontbreekt bij de opmerking")
        // het venster ligt over de kaart: neem een knop die echt aan te tikken is
        let meer = (0..<alle.count).map { alle.element(boundBy: $0) }.first { $0.isHittable } ?? alle.firstMatch
        meer.tap()
        let melden = a.buttons["Melden"].firstMatch
        XCTAssertTrue(melden.waitForExistence(timeout: 5), "knop Melden ontbreekt")
        melden.tap()
        let venster = a.alerts.firstMatch
        XCTAssertTrue(venster.waitForExistence(timeout: 10), "bedankvenstertje ontbreekt")
        let bedankt = venster.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Bedankt voor je melding"))
        XCTAssertGreaterThan(bedankt.count, 0, "tekst Bedankt voor je melding ontbreekt")
        guard leeft(a, "Melden") else { return }
    }

    /// sha256 van "test" (de code in testgegevens is altijd "test").
    private static let hashTest = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"
}
