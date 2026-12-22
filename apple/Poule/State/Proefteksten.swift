import Foundation
@preconcurrency import FirebaseFirestore

/// Verzonnen teksten en kaarten voor de proefmodus (in het echt geschreven door Claude in de meldingentaak). Alle
/// cijfers, plekken en namen worden uitgerekend uit de proefgegevens zelf, zodat ze nooit iets anders zeggen dan de
/// schermen eromheen (stand, punten, competitie).
@MainActor
enum Proefteksten {
    static let ronde = 8

    static func alles(_ data: PouleData) -> [String: [String: Any]] {
        [
            PouleData.jouwrondeId(ronde): jouwRonde(data),
            PouleData.terugblikId(ronde): terugblik(data),
            PouleData.voorbeschouwingId(ronde + 1): voorbeschouwing(data),
            PouleData.prijzenId("half"): prijzen(data),
        ]
    }

    // MARK: - Hulp

    private static func gespeeld(_ data: PouleData, _ r: Int) -> [Wedstrijd] {
        data.wedstrijden(r).filter { parseScore($0.result) != nil }
    }

    private static func exact(_ data: PouleData, _ r: Int, _ m: Wedstrijd) -> [String] {
        data.spelers.filter { data.punten(r, m, $0, live: false)?.niveau == .exact }
    }

    private static func plek(_ rijen: [PouleData.StandRij], _ p: String) -> Int { rijen.first { $0.p == p }?.rank ?? 0 }

    private static func punten(_ n: Int) -> String { n == 1 ? "1 punt" : "\(n) punten" }

    /// "Speler 1", "Speler 1 en Speler 2", "Speler 1, Speler 2 en Speler 3"
    private static func opsomming(_ l: [String]) -> String {
        guard l.count > 1, let laatste = l.last else { return l.first ?? "" }
        return l.dropLast().joined(separator: ", ") + " en " + laatste
    }

    private static func blok(_ soort: String, _ x: [String: Any] = [:]) -> [String: Any] {
        x.merging(["soort": soort]) { a, _ in a }
    }

    // MARK: - Jouw ronde

    private static func jouwRonde(_ data: PouleData) -> [String: Any] {
        let r = ronde
        let ms = gespeeld(data, r)
        let nu = data.stand(tot: r, extras: true), was = data.stand(tot: r - 1, extras: true)
        let totaal: Int = data.spelers.reduce(0) { $0 + data.rondePunten(r, $1, live: false) }
        let gemiddeld: Int = totaal / max(data.spelers.count, 1)
        let winnaars = data.rondeWinnaars(r)
        var kaarten: [String: Any] = [:]
        for (i, p) in data.spelers.enumerated() {
            let pts = data.rondePunten(r, p, live: false)
            let sterk = pts >= gemiddeld
            var aantalExact = 0, aantalGoed = 0
            var beste: (m: Wedstrijd, pts: Int)?
            for m in ms {
                guard let u = data.punten(r, m, p, live: false) else { continue }
                if u.niveau == .exact { aantalExact += 1 } else if u.niveau == .goed { aantalGoed += 1 }
                if u.pts > (beste?.pts ?? 0) { beste = (m, u.pts) }
            }
            var kop = sterk ? "Een degelijke ronde" : "Volgende ronde beter"
            if winnaars.contains(p) { kop = "De ronde is voor jou" }
            let telling = "Van de \(ms.count) wedstrijden had je er \(aantalExact) precies goed. Bij \(aantalGoed) andere had je de juiste winnaar."
            var b: [[String: Any]] = [
                blok("cijfer", ["getal": pts, "label": "punten deze ronde", "toon": sterk ? "positief" : "neutraal"]),
                blok("tekst", ["tekst": telling]),
            ]
            if let beste {
                b.append(blok("wedstrijd", ["wedstrijd": beste.m.id, "tekst": "Jouw beste voorspelling van de ronde."]))
            }
            let a = plek(was, p), z = plek(nu, p)
            let standTekst: String
            if z < a { standTekst = "Je klimt van plek \(a) naar plek \(z)." }
            else if z > a { standTekst = "Je zakt van plek \(a) naar plek \(z)." }
            else { standTekst = "Je blijft op dezelfde plek." }
            b.append(blok("stand", ["tekst": standTekst]))
            let ander = data.spelers[(i + 1) % data.spelers.count]
            let verschil = pts - data.rondePunten(r, ander, live: false)
            let duelTekst: String
            if verschil > 0 { duelTekst = "Deze ronde win je het duel met \(punten(verschil)) verschil." }
            else if verschil < 0 { duelTekst = "Deze ronde verlies je het duel met \(punten(-verschil)) verschil." }
            else { duelTekst = "Deze ronde precies gelijk." }
            b.append(blok("duel", ["speler": ander, "tekst": duelTekst]))
            b.append(blok("verloop"))
            kaarten[p] = ["kop": kop, "blokken": b] as [String: Any]
        }
        return ["state": "ok", "round": r, "spelers": kaarten]
    }

