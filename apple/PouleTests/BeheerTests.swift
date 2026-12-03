import Foundation
import Testing
@testable import Poule

/// Beheer → Uitslagen (`saveAdmin`, `kickoffBounds`): controleren, netjes maken en geen velden kwijtraken.
@MainActor
struct BeheerTests {
    private func wedstrijd(_ id: String, wvdd: Bool = true, result: String = "") -> Wedstrijd {
        Wedstrijd(id: id, nr: 1, home: "Club A", away: "Club B", date: "2026-12-06", time: "14:30",
                  type: wvdd ? "WvdD" : "Normaal", result: result)
    }

    @Test func netjesMakenEnVeldenBewaren() throws {
        var b = BeheerWedstrijd(wedstrijd("08-1"))
        b.h = "2"; b.a = "0"; b.scorerHome = " e.d. "; b.scorerAway = "Iemand"
        var n = BeheerWedstrijd(wedstrijd("08-2", wvdd: false))
        n.h = "1"; n.a = "1"; n.scorerHome = "Weg ermee"
        let ruw: [[String: Any]] = [["id": "08-1", "home": "Club A", "away": "Club B", "fs": "abc123"]]
        let (db, ws) = try PouleData.beheerWedstrijden([b, n], ruw: ruw)
        #expect(db[0]["fs"] as? String == "abc123", "onbekende velden blijven bewaard")
        #expect(db[0]["result"] as? String == "2-0")
        #expect(db[0]["scorerHome"] as? String == "Eigen doelpunt")
        #expect(db[0]["scorerAway"] as? String == "", "een ploeg zonder doelpunt heeft geen doelpuntenmaker")
        #expect(db[1]["type"] as? String == "Normaal")
        #expect(db[1]["scorerHome"] as? String == "", "geen Wedstrijd van de Dag: geen doelpuntenmakers")
        #expect(db[1]["status"] == nil)
        #expect(ws.map(\.id) == ["08-1", "08-2"])
    }

    @Test func onvolledigeUitslag() {
        var b = BeheerWedstrijd(wedstrijd("08-1"))
        b.h = "2"; b.a = ""
        #expect(throws: BeheerFout.self) { try PouleData.beheerWedstrijden([b], ruw: []) }
        b.h = ""; b.a = ""
        #expect((try? PouleData.beheerWedstrijden([b], ruw: []))?.database.first?["result"] as? String == "")
    }

    @Test func uitgesteldEnGestaakt() throws {
        let opgeslagen = wedstrijd("08-1")
        var b = BeheerWedstrijd(opgeslagen)
        b.zetUitgesteld(true, opgeslagen: opgeslagen)
        #expect(b.status == "uitgesteld")
        #expect(b.origDate == "2026-12-06" && b.origTime == "14:30")
        b.date = "2026-12-20"
        b.zetSoort("gestaakt")
        let slot = try #require(b.lockAt)
        #expect(slot == Tijd.ams("2026-12-06", "14:30"), "gestaakt: op slot vanaf de oorspronkelijke aftrap")
        let (db, ws) = try PouleData.beheerWedstrijden([b], ruw: [])
        #expect(db[0]["status"] as? String == "gestaakt")
        let g = PouleData.aftrapGrenzen(ws)
        #expect(g.slot["08-1"] == slot)
        #expect(g.eerste == Tijd.ams("2026-12-20", "14:30"))
        b.zetUitgesteld(false, opgeslagen: opgeslagen)
        #expect(b.status.isEmpty && b.lockAt == nil && b.origDate.isEmpty)
    }

    @Test func tijdstempelHeen() {
        let ms = 1_796_558_400_123.0
        #expect(PouleData.ms(PouleData.tijdstempel(ms)) == ms)
    }

    @Test func proefOpslaan() async throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        #expect(data.isBeheerder)
        let r = 10
        var c = data.beheerConcept(r)
        try #require(!c.isEmpty)
        c[0].h = "3"; c[0].a = "1"
        try await data.slaRondeOp(r, c)
        #expect(data.wedstrijden(r).first { $0.id == c[0].id }?.result == "3-1")
        let ander = PouleData(ik: "Speler 2", spelers: Proef.spelers, email: "", proef: true)
        defer { ander.stop() }
        #expect(!ander.isBeheerder)
    }
}
