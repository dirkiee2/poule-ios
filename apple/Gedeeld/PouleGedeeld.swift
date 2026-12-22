import Foundation
import SwiftUI
import Security
#if canImport(ActivityKit)
import ActivityKit
#endif

// Gedeeld door de app en de widgets (PouleWidgets): wat de app voor de widgets klaarzet, en de Live Activity
// van een ronde ("live op je vergrendelscherm"). De widgets lezen de poule niet zelf uit de database; de app zet
// na elke wijziging een momentopname klaar in de gedeelde sleutelhanger (`GedeeldeOpslag`).

/// Eén wedstrijd in een widget of in de Live Activity. Korte sleutels: de server (poule-hulp bij Cloudflare)
/// stuurt precies dit als `content-state`, en Apple staat daar hooguit 4 kB toe.
struct LiveWedstrijd: Codable, Hashable, Sendable, Identifiable {
    var id: String
    /// thuis- en uitploeg
    var h: String
    var a: String
    /// stand "1-0" (live of uitslag), nil = nog niet begonnen
    var s: String?
    /// 1 gepland, 2 bezig, 3 afgelopen (nog geen uitslag ingevuld), 4 uitslag ingevuld
    var st: Int
    /// helft volgens Flashscore: 12 eerste helft, 38 rust, 13 tweede helft
    var stage: Int
    /// begin van de huidige helft, seconden sinds 1970 (0 = onbekend)
    var dd: Double
    /// aftrap, seconden sinds 1970
    var ko: Double
    /// jouw voorspelling en (voorlopige) punten
    var v: String?
    var p: Int?
    var wvdd: Bool

    var aftrap: Date { Date(timeIntervalSince1970: ko) }
    var bezig: Bool { st == 2 }
    var klaar: Bool { st >= 3 }
    var rust: Bool { st == 2 && stage == 38 }

    /// Klok sinds de aftrap van deze helft: loopt vanzelf door op het vergrendelscherm (geen update per minuut nodig).
    var klokStart: Date? {
        guard st == 2, dd > 0, stage == 12 || stage == 13 else { return nil }
        return Date(timeIntervalSince1970: dd - (stage == 13 ? 45 * 60 : 0))
    }

    /// "1–0" of "14:30"
    var standTekst: String {
        if let s, let d = s.firstIndex(of: "-") { return "\(s[..<d])–\(s[s.index(after: d)...])" }
        return Self.uur.string(from: aftrap)
    }

    /// Korte status: "Rust", "Afgelopen", "Uitslag", "za 14:30".
    var statusTekst: String {
        switch st {
        case 4: return "Uitslag"
        case 3: return "Afgelopen"
        case 2: return stage == 38 ? "Rust" : "Bezig"
        default: return Self.dagUur.string(from: aftrap)
        }
    }

    static let uur: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = "HH:mm"
        return f
    }()

    static let dagUur: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.timeZone = TimeZone(identifier: "Europe/Amsterdam")
        f.dateFormat = "EEE HH:mm"
        return f
    }()
}

