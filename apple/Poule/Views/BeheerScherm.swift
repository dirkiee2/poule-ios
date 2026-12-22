import SwiftUI

/// Beheer → Uitslagen en programma (`beheerUitslagen` in de webapp): uitslagen, Wedstrijd van de Dag met de
/// eerste doelpuntenmakers, datum en aftrap, uitgesteld of gestaakt. Systeemformulier; opslaan met de knop bovenin.
struct BeheerUitslagen: View {
    @Environment(PouleData.self) private var data
    @State private var r: Int
    @State private var concept: [BeheerWedstrijd] = []
    @State private var basis: [BeheerWedstrijd] = []
    @State private var bezig = false
    @State private var melding: String?
    @State private var fout = false

    init(ronde: Int) {
        _r = State(initialValue: ronde)
    }

    private var gewijzigd: Bool { concept != basis }

    var body: some View {
        Form {
            Section {
                Picker("Ronde", selection: $r) {
                    ForEach(data.rondeNummers, id: \.self) { Text("Ronde \($0)").tag($0) }
                }
                .disabled(gewijzigd)
                let nW = concept.filter(\.wvdd).count
                let alles = !concept.isEmpty && nW == concept.count
                HStack {
                    Text(alles ? "Superronde: alles Wedstrijd van de Dag" : (nW == 0 ? "Nog geen Wedstrijd van de Dag" : "\(nW)× Wedstrijd van de Dag"))
                        .font(.subheadline)
                        .foregroundStyle(nW == 0 ? Color.orange : Color.secondary)
                    Spacer()
                    Button(alles ? "Superronde uit" : "Superronde") {
                        for i in concept.indices { concept[i].wvdd = !alles }
                    }
                    .buttonStyle(.borderless)
                }
            } footer: {
                if let melding {
                    Text(melding).foregroundStyle(fout ? Color.red : Color.secondary)
                } else {
                    Text("\(concept.filter { !$0.h.isEmpty }.count) van \(concept.count) uitslagen ingevuld. \(gewijzigd ? "Nog niet opgeslagen." : "Alles opgeslagen.")")
                }
            }
            ControleSectie(r: r, concept: $concept, gewijzigd: gewijzigd) { r = $0 }
            if concept.contains(where: { liveVoor($0) != nil }) {
                Section {
                    Button("Live-standen overnemen als uitslag", systemImage: "arrow.down.doc") {
                        for i in concept.indices { neemLiveOver(i) }
                        melding = "Live-standen overgenomen. Controleer ze en tik op Opslaan."
                        fout = false
                    }
                } header: {
                    Text("Live standen")
                } footer: {
                    Text(data.handmatigLive
                         ? "Er zijn tussenstanden ingevuld door deelnemers. Inclusief doelpuntenmakers; controleer ze en sla daarna op."
                         : "Standen van Flashscore. Inclusief doelpuntenmakers; controleer ze en sla daarna op.")
                }
            }
            ForEach($concept) { $m in
                BeheerWedstrijdSectie(r: r, m: $m, opgeslagen: data.wedstrijden(r).first { $0.id == m.id },
                                      live: liveVoor(m)) {
                    if let i = concept.firstIndex(where: { $0.id == m.id }) { neemLiveOver(i) }
                }
            }
            Section {
                EmptyView()
            } footer: {
                Text("Vink per ronde één Wedstrijd van de Dag aan (bij de superronde allemaal) en kies daarbij de eerste doelpuntenmaker van beide ploegen. Was het eerste doelpunt een eigen doelpunt, kies dan Eigen doelpunt. Een wedstrijd gaat op slot bij de aftrap.")
            }
        }
        .cijferVervangt()
        .navigationTitle("Uitslagen")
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
                        .disabled(!gewijzigd)
                }
            }
        }
        .interactiveDismissDisabled(gewijzigd)
        .onAppear { if concept.isEmpty { laad() } }
        .task { data.volgSeizoen(PouleData.controleId) }
        .onChange(of: r) { _, _ in laad(); melding = nil }
        .onChange(of: data.beheerConcept(r)) { _, n in
            // nieuwe gegevens uit de database: alleen overnemen als er niets gewijzigd is
            if !gewijzigd && !bezig { concept = n; basis = n }
        }
    }

    /// Live stand van een wedstrijd die nog geen uitslag heeft (in de database én in het concept).
    private func liveVoor(_ m: BeheerWedstrijd) -> LiveStand? {
        guard m.h.isEmpty && m.a.isEmpty, let w = data.wedstrijden(r).first(where: { $0.id == m.id }) else { return nil }
        return data.live(r, w)
    }

    /// Live stand als uitslag in het concept zetten (`adTakeLive`); doelpuntenmakers alleen als ze nog leeg zijn.
    private func neemLiveOver(_ i: Int) {
        guard let l = liveVoor(concept[i]), let s = parseScore(l.score) else { return }
        concept[i].h = String(s.0)
        concept[i].a = String(s.1)
        if concept[i].wvdd {
            if concept[i].scorerHome.isEmpty { concept[i].scorerHome = l.sh }
            if concept[i].scorerAway.isEmpty { concept[i].scorerAway = l.sa }
        }
    }

    private func laad() {
        let c = data.beheerConcept(r)
        concept = c
        basis = c
    }

    private func opslaan() {
        bezig = true
        melding = nil
        let c = concept
        Task {
            defer { bezig = false }
            do {
                let n = try await data.slaRondeOp(r, c)
                basis = c
                fout = n < 0
                melding = n < 0
                    ? "Ronde \(r) opgeslagen, maar de aftrap in de voorspellingen bijwerken lukte niet. Sla de ronde later nog eens op."
                    : "Ronde \(r) opgeslagen."
            } catch let e as BeheerFout {
                fout = true
                melding = e.errorDescription
            } catch {
                fout = true
                melding = "Opslaan lukte niet: \(error.localizedDescription)"
            }
        }
    }
}

