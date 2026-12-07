import Testing
@testable import Poule

struct AppTabTests {
    @Test func tabbladenInclusiefZoeken() {
        #expect(AppTab.allCases.map(\.titel) == ["Thuis", "Ronde", "Stand", "Competitie", "Zoeken"])
        #expect(AppTab.hoofdTabbladen.map(\.titel) == ["Thuis", "Ronde", "Stand", "Competitie"])
    }

    @Test func starttabbladUitOpstartparameter() {
        #expect(AppTab.vanStart("ronde") == .ronde)
        #expect(AppTab.vanStart("zoeken") == .zoeken)
        #expect(AppTab.vanStart(nil) == .thuis)
        #expect(AppTab.vanStart("onbekend") == .thuis)
    }
}
