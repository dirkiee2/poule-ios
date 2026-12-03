import Foundation
import Testing
@testable import Poule

/// Competitiestand, topscorers en extra voorspellingen (zoals `leagueTable`, `topRank`, `rowPts` en `standingPts`).
@MainActor
struct CompetitieTests {
    @Test func standKlopt() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let rijen = data.competitieStand(live: false)
        #expect(rijen.count == 18)
        var uitslagen = 0
        for r in data.rondeNummers { uitslagen += data.wedstrijden(r).filter { parseScore($0.result) != nil }.count }
        #expect(rijen.reduce(0) { $0 + $1.gs } == 2 * uitslagen)
        for x in rijen {
            #expect(x.pts == 3 * x.w + x.g)
            #expect(x.gs == x.w + x.g + x.v)
            #expect(x.vorm.count == x.gs)
        }
        #expect(rijen.reduce(0) { $0 + $1.dv } == rijen.reduce(0) { $0 + $1.dt })
        // gesorteerd: punten aflopend, dan minder gespeeld, dan doelsaldo, dan gemaakte doelpunten
        for (a, b) in zip(rijen, rijen.dropFirst()) {
            #expect(voor(a, b), "\(a.club) voor \(b.club)")
        }
        #expect(rijen.map(\.pos) == Array(1...18))
        // thuis + uit = totaal
        let thuis = data.competitieStand(live: false, soort: .thuis)
        let uit = data.competitieStand(live: false, soort: .uit)
        for x in rijen {
            let h = thuis.first { $0.club == x.club }, a = uit.first { $0.club == x.club }
            #expect((h?.pts ?? 0) + (a?.pts ?? 0) == x.pts, "\(x.club)")
        }
    }

    private func voor(_ a: PouleData.ClubRij, _ b: PouleData.ClubRij) -> Bool {
        if a.pts != b.pts { return a.pts > b.pts }
        if a.gs != b.gs { return a.gs < b.gs }
        if a.saldo != b.saldo { return a.saldo > b.saldo }
        return a.dv >= b.dv
    }

    @Test func liveStandTeltLopendeWedstrijdenMee() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let vast = data.competitieStand(live: false).reduce(0) { $0 + $1.gs }
        let live = data.competitieStand(live: true)
        #expect(live.reduce(0) { $0 + $1.gs } == vast + 4, "proefgegevens: twee wedstrijden zijn live")
        #expect(live.filter(\.live).count == 4)
    }

    @Test func eindstandPunten() {
        let volgorde = ["A", "B", "C", "D", "E"]
        // kampioen goed 30, juiste plek 10, één ernaast 6, twee ernaast 2, verder 0
        #expect(PouleData.regelPunten(["A"], volgorde, 0) == 30)
        #expect(PouleData.regelPunten(["", "B"], volgorde, 1) == 10)
        #expect(PouleData.regelPunten(["", "", "B"], volgorde, 2) == 6)
        #expect(PouleData.regelPunten(["", "", "", "B"], volgorde, 3) == 2)
        #expect(PouleData.regelPunten(["", "", "", "", "A"], volgorde, 4) == 0)
        #expect(PouleData.regelPunten(["X"], volgorde, 0) == nil)
        #expect(PouleData.regelPunten([], volgorde, 0) == nil)
        #expect(PouleData.eindstandPunten(volgorde, volgorde) == 30 + 4 * 10)
        #expect(PouleData.eindstandPunten(["B", "A", "C", "D", "E"], volgorde) == 6 + 6 + 3 * 10)
        // totaal = som van de regels
        let v = ["C", "A", "E", "B", "D"]
        let som = (0..<5).compactMap { PouleData.regelPunten(v, volgorde, $0) }.reduce(0, +)
        #expect(PouleData.eindstandPunten(v, volgorde) == som)
    }

    @Test func topscorersEnVoorspellers() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let l = data.topscorers
        #expect(!l.isEmpty)
        #expect(l.first?.plek == 1)
        for (a, b) in zip(l, l.dropFirst()) {
            #expect(a.goals > b.goals || (a.goals == b.goals && a.assists >= b.assists))
            let gelijk: Bool = a.goals == b.goals && a.assists == b.assists
            let i: Int = l.firstIndex { $0.id == b.id } ?? 0
            #expect(b.plek == (gelijk ? a.plek : i + 1))
        }
        // elke deelnemer koos een topscorer uit de lijst
        for p in data.spelers {
            let t = data.topscorerVoorspelling(p)
            #expect(l.contains { zelfdeNaam($0.naam, t) })
            #expect(l.contains { data.voorspeldDoor($0.naam).contains(p) })
        }
        #expect(zelfdeNaam("Ëric  de  Vries", "eric de vries"))
        #expect(!zelfdeNaam("", ""))
    }

    @Test func extraProjectie() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        #expect(!data.heeftEindstand)
        let volgorde = data.extraVergelijkVolgorde()
        #expect(volgorde == data.competitieStand(live: false).map(\.club))
        let leiders = data.topscorerLeiders()
        for p in data.spelers {
            let bonus = leiders.contains { data.voorspeldDoor($0.naam).contains(p) } ? 30 : 0
            #expect(data.extraProjectie(p) == PouleData.eindstandPunten(data.eindstandVoorspelling(p), volgorde) + bonus)
            #expect(data.heeftExtraIngevuld(p))
        }
    }
}
