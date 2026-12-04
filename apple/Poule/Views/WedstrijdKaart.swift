import SwiftUI

/// Kaart van een wedstrijd die op slot zit: stand (live of uitslag), jouw punten en de voorspellingen van iedereen.
/// Na de uitslag ingeklapt tot uitslag + jouw punten (`rc-folded` in de webapp).
struct WedstrijdKaart: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    let ronde: Int
    let wedstrijd: Wedstrijd
    let ingeklapt: Bool
    let wissel: () -> Void
    @State private var invullen = false

    var body: some View {
        let m = wedstrijd
        let live = data.live(ronde, m)
        let (metLive, isLive) = data.metLive(ronde, m)
        let stand = parseScore(metLive.result)
        Kaart {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    ClubNaam(club: m.home, maat: 24)
                    ClubNaam(club: m.away, maat: 24)
                }
                .font(.callout.weight(.medium))
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    StatusLabel(wedstrijd: m, live: live)
                    Text(stand.map { "\($0.0)–\($0.1)" } ?? "")
                        .font(.title.weight(.bold).monospacedDigit())
                        .foregroundStyle(isLive ? Color.red : Color.primary)
                        .contentTransition(.numericText())
                }
            }
            .padding(.bottom, 2)
            if m.isWvdD {
                WvddTag()
            }
            if m.isWvdD, stand != nil, !(metLive.scorerHome.isEmpty && metLive.scorerAway.isEmpty) {
                Label(makersTekst(metLive), systemImage: "soccerball")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if data.magTussenstand(m) {
                Button(live == nil ? "Stand invullen" : "Stand bijwerken", systemImage: "pencil") { invullen = true }
                    .font(.subheadline.weight(.medium))
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
            }
            if data.heeftVerslag(ronde, m) {
                Button {
                    nav.openVerslag(ronde, m.id)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet.rectangle")
                        Text("Wedstrijdverslag")
                        if isLive { Text("bezig").font(.caption.weight(.semibold)).foregroundStyle(.red) }
                        if !data.videos(ronde, m).isEmpty {
                            Label("Video", systemImage: "play.fill").font(.caption.weight(.semibold))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Color.vlak, in: .rect(cornerRadius: 12))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            if ingeklapt {
                SpelerRij(ronde: ronde, wedstrijd: m, speler: data.ik, live: isLive)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.pouleZacht, in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.poule.opacity(0.35), lineWidth: 1) }
                    .padding(.top, 4)
                Button(action: wissel) {
                    HStack {
                        Text("Alle voorspellingen")
                        Spacer()
                        Image(systemName: "chevron.down")
                    }
                    .font(.subheadline.weight(.medium))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.poule)
                .padding(.top, 4)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach([data.ik] + anderen(isLive), id: \.self) { p in
                        SpelerVak(ronde: ronde, wedstrijd: m, speler: p, live: isLive)
                    }
                }
                .padding(.top, 6)
                if parseScore(m.result) != nil {
                    Button(action: wissel) {
                        HStack {
                            Text("Inklappen")
                            Spacer()
                            Image(systemName: "chevron.up")
                        }
                        .font(.subheadline.weight(.medium))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.poule)
                    .padding(.top, 4)
                }
            }
            if Tijd.begonnen(m, nu: data.tik) {
                ReactieBalk(ronde: ronde, wedstrijd: m)
            }
        }
        .animation(.snappy, value: metLive.result)
        .sheet(isPresented: $invullen) {
            TussenstandVenster(ronde: ronde, wedstrijd: m)
                .presentationDetents([.medium, .large])
        }
    }

    private func anderen(_ live: Bool) -> [String] {
        let rest = data.spelers.filter { $0 != data.ik }
        guard parseScore(data.metLive(ronde, wedstrijd).0.result) != nil else { return rest }
        let pts = Dictionary(uniqueKeysWithValues: rest.map { ($0, data.punten(ronde, wedstrijd, $0)?.pts ?? -1) })
        return rest.sorted { (pts[$0] ?? 0) != (pts[$1] ?? 0) ? (pts[$0] ?? 0) > (pts[$1] ?? 0) : $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func makersTekst(_ m: Wedstrijd) -> String {
        let n: (String) -> String = { $0.isEmpty ? "–" : (PouleKern.gedeeld.isEigenDoelpunt($0) ? "Eigen doelpunt" : $0) }
        return "Eerste doelpunt: \(n(m.scorerHome)) / \(n(m.scorerAway))"
    }
}

/// LIVE 34', Rust, Afgelopen, Uitgesteld, of de aftrap.
private struct StatusLabel: View {
    @Environment(PouleData.self) private var data
    let wedstrijd: Wedstrijd
    let live: LiveStand?

    var body: some View {
        let m = wedstrijd
        if let live, live.status != "klaar" {
            HStack(spacing: 5) {
                Circle().fill(Color.red).frame(width: 7, height: 7)
                Text(live.status == "rust" ? "RUST" : live.minuut.isEmpty ? "LIVE" : "LIVE \(live.minuut)")
            }
            .font(.caption.weight(.bold).monospacedDigit())
            .tracking(0.5)
            .foregroundStyle(.red)
        } else if parseScore(m.result) != nil {
            Text("Afgelopen · \(Tijd.datumKort(m.date))")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        } else if Tijd.uitgesteld(m) {
            Pilletje(tekst: m.status == "gestaakt" ? "Gestaakt" : "Uitgesteld", kleur: .orange)
        } else if live?.status == "klaar" {
            Text("Afgelopen, uitslag volgt")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        } else if Tijd.begonnen(m, nu: data.tik) {
            Text("Bezig · nog geen stand")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        } else {
            Text("\(Tijd.datumKort(m.date)) · \(m.time.isEmpty ? Tijd.standaardAftrap : m.time)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }
}

/// Vakje in het raster van voorspellingen (`.pc` in de webapp): naam, voorspelling en punten; jouw vakje in de accentkleur.
private struct SpelerVak: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    let ronde: Int
    let wedstrijd: Wedstrijd
    let speler: String
    let live: Bool

    var body: some View {
        let ik = speler == data.ik
        let v = data.voorspelling(ronde, speler)
        let score = parseScore(v?.scores[wedstrijd.id])
        let u = data.punten(ronde, wedstrijd, speler)
        Button { nav.openDeelnemer(speler) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(ik ? "Jij" : data.naam(speler))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    ReactieMini(ronde: ronde, mid: wedstrijd.id, naar: speler)
                    Spacer(minLength: 2)
                    Text(score.map { "\($0.0)-\($0.1)" } ?? (v == nil && data.ingevuld(ronde, speler, wedstrijd.id) ? "…" : "–"))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(score == nil ? Color.secondary : Color.primary)
                    PuntenBol(uitkomst: u, live: live, klein: true)
                }
                if wedstrijd.isWvdD, let v, score != nil {
                    let k = v.makers(wedstrijd)
                    if !(k.h.isEmpty && k.a.isEmpty) {
                        let n: (String) -> String = { $0.isEmpty ? "–" : (PouleKern.gedeeld.isEigenDoelpunt($0) ? "Eigen doelpunt" : $0) }
                        HStack(spacing: 3) {
                            Text(n(k.h)).foregroundStyle(u?.hitH == true ? Color.green : Color.secondary)
                            Text("/").foregroundStyle(.secondary)
                            Text(n(k.a)).foregroundStyle(u?.hitA == true ? Color.green : Color.secondary)
                        }
                        .font(.caption2)
                        .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(ik ? Color.pouleZacht : Color.vlak, in: .rect(cornerRadius: 10))
            .overlay {
                if ik { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.poule.opacity(0.35), lineWidth: 1) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Toont de resultaten van deze deelnemer")
    }
}

/// Eén regel: naam, voorspelling, doelpuntenmakers (WvdD) en punten.
private struct SpelerRij: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    let ronde: Int
    let wedstrijd: Wedstrijd
    let speler: String
    let live: Bool

    var body: some View {
        let ik = speler == data.ik
        let v = data.voorspelling(ronde, speler)
        let score = parseScore(v?.scores[wedstrijd.id])
        let u = data.punten(ronde, wedstrijd, speler)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Button(ik ? "Jij" : data.naam(speler)) { nav.openDeelnemer(speler) }
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(ik ? .semibold : .regular))
                        .lineLimit(1)
                        .accessibilityHint("Toont de resultaten van deze deelnemer")
                    ReactieMini(ronde: ronde, mid: wedstrijd.id, naar: speler)
                }
                if ik, let u, score != nil {
                    Text(live ? "voorlopig · \(u.cat)" : u.perfect ? "Exact!" : u.cat)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(score.map { "\($0.0)-\($0.1)" } ?? (v == nil && data.ingevuld(ronde, speler, wedstrijd.id) ? "…" : "–"))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(score == nil ? Color.secondary : Color.primary)
                if wedstrijd.isWvdD, let v, score != nil {
                    let k = v.makers(wedstrijd)
                    if !(k.h.isEmpty && k.a.isEmpty) {
                        makers(k, u)
                    }
                }
            }
            PuntenBol(uitkomst: u, live: live)
        }
        .padding(.vertical, ik ? 2 : 3)
        .accessibilityElement(children: .combine)
    }

    private func makers(_ k: Voorspelling.Makers, _ u: PouleKern.Uitkomst?) -> some View {
        let n: (String) -> String = { $0.isEmpty ? "–" : (PouleKern.gedeeld.isEigenDoelpunt($0) ? "Eigen doelpunt" : $0) }
        return HStack(spacing: 3) {
            Text(n(k.h)).foregroundStyle(u?.hitH == true ? Color.green : Color.secondary)
            Text("/").foregroundStyle(.secondary)
            Text(n(k.a)).foregroundStyle(u?.hitA == true ? Color.green : Color.secondary)
        }
        .font(.caption)
        .lineLimit(1)
    }
}

/// Puntenbolletje: goud = exact, groen = goed, blauw = deels, grijs = niets (`chip t-…` in de webapp).
struct PuntenBol: View {
    let uitkomst: PouleKern.Uitkomst?
    var live = false
    /// Kleiner rondje, voor in de vakjes van het raster.
    var klein = false

    static let goud = Color(red: 0.89, green: 0.71, blue: 0.28)

    var body: some View {
        if let u = uitkomst {
            Text("\(u.pts)")
                .font((klein ? Font.caption : Font.subheadline).weight(.bold).monospacedDigit())
                .foregroundStyle(voorgrond(u))
                .frame(minWidth: klein ? 24 : 34, minHeight: klein ? 24 : nil)
                .padding(.vertical, klein ? 0 : 4)
                .background(achtergrond(u), in: .capsule)
                .overlay {
                    if live { Capsule().strokeBorder(kleur(u).opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
                }
                .accessibilityLabel("\(u.pts) punten\(live ? ", voorlopig" : "")")
        } else {
            Color.clear.frame(width: klein ? 24 : 34, height: 1)
        }
    }

    private func kleur(_ u: PouleKern.Uitkomst) -> Color {
        switch u.niveau {
        case .exact: Self.goud
        case .goed: .green
        case .iets: .blue
        case .niets: .gray
        }
    }

    private func voorgrond(_ u: PouleKern.Uitkomst) -> Color {
        switch u.niveau {
        case .exact: live ? Self.goud : Color(red: 0.23, green: 0.16, blue: 0)
        case .niets: .secondary
        default: kleur(u)
        }
    }

    private func achtergrond(_ u: PouleKern.Uitkomst) -> Color {
        u.niveau == .exact && !live ? Self.goud : kleur(u).opacity(0.16)
    }
}
