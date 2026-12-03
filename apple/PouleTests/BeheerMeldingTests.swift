import Foundation
import Testing
@testable import Poule

/// Beheer: tekst van poule-hulp (`meldingTekst`) en de controle met VI.nl (`ctlOpen`/`ctlStill`/`ctlTake`).
@MainActor
struct BeheerMeldingTests {
    @Test func meldingTekst() {
        let n: (String) -> String = { $0 == "Speler 1" ? "Bijnaam" : $0 }
        let a = PouleData.meldingTekst(["verstuurd": ["Speler 1", "Speler 2"], "uitgezet": ["Speler 3"]], naam: n)
        #expect(!a.fout)
        #expect(a.tekst == "Verstuurd aan Bijnaam, Speler 2. Herinneringen staan uit bij Speler 3.")
        #expect(PouleData.meldingTekst([:], naam: n).tekst == "Er is niets verstuurd.")
        let f = PouleData.meldingTekst(["fout": "Morgen weer."], naam: n)
        #expect(f.fout && f.tekst == "Morgen weer.")
    }

    @Test func doelpuntenmakersVergelijken() {
        #expect(PouleData.zelfdeMaker(" jan de Vries", "Jan de Vries"))
        #expect(PouleData.zelfdeMaker("Eigen doelpunt", "e.d."))
        #expect(PouleData.zelfdeMaker("", ""))
        #expect(!PouleData.zelfdeMaker("Eigen doelpunt", "Jan"))
    }

    @Test func proefControleOvernemen() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        var c = data.beheerConcept(9)
        let lijst = data.controles([9: c])
        let x = try #require(lijst.first)
        #expect(x.ronde == 9 && x.soort == "uitslag")
        #expect(PouleData.controleTekst(x).contains("VI.nl \(x.vi)"))
        let i = try #require(c.firstIndex { $0.id == x.mid })
        PouleData.neemOver(x, &c[i])
        #expect("\(c[i].h)-\(c[i].a)" == x.vi)
        #expect(data.controles([9: c]).isEmpty, "na overnemen is er geen verschil meer")
    }
}
