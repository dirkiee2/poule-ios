import SwiftUI

/// Beheer → Voorspellingen invullen voor iemand (`who()`/`actSel` in de webapp): de beheerder vult de uitslagen
/// en bij de Wedstrijd van de Dag de eerste doelpuntenmakers van een andere deelnemer in of past ze aan, ook
/// na de aftrap. Systeemformulier; opslaan met de knop bovenin.
struct BeheerVoorspellingen: View {
    @Environment(PouleData.self) private var data
    @State private var r: Int
    @State private var speler = ""
    @State private var concept: [String: Invul] = [:]
    @State private var basis: [String: Invul] = [:]
    @State private var bezig = false
    @State private var melding: String?
    @State private var fout = false

    init(ronde: Int) {
        _r = State(initialValue: ronde)
    }

    /// Wat er in de vakjes van één wedstrijd staat.
    struct Invul: Equatable {
        var h = ""
        var a = ""
        var makerH = ""
        var makerA = ""
        /// Precies één van de twee vakjes ingevuld.
        var half: Bool { h.isEmpty != a.isEmpty }
    }

    private var gewijzigd: Bool { concept != basis }
    private var wedstrijden: [Wedstrijd] { data.wedstrijden(r) }
    private var aantalHalf: Int { concept.values.filter(\.half).count }
    private var ingevuld: Int { concept.values.filter { !$0.h.isEmpty && !$0.a.isEmpty }.count }

    var body: some View {
        Form {
            Section {
                Picker("Ronde", selection: $r) {
                    ForEach(data.rondeNummers, id: \.self) { Text("Ronde \($0)").tag($0) }
                }
                .disabled(gewijzigd)
                Picker("Voor", selection: $speler) {
                    ForEach(data.spelers, id: \.self) { Text(data.naam($0)).tag($0) }
                }
                .disabled(gewijzigd)
            } footer: {
                if gewijzigd {
                    Text("Eerst opslaan of weggooien.")
                } else if let melding {
                    Text(melding).foregroundStyle(fout ? Color.red : Color.secondary)
                } else {
                    Text("\(ingevuld) van \(wedstrijden.count) uitslagen ingevuld.")
                }
            }
            ForEach(wedstrijden) { m in
                Section {
                    HStack(spacing: 8) {
                        Text(m.home).font(.subheadline).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                        goals(binding(m.id, \.h), m.home)
                        Text("–").foregroundStyle(.secondary)
                        goals(binding(m.id, \.a), m.away)
                        Text(m.away).font(.subheadline).lineLimit(2).multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    if m.isWvdD {
                        maker(club: m.home, waarde: binding(m.id, \.makerH), goals: Int(concept[m.id]?.h ?? ""))
                        maker(club: m.away, waarde: binding(m.id, \.makerA), goals: Int(concept[m.id]?.a ?? ""))
                    }
                } header: {
                    HStack {
                        Text("\(Tijd.datumKort(m.date)) · \(m.time.isEmpty ? Tijd.standaardAftrap : m.time)")
                        if Tijd.opSlot(m, nu: .now) {
                            Text("op slot").foregroundStyle(.secondary)
                        }
                        if m.isWvdD { Text("Wedstrijd van de Dag") }
                    }
                } footer: {
                    if concept[m.id]?.half == true {
                        Text("Vul bij elke wedstrijd beide vakjes in (of laat ze allebei leeg).")
                            .foregroundStyle(Color.orange)
                    }
                }
            }
            Section {
                EmptyView()
            } footer: {
                Text("Als beheerder kun je voor iedereen invullen, ook na de aftrap. Het telt meteen mee in de stand.")
            }
        }
        .environment(\.timeZone, Tijd.zone)
        .cijferVervangt()
        .navigationTitle("Voorspellingen invullen")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(gewijzigd)
        .toolbar {
            if gewijzigd {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Weggooien", role: .destructive) { laad() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                if bezig {
                    ProgressView()
                } else {
                    Button("Opslaan") { opslaan() }
                        .disabled(!gewijzigd || aantalHalf > 0)
                }
            }
        }
        .interactiveDismissDisabled(gewijzigd)
        .onAppear {
            if data.rondes[r] == nil { r = data.beheerStandaardRonde() }
            if speler.isEmpty { speler = data.spelers.first { $0 != data.ik } ?? data.ik }
            if concept.isEmpty { laad() }
        }
        .onChange(of: r) { _, _ in laad(); melding = nil }
        .onChange(of: speler) { _, _ in laad(); melding = nil }
        .onChange(of: data.voorspelling(r, speler)) { _, _ in
            // nieuwe gegevens uit de database: alleen overnemen als er niets gewijzigd is
            if !gewijzigd && !bezig { laad() }
        }
    }

