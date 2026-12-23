import SwiftUI

/// Tabblad Ronde: invullen en bekijken in één scherm, zoals `vRonde` in de webapp.
/// Per wedstrijd één kaart die meeverandert: vóór de aftrap de invulvakjes (wedstrijden met dezelfde aftrap
/// samen in één kaart), daarna de stand, jouw punten en de voorspellingen van iedereen.
/// Inhoudslaag: effen kaarten. Functionele laag: de systeembalken en de opslagmelding onderaan (glas).
struct RondeScherm: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    /// Zelf gekozen ronde (nil = de ronde waar het tabblad op opent). `-pouleRonde 8` voor schermafbeeldingen.
    @State private var gekozen: Int? = {
        let n = UserDefaults.standard.integer(forKey: "pouleRonde")
        return n > 0 ? n : nil
    }()
    @State private var uitgeklapt: Set<String> = []
    /// "Alles uitklappen" (`S.rcAll`).
    @State private var allesOpen = false
    /// `-pouleRondePlaatje 8` opent het rondeoverzicht (schermafbeeldingen).
    @State private var plaatjeRonde: PlaatjeKeuze? = {
        let n = UserDefaults.standard.integer(forKey: "pouleRondePlaatje")
        return n > 0 ? PlaatjeKeuze(r: n) : nil
    }()
    @State private var leesTekst: ThuisScherm.TekstKeuze?
    @Namespace private var tekstZoom

    struct PlaatjeKeuze: Identifiable { let r: Int; var id: Int { r } }
    @FocusState private var veld: Veld?
    /// Doelpuntenmaker die nog ontbreekt en even oplicht nadat je op "1 doelpuntenmaker ontbreekt" tikte.
    @State private var wijs: Ontbreekt?

    struct Veld: Hashable {
        let mid: String
        let uit: Bool
    }

    private enum Blok: Identifiable {
        case open(aftrap: Double, [Wedstrijd])
        case dicht(Wedstrijd)

        var id: String {
            switch self {
            case .open(let a, let ms): "open-\(Int(a))-\(ms.first?.id ?? "")"
            case .dicht(let m): m.id
            }
        }
    }

    private var ronde: Int {
        if let gekozen, data.rondes[gekozen] != nil { return gekozen }
        return data.startRonde()
    }

    var body: some View {
        ScrollViewReader { lezer in scherm(lezer) }
    }

    @ViewBuilder
    private func scherm(_ lezer: ScrollViewProxy) -> some View {
        let r = ronde
        let ms = data.wedstrijden(r)
        let open = ms.filter { !Tijd.opSlot($0, nu: data.tik) }
        let start = data.startRonde()
        ScrollView {
            VStack(spacing: 14) {
                RondeTitel(ronde: r, datums: RondeKop.datums(ms), rondes: data.rondeNummers, kies: kies)
                if data.geladen && r != start {
                    // zelf naar een andere ronde gegaan: in één tik terug naar de ronde van nu
                    Button("Naar ronde \(start)", systemImage: r < start ? "arrow.right" : "arrow.left") {
                        veld = nil
                        withAnimation(.snappy) { gekozen = nil }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHint("Terug naar de ronde van nu")
                }
                if let fout = data.laadFout, !data.geladen {
                    ContentUnavailableView("Laden lukt niet", systemImage: "wifi.exclamationmark", description: Text(fout))
                } else if !data.geladen {
                    LaadSkelet(kaarten: 3)
                } else if ms.isEmpty {
                    ContentUnavailableView("Geen wedstrijden", systemImage: "calendar",
                                           description: Text("In deze ronde staan nog geen wedstrijden."))
                } else {
                    RondeKop(ronde: r, open: open.filter { !Tijd.uitgesteld($0) }, stap: stap, kies: { n in
                        veld = nil
                        gekozen = n
                    }, naarOpen: { naarOntbrekend(lezer) })
                    let o = data.openRonde()
                    if o > r && open.isEmpty && data.wordtGespeeld(r) {
                        let k = data.wedstrijden(o).filter { !Tijd.opSlot($0, nu: data.tik) }.map(Tijd.aftrap).min()
                        HStack(spacing: 10) {
                            Text("Deze ronde wordt nu gespeeld. Ronde \(o) staat al open" + (k.map { ", eerste wedstrijd " + Tijd.datumKort(Tijd.dag($0)) } ?? "") + ".")
                                .font(.subheadline)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button("Ronde \(o) invullen") { gekozen = o }
                                .font(.subheadline.weight(.semibold))
                                .buttonStyle(.borderedProminent)
                                .buttonBorderShape(.capsule)
                        }
                        .padding(14)
                        .background(Color.pouleZacht, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
                    }
                    if ms.count > 1 && ms.allSatisfy(\.isWvdD) {
                        (Text("Superronde! ").bold() + Text("Alle wedstrijden zijn deze ronde een Wedstrijd van de Dag: 12 punten voor een exacte uitslag en bij elke wedstrijd +4 per goede eerste doelpuntenmaker."))
                            .font(.subheadline)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.pouleZacht, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
                    }
                    if !open.isEmpty {
                        Text("Wat je invult, wordt vanzelf opgeslagen. Voorspellingen van anderen zie je pas na de aftrap.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                    let gespeeld = ms.filter { Tijd.opSlot($0, nu: data.tik) && parseScore($0.result) != nil }.count
                    if gespeeld > 1 {
                        HStack {
                            Text(allesOpen ? "\(gespeeld) gespeelde wedstrijden" : "\(gespeeld) gespeelde wedstrijden zijn ingeklapt")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button(allesOpen ? "Alles inklappen" : "Alles uitklappen") {
                                withAnimation(.snappy) {
                                    allesOpen.toggle()
                                    uitgeklapt = []
                                }
                            }
                            .font(.footnote.weight(.semibold))
                        }
                        .padding(.horizontal, 4)
                    }
                    ForEach(blokken(r, ms)) { blok in
                        switch blok {
                        case .open(let aftrap, let groep):
                            OpenKaart(ronde: r, aftrap: aftrap, wedstrijden: groep, veld: $veld, wijs: wijs, volgende: volgende)
                        case .dicht(let m):
                            WedstrijdKaart(ronde: r, wedstrijd: m,
                                           ingeklapt: parseScore(m.result) != nil && !allesOpen && !uitgeklapt.contains(m.id)
                                               && UserDefaults.standard.string(forKey: "pouleReacties") != m.id) {
                                withAnimation(.snappy) {
                                    if uitgeklapt.contains(m.id) { uitgeklapt.remove(m.id) } else { uitgeklapt.insert(m.id) }
                                }
                            }
                        }
                    }
                    // onderaan (`rondeTail`): punten, verloop, terugblik, rondeoverzicht, head-to-head
                    if ms.contains(where: { Tijd.opSlot($0, nu: data.tik) }) { RondePunten(ronde: r) }
                    VerloopKaart(ronde: r)
                    JouwRondeKaart(ronde: r)
                    if let t = data.tekst(PouleData.terugblikId(r)) {
                        let id = PouleData.terugblikId(r)
                        TekstKaart(soort: "Terugblik", r: r, tekst: t) {
                            leesTekst = ThuisScherm.TekstKeuze(id: id, r: r, soort: "Terugblik")
                        }
                        .matchedTransitionSource(id: id, in: tekstZoom)
                    }
                    if data.rondeHeeftUitslag(r) {
                        actieKaart("Rondeoverzicht", knop: "Deel", vol: true) { plaatjeRonde = PlaatjeKeuze(r: r) }
                    }
                    if data.rondeNummers.contains(where: data.rondeHeeftUitslag) {
                        actieKaart("Twee spelers vergelijken", knop: "Head-to-head", vol: false) { nav.openVergelijk(r, data.ik) }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .cijferVervangt()
        .pouleAchtergrond()
        // grote kop "Ronde 9 ⌄" bovenaan is een keuzemenu; na scrollen staat de titel klein in de balk
        .scrollTitel("Ronde \(r)")
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button("Vorige ronde", systemImage: "chevron.left") { stap(-1) }
                    .disabled(data.rondeNummers.first.map { r <= $0 } ?? true)
                Button("Volgende ronde", systemImage: "chevron.right") { stap(1) }
                    .disabled(data.rondeNummers.last.map { r >= $0 } ?? true)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Klaar") { veld = nil }
            }
        }
        .sensoryFeedback(.selection, trigger: r)
        .sensoryFeedback(.selection, trigger: uitgeklapt)
        .sensoryFeedback(.selection, trigger: allesOpen)
        // safeAreaInset i.p.v. safeAreaBar: zo tekent iOS 26 geen extra donkere verloopwaas
        // over de hele breedte achter de zwevende opslagmelding.
        .safeAreaInset(edge: .bottom, spacing: 0) { OpslagMeldingBalk() }
        // `-pouleRondeSchuif 10-4`: schuif naar die wedstrijd (schermafbeeldingen)
        .task {
            guard let mid = UserDefaults.standard.string(forKey: "pouleRondeSchuif") else { return }
            try? await Task.sleep(for: .seconds(1))
            lezer.scrollTo(Ontbreekt.schermId(mid), anchor: .center)
        }
        .sheet(item: $plaatjeRonde) { k in
            RondePlaatjeVenster(r: k.r)
        }
        .sheet(item: $leesTekst) { k in
            TekstScherm(keuze: k)
                .navigationTransition(.zoom(sourceID: k.id, in: tekstZoom))
        }
        .navigationDestination(for: RondeKeuze.self) { k in
            DeelnemerRondeScherm(p: k.p, r: k.r)
        }
        .onAppear { neemVerzoek() }
        .task(id: r) {
            data.volgSeizoen(PouleData.verslagId(r))
            data.volgSeizoen(PouleData.videoId(r))
            data.volgSeizoen(PouleData.terugblikId(r))
            if data.rondeHeeftUitslag(r) { data.volgSeizoen(PouleData.jouwrondeId(r)) }
        }
        .onChange(of: nav.rondeVerzoek) { neemVerzoek() }
        .onChange(of: veld) { oud, _ in
            // een vakje verlaten slaat meteen op
            if oud != nil { data.planOpslaan(direct: true) }
        }
    }

    /// Een ander scherm vroeg om een bepaalde ronde (bijv. "Invullen" op Thuis).
    private func neemVerzoek() {
        guard let v = nav.rondeVerzoek else { return }
        veld = nil
        switch v {
        case .ronde(let r): gekozen = r
        case .standaard: gekozen = nil
        }
        nav.rondeVerzoek = nil
    }

    private func stap(_ d: Int) {
        let rs = data.rondeNummers
        guard let i = rs.firstIndex(of: ronde) else { return }
        let j = i + d
        guard rs.indices.contains(j) else { return }
        kies(rs[j])
    }

    private func kies(_ n: Int) {
        veld = nil
        withAnimation(.snappy) { gekozen = n }
    }

    /// Kaart met een titel en één knop (`recapcta`): "Rondeoverzicht · Deel", "Twee spelers vergelijken · Head-to-head".
    private func actieKaart(_ titel: String, knop: String, vol: Bool, _ actie: @escaping () -> Void) -> some View {
        HStack {
            Text(titel).font(.headline)
            Spacer()
            if vol {
                Button(knop, action: actie)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
            } else {
                Button(knop, action: actie)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        }
        .padding(16)
        .kaartStijl()
    }

    /// "x wedstrijden open ↓": naar het eerste lege vakje (`focusMissing`); zijn alle uitslagen er, dan naar de
    /// eerste doelpuntenmaker die ontbreekt. Een keuzelijst kan de app niet zelf openen, dus die licht even op.
    private func naarOntbrekend(_ lezer: ScrollViewProxy) {
        guard let eerste = data.ontbreekt(ronde).first else { return }
        withAnimation(.snappy) { lezer.scrollTo(Ontbreekt.schermId(eerste.mid), anchor: .center) }
        switch eerste {
        case .score(let mid, let uit):
            veld = Veld(mid: mid, uit: uit)
        case .maker:
            veld = nil
            withAnimation(.snappy) { wijs = eerste }
            Task {
                try? await Task.sleep(for: .seconds(2))
                withAnimation(.snappy) { wijs = nil }
            }
        }
    }

    /// Open wedstrijden met dezelfde aftrap komen samen in één kaart; de rest krijgt elk een eigen kaart.
    private func blokken(_ r: Int, _ ms: [Wedstrijd]) -> [Blok] {
        var uit: [Blok] = []
        var groep: [Wedstrijd] = []
        var groepAftrap: Double = 0
        func sluit() {
            if !groep.isEmpty { uit.append(.open(aftrap: groepAftrap, groep)) }
            groep = []
        }
        for m in ms {
            let invulbaar = !Tijd.opSlot(m, nu: data.tik)
            if invulbaar {
                let a = Tijd.aftrap(m)
                if !groep.isEmpty && a != groepAftrap { sluit() }
                groepAftrap = a
                groep.append(m)
            } else {
                sluit()
                uit.append(.dicht(m))
            }
        }
        sluit()
        return uit
    }

    /// Snel invullen: na één cijfer door naar het volgende vakje.
    private func volgende(_ v: Veld) {
        let velden = data.wedstrijden(ronde).filter { !Tijd.opSlot($0) }
            .flatMap { [Veld(mid: $0.id, uit: false), Veld(mid: $0.id, uit: true)] }
        if let i = velden.firstIndex(of: v), i + 1 < velden.count {
            veld = velden[i + 1]
        } else {
            veld = nil
        }
    }
}

// MARK: - Kop van de ronde

struct RondeKop: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    let open: [Wedstrijd]
    let stap: (Int) -> Void
    let kies: (Int) -> Void
    let naarOpen: () -> Void
    @State private var toonStatus = false
    @State private var toonUitleg = false
    @State private var wasOnvolledig = false
    @State private var netAfgerond = 0

    var body: some View {
        let ms = data.wedstrijden(ronde)
        let opSlot = ms.contains { Tijd.opSlot($0, nu: data.tik) }
        Kaart {
            if let eerste = open.map(Tijd.aftrap).min() {
                aftelling(eerste, laatste: open.map(Tijd.aftrap).max() ?? eerste, opSlot: opSlot)
            }
            HStack(spacing: 8) {
                if !open.isEmpty {
                    let st = data.klaarStatus(ronde)
                    let n = st.filter(\.klaar).count
                    Button {
                        withAnimation(.snappy) { toonStatus.toggle() }
                    } label: {
                        HStack(spacing: 8) {
                            IngevuldStipjes(aantal: n, totaal: st.count)
                            (Text("\(n) van \(st.count)").fontWeight(.semibold) + Text(" klaar"))
                                .font(.subheadline)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: toonStatus ? "chevron.up" : "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.vlak, in: .capsule)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(RijKnopStijl(metVlak: false))
                    .accessibilityLabel("\(n) van \(st.count) klaar")
                    .accessibilityHint("Toont wie er al klaar is")
                } else {
                    Text(ms.allSatisfy { parseScore($0.result) != nil || Tijd.uitgesteld($0) } ? "Deze ronde is gespeeld" : "Alle wedstrijden zijn begonnen")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                if !opSlot {
                    Button {
                        toonUitleg = true
                    } label: {
                        Image(systemName: "info")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 36, height: 36)
                            .background(Color.vlak, in: .circle)
                            .contentShape(.circle)
                    }
                    .buttonStyle(RijKnopStijl(metVlak: false))
                    .accessibilityLabel("Uitleg punten")
                }
            }
            .padding(.top, 4)
            // bij handmatig tussenstanden invullen: kleine hint zonder externe Flashscore-knop
            let alleUitslagen = !ms.isEmpty && ms.allSatisfy { parseScore($0.result) != nil }
            if opSlot && !alleUitslagen && ms.contains(where: { data.magTussenstand($0) }) {
                Text("Tussenstand bekend? Tik op het potloodje bij een wedstrijd.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            }
            if toonStatus && !open.isEmpty {
                FlowRegels {
                    ForEach(data.klaarStatus(ronde), id: \.p) { x in
                        let kleur: Color = x.klaar ? .green : x.n > 0 ? .orange : .gray
                        Text((x.klaar ? "✓ " : "") + data.naam(x.p) + (x.klaar ? "" : " \(x.n)/\(x.totaal)\(x.makersOntbreken ? " · makers" : "")"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(x.klaar || x.n > 0 ? kleur : Color.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(kleur.opacity(0.12), in: .capsule)
                    }
                }
                .padding(.top, 4)
            }
            if opSlot {
                Divider().padding(.vertical, 6)
                PuntenLegenda(live: data.rondeHeeftLive(ronde), wvdd: ms.contains(where: \.isWvdD))
            }
        }
        .sheet(isPresented: $toonUitleg) {
            PuntenUitlegVenster()
                .presentationDetents([.medium, .large])
        }
        // alles ingevuld en opgeslagen: één tikje
        .sensoryFeedback(.success, trigger: netAfgerond)
        .onAppear {
            wasOnvolledig = !echtAfgerond
        }
        .onChange(of: ronde) { _, _ in
            wasOnvolledig = !echtAfgerond
        }
        .onChange(of: echtAfgerond) { _, nu in
            if !nu {
                wasOnvolledig = true
            } else if wasOnvolledig {
                wasOnvolledig = false
                netAfgerond += 1
            }
        }
    }

    /// Pas echt afgerond als alle open wedstrijden én doelpuntenmakers zijn ingevuld én opgeslagen op de server.
    private var echtAfgerond: Bool {
        guard !open.isEmpty, stand.kleur == .green else { return false }
        let conceptenOpen = open.contains { data.heeftConcept(ronde, $0.id) }
        if conceptenOpen || data.wachtOpInternet { return false }
        switch data.opslag {
        case .bezig, .fout, .offline, .half: return false
        default: return true
        }
    }

    static func datums(_ ms: [Wedstrijd]) -> String {
        guard let a = ms.first, let b = ms.last else { return "" }
        return a.date == b.date ? Tijd.datumKort(a.date) : "\(Tijd.datumKort(a.date)) – \(Tijd.datumKort(b.date))"
    }

    /// Aftelling (`deadline`): grijs, oranje binnen een dag, rood binnen drie uur; rustig zodra alles echt is opgeslagen.
    private func aftelling(_ eerste: Double, laatste: Double, opSlot: Bool) -> some View {
        let over = eerste - Tijd.nuMs(data.tik)
        let ingevuld = stand.kleur == .green
        let klaar = echtAfgerond
        let kleur: Color? = klaar ? nil : over < 3 * 3600e3 ? .red : over < 24 * 3600e3 ? .orange : nil
        let tekst = Tijd.nogTekst(over)
        let vakKleur: Color = klaar ? .green : (kleur ?? .gray)
        let vakDekking: Double = klaar ? 0.10 : (kleur == nil ? 0.08 : 0.12)
        let icoonKleur: Color = klaar ? .green : (kleur ?? .primary)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: klaar ? "checkmark.circle.fill" : "timer")
                .font(.title3)
                .foregroundStyle(icoonKleur)
                .symbolEffect(.bounce, value: netAfgerond)
            VStack(alignment: .leading, spacing: 3) {
                Text(tekst.prefix(1).uppercased() + tekst.dropFirst())
                    .font(.headline)
                    .foregroundStyle(kleur ?? .primary)
                Text("\(opSlot ? "Volgende wedstrijd sluit" : "Eerste wedstrijd sluit") \(Self.moment(eerste))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if laatste > eerste {
                    Text("Laatste wedstrijd sluit \(Self.moment(laatste))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if ingevuld {
                    afrondStatus()
                        .padding(.top, 5)
                } else {
                    Button {
                        naarOpen()
                    } label: {
                        Text("\(stand.tekst) ↓")
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background((kleur ?? Color.primary).opacity(0.12), in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(RijKnopStijl(metVlak: false))
                    .foregroundStyle(kleur ?? .primary)
                    .padding(.top, 6)
                    .accessibilityHint("Gaat naar wat er nog ontbreekt")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(vakKleur.opacity(vakDekking),
                    in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
        .animation(.snappy(duration: 0.25), value: klaar)
    }

    @ViewBuilder
    private func afrondStatus() -> some View {
        if echtAfgerond {
            Label("Alles ingevuld en opgeslagen", systemImage: "checkmark")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.green)
        } else if data.wachtOpInternet || data.opslag == .offline {
            Label("Alles ingevuld · bewaard op dit toestel", systemImage: "iphone")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
        } else if data.opslag.isFout {
            Label("Opslaan mislukt · probeer het opnieuw", systemImage: "exclamationmark.triangle")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.red)
        } else {
            Label("Alles ingevuld · opslaan…", systemImage: "clock")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    /// "za 5 dec · 14:30".
    static func moment(_ ms: Double) -> String {
        "\(Tijd.datumKort(Tijd.dag(ms))) · \(Tijd.klok(ms))"
    }

    /// Wat ontbreekt er nog (`fillPill`): open wedstrijden, dan doelpuntenmakers, dan "Alles ingevuld".
    private var stand: (tekst: String, kleur: Color, klaar: Int, totaal: Int) {
        var leegIn = Set<String>(), makers = 0
        for x in data.ontbreekt(ronde) {
            if case .score(let mid, _) = x { leegIn.insert(mid) } else { makers += 1 }
        }
        let leeg = leegIn.count
        let klaar = open.count - leeg
        if leeg > 0 { return (leeg == 1 ? "1 wedstrijd open" : "\(leeg) wedstrijden open", .orange, klaar, open.count) }
        if makers > 0 { return (makers == 1 ? "1 doelpuntenmaker ontbreekt" : "\(makers) doelpuntenmakers ontbreken", .orange, klaar, open.count) }
        return ("Alles ingevuld", .green, klaar, open.count)
    }
}

/// Rijtje stipjes: groen per deelnemer die al heeft ingevuld (`.dots` in de webapp).
struct IngevuldStipjes: View {
    let aantal: Int
    let totaal: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(totaal, 0), id: \.self) { i in
                Circle()
                    .fill(i < aantal ? Color.green : Color.vlak)
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

struct Pilletje: View {
    let tekst: String
    let kleur: Color

    var body: some View {
        Text(tekst)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(kleur)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(kleur.opacity(0.14), in: .capsule)
    }
}

// MARK: - Open wedstrijden (invullen)

private struct OpenKaart: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    let aftrap: Double
    let wedstrijden: [Wedstrijd]
    var veld: FocusState<RondeScherm.Veld?>.Binding
    let wijs: Ontbreekt?
    let volgende: (RondeScherm.Veld) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Bovenkop(tekst: kop)
                Spacer()
                Text(Tijd.nogTekst(aftrap - Tijd.nuMs(data.tik)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 6)
            Kaart {
                ForEach(Array(wedstrijden.enumerated()), id: \.element.id) { i, m in
                    if i > 0 && !m.isWvdD && !wedstrijden[i - 1].isWvdD { Divider().padding(.vertical, 6) }
                    if m.isWvdD {
                        InvulRij(ronde: ronde, wedstrijd: m, veld: veld, wijs: wijs, volgende: volgende)
                            .id(Ontbreekt.schermId(m.id))
                            .padding(12)
                            .background(Color.pouleZacht, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: KaartHoek.binnen, style: .continuous).strokeBorder(Color.poule.opacity(0.6), lineWidth: 1) }
                            .padding(.vertical, 4)
                    } else {
                        InvulRij(ronde: ronde, wedstrijd: m, veld: veld, wijs: nil, volgende: volgende)
                            .id(Ontbreekt.schermId(m.id))
                    }
                }
            }
        }
    }

    private var kop: String {
        guard let m = wedstrijden.first else { return "" }
        if Tijd.geenNieuweDatum(m) { return "Uitgesteld, nog geen nieuwe datum" }
        return "\(Tijd.datumLang(m.date)) · \(m.time.isEmpty ? Tijd.standaardAftrap : m.time)"
    }
}

private struct InvulRij: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    @Environment(\.vensters) private var vensters
    @Environment(\.accessibilityReduceMotion) private var minderBeweging
    /// Breedte van het vinkje naast "x van 8 ingevuld", groeit mee met de tekstgrootte.
    @ScaledMetric(relativeTo: .caption) private var vinkje: CGFloat = 15
    let ronde: Int
    let wedstrijd: Wedstrijd
    var veld: FocusState<RondeScherm.Veld?>.Binding
    let wijs: Ontbreekt?
    let volgende: (RondeScherm.Veld) -> Void

    var body: some View {
        let m = wedstrijd
        let (h, a) = data.vakjes(ronde, m)
        VStack(alignment: .leading, spacing: 10) {
            if m.isWvdD {
                WvddTag().frame(maxWidth: .infinity)
            }
            HStack(alignment: .top, spacing: 8) {
                ploeg(m.home)
                HStack(spacing: 6) {
                    scoreVeld(h, uit: false)
                    Text("–").foregroundStyle(.secondary)
                    scoreVeld(a, uit: true)
                }
                ploeg(m.away)
            }
            if m.isWvdD {
                MakerKeuzes(ronde: ronde, wedstrijd: m, thuisGoals: Int(h), uitGoals: Int(a), wijs: wijs)
            }
            // binnen 2 uur voor de aftrap: de opstelling (`vsBtn`)
            if Tijd.aftrap(m) - Tijd.nuMs(data.tik) < 7_200_000, data.verslag(ronde, m)?.opstelling != nil {
                Button { nav.openVerslag(ronde, m.id) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sportscourt")
                        Text("Opstelling")
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.roundedRectangle(radius: KaartHoek.klein))
                .tint(.primary)
            }
            voet(klaar: opgeslagen(h, a), half: h.isEmpty != a.isEmpty && veld.wrappedValue?.mid != m.id)
        }
    }

    /// Onder de vakjes: hoeveel spelers al hebben ingevuld, met een vinkje zodra jouw uitslag is opgeslagen.
    /// Het vinkje hangt naast de tekst, zodat er niets verschuift. Maar één vakje ingevuld en verder gegaan:
    /// dan staat dat hier, bij de wedstrijd zelf.
    private func voet(klaar: Bool, half: Bool) -> some View {
        ZStack {
            if half {
                Label("Vul ook het andere vakje in", systemImage: "exclamationmark.circle.fill")
                    .fontWeight(.semibold)
                    .foregroundStyle(.orange)
                    .transition(.opacity)
            } else {
                HStack(spacing: 6) {
                    IngevuldStipjes(aantal: aantalIngevuld, totaal: data.spelers.count)
                    Text("\(aantalIngevuld) van \(data.spelers.count) ingevuld")
                        .foregroundStyle(.secondary)
                }
                .overlay(alignment: .trailing) {
                    if klaar {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .frame(width: vinkje)
                            .accessibilityLabel("Opgeslagen")
                            .transition(minderBeweging ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                            // rechts naast de tekst (een uitlijning via alignmentGuide werkt hier niet: dan valt hij eroverheen)
                            .offset(x: vinkje + 5)
                    }
                }
                .transition(.opacity)
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity)
        .animation(.snappy(duration: 0.25), value: klaar)
        .animation(.snappy(duration: 0.25), value: half)
    }

    /// Club met logo; tik voor het clubvenster (`.team.lnk[data-club]`).
    private func ploeg(_ club: String) -> some View {
        Button { vensters.club(club) } label: {
            VStack(spacing: 6) {
                ClubLogo(club: club, maat: 30)
                Text(club)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opent de club")
    }

    private var aantalIngevuld: Int {
        data.spelers.filter { $0 == data.ik ? opgeslagenScore : data.ingevuld(ronde, $0, wedstrijd.id) }.count
    }

    private var opgeslagenScore: Bool {
        parseScore(data.voorspelling(ronde, data.ik)?.scores[wedstrijd.id]) != nil
    }

    private func opgeslagen(_ h: String, _ a: String) -> Bool {
        !h.isEmpty && !a.isEmpty && opgeslagenScore && !data.heeftConcept(ronde, wedstrijd.id)
    }

    private func scoreVeld(_ waarde: String, uit: Bool) -> some View {
        let v = RondeScherm.Veld(mid: wedstrijd.id, uit: uit)
        let ploeg = uit ? wedstrijd.away : wedstrijd.home
        return TextField("", text: Binding(
            get: { waarde },
            set: { nieuw in
                let schoon = String(nieuw.filter(\.isNumber).prefix(2))
                // SwiftUI geeft dezelfde tekst soms nog een keer door (bijvoorbeeld bij het selecteren): dan is er niets
                // veranderd. Zo kun je ook "10" invullen: tik op het vakje met de 1, typ 1 en dan 0.
                if nieuw == waarde { return }
                if uit { data.zetScore(ronde, wedstrijd, uit: schoon) } else { data.zetScore(ronde, wedstrijd, thuis: schoon) }
                if schoon.count == 1, nieuw.count >= waarde.count, veld.wrappedValue == v { volgende(v) }
            }))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .font(.cijfer(.title3, weight: .semibold))
            .frame(width: 46, height: 44)
            .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: KaartHoek.klein, style: .continuous)
                    .strokeBorder(veld.wrappedValue == v ? Color.poule : Color.clear, lineWidth: 2)
            }
            .animation(.snappy(duration: 0.18), value: veld.wrappedValue == v)
            .sensoryFeedback(.selection, trigger: waarde)
            .focused(veld, equals: v)
            .accessibilityLabel("Doelpunten \(ploeg)")
    }
}

/// Eerste doelpuntenmaker per ploeg bij de Wedstrijd van de Dag (`pick` in de webapp): een keuzelijst met de
/// selectie per linie (Keepers, Verdedigers, Middenvelders, Aanvallers), Eigen doelpunt en "Andere speler…".
private struct MakerKeuzes: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    let wedstrijd: Wedstrijd
    let thuisGoals: Int?
    let uitGoals: Int?
    let wijs: Ontbreekt?
    @State private var anders: AndersKeuze?
    @State private var andersNaam = ""

    struct AndersKeuze: Identifiable { let club: String; let thuis: Bool; var id: String { club } }

    var body: some View {
        let k = data.makerKeuze(ronde, wedstrijd)
        VStack(alignment: .leading, spacing: 10) {
            keuze(club: wedstrijd.home, thuis: true, waarde: k.h, goals: thuisGoals)
            keuze(club: wedstrijd.away, thuis: false, waarde: k.a, goals: uitGoals)
        }
        .padding(12)
        .background(Color.pouleZacht, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
        .alert("Andere speler", isPresented: Binding(get: { anders != nil }, set: { if !$0 { anders = nil } }), presenting: anders) { a in
            TextField("Naam van de speler", text: $andersNaam)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
            Button("Annuleren", role: .cancel) { }
            Button("Bewaar") {
                let n = andersNaam.trimmingCharacters(in: .whitespaces)
                if a.thuis { data.zetMaker(ronde, wedstrijd, thuis: n) } else { data.zetMaker(ronde, wedstrijd, uit: n) }
            }
        } message: { a in
            Text("Staat de speler van \(a.club) er niet bij? Typ zijn naam.")
        }
    }

    private func zet(_ thuis: Bool, _ n: String) {
        if thuis { data.zetMaker(ronde, wedstrijd, thuis: n) } else { data.zetMaker(ronde, wedstrijd, uit: n) }
    }

    @ViewBuilder
    private func keuze(club: String, thuis: Bool, waarde: String, goals: Int?) -> some View {
        let groepen = data.selecties[slug(club)] ?? []
        let ed = PouleKern.gedeeld.isEigenDoelpunt(waarde)
        let opgelicht = wijs == .maker(mid: wedstrijd.id, uit: !thuis)
        let mist = waarde.isEmpty && goals != nil
        let rand: Color = opgelicht ? .orange : (mist ? Color.orange.opacity(0.6) : .clear)
        VStack(alignment: .leading, spacing: 5) {
            Text("Eerste doelpuntenmaker \(club)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            if goals == 0 {
                Text("\(club) scoort niet in jouw uitslag")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            } else {
                Menu {
                    Button("— kies speler —") { zet(thuis, "") }
                    ForEach(groepen, id: \.groep) { g in
                        Section(g.groep) {
                            ForEach(g.namen, id: \.self) { n in
                                Button { zet(thuis, n) } label: {
                                    if zelfdeNaam(n, waarde) { Label(n, systemImage: "checkmark") } else { Text(n) }
                                }
                            }
                        }
                    }
                    Section("Eigen doelpunt") {
                        Button { zet(thuis, "Eigen doelpunt") } label: {
                            if ed { Label("Eigen doelpunt", systemImage: "checkmark") } else { Text("Eigen doelpunt") }
                        }
                    }
                    Section("Staat er niet bij?") {
                        Button("Andere speler…") {
                            let inLijst = groepen.contains { $0.namen.contains { zelfdeNaam($0, waarde) } }
                            andersNaam = inLijst || ed ? "" : waarde
                            anders = AndersKeuze(club: club, thuis: thuis)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(waarde.isEmpty ? "— kies speler —" : (ed ? "Eigen doelpunt" : waarde))
                            .foregroundStyle(waarde.isEmpty ? (goals != nil ? Color.orange : Color.secondary) : Color.primary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(opgelicht ? Color.orange.opacity(0.22) : Color.vlak,
                                in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: KaartHoek.klein, style: .continuous)
                            .strokeBorder(rand, lineWidth: opgelicht ? 2.5 : 1.5)
                    }
                    .contentShape(.rect)
                }
                .accessibilityLabel("Eerste doelpuntenmaker \(club)")
                .accessibilityValue(waarde.isEmpty ? "nog niet gekozen" : waarde)
            }
        }
    }
}

// MARK: - Punten van de ronde

private struct RondePunten: View {
    @Environment(PouleData.self) private var data
    let ronde: Int

    var body: some View {
        let ms = data.wedstrijden(ronde)
        let telt = ms.contains { data.metLive(ronde, $0).0.result.isEmpty == false }
        if telt {
            let live = ms.contains { data.metLive(ronde, $0).1 }
            let rij: [(String, Int)] = rangschikking(ms)
            let winnaars = data.rondeWinnaars(ronde)
            Kaart {
                Text("Punten deze ronde")
                    .font(.title3.weight(.bold))
                if live {
                    Text("Inclusief live standen (voorlopig)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(rij.enumerated()), id: \.element.0) { i, x in
                    if i > 0 { Divider() }
                    NavigationLink(value: RondeKeuze(p: x.0, r: ronde)) {
                        let pos = plek(rij, i)
                        HStack(spacing: 10) {
                            Text("\(pos)")
                                .font(.cijfer(.headline))
                                .foregroundStyle(PodiumKleur.voor(pos) ?? Color.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .frame(width: 30, alignment: .leading)
                            Letter(speler: x.0, maat: 24)
                            Text(x.0 == data.ik ? "Jij" : data.naam(x.0))
                                .fontWeight(x.0 == data.ik ? .semibold : .regular)
                            if winnaars.contains(x.0) {
                                Circle().fill(PuntenBol.goud).frame(width: 9, height: 9).accessibilityLabel("rondewinst")
                            }
                            Spacer()
                            Text("\(x.1)")
                                .font(.cijfer(.headline))
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 6)
                        .background(x.0 == data.ik ? Color.pouleZacht : .clear, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                        .contentShape(.rect)
                    }
                    .buttonStyle(RijKnopStijl())
                }
            }
        }
    }

    private func rangschikking(_ ms: [Wedstrijd]) -> [(String, Int)] {
        var rij: [(String, Int)] = []
        for p in data.spelers { rij.append((p, data.rondePunten(ronde, p))) }
        rij.sort { (a: (String, Int), b: (String, Int)) -> Bool in
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.localizedStandardCompare(b.0) == .orderedAscending
        }
        return rij
    }

    private func plek(_ rij: [(String, Int)], _ i: Int) -> Int {
        var p = i
        while p > 0 && rij[p - 1].1 == rij[i].1 { p -= 1 }
        return p + 1
    }
}

// MARK: - Opslaan (functionele laag)

/// Melding onderaan over het opslaan. Invullen slaat vanzelf op, dus normaal staat hier niets: het vinkje bij de
/// wedstrijd zegt genoeg. Alleen bij een fout of zonder internet verschijnt er één glazen melding.
private struct OpslagMeldingBalk: View {
    @Environment(PouleData.self) private var data
    @Environment(\.accessibilityReduceMotion) private var minderBeweging
    @State private var melding: OpslagMelding?

    private struct Stand: Equatable {
        let status: PouleData.OpslagStatus
        let wacht: Bool
    }

    var body: some View {
        GlassEffectContainer {
            if let melding {
                inhoud(melding)
                    .padding(.leading, 14)
                    .padding(.trailing, melding.heeftKnop ? 8 : 16)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22, style: .continuous))
                    .glassEffectTransition(.materialize)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .accessibilityElement(children: .contain)
            }
        }
        .frame(maxWidth: .infinity)
        .onChange(of: Stand(status: data.opslag, wacht: data.wachtOpInternet), initial: true) { _, nu in
            zet(OpslagMelding.volgende(melding, status: nu.status, wachtOpInternet: nu.wacht))
        }
        // "Opgeslagen" na een fout of zonder internet gaat vanzelf weer weg
        .task(id: melding) {
            guard melding == .gelukt else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            zet(nil)
        }
        .sensoryFeedback(trigger: melding) { _, nu in
            switch nu {
            case .fout: .error
            case .gelukt: .success
            default: nil
            }
        }
    }

    @ViewBuilder
    private func inhoud(_ m: OpslagMelding) -> some View {
        HStack(spacing: 10) {
            switch m {
            case .fout(let reden):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                tekst("Opslaan is niet gelukt", uitleg: reden)
                Spacer(minLength: 4)
                Button("Opnieuw") { data.planOpslaan(direct: true) }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .accessibilityLabel("Opnieuw opslaan")
            case .opnieuw:
                ProgressView()
                tekst("Opslaan…")
            case .offline:
                Image(systemName: "wifi.slash").foregroundStyle(.orange)
                tekst("Bewaard op je iPhone", uitleg: "Wordt verstuurd zodra er internet is.")
            case .gelukt:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                tekst("Opgeslagen")
            }
        }
    }

    private func tekst(_ kop: String, uitleg: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(kop).font(.subheadline.weight(.semibold))
            if let uitleg { Text(uitleg).font(.footnote).lineLimit(2) }
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .combine)
    }

    private func zet(_ nieuw: OpslagMelding?) {
        guard nieuw != melding else { return }
        withAnimation(minderBeweging ? .easeInOut(duration: 0.2) : .snappy) { melding = nieuw }
        switch nieuw {
        case .fout: AccessibilityNotification.Announcement("Opslaan is niet gelukt").post()
        case .offline: AccessibilityNotification.Announcement("Bewaard op je iPhone, wordt verstuurd zodra er internet is").post()
        default: break
        }
    }
}

private extension OpslagMelding {
    var heeftKnop: Bool { if case .fout = self { true } else { false } }
}

/// Grote kop "Ronde 9 ⌄" met de datums eronder: tikken opent een menu met alle rondes.
private struct RondeTitel: View {
    let ronde: Int
    let datums: String
    let rondes: [Int]
    let kies: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Menu {
                Picker("Ronde", selection: Binding(get: { ronde }, set: { kies($0) })) {
                    ForEach(rondes.reversed(), id: \.self) { n in Text("Ronde \(n)").tag(n) }
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Ronde \(ronde)")
                        .font(.largeTitle.weight(.bold))
                        .contentTransition(.numericText(value: Double(ronde)))
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.poule)
                }
                .foregroundStyle(.primary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ronde \(ronde), kies een andere ronde")
            if !datums.isEmpty {
                Text(datums).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .animation(.snappy, value: ronde)
    }
}
