import SwiftUI

/// Beheer → Inzicht (`beheerInzicht` in de webapp): betrokkenheid, seizoensfeiten en kosten van Claude.
/// Een gewone systeemlijst: geen eigen glas.
struct BeheerInzicht: View {
    @Environment(PouleData.self) private var data

    var body: some View {
        ScrollViewReader { lezer in
            lijst
                // `-pouleBeheerPlek gemeld` (schermafbeelding): scroll naar de gemelde inhoud
                .onAppear {
                    guard UserDefaults.standard.string(forKey: "pouleBeheerPlek") == "gemeld" else { return }
                    Task {
                        try? await Task.sleep(for: .milliseconds(600))
                        lezer.scrollTo("gemeld", anchor: .top)
                    }
                }
        }
    }

    private var lijst: some View {
        List {
            GezondheidSectie()
            FoutenSectie()
            GemeldSectie().id("gemeld")
            if let inz = data.inzicht {
                betrokkenheid(inz)
                feiten()
                kosten(inz)
            } else {
                Section {
                    HStack {
                        Spacer()
                        ProgressView("Laden…")
                        Spacer()
                    }
                }
            }
        }
        .navigationTitle("Inzicht")
        .navigationBarTitleDisplayMode(.inline)
        .task { await data.laadInzicht() }
        .refreshable { await data.laadInzicht() }
    }

    // MARK: Betrokkenheid

    @ViewBuilder
    private func betrokkenheid(_ inz: PouleData.Inzicht) -> some View {
        let b = data.betrokkenheid()
        let rijen = data.spelers.map { p in (p: p, g: inz.gezien[p], b: b.per[p]) }
            .sorted { ($0.g?.at ?? 0) > ($1.g?.at ?? 0) }
        Section {
            ForEach(rijen, id: \.p) { x in
                BetrokkenRegel(p: x.p, gezien: x.g, b: x.b)
            }
        } header: {
            Text("Betrokkenheid")
        } footer: {
            Text(b.n > 0
                 ? "Laatste \(b.n) afgesloten \(b.n == 1 ? "ronde" : "rondes"): hoe vaak iemand alles invulde en hoe lang voor de eerste aftrap hij voor het laatst iets wijzigde. Daarnaast wanneer iemand de app voor het laatst opende. Alleen jij ziet dit."
                 : "Zodra een ronde is afgesloten, zie je hier wie op tijd invult. Daarnaast wanneer iemand de app voor het laatst opende. Alleen jij ziet dit.")
        }
    }

    // MARK: Seizoensfeiten

    @ViewBuilder
    private func feiten() -> some View {
        let L = data.seizoensfeiten()
        if !L.isEmpty {
            Section {
                ForEach(L, id: \.0) { f in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.0)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(f.1)
                            .font(.subheadline)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Seizoensfeiten")
            } footer: {
                Text("Alleen bevestigde uitslagen.")
            }
        }
    }

    // MARK: Kosten van Claude

