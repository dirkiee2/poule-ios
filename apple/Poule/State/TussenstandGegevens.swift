import Foundation
@preconcurrency import FirebaseFirestore

/// Tussenstand zelf invullen als de beheerder live standen op handmatig heeft gezet (`canLive`/`saveLive`),
/// en de schakelaar zelf (`season/app.manualLive`, alleen beheerder).
extension PouleData {
    /// Mag ik een tussenstand invullen bij deze wedstrijd?
    func magTussenstand(_ m: Wedstrijd) -> Bool {
        handmatigLive && (spelers.contains(ik) || isBeheerder) && Tijd.begonnen(m, nu: tik) && parseScore(m.result) == nil
    }

    /// Wat er nu staat: thuis, uit, 1e goal thuis, 1e goal uit.
    func tussenstandConcept(_ r: Int, _ m: Wedstrijd) -> (h: String, a: String, sh: String, sa: String) {
        let l = handmatig[Ronde.docId(r)]?[m.id] ?? [:]
        let s = parseScore(l["score"] as? String)
        return (s.map { String($0.0) } ?? "", s.map { String($0.1) } ?? "", l["sh"] as? String ?? "", l["sa"] as? String ?? "")
    }

    /// Leeg = tussenstand wissen. Gooit een fout met een Nederlandse tekst.
    func slaTussenstandOp(_ r: Int, _ m: Wedstrijd, h: String, a: String, sh: String, sa: String) async throws {
        guard Tijd.begonnen(m, nu: tik) else { throw BeheerFout.melding("Deze wedstrijd is nog niet begonnen.") }
        let h = h.trimmingCharacters(in: .whitespaces), a = a.trimmingCharacters(in: .whitespaces)
        let waarde: Any
        if h.isEmpty && a.isEmpty {
            waarde = FieldValue.delete()
        } else if let hi = Int(h), let ai = Int(a), (0...99).contains(hi), (0...99).contains(ai) {
            var v: [String: Any] = ["score": "\(hi)-\(ai)", "by": spelers.contains(ik) ? ik : "Beheerder",
                                    "at": FieldValue.serverTimestamp()]
            if m.isWvdD {
                v["sh"] = hi > 0 ? sh.trimmingCharacters(in: .whitespaces) : ""
                v["sa"] = ai > 0 ? sa.trimmingCharacters(in: .whitespaces) : ""
            }
            waarde = v
        } else {
            throw BeheerFout.melding("Vul beide scores in.")
        }
        if proef { throw BeheerFout.melding("Proefmodus: er is niets opgeslagen.") }
        let ref = Firestore.firestore().collection("live").document(Ronde.docId(r))
        let gegevens: [String: Any] = ["round": r, "scores": [m.id: waarde]]
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(gegevens, merge: true) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }

    /// Beheerder: live standen automatisch (Flashscore) of handmatig (deelnemers vullen in).
    func zetHandmatigLive(_ aan: Bool) async throws {
        if proef { throw BeheerFout.melding("Proefmodus: er is niets opgeslagen.") }
        let ref = Firestore.firestore().collection("season").document("app")
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(["manualLive": aan], merge: true) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }
}
