import Foundation
import Testing
@testable import Poule

/// De puntentelling van de app moet precies gelijk zijn aan die van de webapp.
/// `kern/fixtures/golden.json` is gemaakt door `node kern/maak-testgevallen.mjs` met dezelfde punten.mjs.
@MainActor
struct KernTests {
    private static func gouden() throws -> [String: Any] {
        let url = try #require(([Bundle.main] + Bundle.allBundles).lazy
            .compactMap { $0.url(forResource: "golden", withExtension: "json") }.first)
        return try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    @Test func puntenGelijkAanWebapp() throws {
        let g = try Self.gouden()
        let gevallen = try #require(g["gevallen"] as? [[String: Any]])
        #expect(gevallen.count > 200)
        let kern = PouleKern.gedeeld
        for (i, geval) in gevallen.enumerated() {
            let m = try #require(geval["m"] as? [String: Any])
            let p = geval["p"] as? [String: Any]
            let uit = kern.calc(wedstrijd: m, voorspelling: p)
            let uitleg = kern.uitleg(wedstrijd: m, voorspelling: p)
            if let verwacht = geval["uit"] as? [String: Any] {
                let pts = (verwacht["pts"] as? NSNumber)?.intValue
                let base = (verwacht["base"] as? NSNumber)?.intValue
                #expect(uit?.pts == pts && uit?.base == base, "geval \(i)")
                #expect(uitleg?.pts == pts && uitleg?.base == base, "uitleg geval \(i)")
            } else {
                #expect(uit == nil, "geval \(i) heeft geen uitslag")
            }
        }
    }

    @Test func dezelfdeDoelpuntenmaker() throws {
        let g = try Self.gouden()
        for n in try #require(g["namen"] as? [[String: Any]]) {
            let a = n["a"] as? String ?? "", b = n["b"] as? String ?? ""
            #expect(PouleKern.gedeeld.zelfdeMaker(a, b) == (n["gelijk"] as? Bool ?? false), "\(a) / \(b)")
        }
        for e in try #require(g["ed"] as? [[String: Any]]) {
            let x = e["x"] as? String ?? ""
            #expect(PouleKern.gedeeld.isEigenDoelpunt(x) == (e["ed"] as? Bool ?? false), "\(x)")
        }
    }

    @Test func kleurVanDePunten() {
        let kern = PouleKern.gedeeld
        let m: [String: Any] = ["id": "01-1", "type": "Normaal", "result": "2-1", "scorerHome": "", "scorerAway": ""]
        let exact = kern.uitleg(wedstrijd: m, voorspelling: ["scores": ["01-1": "2-1"]])
        #expect(exact?.niveau == .exact && exact?.cat == "Exacte uitslag")
        let winnaar = kern.uitleg(wedstrijd: m, voorspelling: ["scores": ["01-1": "3-0"]])
        #expect(winnaar?.niveau == .goed && winnaar?.pts == 5)
        let deels = kern.uitleg(wedstrijd: m, voorspelling: ["scores": ["01-1": "2-3"]])
        #expect(deels?.niveau == .iets && deels?.pts == 2)
        let niets = kern.uitleg(wedstrijd: m, voorspelling: nil)
        #expect(niets?.niveau == .niets && niets?.cat == "Niet ingevuld")
    }
}