    private func binding(_ id: String, _ pad: WritableKeyPath<Invul, String>) -> Binding<String> {
        Binding(get: { concept[id]?[keyPath: pad] ?? "" },
                set: { concept[id, default: Invul()][keyPath: pad] = $0 })
    }

    /// Vakjes vullen uit wat de database nu van deze speler heeft.
    private func laad() {
        let v = data.voorspelling(r, speler)
        var c: [String: Invul] = [:]
        for m in wedstrijden {
            var i = Invul()
            if let s = parseScore(v?.scores[m.id]) { i.h = String(s.0); i.a = String(s.1) }
            if m.isWvdD, let mk = v?.makers(m) { i.makerH = mk.h; i.makerA = mk.a }
            c[m.id] = i
        }
        concept = c
        basis = c
    }

    private func opslaan() {
        guard aantalHalf == 0 else { return }
        bezig = true
        melding = nil
        let c = concept
        let p = speler, ronde = r
        var scores: [String: (String, String)] = [:]
        var makers: [String: Voorspelling.Makers] = [:]
        for m in wedstrijden {
            guard let i = c[m.id] else { continue }
            scores[m.id] = (i.h, i.a)
            if m.isWvdD { makers[m.id] = .init(h: i.makerH, a: i.makerA) }
        }
        Task {
            defer { bezig = false }
            do {
                try await data.slaOpVoor(speler: p, ronde: ronde, scores: scores, makers: makers)
                if p == speler && ronde == r { basis = c }
                fout = false
                melding = "Opgeslagen voor \(data.naam(p))."
            } catch let e as BeheerFout {
                fout = true
                melding = e.errorDescription
            } catch {
                fout = true
                melding = "Opslaan lukte niet: \(Sessie.tekst(error))"
            }
        }
    }

    private func goals(_ v: Binding<String>, _ ploeg: String) -> some View {
        TextField("", text: v)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.title3.weight(.semibold).monospacedDigit())
            .frame(width: 44, height: 40)
            .background(Color.vlak, in: .rect(cornerRadius: 10))
            .onChange(of: v.wrappedValue) { _, n in
                let f = String(n.filter(\.isNumber).prefix(2))
                if f != n { v.wrappedValue = f }
            }
            .accessibilityLabel("Doelpunten \(ploeg)")
    }

    /// Zelfde keuzes als bij Beheer → Uitslagen en op het invulscherm: selectie, Eigen doelpunt, "niets gekozen".
    @ViewBuilder
    private func maker(club: String, waarde: Binding<String>, goals: Int?) -> some View {
        if goals == 0 {
            LabeledContent(club, value: "Scoort niet")
        } else {
            Picker(club, selection: waarde) {
                Text("Nog niet gekozen").tag("")
                ForEach(data.selecties[slug(club)] ?? [], id: \.groep) { groep in
                    Section(groep.groep) {
                        ForEach(groep.namen, id: \.self) { Text($0).tag($0) }
                    }
                }
                Text(PouleData.eigenDoelpunt).tag(PouleData.eigenDoelpunt)
                let w = waarde.wrappedValue
                if !w.isEmpty && !data.selectie(club).contains(w) && w != PouleData.eigenDoelpunt {
                    Text(w).tag(w)
                }
            }
            .pickerStyle(.menu)
        }
    }
}
