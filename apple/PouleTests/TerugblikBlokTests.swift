import Foundation
import Testing
@testable import Poule

/// Blokken tussen de alinea's van de terugblik (`TerugblikBlok.lees`, zelfde vorm als scripts/terugblik.mjs).
@MainActor
struct TerugblikBlokTests {
    @Test func leesBlokken() {
        let b = PouleData.TerugblikBlok.lees([
            ["na": 0, "soort": "wedstrijd", "wedstrijd": "08-1", "exact": ["Speler 1"], "tekst": "Knap."],
            ["na": 1, "soort": "stand", "club": "FC Duinrand", "rijen": [["plek": 1, "club": "FC Duinrand", "gespeeld": 8, "punten": 19, "was": 3]]],
            ["na": 2, "soort": "klassement", "rijen": [["plek": 2, "naam": "Speler 1", "punten": 140, "ronde": 24]]],
            ["na": 0, "soort": "nieuwesoort"],
            ["na": 0, "soort": "cijfer", "getal": 23, "label": "doelpunten"],
        ])
        #expect(b.map(\.soort) == [.wedstrijd, .stand, .klassement, .cijfer], "onbekende soort overgeslagen")
        #expect(b[0].exact == ["Speler 1"])
        #expect(b[1].rijen.first?.naam == "FC Duinrand")
        #expect(b[1].rijen.first?.was == 3)
        #expect(b[2].rijen.first?.ronde == 24)
        #expect(b[2].rijen.first?.was == nil)
        #expect(b[3].getal == 23)
        #expect(PouleData.TerugblikBlok.lees(nil).isEmpty)
    }
}