private struct BeheerWedstrijdSectie: View {
    @Environment(PouleData.self) private var data
    let r: Int
    @Binding var m: BeheerWedstrijd
    let opgeslagen: Wedstrijd?
    let live: LiveStand?
    let neemOver: () -> Void
    @State private var wisFout: String?

    var body: some View {
        Section {
            if let live { liveRegel(live) }
            HStack(spacing: 8) {
                Text(m.home).font(.subheadline).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                goals($m.h, m.home)
                Text("–").foregroundStyle(.secondary)
                goals($m.a, m.away)
                Text(m.away).font(.subheadline).lineLimit(2).multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Toggle("Wedstrijd van de Dag", isOn: $m.wvdd)
            if m.wvdd {
                maker(club: m.home, waarde: $m.scorerHome, goals: Int(m.h))
                maker(club: m.away, waarde: $m.scorerAway, goals: Int(m.a))
            }
            DisclosureGroup {
                DatePicker("Datum", selection: datum, displayedComponents: .date)
                DatePicker("Aftrap", selection: aftrap, displayedComponents: .hourAndMinute)
                Toggle("Uitgesteld", isOn: Binding(get: { !m.status.isEmpty },
                                                   set: { m.zetUitgesteld($0, opgeslagen: opgeslagen) }))
                if !m.status.isEmpty {
                    Picker("Soort", selection: Binding(get: { m.status }, set: { m.zetSoort($0) })) {
                        Text("Niet begonnen").tag("uitgesteld")
                        Text("Gestaakt").tag("gestaakt")
                    }
                    .pickerStyle(.segmented)
                    Text(uitstelTekst).font(.caption).foregroundStyle(.secondary)
                }
            } label: {
                Text("\(Tijd.datumKort(m.date)) · \(m.time.isEmpty ? Tijd.standaardAftrap : m.time)\(m.status.isEmpty ? "" : " · \(m.status)")")
                    .font(.subheadline)
                    .foregroundStyle(m.status.isEmpty ? Color.secondary : Color.orange)
            }
            .environment(\.timeZone, Tijd.zone)
        } header: {
            Text("\(m.home) – \(m.away)")
        }
    }

    /// "● live 2–1 · 1e goal …" met Overnemen, en bij handmatige tussenstanden Wis (`liverow`).
    private func liveRegel(_ l: LiveStand) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                LiveLabel()
                Text(l.score.replacingOccurrences(of: "-", with: "–"))
                    .font(.headline.monospacedDigit())
                if !l.minuut.isEmpty || l.status == "rust" {
                    Text(l.status == "rust" ? "rust" : l.minuut).font(.caption).foregroundStyle(.red)
                }
                Spacer()
                Button("Overnemen", action: neemOver)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                if data.handmatigLive, let w = opgeslagen {
                    Button("Wis", role: .destructive) {
                        Task {
                            do { try await data.slaTussenstandOp(r, w, h: "", a: "", sh: "", sa: "") }
                            catch { wisFout = (error as? BeheerFout)?.errorDescription ?? "Wissen lukte niet." }
                        }
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
            }
            if m.wvdd && !(l.sh.isEmpty && l.sa.isEmpty) {
                Text("1e goal: \(l.sh.isEmpty ? "–" : l.sh) / \(l.sa.isEmpty ? "–" : l.sa)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(bron).font(.caption2).foregroundStyle(.tertiary)
            if let wisFout { Text(wisFout).font(.caption).foregroundStyle(.red) }
        }
    }

    private var bron: String {
        guard data.handmatigLive else { return "Flashscore" }
        let l = data.handmatig[Ronde.docId(r)]?[m.id] ?? [:]
        return "Ingevuld door \(l["by"] as? String ?? "onbekend")"
    }

    private var uitstelTekst: String {
        var t = m.status == "gestaakt"
            ? "Al begonnen en gestaakt: voorspellingen blijven op slot. Vul hierboven de nieuwe datum in."
            : "Niet begonnen: deelnemers kunnen hun voorspelling aanpassen tot de nieuwe aftrap. Vul hierboven de nieuwe datum in."
        if !m.origDate.isEmpty { t += " Oorspronkelijk: \(Tijd.datumKort(m.origDate)) \(m.origTime.isEmpty ? Tijd.standaardAftrap : m.origTime)." }
        return t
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

    // datum en aftrap als tekst ("2026-12-06", "14:30"), in Nederlandse tijd
    private var datum: Binding<Date> {
        Binding(get: {
            Date(timeIntervalSince1970: (Tijd.ams(m.date, "12:00") ?? Tijd.nuMs()) / 1000)
        }, set: { d in
            let c = Tijd.kalender.dateComponents([.year, .month, .day], from: d)
            m.date = String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
        })
    }

    private var aftrap: Binding<Date> {
        Binding(get: {
            let t = m.time.isEmpty ? Tijd.standaardAftrap : m.time
            let d = m.date.isEmpty ? "2026-01-01" : m.date
            return Date(timeIntervalSince1970: (Tijd.ams(d, t) ?? Tijd.nuMs()) / 1000)
        }, set: { d in
            let c = Tijd.kalender.dateComponents([.hour, .minute], from: d)
            m.time = String(format: "%02d:%02d", c.hour ?? 14, c.minute ?? 30)
        })
    }
}

extension PouleData {
    /// Waar Beheer → Uitslagen opent: de laatste ronde met een begonnen wedstrijd zonder uitslag, anders de open ronde.
    func beheerStandaardRonde() -> Int {
        for r in rondeNummers.reversed() where wedstrijden(r).contains(where: { Tijd.begonnen($0, nu: tik) && parseScore($0.result) == nil }) {
            return r
        }
        return startRonde()
    }
}

/// Controle met VI.nl (`ctlBlock`): verschillen die de meldingentaak twee keer zag, met Overnemen en Klopt zo.
private struct ControleSectie: View {
    @Environment(PouleData.self) private var data
    let r: Int
    @Binding var concept: [BeheerWedstrijd]
    let gewijzigd: Bool
    let kiesRonde: (Int) -> Void
    @State private var fout: String?

    var body: some View {
        let alle = data.controles([r: concept])
        let hier = alle.filter { $0.ronde == r }
        let anders = Array(Set(alle.filter { $0.ronde != r }.map(\.ronde))).sorted()
        if !hier.isEmpty || !anders.isEmpty {
            Section {
                ForEach(hier) { x in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(PouleData.controleTekst(x)).font(.subheadline)
                        if x.doorClaude {
                            Text("VI.nl is anders opgebouwd; Claude las de pagina. Kijk het zelf goed na.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        HStack(spacing: 10) {
                            if x.soort != "status" {
                                Button("Overnemen") { neemOver(x) }
                                    .buttonStyle(.borderedProminent)
                            }
                            Button("Klopt zo") { kloptZo(x) }
                                .buttonStyle(.bordered)
                            Spacer()
                            if let url = URL(string: x.url), !x.url.isEmpty {
                                Link("VI.nl", destination: url).font(.subheadline)
                            }
                        }
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)
                }
                if hier.isEmpty {
                    Text("In deze ronde geen verschillen.").foregroundStyle(.secondary)
                }
                ForEach(anders, id: \.self) { a in
                    Button("Verschillen in ronde \(a)") { kiesRonde(a) }
                        .disabled(gewijzigd)
                }
            } header: {
                Text("Controle met VI.nl")
            } footer: {
                if let fout { Text(fout).foregroundStyle(.red) } else if hier.contains(where: { $0.soort != "status" }) {
                    Text("Overnemen zet het in de ronde hieronder; vergeet daarna niet op te slaan.")
                }
            }
        }
    }

    private func neemOver(_ x: PouleData.Controle) {
        guard let i = concept.firstIndex(where: { $0.id == x.mid }) else { return }
        PouleData.neemOver(x, &concept[i])
    }

    private func kloptZo(_ x: PouleData.Controle) {
        fout = nil
        Task {
            do { try await data.controleKloptZo(x) } catch { fout = "Opslaan lukte niet. Probeer het opnieuw." }
        }
    }
}

/// Herinnering sturen aan wie nog niet klaar is, en een testmelding naar jezelf (`herinneringBlok`/`testPush`).
struct BeheerMeldingen: View {
    @Environment(PouleData.self) private var data
    @State private var toestellen: [String: Int]?
    @State private var plagend = false
    @State private var vraag = false
    @State private var bezig = false
    @State private var uitkomst: (tekst: String, fout: Bool)?
    @State private var test: (tekst: String, fout: Bool)?

    var body: some View {
        let r = data.openRonde()
        let nietKlaar = data.klaarStatus(r).filter { !$0.klaar }.map(\.p)
        let met = nietKlaar.filter { (toestellen?[$0] ?? 0) > 0 }
        let zonder = nietKlaar.filter { (toestellen?[$0] ?? 0) == 0 }
        Form {
            Section {
                if toestellen == nil {
                    ProgressView()
                } else if nietKlaar.isEmpty {
                    Text("Iedereen heeft ronde \(r) ingevuld.")
                } else {
                    LabeledContent("Krijgt een melding", value: met.isEmpty ? "niemand" : met.map { data.naam($0) }.joined(separator: ", "))
                    if !zonder.isEmpty {
                        LabeledContent("Zonder toestel", value: zonder.map { data.naam($0) }.joined(separator: ", "))
                    }
                    Picker("Toon", selection: $plagend) {
                        Text("Vriendelijk").tag(false)
                        Text("Plagend").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Button(bezig ? "Versturen…" : "Herinnering sturen aan \(met.count)") { vraag = true }
                        .disabled(met.isEmpty || bezig)
                        .confirmationDialog("Zeker weten?", isPresented: $vraag, titleVisibility: .visible) {
                            Button("Ja, versturen") { stuur(r, met) }
                        } message: {
                            Text("Dit stuurt nu een melding aan \(met.map { data.naam($0) }.joined(separator: ", ")).")
                        }
                }
            } header: {
                Text("Herinnering voor ronde \(r)")
            } footer: {
                if let uitkomst {
                    Text(uitkomst.tekst).foregroundStyle(uitkomst.fout ? Color.red : Color.secondary)
                } else {
                    Text("Een melding naar wie nog niet klaar is en meldingen aan heeft. Wie herinneringen heeft uitgezet, krijgt niets. Hooguit 12 per dag.")
                }
            }
            Section {
                Button("Testmelding naar mezelf") { stuurTest() }
                    .disabled(bezig)
            } footer: {
                if let test {
                    Text(test.tekst).foregroundStyle(test.fout ? Color.red : Color.secondary)
                } else {
                    Text("Stuurt een melding naar al je eigen toestellen, om te kijken of meldingen werken.")
                }
            }
        }
        .navigationTitle("Meldingen sturen")
        .navigationBarTitleDisplayMode(.inline)
        .task { toestellen = await data.toestellenPerSpeler() }
    }

    private func stuur(_ r: Int, _ wie: [String]) {
        bezig = true
        uitkomst = nil
        Task {
            let body: [String: Any] = ["soort": "herinnering", "ronde": r, "spelers": wie, "toon": plagend ? "plagend" : "vriendelijk"]
            uitkomst = await data.stuurMelding(body)
            bezig = false
        }
    }

    private func stuurTest() {
        bezig = true
        test = nil
        Task {
            let body: [String: Any] = ["soort": "test"]
            let j = await data.stuurMelding(body)
            if !j.fout && j.tekst.hasPrefix("Verstuurd") {
                test = (tekst: "Testmelding verstuurd. Kijk op je toestel.", fout: false)
            } else {
                test = j
            }
            bezig = false
        }
    }
}

/// Waar de beheerder heen kan vanuit Instellingen.
enum BeheerPlek: Hashable {
    case uitslagen(Int)
    case meldingen
    case inzicht
    case claude
    case vraag
    case voorspellingen(Int)
    case extra
    case selecties
    case spelers
    case topscorers
    case fouten
}
