import Foundation
@preconcurrency import FirebaseFirestore

/// Beheer: extra voorspellingen aanpassen en de werkelijke uitkomst invullen (`saveExtra`),
/// en de selectie van een club bewerken (`saveSquad`). Alleen de beheerder mag hier schrijven.
extension PouleData {
    static let echteUitkomst = "__final"

    /// Wat er nu staat voor een deelnemer of voor de werkelijke uitkomst: 18 plekken + topscorer.
    func extraConcept(_ doel: String) -> (stand: [String], topscorer: String) {
        let bron: [String: Any] = doel == Self.echteUitkomst ? (finale ?? [:]) : (extras[doel] ?? [:])
        var stand = bron["standing"] as? [String] ?? []
        if stand.count < 18 { stand += Array(repeating: "", count: 18 - stand.count) }
        return (Array(stand.prefix(18)), bron["topscorer"] as? String ?? "")
    }

    /// De eerste club die twee keer voorkomt, of nil.
    nonisolated static func dubbeleClub(_ stand: [String]) -> String? {
        var gezien = Set<String>()
        for t in stand where !t.isEmpty {
            if gezien.contains(t) { return t }
            gezien.insert(t)
        }
        return nil
    }

    func extraCompleet(_ p: String) -> Bool {
        !topscorerVoorspelling(p).isEmpty && eindstandVoorspelling(p).contains { !$0.isEmpty }
    }

    /// Namen om uit te kiezen bij de topscorer: de topscorerslijst, eerdere doelpuntenmakers en wat al voorspeld is.
    func bekendeSpelers() -> [String] {
        var s = Set<String>()
        for t in topscorers { s.insert(t.naam) }
        for r in rondeNummers {
            for m in wedstrijden(r) {
                for n in [m.scorerHome, m.scorerAway] where !n.isEmpty && !PouleKern.gedeeld.isEigenDoelpunt(n) { s.insert(n.trimmingCharacters(in: .whitespaces)) }
            }
        }
        for p in spelers where !topscorerVoorspelling(p).isEmpty { s.insert(topscorerVoorspelling(p)) }
        return s.sorted { Self.achternaamSleutel($0) < Self.achternaamSleutel($1) }
    }

    func slaExtraOp(_ doel: String, stand: [String], topscorer: String) async throws {
        if let d = Self.dubbeleClub(stand) { throw BeheerFout.melding("\(d) staat er twee keer in.") }
        let gegevens: [String: Any] = ["standing": stand, "topscorer": topscorer.trimmingCharacters(in: .whitespaces)]
        if proef { throw BeheerFout.melding("Proefmodus: er is niets opgeslagen.") }
        let db = Firestore.firestore()
        let ref = doel == Self.echteUitkomst ? db.collection("season").document("final") : db.collection("extras").document(doel)
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(gegevens) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }

    // MARK: - Selecties

    static let posities: [(String, String)] = [("K", "Keepers"), ("V", "Verdedigers"), ("M", "Middenvelders"), ("A", "Aanvallers")]

    /// De selectie als tekst om te bewerken: kopje per positie, één speler per regel.
    func selectieTekst(_ club: String) -> String {
        (selecties[slug(club)] ?? []).map { g in ([g.groep] + g.namen).joined(separator: "\n") }.joined(separator: "\n\n")
    }

    /// Tekst → posities (`saveSquad`): kopjes Keepers/Verdedigers/… wisselen de positie, dubbele namen vallen weg.
    nonisolated static func leesSelectieTekst(_ raw: String) -> [String: [String]] {
        let kop: [String: String] = ["keepers": "K", "keeper": "K", "doelmannen": "K", "verdedigers": "V", "verdediger": "V",
                                     "middenvelders": "M", "middenvelder": "M", "aanvallers": "A", "aanvaller": "A", "spelers": "M"]
        var pos: [String: [String]] = ["K": [], "V": [], "M": [], "A": []]
        var nu = "M"
        var gezien = Set<String>()
        for regel in raw.components(separatedBy: "\n") {
            let x = regel.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if x.isEmpty { continue }
            if let h = kop[x.lowercased().replacingOccurrences(of: ":", with: "")] { nu = h; continue }
            let n = norm(x)
            if gezien.contains(n) { continue }
            gezien.insert(n)
            pos[nu, default: []].append(x)
        }
        return pos
    }

    func slaSelectieOp(_ club: String, tekst: String) async throws -> Int {
        let pos = Self.leesSelectieTekst(tekst)
        let spelersLijst = Self.posities.flatMap { pos[$0.0] ?? [] }
        if proef { throw BeheerFout.melding("Proefmodus: er is niets opgeslagen.") }
        let ref = Firestore.firestore().collection("squads").document(slug(club))
        let gegevens: [String: Any] = ["team": club, "pos": pos, "players": spelersLijst, "updatedAt": FieldValue.serverTimestamp()]
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(gegevens) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
        return spelersLijst.count
    }
}
