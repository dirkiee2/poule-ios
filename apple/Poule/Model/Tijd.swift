import Foundation

/// Alle tijden in de poule zijn Nederlandse tijd (Europe/Amsterdam), ook als de telefoon in het buitenland is.
/// Zelfde regels als `amsTime`, `kickoff`, `isLocked`, `postponed`, `noNewDate` en `started` in de webapp.
enum Tijd {
    static let zone = TimeZone(identifier: "Europe/Amsterdam")!
    static let standaardAftrap = "14:30"

    static let kalender: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        c.locale = Locale(identifier: "nl_NL")
        return c
    }()

    /// "2026-12-06" + "14:30" → moment in ms (Nederlandse tijd).
    static func ams(_ datum: String, _ tijd: String) -> Double? {
        let d = datum.split(separator: "-").compactMap { Int($0) }
        let t = tijd.split(separator: ":").compactMap { Int($0) }
        guard d.count == 3, t.count == 2 else { return nil }
        var c = DateComponents()
        c.year = d[0]; c.month = d[1]; c.day = d[2]; c.hour = t[0]; c.minute = t[1]
        guard let date = kalender.date(from: c) else { return nil }
        return date.timeIntervalSince1970 * 1000
    }

    static func aftrap(_ m: Wedstrijd) -> Double {
        ams(m.date, m.time.isEmpty ? standaardAftrap : m.time) ?? .infinity
    }

    static func nuMs(_ nu: Date = .now) -> Double { nu.timeIntervalSince1970 * 1000 }

    /// Uitgesteld of gestaakt en nog niet (opnieuw) gespeeld.
    static func uitgesteld(_ m: Wedstrijd) -> Bool { !m.status.isEmpty && parseScore(m.result) == nil }

    /// Uitgesteld, maar nog zonder nieuwe datum.
    static func geenNieuweDatum(_ m: Wedstrijd) -> Bool {
        uitgesteld(m) && !m.origDate.isEmpty && m.date == m.origDate
            && (m.time.isEmpty ? standaardAftrap : m.time) == (m.origTime.isEmpty ? standaardAftrap : m.origTime)
    }

    /// Op slot: voorspelling niet meer aan te passen.
    static func opSlot(_ m: Wedstrijd, nu: Date = .now) -> Bool {
        if geenNieuweDatum(m) { return false }
        let n = nuMs(nu)
        return n >= aftrap(m) || (m.status == "gestaakt" && (m.lockAt.map { n >= $0 } ?? false))
    }

    /// Echt begonnen (voor live standen).
    static func begonnen(_ m: Wedstrijd, nu: Date = .now) -> Bool {
        nuMs(nu) >= aftrap(m) && !geenNieuweDatum(m)
    }

    /// Moment waarop de databaseregels de wedstrijd op slot zetten (`matchLockMs`).
    static func slotMoment(_ m: Wedstrijd) -> Double {
        if m.status == "gestaakt", let l = m.lockAt { return l }
        return aftrap(m)
    }

    /// Kalenderdag in Nederland ("2026-12-06") van een moment in ms (`amsDay`).
    static func dag(_ ms: Double) -> String {
        guard ms.isFinite else { return "" }
        let c = kalender.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: ms / 1000))
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "14:30" van een moment in ms, Nederlandse tijd.
    static func klok(_ ms: Double) -> String {
        let c = kalender.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: ms / 1000))
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    // MARK: - Tekst

    static func datumKort(_ datum: String) -> String {
        guard let ms = ams(datum, "12:00") else { return datum }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.timeZone = zone
        f.dateFormat = "EEE d MMM"
        return f.string(from: Date(timeIntervalSince1970: ms / 1000))
    }

    static func datumLang(_ datum: String) -> String {
        guard let ms = ams(datum, "12:00") else { return datum }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.timeZone = zone
        f.dateFormat = "EEEE d MMMM"
        let s = f.string(from: Date(timeIntervalSince1970: ms / 1000))
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// "nog 2 dagen", "nog 3 uur 10 min", zoals `untilText`.
    static func nogTekst(_ ms: Double) -> String {
        let min = max(1, Int(ms / 60000)), uur = min / 60, dag = uur / 24
        if dag >= 2 { return "nog \(dag) dagen" }
        if dag == 1 { return uur - 24 > 0 ? "nog 1 dag \(uur - 24) uur" : "nog 1 dag" }
        if uur >= 1 { return min % 60 > 0 ? "nog \(uur) uur \(min % 60) min" : "nog \(uur) uur" }
        return "nog \(min) min"
    }
}
