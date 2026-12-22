import Foundation

/// Het klassement, zoals `ranking`, `lastClosedRound`, `roundsInProgress` en `medalWinners` in public/app.js.
/// De punten zelf (per ronde, rondewinnaars, extra punten) komen uit punten.mjs (`PouleKern.overzicht`);
/// hier gebeurt alleen het optellen, sorteren en nummeren, precies zoals de webapp dat doet.
extension PouleData {
    struct StandRij: Identifiable, Equatable, Sendable {
        var id: String { p }
        let p: String
        var pts: Int
        var ex: Int?
        var medals: Int
        var rank: Int = 0
    }

    /// Punten per ronde, rondewinnaars en extra punten; één keer per versie van de gegevens uitgerekend.
    func overzicht() -> PouleKern.Overzicht {
        if let c = overzichtCache, c.versie == versie { return c.o }
        let o = PouleKern.gedeeld.overzicht(officieel: scoringGegevens(live: false),
                                            live: scoringGegevens(live: true),
                                            nu: Tijd.nuMs(tik))
        overzichtCache = (versie, o)
        return o
    }

    /// Alle gegevens in de vorm `D` van punten.mjs (`makeScoring`).
    func scoringGegevens(live: Bool) -> [String: Any] {
        var rounds: [String: Any] = [:]
        for (r, ronde) in rondes {
            let ms: [[String: Any]] = ronde.matches.map { m0 in
                let m = live ? metLive(r, m0).0 : m0
                var d = m.alsJS
                d["status"] = m.status
                if let l = m.lockAt { d["lockAt"] = l }
                d["_ko"] = Tijd.aftrap(m)
                return d
            }
            rounds[Ronde.docId(r)] = ["round": r, "matches": ms]
        }
        var preds: [String: Any] = [:]
        for (k, v) in voorspellingen { preds[k] = v.alsJS }
        var D: [String: Any] = ["rounds": rounds, "preds": preds, "players": spelers, "extras": extras]
        if let finale { D["final"] = finale.filter { $0.key == "standing" || $0.key == "topscorer" } }
        return D
    }

    func rondeHeeftUitslag(_ r: Int) -> Bool { wedstrijden(r).contains { parseScore($0.result) != nil } }

    func rondeHeeftLive(_ r: Int) -> Bool { wedstrijden(r).contains { metLive(r, $0).1 } }

    /// Ronde "af" voor de stand (`roundClosed`): alle uitslagen ingevuld. Een wedstrijd zonder uitslag die meer
    /// dan 3 dagen na de rest staat (uitgesteld, inhaalwedstrijd) houdt de stand niet tegen.
    func rondeAf(_ r: Int) -> Bool {
        let ms = wedstrijden(r)
        let klaar = ms.filter { parseScore($0.result) != nil }
        guard !klaar.isEmpty else { return false }
        if klaar.count == ms.count { return true }
        let laatste: Double = klaar.map(Tijd.aftrap).max() ?? 0
        let drieDagen: Double = 3 * 864e5
        return ms.allSatisfy { m in
            parseScore(m.result) != nil || Tijd.uitgesteld(m) || Tijd.aftrap(m) > laatste + drieDagen
        }
    }

    func laatsteAfgeslotenRonde() -> Int {
        rondeNummers.filter(rondeAf).last ?? 0
    }

    /// Rondes die bezig zijn: na de laatste afgeronde ronde met een uitslag of live stand,
    /// of een oudere ronde met een inhaalwedstrijd die live is (`roundsInProgress`).
    func rondesBezig() -> [Int] {
        let lc = laatsteAfgeslotenRonde()
        return rondeNummers.filter { r in
            r > lc ? (rondeHeeftUitslag(r) || rondeHeeftLive(r)) : rondeHeeftLive(r)
        }
    }

    func ietsLive() -> Bool { rondeNummers.contains(where: rondeHeeftLive) }

    /// `ranking(upto, withExtras, live)` uit de webapp.
    func stand(tot upto: Int, extras metExtras: Bool, live: Bool = false) -> [StandRij] {
        let o = overzicht()
        let rp = live ? o.rpLive : o.rp
        var rijen: [StandRij] = spelers.map { p in
            var pts = 0, medals = 0
            for r in rondeNummers where r <= upto {
                pts += rp[r]?[p] ?? 0
                if o.winnaars[r]?.contains(p) == true { medals += 1 }
            }
            let ex: Int? = metExtras ? o.extra[p] : nil
            return StandRij(p: p, pts: pts + (ex ?? 0), ex: ex, medals: medals)
        }
        rijen.sort { a, b in
            if a.pts != b.pts { return a.pts > b.pts }
            if a.medals != b.medals { return a.medals > b.medals }
            return a.p.compare(b.p, locale: Locale(identifier: "nl_NL")) == .orderedAscending
        }
        var rank = 0
        for i in rijen.indices {
            if i == 0 || rijen[i].pts != rijen[i - 1].pts || rijen[i].medals != rijen[i - 1].medals { rank = i + 1 }
            rijen[i].rank = rank
        }
        return rijen
    }

    /// De stand van dit moment, zoals op Thuis: met live standen zolang een ronde bezig is, anders de officiële stand.
    func standNu() -> [StandRij] {
        rondesBezig().isEmpty ? stand(tot: laatsteAfgeslotenRonde(), extras: true) : stand(tot: 99, extras: true, live: true)
    }

    func rondeWinnaars(_ r: Int) -> [String] { overzicht().winnaars[r] ?? [] }

    var heeftExtraPunten: Bool { !overzicht().extra.isEmpty }
}
