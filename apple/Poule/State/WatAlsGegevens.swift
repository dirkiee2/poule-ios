import Foundation

/// "Wat als het seizoen nu stopt?" (`watAls`/`watAlsCard` in de webapp): de vaste stand plus de extra punten
/// voor eindstand en topscorer, gerekend met de competitiestand en topscorer(s) van nu.
extension PouleData {
    struct WatAlsRij: Identifiable, Sendable, Equatable {
        var id: String { p }
        let p: String
        let nu: Int
        let medals: Int
        let eindstand: Int
        let topscorer: Int
        var extra: Int { eindstand + topscorer }
        var pts: Int { nu + extra }
        var rank = 0
        /// Plek in de vaste stand van nu.
        var nuPlek = 0
        /// Plekken omhoog (positief) of omlaag (negatief) door de extra punten.
        var verschil: Int { nuPlek - rank }
    }

    struct WatAls: Sendable {
        let rijen: [WatAlsRij]
        let leiders: [String]
        let topGoals: Int
        let rondesOver: Int
        let maxOver: Int
    }

    /// Alleen zolang de echte eindstand er nog niet is, er gespeeld is en iemand eindstand of topscorer voorspelde.
    static func watAlsTonen(finaleStand: [String], gespeeld: Bool, iemandVoorspeld: Bool) -> Bool {
        !finaleStand.contains(where: { !$0.isEmpty }) && gespeeld && iemandVoorspeld
    }

    /// nil als de kaart niet hoort te staan: echte eindstand al bekend, nog niet gespeeld,
    /// of niemand heeft eindstand of topscorer voorspeld.
    func watAls() -> WatAls? {
        let tabel = competitieStand(live: false)
        guard Self.watAlsTonen(finaleStand: finale?["standing"] as? [String] ?? [],
                               gespeeld: tabel.contains(where: { $0.gs > 0 }),
                               iemandVoorspeld: spelers.contains(where: { !eindstandVoorspelling($0).isEmpty || !topscorerVoorspelling($0).isEmpty }))
        else { return nil }
        let volgorde = tabel.map(\.club)
        let leiders = topscorerLeiders()
        let leiderNamen = leiders.map(\.naam)

        var rondesOver = 0, maxOver = 0
        for r in rondeNummers {
            let ms = wedstrijden(r)
            let open = ms.filter { parseScore($0.result) == nil }
            if open.contains(where: { !Tijd.uitgesteld($0) }) { rondesOver += 1 }
            for m in open where !Tijd.geenNieuweDatum(m) { maxOver += m.isWvdD ? 20 : 10 }
        }

        let basis = stand(tot: laatsteAfgeslotenRonde(), extras: false)
        var rijen: [WatAlsRij] = basis.map { x in
            let st = Self.eindstandPunten(eindstandVoorspelling(x.p), volgorde)
            let tv = topscorerVoorspelling(x.p)
            let ts = leiderNamen.contains(where: { zelfdeNaam(tv, $0) }) ? 30 : 0
            var rij = WatAlsRij(p: x.p, nu: x.pts, medals: x.medals, eindstand: st, topscorer: ts)
            rij.nuPlek = x.rank
            return rij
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
        return WatAls(rijen: rijen, leiders: leiderNamen, topGoals: leiders.first?.goals ?? 0,
                      rondesOver: rondesOver, maxOver: maxOver)
    }
}
