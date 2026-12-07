import Foundation
import Testing
@testable import Poule

struct GemeldTests {
    @Test func leesZetOpenEerst() {
        let l = GemeldItem.lees(["lijst": [["id": "a", "soort": "foto", "van": "Speler 2", "door": "Speler 3", "klaar": true],
                                           ["id": "b", "soort": "opmerking", "van": "Speler 4", "door": "Speler 1", "ronde": 8, "wedstrijd": "08-1", "tekst": "x", "klaar": false]]])
        #expect(l.map(\.id) == ["b", "a"])
        #expect(l[0].ronde == 8)
        #expect(GemeldItem.lees(nil).isEmpty)
    }

    @Test func nieuwsteEerstBinnenOpen() {
        let l = GemeldItem.lees(["lijst": [["id": "oud", "soort": "bijnaam", "van": "Speler 2", "door": "Speler 3", "at": 1000.0, "klaar": false],
                                           ["id": "nieuw", "soort": "bijnaam", "van": "Speler 2", "door": "Speler 3", "at": 2000, "klaar": false]]])
        #expect(l.map(\.id) == ["nieuw", "oud"])
        #expect(l[0].at == Date(timeIntervalSince1970: 2))
    }
}
