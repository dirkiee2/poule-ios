import SwiftUI

/// Rondeoverzicht als plaatje voor de groepsapp (`recapCanvas`/`recapModal` in de webapp).
/// Het plaatje zelf is een gewone SwiftUI-weergave die met ImageRenderer een afbeelding wordt.
struct RondePlaatjeVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let r: Int
    @State private var plaatje: Image?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let plaatje {
                        plaatje
                            .resizable()
                            .scaledToFit()
                            .clipShape(.rect(cornerRadius: 16))
                            .accessibilityLabel("Rondeoverzicht ronde \(r)")
                    } else {
                        ProgressView().padding(.top, 60)
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Rondeoverzicht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sluiten") { sluit() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if let plaatje {
                        ShareLink(item: plaatje, preview: SharePreview("Ronde \(r)", image: plaatje)) {
                            Label("Delen", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .task { maak() }
        }
    }

    private func maak() {
        let kaart = RondePlaatjeKaart(d: data.rondePlaatje(r))
            .environment(data)
        let rr = ImageRenderer(content: kaart)
        rr.scale = 3
        if let ui = rr.uiImage { plaatje = Image(uiImage: ui) }
    }
}

/// De inhoud van het plaatje: 360 punten breed (×3 = 1080 pixels, zoals in de webapp).
struct RondePlaatjeKaart: View {
    @Environment(PouleData.self) private var data
    let d: PouleData.RondePlaatje

    private let achter = Color(red: 0.043, green: 0.082, blue: 0.188)
    private let paneel = Color.white.opacity(0.08)
    private let sub = Color(red: 0.84, green: 0.87, blue: 0.92)
    private let mut = Color(red: 0.66, green: 0.72, blue: 0.84)
    private let goud = Color(red: 0.91, green: 0.73, blue: 0.29)
    private let groen = Color(red: 0.27, green: 0.84, blue: 0.59)
    private let blauw = Color(red: 0.18, green: 0.50, blue: 1.0)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                kopje("TWEEDE DIVISIE POULE")
                Text("Ronde \(d.r)")
                    .font(.system(size: 36, weight: .bold))
                Text(d.datum + (d.klaar ? "" : " · nog niet alle uitslagen bekend"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(mut)
                    .fixedSize(horizontal: false, vertical: true)
            }
            winnaar
            balken
            paneelBlok(d.beste.count > 1 ? "BESTE VOORSPELLINGEN" : "BESTE VOORSPELLING") {
                if d.beste.isEmpty {
                    Text("Nog niemand haalde punten").foregroundStyle(sub)
                }
                ForEach(Array(d.beste.enumerated()), id: \.offset) { i, g in
                    if i > 0 { Divider().overlay(Color.white.opacity(0.12)) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(PouleData.enLijst(g.namen))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(goud)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(g.score) bij \(g.wedstrijd)")
                            .font(.system(size: 12, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(g.pts) punten: \(g.waarom)\(g.namen.count == 1 ? " · als enige" : "")")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(mut)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if d.meerBeste > 0, let p = d.beste.first?.pts {
                    Text("en nog \(d.meerBeste) \(d.meerBeste == 1 ? "wedstrijd" : "wedstrijden") met \(p) punten")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(mut)
                }
            }
            paneelBlok(d.stijgers.count > 1 ? "STIJGERS" : "STIJGER") {
                if d.stijgers.isEmpty {
                    Text("Niemand steeg deze ronde").foregroundStyle(sub)
                } else {
                    Text(PouleData.enLijst(d.stijgers.map { data.naam($0.p) }))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(groen)
                        .fixedSize(horizontal: false, vertical: true)
                    let pl = "+\(d.stijging) \(d.stijging == 1 ? "plek" : "plekken")"
                    Text(d.stijgers.count == 1
                         ? "van plek \(d.stijgers[0].van) naar \(d.stijgers[0].naar) (\(pl))"
                         : "\(pl): " + d.stijgers.map { "\(data.naam($0.p)) \($0.van) → \($0.naar)" }.joined(separator: ", "))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                kopje("KLASSEMENT NA RONDE \(d.r)")
                HStack(spacing: 6) {
                    ForEach(Array(d.stand.enumerated()), id: \.offset) { i, x in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(x.rank). \(data.naam(x.p))")
                                .font(.system(size: 12, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("\(x.pts) pt")
                                .font(.system(size: 16, weight: .bold))
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(i == 0 ? blauw : paneel, in: .rect(cornerRadius: 8))
                    }
                }
            }
            Text("Gemaakt met de poule-app")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(mut)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: 360)
        .background {
            ZStack {
                achter
                RadialGradient(colors: [Color(red: 0.16, green: 0.47, blue: 1).opacity(0.55), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 240)
                RadialGradient(colors: [Color(red: 0.47, green: 0.31, blue: 1).opacity(0.38), .clear],
                               center: UnitPoint(x: 1, y: 0.25), startRadius: 0, endRadius: 220)
                RadialGradient(colors: [Color(red: 0, green: 0.67, blue: 0.69).opacity(0.25), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: 210)
            }
        }
    }

    private func kopje(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 10, weight: .semibold))
            .tracking(1)
            .foregroundStyle(mut)
    }

    private var winnaar: some View {
        HStack(spacing: 12) {
            Text("1")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(achter)
                .frame(width: 36, height: 36)
                .background(goud, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                kopje(d.winnaars.count > 1 ? "RONDEWINNAARS" : "RONDEWINNAAR")
                Text(d.winnaars.isEmpty ? "–" : PouleData.enLijst(d.winnaars.map { data.naam($0) }))
                    .font(.system(size: d.winnaars.count > 1 ? 19 : 24, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            VStack(spacing: 0) {
                Text("\(d.top)")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundStyle(goud)
                Text("PUNTEN")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(mut)
            }
        }
        .padding(14)
        .background(paneel, in: .rect(cornerRadius: 10))
    }

    private var balken: some View {
        let mx = max(1, d.rijen.map(\.pts).max() ?? 1)
        return VStack(alignment: .leading, spacing: 6) {
            kopje("PUNTEN DEZE RONDE")
            ForEach(d.rijen, id: \.p) { x in
                HStack(spacing: 8) {
                    Text(data.naam(x.p))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(x.pts == d.top ? Color.white : sub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: 70, alignment: .leading)
                    GeometryReader { geo in
                        HStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(x.pts == d.top && x.pts > 0 ? goud : Color(red: 0.23, green: 0.31, blue: 0.47))
                                .frame(width: max(2, (geo.size.width - 30) * CGFloat(x.pts) / CGFloat(mx)), height: 10)
                            Text("\(x.pts)")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .frame(maxHeight: .infinity)
                    }
                    .frame(height: 14)
                    Text(x.exact > 0 ? "\(x.exact)× exact" : "")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(goud)
                        .frame(width: 50, alignment: .trailing)
                }
            }
        }
    }

    private func paneelBlok<Inhoud: View>(_ titel: String, @ViewBuilder inhoud: () -> Inhoud) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            kopje(titel)
            inhoud()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(paneel, in: .rect(cornerRadius: 10))
    }
}
