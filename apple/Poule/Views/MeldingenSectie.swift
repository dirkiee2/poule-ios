import SwiftUI

/// Instellingen → Meldingen: aanzetten op dit toestel en welke soorten je krijgt
/// (`profiles/<naam>.notif`, dezelfde schakelaars als de webapp; gelden voor al je toestellen).
struct MeldingenSectie: View {
    @Environment(PouleData.self) private var data
    @Environment(\.scenePhase) private var fase
    @Environment(\.openURL) private var openURL
    private let meldingen = Meldingen.shared
    @State private var fout: String?

    /// Sleutel, naam, uitleg (zoals `NOTIF_TYPES` in de webapp, zonder de twee voor de beheerder).
    private static let soorten: [(String, String, String)] = [
        ("herinnering", "Herinnering om in te vullen", "Als je de volgende ronde nog niet helemaal hebt ingevuld: vrijdagochtend, de avond ervoor en kort voor de aftrap."),
        ("uitslag", "Ronde klaar", "Wie de ronde won en jouw plek in het klassement."),
        ("terugblik", "Terugblik van de ronde", "Als het verslag van de ronde klaar is."),
        ("voorbeschouwing", "Voorbeschouwing", "Een dag of twee voor de ronde."),
        ("prijzen", "Seizoensprijzen", "Halverwege en aan het eind van het seizoen."),
        ("doelpuntenWvdd", "Live: Wedstrijd van de Dag", "Bij elk doelpunt en het eindsignaal, met hoe jouw voorspelling ervoor staat."),
        ("doelpunten", "Live: alle wedstrijden", "Bij elk doelpunt en eindsignaal van álle wedstrijden (op zaterdagmiddag zijn dat er veel)."),
    ]

    var body: some View {
        meldingenSectie
        LiveActivitySectie()
    }

    private var meldingenSectie: some View {
        Section {
            switch meldingen.status {
            case .notDetermined:
                Button("Meldingen aanzetten", systemImage: "bell.badge") {
                    Task { await meldingen.vraagToestemming(); await meldingen.bewaar() }
                }
            case .denied:
                Label("Meldingen staan uit voor deze app", systemImage: "bell.slash")
                    .foregroundStyle(.secondary)
                Button("Open de instellingen van je iPhone") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            default:
                ForEach(Self.soorten, id: \.0) { s in
                    Toggle(isOn: binding(s.0)) {
                        Text(s.1)
                        Text(s.2)
                    }
                }
            }
        } header: {
            Text("Meldingen")
        } footer: {
            if let fout {
                Text(fout)
            } else if meldingen.aan, let f = meldingen.registratieFout {
                Text("Dit toestel kon zich niet aanmelden voor meldingen: \(f)")
            } else if meldingen.aan {
                Text("Deze keuzes gelden ook voor je andere toestellen.")
            }
        }
        .task { await meldingen.ververs() }
        .onChange(of: fase) { _, f in
            // terug uit de instellingen van de iPhone: kijken of het nu aan staat
            if f == .active {
                Task {
                    await meldingen.ververs()
                    if meldingen.aan { UIApplication.shared.registerForRemoteNotifications() }
                    await meldingen.bewaar()
                }
            }
        }
    }

    private var notif: [String: Any] { data.mijnProfiel["notif"] as? [String: Any] ?? [:] }

    /// Standaard aan, behalve "alle wedstrijden". Herinnering: oude profielen hadden drie aparte schakelaars.
    private func staatAan(_ k: String) -> Bool {
        let n = notif
        if let b = n[k] as? Bool { return b }
        if k == "doelpunten" { return false }
        if k == "herinnering" {
            let oud = ["avond", "aftrap", "vrijdag"]
            return !oud.allSatisfy { (n[$0] as? Bool) == false }
        }
        return true
    }

    private func binding(_ k: String) -> Binding<Bool> {
        Binding(get: { staatAan(k) }, set: { aan in
            var nieuw = notif
            nieuw[k] = aan
            fout = nil
            Task {
                do { try await data.slaProfielOp(["notif": nieuw]) } catch { fout = "Opslaan lukte niet. Probeer het opnieuw." }
            }
        })
    }
}

/// Instellingen → Live op je vergrendelscherm (Live Activity van de ronde). Alleen op dit toestel.
private struct LiveActivitySectie: View {
    @State private var aan = Buitenkant.liveAan

    var body: some View {
        Section {
            Toggle(isOn: $aan) {
                Text("Live op je vergrendelscherm")
                Text("Op een speeldag de tussenstanden en jouw voorlopige punten op het vergrendelscherm en in het Dynamic Island.")
            }
            .onChange(of: aan) { _, nieuw in
                Buitenkant.liveAan = nieuw
                if !nieuw { Task { await LiveActiviteit.shared.stopAlles() } }
            }
        } footer: {
            Text("Voeg ook een widget toe: houd je beginscherm of vergrendelscherm ingedrukt en kies Poule.")
        }
    }
}
