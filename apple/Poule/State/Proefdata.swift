import Foundation

/// Verzonnen gegevens voor de proefmodus (`-pouleProef YES`): schermafbeeldingen in GitHub en uitproberen
/// zonder de echte database. Alles is nep: clubs, spelers en deelnemers ("Speler 1" t/m "Speler 8").
/// Vast toeval, dus elke keer dezelfde uitslagen; de tijden schuiven mee met de klok.
@MainActor
enum Proefdata {
    static let clubs = [
        "FC Duinrand", "SV Polderzon", "VV Kanaalstreek", "SC Meerwijk", "RKSV De Bollen", "FC Lindenhout",
        "VV Zandvoorde", "SV Westerhaven", "Rapid Molenbeek", "AFC Rietland", "HVV Zeezicht", "SC Waterdal",
        "FC Tulpendorp", "VV Stormvogels", "SV Kustwacht", "Excelsior Dijkzicht", "FC Heuvelrand", "VV De Meeuwen",
    ]
    private static let voornamen = ["Daan", "Sem", "Luuk", "Milan", "Jesse", "Thijs", "Bram", "Ruben", "Lars", "Stijn",
                                    "Niels", "Joris", "Tim", "Koen", "Mats", "Gijs", "Wout", "Jelle", "Rick", "Olaf"]
    private static let achternamen = ["de Vries", "Jansen", "Bakker", "Visser", "Smit", "Meijer", "de Boer", "Mulder",
                                      "de Groot", "Bos", "Vos", "Peters", "Hendriks", "van Leeuwen", "Dekker", "Brouwer",
                                      "de Wit", "Dijkstra", "Verhoeven", "Kok", "van Dijk", "Schouten", "Post", "Kuipers"]

    /// Vast toeval: altijd hetzelfde getal voor dezelfde tekst.
    static func toeval(_ s: String) -> Int {
        var h: UInt32 = 2166136261
        for b in s.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
        return Int(h % 100_000)
    }

    static func selectie(_ club: String) -> [(groep: String, namen: [String])] {
        var gebruikt = Set<String>()
        var i = 0
        func naam() -> String {
            while true {
                let t = toeval(club + "#\(i)"); i += 1
                let voor: String = voornamen[t % voornamen.count]
                let achter: String = achternamen[(t / 7) % achternamen.count]
                let n = "\(voor) \(achter)"
                if gebruikt.insert(n).inserted { return n }
            }
        }
        let groepen = [("Keepers", 2), ("Verdedigers", 5), ("Middenvelders", 5), ("Aanvallers", 4)]
        return groepen.map { g, n in (g, (0..<n).map { _ in naam() }.sorted { PouleData.achternaamSleutel($0) < PouleData.achternaamSleutel($1) }) }
    }

    private static func uitslag(_ sleutel: String) -> (Int, Int) {
        let t = toeval(sleutel)
        let kansen: [Int] = [0, 1, 1, 1, 2, 2, 2, 3, 3, 4]
        let thuis: Int = kansen[t % 10]
        let uit1: Int = kansen[(t / 10) % 10]
        let uit: Int = uit1 > 2 ? kansen[(t / 100) % 10] / 2 : uit1
        return (thuis, uit)
    }

