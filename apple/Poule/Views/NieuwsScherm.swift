import SwiftUI

/// Nieuwskaart op Thuis (`homeNieuws`): de vier nieuwste berichten en "Alle nieuws".
struct NieuwsKaart: View {
    @Environment(PouleData.self) private var data
    @State private var bericht: PouleData.NieuwsBericht?
    @State private var alles = false
    @Namespace private var zoom

    var body: some View {
        let l = data.nieuws()
        if !l.isEmpty {
            Kaart {
                HStack {
                    Text("Nieuws").font(.headline)
                    Spacer()
                    Button("Alle nieuws") { alles = true }
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                }
                ForEach(Array(l.prefix(4).enumerated()), id: \.element.id) { i, x in
                    NieuwsRegel(bericht: x) { bericht = x }
                        .matchedTransitionSource(id: x.id, in: zoom)
                    if i < min(4, l.count) - 1 { Divider() }
                }
            }
            .sheet(item: $bericht) { x in
                NieuwsVenster(bericht: x).navigationTransition(.zoom(sourceID: x.id, in: zoom))
            }
            .sheet(isPresented: $alles) { NieuwsLijst() }
        }
    }
}

/// Nieuws in het clubvenster (`clubNieuws`): de vijf nieuwste berichten over die club.
struct ClubNieuws: View {
    @Environment(PouleData.self) private var data
    let club: String
    @State private var bericht: PouleData.NieuwsBericht?
    @Namespace private var zoom

    var body: some View {
        let l = Array(data.nieuws(club: club).prefix(5))
        if !l.isEmpty {
            Kaart {
                Text("Nieuws").font(.headline)
                ForEach(Array(l.enumerated()), id: \.element.id) { i, x in
                    NieuwsRegel(bericht: x) { bericht = x }
                        .matchedTransitionSource(id: x.id, in: zoom)
                    if i < l.count - 1 { Divider() }
                }
            }
            .sheet(item: $bericht) { x in
                NieuwsVenster(bericht: x).navigationTransition(.zoom(sourceID: x.id, in: zoom))
            }
        }
    }
}

struct NieuwsRegel: View {
    let bericht: PouleData.NieuwsBericht
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .center, spacing: 12) {
                NieuwsLogos(clubs: bericht.clubs)
                VStack(alignment: .leading, spacing: 2) {
                    Text(bericht.kop)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                    Text("\(bericht.bron) · \(Tijd.wanneer(bericht.at))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(RijKnopStijl())
    }
}

/// Clublogo's van het bericht (hooguit twee, zoals `nwRow`), anders een krantje.
struct NieuwsLogos: View {
    let clubs: [String]

    var body: some View {
        let c = Array(clubs.prefix(2))
        Group {
            if c.isEmpty {
                Image(systemName: "newspaper")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            } else if c.count == 1 {
                ClubLogo(club: c[0], maat: 34)
            } else {
                ZStack(alignment: .topLeading) {
                    ClubLogo(club: c[0], maat: 26)
                    ClubLogo(club: c[1], maat: 26).offset(x: 14, y: 14)
                }
                .frame(width: 40, height: 40, alignment: .topLeading)
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

/// Eén bericht (`nwModal`): kop, clubs, samenvatting en de link naar het artikel.
struct NieuwsVenster: View {
    @Environment(\.dismiss) private var sluit
    let bericht: PouleData.NieuwsBericht

    var body: some View {
        PouleStapel {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("\(bericht.bron) · \(Tijd.wanneer(bericht.at))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(bericht.kop).font(.title2.weight(.bold))
                    if !bericht.clubs.isEmpty {
                        // clubs als knopjes (`nw-club`): tik voor het clubvenster
                        FlowRegels {
                            ForEach(bericht.clubs, id: \.self) { c in
                                ClubKnop(club: c, maat: 18)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.vlak, in: .capsule)
                            }
                        }
                    }
                    ForEach(Array(alinea(bericht.samenvatting).enumerated()), id: \.offset) { _, p in
                        Text(p).font(.body)
                    }
                    if let url = URL(string: bericht.url) {
                        Link(destination: url) {
                            Label("Lees verder bij \(bericht.bron)", systemImage: "arrow.up.right.square")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                    Text("Samenvatting in eigen woorden door Claude (AI), op basis van het artikel van \(bericht.bron). Er kan een foutje in staan; het artikel zelf is leidend.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Nieuws")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
    }

    private func alinea(_ t: String) -> [String] {
        t.split(whereSeparator: \.isNewline).map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

/// Alle nieuws, te filteren op club (`nwListModal`).
struct NieuwsLijst: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    @State private var filter = ""
    @State private var bericht: PouleData.NieuwsBericht?

    var body: some View {
        let alle = data.nieuws()
        let fav = data.mijnProfiel["fav"] as? String ?? ""
        let clubs = Array(Set(alle.flatMap(\.clubs))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let rijen = filter.isEmpty ? alle : data.nieuws(club: filter)
        PouleStapel {
            List {
                Section {
                    ForEach(rijen) { x in
                        NieuwsRegel(bericht: x) { bericht = x }
                    }
                    if rijen.isEmpty {
                        Text("Nog geen nieuws over deze club.").foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Van de regionale omroepen en VI.nl, elk uur bijgewerkt. Samenvattingen door Claude (AI).")
                }
            }
            .navigationTitle("Nieuws")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Club", selection: $filter) {
                            Text("Alles").tag("")
                            if !fav.isEmpty && clubs.contains(fav) { Text("Mijn club").tag(fav) }
                            ForEach(clubs.filter { $0 != fav }, id: \.self) { Text($0).tag($0) }
                        }
                    } label: {
                        Label(filter.isEmpty ? "Alles" : filter, systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
            .sheet(item: $bericht) { x in NieuwsVenster(bericht: x) }
        }
    }
}
