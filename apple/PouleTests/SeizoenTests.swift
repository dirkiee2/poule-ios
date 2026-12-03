import Foundation
import Testing
@testable import Poule

/// "Jouw seizoen" (`wrAvail`/`wrData`/`wrTitel`).
@MainActor
struct SeizoenTests {
    @Test func beschikbaarNaDeHelft() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        // proefmodus: rondes 5 t/m 10, helft = ronde 7 (5, 6 en 7 zijn gespeeld)
        #expect(data.seizoenHelft() == 7)
        let a = try #require(data.seizoenBeschikbaar())
        #expect(a.soort == "half" && a.tot == 7)
    }

    @Test func cijfersKloppen() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let d = data.jouwSeizoen("Speler 1", tot: 7)
        #expect(d.rondes == [5, 6, 7])
        let rij = try #require(data.stand(tot: 7, extras: false).first { $0.p == "Speler 1" })
        #expect(d.pts == rij.pts && d.plek == rij.rank)
        #expect(d.pad.count == 3 && d.pad.last == d.plek)
        #expect(d.pts == [5, 6, 7].reduce(0) { $0 + data.rondePunten($1, "Speler 1", live: false) })
        #expect(d.top3.count == 3)
        #expect(zip(d.top3, d.top3.dropFirst()).allSatisfy { $0.v >= $1.v })
        #expect(d.beste?.v == d.top3.first?.v)
        #expect(d.exact <= d.n && d.n <= 27)
        if let l = d.lieveling { #expect(l.raak <= l.n) }
        if let t = d.tweeling, let o = d.tegenpool { #expect(t.q != o.q) }
    }

    @Test func iedereenEenTitel() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let titels = data.spelers.map { data.seizoenTitel($0, tot: 7) }
        #expect(titels.allSatisfy { !$0.isEmpty })
        // de koploper heet De Koploper
        let leider = data.stand(tot: 7, extras: false).first { $0.rank == 1 }?.p ?? ""
        #expect(data.seizoenTitel(leider, tot: 7) == "De Koploper")
    }

    @Test func diasVanHetVerhaal() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let dias = SeizoenDia.maak(data, SeizoenKeuze(p: "Speler 1", soort: "half", tot: 0))
        #expect(dias.first?.soort == .welkom)
        #expect(dias.last?.soort == .slot)
        #expect(dias.map(\.nr) == Array(0..<dias.count))
    }
}
