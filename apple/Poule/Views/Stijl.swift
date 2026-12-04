import SwiftUI
import UIKit
@preconcurrency import FirebaseCore

// Vormgeving van de inhoudslaag, gelijk aan "rustig en strak" in de webapp (laatste blok van style.css):
// één rustige achtergrond met bovenaan een zachte gloed in de accentkleur, dekkende kaarten met een dunne
// rand en een zachte schaduw. Glas blijft voor wat erboven zweeft (balken, tabbalk, knoppen in de balk).

extension Color {
    /// Kaart (`--card`): wit, in donker #141B2B.
    static let kaart = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0x14 / 255, green: 0x1B / 255, blue: 0x2B / 255, alpha: 1) : .white })
    /// Dunne rand (`--line`).
    static let lijn = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 1, alpha: 0.08) : UIColor(red: 17 / 255, green: 34 / 255, blue: 68 / 255, alpha: 0.08) })
    /// Rustig vlak binnen een kaart (`--surface2`), voor rijen, vakjes en chips.
    static let vlak = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 1, alpha: 0.055) : UIColor(red: 17 / 255, green: 34 / 255, blue: 68 / 255, alpha: 0.045) })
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

/// Achtergrond van elk scherm (`--bg` + `--bg-blobs` uit `applyLook`): staat stil, de inhoud scrolt eroverheen.
struct PouleAchtergrond: View {
    @Environment(\.colorScheme) private var schema

    var body: some View {
        let h = Weergave.shared.tint
        let donker = schema == .dark
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                (donker ? Color.hsl(h + 12, 0.30, 0.06) : Color.hsl(h + 7, 0.25, 0.96))
                EllipticalGradient(colors: [donker ? .hsl(h + 9, 0.9, 0.45, 0.3) : .hsl(h, 1, 0.9), .clear],
                                   center: .topLeading, startRadiusFraction: 0, endRadiusFraction: 0.72)
                    .frame(width: geo.size.width * 0.85, height: geo.size.height * 0.44)
                EllipticalGradient(colors: [donker ? .hsl(h + 44, 0.8, 0.58, 0.16) : .hsl(h + 35, 0.9, 0.94), .clear],
                                   center: .topTrailing, startRadiusFraction: 0, endRadiusFraction: 0.70)
                    .frame(width: geo.size.width * 0.6, height: geo.size.height * 0.34)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    /// Achtergrond van een scherm of venster zoals in de webapp.
    func pouleAchtergrond() -> some View {
        background { PouleAchtergrond() }
    }

    /// Kaartvorm (`.card` in de webapp): dekkend, dunne rand, zachte schaduw. Inhoudslaag, dus geen glas.
    func kaartStijl(hoek: CGFloat = 20) -> some View {
        background {
            RoundedRectangle(cornerRadius: hoek, style: .continuous)
                .fill(Color.kaart)
                .overlay {
                    RoundedRectangle(cornerRadius: hoek, style: .continuous)
                        .strokeBorder(Color.lijn, lineWidth: 1)
                }
                .modifier(KaartSchaduw())
        }
    }
}

private struct KaartSchaduw: ViewModifier {
    @Environment(\.colorScheme) private var schema
    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(schema == .dark ? 0.45 : 0.035), radius: 1, y: 1)
            .shadow(color: Color(red: 16 / 255, green: 24 / 255, blue: 40 / 255).opacity(schema == .dark ? 0.35 : 0.09),
                    radius: 12, y: 6)
    }
}

/// "● LIVE" in rood, zoals in de webapp.
struct LiveLabel: View {
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(Color.red).frame(width: 7, height: 7)
            Text("LIVE").font(.caption.weight(.bold)).tracking(0.6)
        }
        .foregroundStyle(.red)
        .accessibilityLabel("Live")
    }
}

/// Gekleurd label "Wedstrijd van de Dag" (`.tag` in de webapp).
struct WvddTag: View {
    var body: some View {
        Text("Wedstrijd van de Dag")
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Color.poule, in: .capsule)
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

    var body: some View {
        Group {
            if let beeld = beeld ?? ClubLogos.shared.uitGeheugen(club) {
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
            if beeld == nil { beeld = await ClubLogos.shared.laad(club) }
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
        let zonder = t.replacingOccurrences(of: #"\(.*?\)"#, with: "", options: .regularExpression)
        let w = zonder.split(whereSeparator: \.isWhitespace).map(String.init)
            .filter { !["fc", "sc", "vv", "rkav", "jong"].contains($0.lowercased()) }
        let s = w.count > 1 ? w.prefix(2).map { String($0.prefix(1)) }.joined() : String((w.first ?? "?").prefix(2))
        return s.uppercased()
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

struct SpelerKeuze: Identifiable, Hashable {
    let club: String
    let naam: String
    var id: String { club + "|" + naam }
}

private struct VensterLaag: ViewModifier {
    let deelnemers: Bool
    @Environment(\.vensters) private var boven
    @State private var club: DeelnemerKeuze?
    @State private var speler: SpelerKeuze?
    @State private var deelnemer: DeelnemerKeuze?

    func body(content: Content) -> some View {
        content
            .environment(\.vensters, VensterActies(
                club: { club = DeelnemerKeuze(id: $0) },
                speler: { speler = SpelerKeuze(club: $0, naam: $1) },
                deelnemer: deelnemers ? { deelnemer = DeelnemerKeuze(id: $0) } : boven.deelnemer))
            .sheet(item: $club) { k in ClubVenster(club: k.id) }
            .sheet(item: $speler) { k in SpelerVenster(club: k.club, naam: k.naam) }
            .sheet(item: $deelnemer) { k in DeelnemerVenster(p: k.id) }
    }
}

extension View {
    /// Vensters voor club, voetballer (en in vensters ook deelnemer) op dit niveau.
    func vensterLaag(deelnemers: Bool = true) -> some View { modifier(VensterLaag(deelnemers: deelnemers)) }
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
