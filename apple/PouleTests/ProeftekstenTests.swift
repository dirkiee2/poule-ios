import Foundation
import Testing
@testable import Poule

/// De voorbeeldteksten zeggen hetzelfde als de schermen eromheen (stand, punten, competitie).
@MainActor
struct ProeftekstenTests {
    private func proef() -> PouleData { PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true) }

    private func blokken(_ data: PouleData) -> [[String: Any]] {
        data.seizoen[PouleData.terugblikId(8)]?["blokken"] as? [[String: Any]] ?? []
    }

    @Test func klassementKlopt() throws {
        let data = proef()
        defer { data.stop() }
        let b = try #require(blokken(data).first { $0["soort"] as? String == "klassement" })
        let rijen = try #require(b["rijen"] as? [[String: Any]])
        let stand = data.stand(tot: 8, extras: true)
        #expect(rijen.contains { $0["naam"] as? String == "Speler 1" })
        for x in rijen {
            let p = try #require(x["naam"] as? String)
            let echt = try #require(stand.first { $0.p == p })
            #expect(x["punten"] as? Int == echt.pts)
            #expect(x["plek"] as? Int == echt.rank)
            #expect(x["ronde"] as? Int == data.rondePunten(8, p, live: false))
        }
    }

    @Test func exacteVoorspellersKloppen() throws {
        let data = proef()
        defer { data.stop() }
        let b = try #require(blokken(data).first { $0["soort"] as? String == "wedstrijd" })
        let m = try #require(data.wedstrijden(8).first { $0.id == b["wedstrijd"] as? String })
        let wie = try #require(b["exact"] as? [String])
        #expect(!wie.isEmpty)
        for p in data.spelers {
            #expect(wie.contains(p) == (data.voorspelling(8, p)?.scores[m.id] == m.result))
        }
    }

    @Test func jouwRondeKlopt() throws {
        let data = proef()
        defer { data.stop() }
        let spelers = try #require(data.seizoen[PouleData.jouwrondeId(8)]?["spelers"] as? [String: Any])
        #expect(spelers.count == data.spelers.count)
        for p in data.spelers {
            let kaart = try #require(spelers[p] as? [String: Any])
            let b = try #require(kaart["blokken"] as? [[String: Any]])
            #expect(b.count <= 6)
            #expect(b.first?["getal"] as? Int == data.rondePunten(8, p, live: false))
        }
    }

    @Test func gewoneAftraptijden() {
        let data = proef()
        defer { data.stop() }
        for r in [5, 6, 7, 8, 10] {
            for m in data.wedstrijden(r) { #expect(m.time >= "12:00" && m.time <= "20:00", "\(m.id) om \(m.time)") }
        }
    }
}
