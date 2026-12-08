import Foundation

/// De beslissingen bij "Account verwijderen", los van Firebase en het scherm, zodat ze te testen zijn.
/// Volgorde: eerst controleren, dan opnieuw inloggen, dan de server, pas daarna dit toestel afmelden, Apple
/// intrekken en het account wissen.
enum VerwijderPlan {
    enum Begin: Equatable {
        /// Voorbeeldmodus zonder echt account: alleen de voorbeeldgegevens wissen en terug naar het begin.
        case alleenProefWissen
        /// Er is niets te wissen of er ontbreekt iets: fouttekst tonen, niets veranderen.
        case fout
        /// Echt account wissen. `proefVerlaten`: de voorbeeldmodus moet er eerst uit.
        case doorgaan(proefVerlaten: Bool)
    }

    /// `gekoppeld`: het account hoort volgens de huidige stand al bij een deelnemer (dan is het webadres van poule-hulp nodig).
    static func begin(proef: Bool, echteGebruiker: Bool, gekoppeld: Bool, hulpUrl: String?) -> Begin {
        if !echteGebruiker { return proef ? .alleenProefWissen : .fout }
        if gekoppeld && (hulpUrl ?? "").isEmpty { return .fout }
        return .doorgaan(proefVerlaten: proef)
    }

    enum Server: Equatable {
        case nodig, nietNodig
        /// Het document `users/<uid>` kon niet van de server gelezen worden: niets wissen.
        case mislukt
    }

    /// Is de server nodig? Beslist op verse gegevens van de server, niet op de (mogelijk verouderde) stand van de app.
    static func server(leesGelukt: Bool, speler: String?) -> Server {
        if !leesGelukt { return .mislukt }
        let naam = (speler ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return naam.isEmpty ? .nietNodig : .nodig
    }

    enum Actie: Equatable { case server, afmelden, intrekken, verwijderen }

    /// De stappen na het opnieuw inloggen, in volgorde. `nil` = stoppen zonder iets te wissen of af te melden.
    static func volgorde(_ server: Server, appleCode: Bool) -> [Actie]? {
        if server == .mislukt { return nil }
        var stappen: [Actie] = []
        if server == .nodig { stappen.append(.server) }
        stappen.append(.afmelden)
        if appleCode { stappen.append(.intrekken) }
        stappen.append(.verwijderen)
        return stappen
    }

    /// UserDefaults-sleutels die bij één account horen en na het verwijderen weg moeten: de lokaal bewaarde keuzes
    /// (`poule.keuzes.<uid>`) en de onthouden uitnodigingscode (`poule.codeOk`). Algemene voorkeuren (thema,
    /// accentkleur, starttabblad) blijven staan.
    static func opruimSleutels(uid: String) -> [String] {
        var sleutels = ["poule.codeOk"]
        if !uid.isEmpty { sleutels.append("poule.keuzes.\(uid)") }
        return sleutels
    }
}
