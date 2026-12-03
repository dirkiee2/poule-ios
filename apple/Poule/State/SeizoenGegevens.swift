import Foundation

/// "Jouw seizoen" (`wrHalf`/`wrAvail`/`wrData`/`wrTitel`/`wrClaude`/`wrZin` in de webapp): het seizoensoverzicht
/// per deelnemer, na de eerste seizoenshelft en na de laatste ronde.
extension PouleData {
    struct RondeScore: Sendable {
        let r: Int
        let v: Int
        let winst: Bool
    }

    struct Mooiste: Sendable {
        let r: Int
        let m: Wedstrijd
        let uitslag: (Int, Int)
        let ook: Int
    }

    struct Lieveling: Sendable {
        let uitslag: String
        let n: Int
        let raak: Int
    }

    struct ClubGem: Sendable {
        let club: String
        let gem: Double
    }

    struct Maat: Sendable {
        let q: String
        let n: Int
        let zelfde: Int
        let anders: Int
    }

    struct SeizoenGeluk: Sendable {
        let netto: Int
        let groot: GelukItem?
    }

    struct JouwSeizoen: Sendable {
        let p: String
        let tot: Int
        let rondes: [Int]
        let pts: Int
        let plek: Int
        let winsten: Int
        let pad: [Int]
        let beste: RondeScore?
        let top3: [RondeScore]
        let n: Int
        let exact: Int
        let mooiste: Mooiste?
        let gemGoals: Double
        let gelijk: Int
        let lieveling: Lieveling?
        let lief: ClubGem?
        let hekel: ClubGem?
        let geluk: SeizoenGeluk?
        let tweeling: Maat?
        let tegenpool: Maat?
    }

    struct Citaat: Sendable {
        let t: String
        let r: Int
        let bron: String
    }

    static let seizoenNaam = ["half": "Jouw eerste seizoenshelft", "eind": "Jouw seizoen"]

    /// Halverwege = de middelste ronde (34 rondes → ronde 17), zoals de seizoensprijzen.
    func seizoenHelft() -> Int {
        let n = rondeNummers
        guard !n.isEmpty else { return 0 }
        return n[max(0, n.count / 2 - 1)]
    }

    private func seizoenRondeAf(_ r: Int) -> Bool {
        let ms = wedstrijden(r).filter { !Tijd.uitgesteld($0) }
        return !ms.isEmpty && ms.allSatisfy { parseScore($0.result) != nil }
    }

    /// `wrAvail`: welke versie er is (eind gaat voor half).
    func seizoenBeschikbaar() -> (soort: String, tot: Int)? {
        let n = rondeNummers
        guard let max = n.last else { return nil }
        if seizoenRondeAf(max) { return ("eind", max) }
        let h = seizoenHelft()
        if n.filter({ $0 <= h }).allSatisfy({ seizoenRondeAf($0) }) { return ("half", h) }
        return nil
    }

    /// Kaart op Thuis: de tussenversie tot drie rondes na de helft, de eindversie blijft staan.
    func seizoenVoorThuis() -> (soort: String, tot: Int)? {
        guard let a = seizoenBeschikbaar() else { return nil }
        if a.soort == "half" && laatsteAfgeslotenRonde() > a.tot + 3 { return nil }
        return a
    }

