import Foundation

/// Rondeoverzicht om te delen in de groepsapp (`recapData`/`recapCanvas` in de webapp).
extension PouleData {
    struct RondePlaatje: Sendable {
        struct Rij: Sendable { let p: String; let pts: Int; let exact: Int }
        struct BesteGroep: Sendable {
            let namen: [String]
            let score: String
            let wedstrijd: String
            let pts: Int
            let waarom: String
        }
        struct Stijger: Sendable { let p: String; let van: Int; let naar: Int }

        let r: Int
        let datum: String
        let klaar: Bool
        let rijen: [Rij]
        let top: Int
        let winnaars: [String]
        let beste: [BesteGroep]
        let meerBeste: Int
        let stijgers: [Stijger]
        let stijging: Int
        let stand: [StandRij]
    }

    /// Waarom zoveel punten: "exacte uitslag + 1 doelpuntenmaker" (`why`).
    nonisolated static func waaromTekst(_ c: PouleKern.Uitkomst) -> String {
        let sc = c.hitH && c.hitA ? "beide doelpuntenmakers" : (c.hitH || c.hitA) ? "1 doelpuntenmaker" : ""
        return c.cat.lowercased() + (sc.isEmpty ? "" : " + \(sc)")
    }

    /// "Piet, Klaas en Jan".
    nonisolated static func enLijst(_ a: [String]) -> String {
        guard let laatste = a.last else { return "" }
        return a.count == 1 ? laatste : a.dropLast().joined(separator: ", ") + " en " + laatste
    }

    func rondePlaatje(_ r: Int) -> RondePlaatje {
        let ms = wedstrijden(r)
        let gespeeld = ms.filter { parseScore($0.result) != nil }
        var exact: [String: Int] = [:]
        var beste: [(p: String, m: Wedstrijd, c: PouleKern.Uitkomst, s: String)] = []
        for m in gespeeld {
            for p in spelers {
                guard let s = voorspelling(r, p)?.scores[m.id], !s.isEmpty, let c = punten(r, m, p, live: false) else { continue }
                if c.perfect { exact[p, default: 0] += 1 }
                if beste.isEmpty || c.pts > beste[0].c.pts {
                    beste = [(p, m, c, s)]
                } else if c.pts == beste[0].c.pts {
                    beste.append((p, m, c, s))
                }
            }
        }
        if (beste.first?.c.pts ?? 0) <= 0 { beste = [] }
        var rijen = spelers.map { RondePlaatje.Rij(p: $0, pts: rondePunten(r, $0, live: false), exact: exact[$0] ?? 0) }
        rijen.sort { a, b in a.pts != b.pts ? a.pts > b.pts : a.p.compare(b.p) == .orderedAscending }
        let top = rijen.first?.pts ?? 0
        let winnaars = rijen.filter { $0.pts == top && $0.pts > 0 }.map(\.p)

        // beste voorspellingen per wedstrijd; eerst waar het het minst vaak lukte
        let volgorde = Dictionary(uniqueKeysWithValues: ms.enumerated().map { ($0.element.id, $0.offset) })
        var perWedstrijd: [String: [(p: String, m: Wedstrijd, c: PouleKern.Uitkomst, s: String)]] = [:]
        for x in beste { perWedstrijd[x.m.id, default: []].append(x) }
        let groepen = perWedstrijd.values.sorted { a, b in
            a.count != b.count ? a.count < b.count : (volgorde[a[0].m.id] ?? 0) < (volgorde[b[0].m.id] ?? 0)
        }
        let getoond = groepen.prefix(3).map { g in
            RondePlaatje.BesteGroep(namen: g.map { naam($0.p) }, score: g[0].s, wedstrijd: "\(g[0].m.home) – \(g[0].m.away)",
                                    pts: g[0].c.pts, waarom: Self.waaromTekst(g[0].c))
        }

        // stijgers in het klassement ten opzichte van de vorige ronde
        let nu = stand(tot: r, extras: false)
        var stijgers: [RondePlaatje.Stijger] = []
        var stijging = 0
        if let vorige = rondeNummers.filter({ $0 < r }).last {
            let oud = Dictionary(uniqueKeysWithValues: stand(tot: vorige, extras: false).map { ($0.p, $0.rank) })
            for x in nu {
                guard let o = oud[x.p] else { continue }
                let d = o - x.rank
                if d > stijging { stijging = d; stijgers = [] }
                if d > 0 && d == stijging { stijgers.append(.init(p: x.p, van: o, naar: x.rank)) }
            }
            stijgers.sort { $0.naar < $1.naar }
        }
        let datum: String = {
            guard let a = ms.first, let b = ms.last else { return "" }
            return a.date == b.date ? Tijd.datumKort(a.date) : "\(Tijd.datumKort(a.date)) – \(Tijd.datumKort(b.date))"
        }()
        return RondePlaatje(r: r, datum: datum, klaar: gespeeld.count == ms.count, rijen: rijen, top: top, winnaars: winnaars,
                            beste: getoond, meerBeste: max(0, groepen.count - getoond.count), stijgers: stijgers,
                            stijging: stijging, stand: Array(nu.prefix(3)))
    }
}
