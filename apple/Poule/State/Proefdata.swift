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
                let n = voornamen[t % voornamen.count] + " " + achternamen[(t / 7) % achternamen.count]
                if gebruikt.insert(n).inserted { return n }
            }
        }
        let groepen = [("Keepers", 2), ("Verdedigers", 5), ("Middenvelders", 5), ("Aanvallers", 4)]
        return groepen.map { g, n in (g, (0..<n).map { _ in naam() }.sorted { PouleData.achternaamSleutel($0) < PouleData.achternaamSleutel($1) }) }
    }

    private static func uitslag(_ sleutel: String) -> (Int, Int) {
        let t = toeval(sleutel)
        let kansen = [0, 1, 1, 1, 2, 2, 2, 3, 3, 4]
        return (kansen[t % 10], kansen[(t / 10) % 10] > 2 ? kansen[(t / 100) % 10] / 2 : kansen[(t / 10) % 10])
    }

    static func vul(_ data: PouleData) {
        let nu = Tijd.nuMs()
        let kwartier = 15 * 60e3
        let basis = (nu / kwartier).rounded(.down) * kwartier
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

        // ronde 8: vorige week, helemaal gespeeld
        let r8 = (1...9).map { nr in gespeeld(wedstrijd(8, nr, aftrap: basis - 7 * 864e5 - Double(nr % 3) * 2 * 3600e3, wvdd: nr == 5)) }
        // ronde 9: twee gespeeld, twee live, vijf nog open (de Wedstrijd van de Dag morgen)
        var r9: [Wedstrijd] = []
        r9 += (1...2).map { gespeeld(wedstrijd(9, $0, aftrap: basis - 3 * 3600e3)) }
        r9 += (3...4).map { wedstrijd(9, $0, aftrap: basis - (($0 == 3) ? 30 : 75) * 60e3) }
        r9 += (5...6).map { wedstrijd(9, $0, aftrap: basis + 3 * 3600e3) }
        r9 += (7...9).map { wedstrijd(9, $0, aftrap: basis + 26 * 3600e3, wvdd: $0 == 8) }
        // ronde 10: volgende week
        let r10 = (1...9).map { wedstrijd(10, $0, aftrap: basis + 7 * 864e5 + Double($0 % 2) * 3 * 3600e3, wvdd: $0 == 2) }

        for (r, ms) in [(8, r8), (9, r9), (10, r10)] {
            var ko: [String: Double] = [:]
            for m in ms { ko[m.id] = Tijd.aftrap(m) }
            rondes[r] = Ronde(round: r, matches: ms, kickoffs: ko)
        }

        // live: wedstrijd 3 in de eerste helft (1-0), wedstrijd 4 in de rust (1-1)
        let m3 = r9[2], m4 = r9[3]
        let maker3 = selecties[slug(m3.home)]?[3].namen.first ?? ""
        liveFs[m3.id] = ["score": "1-0", "st": 2, "stage": 12, "dd": (nu - 30 * 60e3) / 1000,
                         "ev": [["k": "goal", "s": "h", "p": maker3, "m": "21"]]]
        liveFs[m4.id] = ["score": "1-1", "st": 2, "stage": 38,
                         "ev": [["k": "goal", "s": "a", "p": selecties[slug(m4.away)]?[3].namen.first ?? "", "m": "12"],
                                ["k": "pen", "s": "h", "p": selecties[slug(m4.home)]?[2].namen.first ?? "", "m": "40"]]]

        // voorspellingen: iedereen alles, behalve de proefspeler (de helft van ronde 9) en twee spelers in ronde 10
        var voorspellingen: [String: Voorspelling] = [:]
        for (r, ms) in [(8, r8), (9, r9), (10, r10)] {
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
                        let h = selecties[slug(m.home)]?[3].namen ?? [], a = selecties[slug(m.away)]?[2].namen ?? []
                        v.sc[m.id] = .init(h: s.0 > 0 ? h[toeval("h" + p) % max(1, h.count)] : "",
                                           a: s.1 > 0 ? a[toeval("a" + p) % max(1, a.count)] : "")
                    }
                }
                if !v.scores.isEmpty { voorspellingen[PouleData.sleutel(r, p)] = v }
            }
        }
        data.vulProef(rondes: rondes, voorspellingen: voorspellingen, selecties: selecties, liveFs: liveFs)
    }
}