    func jouwSeizoen(_ p: String, tot: Int) -> JouwSeizoen {
        let N = spelers.count
        let rs = rondeNummers.filter { r in r <= tot && wedstrijden(r).contains { parseScore($0.result) != nil } }
        let rk = stand(tot: tot, extras: false)
        let mijn = rk.first { $0.p == p }
        let pad: [Int] = rs.map { r in stand(tot: r, extras: false).first { $0.p == p }?.rank ?? N }
        let scores: [RondeScore] = rs.map { r in
            RondeScore(r: r, v: rondePunten(r, p, live: false), winst: rondeWinnaars(r).contains(p))
        }
        var beste: RondeScore?
        for s in scores where beste == nil || s.v > beste!.v { beste = s }
        let top3 = Array(scores.enumerated().sorted { x, y in
            x.element.v != y.element.v ? x.element.v > y.element.v : x.element.r < y.element.r
        }.map(\.element).prefix(3))

        func teken(_ s: (Int, Int)) -> Int { s.0 > s.1 ? 1 : (s.0 < s.1 ? -1 : 0) }
        var n = 0, exact = 0, goals = 0, gelijk = 0
        var mooiste: Mooiste?
        var freqVolgorde: [String] = []
        var freq: [String: (n: Int, raak: Int)] = [:]
        var clubVolgorde: [String] = []
        var club: [String: (n: Int, pts: Int)] = [:]
        var maten: [String: (n: Int, zelfde: Int, anders: Int)] = [:]
        for r in rs {
            for m in wedstrijden(r) {
                guard let res = parseScore(m.result), let ps = parseScore(voorspelling(r, p)?.scores[m.id]) else { continue }
                n += 1
                goals += ps.0 + ps.1
                if ps.0 == ps.1 { gelijk += 1 }
                let k = "\(ps.0)-\(ps.1)"
                let raak = ps.0 == res.0 && ps.1 == res.1
                if freq[k] == nil { freqVolgorde.append(k); freq[k] = (0, 0) }
                freq[k]!.n += 1
                if raak { freq[k]!.raak += 1 }
                let pts = punten(r, m, p, live: false)?.pts ?? 0
                for t in [m.home, m.away] {
                    if club[t] == nil { clubVolgorde.append(t); club[t] = (0, 0) }
                    club[t]!.n += 1
                    club[t]!.pts += pts
                }
                let anderen: [(String, (Int, Int))] = spelers.filter { $0 != p }.compactMap { q in
                    parseScore(voorspelling(r, q)?.scores[m.id]).map { (q, $0) }
                }
                for (q, v) in anderen {
                    var o = maten[q] ?? (0, 0, 0)
                    o.n += 1
                    if v.0 == ps.0 && v.1 == ps.1 { o.zelfde += 1 }
                    if teken(v) != teken(ps) { o.anders += 1 }
                    maten[q] = o
                }
                if raak {
                    exact += 1
                    let ook = anderen.filter { $0.1.0 == res.0 && $0.1.1 == res.1 }.count
                    if let t = mooiste {
                        if ook < t.ook || (ook == t.ook && res.0 + res.1 > t.uitslag.0 + t.uitslag.1) {
                            mooiste = Mooiste(r: r, m: m, uitslag: res, ook: ook)
                        }
                    } else {
                        mooiste = Mooiste(r: r, m: m, uitslag: res, ook: ook)
                    }
                }
            }
        }
        let fk = freqVolgorde.enumerated().sorted { x, y in
            let a = freq[x.element]!, b = freq[y.element]!
            if a.n != b.n { return a.n > b.n }
            if a.raak != b.raak { return a.raak > b.raak }
            return x.offset < y.offset
        }.first?.element
        let cl: [ClubGem] = clubVolgorde.enumerated()
            .filter { (club[$0.element]?.n ?? 0) >= 3 }
            .map { (i: $0.offset, c: ClubGem(club: $0.element, gem: Double(club[$0.element]!.pts) / Double(club[$0.element]!.n))) }
            .sorted { x, y in x.c.gem != y.c.gem ? x.c.gem > y.c.gem : x.i < y.i }
            .map { $0.c }

        let G = geluk()
        var gl: SeizoenGeluk?
        if G.gebruikt > 0 {
            let its = (G.spelers[p]?.items ?? []).filter { $0.r <= tot }
            let groot = its.filter { $0.netto != 0 }.sorted { x, y in
                abs(x.netto) != abs(y.netto) ? abs(x.netto) > abs(y.netto) : x.r > y.r
            }.first
            gl = SeizoenGeluk(netto: its.reduce(0) { $0 + $1.netto }, groot: groot)
        }

        let ms: [Maat] = spelers.filter { $0 != p }.compactMap { q in
            guard let o = maten[q], o.n >= 5 else { return nil }
            return Maat(q: q, n: o.n, zelfde: o.zelfde, anders: o.anders)
        }
        let tweeling = ms.enumerated().sorted { x, y in
            let a = x.element, b = y.element
            if a.zelfde != b.zelfde { return a.zelfde > b.zelfde }
            let fa = Double(a.zelfde) / Double(a.n), fb = Double(b.zelfde) / Double(b.n)
            if fa != fb { return fa > fb }
            return x.offset < y.offset
        }.first?.element
        let tegenpool = ms.enumerated().filter { $0.element.q != tweeling?.q }.sorted { x, y in
            let fa = Double(x.element.anders) / Double(x.element.n), fb = Double(y.element.anders) / Double(y.element.n)
            return fa != fb ? fa > fb : x.offset < y.offset
        }.first?.element

        return JouwSeizoen(p: p, tot: tot, rondes: rs, pts: mijn?.pts ?? 0, plek: mijn?.rank ?? N, winsten: mijn?.medals ?? 0,
                           pad: pad, beste: beste, top3: top3, n: n, exact: exact, mooiste: mooiste,
                           gemGoals: n > 0 ? Double(goals) / Double(n) : 0, gelijk: gelijk,
                           lieveling: fk.map { Lieveling(uitslag: $0, n: freq[$0]!.n, raak: freq[$0]!.raak) },
                           lief: cl.first, hekel: cl.count > 1 ? cl.last : nil, geluk: gl,
                           tweeling: tweeling, tegenpool: tegenpool)
    }

