import Foundation
@preconcurrency import FirebaseFirestore

/// Seizoensprijzen (`season/prijzen-half` en `-eind`): winnaars uitgerekend door de meldingentaak, teksten van Claude.
extension PouleData {
    struct Prijzen: Sendable {
        let soort: String              // half of eind
        let titel: String
        let inleiding: [String]
        let upto: Int
        let at: Date?
        let prijzen: [Prijs]

        var naam: String { soort == "eind" ? "Eindprijzen van het seizoen" : "Prijzen van de eerste seizoenshelft" }
    }

    struct Prijs: Identifiable, Sendable {
        var id: String { naam }
        let naam: String
        let uitleg: String
        let winnaars: [String]
        let waarde: String
        let tekst: String
    }

    static func prijzenId(_ soort: String) -> String { "prijzen-" + soort }

    func prijzen(_ soort: String) -> Prijzen? {
        guard let x = seizoen[Self.prijzenId(soort)], x["state"] as? String == "ok",
              let titel = x["titel"] as? String, !titel.isEmpty else { return nil }
        let lijst: [Prijs] = (x["prijzen"] as? [[String: Any]] ?? []).map { z in
            let w = z["waarde"]
            let waarde: String
            if let s = w as? String { waarde = s } else if let n = w as? NSNumber { waarde = n.stringValue } else { waarde = "" }
            return Prijs(naam: z["naam"] as? String ?? "", uitleg: z["uitleg"] as? String ?? "",
                         winnaars: z["winnaars"] as? [String] ?? [], waarde: waarde, tekst: z["tekst"] as? String ?? "")
        }
        let upto: Int = (x["upto"] as? Int) ?? Int(x["upto"] as? Double ?? 0)
        return Prijzen(soort: soort, titel: titel, inleiding: x["inleiding"] as? [String] ?? [], upto: upto,
                       at: (x["at"] as? Timestamp)?.dateValue(), prijzen: lijst)
    }

    /// Op Thuis: de nieuwste prijzen, de eerste 14 dagen na het schrijven (`homePrijzen`).
    func prijzenVoorThuis() -> Prijzen? {
        for k in ["eind", "half"] {
            if let x = prijzen(k), let at = x.at, tik.timeIntervalSince(at) < 14 * 86_400 { return x }
        }
        return nil
    }
}
