import Foundation
@preconcurrency import FirebaseFirestore

/// Gemelde inhoud (`beheer/meldingen`, gezet door poule-hulp `POST /melden`): opmerkingen, bijnamen en foto's
/// die een deelnemer gemeld heeft. De beheerder haalt ze binnen 24 uur weg (App Store-regel 1.2).
struct GemeldItem: Identifiable, Equatable, Sendable {
    let id: String
    let soort: String
    let van: String
    let door: String
    let ronde: Int?
    let wedstrijd: String?
    let tekst: String?
    let at: Date?
    let klaar: Bool

    /// De open meldingen eerst, daarbinnen de nieuwste eerst.
    static func lees(_ d: [String: Any]?) -> [GemeldItem] {
        let ruw = (d?["lijst"] as? [[String: Any]]) ?? []
        let items: [(Int, GemeldItem)] = ruw.enumerated().compactMap { i, x in
            guard let id = x["id"] as? String else { return nil }
            let ms = PouleData.tijdMs(x["at"])
            let ronde = (x["ronde"] as? NSNumber)?.intValue
            return (i, GemeldItem(id: id, soort: x["soort"] as? String ?? "", van: x["van"] as? String ?? "",
                                  door: x["door"] as? String ?? "", ronde: ronde,
                                  wedstrijd: x["wedstrijd"] as? String, tekst: x["tekst"] as? String,
                                  at: ms.map { Date(timeIntervalSince1970: $0 / 1000) }, klaar: x["klaar"] as? Bool ?? false))
        }
        return items.sorted { a, b in
            if a.1.klaar != b.1.klaar { return !a.1.klaar }
            let ta = a.1.at?.timeIntervalSince1970 ?? 0, tb = b.1.at?.timeIntervalSince1970 ?? 0
            if ta != tb { return ta > tb }
            return a.0 < b.0
        }.map(\.1)
    }
}

extension PouleData {
    private static func wacht(_ start: (@escaping (Error?) -> Void) -> Void) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            start { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }

    /// Haalt één gemelde opmerking weg (`reacties/<ronde>_<naam>` → veld `c.<wedstrijd>`).
    func wisOpmerking(ronde: Int, wedstrijd: String, van: String) async throws {
        guard !proef else { return }
        let ref = Firestore.firestore().collection("reacties").document(Self.reactieId(ronde, van))
        try await Self.wacht { klaar in
            ref.updateData(["c.\(wedstrijd)": FieldValue.delete()], completion: klaar)
        }
    }

    /// Haalt een gemelde bijnaam weg (`profiles/<naam>` → `nick`).
    func wisBijnaam(van: String) async throws {
        guard !proef else { return }
        let ref = Firestore.firestore().collection("profiles").document(van)
        try await Self.wacht { klaar in
            ref.setData(["nick": FieldValue.delete()], merge: true, completion: klaar)
        }
    }

    /// Haalt een gemelde profielfoto weg (kleine foto in `profiles/<naam>` en de grote in `fotos/<naam>`).
    func wisFoto(van: String) async throws {
        guard !proef else { return }
        let db = Firestore.firestore()
        let profiel = db.collection("profiles").document(van)
        let groot = db.collection("fotos").document(van)
        try await Self.wacht { klaar in
            profiel.setData(["foto": FieldValue.delete()], merge: true, completion: klaar)
        }
        try await Self.wacht { klaar in groot.delete(completion: klaar) }
    }

    /// Zet `klaar: true` bij één melding; leest het document opnieuw en wijzigt alleen dat ene id.
    func markeerKlaar(_ id: String) async throws {
        guard !proef else { return }
        try await Self.markeerKlaarTransactie(id)
    }

    // Niet aan de hoofddraad gebonden: Firestore roept de transactie op een eigen wachtrij aan.
    private nonisolated static func markeerKlaarTransactie(_ id: String) async throws {
        let db = Firestore.firestore()
        let ref = db.collection("beheer").document("meldingen")
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            db.runTransaction({ tx, fout -> Any? in
                let snap: DocumentSnapshot
                do { snap = try tx.getDocument(ref) } catch {
                    fout?.pointee = error as NSError
                    return nil
                }
                var lijst = (snap.data()?["lijst"] as? [[String: Any]]) ?? []
                for i in lijst.indices where lijst[i]["id"] as? String == id { lijst[i]["klaar"] = true }
                tx.updateData(["lijst": lijst], forDocument: ref)
                return nil
            }, completion: { _, fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            })
        }
    }
}
