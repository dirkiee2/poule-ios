import SwiftUI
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

/// Links naar een ronde of tabblad komen op het beginscherm van dat tabblad uit, ook als daar een pagina open stond.
@MainActor
struct NavigatieTests {
    private func metPagina(_ t: AppTab) -> Navigatie {
        let nav = Navigatie(tab: .thuis)
        var pad = NavigationPath()
        pad.append("pagina")
        nav.pad(t).wrappedValue = pad
        return nav
    }

    @Test func rondeMaaktHetPadLeeg() {
        let nav = metPagina(.ronde)
        #expect(nav.pad(.ronde).wrappedValue.count == 1)
        nav.openRonde(9)
        #expect(nav.tab == .ronde)
        #expect(nav.rondeVerzoek == .ronde(9))
        #expect(nav.pad(.ronde).wrappedValue.isEmpty)
    }

    @Test func meldingNaarRonde() async {
        let nav = metPagina(.ronde)
        await nav.voerUitNaSluiten(LinkVerzoek(link: "./?tab=ronde"))
        #expect(nav.tab == .ronde)
        #expect(nav.rondeVerzoek == .standaard, "een zelf gekozen ronde wordt losgelaten")
        #expect(nav.pad(.ronde).wrappedValue.isEmpty)
    }

    @Test func andereTabbladenHoudenHunPagina() {
        let nav = metPagina(.stand)
        nav.openRonde(9)
        #expect(nav.pad(.stand).wrappedValue.count == 1)
    }
}
