import Foundation
@preconcurrency import FirebaseFirestore

/// Hulp voor het tabblad Thuis, zoals `fillStatus`, `recapData`, `homeUntil`, `tbDoc` en `vbDoc` in de webapp.
extension PouleData {
    /// "2026/27", uit de datum van de eerste wedstrijd (seizoen loopt van juli tot juni).
    var seizoenJaren: String? {
        guard let r = rondeNummers.first, let d = wedstrijden(r).first?.date,
              let jaar = Int(d.prefix(4)), let maand = Int(d.dropFirst(5).prefix(2)) else { return nil }
        let begin = maand < 7 ? jaar - 1 : jaar
        return "\(begin)/\(String(format: "%02d", (begin + 1) % 100))"
    }

    struct KlaarStatus: Sendable {
        let p: String
        let n: Int          // aantal wedstrijden met een uitslag ingevuld
        let totaal: Int
        let klaar: Bool     // alles ingevuld wat nog kan
        let makersOntbreken: Bool
        /// Echt alles ingevuld, ook gemiste wedstrijden (`done`).
        var alles: Bool = false
    }

    /// Wie is klaar met invullen (`fillStatus`). Gebruikt ook `predstatus`, zodat het werkt zonder de voorspellingen
    /// van anderen te kunnen lezen.
    func klaarStatus(_ r: Int, nu: Date? = nil) -> [KlaarStatus] {
        let ms = wedstrijden(r)
        let open = ms.filter { !Tijd.opSlot($0, nu: nu ?? tik) }
        let wvs = ms.filter(\.isWvdD)
        return spelers.map { p in
            let v = voorspelling(r, p)
            let st = predStatus[Self.sleutel(r, p)]
            func heeftScore(_ m: Wedstrijd) -> Bool {
                parseScore(v?.scores[m.id]) != nil || (st?.filled.contains(m.id) ?? false)
            }
            func heeftMakers(_ m: Wedstrijd) -> Bool {
                if let ps = parseScore(v?.scores[m.id]), let v {
                    let k = v.makers(m)
                    let h = k.h.trimmingCharacters(in: .whitespaces), a = k.a.trimmingCharacters(in: .whitespaces)
                    return (ps.0 == 0 || !h.isEmpty) && (ps.1 == 0 || !a.isEmpty)
                }
                return st?.scOk.contains(m.id) ?? false
            }
            let n = ms.filter(heeftScore).count
            let makersOk = wvs.allSatisfy { heeftScore($0) && heeftMakers($0) }
            let klaar = !ms.isEmpty && open.allSatisfy { heeftScore($0) && (!$0.isWvdD || heeftMakers($0)) }
            return KlaarStatus(p: p, n: n, totaal: ms.count, klaar: klaar, makersOntbreken: !wvs.isEmpty && n > 0 && !makersOk,
                               alles: n == ms.count && makersOk)
        }
    }

    // MARK: - Teksten van Claude (terugblik, voorbeschouwing)

    struct Tekst: Sendable {
        struct Stuk: Sendable { let titel: String; let tekst: String }
        let titel: String
        let inleiding: [String]
        let poule: [String]
        let wedstrijden: [String: Stuk]
        let datum: Date?
        var blokken: [TerugblikBlok] = []
    }

    /// Blok tussen de alinea's van de terugblik ("rijk artikel", `BLOKKEN` in scripts/terugblik.mjs, `tbBlok` in de webapp).
    /// Claude kiest soort en plek (`na` = na welke alinea); de taak vult de cijfers in (`rijen`, `exact`).
    struct TerugblikBlok: Identifiable, Sendable {
        enum Soort: String, Sendable { case wedstrijd, stand, klassement, verloop, cijfer }
        struct Rij: Sendable, Identifiable {
            let plek: Int; let naam: String; let punten: Int; let was: Int?
            var gespeeld = 0; var ronde = 0
            var id: String { naam }
        }
        let id: Int
        let na: Int
        let soort: Soort
        var tekst = ""
        var wedstrijd = ""
        var club = ""
        var exact: [String] = []
        var rijen: [Rij] = []
        var getal: Int?
        var label = ""

