import SwiftUI
import Testing
import UIKit
@testable import Poule

/// iOS vraagt kleuren die met licht/donker meegaan soms op een andere draad op (animaties, vensters openen).
/// Zat de code van zo'n kleur vast aan de hoofddraad, dan crashte de app (gevonden door de rondgang:
/// "Vergelijk met mij", "Jouw seizoen"). Deze test vraagt de kleur bewust buiten de hoofddraad op.
@MainActor
struct KleurDraadTests {
    @Test func accentkleurBuitenDeHoofddraad() async {
        nonisolated(unsafe) let ui = UIColor(Weergave.kleur(Weergave.accenten[0].id))
        let donker = await Task.detached {
            ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        }.value
        let licht = await Task.detached {
            ui.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        }.value
        #expect(donker != licht)
    }

    @Test func lichtDonkerBuitenDeHoofddraad() async {
        nonisolated(unsafe) let c = UIColor.lichtDonker(.red, .blue)
        let r = await Task.detached { c.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) }.value
        #expect(r == .blue)
    }
}
