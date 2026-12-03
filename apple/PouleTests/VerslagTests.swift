import Foundation
import Testing
@testable import Poule

/// Wedstrijdverslagen (`season/verslag-rXX`) en het live verloop van Flashscore.
@MainActor
struct VerslagTests {
    @Test func minuut() {
        #expect(abs(PouleData.Gebeurtenis.minuut("45'+2'") - 45.02) < 0.0001)
        #expect(abs(PouleData.Gebeurtenis.minuut("45+2'") - 45.02) < 0.0001)
        #expect(PouleData.Gebeurtenis.minuut("90'") == 90)
        #expect(PouleData.Gebeurtenis.minuut("") == 0)
    }

    @Test func verslagPastBijDeUitslag() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        for m in data.wedstrijden(8) {
            let v = try #require(data.verslag(8, m), "verslag van \(m.id)")
            let s = try #require(parseScore(m.result))
            let h = v.gebeurtenissen.filter { $0.isDoelpunt && $0.voor == "h" }.count
            let a = v.gebeurtenissen.filter { $0.isDoelpunt && $0.voor == "a" }.count
            #expect(h == s.0 && a == s.1, "\(m.id)")
            #expect(!v.live)
            #expect(v.opstelling?.h.basis.count == 11)
            #expect(data.heeftVerslag(8, m))
            let minuten = v.gebeurtenissen.map(\.minuut)
            #expect(minuten == minuten.sorted())
        }
    }

    @Test func liveVerloopVanFlashscore() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let ms = data.wedstrijden(9)
        let m4 = try #require(ms.first { $0.id == "09-4" })
        let v = try #require(data.verslag(9, m4))
        #expect(v.live)
        #expect(v.staat == "rust")
        #expect(v.gebeurtenissen.count == 2)
        #expect(v.gebeurtenissen.filter(\.isDoelpunt).count == 2)
        // nog niet begonnen: niets te laten zien
        for m in data.wedstrijden(10) { #expect(!data.heeftVerslag(10, m)) }
    }
}
