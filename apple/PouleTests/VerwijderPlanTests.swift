import Foundation
import Testing
@testable import Poule

struct VerwijderPlanTests {
    @Test func proefZonderEchtAccountWistAlleenDeProef() {
        #expect(VerwijderPlan.begin(proef: true, echteGebruiker: false, gekoppeld: false, hulpUrl: nil) == .alleenProefWissen)
        #expect(VerwijderPlan.begin(proef: true, echteGebruiker: false, gekoppeld: true, hulpUrl: "https://x") == .alleenProefWissen)
    }

    @Test func proefMetEchtAccountWistHetEchteAccount() {
        #expect(VerwijderPlan.begin(proef: true, echteGebruiker: true, gekoppeld: false, hulpUrl: nil) == .doorgaan(proefVerlaten: true))
        #expect(VerwijderPlan.begin(proef: false, echteGebruiker: true, gekoppeld: false, hulpUrl: nil) == .doorgaan(proefVerlaten: false))
    }

    @Test func zonderGebruikerEnZonderProefIsHetEenFout() {
        #expect(VerwijderPlan.begin(proef: false, echteGebruiker: false, gekoppeld: false, hulpUrl: "https://x") == .fout)
    }

    @Test func gekoppeldZonderWebadresFaaltVoorHetOpnieuwInloggen() {
        #expect(VerwijderPlan.begin(proef: false, echteGebruiker: true, gekoppeld: true, hulpUrl: nil) == .fout)
        #expect(VerwijderPlan.begin(proef: false, echteGebruiker: true, gekoppeld: true, hulpUrl: "") == .fout)
        #expect(VerwijderPlan.begin(proef: false, echteGebruiker: true, gekoppeld: true, hulpUrl: "https://x") == .doorgaan(proefVerlaten: false))
    }

    @Test func leesfoutIsGeslotenEnWistNiets() {
        let s = VerwijderPlan.server(leesGelukt: false, speler: "Speler 1")
        #expect(s == .mislukt)
        #expect(VerwijderPlan.volgorde(s, appleCode: true) == nil)
    }

    @Test func metDeelnemerEerstDeServerDanAfmelden() {
        let s = VerwijderPlan.server(leesGelukt: true, speler: "Speler 1")
        #expect(s == .nodig)
        #expect(VerwijderPlan.volgorde(s, appleCode: false) == [.server, .afmelden, .verwijderen])
        #expect(VerwijderPlan.volgorde(s, appleCode: true) == [.server, .afmelden, .intrekken, .verwijderen])
    }

    @Test func zonderDeelnemerGeenServerEnAfmeldenVlakVoorHetWissen() {
        for speler in [nil, "", "  "] as [String?] {
            let s = VerwijderPlan.server(leesGelukt: true, speler: speler)
            #expect(s == .nietNodig)
            #expect(VerwijderPlan.volgorde(s, appleCode: false) == [.afmelden, .verwijderen])
        }
    }

    @Test func opruimSleutelsVanHetAccount() {
        #expect(VerwijderPlan.opruimSleutels(uid: "abc") == ["poule.codeOk", "poule.keuzes.abc"])
        #expect(VerwijderPlan.opruimSleutels(uid: "") == ["poule.codeOk"])
    }
}