    static func vul(_ data: PouleData) {
        let nu: Double = Tijd.nuMs()
        let kwartier: Double = 15 * 60_000
        let basis: Double = (nu / kwartier).rounded(.down) * kwartier
        let uur: Double = 3_600_000
        let dag: Double = 24 * uur
        var rondes: [Int: Ronde] = [:]
        var liveFs: [String: [String: Any]] = [:]
        var selecties: [String: [(groep: String, namen: [String])]] = [:]
        for c in clubs { selecties[slug(c)] = selectie(c) }

        func wedstrijd(_ r: Int, _ nr: Int, aftrap: Double, wvdd: Bool = false) -> Wedstrijd {
            let ploegen = clubs.indices.map { clubs[($0 + r * 5) % clubs.count] }
            return Wedstrijd(id: "\(pad2(r))-\(nr)", nr: nr, home: ploegen[(nr - 1) * 2], away: ploegen[(nr - 1) * 2 + 1],
                             date: Tijd.dag(aftrap), time: Tijd.klok(aftrap), type: wvdd ? "WvdD" : "Normaal")
        }
        func gespeeld(_ m: Wedstrijd) -> Wedstrijd {
            var x = m
            let u = uitslag("uit" + m.id)
            x.result = "\(u.0)-\(u.1)"
            if m.isWvdD {
                x.scorerHome = u.0 > 0 ? (selecties[slug(m.home)]?[3].namen.first ?? "") : ""
                x.scorerAway = u.1 > 0 ? (selecties[slug(m.away)]?[2].namen.first ?? "") : ""
            }
            return x
        }

        // ronde 5 t/m 8: de afgelopen weken, helemaal gespeeld
        var alle: [(Int, [Wedstrijd])] = []
        for r in 5...8 {
            let weken: Double = Double(9 - r) * 7
            let ms: [Wedstrijd] = (1...9).map { (nr: Int) -> Wedstrijd in
                let a: Double = basis - weken * dag - Double(nr % 3) * 2 * uur
                return gespeeld(wedstrijd(r, nr, aftrap: a, wvdd: nr == 5))
            }
            alle.append((r, ms))
        }
        // ronde 9: twee gespeeld, twee live, vijf nog open (de Wedstrijd van de Dag morgen)
        var r9: [Wedstrijd] = []
        for nr in 1...2 { r9.append(gespeeld(wedstrijd(9, nr, aftrap: basis - 3 * uur))) }
        r9.append(wedstrijd(9, 3, aftrap: basis - 30 * 60_000))
        r9.append(wedstrijd(9, 4, aftrap: basis - 75 * 60_000))
        for nr in 5...6 { r9.append(wedstrijd(9, nr, aftrap: basis + 3 * uur)) }
        for nr in 7...9 { r9.append(wedstrijd(9, nr, aftrap: basis + 26 * uur, wvdd: nr == 8)) }
        // ronde 10: volgende week
        let r10: [Wedstrijd] = (1...9).map { (nr: Int) -> Wedstrijd in
            let a: Double = basis + 7 * dag + Double(nr % 2) * 3 * uur
            return wedstrijd(10, nr, aftrap: a, wvdd: nr == 2)
        }

        alle.append((9, r9))
        alle.append((10, r10))
        for (r, ms) in alle {
            var ko: [String: Double] = [:]
            for m in ms { ko[m.id] = Tijd.aftrap(m) }
            rondes[r] = Ronde(round: r, matches: ms, kickoffs: ko)
        }

        // live: wedstrijd 3 in de eerste helft (1-0), wedstrijd 4 in de rust (1-1)
        let m3 = r9[2], m4 = r9[3]
        let maker3: String = selecties[slug(m3.home)]?[3].namen.first ?? ""
        let maker4a: String = selecties[slug(m4.away)]?[3].namen.first ?? ""
        let maker4h: String = selecties[slug(m4.home)]?[2].namen.first ?? ""
        let dd: Double = (nu - 1_800_000) / 1000
        let ev3: [[String: String]] = [["k": "goal", "s": "h", "p": maker3, "m": "21"]]
        let ev4: [[String: String]] = [["k": "goal", "s": "a", "p": maker4a, "m": "12"],
                                       ["k": "pen", "s": "h", "p": maker4h, "m": "40"]]
        var live3: [String: Any] = ["score": "1-0", "st": 2, "stage": 12]
        live3["dd"] = dd
        live3["ev"] = ev3
        var live4: [String: Any] = ["score": "1-1", "st": 2, "stage": 38]
        live4["ev"] = ev4
        liveFs[m3.id] = live3
        liveFs[m4.id] = live4

        // voorspellingen: iedereen alles, behalve de proefspeler (de helft van ronde 9) en twee spelers in ronde 10
        var voorspellingen: [String: Voorspelling] = [:]
        for (r, ms) in alle {
            for (i, p) in data.spelers.enumerated() {
                var v = Voorspelling()
                v.heeftSc = true
                for (j, m) in ms.enumerated() {
                    if r == 10 && i % 3 != 1 { continue }
                    if p == data.ik && r == 9 && j >= 6 { continue }
                    if p == data.ik && r == 10 { continue }
                    let u = uitslag("vs" + m.id + p)
                    // af en toe precies goed
                    let echt = uitslag("uit" + m.id)
                    let s = toeval("exact" + m.id + p) % 5 == 0 ? echt : u
                    v.scores[m.id] = "\(s.0)-\(s.1)"
                    if m.isWvdD {
                        let h: [String] = selecties[slug(m.home)]?[3].namen ?? []
                        let a: [String] = selecties[slug(m.away)]?[2].namen ?? []
                        let mh: String = s.0 > 0 && !h.isEmpty ? h[toeval("h" + p) % h.count] : ""
                        let ma: String = s.1 > 0 && !a.isEmpty ? a[toeval("a" + p) % a.count] : ""
                        v.sc[m.id] = Voorspelling.Makers(h: mh, a: ma)
                    }
                }
                if !v.scores.isEmpty { voorspellingen[PouleData.sleutel(r, p)] = v }
            }
        }
        // verzonnen teksten (in het echt geschreven door Claude in de meldingentaak)
        let r8 = rondes[8]?.matches ?? []
        let r9open = r9.filter { !Tijd.opSlot($0) }
        let terugblik: [String: Any] = [
            "state": "ok",
            "titel": "Doelpuntenfestijn aan de kust",
            "inleiding": ["Een middag vol doelpunten: in ronde 8 viel er gemiddeld bijna drie keer per wedstrijd een treffer.",
                          "Bovenin blijft het spannend; onderin pakten de laatste twee allebei een punt."],
            "poule": ["Twee deelnemers hadden de Wedstrijd van de Dag precies goed. De rest moest het doen met een paar losse punten."],
            "wedstrijden": r8.prefix(3).map { ["id": $0.id, "titel": "\($0.home) houdt stand", "tekst": "Een wedstrijd met twee gezichten, beslist in de slotfase."] },
        ]
        let voorbeschouwing: [String: Any] = [
            "state": "ok",
            "titel": "Alles op scherp voor de Wedstrijd van de Dag",
            "inleiding": ["Deze ronde staat in het teken van de top: de koploper speelt uit bij de nummer drie."],
            "wedstrijden": r9open.prefix(3).map { ["id": $0.id, "titel": "Thuisploeg in vorm", "tekst": "\($0.home) won de laatste drie thuiswedstrijden."] },
        ]
        // topscorerslijst (in het echt van VI.nl) uit de aanvallers en middenvelders van de verzonnen selecties
        var tops: [(naam: String, club: String, g: Int, a: Int)] = []
        for c in clubs {
            let sel = selecties[slug(c)] ?? []
            var namen: [String] = []
            if sel.count > 3 { namen += sel[3].namen }
            if sel.count > 2 { namen += Array(sel[2].namen.prefix(2)) }
            for n in namen {
                let t = toeval("top" + n)
                let g: Int = t % 9
                let a: Int = (t / 9) % 5
                if g + a > 0 { tops.append((n, c, g, a)) }
            }
        }
        tops.sort { x, y in
            if x.g != y.g { return x.g > y.g }
            if x.a != y.a { return x.a > y.a }
            return x.naam < y.naam
        }
        let lijst: [[String: Any]] = tops.map { ["name": $0.naam, "club": $0.club, "goals": $0.g, "assists": $0.a] }
        let topscorers: [String: Any] = ["list": lijst, "asOf": "vandaag", "source": "VI.nl"]
        // extra voorspellingen: eindstand (de clubs in een vaste, per speler andere volgorde) en topscorer
        var extras: [String: [String: Any]] = [:]
        for p in data.spelers {
            let volgorde: [String] = clubs.sorted { toeval(p + $0) < toeval(p + $1) }
            let keuze: String = tops.isEmpty ? "" : tops[toeval("ts" + p) % min(tops.count, 12)].naam
            extras[p] = ["standing": volgorde, "topscorer": keuze]
        }
        data.vulProef(rondes: rondes, voorspellingen: voorspellingen, selecties: selecties, liveFs: liveFs,
                      seizoen: [PouleData.terugblikId(8): terugblik, PouleData.voorbeschouwingId(9): voorbeschouwing,
                                "topscorers": topscorers],
                      extras: extras)
    }
}
