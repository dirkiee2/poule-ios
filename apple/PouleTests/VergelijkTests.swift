import Foundation
import Testing
@testable import Poule

/// Twee spelers vergelijken (`vH2H`).
@MainActor
struct VergelijkTests {
    @Test func tegenstanderIsEenPlekHoger() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let rk = data.stand(tot: 99, extras: false).map(\.p)
        let tweede = rk[1]
        #expect(data.standaardTegenstander(tweede) == rk[0])
        #expect(data.standaardTegenstander(rk[0]) == rk[1], "koploper: de nummer 2")
        #expect(data.standaardTegenstander(rk.last!) == rk[rk.count - 2])
    }

    @Test func seizoenTeltOp() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let s = data.vergelijkSeizoen("Speler 1", "Speler 2")
        #expect(s.totA - s.totB == s.perRonde.reduce(0) { $0 + $1.d })
        #expect(s.winA + s.winB + s.gelijk <= s.perRonde.count)
        #expect(!s.perRonde.isEmpty)
        #expect(metTeken(3) == "+3")
        #expect(metTeken(-2) == "−2")
        #expect(metTeken(0) == "0")
    }
}
