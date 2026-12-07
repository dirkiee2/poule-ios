import SwiftUI

/// "Wie ben jij?": één keer je naam aan je account koppelen, zoals `vClaim` in de webapp.
struct KoppelScherm: View {
    @Environment(Sessie.self) private var sessie
    @State private var gekozen: String?
    @State private var toonVerwijderen = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(sessie.spelers, id: \.self) { naam in
                        Button {
                            gekozen = naam
                        } label: {
                            HStack {
                                Text(naam).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                } header: {
                    Text("Kies je naam")
                } footer: {
                    Text("Dit koppel je één keer aan je account. Daarna kan alleen jij voor deze naam invullen. Staat je naam al op een ander account, dan kan de beheerder die koppeling losmaken.")
                }

                if let fout = sessie.fout {
                    Section {
                        Label(fout, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button("Uitloggen", role: .destructive) { sessie.uitloggen() }
                    Button("Account verwijderen", role: .destructive) { toonVerwijderen = true }
                } footer: {
                    if !sessie.email.isEmpty { Text("Ingelogd als \(sessie.email)") }
                }
            }
            .navigationTitle("Wie ben jij?")
            .disabled(sessie.bezig)
            .overlay {
                if sessie.spelers.isEmpty {
                    ContentUnavailableView("Geen namen gevonden",
                                           systemImage: "person.crop.circle.badge.questionmark",
                                           description: Text("Deze versie van de app is gebouwd zonder de namenlijst."))
                }
            }
            .sheet(isPresented: $toonVerwijderen) {
                AccountVerwijderen(hulpUrl: nil, metSchakelaar: false)
            }
            .confirmationDialog("Ben jij \(gekozen ?? "")?", isPresented: Binding(
                get: { gekozen != nil }, set: { if !$0 { gekozen = nil } }
            ), titleVisibility: .visible) {
                if let naam = gekozen {
                    Button("Ja, ik ben \(naam)") {
                        Task { await sessie.koppel(naam) }
                    }
                }
            } message: {
                Text("Dit kun je daarna niet zelf meer wijzigen.")
            }
        }
    }
}
