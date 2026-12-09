import SwiftUI
import Testing
@testable import Poule

/// Thema en accentkleur uit het profiel (`applyLook`).
@MainActor
struct WeergaveTests {
    @Test func uitHetProfiel() {
        let oudT = UserDefaults.standard.string(forKey: "pouleThema")
        let oudA = UserDefaults.standard.string(forKey: "pouleAccent")
        defer {
            UserDefaults.standard.set(oudT, forKey: "pouleThema")
            UserDefaults.standard.set(oudA, forKey: "pouleAccent")
        }
        let w = Weergave()
        w.neem(profiel: ["theme": "dark", "accent": "groen"])
        #expect(w.thema == "dark" && w.schema == .dark)
        #expect(w.accent == "groen")
        // onbekende waarden veranderen niets
        w.neem(profiel: ["theme": "paars", "accent": "goud"])
        #expect(w.thema == "dark" && w.accent == "groen")
        w.zet(thema: "auto")
        #expect(w.schema == nil)
        #expect(Weergave.accenten.count == 7)
        #expect(Set(Weergave.accenten.map(\.id)).count == 7)
        #expect(Weergave.icoonNaam(voor: "blauw") == nil)
        let alt = Weergave.accenten.compactMap(\.icoon)
        #expect(alt.count == 6)
        #expect(Set(alt).count == 6)
        #expect(alt.allSatisfy { !$0.hasPrefix("AppIcon") })
    }
}
