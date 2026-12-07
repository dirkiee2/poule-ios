import Foundation
import Testing
@testable import Poule

/// De link in een melding, widget of weblink opent het juiste scherm.
struct MeldingenTests {
    @Test func tabbladEnVenster() {
        let tb = LinkVerzoek(link: "./?tab=thuis&tb=9")
        #expect(tb.tab == .thuis)
        #expect(tb.ronde == nil)
        #expect(tb.terugblik == 9)
        #expect(tb.voorbeschouwing == nil)
        let vb = LinkVerzoek(link: "./?tab=thuis&vb=10")
        #expect(vb.voorbeschouwing == 10)
        #expect(LinkVerzoek(link: "./?tab=ronde").tab == .ronde)
        #expect(LinkVerzoek(link: "./?tab=invullen").tab == .ronde)
        #expect(LinkVerzoek(link: "./?r=9").tab == .ronde)
        #expect(LinkVerzoek(link: "./?r=9").ronde == 9)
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

    @Test func urlHerkenning() throws {
        let uWidget = try #require(URL(string: "poule://ronde"))
        let widget = try #require(LinkVerzoek.vanURL(uWidget))
        #expect(widget.tab == .ronde)
        #expect(widget.ronde == nil)

        let uMetRonde = try #require(URL(string: "poule://ronde?r=9"))
        let metRonde = try #require(LinkVerzoek.vanURL(uMetRonde))
        #expect(metRonde.tab == .ronde)
        #expect(metRonde.ronde == 9)

        let uWebTerugblik = try #require(URL(string: "https://voorbeeld.test/?tab=thuis&tb=8"))
        let webTerugblik = try #require(LinkVerzoek.vanURL(uWebTerugblik))
        #expect(webTerugblik.tab == .thuis)
        #expect(webTerugblik.terugblik == 8)

        let uWebRonde = try #require(URL(string: "https://voorbeeld.test/?r=10"))
        let webRonde = try #require(LinkVerzoek.vanURL(uWebRonde))
        #expect(webRonde.tab == .ronde)
        #expect(webRonde.ronde == 10)

        let uOAuth = try #require(URL(string: "https://voorbeeld.test/oauth"))
        #expect(LinkVerzoek.vanURL(uOAuth) == nil)
        let uGoogle = try #require(URL(string: "com.googleusercontent.apps.12345:/oauthredirect"))
        #expect(LinkVerzoek.vanURL(uGoogle) == nil)
    }
}
