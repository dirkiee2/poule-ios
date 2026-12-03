import Foundation
import Testing
@testable import Poule

/// Statistieken en weetjes (`statsData0`, `rankHistory`, `statsExtra`).
@MainActor
struct StatistiekTests {
    @Test func statistiekenKloppen() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let st = data.statistieken()
        var uitslagen = 0
        for r in data.rondeNummers { uitslagen += data.wedstrijden(r).filter { parseScore($0.result) != nil }.count }
        #expect(st.aantal == uitslagen)
        for p in data.spelers {
            let q = st.spelers[p] ?? PouleData.SpelerStat()
            #expect(q.exact <= q.toto && q.toto <= q.n && q.n <= uitslagen, "\(p)")
            if let b = q.beste, let s = q.slechtste { #expect(b.v >= s.v) }
            if let l = q.lieveling, let h = q.hekel { #expect(l.gem >= h.gem) }
        }
        #expect(st.meestVoorspeld.count == 3)
        #expect((0...1).contains(st.voorspeldThuis) && (0...1).contains(st.echtThuis))
        if let a = st.moeilijkst, let b = st.makkelijkst { #expect(a.gem <= b.gem) }
        #expect(komma(3.14) == "3,1")
        #expect(komma(1) == "1,0")
    }

    @Test func verloopEindigtOpDeStand() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let v = data.verloop()
        let rondes = Set(v.map(\.r)).sorted()
        #expect(rondes == [5, 6, 7, 8, 9])
        let laatste = rondes.last ?? 0
        for x in data.stand(tot: laatste, extras: false) {
            let punt = v.first { $0.p == x.p && $0.r == laatste }
            #expect(punt?.pts == x.pts && punt?.plek == x.rank, "\(x.p)")
        }
        // 4 complete rondes (5 t/m 8): de extra weetjes zijn er
        let w = data.extraWeetjes().map(\.titel)
        #expect(w.contains("Meest constant") && w.contains("In vorm"))
    }
}
