import Foundation

/// Competitiestand, topscorers en extra voorspellingen, zoals `leagueTable`, `vTopscorers`, `vExtra`,
/// `standingPts`, `rowPts` en `tipsterFor` in de webapp.
extension PouleData {
    struct ClubRij: Identifiable, Sendable {
        var id: String { club }
        let club: String
        var gs = 0, w = 0, g = 0, v = 0, dv = 0, dt = 0, pts = 0
        var vorm: [Character] = []
        var live = false
        var pos = 0
        var saldo: Int { dv - dt }
    }

    enum StandSoort: String, Hashable, CaseIterable { case totaal, thuis, uit }

    var clubs: [String] {
        var s = Set<String>()
        for r in rondes.values { for m in r.matches { s.insert(m.home); s.insert(m.away) } }
        return s.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Competitiestand uit de uitslagen in de poule. Bij gelijke punten: minder gespeeld (minder verliespunten),
    /// dan doelsaldo, dan gemaakte doelpunten (KNVB-amateurregel).
    /// `tot` = alleen de rondes tot en met die ronde.
    func competitieStand(live: Bool, soort: StandSoort = .totaal, tot: Int = .max) -> [ClubRij] {
        var t: [String: ClubRij] = [:]
        for c in clubs { t[c] = ClubRij(club: c) }
        var alle: [(ko: Double, m: Wedstrijd, h: Int, a: Int, live: Bool)] = []
        for r in rondeNummers where r <= tot {
            for m0 in wedstrijden(r) {
                let (m, isLive) = live ? metLive(r, m0) : (m0, false)
                if let s = parseScore(m.result) { alle.append((Tijd.aftrap(m0), m, s.0, s.1, isLive)) }
            }
        }
        alle.sort { $0.ko < $1.ko }
        func tel(_ club: String, _ voor: Int, _ tegen: Int, _ isLive: Bool) {
            var x = t[club] ?? ClubRij(club: club)
            x.gs += 1; x.dv += voor; x.dt += tegen
            if voor > tegen { x.w += 1; x.pts += 3; x.vorm.append("W") }
            else if voor < tegen { x.v += 1; x.vorm.append("V") }
            else { x.g += 1; x.pts += 1; x.vorm.append("G") }
            if isLive { x.live = true }
            t[club] = x
        }
        for x in alle {
            if soort != .uit { tel(x.m.home, x.h, x.a, x.live) }
            if soort != .thuis { tel(x.m.away, x.a, x.h, x.live) }
        }
        var rijen = Array(t.values)
        rijen.sort { a, b in
            if a.pts != b.pts { return a.pts > b.pts }
            if a.gs != b.gs { return a.gs < b.gs }
            if a.saldo != b.saldo { return a.saldo > b.saldo }
            if a.dv != b.dv { return a.dv > b.dv }
            return a.club.localizedStandardCompare(b.club) == .orderedAscending
        }
        for i in rijen.indices { rijen[i].pos = i + 1 }
        return rijen
    }

    func laatsteRondeMetUitslag() -> Int { rondeNummers.filter(rondeHeeftUitslag).last ?? 0 }

    // MARK: - Topscorers (`season/topscorers`)

    struct Topscorer: Identifiable, Sendable {
        var id: String { naam + "|" + club }
        let naam: String
        let club: String
        let goals: Int
        let assists: Int
        var plek = 0
    }

    var topscorers: [Topscorer] {
        let lijst = seizoen["topscorers"]?["list"] as? [[String: Any]] ?? []
        var uit: [Topscorer] = lijst.map {
            Topscorer(naam: $0["name"] as? String ?? "", club: $0["club"] as? String ?? "",
                      goals: ($0["goals"] as? NSNumber)?.intValue ?? 0,
                      assists: ($0["assists"] as? NSNumber)?.intValue ?? 0)
        }
        // plek: zelfde aantal goals én assists = zelfde plek (`topRank`)
        for i in uit.indices {
            let x = uit[i]
            uit[i].plek = (uit.firstIndex { $0.goals == x.goals && $0.assists == x.assists } ?? i) + 1
        }
        return uit
    }

    var topscorersBijgewerkt: String {
        seizoen["topscorers"]?["asOf"] as? String ?? ""
    }

    /// Wie van ons voorspelde deze speler als topscorer (volledige naam, of alleen de achternaam).
    func voorspeldDoor(_ naam: String) -> [String] {
        let achter: (String) -> String = { norm($0.split(separator: " ").last.map(String.init) ?? "") }
        return spelers.filter { p in
            guard let t = extras[p]?["topscorer"] as? String, !t.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
            return zelfdeNaam(t, naam) || (!t.trimmingCharacters(in: .whitespaces).contains(" ") && achter(t) == achter(naam))
        }
    }

    // MARK: - Extra voorspellingen (`extras/<naam>`, `season/final`)

    func eindstandVoorspelling(_ p: String) -> [String] { extras[p]?["standing"] as? [String] ?? [] }
    func topscorerVoorspelling(_ p: String) -> String { extras[p]?["topscorer"] as? String ?? "" }

    var heeftEindstand: Bool {
        let f = finale ?? [:]
        return (f["standing"] as? [String] ?? []).contains { !$0.isEmpty } || !(f["topscorer"] as? String ?? "").isEmpty
    }

    /// Volgorde om de eindstand-voorspelling mee te vergelijken: de echte eindstand, anders de stand van nu
    /// (leeg zolang er nog geen uitslagen zijn).
    func extraVergelijkVolgorde() -> [String] {
        if heeftEindstand { return finale?["standing"] as? [String] ?? [] }
        if laatsteRondeMetUitslag() > 0 { return competitieStand(live: false).map(\.club) }
        return []
    }

    /// De topscorer(s) van nu (meeste goals, minstens één).
    func topscorerLeiders() -> [Topscorer] {
        let l = topscorers
        let maxG = l.map(\.goals).max() ?? 0
        return maxG > 0 ? l.filter { $0.goals == maxG } : []
    }

    /// Extra punten (eindstand + topscorer) zoals ze nu zouden zijn, of definitief als de eindstand er is (`vExtra` → `proj`).
    func extraProjectie(_ p: String) -> Int {
        var t = Self.eindstandPunten(eindstandVoorspelling(p), extraVergelijkVolgorde())
        if heeftEindstand {
            let echt = finale?["topscorer"] as? String ?? ""
            if !echt.isEmpty && zelfdeNaam(topscorerVoorspelling(p), echt) { t += 30 }
        } else if topscorerLeiders().contains(where: { voorspeldDoor($0.naam).contains(p) }) {
            t += 30
        }
        return t
    }

    func heeftExtraIngevuld(_ p: String) -> Bool {
        !topscorerVoorspelling(p).isEmpty || eindstandVoorspelling(p).contains { !$0.isEmpty }
    }

    /// Punten voor één regel van de eindstand (`rowPts`): kampioen 30, juiste plek 10, één ernaast 6, twee ernaast 2.
    static func regelPunten(_ voorspeld: [String], _ volgorde: [String], _ i: Int) -> Int? {
        guard i < voorspeld.count, !voorspeld[i].isEmpty, let q = volgorde.firstIndex(of: voorspeld[i]) else { return nil }
        let d = abs(q - i)
        return d == 0 ? (q == 0 ? 30 : 10) : d == 1 ? 6 : d == 2 ? 2 : 0
    }

    /// Punten voor de hele eindstand (`standingPts`).
    static func eindstandPunten(_ voorspeld: [String], _ volgorde: [String]) -> Int {
        var t = 0
        for (i, club) in volgorde.enumerated() where !club.isEmpty {
            guard let q = voorspeld.firstIndex(of: club) else { continue }
            let d = abs(q - i)
            if d == 0 { t += i == 0 ? 30 : 10 } else if d == 1 { t += 6 } else if d == 2 { t += 2 }
        }
        return t
    }
}

/// Naam vergelijken zonder accenten, hoofdletters en dubbele spaties (`norm` in de webapp).
func norm(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive], locale: nil)
        .split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
}

func zelfdeNaam(_ a: String, _ b: String) -> Bool {
    let x = norm(a), y = norm(b)
    return !x.isEmpty && x == y
}
