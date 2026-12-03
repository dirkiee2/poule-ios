import Foundation

/// Eén wedstrijd uit `rounds/rXX.matches`, met dezelfde velden als in de webapp.
struct Wedstrijd: Identifiable, Equatable, Sendable {
    let id: String          // "08-1"
    var nr: Int
    var home: String
    var away: String
    var date: String        // "2026-12-06"
    var time: String        // "14:30" (leeg = standaard aftrap)
    var type: String        // "Normaal" of "WvdD"
    var result: String      // "2-1" of leeg
    var scorerHome: String
    var scorerAway: String
    var status: String      // "", "uitgesteld" of "gestaakt"
    var origDate: String
    var origTime: String
    var lockAt: Double?     // ms, alleen bij gestaakt

    var isWvdD: Bool { type == "WvdD" }

    init(id: String, nr: Int = 0, home: String, away: String, date: String, time: String = "",
         type: String = "Normaal", result: String = "", scorerHome: String = "", scorerAway: String = "",
         status: String = "", origDate: String = "", origTime: String = "", lockAt: Double? = nil) {
        self.id = id; self.nr = nr; self.home = home; self.away = away; self.date = date; self.time = time
        self.type = type; self.result = result; self.scorerHome = scorerHome; self.scorerAway = scorerAway
        self.status = status; self.origDate = origDate; self.origTime = origTime; self.lockAt = lockAt
    }

    init?(database d: [String: Any]) {
        guard let id = d["id"] as? String else { return nil }
        self.init(id: id,
                  nr: (d["nr"] as? NSNumber)?.intValue ?? 0,
                  home: d["home"] as? String ?? "",
                  away: d["away"] as? String ?? "",
                  date: d["date"] as? String ?? "",
                  time: d["time"] as? String ?? "",
                  type: d["type"] as? String ?? "Normaal",
                  result: d["result"] as? String ?? "",
                  scorerHome: d["scorerHome"] as? String ?? "",
                  scorerAway: d["scorerAway"] as? String ?? "",
                  status: d["status"] as? String ?? "",
                  origDate: d["origDate"] as? String ?? "",
                  origTime: d["origTime"] as? String ?? "",
                  lockAt: (d["lockAt"] as? NSNumber)?.doubleValue)
    }

    /// Voor de puntentelling (zelfde vorm als `m` in punten.mjs).
    var alsJS: [String: Any] {
        ["id": id, "type": type, "result": result, "scorerHome": scorerHome, "scorerAway": scorerAway]
    }
}

/// Eén ronde (`rounds/rXX`).
struct Ronde: Identifiable, Equatable, Sendable {
    var id: String { Ronde.docId(round) }
    let round: Int
    var matches: [Wedstrijd]
    /// Aftrap per wedstrijd zoals de databaseregels hem kennen (`kickoffs`), in ms.
    var kickoffs: [String: Double]

    static func docId(_ r: Int) -> String { "r" + pad2(r) }
}

/// Voorspellingen van één speler voor één ronde (samengevoegd uit `preds` en `matchpreds`).
struct Voorspelling: Equatable, Sendable {
    var scores: [String: String] = [:]
    var sc: [String: Makers] = [:]
    /// Oud formaat: één paar doelpuntenmakers per ronde.
    var sh: String = ""
    var sa: String = ""
    var heeftSc = false
    var bijgewerkt: Double = 0
    /// Wie het laatst opsloeg (`updatedBy`: e-mail of uid, "import" bij inladen).
    var door: String = ""

    struct Makers: Equatable, Sendable {
        var h: String = ""
        var a: String = ""
    }

    func makers(_ m: Wedstrijd) -> Makers {
        if heeftSc { return sc[m.id] ?? Makers() }
        return Makers(h: sh, a: sa)
    }

    /// Zelfde vorm als `p` in punten.mjs.
    var alsJS: [String: Any] {
        var o: [String: Any] = ["scores": scores, "sh": sh, "sa": sa]
        if heeftSc { o["sc"] = sc.mapValues { ["h": $0.h, "a": $0.a] } }
        return o
    }
}

/// Live stand van één wedstrijd (uit `season/live-fs` of, bij handmatig, `live/rXX`).
struct LiveStand: Equatable, Sendable {
    var score: String
    var minuut: String
    var status: String      // "bezig", "rust" of "klaar"
    var sh: String
    var sa: String
}

func pad2(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

func parseScore(_ s: String?) -> (Int, Int)? {
    guard let s else { return nil }
    let delen = s.trimmingCharacters(in: .whitespaces).split(separator: "-", omittingEmptySubsequences: false)
    // zelfde als /^\s*(\d{1,2})\s*-\s*(\d{1,2})\s*$/ in de webapp
    let getal: (Substring) -> Int? = { d in
        let t = d.trimmingCharacters(in: .whitespaces)
        guard (1...2).contains(t.count), t.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(t)
    }
    guard delen.count == 2, let h = getal(delen[0]), let a = getal(delen[1]) else { return nil }
    return (h, a)
}

/// Clubnaam → documentnaam van de selectie (`squads/<slug>`), zoals `slug` in de webapp.
func slug(_ t: String) -> String {
    let zonder = t.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
    var uit = ""
    var streep = false
    for ch in zonder.lowercased() {
        if ch.isASCII && (ch.isLetter || ch.isNumber) { uit.append(ch); streep = false }
        else if !streep && !uit.isEmpty { uit.append("-"); streep = true }
    }
    while uit.hasSuffix("-") { uit.removeLast() }
    return uit
}
