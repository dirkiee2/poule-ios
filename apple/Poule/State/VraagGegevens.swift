import Foundation
import FirebaseAuth

/// Vraag het de poule (`vraagData`/`askPoule` in de webapp): alle uitslagen en voorspellingen als csv plus de stand
/// als JSON naar poule-hulp (`hulpUrl/vraag`); Claude rekent het antwoord uit. Alleen voor de beheerder.
extension PouleData {
    struct VraagAntwoord: Codable, Sendable, Equatable, Identifiable {
        var id: String { vraag + wanneer }
        let vraag: String
        let antwoord: String
        let wanneer: String
        var cent: Double?
    }

    static let vraagTips = [
        "Wie voorspelt het vaakst een gelijkspel?",
        "Bij welke club zit de poule er het vaakst naast?",
        "Wie had de meeste exacte uitslagen in de laatste vijf rondes?",
        "Hoeveel punten moet nummer 2 gemiddeld per ronde meer halen om nummer 1 in te halen?",
    ]

    nonisolated static func csvVeld(_ v: String) -> String {
        v.contains(where: { $0 == "\"" || $0 == "," || $0 == "\n" }) ? "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : v
    }

    /// De gegevens die Claude krijgt: precies dezelfde kolommen en velden als de webapp.
    func vraagGegevens() -> (csv: String, poule: [String: Any]) {
        var rijen: [[String]] = [["ronde", "wedstrijd", "datum", "thuis", "uit", "wedstrijd_van_de_dag", "uitslag", "speler",
                                  "voorspelling", "punten", "doelpuntenmakers_voorspeld", "doelpuntenmakers_echt"]]
        for r in rondeNummers {
            for m in wedstrijden(r) {
                let res = parseScore(m.result)
                let w = m.isWvdD
                let open = !Tijd.opSlot(m, nu: tik)
                for p in spelers {
                    // voorspellingen van anderen pas na de aftrap, net als in de app
                    let v = open && p != ik ? nil : voorspelling(r, p)
                    let ps = parseScore(v?.scores[m.id])
                    let c = res != nil && v != nil ? punten(r, m, p, live: false) : nil
                    var mk = ""
                    if w, let v {
                        let k = v.makers(m)
                        if !k.h.isEmpty || !k.a.isEmpty { mk = "\(k.h.isEmpty ? "-" : k.h) / \(k.a.isEmpty ? "-" : k.a)" }
                    }
                    let echt = w && res != nil
                        ? "\(m.scorerHome.isEmpty ? "-" : m.scorerHome) / \(m.scorerAway.isEmpty ? "-" : m.scorerAway)" : ""
                    rijen.append([String(r), m.id, m.date, m.home, m.away, w ? "ja" : "nee",
                                  res.map { "\($0.0)-\($0.1)" } ?? "", naam(p), ps.map { "\($0.0)-\($0.1)" } ?? "",
                                  c.map { String($0.pts) } ?? "", mk, echt])
                }
            }
        }
        let csv = rijen.map { $0.map(Self.csvVeld).joined(separator: ",") }.joined(separator: "\n")
        let laatste = laatsteAfgeslotenRonde()
        let rs = rondeNummers.filter(rondeHeeftUitslag)
        let o = overzicht()
        var perRonde: [String: Any] = [:]
        for p in spelers {
            var d: [String: Int] = [:]
            for r in rs { d[String(r)] = rondePunten(r, p, live: false) }
            perRonde[naam(p)] = d
        }
        var winnaars: [String: [String]] = [:]
        for r in rs { winnaars[String(r)] = (o.winnaars[r] ?? []).map { naam($0) } }
        var extra: [String: Any] = [:]
        for p in spelers {
            extra[naam(p)] = ["topscorer": topscorerVoorspelling(p), "eindstand": eindstandVoorspelling(p)]
        }
        let poule: [String: Any] = [
            "vandaag": Tijd.dag(Tijd.nuMs()),
            "vaste_stand_na_ronde": laatste,
            "deelnemers": spelers.map { ["naam": $0, "bijnaam": naam($0)] },
            "klassement": stand(tot: laatste, extras: true).map {
                ["plek": $0.rank, "naam": naam($0.p), "punten": $0.pts, "rondes_gewonnen": $0.medals] as [String: Any]
            },
            "punten_per_ronde": perRonde,
            "rondewinnaars": winnaars,
            "extra_voorspellingen": extra,
            "competitiestand": competitieStand(live: false).map {
                ["plek": $0.pos, "club": $0.club, "gespeeld": $0.gs, "punten": $0.pts, "voor": $0.dv, "tegen": $0.dt] as [String: Any]
            },
        ]
        return (csv, poule)
    }

