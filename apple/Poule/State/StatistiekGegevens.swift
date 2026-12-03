import Foundation

/// Statistieken en weetjes (`statsData0`, `rankHistory`, `statsExtra` in de webapp).
/// Alleen bevestigde uitslagen tellen mee (geen live standen).
extension PouleData {
    struct SpelerStat: Sendable {
        var n = 0, exact = 0, toto = 0, gelijk = 0, goals = 0, wvdd = 0, solo = 0
        var club: [String: (pts: Int, n: Int)] = [:]
        var beste: (r: Int, v: Int)?
        var slechtste: (r: Int, v: Int)?
        var lieveling: ClubGemiddelde?
        var hekel: ClubGemiddelde?

        var totoProcent: Int { n > 0 ? Int((Double(toto) / Double(n) * 100).rounded()) : 0 }
    }

    struct ClubGemiddelde: Sendable {
        let club: String
        let gem: Double
        let n: Int
    }

    struct WedstrijdGemiddelde: Sendable {
        let r: Int
        let m: Wedstrijd
        let gem: Double
    }

    struct Statistieken: Sendable {
        var spelers: [String: SpelerStat] = [:]
        var aantal = 0                       // wedstrijden met een uitslag
        var meestVoorspeld: [(String, Int)] = []
        var meestUitgekomen: [(String, Int)] = []
        var voorspeldThuis = 0.0
        var echtThuis = 0.0
        var moeilijkst: WedstrijdGemiddelde?
        var makkelijkst: WedstrijdGemiddelde?
    }

    func statistieken() -> Statistieken {
        var S = Statistieken()
        for p in spelers { S.spelers[p] = SpelerStat() }
        var gedaan: [(Int, Wedstrijd)] = []
        for r in rondeNummers {
            for m in wedstrijden(r) where parseScore(m.result) != nil { gedaan.append((r, m)) }
        }
        S.aantal = gedaan.count
        var voorspeld: [String: Int] = [:], uitgekomen: [String: Int] = [:]
        var vH = 0, vN = 0, eH = 0
        var gemiddelden: [WedstrijdGemiddelde] = []
        for (r, m) in gedaan {
            guard let res = parseScore(m.result) else { continue }
            uitgekomen[m.result, default: 0] += 1
            if res.0 > res.1 { eH += 1 }
            var tot = 0, cnt = 0
            var goed: [String] = []
            for p in spelers {
                guard let ps = parseScore(voorspelling(r, p)?.scores[m.id]), let c = punten(r, m, p, live: false),
                      var q = S.spelers[p] else { continue }
                q.n += 1; cnt += 1; tot += c.pts
                if c.perfect { q.exact += 1 }
                if teken(ps) == teken(res) { q.toto += 1; goed.append(p) }
                if ps.0 == ps.1 { q.gelijk += 1 }
                q.goals += ps.0 + ps.1
                if m.isWvdD { q.wvdd += c.pts }
                for t in [m.home, m.away] {
                    let k = q.club[t] ?? (0, 0)
                    q.club[t] = (k.pts + c.pts, k.n + 1)
                }
                S.spelers[p] = q
                voorspeld["\(ps.0)-\(ps.1)", default: 0] += 1
                vN += 1
                if ps.0 > ps.1 { vH += 1 }
            }
            if goed.count == 1 && cnt >= 4 { S.spelers[goed[0]]?.solo += 1 }
            if cnt >= 4 { gemiddelden.append(WedstrijdGemiddelde(r: r, m: m, gem: Double(tot) / Double(cnt))) }
        }
        for p in spelers {
            guard var q = S.spelers[p] else { continue }
            for r in rondeNummers where rondeHeeftUitslag(r) {
                let v = rondePunten(r, p, live: false)
                if q.beste == nil || v > q.beste!.v { q.beste = (r, v) }
                if q.slechtste == nil || v < q.slechtste!.v { q.slechtste = (r, v) }
            }
            var cl: [ClubGemiddelde] = q.club.filter { $0.value.n >= 3 }
                .map { ClubGemiddelde(club: $0.key, gem: Double($0.value.pts) / Double($0.value.n), n: $0.value.n) }
            cl.sort { a, b in
                if a.gem != b.gem { return a.gem > b.gem }
                if a.n != b.n { return a.n > b.n }
                return a.club < b.club
            }
            q.lieveling = cl.first
            q.hekel = cl.count > 1 ? cl.last : nil
            S.spelers[p] = q
        }
        S.meestVoorspeld = top3(voorspeld)
        S.meestUitgekomen = top3(uitgekomen)
        S.voorspeldThuis = vN > 0 ? Double(vH) / Double(vN) : 0
        S.echtThuis = gedaan.isEmpty ? 0 : Double(eH) / Double(gedaan.count)
        // stabiel sorteren (zoals Array.sort in JavaScript): bij gelijk gemiddelde blijft de volgorde van het programma
        let gesorteerd = gemiddelden.enumerated().sorted { a, b in
            a.element.gem != b.element.gem ? a.element.gem < b.element.gem : a.offset < b.offset
        }.map(\.element)
        S.moeilijkst = gesorteerd.first
        S.makkelijkst = gesorteerd.last
        return S
    }

