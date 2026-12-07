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

    /// Inlogscherm → Probeer de app → voorbeeldgegevens met balk → Stoppen → weer het inlogscherm.
    @MainActor
    func testProberenVanafInloggen() {
        let a = start(["-pouleProef", "YES", "-pouleScherm", "login"])
        let probeer = a.buttons["probeer"]
        XCTAssertTrue(probeer.waitForExistence(timeout: 20), "knop Probeer de app ontbreekt")
        probeer.tap()
        guard leeft(a, "Probeer de app") else { return }
        XCTAssertTrue(a.staticTexts["Voorbeeldgegevens"].waitForExistence(timeout: 10), "balk Voorbeeldgegevens ontbreekt")
        XCTAssertTrue(a.tabBars.firstMatch.waitForExistence(timeout: 10), "geen tabbalk")
        let stop = a.buttons["Stoppen"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "knop Stoppen ontbreekt")
        stop.tap()
        guard leeft(a, "Stoppen") else { return }
        XCTAssertTrue(a.buttons["probeer"].waitForExistence(timeout: 10), "inlogscherm niet terug")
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
        XCTAssertTrue(verwijder.waitForExistence(timeout: 10), "knop Account verwijderen ontbreekt")
        verwijder.tap()
        let definitief = a.buttons["Verwijder mijn account"]
        XCTAssertTrue(definitief.waitForExistence(timeout: 10), "knop Verwijder mijn account ontbreekt")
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

    /// sha256 van "test" (de code in testgegevens is altijd "test").
    private static let hashTest = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"
}
