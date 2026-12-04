import SwiftUI
import Testing
import UIKit
@testable import Poule

/// Vormgeving zoals de webapp: beginletters van clubs (`initials`) en de hsl-kleuren van de achtergrond.
@MainActor
struct StijlTests {
    @Test func beginlettersZoalsDeWebapp() {
        #expect(ClubLogos.beginletters("Jong Sparta Rotterdam") == "SR")
        #expect(ClubLogos.beginletters("Katwijk") == "KA")
        #expect(ClubLogos.beginletters("Volendam (rkav)") == "VO")
        #expect(ClubLogos.beginletters("FC Tulpendorp") == "TU")
        #expect(ClubLogos.beginletters("Koninklijke HFC") == "KH")
        #expect(ClubLogos.beginletters("") == "?")
    }

    @Test func logoNaamIsDeSlugVanDeWebapp() {
        #expect(slug("Volendam (rkav)") == "volendam-rkav")
        #expect(slug("Jong Almere City FC") == "jong-almere-city-fc")
        #expect(slug("IJsselmeervogels") == "ijsselmeervogels")
    }

    @Test func hslGeeftDezelfdeKleurAlsCss() {
        // hsl(211,100%,90%) = #CCE5FF (ongeveer)
        let c = UIColor(Color.hsl(211, 1, 0.9))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(abs(r * 255 - 204) < 2)
        #expect(abs(g * 255 - 229) < 2)
        #expect(abs(b * 255 - 255) < 2)
        // rood blijft rood
        UIColor(Color.hsl(0, 1, 0.5)).getRed(&r, green: &g, blue: &b, alpha: &a)
        #expect(r > 0.99 && g < 0.01 && b < 0.01)
    }

    @Test func elkeAccentkleurHeeftEenTint() {
        let tinten = Weergave.accenten.map(\.h)
        #expect(Set(tinten).count == Weergave.accenten.count)
        #expect(tinten.allSatisfy { $0 >= 0 && $0 < 360 })
    }
}
