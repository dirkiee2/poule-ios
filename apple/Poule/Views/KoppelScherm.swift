import SwiftUI

/// "Wie ben jij?": één keer je naam aan je account koppelen, zoals `vClaim` in de webapp.
struct KoppelScherm: View {
    @Environment(Sessie.self) private var sessie
    @State private var gekozen: String?
    @State private var toonVerwijderen = false
    @State private var code = ""
    @State private var codeFout = false

    var body: some View {
        NavigationStack {
            List {
                if sessie.codeOk {
                    namenLijst
                } else {
                    codeInvullen
                }

                if let fout = sessie.fout {
                    Section {
                        Label(fout, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }

                // altijd te zien, ook voor de keurder van Apple: nooit vast komen te zitten
                Section {
                    Button("Probeer de app") { sessie.startProef() }
                        .accessibilityIdentifier("probeer")
                    Button("Account verwijderen", role: .destructive) { toonVerwijderen = true }
                    Button("Uitloggen", role: .destructive) { sessie.uitloggen() }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if !sessie.codeOk { Text("Geen code? Bekijk de app met voorbeeldgegevens.") }
                        if !sessie.email.isEmpty { Text("Ingelogd als \(sessie.email)") }
                    }
                }
            }
            .navigationTitle(sessie.codeOk ? "Wie ben jij?" : "Welkom bij de poule")
            .disabled(sessie.bezig)
            .overlay {
                if sessie.codeOk && sessie.spelers.isEmpty {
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

    private var codeInvullen: some View {
        Group {
            Section {
                Text("Deze app is voor de deelnemers van een besloten poule. Vul de uitnodigingscode in die je van de beheerder kreeg.")
                TextField("Uitnodigingscode", text: $code)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Uitnodigingscode")
                    .onSubmit(controleer)
                if codeFout {
                    Text("Deze code klopt niet.").foregroundStyle(.red)
                }
                Button("Verder", action: controleer)
                    .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var namenLijst: some View {
        Group {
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
                                .accessibilityHidden(true)
                        }
                    }
                }
            } header: {
                Text("Kies je naam")
            } footer: {
                Text("Dit koppel je één keer aan je account. Daarna kan alleen jij voor deze naam invullen. Staat je naam al op een ander account, dan kan de beheerder die koppeling losmaken.")
            }
        }
    }

    private func controleer() {
        codeFout = !sessie.controleerCode(code)
    }
}
