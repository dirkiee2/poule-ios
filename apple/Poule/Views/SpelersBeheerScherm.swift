import SwiftUI

/// Beheer → Spelers en accounts (`beheerSpelers`): wie is gekoppeld, laatst ingevuld, meldingen, koppeling losmaken.
struct BeheerSpelers: View {
    @Environment(PouleData.self) private var data
    @State private var koppelingen: [String: PouleData.Koppeling]?
    @State private var toestellen: [String: Int] = [:]
    @State private var losmaken: String?
    @State private var melding: String?

    var body: some View {
        List {
            Section {
                if let k = koppelingen {
                    ForEach(data.spelers, id: \.self) { p in regel(p, k[p]) }
                } else {
                    ProgressView("Laden…")
                }
            } footer: {
                Text("Heeft iemand de verkeerde naam gekozen? Maak de koppeling los; daarna kan hij opnieuw kiezen.")
            }
            if let melding {
                Section { Text(melding).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Spelers en accounts")
        .navigationBarTitleDisplayMode(.inline)
        .task { await laad() }
        .refreshable { await laad() }
        .confirmationDialog("Koppeling losmaken?", isPresented: Binding(get: { losmaken != nil }, set: { if !$0 { losmaken = nil } }),
                            titleVisibility: .visible, presenting: losmaken) { p in
            Button("Koppeling van \(p) losmaken", role: .destructive) { Task { await maakLos(p) } }
        } message: { p in
            Text("\(p) moet daarna opnieuw zijn naam kiezen in de app.")
        }
    }

    private func regel(_ p: String, _ k: PouleData.Koppeling?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Letter(speler: p)
                Text(p).fontWeight(.semibold)
                if data.naam(p) != p {
                    Text("(\(data.naam(p)))").foregroundStyle(.secondary)
                }
                Spacer()
                if k != nil {
                    Button("Losmaken") { losmaken = p }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            Text(Self.koppelTekst(k))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let k, !k.verwijderd {
                let l = data.laatstIngevuld(p, koppeling: k)
                Text("Laatst ingevuld: " + (l.map { Tijd.wanneer($0.ms) + " (ronde \($0.r))" } ?? "nog nooit"))
                    .font(.footnote)
            }
            let n = toestellen[p] ?? 0
            Text(n == 0 ? "Meldingen: uit" : "Meldingen aan op \(n) \(n == 1 ? "toestel" : "toestellen")")
                .font(.footnote)
                .foregroundStyle(n == 0 ? Color.secondary : Color.primary)
        }
        .padding(.vertical, 2)
    }

    /// Zoals de webapp: `verwijderd ? 'account verwijderd' : (email || 'gekoppeld')`.
    static func koppelTekst(_ k: PouleData.Koppeling?) -> String {
        guard let k else { return "nog niet gekoppeld" }
        if k.verwijderd { return "account verwijderd" }
        return k.email.isEmpty ? "gekoppeld" : k.email
    }

    private func laad() async {
        koppelingen = await data.laadKoppelingen()
        toestellen = await data.toestellenPerSpeler()
    }

    private func maakLos(_ p: String) async {
        guard let k = koppelingen?[p] else { return }
        do {
            try await data.maakKoppelingLos(p, k)
            melding = "Koppeling van \(p) losgemaakt."
            await laad()
        } catch {
            melding = "Losmaken lukte niet: \(error.localizedDescription)"
        }
    }
}

/// Beheer → Topscorers (`topsBlock`): de lijst zelf plakken als het automatisch een keer niet lukt.
struct BeheerTopscorers: View {
    @Environment(PouleData.self) private var data
    @State private var tekst = ""
    @State private var bezig = false
    @State private var melding: (tekst: String, fout: Bool)?

    var body: some View {
        let herkend = data.leesTopscorers(tekst)
        Form {
            Section {
                LabeledContent("Huidige lijst", value: "\(data.topscorers.count) spelers")
                if !data.topscorersBijgewerkt.isEmpty {
                    LabeledContent("Bijgewerkt", value: data.topscorersBijgewerkt)
                }
            } footer: {
                Text("De lijst wordt automatisch bijgewerkt vanaf VI.nl: elke ochtend en op zaterdag- en zondagavond.")
            }
            Section {
                TextEditor(text: $tekst)
                    .frame(minHeight: 200)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            } header: {
                Text("Lijst plakken")
            } footer: {
                Text("Lukt het automatisch een keer niet, plak de lijst dan hier: één speler per regel als Naam | Club | Goals | Assists. De bestaande lijst wordt vervangen.\(tekst.isEmpty ? "" : " Herkend: \(herkend.count) spelers.")")
            }
            Section {
                Button(bezig ? "Opslaan…" : "Topscorers opslaan") { Task { await opslaan(herkend) } }
                    .disabled(bezig || herkend.isEmpty)
            } footer: {
                if let melding {
                    Text(melding.tekst).foregroundStyle(melding.fout ? Color.red : Color.secondary)
                }
            }
        }
        .navigationTitle("Topscorers")
        .navigationBarTitleDisplayMode(.inline)
        .task { data.volgSeizoen("topscorers") }
    }

    private func opslaan(_ lijst: [PouleData.TopscorerRegel]) async {
        bezig = true
        defer { bezig = false }
        do {
            try await data.slaTopscorersOp(lijst)
            melding = ("Topscorers opgeslagen: \(lijst.count) spelers", false)
            tekst = ""
        } catch {
            melding = ("Opslaan lukte niet: \(error.localizedDescription)", true)
        }
    }
}