    // MARK: - Terugblik en voorbeschouwing

    private static func terugblik(_ data: PouleData) -> [String: Any] {
        let r = ronde
        let ms = gespeeld(data, r)
        let goals: Int = ms.reduce(0) { t, m in
            let u = parseScore(m.result) ?? (0, 0)
            return t + u.0 + u.1
        }
        let stand = data.competitieStand(live: false, tot: r)
        let koploper = stand.first?.club ?? ""
        let nummer2 = stand.dropFirst().first?.club ?? ""
        let winnaars = data.rondeWinnaars(r)
        let top: Int = winnaars.first.map { data.rondePunten(r, $0, live: false) } ?? 0

        var poule: [String] = []
        if let dag = ms.first(where: \.isWvdD) {
            let n = exact(data, r, dag).count
            var wie = "\(n) deelnemers hadden"
            if n == 0 { wie = "Niemand had" }
            if n == 1 { wie = "Eén deelnemer had" }
            poule.append("\(wie) de Wedstrijd van de Dag precies goed.")
        }
        if !winnaars.isEmpty {
            let werkwoord = winnaars.count == 1 ? "pakte" : "pakten"
            poule.append("\(opsomming(winnaars)) \(werkwoord) met \(punten(top)) de meeste punten van de ronde.")
        }
        let wedstrijden: [[String: Any]] = ms.prefix(3).map { m in
            let u = parseScore(m.result) ?? (0, 0)
            let kop: String, tekst: String
            if u.0 > u.1 {
                kop = "\(m.home) houdt de punten thuis"
                tekst = "\(m.home) was de betere ploeg en won met \(u.0)-\(u.1)."
            } else if u.0 < u.1 {
                kop = "\(m.away) wint buiten de deur"
                tekst = "\(m.away) nam de punten mee naar huis: het werd \(u.0)-\(u.1)."
            } else {
                kop = "\(m.home) en \(m.away) delen de punten"
                tekst = "Twee ploegen die elkaar in evenwicht hielden: \(u.0)-\(u.1)."
            }
            return ["id": m.id, "titel": kop, "tekst": tekst]
        }
        return [
            "state": "ok",
            "titel": "Doelpuntenfestijn aan de kust",
            "inleiding": ["Een middag vol doelpunten: in ronde \(r) vielen er \(goals) in \(ms.count) wedstrijden.",
                          "\(koploper) staat na deze ronde bovenaan, met \(nummer2) op de tweede plaats."],
            "poule": poule,
            "wedstrijden": wedstrijden,
            "blokken": terugblikBlokken(data, ms: ms, goals: goals, stand: stand),
        ]
    }

