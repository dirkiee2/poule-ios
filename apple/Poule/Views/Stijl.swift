import SwiftUI
import UIKit
@preconcurrency import FirebaseCore

// Vormgeving van de inhoudslaag in Apple-stijl: gegroepeerde systeemachtergrond met effen kaarten
// (ronde hoeken zonder rand of schaduw). Glas blijft voor wat erboven zweeft (balken, tabbalk, zwevende knoppen).

/// Vaste, concentrische hoekmaten voor kaarten en binnenvakken.
enum KaartHoek {
    static let buiten: CGFloat = 26
    static let binnen: CGFloat = 14
    static let klein: CGFloat = 10
}

extension Color {
    /// Kaart: zoals een groep in Instellingen (systeemkleur, licht en donker vanzelf goed).
    static let kaart = Color(UIColor.secondarySystemGroupedBackground)
    /// Dunne scheidingslijn.
    static let lijn = Color(UIColor.separator)
    /// Rustig vlak binnen een kaart, voor rijen, vakjes en chips.
    static let vlak = Color(UIColor.tertiarySystemFill)
    /// Zachte accentkleur (`--accent-soft`): achtergrond van je eigen rij.
    @MainActor static var pouleZacht: Color { Color.poule.opacity(0.11) }

    /// hsl → kleur (CSS-notatie, tint in graden, verzadiging en licht 0–1).
    static func hsl(_ h: Double, _ s: Double, _ l: Double, _ a: Double = 1) -> Color {
        let hh = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
        let a2 = s * min(l, 1 - l)
        let g: (Double) -> Double = { n in
            let k = (n + hh * 12).truncatingRemainder(dividingBy: 12)
            return l - a2 * max(-1, min(k - 3, 9 - k, 1))
        }
        return Color(red: g(0), green: g(8), blue: g(4), opacity: a)
    }
}

/// Acht duidelijk onderscheidbare kleuren voor deelnemers (grafieken en avatars zonder foto), veilig voor licht en donker.
enum SpelerKleuren {
    private nonisolated static let paren: [(UInt32, UInt32)] = [
        (0x0A66E0, 0x5AA9FF), // blauw
        (0xD95B00, 0xFF944D), // oranje
        (0x12804A, 0x3DD68C), // groen
        (0x7B3FE4, 0xB38BFF), // paars
        (0xD62E7C, 0xFF70B0), // roze
        (0x0A7E8C, 0x3BD6DE), // turquoise
        (0xB87A00, 0xF5C242), // amber/goud
        (0xC92A2A, 0xFF6B6B), // rood
    ]

    private nonisolated static func ui(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }

    nonisolated static let palet: [Color] = paren.map { l, d in
        Color(UIColor.lichtDonker(ui(l), ui(d)))
    }
}

/// Vaste kleur per deelnemer (`pcol`), in licht en donker goed te zien en duidelijk uit elkaar te houden.
nonisolated func spelerKleur(_ p: String, _ spelers: [String]) -> Color {
    let i = spelers.firstIndex(of: p) ?? 0
    return SpelerKleuren.palet[i % SpelerKleuren.palet.count]
}

/// Subtiele podiumkleuren voor plek 1, 2 en 3 (veilig voor licht en donker).
enum PodiumKleur {
    private nonisolated static func ui(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }

    nonisolated static let goud = Color(UIColor.lichtDonker(ui(0xB88200), ui(0xF5C542)))
    nonisolated static let zilver = Color(UIColor.lichtDonker(ui(0x6E7681), ui(0xAEBAC7)))
    nonisolated static let brons = Color(UIColor.lichtDonker(ui(0x9C5A25), ui(0xD98B4C)))

    nonisolated static func voor(_ plek: Int) -> Color? {
        switch plek {
        case 1: goud
        case 2: zilver
        case 3: brons
        default: nil
        }
    }
}

extension Font {
    /// Afgerond systeemlettertype voor grote standen, scores en punten (zoals Apple Sports), met vaste cijferbreedte.
    static func cijfer(_ stijl: TextStyle, weight: Weight = .bold) -> Font {
        .system(stijl, design: .rounded, weight: weight).monospacedDigit()
    }
}

/// Uniforme speler-chip voor grafieken en overzichten: pilvorm in zowel aan- als uitstand.
struct SpelerChip: View {
    let naam: String
    let kleur: Color?
    let aan: Bool
    let actie: () -> Void