    /// Stelt de vraag; geeft het antwoord of een fouttekst.
    func vraagHetDePoule(_ vraag: String) async -> Result<VraagAntwoord, VraagFout> {
        let txt = vraag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !txt.isEmpty else { return .failure(VraagFout(tekst: "Typ eerst een vraag.")) }
        if proef {
            let a = VraagAntwoord(vraag: txt, antwoord: "Proefmodus: hier zou het antwoord van **Claude** staan.",
                                  wanneer: Self.vraagWanneer(.now), cent: 0)
            bewaarVraag(a)
            return .success(a)
        }
        guard let basis = hulpUrl, !basis.isEmpty,
              let url = URL(string: (basis.hasSuffix("/") ? String(basis.dropLast()) : basis) + "/vraag") else {
            return .failure(VraagFout(tekst: "Nog niet ingesteld: dit werkt zodra het tweede programma bij Cloudflare staat."))
        }
        let g = vraagGegevens()
        do {
            guard let gebruiker = Auth.auth().currentUser else { return .failure(VraagFout(tekst: "Je bent niet ingelogd.")) }
            let tok = try await gebruiker.getIDToken()
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 180
            req.setValue("application/json", forHTTPHeaderField: "content-type")
            req.setValue("Bearer " + tok, forHTTPHeaderField: "authorization")
            req.httpBody = try JSONSerialization.data(withJSONObject: ["vraag": txt, "csv": g.csv, "poule": g.poule])
            let (d, antwoord) = try await URLSession.shared.data(for: req)
            guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
                let st = (antwoord as? HTTPURLResponse)?.statusCode ?? 0
                return .failure(VraagFout(tekst: "Antwoord van Cloudflare niet te lezen (\(st))"))
            }
            if let f = j["fout"] as? String { return .failure(VraagFout(tekst: f)) }
            let a = VraagAntwoord(vraag: txt, antwoord: j["antwoord"] as? String ?? "", wanneer: Self.vraagWanneer(.now),
                                  cent: (j["cent"] as? NSNumber)?.doubleValue)
            bewaarVraag(a)
            return .success(a)
        } catch {
            return .failure(VraagFout(tekst: "Vraag stellen lukte niet: \(error.localizedDescription)"))
        }
    }

    struct VraagFout: Error, Sendable { let tekst: String }

    nonisolated static func vraagWanneer(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.timeZone = Tijd.zone
        f.dateFormat = "EEE d MMM HH:mm"
        return f.string(from: d)
    }

    /// Eerdere vragen, alleen op dit toestel (zoals `poule.vragen` in de browser); hooguit 10.
    static func eerdereVragen() -> [VraagAntwoord] {
        guard let d = UserDefaults.standard.data(forKey: "pouleVragen") else { return [] }
        return (try? JSONDecoder().decode([VraagAntwoord].self, from: d)) ?? []
    }

    private func bewaarVraag(_ a: VraagAntwoord) {
        let lijst = Array(([a] + Self.eerdereVragen()).prefix(10))
        if let d = try? JSONEncoder().encode(lijst) { UserDefaults.standard.set(d, forKey: "pouleVragen") }
    }
}
