import PhotosUI
import SwiftUI

/// De tabbladen van de app: vier hoofdtabbladen (gelijk aan de webapp) plus het losse iOS 26-zoektabblad.
enum AppTab: String, CaseIterable, Hashable {
    case thuis, ronde, stand, competitie, zoeken

    /// De vier hoofdtabbladen in de vaste balk (zonder de losse zoekknop).
    static let hoofdTabbladen: [AppTab] = [.thuis, .ronde, .stand, .competitie]

    var titel: String {
        switch self {
        case .thuis: "Thuis"
        case .ronde: "Ronde"
        case .stand: "Stand"
        case .competitie: "Competitie"
        case .zoeken: "Zoeken"
        }
    }

    var icoon: String {
        switch self {
        case .thuis: "house"
        case .ronde: "soccerball"
        case .stand: "list.number"
        case .competitie: "trophy"
        case .zoeken: "magnifyingglass"
        }
    }

    /// Starttabblad uit de opstartparameter `-pouleTab <naam>` (gebruikt voor de schermafbeeldingen).
    static func vanStart(_ waarde: String?) -> AppTab {
        waarde.flatMap(AppTab.init(rawValue:)) ?? .thuis
    }

    /// Tabblad bij het openen (`startTabNow`): de opstartparameter, anders de keuze in Instellingen
    /// (`profiles/<naam>.startTab`; "last" = het laatst gebruikte tabblad).
    static func bijOpenen() -> AppTab {
        let d = UserDefaults.standard
        if let t = d.string(forKey: "pouleTab"), let tab = AppTab(rawValue: t) { return tab }
        let keuze = d.string(forKey: "pouleStartTab") ?? "thuis"
        if keuze == "last" {
            let laatst = vanStart(d.string(forKey: "pouleLaatsteTab"))
            return laatst == .zoeken ? .thuis : laatst
        }
        let tab = vanStart(keuze)
        return tab == .zoeken ? .thuis : tab
    }
}

/// Welk tabblad open is, en verzoeken van het ene scherm aan het andere ("open ronde 9").
@MainActor
@Observable
final class Navigatie {
    var tab: AppTab
    /// Ronde die het tabblad Ronde moet laten zien (wordt daar opgepakt en weer leeggemaakt).
    var rondeVerzoek: RondeVerzoek?

    enum RondeVerzoek: Equatable {
        case ronde(Int)
        /// de ronde waar het tabblad normaal op opent (een zelf gekozen ronde loslaten)
        case standaard
    }

    /// Geopende pagina's per tabblad. Een link naar een tabblad maakt die leeg, zodat je ook echt op dat scherm uitkomt.
    var paden: [AppTab: NavigationPath] = [:]

    /// Aantal vensters dat nu open is (`TeltAlsVenster`), en een teller waarmee alle vensters zichzelf sluiten.
    @ObservationIgnored var openVensters = 0
    private(set) var sluitTeller = 0

    /// Open venster van een deelnemer (tik op een naam).
    var deelnemer: DeelnemerKeuze?

    init(tab: AppTab) {
        self.tab = tab
        if let p = UserDefaults.standard.string(forKey: "pouleDeelnemer"), !p.isEmpty { deelnemer = DeelnemerKeuze(id: p) }
        // `-pouleVerslag 08-1`: ronde uit het begin van het wedstrijdnummer
        if let mid = UserDefaults.standard.string(forKey: "pouleVerslag"), let r = Int(mid.prefix(2)) { verslag = VerslagKeuze(r: r, mid: mid) }
        if let c = UserDefaults.standard.string(forKey: "pouleClub"), !c.isEmpty { club = DeelnemerKeuze(id: c) }
        // `-pouleSpeler auto`: spelersvenster van de topscorer (schermafbeeldingen)
        if UserDefaults.standard.string(forKey: "pouleSpeler") == "auto" { speler = SpelerKeuze(club: "", naam: "auto") }
        // `-pouleSeizoen half|eind`: seizoensoverzicht van de eerste speler (schermafbeeldingen, proefmodus)
        if let w = UserDefaults.standard.string(forKey: "pouleSeizoen"), !w.isEmpty {
            seizoen = SeizoenKeuze(p: Proef.spelers[0], soort: w, tot: UserDefaults.standard.integer(forKey: "pouleSeizoenTot"))
        }
        // `-pouleVergelijk 8`: vergelijk-venster van ronde 8 (schermafbeeldingen)
        let vr = UserDefaults.standard.integer(forKey: "pouleVergelijk")
        if vr > 0 { vergelijk = VergelijkKeuze(r: vr, a: Proef.spelers[0], b: nil) }
        // `-pouleTerugblik 8`: terugblik van ronde 8 (schermafbeeldingen)
        let tb = UserDefaults.standard.integer(forKey: "pouleTerugblik")
        if tb > 0 { tekst = ThuisScherm.TekstKeuze(id: PouleData.terugblikId(tb), r: tb, soort: "Terugblik") }
    }

