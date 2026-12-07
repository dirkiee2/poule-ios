import Foundation
import Testing
@testable import Poule

/// Uitnodigingscode op het koppelscherm.
@MainActor
struct KoppelTests {
    @Test func codeControleren() {
        let d = UserDefaults.standard
        d.set(Instellingen.hash("test"), forKey: "pouleCodeHash")
        defer { d.removeObject(forKey: "pouleCodeHash"); d.removeObject(forKey: "poule.codeOk") }
        let s = Sessie()
        #expect(!s.codeOk)
        #expect(s.controleerCode("fout") == false)
        #expect(!s.codeOk)
        #expect(s.controleerCode("TEST ") == true)
        #expect(s.codeOk)
    }
}