    /// `wrTitel`: de eerste titel waarin deze deelnemer (gedeeld) de beste is.
    func seizoenTitel(_ p: String, tot: Int) -> String {
        var alle: [String: JouwSeizoen] = [:]
        for q in spelers { alle[q] = jouwSeizoen(q, tot: tot) }
        typealias Maatstaf = (JouwSeizoen) -> Double?
        let titels: [(String, Maatstaf, Bool)] = [
            ("De Koploper", { $0.plek == 1 ? 1 : 0 }, false),
            ("Het Orakel", { Double($0.exact) }, false),
            ("De Rondekoning", { Double($0.winsten) }, false),
            ("De Gelukzak", { $0.geluk.map { Double($0.netto) } }, false),
            ("De Optimist", { $0.n > 0 ? $0.gemGoals : nil }, false),
            ("Het Slot op de Deur", { $0.n > 0 ? $0.gemGoals : nil }, true),
            ("De Gelijkspelkoning", { Double($0.gelijk) }, false),
            ("De Pechvogel", { $0.geluk.map { Double($0.netto) } }, true),
        ]
        guard let mijn = alle[p] else { return "De Volhouder" }
        for (titel, f, laag) in titels {
            guard let v = f(mijn) else { continue }
            if !laag && v == 0 { continue }
            let waarden = spelers.compactMap { alle[$0].flatMap(f) }
            guard let grens = laag ? waarden.min() : waarden.max() else { continue }
            if v == grens { return titel }
        }
        return "De Volhouder"
    }

    /// `wrClaude`: leukste plaagstoot en mooiste compliment, gekozen door Claude bij de seizoensprijzen.
    func seizoenClaude(_ p: String, soort: String) -> (plaag: Citaat?, compliment: Citaat?) {
        let c = (seizoen[Self.prijzenId(soort)]?["claude"] as? [String: Any])?[p] as? [String: Any]
        func citaat(_ x: Any?) -> Citaat? {
            guard let d = x as? [String: Any], let t = d["t"] as? String, !t.isEmpty else { return nil }
            return Citaat(t: t, r: (d["r"] as? NSNumber)?.intValue ?? 0, bron: d["bron"] as? String ?? "terugblik")
        }
        return (citaat(c?["roast"]), citaat(c?["compliment"]))
    }

    /// `wrZin`: de persoonlijke zin op het slotscherm.
    func seizoenZin(_ p: String, soort: String) -> String {
        ((seizoen[Self.prijzenId(soort)]?["zinnen"] as? [String: Any])?[p] as? String) ?? ""
    }
}