    func openDeelnemer(_ p: String) { deelnemer = DeelnemerKeuze(id: p) }

    /// Welke vensters open zijn, als tekst (laatste stappen van de crashmelder).
    var spoor: String {
        [deelnemer.map { "deelnemer \($0.id)" }, verslag.map { "verslag r\($0.r) \($0.mid)" }, club.map { "club \($0.id)" },
         speler.map { "voetballer \($0.naam)" }, vergelijk.map { "vergelijk r\($0.r) \($0.a) – \($0.b ?? "?")" },
         prijzen.map { "prijzen \($0.id)" }, seizoen.map { "seizoen \($0.p)" }, tekst.map { "tekst \($0.id)" }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// Open wedstrijdverslag.
    var verslag: VerslagKeuze?

    func openVerslag(_ r: Int, _ mid: String) { verslag = VerslagKeuze(r: r, mid: mid) }

    /// Open clubvenster.
    var club: DeelnemerKeuze?

    func openClub(_ c: String) { club = DeelnemerKeuze(id: c) }

    /// Open spelersvenster (voetballer).
    var speler: SpelerKeuze?

    /// Seizoensprijzen openen (vanuit een melding); id = "half" of "eind".
    var prijzen: DeelnemerKeuze?

    /// Twee spelers vergelijken (head-to-head).
    var vergelijk: VergelijkKeuze?

    func openVergelijk(_ r: Int, _ a: String, _ b: String? = nil) { vergelijk = VergelijkKeuze(r: r, a: a, b: b) }

    /// Vanuit het venster van een deelnemer: dat venster sluiten en daarna het vergelijk-venster openen.
    func vergelijkVanuitDeelnemer(_ r: Int, _ ik: String, _ p: String) {
        guard deelnemer != nil else { vergelijk = VergelijkKeuze(r: r, a: ik, b: p); return }
        deelnemer = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            vergelijk = VergelijkKeuze(r: r, a: ik, b: p)
        }
    }

    /// "Jouw seizoen" (schermvullend).
    var seizoen: SeizoenKeuze?

    /// Vanuit het venster van een deelnemer: dat venster sluiten en daarna het seizoensoverzicht openen.
    func seizoenVanuitDeelnemer(_ k: SeizoenKeuze) {
        guard deelnemer != nil else { seizoen = k; return }
        deelnemer = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            seizoen = k
        }
    }

    /// Open terugblik of voorbeschouwing (vanuit een melding).
    var tekst: ThuisScherm.TekstKeuze?

    /// Wat een aangetikte melding of link vraagt: tabblad (of ronde) en eventueel de terugblik of voorbeschouwing.
    func voerUit(_ v: LinkVerzoek) {
        if let r = v.ronde {
            openRonde(r)
        } else {
            if v.tab == .ronde { rondeVerzoek = .standaard }
            openTab(v.tab)
        }
        if let r = v.terugblik {
            tekst = ThuisScherm.TekstKeuze(id: PouleData.terugblikId(r), r: r, soort: "Terugblik")
        } else if let r = v.voorbeschouwing {
            tekst = ThuisScherm.TekstKeuze(id: PouleData.voorbeschouwingId(r), r: r, soort: "Voorbeschouwing")
        }
        if let k = v.prijzen { prijzen = DeelnemerKeuze(id: k) }
    }

