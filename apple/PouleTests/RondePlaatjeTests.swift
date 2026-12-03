import Foundation
import Testing
@testable import Poule

/// Rondeoverzicht delen (`recapData`) en tussenstand invullen (`saveLive`).
@MainActor
struct RondePlaatjeTests {
    @Test func teksten() {
        #expect(PouleData.enLijst([]) == "")
        #expect(PouleData.enLijst(["A"]) == "A")
        #expect(PouleData.enLijst(["A", "B", "C"]) == "A, B en C")
        var c = PouleKern.Uitkomst(pts: 12, base: 10)
        c.cat = "Exacte uitslag"
        #expect(PouleData.waaromTekst(c) == "exacte uitslag")
        c.hitH = true
        #expect(PouleData.waaromTekst(c) == "exacte uitslag + 1 doelpuntenmaker")
        c.hitA = true
        #expect(PouleData.waaromTekst(c) == "exacte uitslag + beide doelpuntenmakers")
    }

    @Test func plaatjeMetProefgegevens() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let r = data.laatsteAfgeslotenRonde()
        let d = data.rondePlaatje(r)
        #expect(d.rijen.count == Proef.spelers.count)
        #expect(d.top == d.rijen.map(\.pts).max())
        for x in d.rijen { #expect(x.pts == data.rondePunten(r, x.p, live: false)) }
        #expect(d.winnaars.allSatisfy { p in d.rijen.first { $0.p == p }?.pts == d.top })
        #expect(d.beste.count <= 3)
        #expect(d.stand.count == 3)
        #expect(d.stijgers.allSatisfy { $0.van - $0.naar == d.stijging })
        #expect(d.klaar)
    }

    @Test func tussenstandControle() async {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        guard let lw = data.liveWedstrijden().first else { Issue.record("proef heeft live wedstrijden"); return }
        let r = lw.r, m = lw.m
        do {
            try await data.slaTussenstandOp(r, m, h: "1", a: "", sh: "", sa: "")
            Issue.record("half ingevuld moet weigeren")
        } catch {
            #expect(error.localizedDescription == "Vul beide scores in.")
        }
        // handmatig staat in de proef uit
        #expect(!data.magTussenstand(m))
    }
}
