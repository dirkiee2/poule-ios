import Foundation

/// Wat er in een ronde nog ontbreekt, in de volgorde waarin de app je erheen brengt (`fillProgress`/`focusMissing`
/// in de webapp): eerst lege uitslagen, daarna de eerste doelpuntenmakers van de Wedstrijd van de Dag.
enum Ontbreekt: Hashable, Sendable {
    case score(mid: String, uit: Bool)
    case maker(mid: String, uit: Bool)

    var mid: String {
        switch self {
        case .score(let m, _), .maker(let m, _): m
        }
    }

    /// Plek op het scherm om naartoe te schuiven.
    static func schermId(_ mid: String) -> String { "invul-" + mid }
}

extension PouleData {
    /// Alles wat jij in ronde `r` nog kunt invullen en leeg is. Uitgestelde wedstrijden tellen niet mee.
    func ontbreekt(_ r: Int) -> [Ontbreekt] {
        var scores: [Ontbreekt] = [], makers: [Ontbreekt] = []
        for m in wedstrijden(r) where !Tijd.opSlot(m, nu: tik) && !Tijd.uitgesteld(m) {
            let (h, a) = vakjes(r, m)
            if Int(h) == nil { scores.append(.score(mid: m.id, uit: false)) }
            if Int(a) == nil { scores.append(.score(mid: m.id, uit: true)) }
            guard m.isWvdD, let hi = Int(h), let ai = Int(a) else { continue }
            let k = makerKeuze(r, m)
            if hi > 0 && k.h.trimmingCharacters(in: .whitespaces).isEmpty { makers.append(.maker(mid: m.id, uit: false)) }
            if ai > 0 && k.a.trimmingCharacters(in: .whitespaces).isEmpty { makers.append(.maker(mid: m.id, uit: true)) }
        }
        return scores + makers
    }
}