    /// Een melding, widget of weblink: eerst alle open vensters dicht (anders ligt er nog een venster overheen, of
    /// weigert iOS het nieuwe venster), daarna pas uitvoeren.
    func voerUitNaSluiten(_ v: LinkVerzoek) async {
        if openVensters > 0 {
            sluitTeller += 1
            var beurten = 0
            while openVensters > 0 && beurten < 40 {
                try? await Task.sleep(for: .milliseconds(50))
                beurten += 1
            }
        }
        voerUit(v)
    }

    func openRonde(_ r: Int) {
        rondeVerzoek = .ronde(r)
        openTab(.ronde)
    }

    /// Naar het beginscherm van een tabblad, ook als daar nog een pagina open stond.
    func openTab(_ t: AppTab) {
        paden[t] = NavigationPath()
        tab = t
    }

    /// De pagina's van een tabblad, voor de navigatiestapel.
    func pad(_ t: AppTab) -> Binding<NavigationPath> {
        Binding(get: { self.paden[t] ?? NavigationPath() }, set: { self.paden[t] = $0 })
    }
}

struct DeelnemerKeuze: Identifiable, Hashable {
    let id: String
}

struct VerslagKeuze: Identifiable, Hashable {
    let r: Int
    let mid: String
    var id: String { "\(r)|\(mid)" }
}

/// App-schil. Functionele laag: de systeem-tabbalk en de bovenbalken (vanzelf Liquid Glass).
/// Inhoudslaag: de schermen zelf, zonder glas.
struct AppShell: View {
    let naam: String
    @State private var nav: Navigatie
    @State private var toonInstellingen = UserDefaults.standard.bool(forKey: "pouleInstellingen")
    @State private var zoekTekst = ""
    @Environment(PouleData.self) private var data
    private let meldingen = Meldingen.shared

    init(naam: String, start: AppTab) {
        self.naam = naam
        _nav = State(initialValue: Navigatie(tab: start))
    }

