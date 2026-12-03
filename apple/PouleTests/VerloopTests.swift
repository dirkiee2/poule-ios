import Foundation
import Testing
@testable import Poule

/// Verloop van de ronde (`roundTimeline`): nagespeeld uit de doelpunten; het eind is altijd de echte stand.
@MainActor
struct VerloopTests {
    @Test func eindIsDeEchteStand() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let v = data.rondeVerloop(8)
        try #require(v.count >= 2)
        #expect(v.first?.label.contains("Aftrap") == true)
        // bij de aftrap staat het 0-0: alleen wie ergens 0-0 voorspelde kan dan al punten hebben
        for p in data.spelers where !(data.voorspelling(8, p)?.scores.values.contains { parseScore($0).map { $0 == (0, 0) } ?? false } ?? false) {
            #expect(v.first?.punten[p] == 0, "\(p)")
        }
        let eind = try #require(v.last)
        for p in data.spelers {
            #expect(eind.punten[p] == data.rondePunten(8, p, live: false), "\(p)")
        }
        #expect(v.map(\.nr) == Array(0..<v.count))
        #expect(zip(v, v.dropFirst()).allSatisfy { $0.t <= $1.t }, "momenten op volgorde")
        #expect(v.contains { $0.soort == "goal" })
        // plekken: 1 is de hoogste score
        let beste = try #require(eind.punten.max { $0.value < $1.value })
        #expect(eind.plek[beste.key] == 1)
    }

    @Test func standaardJijEnDeKoploper() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let v = data.rondeVerloop(8)
        let s = data.verloopStandaard(v)
        #expect(s.contains("Speler 1"))
        #expect(s.count == 2)
        #expect(PouleData.verloopVerschil(v, 0, "Speler 1") == 0)
    }

    @Test func nogNietBegonnen() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        #expect(data.rondeVerloop(10).isEmpty)
    }
}
