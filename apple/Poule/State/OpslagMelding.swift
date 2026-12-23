import Foundation

/// Wat er onderaan Ronde over het opslaan in beeld komt. Invullen slaat vanzelf op en gaat het goed, dan is er
/// geen melding (het vinkje bij de wedstrijd is genoeg). Alleen als er iets is, verschijnt er een.
enum OpslagMelding: Equatable, Sendable {
    /// Opslaan mislukte: met de reden en de knop Opnieuw.
    case fout(String)
    /// Er is op Opnieuw getikt (of er kwam een nieuw cijfer bij) en het opslaan loopt.
    case opnieuw
    /// Nog niet verstuurd: staat op het toestel en gaat mee zodra er internet is.
    case offline
    /// Na een fout of zonder internet is het alsnog gelukt; verdwijnt vanzelf.
    case gelukt

    /// De volgende melding, gegeven wat er nu in beeld staat.
    static func volgende(_ nu: OpslagMelding?, status: PouleData.OpslagStatus, wachtOpInternet: Bool) -> OpslagMelding? {
        if case .fout(let reden) = status { return .fout(reden) }
        if wachtOpInternet { return .offline }
        switch status {
        case .fout, .offline:
            return .offline
        case .bezig:
            switch nu {
            case .fout, .opnieuw: return .opnieuw
            default: return nu
            }
        case .opgeslagen:
            return nu == nil ? nil : .gelukt
        case .half:
            switch nu {
            case .opnieuw, .offline, .gelukt: return .gelukt
            default: return nil
            }
        case .rust:
            return nil
        }
    }
}

extension PouleData.OpslagStatus {
    var isFout: Bool { if case .fout = self { true } else { false } }
}
