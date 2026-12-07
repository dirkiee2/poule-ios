import SwiftUI
import UIKit

/// Thema en accentkleur (`profiles/<naam>.theme`/`.accent`, zoals `applyLook` in de webapp).
/// Ook op het toestel bewaard, zodat de app al in de goede kleur opent vóór het inloggen.
@MainActor
@Observable
final class Weergave {
    static let shared = Weergave()

    struct Accent: Sendable {
        let id: String
        let naam: String
        let licht: UInt32
        let donker: UInt32
        /// Tint (0–360) voor de gloed in de achtergrond (`h` in `ACCENTS`).
        var h: Double = 211
    }

    /// Zelfde kleuren als `ACCENTS` in de webapp (licht- en donkerversie).
    static let accenten: [Accent] = [
        Accent(id: "blauw", naam: "Blauw", licht: 0x0A66E0, donker: 0x5AA9FF, h: 211),
        Accent(id: "groen", naam: "Groen", licht: 0x12804A, donker: 0x3DD68C, h: 145),
        Accent(id: "turquoise", naam: "Turquoise", licht: 0x0B7F87, donker: 0x3DD6DE, h: 184),
        Accent(id: "paars", naam: "Paars", licht: 0x6A45DB, donker: 0xA58BFF, h: 258),
        Accent(id: "roze", naam: "Roze", licht: 0xC42A78, donker: 0xFF7EB8, h: 330),
        Accent(id: "rood", naam: "Rood", licht: 0xC8202F, donker: 0xFF6B78, h: 356),
        Accent(id: "oranje", naam: "Oranje", licht: 0xC2500C, donker: 0xFF8A4C, h: 24),
    ]

    static let themas: [(String, String)] = [("auto", "Automatisch"), ("light", "Licht"), ("dark", "Donker")]

    private(set) var thema: String
    private(set) var accent: String

    init() {
        thema = UserDefaults.standard.string(forKey: "pouleThema") ?? "auto"
        accent = UserDefaults.standard.string(forKey: "pouleAccent") ?? "blauw"
    }

    var schema: ColorScheme? {
        switch thema {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    var kleur: Color { Self.kleur(accent) }

    var tint: Double { (Self.accenten.first { $0.id == accent } ?? Self.accenten[0]).h }

    static func kleur(_ id: String) -> Color {
        let a = accenten.first { $0.id == id } ?? accenten[0]
        // niet `UIColor { … }` hier: deze klasse is @MainActor en iOS vraagt de kleur soms buiten de hoofddraad op
        return Color(UIColor.lichtDonker(uiKleur(a.licht), uiKleur(a.donker)))
    }

    private static func uiKleur(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }

    func zet(thema t: String? = nil, accent a: String? = nil) {
        if let t, Self.themas.contains(where: { $0.0 == t }), t != thema {
            thema = t
            UserDefaults.standard.set(t, forKey: "pouleThema")
        }
        if let a, Self.accenten.contains(where: { $0.id == a }), a != accent {
            accent = a
            UserDefaults.standard.set(a, forKey: "pouleAccent")
        }
    }

    /// Uit het eigen profiel (ook als het op een ander toestel is gewijzigd).
    func neem(profiel p: [String: Any]) {
        zet(thema: p["theme"] as? String, accent: p["accent"] as? String)
    }
}

extension Color {
    /// De accentkleur die de deelnemer koos (volgt Weergave, dus schermen tekenen opnieuw bij een andere keuze).
    @MainActor static var poule: Color { Weergave.shared.kleur }
}
