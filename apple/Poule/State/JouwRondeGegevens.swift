import Foundation

/// "Jouw ronde" (`season/jouwronde-rXX`): per deelnemer een kaart die Claude na een complete ronde samenstelt
/// uit vaste bouwstenen (`BLOKKEN` in scripts/jouwronde.mjs). Claude levert alleen tekst en verwijzingen
/// (wedstrijd-id, naam van een deelnemer); de app tekent elk blok zelf met zijn eigen gegevens.
/// Een soort die de app (nog) niet kent, wordt overgeslagen.
extension PouleData {
    struct JouwRonde: Sendable {
        let r: Int
        let kop: String
        let blokken: [JouwBlok]
    }

    struct JouwBlok: Identifiable, Sendable {
        enum Soort: String, Sendable { case tekst, wedstrijd, cijfer, stand, verloop, duel, citaat }
        enum Toon: String, Sendable { case positief, negatief, neutraal }
        let id: Int
        let soort: Soort
        let tekst: String
        let wedstrijd: String
        let speler: String
        let getal: Int?
        let label: String
        let toon: Toon
    }

    static func jouwrondeId(_ r: Int) -> String { "jouwronde-r" + pad2(r) }

    /// De kaart van deelnemer `p` voor ronde `r`, als die er is.
    func jouwRonde(_ r: Int, _ p: String) -> JouwRonde? {
        guard let x = seizoen[Self.jouwrondeId(r)], x["state"] as? String == "ok",
              let k = (x["spelers"] as? [String: Any])?[p] as? [String: Any],
              let kop = k["kop"] as? String, !kop.isEmpty else { return nil }
        let ruw = k["blokken"] as? [[String: Any]] ?? []
        let blokken: [JouwBlok] = ruw.enumerated().compactMap { i, b in
            guard let s = (b["soort"] as? String).flatMap(JouwBlok.Soort.init(rawValue:)) else { return nil }
            let getal: Int? = (b["getal"] as? Int) ?? (b["getal"] as? NSNumber)?.intValue
            return JouwBlok(id: i, soort: s, tekst: b["tekst"] as? String ?? "", wedstrijd: b["wedstrijd"] as? String ?? "",
                            speler: b["speler"] as? String ?? "", getal: getal, label: b["label"] as? String ?? "",
                            toon: (b["toon"] as? String).flatMap(JouwBlok.Toon.init(rawValue:)) ?? .neutraal)
        }
        return blokken.isEmpty ? nil : JouwRonde(r: r, kop: kop, blokken: blokken)
    }

    /// Plek in het klassement na elke ronde t/m `r` (voor het blok "verloop" en "stand").
    func plekken(_ p: String, tot r: Int) -> [(r: Int, plek: Int)] {
        rondeNummers.filter { $0 <= r }.compactMap { x in
            stand(tot: x, extras: true).first { $0.p == p }.map { (x, $0.rank) }
        }
    }
}
