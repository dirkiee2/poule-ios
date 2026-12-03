import Testing
@testable import Poule

/// De link in een melding (zelfde als in de webapp) opent het juiste scherm.
struct MeldingenTests {
    @Test func tabbladEnVenster() {
        let tb = LinkVerzoek(link: "./?tab=thuis&tb=9")
        #expect(tb.tab == .thuis)
        #expect(tb.terugblik == 9)
        #expect(tb.voorbeschouwing == nil)
        let vb = LinkVerzoek(link: "./?tab=thuis&vb=10")
        #expect(vb.voorbeschouwing == 10)
        #expect(LinkVerzoek(link: "./?tab=ronde").tab == .ronde)
        #expect(LinkVerzoek(link: "./?tab=invullen").tab == .ronde)
        #expect(LinkVerzoek(link: "./?tab=thuis&pz=half").tab == .thuis)
        #expect(LinkVerzoek(link: "./?tab=thuis&pz=half").prijzen == "half")
        #expect(LinkVerzoek(link: "./?pz=iets").prijzen == nil)
        #expect(LinkVerzoek(link: "./").tab == .thuis)
        #expect(LinkVerzoek(link: "").tab == .thuis)
        #expect(LinkVerzoek(link: "./?tab=onzin").tab == .thuis)
    }

    @Test func elkVerzoekIsNieuw() {
        #expect(LinkVerzoek(link: "./?tab=ronde") != LinkVerzoek(link: "./?tab=ronde"))
    }
}
