import Foundation
@preconcurrency import FirebaseFirestore

/// Beheer → Spelers en accounts (`beheerSpelers`, `lastSaved`, `unclaim`) en Topscorers plakken (`parseTops`/`saveTops`).
extension PouleData {
    struct Koppeling: Sendable, Equatable {
        let email: String
        let uid: String
        /// Grafsteen na "Account verwijderen": `{uid: '', email: '', verwijderd: <tijd>}`. De naam is bewust nog niet vrij.
        var verwijderd = false
    }

    func laadKoppelingen() async -> [String: Koppeling] {
        if proef {
            var o: [String: Koppeling] = [:]
            for (i, p) in spelers.enumerated() where i != 6 { o[p] = Koppeling(email: "speler\(i + 1)@voorbeeld.nl", uid: "uid\(i + 1)") }
            return o
        }
        let q = Firestore.firestore().collection("players")
        return await withCheckedContinuation { (c: CheckedContinuation<[String: Koppeling], Never>) in
            q.getDocuments { snap, _ in
                var o: [String: Koppeling] = [:]
                for d in snap?.documents ?? [] {
                    let x = d.data()
                    o[d.documentID] = Koppeling(email: x["email"] as? String ?? "", uid: x["uid"] as? String ?? "",
                                                  verwijderd: x["verwijderd"] != nil)
                }
                c.resume(returning: o)
            }
        }
    }

    /// Laatst zelf iets opgeslagen bij Invullen (de startdata en aanpassingen door de beheerder tellen niet mee).
    func laatstIngevuld(_ p: String, koppeling: Koppeling?) -> (ms: Double, r: Int)? {
        let eigen = [koppeling?.email, koppeling?.uid].compactMap { $0?.lowercased() }.filter { !$0.isEmpty }
        var beste: (ms: Double, r: Int)?
        for r in rondeNummers {
            guard let v = voorspelling(r, p), v.bijgewerkt > 0 else { continue }
            let door = v.door.lowercased()
            if door == "import" || (!door.isEmpty && !eigen.contains(door)) { continue }
            let ms = v.bijgewerkt * 1000
            if beste == nil || ms > beste!.ms { beste = (ms, r) }
        }
        return beste
    }

    /// Koppeling losmaken: `players/<naam>` en `users/<uid>` weg; daarna kan de deelnemer opnieuw kiezen.
    func maakKoppelingLos(_ p: String, _ k: Koppeling) async throws {
        if proef { throw BeheerFout.melding("Proefmodus: er is niets veranderd.") }
        let db = Firestore.firestore()
        let b = db.batch()
        b.deleteDocument(db.collection("players").document(p))
        if !k.uid.isEmpty { b.deleteDocument(db.collection("users").document(k.uid)) }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            b.commit { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }

    // MARK: - Topscorers plakken

    struct TopscorerRegel: Sendable, Equatable {
        let naam: String
        let club: String
        let goals: Int
        let assists: Int
    }

    /// Eén speler per regel: `Naam | Club | Goals | Assists` (ook tab of puntkomma; nummering vooraan mag).
    func leesTopscorers(_ raw: String) -> [TopscorerRegel] {
        Self.leesTopscorers(raw, clubs: clubs)
    }

    nonisolated static func leesTopscorers(_ raw: String, clubs: [String]) -> [TopscorerRegel] {
        var uit: [TopscorerRegel] = []
        for regel0 in raw.components(separatedBy: "\n") {
            var regel = regel0.trimmingCharacters(in: .whitespaces)
            if let r = regel.range(of: #"^\d+[.)]\s*"#, options: .regularExpression) { regel.removeSubrange(r) }
            regel = regel.trimmingCharacters(in: .whitespaces)
            if regel.isEmpty { continue }
            let delen = regel.split(whereSeparator: { $0 == "|" || $0 == "\t" || $0 == ";" })
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            guard delen.count >= 3 else { continue }
            let getal: (String) -> Int? = { s in s.allSatisfy(\.isNumber) ? Int(s) : nil }
            var goals = 0, assists = 0
            var club: [String]
            if delen.count >= 4, let a = getal(delen[delen.count - 1]), let g = getal(delen[delen.count - 2]) {
                goals = g; assists = a; club = Array(delen[1..<(delen.count - 2)])
            } else if let g = getal(delen[delen.count - 1]) {
                goals = g; club = Array(delen[1..<(delen.count - 1)])
            } else { continue }
            let c = club.joined(separator: " ")
            let echt = clubs.first { norm($0) == norm(c) } ?? c
            uit.append(TopscorerRegel(naam: delen[0].split(whereSeparator: \.isWhitespace).joined(separator: " "),
                                      club: echt, goals: goals, assists: assists))
        }
        uit.sort { a, b in
            if a.goals != b.goals { return a.goals > b.goals }
            if a.assists != b.assists { return a.assists > b.assists }
            return achternaamSleutel(a.naam) < achternaamSleutel(b.naam)
        }
        return uit
    }

    func slaTopscorersOp(_ lijst: [TopscorerRegel]) async throws {
        guard !lijst.isEmpty else { throw BeheerFout.melding("Geen spelers herkend. Gebruik per regel: Naam | Club | Goals") }
        if proef { throw BeheerFout.melding("Proefmodus: er is niets opgeslagen.") }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.timeZone = Tijd.zone
        f.dateFormat = "EEE d MMMM"
        let gegevens: [String: Any] = [
            "list": lijst.map { ["name": $0.naam, "club": $0.club, "goals": $0.goals, "assists": $0.assists] },
            "asOf": f.string(from: .now), "source": "VI.nl", "updatedAt": FieldValue.serverTimestamp(),
        ]
        let ref = Firestore.firestore().collection("season").document("topscorers")
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(gegevens) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }
}