    var body: some View {
        @Bindable var nav = nav
        TabView(selection: $nav.tab) {
            Tab(AppTab.thuis.titel, systemImage: AppTab.thuis.icoon, value: AppTab.thuis) {
                tabInhoud(.thuis) { ThuisScherm(naam: naam) }
            }
            Tab(AppTab.ronde.titel, systemImage: AppTab.ronde.icoon, value: AppTab.ronde) {
                tabInhoud(.ronde) { RondeScherm() }
            }
            .badge(data.openTeVullenAantal())
            Tab(AppTab.stand.titel, systemImage: AppTab.stand.icoon, value: AppTab.stand) {
                tabInhoud(.stand) { StandScherm() }
            }
            Tab(AppTab.competitie.titel, systemImage: AppTab.competitie.icoon, value: AppTab.competitie) {
                tabInhoud(.competitie) { CompetitieScherm() }
            }
            Tab(AppTab.zoeken.titel, systemImage: AppTab.zoeken.icoon, value: AppTab.zoeken, role: .search) {
                tabInhoud(.zoeken) { ZoekScherm(zoek: $zoekTekst) }
                    .searchable(text: $zoekTekst, prompt: "Club, speler of deelnemer")
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .modifier(LiveBalkModifier(data: data, nav: nav))
        .onChange(of: nav.tab) { _, t in
            if t != .zoeken {
                UserDefaults.standard.set(t.rawValue, forKey: "pouleLaatsteTab")
            }
            Foutmelder.shared.stap("tabblad \(t.rawValue)")
        }
        // laatste stappen voor de crashmelder: welk venster er open ging
        .onChange(of: nav.spoor) { _, s in if !s.isEmpty { Foutmelder.shared.stap("venster " + s) } }
        .onChange(of: toonInstellingen) { _, aan in if aan { Foutmelder.shared.stap("instellingen") } }
        .sheet(isPresented: $toonInstellingen) {
            InstellingenScherm(naam: naam)
                .teltAlsVenster()
        }
        .sheet(item: $nav.deelnemer) { k in
            LosVenster { DeelnemerVenster(p: k.id) }
        }
        .sheet(item: $nav.verslag) { k in
            VerslagVenster(r: k.r, mid: k.mid)
        }
        .sheet(item: $nav.club) { k in
            LosVenster { ClubVenster(club: k.id) }
        }
        .sheet(item: $nav.speler) { k in
            LosVenster {
                if k.naam == "auto", let t = data.topscorers.first {
                    SpelerVenster(club: t.club, naam: t.naam)
                } else {
                    SpelerVenster(club: k.club, naam: k.naam)
                }
            }
        }
        .sheet(item: $nav.vergelijk) { k in
            VergelijkVenster(keuze: k)
        }
        .sheet(item: $nav.prijzen) { k in
            PrijzenVensterLaden(soort: k.id)
        }
        .fullScreenCover(item: $nav.seizoen) { k in
            SeizoenVerhaal(keuze: k)
                .teltAlsVenster()
        }
        .sheet(item: $nav.tekst) { k in
            TekstScherm(keuze: k)
                .task { data.volgSeizoen(k.id) }
        }
        .onChange(of: meldingen.verzoek, initial: true) { _, v in
            guard let v else { return }
            meldingen.verzoek = nil
            Task { await nav.voerUitNaSluiten(v) }
        }
        // buitenom de vensters, zodat ook de vensters bij de navigatie kunnen
        .environment(nav)
    }
}

extension AppShell {
    @ViewBuilder
    private func tabInhoud<Inhoud: View>(_ tab: AppTab, @ViewBuilder _ inhoud: () -> Inhoud) -> some View {
        PouleStapel(pad: nav.pad(tab)) {
            inhoud()
                .bovenbalkKlaptIn()
                .toolbar {
                    ToolbarItem(placement: .vastRechtsboven) {
                        Button {
                            toonInstellingen = true
                        } label: {
                            EigenKnop(speler: data.ik)
                        }
                        .accessibilityLabel("Instellingen")
                    }
                }
        }
    }
}

/// Zwevende live-balk boven de tabbalk tijdens live wedstrijden (iOS 26.1+).
private struct LiveBalkModifier: ViewModifier {
    let data: PouleData
    let nav: Navigatie

    @ViewBuilder
    func body(content: Content) -> some View {
        let info = data.liveBalkInfo()
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: info != nil) {
                if let info {
                    LiveOnderBalk(info: info) { nav.openRonde(info.ronde) }
                }
            }
        } else {
            content
        }
    }
}

/// Inhoud van de zwevende live-balk: past zich aan `.inline` en `.expanded` aan.
/// De balk zelf is al Liquid Glass, dus de knop gebruikt `.buttonStyle(.plain)` (geen glas op glas).
private struct LiveOnderBalk: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var plaats
    let info: PouleData.LiveBalkInfo
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                LiveStipje(maat: 8)
                if plaats == .inline {
                    Text(info.kort)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            Text(info.kop)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("·")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(info.punten)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.poule)
                                .fixedSize()
                        }
                        // op glas altijd .primary: grijs is bij "heel doorzichtig" glas slecht leesbaar (iOS 27)
                        Text(info.sub)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Live: \(info.kop), \(info.punten), \(info.sub)")
        .accessibilityHint("Opent ronde \(info.ronde)")
    }
}

/// Knop naar Instellingen: strakke profielfoto of gekleurde letter (App Store-stijl).
private struct EigenKnop: View {
    let speler: String

    var body: some View {
        Letter(speler: speler, maat: 32)
    }
}

/// Effen kaart in de inhoudslaag (bewust geen glas).
struct Kaart<Inhoud: View>: View {
    @ViewBuilder var inhoud: Inhoud

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            inhoud
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .kaartStijl()
    }
}