    private func teken(_ x: (Int, Int)) -> Int { x.0 > x.1 ? 1 : (x.0 < x.1 ? -1 : 0) }

    private func top3(_ d: [String: Int]) -> [(String, Int)] {
        // zoals Object.entries(..).sort((a,b)=>b[1]-a[1]): bij gelijk aantal de volgorde waarin ze voorkwamen;
        // die kennen we hier niet, dus dan op uitslag
        Array(d.sorted { a, b in a.value != b.value ? a.value > b.value : a.key < b.key }.prefix(3)).map { ($0.key, $0.value) }
    }

    // MARK: - Verloop (`rankHistory`)

    struct VerloopPunt: Identifiable, Sendable {
        var id: String { p + "|\(r)" }
        let p: String
        let r: Int
        let plek: Int
        let pts: Int
    }

    func verloop() -> [VerloopPunt] {
        var uit: [VerloopPunt] = []
        for r in rondeNummers where rondeHeeftUitslag(r) {
            for x in stand(tot: r, extras: false) { uit.append(VerloopPunt(p: x.p, r: r, plek: x.rank, pts: x.pts)) }
        }
        return uit
    }

    // MARK: - Extra weetjes (`statsExtra`), vanaf 4 complete rondes

    struct Weetje: Identifiable, Sendable {
        var id: String { titel }
        let titel: String
        let p: String
        let tekst: String
    }

    func extraWeetjes() -> [Weetje] {
        let rs = rondeNummers.filter { r in
            let ms = wedstrijden(r)
            return !ms.isEmpty && ms.allSatisfy { parseScore($0.result) != nil }
        }
        guard rs.count >= 4, !spelers.isEmpty else { return [] }
        var X: [Weetje] = []
        var rp: [String: [Int]] = [:]
        for p in spelers { rp[p] = rs.map { rondePunten($0, p, live: false) } }
        func gem(_ a: [Int]) -> Double { a.isEmpty ? 0 : Double(a.reduce(0, +)) / Double(a.count) }
        func sd(_ a: [Int]) -> Double {
            let m = gem(a)
            let v = a.reduce(0.0) { $0 + (Double($1) - m) * (Double($1) - m) } / Double(max(a.count, 1))
            return v.squareRoot()
        }
        let con = spelers.map { p in (p, sd(rp[p] ?? []), gem(rp[p] ?? [])) }
            .enumerated().min { a, b in a.element.1 != b.element.1 ? a.element.1 < b.element.1 : a.offset < b.offset }!.element
        X.append(Weetje(titel: "Meest constant", p: con.0,
                        tekst: "rondes wijken gemiddeld maar \(komma(con.1)) punten af van zijn gemiddelde (\(komma(con.2)))"))
        let vorm = spelers.map { p in (p, (rp[p] ?? []).suffix(3).reduce(0, +)) }
            .enumerated().max { a, b in a.element.1 != b.element.1 ? a.element.1 < b.element.1 : a.offset > b.offset }!.element
        X.append(Weetje(titel: "In vorm", p: vorm.0, tekst: "\(vorm.1) punten in de laatste 3 rondes"))
        // thuis- en uitspecialist: punten voor de uitslag (zonder bonus) bij thuis- en uitwinsten
        var T: [String: [String: (n: Int, pts: Int)]] = ["h": [:], "a": [:]]
        for r in rs {
            for m in wedstrijden(r) {
                guard let x = parseScore(m.result), x.0 != x.1 else { continue }
                let k = x.0 > x.1 ? "h" : "a"
                for p in spelers {
                    guard parseScore(voorspelling(r, p)?.scores[m.id]) != nil, let c = punten(r, m, p, live: false) else { continue }
                    let o = T[k]?[p] ?? (0, 0)
                    T[k]?[p] = (o.n + 1, o.pts + c.base)
                }
            }
        }
        for (k, lab, wat) in [("h", "Thuisspecialist", "bij thuiswinsten"), ("a", "Uitspecialist", "bij uitwinsten")] {
            let kand = spelers.enumerated().compactMap { i, p -> (Int, String, Double)? in
                guard let o = T[k]?[p], o.n >= 5 else { return nil }
                return (i, p, Double(o.pts) / Double(o.n))
            }
            if let b = kand.max(by: { a, b in a.2 != b.2 ? a.2 < b.2 : a.0 > b.0 }) {
                X.append(Weetje(titel: lab, p: b.1, tekst: "gemiddeld \(komma(b.2)) punten per wedstrijd \(wat)"))
            }
        }
        return X
    }
}

/// 3,4 (één decimaal, Nederlandse komma), zoals `fmt1` in de webapp.
func komma(_ x: Double) -> String {
    String(format: "%.1f", (x * 10).rounded() / 10).replacingOccurrences(of: ".", with: ",")
}
