import Foundation

/// Luck-index (`luckStats` in de webapp): punten voor de uitslag die een speler kreeg (+) of misliep (−) door
/// gelukstreffers uit het verslag: eigen doelpunten, late gelijkmakers, late goals (vanaf de 86e minuut) en
/// strafschoppen. Per soort de uitslag terugrekenen zonder die doelpunten (de een na de ander), alleen de punten
/// voor de uitslag (`base`, zonder bonus voor de doelpuntenmaker). Een verslag dat niet bij de uitslag past telt niet mee.
extension PouleData {
    static let gelukSoorten = ["eigen", "gelijk", "laat", "pen"]
    static let gelukNaam = ["eigen": "Eigen doelpunt", "gelijk": "Late gelijkmaker", "laat": "Late goal", "pen": "Strafschop"]

    struct GelukDoelpunt: Sendable {
        let voor: String          // h of a
        let minuut: Double
        let minTekst: String      // "90+2"
        let wie: String
        let soort: String?        // eigen, gelijk, laat, pen of nil
    }

    struct GelukMoment: Sendable {
        let doelpunt: GelukDoelpunt
        let d: Int
    }

    struct GelukItem: Sendable {
        let r: Int
        let m: Wedstrijd
        let uitslag: (Int, Int)
        let voorspeld: (Int, Int)
        let was: Int
        let zonder: Int
        let anders: (Int, Int)
        let momenten: [GelukMoment]
        var netto: Int { was - zonder }
    }

    struct GelukSpeler: Sendable {
        var eigen = 0, gelijk = 0, laat = 0, pen = 0, netto = 0
        var items: [GelukItem] = []

        mutating func tel(_ soort: String, _ d: Int) {
            switch soort {
            case "eigen": eigen += d
            case "gelijk": gelijk += d
            case "laat": laat += d
            default: pen += d
            }
            netto += d
        }
    }

    struct Geluk: Sendable {
        var spelers: [String: GelukSpeler] = [:]
        var gebruikt = 0
        var totaal = 0
    }

    /// Doelpunten uit het verslag, met soort gelukstreffer (`luckGoals`); nil als het verslag niet bij de uitslag past.
    static func gelukDoelpunten(_ uitslag: (Int, Int), _ ev: [Gebeurtenis]) -> [GelukDoelpunt]? {
        guard !ev.isEmpty else { return nil }
        var h = 0, a = 0
        var uit: [GelukDoelpunt] = []
        for e in ev where e.isDoelpunt {
            let f = e.voor
            if f == "h" { h += 1 } else { a += 1 }
            let laat = e.minuut >= 86
            let soort: String?
            if e.k == "eigen" { soort = "eigen" } else if laat && h == a { soort = "gelijk" } else if laat { soort = "laat" } else if e.k == "pen" { soort = "pen" } else { soort = nil }
            let minTekst = String(e.t.filter { $0.isNumber || $0 == "+" })
            uit.append(GelukDoelpunt(voor: f, minuut: e.minuut, minTekst: minTekst, wie: e.p, soort: soort))
        }
        return h == uitslag.0 && a == uitslag.1 ? uit : nil
    }

    func geluk() -> Geluk {
        let geladen = rondeNummers.filter { seizoen[Self.verslagId($0)] != nil }.count
        let sleutel = "\(versie)|\(geladen)"
        if let c = gelukCache, c.sleutel == sleutel { return c.g }
        let g = geluk0()
        gelukCache = (sleutel, g)
        return g
    }

    private func geluk0() -> Geluk {
        var G = Geluk()
        for p in spelers { G.spelers[p] = GelukSpeler() }
        let kern = PouleKern.gedeeld
        for r in rondeNummers {
            for m in wedstrijden(r) {
                guard let res = parseScore(m.result) else { continue }
                G.totaal += 1
                guard let x = (seizoen[Self.verslagId(r)]?["m"] as? [String: Any])?[m.id] as? [String: Any],
                      x["state"] as? String != "niet gevonden",
                      let gl = Self.gelukDoelpunten(res, gebeurtenissen(x["ev"])) else { continue }
                G.gebruikt += 1
                var geluk: [GelukDoelpunt] = []
                for k in Self.gelukSoorten { geluk += gl.filter { $0.soort == k } }
                if geluk.isEmpty { continue }
                for p in spelers {
                    let v = voorspelling(r, p)
                    guard let ps = parseScore(v?.scores[m.id]) else { continue }
                    let vjs = v?.alsJS
                    func basis(_ u: (Int, Int)) -> Int {
                        var mm = m
                        mm.result = "\(u.0)-\(u.1)"
                        return kern.uitleg(wedstrijd: mm.alsJS, voorspelling: vjs)?.base ?? 0
                    }
                    let was = basis(res)
                    var voor = was
                    var weg: [GelukDoelpunt] = []
                    var momenten: [GelukMoment] = []
                    for d in geluk {
                        weg.append(d)
                        let alt = (res.0 - weg.filter { $0.voor == "h" }.count, res.1 - weg.filter { $0.voor == "a" }.count)
                        let na = basis(alt)
                        let verschil = voor - na
                        momenten.append(GelukMoment(doelpunt: d, d: verschil))
                        G.spelers[p]?.tel(d.soort ?? "pen", verschil)
                        voor = na
                    }
                    let anders = (res.0 - geluk.filter { $0.voor == "h" }.count, res.1 - geluk.filter { $0.voor == "a" }.count)
                    G.spelers[p]?.items.append(GelukItem(r: r, m: m, uitslag: res, voorspeld: ps, was: was, zonder: voor, anders: anders,
                                                         momenten: momenten.sorted { $0.doelpunt.minuut < $1.doelpunt.minuut }))
                }
            }
        }
        return G
    }
}