        /// Onbekende soorten worden overgeslagen (een nieuwere taak kan blokken kennen die deze app nog niet kent).
        static func lees(_ lijst: Any?) -> [TerugblikBlok] {
            func int(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue }
            return (lijst as? [[String: Any]] ?? []).enumerated().compactMap { i, b in
                guard let s = b["soort"] as? String, let soort = Soort(rawValue: s) else { return nil }
                var x = TerugblikBlok(id: i, na: int(b["na"]) ?? 0, soort: soort)
                x.tekst = b["tekst"] as? String ?? ""
                x.wedstrijd = b["wedstrijd"] as? String ?? ""
                x.club = b["club"] as? String ?? ""
                x.exact = b["exact"] as? [String] ?? []
                x.getal = int(b["getal"])
                x.label = b["label"] as? String ?? ""
                x.rijen = (b["rijen"] as? [[String: Any]] ?? []).compactMap { r in
                    guard let plek = int(r["plek"]), let naam = (r["club"] ?? r["naam"]) as? String else { return nil }
                    var rij = Rij(plek: plek, naam: naam, punten: int(r["punten"]) ?? 0, was: int(r["was"]))
                    rij.gespeeld = int(r["gespeeld"]) ?? 0
                    rij.ronde = int(r["ronde"]) ?? 0
                    return rij
                }
                return x
            }
        }
    }

    /// `season/terugblik-rXX` of `season/voorbeschouwing-rXX`, alleen als hij klaar is (`state == "ok"`).
    func tekst(_ id: String) -> Tekst? {
        guard let x = seizoen[id], x["state"] as? String == "ok",
              let titel = x["titel"] as? String, !titel.isEmpty else { return nil }
        var poule: [String] = []
        if let lijst = x["poule"] as? [String] {
            poule = lijst
        } else if let t = x["poule"] as? String {
            poule = t.components(separatedBy: "\n\n")
        }
        poule = poule.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var wedstrijden: [String: Tekst.Stuk] = [:]
        for w in x["wedstrijden"] as? [[String: Any]] ?? [] {
            guard let id = w["id"] as? String else { continue }
            wedstrijden[id] = .init(titel: w["titel"] as? String ?? "", tekst: w["tekst"] as? String ?? "")
        }
        return Tekst(titel: titel, inleiding: x["inleiding"] as? [String] ?? [], poule: poule,
                     wedstrijden: wedstrijden, datum: (x["at"] as? Timestamp)?.dateValue(),
                     blokken: TerugblikBlok.lees(x["blokken"]))
    }

    static func terugblikId(_ r: Int) -> String { "terugblik-r" + pad2(r) }
    static func voorbeschouwingId(_ r: Int) -> String { "voorbeschouwing-r" + pad2(r) }

    // MARK: - Vorige ronde (`recapData`)

    struct RondeSamenvatting: Sendable {
        struct Beste: Sendable { let p: String; let m: Wedstrijd; let pts: Int; let score: String }
        let r: Int
        let punten: [(p: String, pts: Int)]
        let winnaars: [String]
        let top: Int
        let beste: [Beste]
    }

    func samenvatting(_ r: Int) -> RondeSamenvatting {
        var rij: [(p: String, pts: Int)] = spelers.map { ($0, rondePunten(r, $0, live: false)) }
        rij.sort { a, b in a.pts != b.pts ? a.pts > b.pts : a.p.compare(b.p) == .orderedAscending }
        var beste: [RondeSamenvatting.Beste] = []
        for m in wedstrijden(r) where parseScore(m.result) != nil {
            for p in spelers {
                guard let s = voorspelling(r, p)?.scores[m.id], let c = punten(r, m, p, live: false) else { continue }
                if beste.isEmpty || c.pts > beste[0].pts {
                    beste = [.init(p: p, m: m, pts: c.pts, score: s)]
                } else if c.pts == beste[0].pts {
                    beste.append(.init(p: p, m: m, pts: c.pts, score: s))
                }
            }
        }
        if beste.first.map({ $0.pts <= 0 }) ?? false { beste = [] }
        let top = rij.first?.pts ?? 0
        let winnaars = rij.filter { $0.pts == top && $0.pts > 0 }.map(\.p)
        return RondeSamenvatting(r: r, punten: rij, winnaars: winnaars, top: top, beste: beste)
    }

    /// Live wedstrijden voor Thuis: begonnen, nog geen uitslag, hooguit 4 uur geleden (`homeLive`).
    func liveWedstrijden() -> [(r: Int, m: Wedstrijd)] {
        let nu = Tijd.nuMs(tik)
        let vierUur: Double = 4 * 3_600_000
        var uit: [(r: Int, m: Wedstrijd)] = []
        for r in rondeNummers {
            for m in wedstrijden(r) where Tijd.begonnen(m, nu: tik) && parseScore(m.result) == nil {
                if nu - Tijd.aftrap(m) <= vierUur { uit.append((r, m)) }
            }
        }
        return uit
    }

