import AppIntents
import Foundation

/// Teksten voor Siri en de Opdrachten-app, opgebouwd uit de opgeslagen widget-momentopname.
enum PouleSiriTekst {
    /// Spreekbaar Nederlands antwoord op "Hoe sta ik in de poule".
    static func standAntwoord(_ moment: WidgetMoment?) -> String {
        guard let m = moment, let plek = m.plek, let punten = m.punten else {
            return "Open eerst de Poule-app om je stand op te halen."
        }
        let ptn = punten == 1 ? "punt" : "punten"
        let liveDeel = m.standLive ? " (live)" : ""
        var zin = "Je staat \(plek)e\(liveDeel) met \(punten) \(ptn)"
        if let achter = m.achter, achter > 0, let koploper = m.koploper, !koploper.isEmpty {
            let aPtn = achter == 1 ? "punt" : "punten"
            zin += ", \(achter) \(aPtn) achter \(koploper)"
        }
        zin += "."
        if let r = m.ronde, !m.ikKlaar, m.ikTotaal > 0 {
            zin += " Voor ronde \(r) heb je \(m.ikIngevuld) van de \(m.ikTotaal) wedstrijden ingevuld."
        }
        return zin
    }
}

/// "Hé Siri, hoe sta ik in Poule": leest je plek en punten voor zonder de app te openen.
struct HoeStaIkIntent: AppIntent {
    static let title: LocalizedStringResource = "Hoe sta ik in de poule"
    static let description = IntentDescription("Leest je huidige plek en punten in de Tweede Divisie Poule voor.")
    static let openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let moment = GedeeldeOpslag.lees(WidgetMoment.self, GedeeldeOpslag.momentSleutel)
        let tekst = PouleSiriTekst.standAntwoord(moment)
        return .result(dialog: IntentDialog(stringLiteral: tekst))
    }
}

/// "Hé Siri, open mijn voorspellingen in Poule": opent de app op het tabblad Ronde.
struct OpenRondeIntent: AppIntent {
    static let title: LocalizedStringResource = "Open mijn voorspellingen"
    static let description = IntentDescription("Opent de Tweede Divisie Poule op het tabblad Ronde om in te vullen.")
    static let openAppWhenRun: Bool = true

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        Meldingen.shared.verzoek = LinkVerzoek(link: "./?tab=ronde")
        return .result(dialog: "Ronde geopend in Poule.")
    }
}

/// Standaard Siri-opdrachten voor de Tweede Divisie Poule.
struct PouleShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: HoeStaIkIntent(),
            phrases: [
                "Hoe sta ik in \(.applicationName)",
                "Wat is mijn stand in \(.applicationName)",
                "Mijn stand in \(.applicationName)",
            ],
            shortTitle: "Mijn stand",
            systemImageName: "list.number"
        )
        AppShortcut(
            intent: OpenRondeIntent(),
            phrases: [
                "Open mijn voorspellingen in \(.applicationName)",
                "Voorspellingen invullen in \(.applicationName)",
            ],
            shortTitle: "Voorspellingen invullen",
            systemImageName: "soccerball"
        )
    }
}
