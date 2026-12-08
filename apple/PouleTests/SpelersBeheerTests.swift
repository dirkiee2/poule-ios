import Foundation
import Testing
@testable import Poule

/// Beheer → Spelers en accounts (`lastSaved`) en Topscorers plakken (`parseTops`).
@MainActor
struct SpelersBeheerTests {
    @Test func topscorersLezen() {
        let raw = """
        1. Piet Puk | Quick Boys | 8 | 2
        Jan  Jansen\tkatwijk\t9
        Kees de Vries; HHC Hardenberg; 8; 3
        onzin zonder getallen | x | y
        te kort | 3
        """
        let l = PouleData.leesTopscorers(raw, clubs: ["Quick Boys", "Katwijk", "HHC Hardenberg"])
        #expect(l.map(\.naam) == ["Jan Jansen", "Kees de Vries", "Piet Puk"])
        #expect(l[0].club == "Katwijk" && l[0].goals == 9 && l[0].assists == 0)
        #expect(l[1].assists == 3)
        #expect(l[2].club == "Quick Boys")
    }

    @Test func laatstIngevuldTeltAlleenEigenWijzigingen() async {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let k = await data.laadKoppelingen()
        #expect(k.count == Proef.spelers.count - 1)
        // proefgegevens hebben geen `updatedBy`: dan telt de laatste wijziging gewoon mee
        if let l = data.laatstIngevuld(Proef.spelers[0], koppeling: k[Proef.spelers[0]]) {
            #expect(data.rondeNummers.contains(l.r))
        }
    }

    @Test func grafsteenIsAccountVerwijderd() {
        #expect(BeheerSpelers.koppelTekst(nil) == "nog niet gekoppeld")
        #expect(BeheerSpelers.koppelTekst(PouleData.Koppeling(email: "", uid: "")) == "gekoppeld")
        #expect(BeheerSpelers.koppelTekst(PouleData.Koppeling(email: "a@voorbeeld.nl", uid: "u")) == "a@voorbeeld.nl")
        #expect(BeheerSpelers.koppelTekst(PouleData.Koppeling(email: "", uid: "", verwijderd: true)) == "account verwijderd")
    }
}
