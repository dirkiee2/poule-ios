import Foundation

/// Gegevens voor het venster van één deelnemer (`playerStats`, `playerModal`, `predRoundModal` in de webapp).
/// Alleen wedstrijden die al begonnen zijn tellen mee: voorspellingen van open wedstrijden blijven geheim.
extension PouleData {
    /// Soort voorspelling (`PCATS`/`catKey`): exact, winnaar + goals, winnaar, goals van één ploeg, niets, niet ingevuld.
    enum Soort: String, CaseIterable, Sendable {
        case exact, plus, winnaar, half, niets, leeg

        var titel: String {
            switch self {
            case .exact: "Exacte uitslag"
            case .plus: "Winnaar of gelijkspel + goals"
            case .winnaar: "Winnaar goed"
            case .half: "Goals van één ploeg"
            case .niets: "Niets goed"
            case .leeg: "Niet ingevuld"
            }
        }

        static func van(_ c: PouleKern.Uitkomst) -> Soort {
            if c.base >= 10 { return .exact }
            if c.base >= 7 { return .plus }
            if c.base >= 5 { return .winnaar }
            if c.base > 0 { return .half }
            return c.cat == "Niet ingevuld" ? .leeg : .niets
        }
    }

    struct DeelnemerRonde: Identifiable, Sendable {
        var id: Int { r }
        let r: Int
        let pts: Int
        let iets: Bool       // er is minstens één uitslag
        let klaar: Bool      // alle uitslagen bekend en alles op slot
        let medaille: Bool
    }

    struct Voltreffer: Sendable {
        let r: Int
        let m: Wedstrijd
        let goals: Int
        let uitkomst: PouleKern.Uitkomst
    }

    struct DeelnemerStats: Sendable {
        var rondes: [DeelnemerRonde] = []
        var soorten: [Soort: Int] = [:]
        var vaakst: (score: String, n: Int)?
        var thuis = 0, gelijk = 0, uit = 0
        var aantal = 0
        var exact = 0
        var voltreffer: Voltreffer?
        var beste: DeelnemerRonde?
        var slechtste: DeelnemerRonde?
    }

    func deelnemerStats(_ p: String) -> DeelnemerStats {
        var st = DeelnemerStats()
        var freq: [String: Int] = [:]
        for r in rondeNummers {
            let alle = wedstrijden(r)
            let ms = alle.filter { Tijd.opSlot($0, nu: tik) }
            if ms.isEmpty { continue }
            let v = voorspelling(r, p)
            var pts = 0
            var iets = false
            for m in ms {
                if let ps = parseScore(v?.scores[m.id]) {
                    st.aantal += 1
                    freq["\(ps.0)-\(ps.1)", default: 0] += 1
                    if ps.0 > ps.1 { st.thuis += 1 } else if ps.0 < ps.1 { st.uit += 1 } else { st.gelijk += 1 }
                }
                guard let c = punten(r, m, p, live: false) else { continue }
                iets = true
                pts += c.pts
                let k = Soort.van(c)
                st.soorten[k, default: 0] += 1
                if k == .exact, let res = parseScore(m.result) {
                    st.exact += 1
                    let g = res.0 + res.1
                    let beter: Bool
                    if let b = st.voltreffer {
                        beter = g > b.goals || (g == b.goals && Tijd.aftrap(m) > Tijd.aftrap(b.m))
                    } else {
                        beter = true
                    }
                    if beter { st.voltreffer = Voltreffer(r: r, m: m, goals: g, uitkomst: c) }
                }
            }
            let compleet = !alle.isEmpty && alle.allSatisfy { parseScore($0.result) != nil }
            let klaar = compleet && alle.allSatisfy { Tijd.opSlot($0, nu: tik) }
            st.rondes.append(DeelnemerRonde(r: r, pts: pts, iets: iets, klaar: klaar,
                                            medaille: rondeWinnaars(r).contains(p)))
        }
        let top = freq.sorted { a, b in a.value != b.value ? a.value > b.value : a.key < b.key }.first
        if let top { st.vaakst = (top.key, top.value) }
        let klaar = st.rondes.filter(\.klaar)
        for x in klaar {
            if st.beste == nil || x.pts > st.beste!.pts { st.beste = x }
            if st.slechtste == nil || x.pts < st.slechtste!.pts { st.slechtste = x }
        }
        return st
    }

    /// Plek, punten en medailles in de vaste stand (met extra punten), zoals bovenaan het venster.
    func standVan(_ p: String) -> StandRij? {
        stand(tot: laatsteAfgeslotenRonde(), extras: true).first { $0.p == p }
    }
}
