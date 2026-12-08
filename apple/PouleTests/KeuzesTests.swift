import Foundation
import Testing
@testable import Poule

struct KeuzesTests {
    @Test func klaar() {
        #expect(Keuzes(["akkoord": "2026-12", "ai": false]).klaar)
        #expect(!Keuzes(["akkoord": "2026-11", "ai": true]).klaar)
        #expect(!Keuzes(nil).klaar)
        #expect(!Keuzes(["akkoord": "2026-12"]).klaar)
    }

    @Test func verborgenEnVelden() {
        #expect(Keuzes(["verborgen": ["Speler 2"]]).verborgen == ["Speler 2"])
        #expect(Keuzes(["akkoord": "2026-12"]).velden(serverAi: nil)["aiAt"] == nil)
        #expect(Keuzes(["akkoord": "2026-12", "ai": true]).velden(serverAi: nil)["aiAt"] != nil)
        #expect(Keuzes().velden(serverAi: nil).isEmpty)
    }

    @Test func aiAtAlleenAlsAiVerandert() {
        let k = Keuzes(["akkoord": "2026-12", "ai": true, "verborgen": ["Speler 2"]])
        // voor het eerst gezet, of veranderd: wel een tijdstip
        #expect(k.velden(serverAi: nil)["aiAt"] != nil)
        #expect(k.velden(serverAi: false)["aiAt"] != nil)
        // ongewijzigd (alleen `verborgen` of `akkoord` verandert): geen tijdstip, `ai` zelf gaat wel mee
        #expect(k.velden(serverAi: true)["aiAt"] == nil)
        #expect(k.velden(serverAi: true)["ai"] as? Bool == true)
        #expect((k.velden(serverAi: true)["verborgen"] as? [String]) == ["Speler 2"])
        // nog geen keuze voor Claude: nooit een tijdstip
        #expect(Keuzes(["akkoord": "2026-12"]).velden(serverAi: true)["aiAt"] == nil)
    }

    @Test func jsonHeenEnWeer() {
        let k = Keuzes(["akkoord": "2026-12", "ai": false, "verborgen": ["Speler 3"]])
        #expect(Keuzes(json: k.json) == k)
        #expect(Keuzes(json: nil) == Keuzes())
    }

    @Test func serverWint() {
        let lokaal = Keuzes(["akkoord": "2026-12", "ai": true])
        #expect(Keuzes.samen(lokaal: lokaal, server: ["ai": false]).ai == false)
        #expect(Keuzes.samen(lokaal: lokaal, server: ["ai": false]).akkoord == "2026-12")
        #expect(Keuzes.samen(lokaal: lokaal, server: nil) == lokaal)
        // de server wint voor verborgen, tenzij het lokaal bewust gezet is en de database het nog niet heeft
        #expect(Keuzes.samen(lokaal: Keuzes(["akkoord": "2026-12"]), server: ["verborgen": [String]()]).verborgen.isEmpty)
        #expect(Keuzes.samen(lokaal: Keuzes(["akkoord": "2026-12"]), server: ["verborgen": ["Speler 2"]]).verborgen == ["Speler 2"])
        #expect(Keuzes.samen(lokaal: Keuzes(["verborgen": [String]()]), server: ["verborgen": ["Speler 2"]]).verborgen.isEmpty)
    }

    @Test func legeLijstGaatNaarDeDatabase() {
        var k = Keuzes(["akkoord": "2026-12"])
        #expect(k.velden(serverAi: nil)["verborgen"] == nil)
        k.verborgen = []
        k.verborgenGezet = true
        #expect((k.velden(serverAi: nil)["verborgen"] as? [String]) == [])
        #expect(Keuzes(json: k.json).verborgenGezet)
    }
}
