import Foundation
import Testing
@testable import Poule

/// Venster van een deelnemer (`playerStats` in de webapp).
@MainActor
struct DeelnemerTests {
    @Test func statsKloppenMetDeStand() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let laatste = data.laatsteAfgeslotenRonde()
        for p in data.spelers {
            let st = data.deelnemerStats(p)
            // punten van de afgesloten rondes = de vaste stand (zonder extra punten: er is nog geen eindstand)
            let som = st.rondes.filter { $0.r <= laatste }.reduce(0) { $0 + $1.pts }
            #expect(som == data.stand(tot: laatste, extras: false).first { $0.p == p }?.pts, "\(p)")
            // elke wedstrijd met een uitslag valt in precies één soort
            var metUitslag = 0
            for r in data.rondeNummers {
                metUitslag += data.wedstrijden(r).filter { Tijd.opSlot($0) && parseScore($0.result) != nil }.count
            }
            #expect(st.soorten.values.reduce(0, +) == metUitslag, "\(p)")
            #expect(st.exact == (st.soorten[.exact] ?? 0))
            #expect(st.thuis + st.gelijk + st.uit == st.aantal)
            if let b = st.beste, let s = st.slechtste { #expect(b.pts >= s.pts) }
            let medailles = st.rondes.filter(\.medaille).count
            #expect(medailles == data.stand(tot: 99, extras: false).first { $0.p == p }?.medals)
            // open wedstrijden blijven geheim: ronde 10 (volgende week) telt niet mee
            #expect(!st.rondes.contains { $0.r == 10 })
        }
    }

    @Test func soortVanUitkomst() {
        #expect(PouleData.Soort.van(.init(pts: 10, base: 10)) == .exact)
        #expect(PouleData.Soort.van(.init(pts: 7, base: 7)) == .plus)
        #expect(PouleData.Soort.van(.init(pts: 5, base: 5)) == .winnaar)
        #expect(PouleData.Soort.van(.init(pts: 2, base: 2)) == .half)
        #expect(PouleData.Soort.van(.init(pts: 0, base: 0)) == .niets)
        var leeg = PouleKern.Uitkomst(pts: 0, base: 0)
        leeg.cat = "Niet ingevuld"
        #expect(PouleData.Soort.van(leeg) == .leeg)
    }
}