    /// Inhaalwedstrijden in de komende 7 dagen (`homeInhaal`).
    func inhaalWedstrijden() -> [(r: Int, m: Wedstrijd)] {
        let nu = Tijd.nuMs(tik)
        let week: Double = 7 * 864e5
        var uit: [(r: Int, m: Wedstrijd)] = []
        for r in rondeNummers {
            for m in wedstrijden(r) where Tijd.uitgesteld(m) && !Tijd.begonnen(m, nu: tik) && !Tijd.geenNieuweDatum(m) {
                if Tijd.aftrap(m) - nu <= week { uit.append((r, m)) }
            }
        }
        return uit.sorted { Tijd.aftrap($0.m) < Tijd.aftrap($1.m) }
    }

    // MARK: - Tabbalk-badge & live onderbalk

    /// Aantal open wedstrijden in de eerstvolgende ronde dat jij nog niet compleet hebt ingevuld (voor de badge op Ronde).
    func openTeVullenAantal() -> Int {
        guard geladen else { return 0 }
        let r = openRonde()
        let open = wedstrijden(r).filter { !Tijd.opSlot($0, nu: tik) && !Tijd.uitgesteld($0) }
        guard !open.isEmpty else { return 0 }
        var aantal = 0
        for m in open {
            let (sh, sa) = vakjes(r, m)
            guard let hi = Int(sh), let ai = Int(sa) else {
                aantal += 1
                continue
            }
            if m.isWvdD {
                let k = makerKeuze(r, m)
                let h = k.h.trimmingCharacters(in: .whitespaces)
                let a = k.a.trimmingCharacters(in: .whitespaces)
                if (hi > 0 && h.isEmpty) || (ai > 0 && a.isEmpty) {
                    aantal += 1
                }
            }
        }
        return aantal
    }

    struct LiveBalkInfo: Equatable, Sendable {
        let ronde: Int
        let aantal: Int
        let kop: String
        let punten: String
        let sub: String
        let kort: String
    }

    /// Samenvatting voor de zwevende live-balk boven de tabbalk; `nil` als er niets live is.
    func liveBalkInfo() -> LiveBalkInfo? {
        let rijen = liveWedstrijden()
        guard !rijen.isEmpty else { return nil }
        let hoofd = rijen.first(where: { $0.m.isWvdD }) ?? rijen[0]
        let pt = rondePunten(hoofd.r, ik, live: true)
        let punten = "+\(pt) pt"
        let l = live(hoofd.r, hoofd.m)
        let stand = l.map { $0.score.replacingOccurrences(of: "-", with: "–") } ?? ""
        let status = liveStatusKort(l)

        let kop: String
        if rijen.count == 1 {
            kop = "\(hoofd.m.home) – \(hoofd.m.away)"
        } else {
            kop = "\(rijen.count) wedstrijden live"
        }

        let sub: String
        if !stand.isEmpty {
            if rijen.count == 1 {
                if !status.isEmpty {
                    sub = "\(stand) · \(status)"
                } else {
                    sub = stand
                }
            } else {
                sub = "\(hoofd.m.home) – \(hoofd.m.away) \(stand)"
            }
        } else {
            sub = "Ronde \(hoofd.r) bezig"
        }

        let kort: String
        if rijen.count == 1 && !stand.isEmpty {
            kort = "\(stand) · \(punten)"
        } else {
            kort = "\(rijen.count) live · \(punten)"
        }

        return LiveBalkInfo(ronde: hoofd.r, aantal: rijen.count, kop: kop, punten: punten, sub: sub, kort: kort)
    }

    private func liveStatusKort(_ l: LiveStand?) -> String {
        guard let l else { return "" }
        if l.status == "rust" { return "Rust" }
        if l.status == "klaar" { return "Afgelopen" }
        return l.minuut
    }
}

extension Tijd {
    /// "1 dag en 19 uur", "3 uur en 10 min", "5 min" (`homeUntil`).
    static func totTekst(_ ms: Double, nu: Date = .now) -> String {
        let d = ms - nuMs(nu)
        if d <= 0 { return "nu" }
        let m = Int(d / 60000), h = m / 60, dg = h / 24
        if dg >= 1 {
            let rest = h % 24
            return "\(dg) \(dg == 1 ? "dag" : "dagen")" + (rest > 0 ? " en \(rest) uur" : "")
        }
        if h >= 1 {
            let rest = m % 60
            return "\(h) uur" + (rest > 0 ? " en \(rest) min" : "")
        }
        return "\(max(m, 1)) min"
    }

    /// "Goedemorgen", "Goedemiddag", … op Nederlandse tijd.
    static func groet(_ nu: Date = .now) -> String {
        let u = kalender.component(.hour, from: nu)
        return u < 6 ? "Goedenacht" : u < 12 ? "Goedemorgen" : u < 18 ? "Goedemiddag" : "Goedenavond"
    }
}
