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
}