    private static func terugblikBlokken(_ data: PouleData, ms: [Wedstrijd], goals: Int, stand: [PouleData.ClubRij]) -> [[String: Any]] {
        let r = ronde
        var uit: [[String: Any]] = []
        // een wedstrijd die iemand precies goed had
        let gekozen = ms.first { !exact(data, r, $0).isEmpty } ?? ms.first
        if let m = gekozen {
            let wie = exact(data, r, m)
            var tekst = "\(wie.count) deelnemers zagen dit aankomen."
            if wie.isEmpty { tekst = "" }
            if wie.count == 1 { tekst = "Maar één deelnemer zag dit aankomen." }
            uit.append(blok("wedstrijd", ["na": 0, "wedstrijd": m.id, "exact": wie, "tekst": tekst]))
        }
        uit.append(blok("cijfer", ["na": 0, "getal": goals, "label": "doelpunten deze ronde"]))

        // de bovenste vijf clubs, met de grootste klimmer uitgelicht
        var clubWas: [String: Int] = [:]
        for x in data.competitieStand(live: false, tot: r - 1) { clubWas[x.club] = x.pos }
        let vijf = Array(stand.prefix(5))
        func winst(_ x: PouleData.ClubRij) -> Int { (clubWas[x.club] ?? x.pos) - x.pos }
        if let klimmer = vijf.max(by: { winst($0) < winst($1) }) {
            let omhoog = winst(klimmer) > 0
            let clubRijen: [[String: Any]] = vijf.map { x in
                ["plek": x.pos, "club": x.club, "gespeeld": x.gs, "punten": x.pts, "was": clubWas[x.club] ?? x.pos]
            }
            let tekst: String = omhoog ? "\(klimmer.club) klimt naar plek \(klimmer.pos)." : "Bovenin blijft alles bij het oude."
            uit.append(blok("stand", ["na": 1, "club": klimmer.club, "tekst": tekst, "rijen": clubRijen]))
        }

        // de bovenste vijf van de poule, en jezelf als je daar niet bij staat
        let nu = data.stand(tot: r, extras: true), was = data.stand(tot: r - 1, extras: true)
        var getoond: [PouleData.StandRij] = Array(nu.prefix(5))
        if let ik = nu.first(where: { $0.p == data.ik }), !getoond.contains(where: { $0.p == ik.p }) { getoond.append(ik) }
        let rijen: [[String: Any]] = getoond.map { x in
            ["plek": x.rank, "naam": x.p, "punten": x.pts, "ronde": data.rondePunten(r, x.p, live: false), "was": plek(was, x.p)]
        }
        uit.append(blok("klassement", ["na": 1, "rijen": rijen]))
        uit.append(blok("verloop", ["na": 9]))
        uit.append(blok("bestaatniet", ["na": 0]))   // een soort die de app niet kent wordt overgeslagen
        return uit
    }

    private static func voorbeschouwing(_ data: PouleData) -> [String: Any] {
        let open = data.wedstrijden(ronde + 1).filter { !Tijd.opSlot($0) }
        var plekken: [String: Int] = [:]
        for x in data.competitieStand(live: false, tot: ronde) { plekken[x.club] = x.pos }
        var inleiding = "Er staan nog \(open.count) wedstrijden op het programma."
        if let dag = open.first(where: \.isWvdD) {
            inleiding = "Deze ronde staat in het teken van de Wedstrijd van de Dag: \(dag.home) tegen \(dag.away)."
        }
        let wedstrijden: [[String: Any]] = open.prefix(3).map { m in
            let h = plekken[m.home] ?? 0, a = plekken[m.away] ?? 0
            return ["id": m.id, "titel": "Nummer \(h) tegen nummer \(a)",
                    "tekst": "\(m.home) begon als nummer \(h) aan deze ronde, \(m.away) als nummer \(a)."]
        }
        return ["state": "ok", "titel": "Alles op scherp voor de Wedstrijd van de Dag",
                "inleiding": [inleiding], "wedstrijden": wedstrijden]
    }

    // MARK: - Seizoensprijzen

    private static func prijzen(_ data: PouleData) -> [String: Any] {
        let stand = data.stand(tot: ronde, extras: true)
        let kampioenen = stand.filter { $0.rank == 1 }.map(\.p)
        let top = stand.first?.pts ?? 0
        let derde = stand.count > 2 ? stand[2].pts : top
        var tel: [String: Int] = [:]
        for r in data.rondeNummers where r <= ronde {
            for m in gespeeld(data, r) {
                for p in exact(data, r, m) { tel[p, default: 0] += 1 }
            }
        }
        let meeste = tel.values.max() ?? 0
        let exactWinnaars = data.spelers.filter { (tel[$0] ?? 0) == meeste }
        let lijst: [[String: Any]] = [
            ["naam": "Herfstkampioen", "uitleg": "Bovenaan na de eerste helft", "winnaars": kampioenen, "waarde": top,
             "tekst": "Met \(punten(top)) bovenaan halverwege het seizoen."],
            ["naam": "Exactkoning", "uitleg": "De meeste exacte uitslagen", "winnaars": exactWinnaars, "waarde": "\(meeste) exact",
             "tekst": "\(opsomming(exactWinnaars)) had \(meeste) keer de uitslag precies goed."],
        ]
        return [
            "state": "ok", "titel": "De herfst van de poule", "upto": ronde,
            "at": Timestamp(date: Date.now.addingTimeInterval(-2 * 86_400)),
            "inleiding": ["Halverwege het seizoen delen we de eerste prijzen uit.",
                          "De nummer drie staat \(punten(top - derde)) achter de koploper."],
            "prijzen": lijst,
        ]
    }
}