struct InstellingenScherm: View {
    let naam: String
    @Environment(\.dismiss) private var sluit
    @Environment(Sessie.self) private var sessie
    @Environment(PouleData.self) private var data
    @State private var vraagUitloggen = false
    @State private var toonVerwijderen = false
    /// `-pouleBeheer 8` opent Beheer → Uitslagen van die ronde (schermafbeeldingen).
    /// `-pouleBeheerPlek inzicht|gemeld|fouten|claude|voorspellingen` opent dat onderdeel.
    @State private var pad: [BeheerPlek] = {
        let d = UserDefaults.standard
        if d.integer(forKey: "pouleBeheer") > 0 { return [.uitslagen(d.integer(forKey: "pouleBeheer"))] }
        switch d.string(forKey: "pouleBeheerPlek") {
        case "inzicht", "gemeld": return [.inzicht]
        case "fouten": return [.inzicht, .fouten]
        case "claude": return [.claude]
        case "vraag": return [.vraag]
        case "voorspellingen": return [.voorspellingen(0)]   // 0 = standaardronde (hier is `data` nog niet beschikbaar)
        case "extra": return [.extra]
        case "selecties": return [.selecties]
        case "spelers": return [.spelers]
        default: return []
        }
    }()

    /// Opent het venster direct op een onderdeel (schermafbeeldingen), dan meteen helemaal open.
    @State private var hoogte: PresentationDetent = {
        let d = UserDefaults.standard
        return d.integer(forKey: "pouleBeheer") > 0 || d.string(forKey: "pouleBeheerPlek") != nil ? .large : .medium
    }()

    var body: some View {
        NavigationStack(path: $pad) {
            List {
                if data.isBeheerder {
                    Section {
                        NavigationLink(value: BeheerPlek.uitslagen(data.beheerStandaardRonde())) {
                            Label("Uitslagen en programma", systemImage: "list.bullet.clipboard")
                        }
                        NavigationLink(value: BeheerPlek.voorspellingen(data.beheerStandaardRonde())) {
                            Label("Voorspellingen invullen voor iemand", systemImage: "pencil.and.list.clipboard")
                        }
                        NavigationLink(value: BeheerPlek.extra) {
                            Label("Extra voorspellingen en eindstand", systemImage: "trophy")
                        }
                        NavigationLink(value: BeheerPlek.selecties) {
                            Label("Selecties", systemImage: "person.3")
                        }
                        NavigationLink(value: BeheerPlek.topscorers) {
                            Label("Topscorers", systemImage: "soccerball")
                        }
                        NavigationLink(value: BeheerPlek.spelers) {
                            Label("Spelers en accounts", systemImage: "person.crop.circle.badge.checkmark")
                        }
                        NavigationLink(value: BeheerPlek.meldingen) {
                            Label("Herinnering of testmelding sturen", systemImage: "bell.badge")
                        }
                        NavigationLink(value: BeheerPlek.inzicht) {
                            Label("Inzicht", systemImage: "chart.bar.xaxis")
                        }
                        NavigationLink(value: BeheerPlek.claude) {
                            Label("Claude en de teksten", systemImage: "text.quote")
                        }
                        NavigationLink(value: BeheerPlek.vraag) {
                            Label("Vraag het de poule", systemImage: "bubble.left.and.text.bubble.right")
                        }
                        Toggle("Live standen zelf invullen", isOn: Binding(
                            get: { data.handmatigLive },
                            set: { aan in Task { try? await data.zetHandmatigLive(aan) } }))
                    } header: {
                        Text("Beheer")
                    } footer: {
                        Text("Alleen jij ziet dit, omdat je beheerder bent. Live standen komen normaal vanzelf van Flashscore; staat de schakelaar aan, dan vullen de deelnemers de tussenstand zelf in.")
                    }
                }
                Section("Account") {
                    LabeledContent("Deelnemer", value: naam)
                    if !sessie.email.isEmpty {
                        LabeledContent("E-mailadres", value: sessie.email)
                    }
                    if Proef.viaKnop {
                        // Probeer de app: geen echt account, dus geen vraag; terug naar het inlogscherm
                        Button("Voorbeeld stoppen", role: .destructive) { sluit(); sessie.stopProef() }
                    } else {
                        Button("Uitloggen", role: .destructive) { vraagUitloggen = true }
                            .confirmationDialog("Wil je uitloggen?", isPresented: $vraagUitloggen, titleVisibility: .visible) {
                                Button("Uitloggen", role: .destructive) {
                                    sluit()
                                    Task {
                                        await Meldingen.shared.afmelden()
                                        Buitenkant.shared.afmelden()
                                        sessie.uitloggen()
                                    }
                                }
                            }
                    }
                    Button("Account verwijderen", role: .destructive) { toonVerwijderen = true }
                }
                FotoSectie()
                ProfielSectie()
                MeldingenSectie()
                PrivacySectie()
                Section("Over de app") {
                    LabeledContent("Versie", value: Bundle.main.versieTekst)
                }
            }
            .navigationDestination(for: BeheerPlek.self) { plek in
                switch plek {
                case .uitslagen(let r): BeheerUitslagen(ronde: r)
                case .meldingen: BeheerMeldingen()
                case .inzicht: BeheerInzicht()
                case .claude: BeheerClaude()
                case .vraag: BeheerVraag()
                case .voorspellingen(let r): BeheerVoorspellingen(ronde: r)
                case .extra: BeheerExtra()
                case .selecties: BeheerSelecties()
                case .spelers: BeheerSpelers()
                case .topscorers: BeheerTopscorers()
                case .fouten: FoutenLijstScherm()
                }
            }
            .navigationTitle("Instellingen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { sluit() }
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $hoogte)
        .sheet(isPresented: $toonVerwijderen) {
            AccountVerwijderen(hulpUrl: data.hulpUrl, metSchakelaar: true)
        }
    }
}

extension Bundle {
    var versieTekst: String {
        let versie = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(versie) (\(build))"
    }
}

/// Bijnaam, lievelingsclub en het tabblad bij het openen (`profiles/<naam>`, zoals Instellingen in de webapp).
private struct ProfielSectie: View {
    @Environment(PouleData.self) private var data
    @State private var bijnaam = ""
    @State private var geladen = false
    @State private var melding: String?

