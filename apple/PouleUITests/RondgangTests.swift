import XCTest

/// Tikt in de simulator door de app (proefmodus, nepgegevens) en controleert na elke tik of de app nog draait.
/// Vindt een tik een crash, dan staat in de testuitvoer welke tik het was; de stapel van de crash haalt de
/// bouwstraat uit het crashrapport van de simulator.
final class RondgangTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    @MainActor
    private func start(_ tab: String, _ extra: [String] = []) -> XCUIApplication {
        let a = XCUIApplication()
        a.launchArguments = ["-pouleProef", "YES", "-pouleTab", tab] + extra
        a.launch()
        _ = a.tabBars.firstMatch.waitForExistence(timeout: 20)
        return a
    }

    @MainActor
    private func leeft(_ a: XCUIApplication, _ stap: String) -> Bool {
        if a.state == .runningForeground { return true }
        XCTFail("CRASH na: \(stap)")
        return false
    }

    /// De melding van Dirk: speler aantikken in Stand, dan "Vergelijk met mij".
    @MainActor
    func test1VergelijkMetMijVanuitStand() {
        let a = start("stand")
        let rijen = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Plek '"))
        XCTAssertTrue(rijen.firstMatch.waitForExistence(timeout: 20), "geen stand-rijen")
        var gedaan = false
        for i in 0..<min(rijen.count, 4) where !gedaan {
            let rij = rijen.element(boundBy: i)
            guard rij.exists, rij.isHittable else { continue }
            rij.tap()
            let knop = a.buttons["Vergelijk met mij"]
            if knop.waitForExistence(timeout: 4) {
                knop.tap()
                sleep(3)
                guard leeft(a, "Stand → deelnemer → Vergelijk met mij") else { return }
                XCTAssertTrue(a.buttons["Sluiten"].waitForExistence(timeout: 5), "vergelijk-venster niet open")
                // in het venster: andere ronde en andere speler kiezen
                for knop in ["Vorige ronde", "Volgende ronde", "Volgende ronde"] where a.buttons[knop].isHittable {
                    a.buttons[knop].tap(); usleep(600_000)
                    guard leeft(a, "Vergelijk → \(knop)") else { return }
                }
                gedaan = true
            } else {
                a.navigationBars.buttons.firstMatch.tap()   // dit was jezelf: terug
            }
        }
        XCTAssertTrue(gedaan, "knop Vergelijk met mij niet gevonden")
    }

    /// Lang drukken op een rij in Stand → "Vergelijk met mij" uit het menu.
    @MainActor
    func test2VergelijkUitMenu() {
        let a = start("stand")
        let rijen = a.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Plek '"))
        XCTAssertTrue(rijen.firstMatch.waitForExistence(timeout: 20))
        for i in 0..<min(rijen.count, 3) {
            let rij = rijen.element(boundBy: i)
            guard rij.isHittable else { continue }
            rij.press(forDuration: 1.2)
            let knop = a.buttons["Vergelijk met mij"]
            if knop.waitForExistence(timeout: 3) {
                knop.tap(); sleep(3)
                _ = leeft(a, "Stand → lang drukken → Vergelijk met mij")
                return
            }
            a.tap()   // menu sluiten
        }
    }

    /// Rondgang: per tabblad elke knop één keer aantikken, met na elke tik een controle of de app nog draait.
    @MainActor
    func test3Rondgang() {
        let overslaan = ["Uitloggen", "Wissen", "Verwijder", "Account verwijderen", "Stoppen", "Afmelden", "Deel", "Delen", "Privacybeleid", "Spelregels en voorwaarden", "Contact", "Melden", "melden", "Verberg", "Toon", "Meer"]
        var crashes: [String] = []
        for tab in ["thuis", "ronde", "stand", "competitie", "zoeken"] {
            var a = start(tab)
            let labels = Self.knoppen(a).filter { l in !overslaan.contains(where: { l.contains($0) }) }
            print("Rondgang \(tab): \(labels.count) knoppen")
            for l in labels.prefix(25) {
                let k = a.buttons.matching(NSPredicate(format: "label == %@", l)).firstMatch
                guard k.exists, k.isHittable else { continue }
                k.tap()
                usleep(1_200_000)
                if a.state != .runningForeground {
                    crashes.append("\(tab) → \(l)")
                    XCTFail("CRASH na: \(tab) → \(l)")
                    a = start(tab)
                    continue
                }
                // één niveau dieper: de eerste paar knoppen van wat er geopend is
                for l2 in Self.knoppen(a).filter({ l2 in !labels.contains(l2) && !overslaan.contains(where: { l2.contains($0) }) }).prefix(4) {
                    let k2 = a.buttons.matching(NSPredicate(format: "label == %@", l2)).firstMatch
                    guard k2.exists, k2.isHittable else { continue }
                    k2.tap()
                    usleep(1_000_000)
                    if a.state != .runningForeground {
                        crashes.append("\(tab) → \(l) → \(l2)")
                        XCTFail("CRASH na: \(tab) → \(l) → \(l2)")
                        break
                    }
                }
                a.terminate()
                a = start(tab)
            }
            a.terminate()
        }
        print("Rondgang klaar. Crashes: \(crashes.isEmpty ? "geen" : crashes.joined(separator: " | "))")
    }

    /// Knoppen op het scherm, in één keer uitgelezen (een momentopname): veel sneller dan elk element apart
    /// opvragen, waardoor de simulator op drukke schermen niet vastloopt.
    @MainActor
    private static func knoppen(_ a: XCUIApplication) -> [String] {
        guard let snap = try? a.snapshot() else { return [] }
        let scherm = a.frame
        let tabs = Set(["Thuis", "Ronde", "Stand", "Competitie", "Zoeken"])
        var gezien = Set<String>(), uit: [String] = []
        var stapel: [XCUIElementSnapshot] = [snap]
        while let e = stapel.popLast(), uit.count < 60 {
            stapel.append(contentsOf: e.children.reversed())
            guard e.elementType == .button, e.isEnabled else { continue }
            let l = e.label
            guard !l.isEmpty, !tabs.contains(l), scherm.intersects(e.frame), e.frame.height > 4,
                  gezien.insert(l).inserted else { continue }
            uit.append(l)
        }
        return uit
    }
}
