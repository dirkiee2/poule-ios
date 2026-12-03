import Foundation
import Testing
@testable import Poule

/// Luck-index (`luckGoals`/`luckStats`): gelukstreffers herkennen en de punten terugrekenen.
@MainActor
struct GelukTests {
    private func ev(_ t: String, _ k: String, _ s: String) -> PouleData.Gebeurtenis {
        PouleData.Gebeurtenis(id: 0, t: t, k: k, s: s, p: "Iemand", x: "")
    }

    @Test func soortenHerkennen() throws {
        // 1-0 (12'), 1-1 eigen doelpunt van de thuisploeg (40'), 2-1 strafschop (60'), 2-2 (88' = late gelijkmaker), 3-2 (90+3' = late goal)
        let l = try #require(PouleData.gelukDoelpunten((3, 2), [
            ev("12'", "goal", "h"), ev("40'", "eigen", "h"), ev("60'", "pen", "h"),
            ev("64'", "geel", "a"), ev("88'", "goal", "a"), ev("90+3'", "goal", "h"),
        ]))
        #expect(l.map(\.soort) == [nil, "eigen", "pen", "gelijk", "laat"])
        #expect(l.map(\.voor) == ["h", "a", "h", "a", "h"])
        #expect(l.last?.minTekst == "90+3")
    }

    @Test func verslagPastNietBijDeUitslag() {
        #expect(PouleData.gelukDoelpunten((2, 0), [ev("10'", "goal", "h")]) == nil)
        #expect(PouleData.gelukDoelpunten((0, 0), []) == nil)
    }

    @Test func proefTeltOp() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let g = data.geluk()
        #expect(g.gebruikt > 0)
        #expect(g.totaal >= g.gebruikt)
        var ergensIets = false
        for p in data.spelers {
            let q = try #require(g.spelers[p])
            #expect(q.netto == q.eigen + q.gelijk + q.laat + q.pen, "\(p)")
            #expect(q.items.reduce(0) { $0 + $1.netto } == q.netto, "\(p)")
            for i in q.items {
                #expect(i.momenten.reduce(0) { $0 + $1.d } == i.netto)
                #expect(i.anders.0 <= i.uitslag.0 && i.anders.1 <= i.uitslag.1)
            }
            if !q.items.isEmpty { ergensIets = true }
        }
        #expect(ergensIets, "de proefdata heeft gelukstreffers")
        // onthouden: dezelfde uitkomst zonder opnieuw te rekenen
        #expect(data.geluk().gebruikt == g.gebruikt)
    }
}
