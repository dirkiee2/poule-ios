import Foundation
import Testing
@testable import Poule

/// Webadres, links naar de pagina's en de afdruk van de uitnodigingscode.
struct InstellingenTests {
    @Test func linkNaarPagina() {
        #expect(Instellingen.link(.privacy, basis: URL(string: "https://x.web.app")) == URL(string: "https://x.web.app/privacy.html"))
        #expect(Instellingen.link(.voorwaarden, basis: URL(string: "https://x.web.app/")) == URL(string: "https://x.web.app/voorwaarden.html"))
        #expect(Instellingen.link(.contact, basis: nil) == nil)
    }

    @Test func codeHash() {
        #expect(Instellingen.hash(" AbC ") == Instellingen.hash("abc"))
        #expect(Instellingen.hash("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
