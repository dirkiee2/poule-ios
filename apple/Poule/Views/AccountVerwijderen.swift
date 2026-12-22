import SwiftUI

/// Venster "Account verwijderen" (regel 5.1.1(v) van de App Store). In Instellingen met de schakelaar voor de
/// voorspellingen (`metSchakelaar`), op het koppelscherm zonder (er is dan nog niets van je opgeslagen).
struct AccountVerwijderen: View {
    let hulpUrl: String?
    let metSchakelaar: Bool
    @Environment(Sessie.self) private var sessie
    @Environment(\.dismiss) private var sluit
    @State private var ookVoorspellingen = false
    @State private var wachtwoord = ""
    @State private var vraag = false

    private var mag: Bool {
        !sessie.verwijderBezig && (sessie.herinlog != .wachtwoord || !wachtwoord.isEmpty)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Je account, je profiel, je foto en je reacties worden gewist.")
                }
                if metSchakelaar {
                    Section {
                        Toggle("Ook mijn voorspellingen wissen", isOn: $ookVoorspellingen)
                    } footer: {
                        Text("Je verdwijnt dan uit de stand. Zonder dit vinkje blijven je voorspellingen bij je naam staan, zodat de stand van de anderen klopt.")
                    }
                }
                if sessie.herinlog == .wachtwoord {
                    Section {
                        SecureField("Wachtwoord", text: $wachtwoord)
                            .textContentType(.password)
                    } footer: {
                        Text("Vul je wachtwoord in om te bevestigen dat jij het bent.")
                    }
                }
                if let fout = sessie.verwijderFout {
                    Section {
                        Label(fout, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
                if sessie.verwijderBezig {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Bezig met verwijderen…")
                        }
                        .accessibilityElement(children: .combine)
                    } footer: {
                        Text("Dit duurt een paar tellen. Laat de app open.")
                    }
                }
                Section {
                    Button("Verwijder mijn account", role: .destructive) { vraag = true }
                        .disabled(!mag)
                        .confirmationDialog("Weet je het zeker? Dit kun je niet terugdraaien.", isPresented: $vraag, titleVisibility: .visible) {
                            Button("Ja, verwijder mijn account", role: .destructive) {
                                Task {
                                    if await sessie.verwijderAccount(hulpUrl: hulpUrl, ookVoorspellingen: metSchakelaar && ookVoorspellingen,
                                                                     wachtwoord: wachtwoord) {
                                        sluit()
                                    }
                                }
                            }
                        }
                }
            }
            .navigationTitle("Account verwijderen")
            .navigationBarTitleDisplayMode(.inline)
            .disabled(sessie.verwijderBezig)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleer") { sluit() }.disabled(sessie.verwijderBezig)
                }
            }
            .onAppear { sessie.verwijderFout = nil }
        }
        .presentationDetents([.medium, .large])
        // niet per ongeluk wegvegen terwijl het wissen bezig is
        .interactiveDismissDisabled(sessie.verwijderBezig)
        .animation(.snappy, value: sessie.verwijderBezig)
    }
}
