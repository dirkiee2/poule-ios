import Foundation
import Testing
@testable import Poule

/// "Als het seizoen nu stopt" (`watAls` in de webapp).
@MainActor
struct WatAlsTests {
    @Test func rekentZoalsDeWebapp() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let w = try #require(data.watAls(), "proefgegevens hebben uitslagen en extra voorspellingen")
        #expect(w.rijen.count == Proef.spelers.count)
        let volgorde = data.competitieStand(live: false).map(\.club)
        let leiders = data.topscorerLeiders().map(\.naam)
        let basis = data.stand(tot: data.laatsteAfgeslotenRonde(), extras: false)
        for x in w.rijen {
            let b = try #require(basis.first { $0.p == x.p })
            #expect(x.nu == b.pts)
            #expect(x.nuPlek == b.rank)
            #expect(x.eindstand == PouleData.eindstandPunten(data.eindstandVoorspelling(x.p), volgorde))
            let ts = leiders.contains { zelfdeNaam(data.topscorerVoorspelling(x.p), $0) } ? 30 : 0
            #expect(x.topscorer == ts)
            #expect(x.pts == x.nu + x.eindstand + x.topscorer)
        }
        // gesorteerd op totaal, dan medailles; gelijke plek bij gelijk totaal en gelijke medailles
        for (a, b) in zip(w.rijen, w.rijen.dropFirst()) {
            #expect(a.pts > b.pts || (a.pts == b.pts && a.medals >= b.medals))
            #expect((a.pts == b.pts && a.medals == b.medals) == (a.rank == b.rank))
        }
        #expect(w.rijen.first?.rank == 1)
        #expect(w.rondesOver > 0)
        #expect(w.maxOver >= 10 * w.rondesOver)
    }

    @Test func wanneerZichtbaar() {
        #expect(PouleData.watAlsTonen(finaleStand: [], gespeeld: true, iemandVoorspeld: true))
        #expect(PouleData.watAlsTonen(finaleStand: ["", ""], gespeeld: true, iemandVoorspeld: true))
        #expect(!PouleData.watAlsTonen(finaleStand: ["Quick Boys"], gespeeld: true, iemandVoorspeld: true))
        #expect(!PouleData.watAlsTonen(finaleStand: [], gespeeld: false, iemandVoorspeld: true))
        #expect(!PouleData.watAlsTonen(finaleStand: [], gespeeld: true, iemandVoorspeld: false))
    }
}
