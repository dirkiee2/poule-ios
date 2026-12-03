import Foundation
import FirebaseAuth
@preconcurrency import FirebaseFirestore

/// Beheer: herinnering of testmelding sturen via poule-hulp (`sendMelding`/`remindGo`/`testPush` in de webapp)
/// en de controle met VI.nl (`ctlOpen`/`ctlTake`/`ctlOk`).
extension PouleData {
    /// Toestellen met meldingen per deelnemer (`push` = webapp, `pushapp` = iPhone-app). Alleen de beheerder mag dit lezen.
    func toestellenPerSpeler() async -> [String: Int] {
        guard !proef else { return [spelers.first ?? "": 1] }
        let db = Firestore.firestore()
        var o: [String: Int] = [:]
        for naam in ["push", "pushapp"] {
            let q = db.collection(naam)
            let wie: [String] = await withCheckedContinuation { (c: CheckedContinuation<[String], Never>) in
                q.getDocuments { snap, _ in
                    c.resume(returning: (snap?.documents ?? []).compactMap { $0.data()["player"] as? String })
                }
            }
            for p in wie { o[p, default: 0] += 1 }
        }
        return o
    }

    /// POST naar `hulpUrl/melding` met het inlogbewijs; geeft het antwoord van poule-hulp als tekst.
    func stuurMelding(_ body: [String: Any]) async -> (tekst: String, fout: Bool) {
        if proef { return ("Proefmodus: er is niets verstuurd.", false) }
        guard let basis = hulpUrl, !basis.isEmpty,
              let url = URL(string: (basis.hasSuffix("/") ? String(basis.dropLast()) : basis) + "/melding") else {
            return ("Het tweede programma bij Cloudflare is nog niet ingesteld.", true)
        }
        do {
            guard let gebruiker = Auth.auth().currentUser else { return ("Je bent niet ingelogd.", true) }
            let tok = try await gebruiker.getIDToken()
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "content-type")
            req.setValue("Bearer " + tok, forHTTPHeaderField: "authorization")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (d, antwoord) = try await URLSession.shared.data(for: req)
            guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
                let st = (antwoord as? HTTPURLResponse)?.statusCode ?? 0
                return ("Antwoord van Cloudflare niet te lezen (\(st))", true)
            }
            return Self.meldingTekst(j, naam: { self.naam($0) })
        } catch {
            return ("Versturen lukte niet: \(error.localizedDescription)", true)
        }
    }

    /// `meldingTekst`: wat poule-hulp heeft gedaan, in een zin.
    static func meldingTekst(_ j: [String: Any], naam: (String) -> String) -> (tekst: String, fout: Bool) {
        if let f = j["fout"] as? String { return (f, true) }
        func lijst(_ k: String, _ t: String) -> String? {
            let a = j[k] as? [String] ?? []
            return a.isEmpty ? nil : "\(t) \(a.map(naam).joined(separator: ", "))."
        }
        let delen = [lijst("verstuurd", "Verstuurd aan"), lijst("geenToestel", "Geen toestel met meldingen:"),
                     lijst("uitgezet", "Herinneringen staan uit bij"), lijst("mislukt", "Mislukt bij")].compactMap { $0 }
        return (delen.isEmpty ? "Er is niets verstuurd." : delen.joined(separator: " "), false)
    }

    // MARK: - Controle met VI.nl (`season/controle`, gevuld door de meldingentaak)

    struct Controle: Identifiable, Sendable {
        let id: String           // sleutel in `items`
        let ronde: Int
        let mid: String
        let wedstrijd: String    // "Thuis – Uit"
        let soort: String        // uitslag, ontbreekt, scorers, tijd, datum, status
        let vi: String
        let app: String
        let viDatum: String
        let viTijd: String
        let viSh: String
        let viSa: String
        let viMakers: Bool
        let sig: String
        let url: String
        let doorClaude: Bool
    }

    static let controleId = "controle"

    /// Open verschillen (`ctlOpen`): twee keer gezien, niet weggeklikt, en nog steeds anders dan het concept.
    func controles(_ concept: [Int: [BeheerWedstrijd]]) -> [Controle] {
        guard let c = seizoen[Self.controleId], let items = c["items"] as? [String: Any] else { return [] }
        let weg = c["dismissed"] as? [String: Any] ?? [:]
        var uit: [Controle] = []
        for (k, v) in items {
            guard let it = v as? [String: Any], ((it["count"] as? NSNumber)?.intValue ?? 0) >= 2 else { continue }
            let sig = it["sig"].map { "\($0)" } ?? ""
            if let w = weg[k], "\(w)" == sig { continue }
            let thuis: String = it["home"] as? String ?? ""
            let uitploeg: String = it["away"] as? String ?? ""
            let x = Controle(id: k, ronde: (it["round"] as? NSNumber)?.intValue ?? 0, mid: it["mid"] as? String ?? "",
                             wedstrijd: thuis + " – " + uitploeg,
                             soort: it["kind"] as? String ?? "", vi: it["vi"] as? String ?? "", app: it["app"] as? String ?? "",
                             viDatum: it["viDate"] as? String ?? "", viTijd: it["viTime"] as? String ?? "",
                             viSh: it["viSh"] as? String ?? "", viSa: it["viSa"] as? String ?? "",
                             viMakers: (it["viScorers"] as? String).map { !$0.isEmpty } ?? false,
                             sig: sig, url: it["url"] as? String ?? "", doorClaude: it["ai"] as? Bool ?? false)
            let ms = concept[x.ronde] ?? beheerConcept(x.ronde)
            if let m = ms.first(where: { $0.id == x.mid }), Self.controleNogAnders(x, m) { uit.append(x) }
        }
        return uit.sorted { $0.ronde != $1.ronde ? $0.ronde < $1.ronde : $0.id < $1.id }
    }

    /// `ctlStill`
    static func controleNogAnders(_ x: Controle, _ m: BeheerWedstrijd) -> Bool {
        switch x.soort {
        case "uitslag", "ontbreekt":
            let ok = !m.h.isEmpty && !m.a.isEmpty && m.h.allSatisfy(\.isNumber) && m.a.allSatisfy(\.isNumber)
            return !(ok && "\(Int(m.h) ?? -1)-\(Int(m.a) ?? -1)" == x.vi)
        case "tijd", "datum":
            return m.date != x.viDatum || (m.time.isEmpty ? Tijd.standaardAftrap : m.time) != x.viTijd
        case "scorers":
            return !zelfdeMaker(m.scorerHome, x.viSh) || !zelfdeMaker(m.scorerAway, x.viSa)
        default:
            return m.h.isEmpty || m.a.isEmpty
        }
    }

    /// `eqScorer`: zelfde naam (hoofdletters en spaties maken niet uit), of allebei een eigen doelpunt.
    static func zelfdeMaker(_ a: String, _ b: String) -> Bool {
        let k = PouleKern.gedeeld
        if k.isEigenDoelpunt(a) || k.isEigenDoelpunt(b) { return k.isEigenDoelpunt(a) && k.isEigenDoelpunt(b) }
        let n: (String) -> String = { $0.trimmingCharacters(in: .whitespaces).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        return n(a) == n(b)
    }

    /// `ctlTake`: het verschil in het concept zetten (daarna nog opslaan).
    static func neemOver(_ x: Controle, _ m: inout BeheerWedstrijd) {
        switch x.soort {
        case "uitslag", "ontbreekt":
            let d = x.vi.split(separator: "-").map(String.init)
            if d.count == 2 { m.h = d[0]; m.a = d[1] }
            if m.wvdd && x.viMakers { m.scorerHome = x.viSh; m.scorerAway = x.viSa }
        case "scorers":
            m.scorerHome = x.viSh; m.scorerAway = x.viSa
        case "tijd", "datum":
            m.date = x.viDatum
            m.time = x.viTijd == Tijd.standaardAftrap ? "" : x.viTijd
        default:
            break
        }
    }

    /// `ctlOk`: dit verschil niet meer melden.
    func controleKloptZo(_ x: Controle) async throws {
        guard !proef else { return }
        let ref = Firestore.firestore().collection("season").document(Self.controleId)
        let velden: [String: Any] = ["dismissed": [x.id: x.sig]]
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(velden, merge: true) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }

    /// `ctlDescribe`
    static func controleTekst(_ x: Controle) -> String {
        let w = x.wedstrijd
        switch x.soort {
        case "scorers": return x.app.isEmpty ? "\(w): 1e goal bij jou nog leeg, VI.nl \(x.vi)" : "\(w): 1e goal bij jou \(x.app), VI.nl \(x.vi)"
        case "ontbreekt": return "\(w): VI.nl heeft \(x.vi), bij jou nog leeg"
        case "uitslag": return "\(w): jij \(x.app), VI.nl \(x.vi)"
        case "tijd": return "\(w): aftrap bij jou \(x.app), VI.nl \(x.vi)"
        case "datum": return "\(w): bij jou \(x.app), VI.nl \(x.vi)"
        default: return "\(w): VI.nl meldt \(x.vi)"
        }
    }
}
