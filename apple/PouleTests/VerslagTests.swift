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

    @Test func compactVerslagInTerugblik() throws {
        let ev: [PouleData.Gebeurtenis] = [
            .init(id: 0, t: "12'", k: "geel", s: "h", p: "Jan", x: ""),
            .init(id: 1, t: "24'", k: "goal", s: "h", p: "Piet", x: ""),
            .init(id: 2, t: "38'", k: "eigen", s: "h", p: "Klaas", x: ""),
            .init(id: 3, t: "55'", k: "wissel", s: "a", p: "Bram", x: "Daan"),
            .init(id: 4, t: "62'", k: "rood", s: "a", p: "Tom", x: ""),
            .init(id: 5, t: "79'", k: "pen", s: "h", p: "Piet", x: ""),
            .init(id: 6, t: "88'", k: "geelrood", s: "h", p: "Jan", x: ""),
        ]
        let rijen = PouleData.compacteRegels(uit: ev, thuis: "Thuis FC", uit: "Uit VV")
        #expect(rijen.map(\.soort) == ["goal", "eigen", "rood", "pen", "geelrood"])
        #expect(rijen.map(\.stand) == ["1–0", "1–1", "", "2–1", ""])
        #expect(rijen[1].club == "Thuis FC")   // eigen doelpunt van thuisploeg, maar telt voor uit (1–1)
        #expect(rijen[2].club == "Uit VV")

        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        for m in data.wedstrijden(8) {
            let s = try #require(parseScore(m.result))
            let compact = data.compactVerslag(8, m)
            let laatsteStand = compact.last(where: \.isDoelpunt)?.stand
            if s.0 + s.1 > 0 {
                #expect(laatsteStand == "\(s.0)–\(s.1)", "\(m.id)")
            } else {
                #expect(laatsteStand == nil, "\(m.id)")
            }
        }
    }
}
