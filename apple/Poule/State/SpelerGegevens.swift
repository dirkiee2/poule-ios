import Foundation

/// Wat deed een voetballer in een wedstrijd, en in het hele seizoen? Uit de opstellingen en de tijdlijnen van
/// VI.nl (of Flashscore), zoals `playerInMatch` en `playerSeason` in de webapp.
extension PouleData {
    struct SpelerInWedstrijd: Sendable {
        var opstelling = false, basis = false, bank = false, gespeeld = false
        var nr = ""
        var goals = 0, pen = 0, assists = 0, geel = 0, rood = 0
        var erin: Int?, eruit: Int?, roodMin: Int?
        var minuten = 0
        var deNul = false
    }

    struct SpelerSeizoen: Sendable {
        struct Rij: Identifiable, Sendable {
            var id: String { m.id }
            let r: Int
            let m: Wedstrijd
            let st: SpelerInWedstrijd?
        }
        var rijen: [Rij] = []
        var goals = 0, assists = 0, geel = 0, rood = 0, gespeeld = 0, minuten = 0
        var bekend = 0, basis = 0, opstellingen = 0, deNul = 0
    }

    func spelerInWedstrijd(_ club: String, _ naam: String, _ r: Int, _ m: Wedstrijd) -> SpelerInWedstrijd? {
        guard let x = (seizoen[Self.verslagId(r)]?["m"] as? [String: Any])?[m.id] as? [String: Any],
              (x["state"] as? String) != "niet gevonden" else { return nil }
        let kant = m.home == club ? "h" : "a"
        let alle = gebeurtenissen(x["ev"])
        let ev = alle.filter { $0.s == kant }
        let ik: (String) -> Bool = { zelfdeNaam($0, naam) }
        var st = SpelerInWedstrijd()
        if let lu = (x["lu"] as? [String: Any])?[kant] as? [String: Any] {
            let xi = lu["xi"] as? [[String: Any]] ?? []
            let bank = lu["bank"] as? [[String: Any]] ?? []
            st.opstelling = !xi.isEmpty
            if st.opstelling {
                if let s0 = xi.first(where: { ik($0["n"] as? String ?? "") }) {
                    st.basis = true
                    st.gespeeld = true
                    if let n = s0["nr"] as? NSNumber { st.nr = n.stringValue } else { st.nr = s0["nr"] as? String ?? "" }
                } else {
                    st.bank = bank.contains { ik($0["n"] as? String ?? "") }
                }
            }
        }
        for e in ev {
            let t = min(90, Int(e.minuut))
            if e.k == "wissel" {
                if ik(e.p) { st.erin = t; st.gespeeld = true }
                if ik(e.x) { st.eruit = t; st.gespeeld = true }
                continue
            }
            if (e.k == "goal" || e.k == "pen") && ik(e.p) {
                st.goals += 1
                if e.k == "pen" { st.pen += 1 }
                st.gespeeld = true
            }
            if e.k == "goal" && ik(e.x) { st.assists += 1; st.gespeeld = true }
            if e.k == "geel" && ik(e.p) { st.geel += 1; st.gespeeld = true }
            if (e.k == "rood" || e.k == "geelrood") && ik(e.p) { st.rood += 1; st.roodMin = t; st.gespeeld = true }
            if (e.k == "mis" || e.k == "eigen") && ik(e.p) { st.gespeeld = true }
        }
        // met opstelling: wie niet in de basis stond en niet inviel, speelde niet
        if st.opstelling && !st.basis && st.erin == nil { st.gespeeld = false }
        if st.gespeeld {
            let begin = st.erin ?? 0
            let eind = min(st.eruit ?? 90, st.roodMin ?? 90)
            st.minuten = max(1, eind - begin)
            // de nul gehouden: minstens 60 minuten gespeeld en geen tegendoelpunt terwijl hij op het veld stond
            let uitslag = parseScore(m.result)
            let tegen0 = uitslag.map { kant == "h" ? $0.1 : $0.0 }
            let tegenGoals = alle.filter { (($0.k == "goal" || $0.k == "pen") && $0.s != kant) || ($0.k == "eigen" && $0.s == kant) }
            var tegen = tegen0
            if let t0 = tegen0, t0 > 0, tegenGoals.count == t0 {
                tegen = tegenGoals.filter { $0.minuut >= Double(begin) && $0.minuut <= Double(eind) }.count
            }
            st.deNul = st.minuten >= 60 && tegen == 0
        }
        return st
    }

    func spelerSeizoen(_ club: String, _ naam: String) -> SpelerSeizoen {
        var t = SpelerSeizoen()
        for (r, m) in clubWedstrijden(club) where parseScore(m.result) != nil {
            let st = spelerInWedstrijd(club, naam, r, m)
            t.rijen.append(.init(r: r, m: m, st: st))
            guard let st else { continue }
            t.bekend += 1
            if st.deNul { t.deNul += 1 }
            if st.opstelling { t.opstellingen += 1 }
            guard st.gespeeld else { continue }
            t.gespeeld += 1
            if st.basis { t.basis += 1 }
            t.minuten += st.minuten
            t.goals += st.goals
            t.assists += st.assists
            t.geel += st.geel
            t.rood += st.rood
        }
        return t
    }

    /// In welke groep van de selectie staat deze speler ("Keepers", "Verdedigers", …)?
    func spelerPositie(_ club: String, _ naam: String) -> String {
        (selecties[slug(club)] ?? []).first { $0.namen.contains { zelfdeNaam($0, naam) } }?.groep ?? ""
    }

    /// Bij welke club speelt deze speler? Selectie eerst, anders de topscorerslijst (`playerTeam`).
    func clubVanSpeler(_ naam: String) -> String? {
        for c in clubs where selectie(c).contains(where: { zelfdeNaam($0, naam) }) { return c }
        if let t = topscorers.first(where: { zelfdeNaam($0.naam, naam) }), clubs.contains(t.club) { return t.club }
        return nil
    }
}
