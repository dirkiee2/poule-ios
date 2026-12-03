import Foundation

/// Verloop van de ronde (`roundTimeline` in de webapp): de ronde nagespeeld uit de doelpunten met minuut
/// (live: Flashscore, daarna het verslag), met per moment de rondepunten en de plek van iedere speler.
/// Klok = aftrap + minuut (+15 minuten rust na minuut 45); het laatste moment is altijd de echte (live) stand.
extension PouleData {
    struct VerloopMoment: Identifiable, Sendable {
        var id: Int { nr }
        let nr: Int
        let t: Double
        let label: String
        let soort: String          // ko, goal, end, nu
        let punten: [String: Int]
        let plek: [String: Int]
    }

    /// Onthouden per versie van de gegevens (die gaat elke minuut en bij elke nieuwe stand omhoog).
    func rondeVerloop(_ r: Int) -> [VerloopMoment] {
        if let c = verloopCache[r], c.versie == versie { return c.v }
        let v = rondeVerloop0(r)
        verloopCache[r] = (versie, v)
        return v
    }

    private func rondeVerloop0(_ r: Int) -> [VerloopMoment] {
        let nu = Tijd.nuMs(tik)
        let ms = wedstrijden(r).filter { Tijd.begonnen($0, nu: tik) }
        guard !ms.isEmpty else { return [] }

        struct Stap {
            let t: Double
            let m: Wedstrijd
            let k: String
            var h = 0, a = 0
            var sh = "", sa = ""
            var naam = ""
        }
        var stappen: [Stap] = []
        for m in ms {
            let ko = Tijd.aftrap(m)
            let isLive = parseScore(m.result) == nil && !handmatigLive
            let fs = handmatigLive ? [] : gebeurtenissen(liveFs[m.id]?["ev"])
            var ev: [Gebeurtenis]
            if isLive {
                ev = fs
            } else {
                let ruw = (seizoen[Self.verslagId(r)]?["m"] as? [String: Any])?[m.id] as? [String: Any]
                let vi = (ruw?["state"] as? String) == "niet gevonden" ? [] : gebeurtenissen(ruw?["ev"])
                ev = vi.contains(where: \.isDoelpunt) || !fs.contains(where: \.isDoelpunt) ? vi : fs
            }
            stappen.append(Stap(t: ko, m: m, k: "ko"))
            var h = 0, a = 0, sh = "", sa = "", laatst = ko
            for e in ev where e.isDoelpunt {
                let wie = e.k == "eigen" ? "Eigen doelpunt" : e.p
                if e.voor == "h" { h += 1; if sh.isEmpty { sh = wie } } else { a += 1; if sa.isEmpty { sa = wie } }
                let mn = e.minuut
                let basis = mn.rounded(.down)
                let extra = ((mn - basis) * 100).rounded()
                let t = min(nu, ko + (basis + extra + (basis > 45 ? 15 : 0)) * 60_000)
                laatst = max(laatst, t)
                let naam: String
                switch e.k {
                case "eigen": naam = "\(e.p.isEmpty ? "?" : e.p) (eigen doelpunt)"
                case "pen": naam = "\(e.p.isEmpty ? "?" : e.p) (strafschop)"
                default: naam = e.p
                }
                stappen.append(Stap(t: t, m: m, k: "goal", h: h, a: a, sh: sh, sa: sa, naam: naam))
            }
            if !isLive, parseScore(m.result) != nil {
                stappen.append(Stap(t: min(nu, max(laatst, ko + 110 * 60_000)), m: m, k: "end"))
            }
        }
        stappen.sort { x, y in
            if x.t != y.t { return x.t < y.t }
            return x.k == "ko" && y.k != "ko"
        }

        var huidig: [String: Wedstrijd] = [:]
        var uit: [VerloopMoment] = []
        func foto(_ t: Double, _ label: String, _ soort: String) {
            var v: [String: Int] = [:]
            for p in spelers {
                let pred = voorspelling(r, p)?.alsJS
                var s = 0
                for (_, w) in huidig {
                    s += PouleKern.gedeeld.uitleg(wedstrijd: w.alsJS, voorspelling: pred)?.pts ?? 0
                }
                v[p] = s
            }
            let volgorde = spelers.enumerated().sorted { x, y in
                let a = v[x.element] ?? 0, b = v[y.element] ?? 0
                return a != b ? a > b : x.offset < y.offset
            }.map(\.element)
            var rk: [String: Int] = [:]
            var pl = 0
            for (i, p) in volgorde.enumerated() {
                if i == 0 || v[p] != v[volgorde[i - 1]] { pl = i + 1 }
                rk[p] = pl
            }
            uit.append(VerloopMoment(nr: uit.count, t: t, label: label, soort: soort, punten: v, plek: rk))
        }
        func stand(_ m: Wedstrijd, _ h: Int, _ a: Int, _ sh: String, _ sa: String) -> Wedstrijd {
            var x = m
            x.result = "\(h)-\(a)"
            x.scorerHome = m.isWvdD ? sh : ""
            x.scorerAway = m.isWvdD ? sa : ""
            return x
        }
        for (i, e) in stappen.enumerated() {
            let m = e.m
            let klok = Tijd.klok(e.t)
            var label: String
            switch e.k {
            case "ko":
                huidig[m.id] = stand(m, 0, 0, "", "")
                label = "\(klok) · Aftrap \(m.home) – \(m.away)"
            case "goal":
                huidig[m.id] = stand(m, e.h, e.a, e.sh, e.sa)
                label = "\(klok) · \(m.home) \(e.h)-\(e.a) \(m.away)" + (e.naam.isEmpty ? "" : " · \(e.naam)")
            default:
                huidig[m.id] = m
                label = "\(klok) · Einde \(m.home) \(m.result) \(m.away)"
            }
            // momenten op hetzelfde tijdstip worden één punt
            if i + 1 < stappen.count && stappen[i + 1].t == e.t { continue }
            let zelfde = stappen[...i].filter { $0.t == e.t }
            if zelfde.count > 1 && zelfde.allSatisfy({ $0.k == "ko" }) { label = "\(klok) · Aftrap (\(zelfde.count) wedstrijden)" }
            foto(e.t, label, zelfde.contains(where: { $0.k == "goal" }) ? "goal" : e.k)
        }
        // nu: alles op de echte (live) stand
        for m in ms { huidig[m.id] = metLive(r, m).0 }
        let eind = min(nu, stappen.map(\.t).max() ?? nu)
        let bezig = ms.contains { parseScore($0.result) == nil }
        if bezig {
            foto(nu, "\(Tijd.klok(nu)) · Nu", "nu")
        } else if let laatste = uit.last {
            foto(eind, laatste.label, laatste.soort)
            if uit.count > 1 {
                // na afloop: het laatste moment niet dubbel
                let echt = uit.removeLast()
                uit.removeLast()
                uit.append(VerloopMoment(nr: uit.count, t: echt.t, label: echt.label, soort: echt.soort,
                                         punten: echt.punten, plek: echt.plek))
            }
        }
        return uit
    }

    /// Wie standaard aan staat: jij en de koploper van de ronde (ben jij koploper: de nummer 2) (`tlDefault`).
    func verloopStandaard(_ v: [VerloopMoment]) -> Set<String> {
        guard let eind = v.last else { return [ik] }
        let leider = spelers.enumerated().filter { $0.element != ik }.sorted { x, y in
            let a = eind.punten[x.element] ?? 0, b = eind.punten[y.element] ?? 0
            return a != b ? a > b : x.offset < y.offset
        }.first?.element
        return Set([ik] + (leider.map { [$0] } ?? []))
    }

    /// Wat een moment opleverde voor een speler (`tlDelta`).
    static func verloopVerschil(_ v: [VerloopMoment], _ i: Int, _ p: String) -> Int {
        guard i > 0, v.indices.contains(i) else { return 0 }
        return (v[i].punten[p] ?? 0) - (v[i - 1].punten[p] ?? 0)
    }
}
