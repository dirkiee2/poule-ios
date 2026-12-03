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
    }

    /// Zelfde kleuren als `ACCENTS` in de webapp (licht- en donkerversie).
    static let accenten: [Accent] = [
        Accent(id: "blauw", naam: "Blauw", licht: 0x0A66E0, donker: 0x5AA9FF),
        Accent(id: "groen", naam: "Groen", licht: 0x12804A, donker: 0x3DD68C),
        Accent(id: "turquoise", naam: "Turquoise", licht: 0x0B7F87, donker: 0x3DD6DE),
        Accent(id: "paars", naam: "Paars", licht: 0x6A45DB, donker: 0xA58BFF),
        Accent(id: "roze", naam: "Roze", licht: 0xC42A78, donker: 0xFF7EB8),
        Accent(id: "rood", naam: "Rood", licht: 0xC8202F, donker: 0xFF6B78),
        Accent(id: "oranje", naam: "Oranje", licht: 0xC2500C, donker: 0xFF8A4C),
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

    static func kleur(_ id: String) -> Color {
        let a = accenten.first { $0.id == id } ?? accenten[0]
        let l = uiKleur(a.licht), d = uiKleur(a.donker)
        return Color(UIColor { $0.userInterfaceStyle == .dark ? d : l })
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