    @ViewBuilder
    private func kosten(_ inz: PouleData.Inzicht) -> some View {
        let maanden = Array(inz.kosten.keys.sorted().reversed().prefix(6))
        Section {
            if let nu = maanden.first, let taken = inz.kosten[nu] {
                LabeledContent {
                    Text(PouleData.dollar(totaal(taken))).fontWeight(.semibold)
                } label: {
                    Text(PouleData.maandNaam(nu).capitalized).fontWeight(.semibold)
                }
                ForEach(taken.sorted { $0.value.cent > $1.value.cent }, id: \.key) { x in
                    LabeledContent {
                        Text(PouleData.dollar(x.value.cent))
                    } label: {
                        Text("\(PouleData.kostenNaam[x.key] ?? x.key)  ·  \(x.value.n)×")
                    }
                    .font(.subheadline)
                    .padding(.leading, 12)
                }
                ForEach(maanden.dropFirst(), id: \.self) { m in
                    LabeledContent(PouleData.maandNaam(m).capitalized, value: PouleData.dollar(totaal(inz.kosten[m] ?? [:])))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Nog niets bijgehouden. Dit begint bij de eerstvolgende tekst van Claude.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Kosten van Claude")
        } footer: {
            if !maanden.isEmpty {
                Text("Een schatting uit het aantal tokens en de prijzen die in de code staan. Het echte bedrag staat in je Anthropic-account.")
            }
        }
    }

    private func totaal(_ t: [String: (n: Int, cent: Double)]) -> Double {
        t.values.reduce(0) { $0 + $1.cent }
    }
}

private struct BetrokkenRegel: View {
    @Environment(PouleData.self) private var data
    let p: String
    let gezien: PouleData.Gezien?
    let b: PouleData.Betrokken?

    var body: some View {
        let at = gezien?.at ?? 0
        let oud = at == 0 || Date.now.timeIntervalSince1970 - at > 7 * 86400
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Letter(speler: p)
                Text(data.naam(p)).fontWeight(.semibold)
                Spacer()
                Text(wanneer(at))
                    .font(.subheadline)
                    .foregroundStyle(oud ? Color.orange : Color.secondary)
            }
            if let b, b.n > 0 {
                Text(invullen(b))
                    .font(.footnote)
            }
            if let t = toestel {
                Text(t)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func wanneer(_ s: Double) -> String {
        guard s > 0 else { return "nog nooit" }
        let m = Int(((Date.now.timeIntervalSince1970 - s) / 60).rounded())
        if m < 2 { return "nu" }
        if m < 60 { return "\(m) min geleden" }
        return Tijd.wanneer(s * 1000)
    }

    private func invullen(_ b: PouleData.Betrokken) -> String {
        var t = "\(b.vol) van \(b.n) \(b.n == 1 ? "ronde" : "rondes") helemaal ingevuld"
        var stijl: [String] = []
        if let m = b.mediaan { stijl.append("vult meestal \(PouleData.urenTekst(m)) voor de eerste aftrap in") }
        if b.laat > 0 { stijl.append("\(b.laat)× in de laatste 2 uur") }
        if b.na > 0 { stijl.append("\(b.na)× nog na de eerste aftrap bijgewerkt") }
        if !stijl.isEmpty { t += " · " + stijl.joined(separator: " · ") }
        return t
    }

    private var toestel: String? {
        guard let g = gezien else { return nil }
        var delen = [g.toestel, g.scherm].filter { !$0.isEmpty }
        if !g.meldingen.isEmpty { delen.append("meldingen \(g.meldingen)") }
        var t = delen.joined(separator: " · ")
        let ander = g.toestellen.filter { $0.key != g.toestel }.sorted { $0.value > $1.value }
            .map { "\($0.key) \(wanneer($0.value))" }
        if !ander.isEmpty { t += (t.isEmpty ? "" : "\n") + "Ook: " + ander.joined(separator: ", ") }
        return t.isEmpty ? nil : t
    }
}

/// Beheer → Claude en de teksten (`claudeCard`): wat Claude meekrijgt bij terugblik, voorbeschouwing,
/// persoonlijke zin en seizoensprijzen.
struct BeheerClaude: View {
    @Environment(PouleData.self) private var data
    @State private var concept: PouleData.ClaudeInstelling?
    @State private var bezig = false
    @State private var melding: String?

    private static let tonen: [(String, String)] = [("netjes", "Netjes"), ("knipoog", "Met een knipoog"), ("plagen", "Flink plagen")]

    var body: some View {
        let r = data.openRonde()
        Form {
            if concept != nil {
                let c = Binding(get: { concept ?? .init() }, set: { concept = $0 })
                Section {
                    TextField("Bijvoorbeeld: Speler 2 is fan van Katwijk en voorspelt Katwijk altijd te hoog.",
                              text: c.overOns, axis: .vertical)
                        .lineLimit(5...14)
                } header: {
                    Text("Over ons")
                } footer: {
                    Text("Bijnamen, clubliefdes, rivaliteiten, vaste grappen, en waar Claude níet over moet grappen.")
                }
                Section {
                    TextField("Bijvoorbeeld: Speler 4 is zaterdag jarig", text: c.tip, axis: .vertical)
                        .lineLimit(1...5)
                } header: {
                    Text("Tip voor ronde \(r)")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Alleen voor de voorbeschouwing en de terugblik van ronde \(r); daarna telt hij niet meer.")
                        if let oud = data.inzicht?.claude, !oud.tip.isEmpty, oud.tipVoor > 0, oud.tipVoor != r {
                            Text("Vorige tip (ronde \(oud.tipVoor)): \"\(oud.tip)\"")
                        }
                    }
                }
                Section("Toon") {
                    Picker("Toon", selection: c.toon) {
                        ForEach(Self.tonen, id: \.0) { t in Text(t.1).tag(t.0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    Button(bezig ? "Opslaan…" : "Opslaan") { Task { await opslaan() } }
                        .disabled(bezig || concept == bewaard(r))
                } footer: {
                    if let melding {
                        Text(melding)
                    } else if let t = data.inzicht?.claude.bijgewerkt {
                        Text("Laatst opgeslagen \(Tijd.wanneer(t.timeIntervalSince1970 * 1000))")
                    }
                }
            } else {
                ProgressView("Laden…")
            }
        }
        .navigationTitle("Claude en de teksten")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top, spacing: 0) {
            Text("Wat je hier invult, krijgt Claude mee bij de terugblik, de voorbeschouwing, de persoonlijke zin bij \"Ronde klaar\" en de seizoensprijzen. Alleen jij ziet dit; de teksten die eruit komen leest iedereen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .pouleAchtergrond()
        }
        .task {
            if data.inzicht == nil { await data.laadInzicht() }
            if concept == nil { concept = bewaard(r) }
        }
    }

    /// Het opgeslagen concept: de tip telt alleen voor de ronde waar hij voor was.
    private func bewaard(_ r: Int) -> PouleData.ClaudeInstelling {
        var c = data.inzicht?.claude ?? .init()
        if c.tipVoor != r { c.tip = "" }
        c.tipVoor = r
        c.bijgewerkt = nil
        return c
    }

    private func opslaan() async {
        guard let c = concept else { return }
        bezig = true
        defer { bezig = false }
        do {
            try await data.slaClaudeOp(c)
            concept = bewaard(data.openRonde())
            melding = "Opgeslagen. Claude gebruikt dit bij de volgende tekst."
        } catch {
            melding = "Opslaan lukte niet: \(error.localizedDescription)"
        }
    }
}

/// Gezondheid van de automatische taken (`gezondheidCard`): problemen altijd zichtbaar, de rest ingeklapt.
struct GezondheidSectie: View {
    @Environment(PouleData.self) private var data
    @State private var allesTonen = false

    var body: some View {
        let rijen = data.gezondheid(nu: Tijd.nuMs(data.tik))
        let problemen = rijen.filter { $0.staat == .bad || $0.staat == .old }
        let rest = rijen.filter { $0.staat != .bad && $0.staat != .old }
        Section {
            ForEach(problemen) { TaakRij(rij: $0) }
            if !rest.isEmpty {
                DisclosureGroup(isExpanded: $allesTonen) {
                    ForEach(rest) { TaakRij(rij: $0) }
                } label: {
                    Text("\(problemen.isEmpty ? "Alle taken" : "Overige taken") bekijken (\(rest.count))")
                        .font(.subheadline)
                }
            }
        } header: {
            Text("Gezondheid")
        } footer: {
            Text(PouleData.gezondheidKop(rijen))
                .foregroundStyle(rijen.contains { $0.staat == .bad } ? Color.red
                                 : rijen.contains { $0.staat == .old } ? Color.orange : Color.green)
        }
        .task { data.volgGezondheid() }
    }
}

private struct TaakRij: View {
    let rij: PouleData.TaakRegel

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .fill(kleur)
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(rij.naam).font(.subheadline.weight(.semibold))
                    if let t = rij.tijd {
                        Text("· \(Tijd.wanneer(t))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if !rij.tekst.isEmpty {
                    Text(rij.tekst)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(rij.naam), \(staatTekst). \(rij.tekst)")
    }

    private var kleur: Color {
        switch rij.staat {
        case .ok: .green
        case .old: .orange
        case .bad: .red
        case .none: .gray
        }
    }

    private var staatTekst: String {
        switch rij.staat {
        case .ok: "in orde"
        case .old: "al lang niet gedraaid"
        case .bad: "mislukt"
        case .none: "nog niet gedraaid"
        }
    }
}

/// Vraag het de poule (`vraagCard`): Claude rekent met alle uitslagen en voorspellingen.
struct BeheerVraag: View {
    @Environment(PouleData.self) private var data
    @State private var vraag = ""
    @State private var bezig = false
    @State private var fout: String?
    @State private var laatste: PouleData.VraagAntwoord?
    @State private var eerder: [PouleData.VraagAntwoord] = PouleData.eerdereVragen()
    @State private var tipTik = 0
    @FocusState private var typen: Bool

    var body: some View {
        ScrollViewReader { proxy in
        Form {
            if data.hulpUrl?.isEmpty ?? true, !data.proef {
                Section {
                    Text("Nog niet ingesteld: dit werkt zodra het tweede programma bij Cloudflare staat (zie cloudflare/LEESMIJ.md).")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    TextField("Bijvoorbeeld: wie voorspelt het vaakst een gelijkspel?", text: $vraag, axis: .vertical)
                        .lineLimit(3...8)
                        .focused($typen)
                        .disabled(bezig)
                        .onChange(of: vraag) { _, v in if v.count > 600 { vraag = String(v.prefix(600)) } }
                        .id("vraag")
                    Button {
                        Task { await stel() }
                    } label: {
                        if bezig {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Even rekenen… (± een halve minuut)")
                            }
                        } else {
                            Text("Vraag het")
                        }
                    }
                    .disabled(bezig || vraag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } footer: {
                    Text("Claude rekent met alle uitslagen en voorspellingen. Alleen jij ziet dit. Een vraag kost ongeveer 5 tot 20 dollarcent.")
                }
                Section("Ideeën") {
                    tipStrook(PouleData.vraagTips)
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }
                if let fout {
                    Section {
                        Text(fout).foregroundStyle(.red)
                    }
                }
                if let a = laatste {
                    let vervolg = Array(PouleData.vraagTips.filter { $0 != a.vraag }.prefix(3))
                    Section {
                        AntwoordTekst(a: a, metKosten: true)
                            .id("antwoord")
                        if !vervolg.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Nog een vraag?")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                tipStrook(vervolg) {
                                    withAnimation { proxy.scrollTo("vraag", anchor: .top) }
                                }
                            }
                            .padding(.top, 4)
                        }
                    } header: {
                        Text("Antwoord")
                    }
                }
                let oud = eerder.filter { $0 != laatste }
                if !oud.isEmpty {
                    Section("Eerdere vragen (\(oud.count))") {
                        ForEach(oud) { a in
                            DisclosureGroup {
                                AntwoordTekst(a: a, metKosten: false)
                            } label: {
                                Text(a.vraag).font(.subheadline)
                            }
                        }
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: tipTik)
        // Na een antwoord meteen erheen, anders staat het onder de rand van het scherm.
        .onChange(of: laatste) { _, a in
            guard a != nil else { return }
            withAnimation { proxy.scrollTo("antwoord", anchor: .top) }
        }
        }
        .navigationTitle("Vraag het de poule")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // `-pouleVraagProef YES`: meteen een proefantwoord met blokken (schermafbeeldingen)
            if data.proef, laatste == nil, UserDefaults.standard.bool(forKey: "pouleVraagProef") {
                vraag = PouleData.vraagTips[0]
                await stel()
            }
        }
    }

    private func tipStrook(_ tips: [String], naTik: (@MainActor () -> Void)? = nil) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(tips, id: \.self) { t in
                    Button(t) {
                        vraag = t
                        tipTik += 1
                        naTik?()
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .disabled(bezig)
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func stel() async {
        typen = false
        bezig = true
        fout = nil
        defer { bezig = false }
        switch await data.vraagHetDePoule(vraag) {
        case .success(let a):
            laatste = a
            eerder = PouleData.eerdereVragen()
        case .failure(let f):
            fout = f.tekst
        }
    }
}

private struct AntwoordTekst: View {
    let a: PouleData.VraagAntwoord
    let metKosten: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(a.vraag)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            if let bl = a.blokken, !bl.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(bl.enumerated()), id: \.offset) { _, b in VraagBlokWeergave(blok: b) }
                }
                .padding(.vertical, 4)
            } else {
                // **vet** uit het antwoord van Claude
                Text((try? AttributedString(markdown: a.antwoord,
                                            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(a.antwoord))
                    .textSelection(.enabled)
            }
            if metKosten, let c = a.cent {
                Text("Ongeveer \(String(format: "%g", c).replacingOccurrences(of: ".", with: ",")) dollarcent")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if !metKosten {
                Text(a.wanneer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
