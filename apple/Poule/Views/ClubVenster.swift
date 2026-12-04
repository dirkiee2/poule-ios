import SwiftUI

/// Clubvenster (tik op een club in de competitiestand): plek, vorm, uitslagen, programma en selectie
/// (`clubModal` in de webapp, eenvoudige versie). Systeemvel; de inhoud is effen.
struct ClubVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let club: String
    @State private var deel: Deel = .overzicht
    @State private var verslag: VerslagKeuze?

    enum Deel: Hashable { case overzicht, uitslagen, programma, selectie }

    var body: some View {
        let rij = data.competitieStand(live: false).first { $0.club == club }
        let wedstrijden = data.clubWedstrijden(club)
        let gespeeld = wedstrijden.filter { parseScore($0.m.result) != nil }
        let komend = wedstrijden.filter { parseScore($0.m.result) == nil }
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let rij { Bovenkop(tekst: "Tweede Divisie · \(rij.pos)e plaats") }
                        HStack(spacing: 10) {
                            ClubLogo(club: club, maat: 34)
                            Text(club)
                                .font(.title.weight(.bold))
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                                .accessibilityAddTraits(.isHeader)
                        }
                        if let rij {
                            HStack(spacing: 10) {
                                Tegel(waarde: "\(rij.pos)e", onder: "positie")
                                Tegel(waarde: "\(rij.pts)", onder: "punten")
                                Tegel(waarde: rij.saldo > 0 ? "+\(rij.saldo)" : "\(rij.saldo)", onder: "doelsaldo")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                    Picker("Onderdeel", selection: $deel) {
                        Text("Overzicht").tag(Deel.overzicht)
                        Text("Uitslagen").tag(Deel.uitslagen)
                        Text("Programma").tag(Deel.programma)
                        Text("Selectie").tag(Deel.selectie)
                    }
                    .pickerStyle(.segmented)
                    switch deel {
                    case .overzicht:
                        Kaart {
                            Text("Vorm").font(.title3.weight(.bold))
                            let vorm = Array(gespeeld.suffix(5))
                            if vorm.isEmpty {
                                leeg("Nog geen uitslagen.")
                            } else {
                                HStack(spacing: 8) {
                                    ForEach(vorm, id: \.m.id) { x in
                                        let sc = parseScore(x.m.result) ?? (0, 0)
                                        let thuis = x.m.home == club
                                        VStack(spacing: 4) {
                                            Uitkomst(voor: thuis ? sc.0 : sc.1, tegen: thuis ? sc.1 : sc.0, groot: true)
                                            Text("R\(x.r)").font(.caption2).foregroundStyle(.secondary)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                            if let rij {
                                Text("\(rij.gs) gespeeld · \(rij.w) gewonnen · \(rij.g) gelijk · \(rij.v) verloren · \(rij.dv) voor, \(rij.dt) tegen")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 4)
                            }
                        }
                        Kaart {
                            Text("Laatste uitslagen").font(.title3.weight(.bold))
                            if gespeeld.isEmpty { leeg("Nog geen uitslagen.") }
                            let laatste = Array(gespeeld.reversed().prefix(3))
                            ForEach(Array(laatste.enumerated()), id: \.element.m.id) { i, x in
                                if i > 0 { Divider() }
                                UitslagRegel(club: club, r: x.r, m: x.m) { verslag = VerslagKeuze(r: x.r, mid: x.m.id) }
                            }
                            if gespeeld.count > 3 { meer("Alle uitslagen") { deel = .uitslagen } }
                        }
                        Kaart {
                            Text("Komende wedstrijden").font(.title3.weight(.bold))
                            if komend.isEmpty { leeg("Geen wedstrijden meer.") }
                            let eerst = Array(komend.prefix(3))
                            ForEach(Array(eerst.enumerated()), id: \.element.m.id) { i, x in
                                if i > 0 { Divider() }
                                ProgrammaRegel(club: club, r: x.r, m: x.m)
                            }
                            if komend.count > 3 { meer("Heel het programma") { deel = .programma } }
                        }
                        let tops = Array(data.topscorers.filter { $0.club == club }.prefix(3))
                        if !tops.isEmpty {
                            Kaart {
                                Text("Topscorers").font(.title3.weight(.bold))
                                ForEach(Array(tops.enumerated()), id: \.element.id) { i, t in
                                    if i > 0 { Divider() }
                                    VensterKnop(actie: { $0.speler(club, t.naam) }) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(t.naam).font(.subheadline.weight(.semibold))
                                            if t.assists > 0 {
                                                Text("\(t.assists) \(t.assists == 1 ? "assist" : "assists")")
                                                    .font(.caption).foregroundStyle(.secondary)
                                            }
                                        }
                                        Spacer()
                                        VStack(spacing: 0) {
                                            Text("\(t.goals)").font(.title3.weight(.bold).monospacedDigit())
                                            Text(t.goals == 1 ? "goal" : "goals").font(.caption2).foregroundStyle(.secondary)
                                        }
                                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                    }
                                    .padding(.vertical, 4)
                                    .contentShape(.rect)
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                        }
                        ClubNieuws(club: club)
                    case .uitslagen:
                        Kaart {
                            if gespeeld.isEmpty { leeg("Nog geen uitslagen.") }
                            ForEach(Array(gespeeld.reversed().enumerated()), id: \.element.m.id) { i, x in
                                if i > 0 { Divider() }
                                UitslagRegel(club: club, r: x.r, m: x.m) { verslag = VerslagKeuze(r: x.r, mid: x.m.id) }
                            }
                        }
                    case .programma:
                        Kaart {
                            if komend.isEmpty { leeg("Geen wedstrijden meer in het programma.") }
                            ForEach(Array(komend.enumerated()), id: \.element.m.id) { i, x in
                                if i > 0 { Divider() }
                                ProgrammaRegel(club: club, r: x.r, m: x.m)
                            }
                        }
                    case .selectie:
                        SelectieKaart(club: club)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .pouleAchtergrond()
            .navigationBarTitleDisplayMode(.inline)
            .vensterLaag()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
            .sheet(item: $verslag) { k in
                VerslagVenster(r: k.r, mid: k.mid)
            }
        }
        .task {
            data.volgSeizoen(PouleData.nieuwsId)
            for r in data.rondeNummers where data.rondeHeeftUitslag(r) { data.volgSeizoen(PouleData.verslagId(r)) }
        }
    }

    private func leeg(_ t: String) -> some View {
        Text(t).font(.subheadline).foregroundStyle(.secondary)
    }

    private func meer(_ t: String, _ actie: @escaping () -> Void) -> some View {
        Button(action: { withAnimation(.snappy) { actie() } }) {
            Text(t)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.kaart, in: .capsule)
                .overlay { Capsule().strokeBorder(Color.lijn, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }
}

extension PouleData {
    /// Alle wedstrijden van een club, op aftrap (`clubMatches`).
    func clubWedstrijden(_ club: String) -> [(r: Int, m: Wedstrijd)] {
        var uit: [(r: Int, m: Wedstrijd)] = []
        for r in rondeNummers {
            for m in wedstrijden(r) where m.home == club || m.away == club { uit.append((r, m)) }
        }
        return uit.sorted { Tijd.aftrap($0.m) < Tijd.aftrap($1.m) }
    }
}

private struct UitslagRegel: View {
    let club: String
    let r: Int
    let m: Wedstrijd
    let open: () -> Void

    var body: some View {
        let s = parseScore(m.result) ?? (0, 0)
        let thuis = m.home == club
        let voor = thuis ? s.0 : s.1
        let tegen = thuis ? s.1 : s.0
        Button(action: open) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Ronde \(r) · " + Tijd.datumKort(m.date) + " · " + (thuis ? "thuis" : "uit"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        ClubKnop(club: m.home, maat: 20, knop: m.home != club).fontWeight(m.home == club ? .bold : .regular)
                        ClubKnop(club: m.away, maat: 20, knop: m.away != club).fontWeight(m.away == club ? .bold : .regular)
                    }
                    .font(.subheadline)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(s.0)–\(s.1)").font(.title2.weight(.bold).monospacedDigit())
                        Uitkomst(voor: voor, tegen: tegen)
                    }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opent het wedstrijdverslag")
    }
}

struct Uitkomst: View {
    let voor: Int
    let tegen: Int
    var groot = false

    var body: some View {
        let letter = voor > tegen ? "W" : (voor < tegen ? "V" : "G")
        let kleur: Color = voor > tegen ? .green : (voor < tegen ? .red : Color(.systemGray))
        Text(letter)
            .foregroundStyle(.white)
            .font(groot ? .headline : .caption.weight(.bold))
            .frame(width: groot ? nil : 20, height: groot ? 40 : 20)
            .frame(maxWidth: groot ? .infinity : nil)
            .background(kleur, in: .rect(cornerRadius: groot ? 10 : 5))
            .accessibilityLabel(voor > tegen ? "Winst" : (voor < tegen ? "Verlies" : "Gelijk"))
    }
}

private struct ProgrammaRegel: View {
    let club: String
    let r: Int
    let m: Wedstrijd

    var body: some View {
        let thuis = m.home == club
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Ronde \(r) · " + (thuis ? "thuis" : "uit"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ClubKnop(club: m.home, maat: 20, knop: !thuis).fontWeight(thuis ? .bold : .regular)
                ClubKnop(club: m.away, maat: 20, knop: thuis).fontWeight(thuis ? .regular : .bold)
            }
            .font(.subheadline)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Tijd.datumKort(m.date)).font(.subheadline.weight(.bold))
                Text(Tijd.klok(Tijd.aftrap(m))).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct SelectieKaart: View {
    @Environment(PouleData.self) private var data
    @Environment(\.vensters) private var vensters
    let club: String

    var body: some View {
        let groepen = data.selecties[slug(club)] ?? []
        if groepen.isEmpty {
            Text("Nog geen selectie ingeladen voor deze club.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.vertical, 24)
        } else {
            ForEach(Array(groepen.enumerated()), id: \.offset) { _, g in
                Kaart {
                    Text(g.groep).font(.title3.weight(.bold))
                    ForEach(Array(g.namen.enumerated()), id: \.element) { i, n in
                        if i > 0 { Divider() }
                        let t = data.spelerSeizoen(club, n)
                        Button { vensters.speler(club, n) } label: {
                            HStack(spacing: 6) {
                                Text(n).font(.subheadline.weight(.semibold))
                                Spacer(minLength: 4)
                                if t.goals > 0 { bit { Image(systemName: "soccerball"); Text("\(t.goals)") } }
                                if t.assists > 0 { bit { Text("A").fontWeight(.heavy); Text("\(t.assists)") } }
                                if t.geel > 0 { bit { Kaartje(kleur: .geelKaart, klein: true); Text("\(t.geel)") } }
                                if t.rood > 0 { bit { Kaartje(kleur: .roodKaart, klein: true); Text("\(t.rood)") } }
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 5)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text("Selectie volgens VI.nl.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func bit<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 2) { c() }
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(.secondary)
    }
}
