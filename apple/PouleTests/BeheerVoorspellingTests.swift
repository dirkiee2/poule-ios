import Foundation
import Testing
@testable import Poule

/// Beheer → Voorspellingen invullen voor iemand: de pure verschilberekening (`PouleData.verschil`).
@MainActor
struct BeheerVoorspellingTests {
    private func wedstrijd(_ id: String, datum: String, wvdd: Bool = false) -> Wedstrijd {
        Wedstrijd(id: id, nr: 1, home: "Club A", away: "Club B", date: datum, time: "14:30",
                  type: wvdd ? "WvdD" : "Normaal")
    }

    private let verleden = "2020-01-04"
    private let toekomst = "2099-01-04"

    @Test func nieuweScoreOpSlotTeltMeeBijBeheerder() {
        let m = wedstrijd("08-1", datum: verleden)
        let v = PouleData.verschil(huidig: Voorspelling(), wedstrijden: [m], scores: ["08-1": ("2", "1")],
                                   makers: [:], negeerSlot: true)
        #expect(v.nieuweScores["08-1"] == .some("2-1"))
        #expect(v.gewijzigd == ["08-1"])
        #expect(v.half == 0)
        // zonder negeerSlot (de gewone speler) wordt een wedstrijd op slot overgeslagen
        let g = PouleData.verschil(huidig: Voorspelling(), wedstrijden: [m], scores: ["08-1": ("2", "1")], makers: [:])
        #expect(g.nieuweScores.isEmpty && g.gewijzigd.isEmpty)
    }

    @Test func leegEnLeegVerwijdertBestaandeScore() {
        let m = wedstrijd("08-1", datum: toekomst)
        let cur = Voorspelling(scores: ["08-1": "1-0"])
        let v = PouleData.verschil(huidig: cur, wedstrijden: [m], scores: ["08-1": ("", "")], makers: [:])
        #expect(v.nieuweScores["08-1"] == .some(nil))
        #expect(v.gewijzigd == ["08-1"])
        // geen bestaande score: niets te verwijderen
        let leeg = PouleData.verschil(huidig: Voorspelling(), wedstrijden: [m], scores: ["08-1": ("", "")], makers: [:])
        #expect(leeg.nieuweScores.isEmpty && leeg.gewijzigd.isEmpty)
    }

    @Test func halfIngevuldWordtNietOpgeslagen() {
        let m = wedstrijd("08-1", datum: toekomst)
        let v = PouleData.verschil(huidig: Voorspelling(), wedstrijden: [m], scores: ["08-1": ("2", "")], makers: [:])
        #expect(v.half == 1)
        #expect(v.gewijzigd.isEmpty)
        #expect(v.nieuweScores.isEmpty)
    }

    @Test func ongewijzigdeScoreIsGeenWijziging() {
        let m = wedstrijd("08-1", datum: toekomst)
        let cur = Voorspelling(scores: ["08-1": "2-1"])
        let v = PouleData.verschil(huidig: cur, wedstrijden: [m], scores: ["08-1": ("2", "1")], makers: [:])
        #expect(v.gewijzigd.isEmpty)
        #expect(v.nieuweScores.isEmpty)
        #expect(v.half == 0)
    }

    @Test func gewijzigdeMakersKomenInSc() {
        let m = wedstrijd("08-1", datum: verleden, wvdd: true)
        let cur = Voorspelling(scores: ["08-1": "1-1"], sc: ["08-1": .init(h: "Oud", a: "Nog een")], heeftSc: true)
        let v = PouleData.verschil(huidig: cur, wedstrijden: [m], scores: ["08-1": ("1", "1")],
                                   makers: ["08-1": .init(h: " Nieuw ", a: "Nog een")], negeerSlot: true)
        #expect(v.sc["08-1"] == .init(h: "Nieuw", a: "Nog een"))
        #expect(v.gewijzigd == ["08-1"])
        #expect(v.nieuweScores.isEmpty)
    }

    @Test func ouderDocumentZetAlleMakersOverNaarSc() {
        let a = wedstrijd("08-1", datum: toekomst, wvdd: true)
        let b = wedstrijd("08-2", datum: toekomst, wvdd: true)
        // oud formaat: één paar makers per ronde (sh/sa), geen sc
        let cur = Voorspelling(sh: "Oud H", sa: "Oud A", heeftSc: false)
        let v = PouleData.verschil(huidig: cur, wedstrijden: [a, b], scores: [:],
                                   makers: ["08-1": .init(h: "Nieuw", a: "Oud A")])
        #expect(v.sc["08-1"] == .init(h: "Nieuw", a: "Oud A"))
        #expect(v.sc["08-2"] == .init(h: "Oud H", a: "Oud A"))
        #expect(v.gewijzigd == ["08-1"])
    }
}
