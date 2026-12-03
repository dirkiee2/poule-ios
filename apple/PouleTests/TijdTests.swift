import Foundation
import Testing
@testable import Poule

struct TijdTests {
    @Test func nederlandseTijdWinterEnZomer() {
        // 6 december 14:30 in Nederland = 13:30 UTC; 1 juli 14:30 = 12:30 UTC
        #expect(Tijd.ams("2026-12-06", "14:30") == Date(timeIntervalSince1970: 1_796_563_800).timeIntervalSince1970 * 1000)
        #expect(Tijd.ams("2026-07-01", "14:30") == Date(timeIntervalSince1970: 1_782_909_000).timeIntervalSince1970 * 1000)
        #expect(Tijd.ams("kapot", "14:30") == nil)
    }

    @Test func dagEnKlokTerug() throws {
        let ms = try #require(Tijd.ams("2026-12-06", "20:00"))
        #expect(Tijd.dag(ms) == "2026-12-06")
        #expect(Tijd.klok(ms) == "20:00")
    }

    @Test func opSlotBijDeAftrap() throws {
        let m = Wedstrijd(id: "09-1", home: "A", away: "B", date: "2026-12-06", time: "14:30")
        let aftrap = try #require(Tijd.ams("2026-12-06", "14:30"))
        #expect(!Tijd.opSlot(m, nu: Date(timeIntervalSince1970: (aftrap - 1000) / 1000)))
        #expect(Tijd.opSlot(m, nu: Date(timeIntervalSince1970: aftrap / 1000)))
        // uitgesteld zonder nieuwe datum: blijft open
        var u = m
        u.status = "uitgesteld"; u.origDate = m.date; u.origTime = m.time
        #expect(!Tijd.opSlot(u, nu: Date(timeIntervalSince1970: (aftrap + 3600e3) / 1000)))
    }

    @Test func uitslagenEnNamen() {
        #expect(parseScore(" 2 - 1 ")! == (2, 1))
        #expect(parseScore("2-") == nil)
        #expect(parseScore("123-1") == nil)
        #expect(slug("Rijnsburgse Boys") == "rijnsburgse-boys")
        #expect(slug("FC Café  (2)") == "fc-cafe-2")
        // "de Vries" staat onder de V (tussenvoegsel telt niet mee), dus na Jansen
        #expect(PouleData.achternaamSleutel("Sem Jansen") < PouleData.achternaamSleutel("Daan de Vries"))
    }
}
