import Foundation
import Testing
@testable import Poule

/// Antwoord als blokken (`VraagBlok.lees`, zelfde vorm als cloudflare/antwoord.mjs).
@MainActor
struct VraagBlokTests {
    @Test func leesBlokken() {
        let b = PouleData.VraagBlok.lees([
            ["soort": "tekst", "tekst": "Ruben voorspelt het vaakst gelijkspel."],
            ["soort": "getal", "getal": 14, "label": "keer"],
            ["soort": "staaf", "items": [["label": "Ruben", "waarde": 14], ["label": "Daan", "waarde": 9.5]]],
            ["soort": "nieuwesoort", "tekst": "x"],
            ["soort": "lijn", "labels": ["1", "2"], "reeksen": [["naam": "Ruben", "punten": [3, 5]]]],
            ["soort": "tabel", "kolommen": ["Naam", "Aantal"], "rijen": [["Ruben", "14"]]],
        ])
        #expect(b?.map(\.soort) == ["tekst", "getal", "staaf", "lijn", "tabel"], "onbekende soort overgeslagen")
        #expect(b?[1].getal == 14)
        #expect(b?[2].items?.last?.waarde == 9.5)
        #expect(b?[3].reeksen?.first?.punten == [3, 5])
        #expect(PouleData.VraagBlok.lees(nil) == nil)
        #expect(PouleData.VraagBlok.lees([["soort": "onbekend"]]) == nil)
    }

    @Test func oudAntwoordZonderBlokken() throws {
        let oud = #"{"vraag":"v","antwoord":"a","wanneer":"zo 6 dec 15:00","cent":5}"#
        let a = try JSONDecoder().decode(PouleData.VraagAntwoord.self, from: Data(oud.utf8))
        #expect(a.blokken == nil)
    }
}
