import SwiftUI

/// Instellingen → Privacy: mag Claude je naam gebruiken, de pagina's op de website en de verborgen deelnemers.
struct PrivacySectie: View {
    @Environment(Sessie.self) private var sessie
    @Environment(\.openURL) private var openURL

    private var claudeMag: Binding<Bool> {
        Binding(
            get: { sessie.keuzes.ai ?? false },
            set: { nieuw in
                var k = sessie.keuzes
                k.ai = nieuw
                Task { await sessie.bewaarKeuzes(k) }
            }
        )
    }

    var body: some View {
        Section {
            Toggle("Claude mag mijn naam gebruiken", isOn: claudeMag)
                .accessibilityIdentifier("privacyAi")
            if let url = Instellingen.link(.privacy) {
                Button("Privacybeleid") { openURL(url) }
            }
            if let url = Instellingen.link(.voorwaarden) {
                Button("Spelregels en voorwaarden") { openURL(url) }
            }
            if let url = Instellingen.link(.contact) {
                Button("Contact") { openURL(url) }
            }
            if !sessie.keuzes.verborgen.isEmpty {
                NavigationLink {
                    List(sessie.keuzes.verborgen.sorted(), id: \.self) { Text($0) }
                        .navigationTitle("Verborgen deelnemers")
                } label: {
                    LabeledContent("Verborgen deelnemers", value: "\(sessie.keuzes.verborgen.count)")
                }
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text("Zonder naam krijgt Claude alleen \"Deelnemer A\" in plaats van je naam. In de app zie je de teksten gewoon met je eigen naam.")
        }
    }
}
