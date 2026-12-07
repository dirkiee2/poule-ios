import Foundation

/// Eén wedstrijd als zoekresultaat, inclusief het rondenummer.
struct WedstrijdTreffer: Identifiable, Equatable, Sendable {
    let r: Int
    let m: Wedstrijd
    var id: String { "\(r)-\(m.id)" }
}

/// Uitkomst van centraal zoeken over deelnemers, clubs, voetballers en wedstrijden.
struct ZoekUitkomst: Equatable, Sendable {
    let deelnemers: [String]
    let clubs: [String]
    let spelers: [SpelerKeuze]
    let wedstrijden: [WedstrijdTreffer]

    var isLeeg: Bool {
        deelnemers.isEmpty && clubs.isEmpty && spelers.isEmpty && wedstrijden.isEmpty
    }

    static let leeg = ZoekUitkomst(deelnemers: [], clubs: [], spelers: [], wedstrijden: [])
}

extension PouleData {
    /// Zoekt hoofdletter- en accent-ongevoelig in deelnemers (naam + bijnaam), clubs, voetballers en wedstrijden.
    func zoek(_ tekst: String) -> ZoekUitkomst {
        let schoon = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !schoon.isEmpty else { return .leeg }
        let z = vouw(schoon)
        let past: (String) -> Bool = { self.vouw($0).contains(z) }

        let gevondenDeelnemers = spelers.filter { p in
            past(p) || past(naam(p))
        }

        let gevondenClubs = clubs.filter(past)

        var voetballers: [SpelerKeuze] = []
        for c in clubs {
            for s in selectie(c) where past(s) {
                voetballers.append(SpelerKeuze(club: c, naam: s))
                if voetballers.count >= 30 { break }
            }
            if voetballers.count >= 30 { break }
        }

        var treffers: [WedstrijdTreffer] = []
        if let r = zoekRondeNummer(z) {
            for m in wedstrijden(r).prefix(15) {
                treffers.append(WedstrijdTreffer(r: r, m: m))
            }
        } else {
            for r in rondeNummers.reversed() {
                for m in wedstrijden(r) where past(m.home) || past(m.away) {
                    treffers.append(WedstrijdTreffer(r: r, m: m))
                    if treffers.count >= 15 { break }
                }
                if treffers.count >= 15 { break }
            }
        }

        return ZoekUitkomst(
            deelnemers: gevondenDeelnemers,
            clubs: gevondenClubs,
            spelers: voetballers,
            wedstrijden: treffers
        )
    }

    private func vouw(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    private func zoekRondeNummer(_ z: String) -> Int? {
        if let n = Int(z), rondes[n] != nil { return n }
        if z.hasPrefix("ronde") {
            let rest = z.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if let n = Int(rest), rondes[n] != nil { return n }
        }
        return nil
    }
}