    private let starts: [(String, String)] = [("thuis", "Thuis"), ("last", "Laatst gebruikte tabblad"),
                                              ("ronde", "Ronde"), ("stand", "Stand"), ("competitie", "Competitie")]

    var body: some View {
        Section {
            HStack {
                TextField("Bijnaam", text: $bijnaam)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(bewaarBijnaam)
                    .onChange(of: bijnaam) { _, n in if n.count > 20 { bijnaam = String(n.prefix(20)) } }
                if bijnaam != huidigeBijnaam {
                    Button("Bewaar", action: bewaarBijnaam)
                        .buttonStyle(.borderless)
                }
            }
            Picker("Lievelingsclub", selection: favBinding) {
                Text("Geen").tag("")
                ForEach(data.clubs, id: \.self) { Text($0).tag($0) }
            }
            Picker("Openen op", selection: startBinding) {
                ForEach(Array(starts.enumerated()), id: \.offset) { _, s in Text(s.1).tag(s.0) }
            }
            Picker("Thema", selection: themaBinding) {
                ForEach(Array(Weergave.themas.enumerated()), id: \.offset) { _, t in Text(t.1).tag(t.0) }
            }
            Picker("Accentkleur", selection: accentBinding) {
                ForEach(Weergave.accenten, id: \.id) { a in
                    Label {
                        Text(a.naam)
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(Weergave.kleur(a.id))
                    }
                    .tag(a.id)
                }
            }
            .pickerStyle(.navigationLink)
            if !ProcessInfo.processInfo.arguments.contains("-pouleProef"),
               UIApplication.shared.supportsAlternateIcons,
               !Weergave.shared.icoonKomtOvereen {
                Button {
                    Weergave.shared.pasAppIcoonAan()
                } label: {
                    Label("App-icoon ook op \(Weergave.shared.accentNaam.lowercased()) zetten", systemImage: "app.dashed")
                }
            }
        } header: {
            Text("Profiel")
        } footer: {
            Text(melding ?? "Je bijnaam (hooguit 20 tekens) zien de anderen in de stand en bij de voorspellingen. De rand van het app-icoon kleurt mee met je accentkleur.")
        }
        .onAppear {
            if !geladen { bijnaam = huidigeBijnaam; geladen = true }
            Weergave.shared.verversAppIcoon()
        }
    }

