import Foundation

/// Twee spelers naast elkaar (`vH2H` in de webapp): per wedstrijd van een ronde en over het hele seizoen.
extension PouleData {
    struct VergelijkSeizoen: Sendable {
        var winA = 0, winB = 0, gelijk = 0, totA = 0, totB = 0
        /// Verschil per ronde vanuit A (rondes waarin al iets op slot zit).
        var perRonde: [(r: Int, d: Int)] = []
    }

    /// Standaard tegenstander: de speler één plek boven A in de stand (of de nummer 2 als A bovenaan staat).
    func standaardTegenstander(_ a: String) -> String {
        let rk = stand(tot: 99, extras: false).map(\.p)
        let rest = rk.filter { $0 != a }
        let ai = rk.firstIndex(of: a) ?? 0
        if rest.isEmpty { return spelers.first { $0 != a } ?? a }
        return rest[max(0, min(ai - 1, rest.count - 1))]
    }

    func vergelijkSeizoen(_ a: String, _ b: String) -> VergelijkSeizoen {
        var s = VergelijkSeizoen()
        for r in rondeNummers where wedstrijden(r).contains(where: { Tijd.opSlot($0, nu: tik) }) {
            let pa = rondePunten(r, a), pb = rondePunten(r, b)
            s.totA += pa
            s.totB += pb
            let ms = wedstrijden(r)
            if !ms.isEmpty && ms.allSatisfy({ parseScore($0.result) != nil }) {
                if pa > pb { s.winA += 1 } else if pb > pa { s.winB += 1 } else { s.gelijk += 1 }
            }
            s.perRonde.append((r: r, d: pa - pb))
        }
        return s
    }
}

/// +3, −2 of 0 (`signed` in de webapp).
func metTeken(_ n: Int) -> String { n > 0 ? "+\(n)" : (n < 0 ? "−\(-n)" : "0") }