/// `initials()` uit de webapp: "Jong Sparta Rotterdam" → "SR", "Katwijk" → "KA". Gedeeld door de app en de widgets.
nonisolated func clubBeginletters(_ t: String) -> String {
    let zonder = t.replacingOccurrences(of: #"\(.*?\)"#, with: "", options: .regularExpression)
    let w = zonder.split(whereSeparator: \.isWhitespace).map(String.init)
        .filter { !["fc", "sc", "vv", "rkav", "jong"].contains($0.lowercased()) }
    let s = w.count > 1 ? w.prefix(2).map { String($0.prefix(1)) }.joined() : String((w.first ?? "?").prefix(2))
    return s.uppercased()
}

/// De open ronde vanaf een bepaald moment, voor de widget "Volgende ronde" (`WidgetMoment.later`).
struct RondeMoment: Codable, Hashable, Sendable {
    /// geldt vanaf (seconden sinds 1970): de aftrap waarna de vorige stand niet meer klopt
    var vanaf: Double
    var ronde: Int?
    var slot: Double?
    var klaar: Int
    var ikIngevuld: Int
    var ikTotaal: Int
    var ikKlaar: Bool
}

/// Wat de widgets laten zien. De app maakt dit (`PouleData.widgetMoment()`), de widgets lezen het.
struct WidgetMoment: Codable, Hashable, Sendable {
    var bijgewerkt: Double
    /// weergavenaam (bijnaam of naam)
    var speler: String
    /// accentkleur van de deelnemer (licht/donker, 0xRRGGBB)
    var accentLicht: UInt32
    var accentDonker: UInt32

    // Volgende ronde
    var ronde: Int?
    /// eerstvolgende aftrap van een wedstrijd die nog open is (seconden sinds 1970): daar gaat hij op slot
    var slot: Double?
    /// aantal deelnemers dat klaar is, en het totaal
    var klaar: Int
    var deelnemers: Int
    var ikIngevuld: Int
    var ikTotaal: Int
    var ikKlaar: Bool

    // Jouw stand
    var plek: Int?
    var punten: Int?
    /// punten achter de koploper (0 = jij bent koploper)
    var achter: Int?
    /// stand met de live standen van een ronde die bezig is
    var standLive: Bool
    /// koploper (weergavenaam), alleen als jij het niet bent
    var koploper: String?

    // Wedstrijd voor de live-widget: de Wedstrijd van de Dag, of een wedstrijd die nu bezig is
    var wedstrijd: LiveWedstrijd?
    var wedstrijdRonde: Int?

    /// Wat "Volgende ronde" na de komende aftrappen moet laten zien, zodat hij ook klopt als de app dicht blijft.
    /// Optioneel: een momentopname van vóór versie 1.1 heeft dit niet.
    var later: [RondeMoment]?

    /// De momentopname zoals die op tijdstip `nu` geldt: na een aftrap de volgende wedstrijd of ronde.
    func op(_ nu: Date) -> WidgetMoment {
        let sec = nu.timeIntervalSince1970
        guard let x = later?.last(where: { $0.vanaf <= sec }) else { return self }
        var m = self
        m.ronde = x.ronde
        m.slot = x.slot
        m.klaar = x.klaar
        m.ikIngevuld = x.ikIngevuld
        m.ikTotaal = x.ikTotaal
        m.ikKlaar = x.ikKlaar
        return m
    }

    /// Vanaf wanneer de stand (plek en punten) in deze momentopname oud kan zijn. Punten rekent alleen de app uit:
    /// is er daarna een wedstrijd begonnen, of was de stand live, dan zet de widget erbij van wanneer hij is.
    var standOudVanaf: Date? {
        let gemaakt = Date(timeIntervalSince1970: bijgewerkt)
        if standLive { return gemaakt.addingTimeInterval(15 * 60) }
        // de eerste aftrap na het maken (niet `slot`: die schuift in `op` mee naar de volgende)
        guard let eerste = later?.first?.vanaf else { return nil }
        return Date(timeIntervalSince1970: eerste + 10 * 60)
    }

    static let voorbeeld = WidgetMoment(
        bijgewerkt: Date.now.timeIntervalSince1970, speler: "Speler 1", accentLicht: 0x0A66E0, accentDonker: 0x5AA9FF,
        ronde: 10, slot: Date.now.addingTimeInterval(2 * 86400 + 3 * 3600).timeIntervalSince1970,
        klaar: 3, deelnemers: 8, ikIngevuld: 6, ikTotaal: 9, ikKlaar: false,
        plek: 2, punten: 142, achter: 7, standLive: false, koploper: "Speler 4",
        wedstrijd: LiveWedstrijd(id: "10-1", h: "FC Duinrand", a: "SV Polderzon", s: "1-0", st: 2, stage: 13,
                                 dd: Date.now.addingTimeInterval(-17 * 60).timeIntervalSince1970,
                                 ko: Date.now.addingTimeInterval(-80 * 60).timeIntervalSince1970,
                                 v: "2-1", p: 7, wvdd: true),
        wedstrijdRonde: 10)
}

#if canImport(ActivityKit)
/// Live Activity van een ronde: tussenstanden van de wedstrijden van vandaag en jouw voorlopige punten, op het
/// vergrendelscherm en in het Dynamic Island. De app start hem op een speeldag; daarna stuurt poule-hulp
/// (Cloudflare) bij elk doelpunt en elke vijf minuten een nieuwe `ContentState` via Firebase Cloud Messaging.
/// Let op: de server stuurt deze velden letterlijk (`cloudflare/liveact.mjs` in poule-app); pas ze samen aan.
struct RondeLiveAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        /// wedstrijden van vandaag (eerst bezig, dan nog te spelen, dan afgelopen)
        var w: [LiveWedstrijd]
        /// jouw punten in de ronde (met de live standen)
        var pt: Int
        /// jouw plek in de rondestand en het aantal deelnemers
        var pl: Int
        var n: Int
        /// punten van de koploper van de ronde
        var top: Int
    }

    var ronde: Int
    /// weergavenaam van de deelnemer
    var speler: String
}

extension RondeLiveAttributes.ContentState {
    /// De wedstrijd die het meest telt voor het Dynamic Island: bezig (WvdD eerst), anders de eerstvolgende.
    var hoofd: LiveWedstrijd? {
        w.first { $0.bezig && $0.wvdd } ?? w.first(where: \.bezig) ?? w.first { $0.st == 1 } ?? w.last
    }

    /// Alle wedstrijden behalve de hoofdwedstrijd, in de volgorde van `w`.
    var overige: [LiveWedstrijd] {
        guard let h = hoofd else { return w }
        return w.filter { $0.id != h.id }
    }

    /// Aantal wedstrijden dat nu bezig is.
    var aantalBezig: Int { w.filter(\.bezig).count }

    /// Aftrapuur ("14:30") van de eerstvolgende geplande wedstrijd.
    var volgendUur: String? {
        w.filter { $0.st == 1 }.min { $0.ko < $1.ko }.map { LiveWedstrijd.uur.string(from: $0.aftrap) }
    }