    var body: some View {
        Button(action: actie) {
            HStack(spacing: 6) {
                if let kleur {
                    Circle()
                        .fill(kleur)
                        .frame(width: 8, height: 8)
                        .opacity(aan ? 1 : 0.55)
                }
                Text(naam)
                    .font(.subheadline.weight(aan ? .semibold : .medium))
                    .foregroundStyle(aan ? Color.primary : Color.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(achtergrond, in: .capsule)
            .overlay {
                if aan {
                    Capsule().strokeBorder((kleur ?? Color.poule).opacity(0.45), lineWidth: 1)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(RijKnopStijl(metVlak: false))
        .accessibilityAddTraits(aan ? .isSelected : [])
    }

    @MainActor
    private var achtergrond: Color {
        if !aan { return Color.vlak }
        return (kleur ?? Color.poule).opacity(0.16)
    }
}

/// Rustige laad-contouren in plaats van een kale spinner tijdens het eerste laden.
struct LaadSkelet: View {
    var kaarten = 3

    var body: some View {
        VStack(spacing: 14) {
            ForEach(0..<kaarten, id: \.self) { i in
                Kaart {
                    Text("Tweede Divisie Poule")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(i == 0 ? "Laden van de nieuwste ronde" : "Stand en uitslagen worden opgehaald")
                        .font(.title3.weight(.bold))
                    Text("Een momentje, de nieuwste gegevens komen eraan.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gegevens laden")
    }
}

/// Achtergrond van elk scherm: de gegroepeerde systeemachtergrond (zoals Instellingen en Fitness).
struct PouleAchtergrond: View {
    var body: some View {
        Color(UIColor.systemGroupedBackground)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

extension View {
    /// Achtergrond van een scherm of venster zoals in de webapp.
    func pouleAchtergrond() -> some View {
        background { PouleAchtergrond() }
    }

    /// Kaartvorm zoals een groep in een iOS-lijst: effen, ronde hoeken, geen rand of schaduw. Inhoudslaag, dus geen glas.
    func kaartStijl(hoek: CGFloat = KaartHoek.buiten) -> some View {
        background(Color.kaart, in: .rect(cornerRadius: hoek, style: .continuous))
    }
}

/// Subtiele druk-feedback voor klikbare rijen of vakken binnen een kaart (zoals in een Apple-lijst).
/// Gebruik `metVlak: false` als de knop zelf al een achtergrondvlak heeft.
struct RijKnopStijl: ButtonStyle {
    var metVlak = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                metVlak && configuration.isPressed ? Color.vlak.opacity(0.75) : .clear,
                in: .rect(cornerRadius: KaartHoek.klein, style: .continuous)
            )
            .opacity(!metVlak && configuration.isPressed ? 0.72 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Titel in de balk die pas verschijnt als de grote kop van de pagina weggescrold is (zoals in de App Store),
/// zodat de naam niet twee keer bovenaan staat.
private struct ScrollTitel: ViewModifier {
    let titel: String
    @State private var toon = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { g in
                g.contentOffset.y + g.contentInsets.top > 70
            } action: { _, nieuw in
                withAnimation(.easeInOut(duration: 0.2)) { toon = nieuw }
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(titel).font(.headline).lineLimit(1).opacity(toon ? 1 : 0)
                }
            }
    }
}

extension View {
    /// Paginatitel die pas in de balk komt na het wegscrollen van de grote kop.
    func scrollTitel(_ titel: String) -> some View { modifier(ScrollTitel(titel: titel)) }
}

/// Vakjes voor een uitslag: tik je op een vakje waar al een cijfer staat, dan wordt dat geselecteerd, zodat het
/// nieuwe cijfer het oude vervangt (van 1 naar 2, niet 12). Eén keer op het scherm zetten is genoeg voor alle vakjes.
private struct CijferVervangt: ViewModifier {
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { bericht in
            guard let vak = bericht.object as? UITextField, vak.keyboardType == .numberPad else { return }
            // net na het aantikken zet iOS de cursor zelf nog neer; daarom één slag later selecteren
            Task { @MainActor in
                guard vak.isFirstResponder, vak.hasText else { return }
                vak.selectedTextRange = vak.textRange(from: vak.beginningOfDocument, to: vak.endOfDocument)
            }
        }
    }
}

extension View {
    func cijferVervangt() -> some View { modifier(CijferVervangt()) }
}

/// Pulserend rood stipje voor live wedstrijden; blijft stil bij "Minder beweging".
struct LiveStipje: View {
    var maat: CGFloat = 7
    @Environment(\.accessibilityReduceMotion) private var minderBeweging
    @State private var puls = false

    private var dekking: Double { (!minderBeweging && puls) ? 0.35 : 1 }

    var body: some View {
        Circle()
            .fill(Color.red)
            .frame(width: maat, height: maat)
            .opacity(dekking)
            .animation(minderBeweging ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: puls)
            .onAppear { puls = !minderBeweging }
            .onDisappear { puls = false }
            .onChange(of: minderBeweging) { _, uit in puls = !uit }
            .accessibilityHidden(true)
    }
}

/// "● LIVE" in rood, zoals in de webapp.
struct LiveLabel: View {
    var body: some View {
        HStack(spacing: 5) {
            LiveStipje()
            Text("LIVE").font(.caption.weight(.bold)).tracking(0.6)
        }
        .foregroundStyle(.red)
        .accessibilityLabel("Live")
    }
}

/// Zacht getint label "Wedstrijd van de Dag" (bewust geen felle gevulde knop, zodat het nooit op een hoofdactie lijkt).
struct WvddTag: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.system(size: 9, weight: .bold))
            Text("Wedstrijd van de Dag")
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(Color.poule)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color.pouleZacht, in: .capsule)
        .overlay {
            Capsule().strokeBorder(Color.poule.opacity(0.28), lineWidth: 1)
        }
    }
}

/// Rustige doorverwijzing in een kaart ("Hele klassement >", "Alle nieuws >"), zodat alleen de hoofdactie een gevulde knop blijft.
struct KaartLink: View {
    let tekst: String
    let actie: () -> Void

    var body: some View {
        Button(action: actie) {
            HStack(spacing: 4) {
                Text(tekst)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.poule)
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(RijKnopStijl())
    }
}

/// Logo met de clubnaam ernaast (`.team` in de webapp).
struct ClubNaam: View {
    let club: String
    var maat: CGFloat = 22
    var logoRechts = false

    var body: some View {
        HStack(spacing: 8) {
            if !logoRechts { ClubLogo(club: club, maat: maat) }
            Text(club).lineLimit(1).minimumScaleFactor(0.85)
            if logoRechts { ClubLogo(club: club, maat: maat) }
        }
    }
}

// MARK: - Clublogo's

/// Clublogo (`crest` in de webapp). De logo's staan niet in deze app maar op de webapp zelf
/// (`logos/<slug>.png`); ze worden één keer opgehaald, verkleind en op het toestel bewaard.
/// Zonder logo: een rondje met de beginletters, net als `.crest.noimg`.
struct ClubLogo: View {
    let club: String
    var maat: CGFloat = 22
    @State private var beeld: UIImage?
    /// `-pouleZonderLogos YES` (schermafbeeldingen voor de App Store): altijd de beginletters.
    private static let zonderLogos = UserDefaults.standard.bool(forKey: "pouleZonderLogos")

    var body: some View {
        Group {
            if !Self.zonderLogos, let beeld = beeld ?? ClubLogos.shared.uitGeheugen(club) {
                Image(uiImage: beeld)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Text(ClubLogos.beginletters(club))
                    .font(.system(size: max(7, maat * 0.36), weight: .bold))
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.vlak, in: .circle)
                    .overlay { Circle().strokeBorder(Color.lijn, lineWidth: 1) }
            }
        }
        .frame(width: maat, height: maat)
        .accessibilityHidden(true)
        .task(id: club) {
            if !Self.zonderLogos, beeld == nil { beeld = await ClubLogos.shared.laad(club) }
        }
    }
}

@MainActor
final class ClubLogos {
    static let shared = ClubLogos()

    private var geheugen: [String: UIImage] = [:]
    private var bezig: [String: Task<UIImage?, Never>] = [:]
    /// Logo's die er niet zijn (404): deze sessie niet opnieuw proberen.
    private var ontbreekt: Set<String> = []

    /// `initials()` uit de webapp: "Jong Sparta Rotterdam" → "SR", "Katwijk" → "KA".
    nonisolated static func beginletters(_ t: String) -> String {
        clubBeginletters(t)
    }

    private static var map: URL? {
        guard let m = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("clublogos", isDirectory: true) else { return nil }
        try? FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
        return m
    }

    /// Webadres van de webapp (Firebase Hosting van hetzelfde project).
    private static var basis: URL? {
        guard let id = FirebaseApp.app()?.options.projectID, !id.isEmpty else { return nil }
        return URL(string: "https://\(id).web.app/logos/")
    }

    func uitGeheugen(_ club: String) -> UIImage? {
        let s = slug(club)
        if let b = geheugen[s] { return b }
        if let m = Self.map, let d = try? Data(contentsOf: m.appendingPathComponent("\(s).png")), let b = UIImage(data: d) {
            geheugen[s] = b
            return b
        }
        return nil
    }

    func laad(_ club: String) async -> UIImage? {
        let s = slug(club)
        if s.isEmpty || ontbreekt.contains(s) { return nil }
        if let b = uitGeheugen(club) { return b }
        if let t = bezig[s] { return await t.value }
        guard let basis = Self.basis else { return nil }
        let url = basis.appendingPathComponent("\(s).png")
        let doel = Self.map?.appendingPathComponent("\(s).png")
        let t = Task<UIImage?, Never> {
            guard let (data, antwoord) = try? await URLSession.shared.data(from: url) else { return nil }
            let code = (antwoord as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200, let png = await Self.verklein(data), let beeld = UIImage(data: png) else {
                if code == 404 { self.ontbreekt.insert(s) }
                return nil
            }
            if let doel { try? png.write(to: doel, options: .atomic) }
            return beeld
        }
        bezig[s] = t
        let b = await t.value
        bezig[s] = nil
        if let b { geheugen[s] = b }
        return b
    }

    /// De originelen zijn groot (tot 1400 px): verkleinen tot 120 px, met behoud van de verhouding.
    @concurrent
    private nonisolated static func verklein(_ data: Data) async -> Data? {
        guard let bron = UIImage(data: data), bron.size.width > 0, bron.size.height > 0 else { return nil }
        let z: CGFloat = 120
        let f = min(z / bron.size.width, z / bron.size.height, 1)
        let maat = CGSize(width: (bron.size.width * f).rounded(), height: (bron.size.height * f).rounded())
        let opmaak = UIGraphicsImageRendererFormat()
        opmaak.scale = 1
        opmaak.opaque = false
        let beeld = UIGraphicsImageRenderer(size: maat, format: opmaak).image { _ in bron.draw(in: CGRect(origin: .zero, size: maat)) }
        return beeld.pngData()
    }
}

// MARK: - Club, voetballer of deelnemer openen, vanuit elk scherm of venster

/// Wat er gebeurt als je op een club, een voetballer of een deelnemer tikt (`data-club`, `data-sp`, `data-player`
/// in de webapp). Elk venster zet zijn eigen versie (`vensterLaag()`), zodat een nieuw venster bovenop het
/// huidige opent en "terug" weer bij het vorige uitkomt.
struct VensterActies {
    var club: (String) -> Void = { _ in }
    var speler: (_ club: String, _ naam: String) -> Void = { _, _ in }
    var deelnemer: ((String) -> Void)?
}

extension EnvironmentValues {
    @Entry var vensters = VensterActies()
}

struct SpelerKeuze: Identifiable, Hashable, Sendable {
    let club: String
    let naam: String
    var id: String { club + "|" + naam }
}

/// Een club, voetballer of deelnemer als eigen pagina (met terugknop) binnen de huidige stapel.
enum Bestemming: Hashable {
    case club(String)
    case speler(club: String, naam: String)
    case deelnemer(String)
}

/// Navigatiestapel van een tabblad of venster. Een club, voetballer of deelnemer opent als nieuwe pagina
/// op deze stapel (zoals in de apps van Apple), zodat "terug" weer bij het vorige scherm uitkomt.
struct PouleStapel<Inhoud: View>: View {
    @ViewBuilder var inhoud: Inhoud
    /// Tabblad: de pagina's staan in `Navigatie`, zodat een link ze kan sluiten. Venster: `nil`, dan houdt de stapel ze zelf bij.
    private let vanTabblad: Binding<NavigationPath>?
    @State private var eigenPad = NavigationPath()

    init(pad: Binding<NavigationPath>? = nil, @ViewBuilder _ inhoud: () -> Inhoud) {
        vanTabblad = pad
        self.inhoud = inhoud()
    }

    var body: some View {
        if let vanTabblad {
            stapel(vanTabblad)
        } else {
            stapel($eigenPad).teltAlsVenster()
        }
    }

    private func stapel(_ stapelPad: Binding<NavigationPath>) -> some View {
        NavigationStack(path: stapelPad) {
            inhoud
                .navigationDestination(for: Bestemming.self) { b in
                    switch b {
                    case .club(let c): ClubVenster(club: c)
                    case .speler(let c, let n): SpelerVenster(club: c, naam: n)
                    case .deelnemer(let p): DeelnemerVenster(p: p)
                    }
                }
        }
        .environment(\.vensters, VensterActies(
            club: { Foutmelder.shared.stap("pagina club \($0)"); stapelPad.wrappedValue.append(Bestemming.club($0)) },
            speler: { Foutmelder.shared.stap("pagina voetballer \($1)"); stapelPad.wrappedValue.append(Bestemming.speler(club: $0, naam: $1)) },
            deelnemer: { Foutmelder.shared.stap("pagina deelnemer \($0)"); stapelPad.wrappedValue.append(Bestemming.deelnemer($0)) }))
    }
}

/// Telt mee als open venster en sluit zichzelf zodra een melding of link iets anders wil openen
/// (`Navigatie.voerUitNaSluiten`). `PouleStapel` in een venster doet dit al; alleen vensters zonder die stapel
/// zetten `.teltAlsVenster()` er zelf op.
private struct TeltAlsVenster: ViewModifier {
    @Environment(Navigatie.self) private var nav: Navigatie?
    @Environment(\.dismiss) private var sluit

    func body(content: Content) -> some View {
        content
            .onAppear { nav?.openVensters += 1 }
            .onDisappear { if let nav { nav.openVensters = max(0, nav.openVensters - 1) } }
            .onChange(of: nav?.sluitTeller ?? 0) { sluit() }
    }
}

extension View {
    func teltAlsVenster() -> some View { modifier(TeltAlsVenster()) }
}

/// Club, voetballer of deelnemer als los venster (vanuit een melding of opstartparameter), met knop Sluiten.
struct LosVenster<Inhoud: View>: View {
    @ViewBuilder var inhoud: Inhoud
    @Environment(\.dismiss) private var sluit

    var body: some View {
        PouleStapel {
            inhoud.toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
    }
}

/// Clubnaam met logo die het clubvenster opent (`.lnk[data-club]`). `knop: false` voor de club van het venster zelf.
struct ClubKnop: View {
    @Environment(\.vensters) private var vensters
    @Environment(PouleData.self) private var data
    let club: String
    var maat: CGFloat = 22
    var logoRechts = false
    var knop = true

    var body: some View {
        if knop && data.clubs.contains(club) {
            Button { vensters.club(club) } label: {
                ClubNaam(club: club, maat: maat, logoRechts: logoRechts).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opent de club")
        } else {
            ClubNaam(club: club, maat: maat, logoRechts: logoRechts)
        }
    }
}

/// Knop die een venster opent met de acties van de plek waar hij staat (binnen de `vensterLaag` van het venster).
struct VensterKnop<Label: View>: View {
    @Environment(\.vensters) private var vensters
    let actie: (VensterActies) -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button { actie(vensters) } label: { label }
            .buttonStyle(.plain)
    }
}

// MARK: - iOS 27: balken en keuzes (op iOS 26 blijft alles zoals het was)

extension View {
    /// Keuze tussen onderdelen van een scherm (Klassement / Statistieken / Weetjes …). Op iOS 27 dezelfde balk,
    /// maar VoiceOver noemt de keuzes dan tabbladen (`.tabs`); op iOS 26 een gewone segmentbalk.
    @ViewBuilder
    func onderdelenKeuze() -> some View {
        if #available(iOS 27.0, *) {
            pickerStyle(.tabs)
        } else {
            pickerStyle(.segmented)
        }
    }

    /// Op iOS 27 klapt de bovenbalk in als je naar beneden scrolt, zodat er meer ruimte is voor de inhoud.
    @ViewBuilder
    func bovenbalkKlaptIn() -> some View {
        if #available(iOS 27.0, *) {
            toolbarMinimizationBehavior(.onScrollDown, for: .navigationBar)
        } else {
            self
        }
    }
}

extension ToolbarItemPlacement {
    /// Rechtsboven, en op iOS 27 vastgezet: zo'n knop verdwijnt nooit in het menu "Meer" van de bovenbalk.
    static var vastRechtsboven: ToolbarItemPlacement {
        if #available(iOS 27.0, *) { return .topBarPinnedTrailing }
        return .topBarTrailing
    }
}
