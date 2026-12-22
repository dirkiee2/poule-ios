import Foundation
@preconcurrency import FirebaseFirestore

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
        let halfuur: Double = 30 * 60_000
        let basis: Double = (nu / halfuur).rounded(.down) * halfuur
        let uur: Double = 3_600_000
        let dag: Double = 24 * uur
        /// Dezelfde Nederlandse dag, maar dan op een gewone aftraptijd.
        func op(_ ms: Double, _ tijd: String) -> Double { Tijd.ams(Tijd.dag(ms), tijd) ?? ms }
        /// Over een uur of drie; valt dat in de avond of nacht, dan de eerstvolgende dag om 12:15.
        func straks() -> Double {
            let t = basis + 3 * uur
            let u = Tijd.kalender.component(.hour, from: Date(timeIntervalSince1970: t / 1000))
            if u < 11 { return op(t, "12:15") }
            return u < 21 ? t : op(t + 12 * uur, "12:15")
        }
        let aftrappen = ["18:30", "16:00", "14:30"]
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
                let a: Double = op(basis - weken * dag, aftrappen[nr % 3])
                return gespeeld(wedstrijd(r, nr, aftrap: a, wvdd: nr == 5))
            }
            alle.append((r, ms))
        }
        // ronde 9: twee gespeeld, twee live, vijf nog open (de Wedstrijd van de Dag morgen)
        var r9: [Wedstrijd] = []
        for nr in 1...2 { r9.append(gespeeld(wedstrijd(9, nr, aftrap: basis - 3 * uur))) }
        r9.append(wedstrijd(9, 3, aftrap: basis - 30 * 60_000))
        r9.append(wedstrijd(9, 4, aftrap: basis - 75 * 60_000))
        for nr in 5...6 { r9.append(wedstrijd(9, nr, aftrap: straks())) }
        for nr in 7...9 { r9.append(wedstrijd(9, nr, aftrap: op(basis + 26 * uur, "14:30"), wvdd: nr == 8)) }
        // ronde 10: volgende week
        let r10: [Wedstrijd] = (1...9).map { (nr: Int) -> Wedstrijd in
            let a: Double = op(basis + 7 * dag, nr % 2 == 0 ? "14:30" : "18:00")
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
        let ev3: [[String: String]] = [["k": "goal", "s": "h", "p": maker3, "t": "21'"]]
        let ev4: [[String: String]] = [["k": "goal", "s": "a", "p": maker4a, "t": "12'"],
                                       ["k": "pen", "s": "h", "p": maker4h, "t": "40'"]]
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
        let r8 = rondes[8]?.matches ?? []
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
        // wedstrijdverslagen van ronde 8 (in het echt van VI.nl): doelpunten passend bij de uitslag, een kaart, een wissel
        var verslagen8: [String: Any] = [:]
        for m in r8 {
            guard let u = parseScore(m.result) else { continue }
            let selH = selecties[slug(m.home)] ?? [], selA = selecties[slug(m.away)] ?? []
            var ev: [[String: String]] = []
            var minuten: [(Int, String)] = []
            for i in 0..<u.0 { minuten.append((5 + toeval(m.id + "h\(i)") % 85, "h")) }
            for i in 0..<u.1 { minuten.append((5 + toeval(m.id + "a\(i)") % 85, "a")) }
            minuten.sort { $0.0 < $1.0 }
            for (i, x) in minuten.enumerated() {
                let sel = x.1 == "h" ? selH : selA
                let spits: [String] = sel.count > 3 ? sel[3].namen : []
                let mid: [String] = sel.count > 2 ? sel[2].namen : []
                // af en toe een strafschop of een late goal, voor de luck-index
                let laat = i == minuten.count - 1 && toeval(m.id + "laat") % 2 == 0
                let pen = toeval(m.id + "pen\(i)") % 5 == 0
                var e: [String: String] = ["t": laat ? "88'" : "\(x.0)'", "k": pen ? "pen" : "goal", "s": x.1]
                e["p"] = spits.isEmpty ? "" : spits[(toeval(m.id + "p\(i)")) % spits.count]
                if !mid.isEmpty && i % 2 == 0 { e["x"] = mid[toeval(m.id + "x\(i)") % mid.count] }
                ev.append(e)
            }
            let verdH: [String] = selH.count > 1 ? selH[1].namen : []
            if !verdH.isEmpty { ev.append(["t": "64'", "k": "geel", "s": "h", "p": verdH[0]]) }
            let spitsA: [String] = selA.count > 3 ? selA[3].namen : []
            if spitsA.count > 1 { ev.append(["t": "72'", "k": "wissel", "s": "a", "p": spitsA[spitsA.count - 1], "x": spitsA[0]]) }
            ev.sort { PouleData.Gebeurtenis.minuut($0["t"] ?? "") < PouleData.Gebeurtenis.minuut($1["t"] ?? "") }
            func elftal(_ sel: [(groep: String, namen: [String])]) -> [String: Any] {
                var xi: [[String: Any]] = []
                var bank: [[String: Any]] = []
                let aantallen = [1, 4, 3, 3]
                let posities = ["K", "V", "M", "A"]
                var nr = 1
                for (g, n) in aantallen.enumerated() where g < sel.count {
                    for (j, naam) in sel[g].namen.enumerated() {
                        if j < n { xi.append(["n": naam, "nr": nr, "p": posities[g]]) } else { bank.append(["n": naam, "nr": nr + 11, "p": posities[g]]) }
                        nr += 1
                    }
                }
                return ["xi": xi, "bank": bank, "f": "433"]
            }
            let hulft = u.0 + u.1 > 0 ? "\(min(u.0, 1))-\(min(u.1, 1))" : "0-0"
            let lu: [String: Any] = ["h": elftal(selH), "a": elftal(selA)]
            var vs: [String: Any] = ["state": "klaar", "score": m.result, "ht": hulft]
            vs["ev"] = ev
            vs["lu"] = lu
            verslagen8[m.id] = vs
        }
        // statistieken van Flashscore voor ronde 8 (verzonnen, vast toeval per wedstrijd)
        var statistieken8: [String: Any] = [:]
        for m in r8 where parseScore(m.result) != nil {
            let t = { (k: String, n: Int) in toeval(m.id + k) % n }
            let bal = 35 + t("bal", 31)
            func paar(_ h: Int, _ a: Int) -> [String: Any] { ["h": "\(h)", "a": "\(a)"] }
            let items: [String: Any] = [
                "ballPossession": ["h": "\(bal)%", "a": "\(100 - bal)%", "hv": bal, "av": 100 - bal],
                "totalShots": paar(6 + t("sh", 12), 5 + t("sa", 12)),
                "shotsOnGoal": paar(2 + t("oh", 6), 1 + t("oa", 6)),
                "shotsOffGoal": paar(2 + t("nh", 6), 2 + t("na", 6)),
                "cornerKicks": paar(1 + t("ch", 9), 1 + t("ca", 9)),
                "offsides": paar(t("bh", 4), t("ba", 4)),
                "fouls": paar(6 + t("fh", 10), 6 + t("fa", 10)),
                "yellowCards": paar(t("yh", 4), t("ya", 4)),
                "redCards": paar(0, t("ra", 5) == 0 ? 1 : 0),
                "freeKicks": paar(8 + t("vh", 10), 8 + t("va", 10)),
                "throwIns": paar(14 + t("ih", 12), 14 + t("ia", 12)),
                "expectedGoals": ["h": "1.\(t("xh", 9))\(t("xh2", 9))", "a": "0.\(t("xa", 9))\(t("xa2", 9))", "l": "Verwachte doelpunten (xG)"],
            ]
            statistieken8[m.id] = ["state": "ok", "fs": "proef", "items": items, "done": true]
        }
        // controle met VI.nl: één verschil in de uitslag (voor Beheer)
        let c1 = r9[0]
        let u1 = parseScore(c1.result) ?? (0, 0)
        let item: [String: Any] = ["round": 9, "mid": c1.id, "home": c1.home, "away": c1.away, "kind": "uitslag",
                                   "app": c1.result, "vi": "\(u1.0 + 1)-\(u1.1)", "count": 2, "sig": "proef", "url": ""]
        let controle: [String: Any] = ["items": ["9|\(c1.id)|uitslag": item]]
        // verzonnen nieuws (geen echte berichten of bronnen)
        let nuMs = Tijd.nuMs()
        func bericht(_ i: Int, _ kop: String, _ uur: Double, _ cs: [String]) -> [String: Any] {
            ["id": "proef\(i)", "kop": kop, "sam": "De club bevestigde het nieuws na de training van dinsdag.\nDe trainer verwacht dat het nieuws de selectie rust geeft voor de komende weken.",
             "bron": "Proefomroep", "url": "https://example.com/nieuws/\(i)", "at": nuMs - uur * 3_600_000, "clubs": cs]
        }
        let nieuws: [String: Any] = ["items": [
            bericht(1, "\(clubs[0]) haalt verdediger terug van huurperiode", 3, [clubs[0]]),
            bericht(2, "Trainer \(clubs[1]) tevreden na zege in de derby", 26, [clubs[1], clubs[2]]),
            bericht(3, "Kunstgras bij \(clubs[3]) eindelijk vervangen", 50, [clubs[3]]),
            bericht(4, "Spits \(clubs[0]) maand aan de kant", 80, [clubs[0]]),
            bericht(5, "Tweede Divisie: speeldag verplaatst door bekerwedstrijden", 200, []),
        ]]
        // verzonnen video's bij ronde 8 (zonder echte plaatjes of adressen)
        var videos8: [String: Any] = [:]
        for m in r8.prefix(3) where parseScore(m.result) != nil {
            videos8[m.id] = [
                ["slug": "proef-\(m.id)-samenvatting", "title": "\(m.home) - \(m.away)", "cat": "samenvatting", "lang": false, "len": "3:12", "thumb": ""],
                ["slug": "proef-\(m.id)-lang", "title": "\(m.home) - \(m.away)", "cat": "samenvatting", "lang": true, "len": "9:48", "thumb": ""],
                ["slug": "proef-\(m.id)-interview", "title": "Trainer na afloop", "cat": "interview", "lang": false, "len": "2:05", "thumb": ""],
            ] as [[String: Any]]
        }
        var proefSeizoen: [String: [String: Any]] = [
            PouleData.videoId(8): ["m": videos8],
            "topscorers": topscorers, PouleData.verslagId(8): ["m": verslagen8],
            PouleData.statsId(8): ["m": statistieken8],
            PouleData.nieuwsId: nieuws,
            PouleData.controleId: controle,
        ]
        for (k, v) in PouleData.proefGezondheid() { proefSeizoen[k] = v }
        data.vulProef(rondes: rondes, voorspellingen: voorspellingen, selecties: selecties, liveFs: liveFs,
                      seizoen: proefSeizoen, extras: extras)
        // terugblik, voorbeschouwing, Jouw ronde en prijzen: uitgerekend uit wat hierboven staat
        data.vulProefTeksten(Proefteksten.alles(data))
        // een paar reacties bij ronde 8 (emoji's en opmerkingen)
        let sp = Proef.spelers
        let nuDatum = Date.now
        data.reacties[8] = [
            sp[1]: Reactie(e: ["08-1|\(sp[0])": "🔥", "08-2|\(sp[2])": "🤡"],
                           c: ["08-1": .init(t: "Wat een middag! Die had niemand zien aankomen.", at: nuDatum.addingTimeInterval(-7200))]),
            sp[2]: Reactie(e: ["08-1|\(sp[0])": "🔥", "08-1|\(sp[1])": "😂"],
                           c: ["08-1": .init(t: "Volgende week beter 🙈", at: nuDatum.addingTimeInterval(-3600))]),
            sp[3]: Reactie(e: ["08-1|\(sp[0])": "👏"]),
        ]
        // en bij de wedstrijd die nu bezig is (ronde 9): daar ziet de keurder meteen opmerkingen met "…" (Melden, Verberg)
        data.reacties[9] = [
            sp[4]: Reactie(e: ["09-3|\(sp[0])": "😂"],
                           c: ["09-3": .init(t: "Die gelijkmaker gaat nog komen, let maar op.", at: nuDatum.addingTimeInterval(-900))]),
            sp[5]: Reactie(c: ["09-3": .init(t: "Mooie aanval zeg!", at: nuDatum.addingTimeInterval(-600))]),
        ]
        data.zetProefFotos([sp[1], sp[2], sp[4]])
    }
}
