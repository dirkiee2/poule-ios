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
        #expect(Keuzes(["akkoord": "2026-12"]).velden["aiAt"] == nil)
        #expect(Keuzes(["akkoord": "2026-12", "ai": true]).velden["aiAt"] != nil)
        #expect(Keuzes().velden.isEmpty)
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
        #expect(Keuzes.samen(lokaal: Keuzes(["verborgen": ["Speler 2"]]), server: ["verborgen": [String]()]).verborgen.isEmpty)
    }
}