    private var huidigeBijnaam: String { data.mijnProfiel["nick"] as? String ?? "" }

    private var favBinding: Binding<String> {
        Binding(get: { data.mijnProfiel["fav"] as? String ?? "" },
                set: { bewaar(["fav": $0]) })
    }

    private var startBinding: Binding<String> {
        Binding(get: { data.mijnProfiel["startTab"] as? String ?? (UserDefaults.standard.string(forKey: "pouleStartTab") ?? "thuis") },
                set: { bewaar(["startTab": $0]) })
    }

    private var themaBinding: Binding<String> {
        Binding(get: { Weergave.shared.thema }, set: { t in
            Weergave.shared.zet(thema: t)
            bewaar(["theme": t])
        })
    }

    private var accentBinding: Binding<String> {
        Binding(get: { Weergave.shared.accent }, set: { a in
            Weergave.shared.zet(accent: a)
            Weergave.shared.pasAppIcoonAan(voor: a)
            bewaar(["accent": a])
        })
    }

    private func bewaarBijnaam() {
        let n = bijnaam.trimmingCharacters(in: .whitespaces)
        bijnaam = n
        bewaar(["nick": n])
    }

    private func bewaar(_ velden: [String: String]) {
        melding = nil
        Task {
            do {
                try await data.slaProfielOp(velden)
                melding = "Opgeslagen."
            } catch InhoudFout.scheldwoord {
                melding = "Dit woord mag niet."
            } catch {
                melding = "Opslaan lukte niet. Controleer je verbinding en probeer het opnieuw."
            }
        }
    }
}

/// Eigen profielfoto kiezen of weghalen (`pickFoto` in de webapp).
private struct FotoSectie: View {
    @Environment(PouleData.self) private var data
    @State private var keuze: PhotosPickerItem?
    @State private var bezig = false
    @State private var melding: String?

    var body: some View {
        let heeft = data.fotos[data.ik] != nil
        Section {
            HStack(spacing: 14) {
                Letter(speler: data.ik, maat: 56)
                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(selection: $keuze, matching: .images) {
                        Text(heeft ? "Andere foto kiezen" : "Foto kiezen")
                    }
                    .disabled(bezig)
                    if heeft {
                        Button("Foto weghalen", role: .destructive) { weghalen() }
                            .disabled(bezig)
                    }
                }
                .buttonStyle(.borderless)
                Spacer(minLength: 0)
                if bezig { ProgressView() }
            }
        } header: {
            Text("Profielfoto")
        } footer: {
            Text(melding ?? "De anderen zien je foto in de stand. De foto wordt vierkant uitgesneden.")
        }
        .onChange(of: keuze) { _, item in
            guard let item else { return }
            kies(item)
        }
    }

    private func kies(_ item: PhotosPickerItem) {
        bezig = true
        melding = nil
        Task {
            defer { bezig = false; keuze = nil }
            do {
                guard let d = try await item.loadTransferable(type: Data.self), let img = UIImage(data: d) else {
                    throw PouleData.FotoFout.lukteNiet
                }
                try await data.zetFoto(img)
                melding = "Opgeslagen."
            } catch {
                melding = "Deze foto lukte niet. Kies een andere foto."
            }
        }
    }

    private func weghalen() {
        bezig = true
        melding = nil
        Task {
            defer { bezig = false }
            do {
                try await data.verwijderFoto()
                melding = "Foto weggehaald."
            } catch {
                melding = "Weghalen lukte niet. Probeer het opnieuw."
            }
        }
    }
}