    /// "5e deze ronde · 12 achter", "3e deze ronde" of "Koploper ronde".
    var plekTekst: String {
        if pl == 1 { return "Koploper ronde" }
        let achter = top - pt
        return achter > 0 ? "\(pl)e deze ronde · \(achter) achter" : "\(pl)e deze ronde"
    }

    /// Korte vorm voor het Dynamic Island: "5e deze ronde" of "koploper".
    var plekKort: String { pl == 1 ? "koploper" : "\(pl)e deze ronde" }

    static let voorbeeld = RondeLiveAttributes.ContentState(
        w: [
            WidgetMoment.voorbeeld.wedstrijd!,
            LiveWedstrijd(id: "10-2", h: "VV Kanaalstreek", a: "SC Meerwijk", s: "0-0", st: 2, stage: 38, dd: 0,
                          ko: Date.now.addingTimeInterval(-55 * 60).timeIntervalSince1970, v: "1-1", p: 7, wvdd: false),
            LiveWedstrijd(id: "10-3", h: "RKSV De Bollen", a: "FC Lindenhout", s: "2-2", st: 4, stage: 0, dd: 0,
                          ko: Date.now.addingTimeInterval(-4 * 3600).timeIntervalSince1970, v: "2-2", p: 10, wvdd: false),
            LiveWedstrijd(id: "10-4", h: "VV Zandvoorde", a: "SV Westerhaven", s: nil, st: 1, stage: 0, dd: 0,
                          ko: Date.now.addingTimeInterval(90 * 60).timeIntervalSince1970, v: "0-2", p: nil, wvdd: false),
        ],
        pt: 24, pl: 2, n: 8, top: 27)
}
#endif

/// Opslag die de app en de widgets allebei kunnen lezen: de sleutelhanger met de gedeelde toegangsgroep.
/// Die groep staat in beide entitlements als eerste (`keychain-access-groups`), dus zonder groep opgeven
/// komen nieuwe items daar terecht. (Geen App Group nodig: die moet je bij Apple apart registreren.)
enum GedeeldeOpslag {
    private static let dienst = "nl.tweededivisiepoule.gedeeld"

    static func lees<T: Decodable>(_ type: T.Type, _ sleutel: String) -> T? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: dienst,
                                kSecAttrAccount as String: sleutel,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var uit: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &uit) == errSecSuccess, let data = uit as? Data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    @discardableResult
    static func bewaar<T: Encodable>(_ waarde: T, _ sleutel: String) -> Bool {
        guard let data = try? JSONEncoder().encode(waarde) else { return false }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: dienst,
                                kSecAttrAccount as String: sleutel]
        let nieuw: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        let st = SecItemUpdate(q as CFDictionary, nieuw as CFDictionary)
        if st == errSecSuccess { return true }
        guard st == errSecItemNotFound else { return false }
        var alles = q
        nieuw.forEach { alles[$0.key] = $0.value }
        return SecItemAdd(alles as CFDictionary, nil) == errSecSuccess
    }

    static func weg(_ sleutel: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: dienst,
                                kSecAttrAccount as String: sleutel]
        SecItemDelete(q as CFDictionary)
    }

    static let momentSleutel = "widget"
    static let toegangSleutel = "toegang"
}

/// Wat een widget nodig heeft om zelf de live stand op te halen (alleen lezen, met het inlogbewijs van de
/// deelnemer): Firebase-project, openbare API-sleutel en het verversbewijs van het account.
struct WidgetToegang: Codable, Sendable {
    var project: String
    var sleutel: String
    var bundel: String
    var ververs: String
}

extension Color {
    /// Accentkleur uit de momentopname (licht/donker).
    static func widgetAccent(_ m: WidgetMoment) -> Color {
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                    blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        }
        return Color(UIColor.lichtDonker(ui(m.accentLicht), ui(m.accentDonker)))
    }
}

extension UIColor {
    /// Kleur die meegaat met licht/donker. Bewust `nonisolated` en `@Sendable`: iOS vraagt zo'n kleur tijdens
    /// sommige animaties op een andere draad op dan de hoofddraad. Een stukje code dat aan de hoofddraad vastzit
    /// (`@MainActor`) laat de app dan crashen (EXC_BREAKPOINT in `dispatch_assert_queue`, gevonden door de rondgang).
    nonisolated static func lichtDonker(_ licht: UIColor, _ donker: UIColor) -> UIColor {
        UIColor { @Sendable t in t.userInterfaceStyle == .dark ? donker : licht }
    }
}

/// Adres dat een widget opent in de app (`poule://ronde?r=9`, `poule://stand`, `poule://thuis`).
enum WidgetLink {
    static func url(_ tab: String, ronde: Int? = nil) -> URL {
        let extra = ronde.map { "?r=\($0)" } ?? ""
        return URL(string: "poule://\(tab)\(extra)")!
    }
}
