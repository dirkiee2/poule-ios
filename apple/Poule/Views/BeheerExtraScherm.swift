import SwiftUI

/// Beheer → Extra voorspellingen: van iedereen aanpassen en aan het eind van het seizoen de werkelijke eindstand
/// en topscorer invullen (`exEditor`/`saveExtra` in de webapp). Gewoon systeemformulier, geen eigen glas.
struct BeheerExtra: View {
    @Environment(PouleData.self) private var data
    @State private var doel: String = ""
    @State private var stand: [String] = Array(repeating: "", count: 18)
    @State private var topscorer = ""
    @State private var bezig = false
    @State private var melding: (tekst: String, fout: Bool)?

    var body: some View {
        Form {
            Section {
                Picker("Wat wil je aanpassen?", selection: $doel) {
                    ForEach(data.spelers, id: \.self) { p in
                        Text("Voorspelling van \(data.naam(p))\(data.extraCompleet(p) ? "" : " (nog niet compleet)")").tag(p)
                    }
                    Text("Werkelijke uitkomst (einde seizoen)").tag(PouleData.echteUitkomst)
                }
                .pickerStyle(.navigationLink)
            } footer: {
                Text("Als beheerder kun je de extra voorspellingen van iedereen altijd invullen of aanpassen. Aan het eind van het seizoen vul je hier ook de werkelijke eindstand en topscorer in.")
            }
            Section("Topscorer Tweede Divisie") {
                HStack {
                    TextField("Voor- en achternaam", text: $topscorer)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                    Menu {
                        ForEach(data.bekendeSpelers(), id: \.self) { n in
                            Button(n) { topscorer = n }
                        }
                    } label: {
                        Image(systemName: "list.bullet")
                            .accessibilityLabel("Kies uit bekende spelers")
                    }
                }
            }
            Section {
                ForEach(0..<18, id: \.self) { i in
                    Picker(selection: $stand[i]) {
                        Text("–").tag("")
                        ForEach(data.clubs, id: \.self) { c in Text(c).tag(c) }
                    } label: {
                        Text("\(i + 1)")
                            .monospacedDigit()
                            .foregroundStyle(stand[i].isEmpty ? Color.secondary : Color.primary)
                    }
                }
            } header: {
                Text("Eindstand")
            } footer: {
                if let d = PouleData.dubbeleClub(stand) {
                    Text("\(d) staat er twee keer in.").foregroundStyle(.red)
                }
            }
            Section {
                Button(bezig ? "Opslaan…" : "Opslaan") { Task { await opslaan() } }
                    .disabled(bezig || PouleData.dubbeleClub(stand) != nil)
            } footer: {
                if let melding {
                    Text(melding.tekst).foregroundStyle(melding.fout ? Color.red : Color.secondary)
                }
            }
        }
        .navigationTitle("Extra voorspellingen")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if doel.isEmpty {
                doel = data.spelers.first { !data.extraCompleet($0) } ?? PouleData.echteUitkomst
            }
        }
        .onChange(of: doel, initial: true) { _, d in
            guard !d.isEmpty else { return }
            let c = data.extraConcept(d)
            stand = c.stand
            topscorer = c.topscorer
            melding = nil
        }
    }

    private func opslaan() async {
        bezig = true
        defer { bezig = false }
        do {
            try await data.slaExtraOp(doel, stand: stand, topscorer: topscorer)
            melding = ("Opgeslagen", false)
        } catch {
            melding = ("Opslaan lukte niet: \(error.localizedDescription)", true)
        }
    }
}

/// Beheer → Selecties: de spelerslijst van een club aanpassen, bijvoorbeeld na een transfer (`selectiesBlock`).
struct BeheerSelecties: View {
    @Environment(PouleData.self) private var data
    @State private var club = ""
    @State private var tekst = ""
    @State private var bezig = false
    @State private var melding: (tekst: String, fout: Bool)?

    var body: some View {
        Form {
            Section {
                Picker("Club", selection: $club) {
                    ForEach(data.clubs, id: \.self) { c in Text(c).tag(c) }
                }
                .pickerStyle(.navigationLink)
            } footer: {
                let n = PouleData.posities.reduce(0) { $0 + (PouleData.leesSelectieTekst(tekst)[$1.0]?.count ?? 0) }
                Text("\(n) spelers")
            }
            Section {
                TextEditor(text: $tekst)
                    .frame(minHeight: 320)
                    .font(.body)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.words)
            } footer: {
                Text("Eén speler per regel, onder het kopje van zijn positie (Keepers, Verdedigers, Middenvelders, Aanvallers). De volgorde maakt niet uit: de app sorteert zelf op achternaam.")
            }
            Section {
                Button(bezig ? "Opslaan…" : "Selectie \(club) opslaan") { Task { await opslaan() } }
                    .disabled(bezig || club.isEmpty)
            } footer: {
                if let melding {
                    Text(melding.tekst).foregroundStyle(melding.fout ? Color.red : Color.secondary)
                }
            }
        }
        .navigationTitle("Selecties")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if club.isEmpty { club = data.clubs.first ?? "" } }
        .onChange(of: club, initial: true) { _, c in
            tekst = data.selectieTekst(c)
            melding = nil
        }
    }

    private func opslaan() async {
        bezig = true
        defer { bezig = false }
        do {
            let n = try await data.slaSelectieOp(club, tekst: tekst)
            melding = ("Selectie \(club) opgeslagen (\(n) spelers)", false)
        } catch {
            melding = ("Opslaan lukte niet: \(error.localizedDescription)", true)
        }
    }
}
