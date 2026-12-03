import Foundation
import Testing
@testable import Poule

/// Beheer: extra voorspellingen (`saveExtra`) en selecties (`saveSquad`, `slug`).
@MainActor
struct BeheerExtraTests {
    @Test func slugZoalsDeWebapp() {
        #expect(slug("Quick Boys") == "quick-boys")
        #expect(slug("Jong Sparta Rotterdam") == "jong-sparta-rotterdam")
        #expect(slug("Volendam (rkav)") == "volendam-rkav")
        #expect(slug("  Één & twee! ") == "een-twee")
    }

    @Test func selectieTekstLezen() {
        let pos = PouleData.leesSelectieTekst("Keepers\nA Keeper\n\nVerdedigers:\nB  Back\nb back\nonbekend kopje\nAanvallers\nC Spits")
        #expect(pos["K"] == ["A Keeper"])
        #expect(pos["V"] == ["B Back", "onbekend kopje"])
        #expect(pos["M"] == [])
        #expect(pos["A"] == ["C Spits"])
        // zonder kopje: middenvelders
        #expect(PouleData.leesSelectieTekst("X Y")["M"] == ["X Y"])
    }

    @Test func dubbeleClub() {
        #expect(PouleData.dubbeleClub(["A", "", "B", ""]) == nil)
        #expect(PouleData.dubbeleClub(["A", "B", "A"]) == "A")
    }

    @Test func conceptHeeftAchttienPlekken() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let c = data.extraConcept(Proef.spelers[0])
        #expect(c.stand.count == 18)
        #expect(c.stand == Array(data.eindstandVoorspelling(Proef.spelers[0]).prefix(18)) + Array(repeating: "", count: max(0, 18 - data.eindstandVoorspelling(Proef.spelers[0]).count)))
        #expect(data.extraConcept(PouleData.echteUitkomst).stand.allSatisfy { $0.isEmpty })
        // de tekst van een selectie leest weer terug naar dezelfde spelers
        if let club = data.clubs.first {
            let terug = PouleData.leesSelectieTekst(data.selectieTekst(club))
            let alle = PouleData.posities.flatMap { terug[$0.0] ?? [] }
            #expect(Set(alle) == Set((data.selecties[slug(club)] ?? []).flatMap(\.namen)))
        }
    }
}
