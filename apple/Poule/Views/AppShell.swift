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

/// Welk tabblad open is, en verzoeken van het ene scherm aan het andere ("open ronde 9").
@MainActor
@Observable
final class Navigatie {
    var tab: AppTab
    /// Ronde die het tabblad Ronde moet laten zien (wordt daar opgepakt en weer leeggemaakt).
    var rondeVerzoek: Int?

    /// Open venster van een deelnemer (tik op een naam).
    var deelnemer: DeelnemerKeuze?

    init(tab: AppTab) {
        self.tab = tab
        if let p = UserDefaults.standard.string(forKey: "pouleDeelnemer"), !p.isEmpty { deelnemer = DeelnemerKeuze(id: p) }
        // `-pouleVerslag 08-1`: ronde uit het begin van het wedstrijdnummer
        if let mid = UserDefaults.standard.string(forKey: "pouleVerslag"), let r = Int(mid.prefix(2)) { verslag = VerslagKeuze(r: r, mid: mid) }
        if let c = UserDefaults.standard.string(forKey: "pouleClub"), !c.isEmpty { club = DeelnemerKeuze(id: c) }
    }

    func openDeelnemer(_ p: String) { deelnemer = DeelnemerKeuze(id: p) }

    /// Open wedstrijdverslag.
    var verslag: VerslagKeuze?

    func openVerslag(_ r: Int, _ mid: String) { verslag = VerslagKeuze(r: r, mid: mid) }

    /// Open clubvenster.
    var club: DeelnemerKeuze?

    func openClub(_ c: String) { club = DeelnemerKeuze(id: c) }

    func openRonde(_ r: Int) {
        rondeVerzoek = r
        tab = .ronde
    }
}

struct DeelnemerKeuze: Identifiable, Hashable {
    let id: String
}

struct VerslagKeuze: Identifiable, Hashable {
    let r: Int
    let mid: String
    var id: String { "\(r)|\(mid)" }
}

/// App-schil. Functionele laag: de systeem-tabbalk en de bovenbalken (vanzelf Liquid Glass).
/// Inhoudslaag: de schermen zelf, zonder glas.
struct AppShell: View {
    let naam: String
    @State private var nav: Navigatie
    @State private var toonInstellingen = UserDefaults.standard.bool(forKey: "pouleInstellingen")

    init(naam: String, start: AppTab) {
        self.naam = naam
        _nav = State(initialValue: Navigatie(tab: start))
    }

    var body: some View {
        @Bindable var nav = nav
        TabView(selection: $nav.tab) {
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
        .environment(nav)
        .sheet(isPresented: $toonInstellingen) {
            InstellingenScherm(naam: naam)
        }
        .sheet(item: $nav.deelnemer) { k in
            DeelnemerVenster(p: k.id)
        }
        .sheet(item: $nav.verslag) { k in
            VerslagVenster(r: k.r, mid: k.mid)
        }
        .sheet(item: $nav.club) { k in
            ClubVenster(club: k.id)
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
        case .thuis:
            ThuisScherm(naam: naam)
        case .competitie:
            CompetitieScherm()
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
