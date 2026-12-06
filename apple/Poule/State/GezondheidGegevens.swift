import Foundation
@preconcurrency import FirebaseFirestore

/// Gezondheid van de automatische taken (`AUTO_TASKS`, `taskState`, `liveCfState`, `startseinState`, `gezondheidCard`).
/// Leest `season/auto`, `season/live-cf` en `season/start-cf`; alleen de beheerder mag die lezen.
extension PouleData {
    enum TaakStaat: String, Sendable { case ok, old, bad, none }

    struct TaakRegel: Identifiable, Sendable, Equatable {
        var id: String { naam }
        let naam: String
        let staat: TaakStaat
        let tijd: Double?       // ms
        let tekst: String
    }

    static let automatischeTaken: [(String, String, Double)] = [
        ("meldingen", "Meldingen", 14 * 3600e3), ("nieuws", "Nieuws (Claude)", 14 * 3600e3),
        ("controle", "Controle met VI.nl", 14 * 3600e3), ("verslag", "Wedstrijdverslagen", 14 * 3600e3),
        ("stats", "Statistieken (Flashscore)", 14 * 3600e3), ("video", "Video's (Eyecons)", 14 * 3600e3),
        ("terugblik", "Terugblik (Claude)", 14 * 3600e3), ("voorbeschouwing", "Voorbeschouwing (Claude)", 14 * 3600e3),
        ("prijzen", "Seizoensprijzen (Claude)", 14 * 3600e3), ("tops", "Topscorers", 30 * 3600e3),
        ("backup", "Back-up", 8 * 864e5),
    ]

    func volgGezondheid() {
        for id in ["auto", "live-cf", "start-cf"] { volgSeizoen(id) }
    }

    nonisolated static func tijdMs(_ v: Any?) -> Double? {
        if let t = v as? Timestamp { return t.dateValue().timeIntervalSince1970 * 1000 }
        if let d = v as? Date { return d.timeIntervalSince1970 * 1000 }
        if let s = v as? String {
            // JavaScript schrijft "2026-12-06T14:00:00.123Z" (met duizendsten); de standaardlezer kent die niet
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = f.date(from: s) ?? ISO8601DateFormatter().date(from: s) { return d.timeIntervalSince1970 * 1000 }
        }
        if let n = v as? NSNumber { return n.doubleValue }
        return nil
    }

    /// Wedstrijden zonder uitslag die in de afgelopen 24 uur begonnen (`liveCandidates`).
    func liveKandidaten(nu: Double = Tijd.nuMs()) -> Int {
        var n = 0
        for r in rondeNummers {
            for m in wedstrijden(r) where parseScore(m.result) == nil {
                let ko = Tijd.aftrap(m)
                if ko <= nu && nu - ko < 24 * 3600e3 { n += 1 }
            }
        }
        return n
    }

    func gezondheid(nu: Double = Tijd.nuMs()) -> [TaakRegel] {
        let auto = seizoen["auto"] ?? [:]
        var rijen: [TaakRegel] = Self.automatischeTaken.map { k, l, maxLeeftijd in
            guard let a = auto[k] as? [String: Any] else {
                return TaakRegel(naam: l, staat: .none, tijd: nil, tekst: "Heeft nog niet gedraaid.")
            }
            let t = Self.tijdMs(a["at"])
            var st: TaakStaat = .ok
            if (a["ok"] as? Bool) != true { st = .bad } else if let t, nu - t > maxLeeftijd { st = .old }
            let msg = a["msg"] as? String ?? ""
            return TaakRegel(naam: l, staat: st, tijd: t, tekst: msg + (st == .old ? " · al lang niet gedraaid" : ""))
        }
        rijen.append(Self.liveStaat(seizoen["live-cf"], actief: liveKandidaten(nu: nu) > 0, nu: nu))
        rijen.append(Self.startseinStaat(seizoen["start-cf"], nu: nu))
        return rijen
    }

    static func liveStaat(_ x: [String: Any]?, actief: Bool, nu: Double) -> TaakRegel {
        let l = "Live standen (Cloudflare)"
        guard let x else { return TaakRegel(naam: l, staat: .none, tijd: nil, tekst: "nog nooit gedraaid") }
        let t = tijdMs(x["at"]) ?? 0
        if actief && nu - t > 5 * 6e4 {
            return TaakRegel(naam: l, staat: .bad, tijd: t, tekst: "er is een wedstrijd bezig maar de live-taak meldt zich niet")
        }
        return TaakRegel(naam: l, staat: .ok, tijd: t, tekst: actief ? "draait, wedstrijd bezig" : "wacht op de volgende wedstrijd")
    }

    static func startseinStaat(_ x: [String: Any]?, nu: Double) -> TaakRegel {
        let l = "Startsein meldingentaak (Cloudflare)"
        guard let x else { return TaakRegel(naam: l, staat: .none, tijd: nil, tekst: "nog niet ingesteld (zie cloudflare/LEESMIJ.md)") }
        let t = tijdMs(x["at"]) ?? 0
        let uur = Tijd.kalender.component(.hour, from: Date(timeIntervalSince1970: nu / 1000))
        if x["uitkomst"] as? String == "mislukt" {
            let fout = x["fout"] as? String ?? ""
            return TaakRegel(naam: l, staat: .bad, tijd: t, tekst: "mislukt" + (fout.isEmpty ? "" : " (\(fout))"))
        }
        if nu - t > 3 * 3600e3 && uur >= 9 && uur < 22 {
            return TaakRegel(naam: l, staat: .old, tijd: t, tekst: "heeft al uren niet meer gestart")
        }
        return TaakRegel(naam: l, staat: .ok, tijd: t, tekst: x["uitkomst"] as? String == "loopt al" ? "de taak liep al" : "taak gestart")
    }

    /// Kop boven de lijst: "Alles draait", "2 dingen zijn mislukt", …
    static func gezondheidKop(_ rijen: [TaakRegel]) -> String {
        let bad = rijen.filter { $0.staat == .bad }.count, old = rijen.filter { $0.staat == .old }.count
        if bad > 0 { return "\(bad) \(bad == 1 ? "ding is" : "dingen zijn") mislukt" }
        if old > 0 { return "\(old) \(old == 1 ? "taak heeft" : "taken hebben") al lang niet gedraaid" }
        return "Alles draait"
    }

    /// Proefgegevens voor `season/auto`, `live-cf` en `start-cf` (één taak mislukt, zodat je het ziet).
    static func proefGezondheid(nu: Date = .now) -> [String: [String: Any]] {
        var auto: [String: Any] = [:]
        for (i, t) in automatischeTaken.enumerated() {
            auto[t.0] = ["ok": i != 2, "at": Timestamp(date: nu.addingTimeInterval(-Double(i) * 1200)),
                         "msg": i == 2 ? "VI.nl gaf geen antwoord (proef)" : "Gelukt (proef)"]
        }
        return ["auto": auto,
                "live-cf": ["at": Timestamp(date: nu.addingTimeInterval(-60)), "fails": 0],
                "start-cf": ["at": Timestamp(date: nu.addingTimeInterval(-1500)), "uitkomst": "gestart"]]
    }
}
