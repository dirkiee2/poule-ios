import Foundation

/// Nieuws over de clubs (`season/nieuws`, gemaakt door de meldingentaak): kop en samenvatting in eigen woorden
/// door Claude, met bron en link. Zelfde lijst als `nwItems` in de webapp.
extension PouleData {
    struct NieuwsBericht: Identifiable, Sendable, Hashable {
        let id: String
        let kop: String
        let samenvatting: String
        let bron: String
        let url: String
        let at: Double
        let clubs: [String]
    }

    static let nieuwsId = "nieuws"

    func nieuws(club: String? = nil) -> [NieuwsBericht] {
        let ruw = seizoen[Self.nieuwsId]?["items"] as? [[String: Any]] ?? []
        let lijst: [NieuwsBericht] = ruw.compactMap { x in
            guard let id = x["id"] as? String, let kop = x["kop"] as? String, !kop.isEmpty else { return nil }
            let at: Double = (x["at"] as? Double) ?? Double(x["at"] as? Int ?? 0)
            return NieuwsBericht(id: id, kop: kop, samenvatting: x["sam"] as? String ?? "", bron: x["bron"] as? String ?? "",
                                 url: x["url"] as? String ?? "", at: at, clubs: x["clubs"] as? [String] ?? [])
        }
        guard let club else { return lijst }
        return lijst.filter { $0.clubs.contains(club) }
    }
}

extension Tijd {
    /// "vandaag 14:05", "gisteren 09:30", "di 14:05" of "3 dec" (`whenShort`).
    static func wanneer(_ ms: Double, nu: Date = .now) -> String {
        let d = Date(timeIntervalSince1970: ms / 1000)
        let klok = klok(ms)
        let dagen = kalender.dateComponents([.day], from: kalender.startOfDay(for: d), to: kalender.startOfDay(for: nu)).day ?? 99
        let f = DateFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.timeZone = zone
        switch dagen {
        case 0: return "vandaag \(klok)"
        case 1: return "gisteren \(klok)"
        case 2..<7:
            f.dateFormat = "EEE"
            return "\(f.string(from: d)) \(klok)"
        default:
            let zelfdeJaar = kalender.component(.year, from: d) == kalender.component(.year, from: nu)
            f.dateFormat = zelfdeJaar ? "d MMM" : "d MMM yyyy"
            return f.string(from: d)
        }
    }
}
