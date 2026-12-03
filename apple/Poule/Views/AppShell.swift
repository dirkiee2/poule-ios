import SwiftUI

/// De vier tabbladen, gelijk aan de webapp (Thuis, Ronde, Stand, Competitie).
enum AppTab: String, CaseIterable, Hashable {
    case thuis, ronde, stand, competitie

    var titel: String {
        switch self {
        case .thuis: "Thuis"
        case .ronde: "Ronde"
        case .stand: "Stand"
        case .competitie: "Competitie"
        }
    }

    var icoon: String {
        switch self {
        case .thuis: "house"
        case .ronde: "soccerball"
        case .stand: "list.number"
        case .competitie: "trophy"
        }
    }

    /// Starttabblad uit de opstartparameter `-pouleTab <naam>` (gebruikt voor de schermafbeeldingen).
    static func vanStart(_ waarde: String?) -> AppTab {
        waarde.flatMap(AppTab.init(rawValue:)) ?? .thuis
    }
}

/// App-schil. Functionele laag: de systeem-tabbalk en de bovenbalken (vanzelf Liquid Glass).
/// Inhoudslaag: de schermen zelf, zonder glas.
struct AppShell: View {
    let naam: String
    @State private var tab: AppTab
    @State private var toonInstellingen = UserDefaults.standard.bool(forKey: "pouleInstellingen")

    init(naam: String, start: AppTab) {
        self.naam = naam
        _tab = State(initialValue: start)
    }

    var body: some View {
        TabView(selection: $tab) {
            ForEach(AppTab.allCases, id: \.self) { item in
                Tab(item.titel, systemImage: item.icoon, value: item) {
                    NavigationStack {
                        inhoud(item)
                            .toolbar {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button("Instellingen", systemImage: "gearshape") {
                                        toonInstellingen = true
                                    }
                                }
                            }
                    }
                }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(isPresented: $toonInstellingen) {
            InstellingenScherm(naam: naam)
        }
    }
}

extension AppShell {
    @ViewBuilder
    func inhoud(_ item: AppTab) -> some View {
        switch item {
        case .ronde:
            RondeScherm()
        case .stand:
            StandScherm()
        default:
            TabScherm(tab: item, naam: naam)
                .navigationTitle(item == .thuis ? "Tweede Divisie Poule" : item.titel)
        }
    }
}

/// Tijdelijke inhoud per tabblad, tot de echte schermen er zijn.
struct TabScherm: View {
    let tab: AppTab
    let naam: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Kaart {
                    Label("Hallo \(naam)", systemImage: "hand.wave")
                        .font(.title3.weight(.semibold))
                    Text(uitleg)
                        .foregroundStyle(.secondary)
                }
                ForEach(1..<6) { nummer in
                    Kaart {
                        Text("Voorbeeldkaart \(nummer)")
                            .font(.headline)
                        Text("Hier komt straks de echte inhoud van \(tab.titel).")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
    }

    private var uitleg: String {
        switch tab {
        case .thuis: "Dit is de eerste versie van de iPhone-app. De schermen volgen stap voor stap."
        case .ronde: "Hier vul je straks je voorspellingen in en zie je de punten van de ronde."
        case .stand: "Hier komen het klassement, de statistieken en de weetjes."
        case .competitie: "Hier komen de competitiestand, het programma en de topscorers."
        }
    }
}

/// Effen kaart in de inhoudslaag (bewust geen glas).
struct Kaart<Inhoud: View>: View {
    @ViewBuilder var inhoud: Inhoud

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            inhoud
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
    }
}

struct InstellingenScherm: View {
    let naam: String
    @Environment(\.dismiss) private var sluit
    @Environment(Sessie.self) private var sessie
    @State private var vraagUitloggen = false

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    LabeledContent("Deelnemer", value: naam)
                    if !sessie.email.isEmpty {
                        LabeledContent("E-mailadres", value: sessie.email)
                    }
                    Button("Uitloggen", role: .destructive) { vraagUitloggen = true }
                        .confirmationDialog("Wil je uitloggen?", isPresented: $vraagUitloggen, titleVisibility: .visible) {
                            Button("Uitloggen", role: .destructive) {
                                sluit()
                                sessie.uitloggen()
                            }
                        }
                }
                Section("Over de app") {
                    LabeledContent("Versie", value: Bundle.main.versieTekst)
                }
            }
            .navigationTitle("Instellingen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { sluit() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

extension Bundle {
    var versieTekst: String {
        let versie = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(versie) (\(build))"
    }
}
