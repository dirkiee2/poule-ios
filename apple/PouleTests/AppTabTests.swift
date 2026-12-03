import Testing
@testable import Poule

struct AppTabTests {
    @Test func vierTabbladenZoalsDeWebapp() {
        #expect(AppTab.allCases.map(\.titel) == ["Thuis", "Ronde", "Stand", "Competitie"])
    }

    @Test func starttabbladUitOpstartparameter() {
        #expect(AppTab.vanStart("ronde") == .ronde)
        #expect(AppTab.vanStart(nil) == .thuis)
        #expect(AppTab.vanStart("onbekend") == .thuis)
    }
}
