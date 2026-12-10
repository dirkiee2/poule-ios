import Testing
@testable import Poule

/// Live Activity en Dynamic Island: beginletters, de overige wedstrijden en de tekst voor de plek in de ronde.
struct LiveActivityTests {
    private func wed(_ id: String, st: Int) -> LiveWedstrijd {
        LiveWedstrijd(id: id, h: "Club \(id)", a: "Ploeg \(id)", s: st == 1 ? nil : "1-0", st: st, stage: 12,
                      dd: 0, ko: 0, v: "1-0", p: st == 1 ? nil : 5, wvdd: false)
    }

    private func staat(pt: Int = 15, pl: Int = 5, top: Int = 27) -> RondeLiveAttributes.ContentState {
        .init(w: [wed("a", st: 3), wed("b", st: 2), wed("c", st: 1), wed("d", st: 1)], pt: pt, pl: pl, n: 8, top: top)
    }

    @Test func beginletters() {
        #expect(clubBeginletters("Jong Sparta Rotterdam") == "SR")
        #expect(clubBeginletters("Katwijk") == "KA")
        #expect(clubBeginletters("VV Stormvogels") == "ST")
    }

    @Test func overigeBevatDeHoofdwedstrijdNietEnHoudtDeVolgorde() {
        let s = staat()
        let h = s.hoofd
        #expect(h?.id == "b")
        #expect(s.overige.map(\.id) == ["a", "c", "d"])
        #expect(s.aantalBezig == 1)
    }

    @Test func plekTekst() {
        #expect(staat(pt: 15, pl: 5, top: 27).plekTekst == "5e deze ronde · 12 achter")
        #expect(staat(pt: 27, pl: 1, top: 27).plekTekst == "Koploper ronde")
        #expect(staat(pt: 20, pl: 3, top: 20).plekTekst == "3e deze ronde")
    }
}
