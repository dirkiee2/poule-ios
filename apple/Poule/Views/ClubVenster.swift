import SwiftUI

/// Clubvenster (tik op een club in de competitiestand): plek, vorm, uitslagen, programma en selectie
/// (`clubModal` in de webapp, eenvoudige versie). Systeemvel; de inhoud is effen.
struct ClubVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let club: String
    @State private var deel: Deel = .uitslagen
    @State private var verslag: VerslagKeuze?

    enum Deel: Hashable { case uitslagen, programma, selectie }

    var body: some View {
        let rij = data.competitieStand(live: false).first { $0.club == club }
        let wedstrijden = data.clubWedstrijden(club)
        let gespeeld = wedstrijden.filter { parseScore($0.m.result) != nil }
        let komend = wedstrijden.filter { parseScore($0.m.result) == nil }
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 8) {
                        ClubLogo(club: club, maat: 64)
                        Text(club).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                    }
                    .padding(.top, 4)
                    if let rij { ClubKopje(rij: rij) }
                    Picker("Onderdeel", selection: $deel) {
                        Text("Uitslagen").tag(Deel.uitslagen)
                        Text("Programma").tag(Deel.programma)
                        Text("Selectie").tag(Deel.selectie)
                    }
                    .pickerStyle(.segmented)
                    switch deel {
                    case .uitslagen:
                        Kaart {
                            if gespeeld.isEmpty { leeg("Nog geen uitslagen.") }
                            ForEach(Array(gespeeld.reversed().enumerated()), id: \.element.m.id) { i, x in
                                UitslagRegel(club: club, r: x.r, m: x.m) { verslag = VerslagKeuze(r: x.r, mid: x.m.id) }
                                if i < gespeeld.count - 1 { Divider() }
                            }
                        }
                    case .programma:
                        Kaart {
                            if komend.isEmpty { leeg("Geen wedstrijden meer in het programma.") }
                            ForEach(Array(komend.enumerated()), id: \.element.m.id) { i, x in
                                ProgrammaRegel(club: club, r: x.r, m: x.m)
                                if i < komend.count - 1 { Divider() }
                            }
                        }
                    case .selectie:
                        SelectieKaart(club: club)
                    }
                    ClubNieuws(club: club)
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .pouleAchtergrond()
            .navigationBarTitleDisplayMode(.inline)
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

private struct ClubKopje: View {
    let rij: PouleData.ClubRij

    var body: some View {
        HStack(spacing: 0) {
            cijfer("\(rij.pos)e", "plek")
            cijfer("\(rij.pts)", "punten")
            cijfer("\(rij.w)-\(rij.g)-\(rij.v)", "W-G-V")
            cijfer("\(rij.dv)-\(rij.dt)", "doelpunten")
        }
        .padding(.vertical, 6)
    }

    private func cijfer(_ waarde: String, _ onder: String) -> some View {
        VStack(spacing: 2) {
            Text(waarde).font(.title3.weight(.bold).monospacedDigit())
            Text(onder).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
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
            HStack(spacing: 10) {
                Uitkomst(voor: voor, tegen: tegen)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ronde \(r) · " + Tijd.datumKort(m.date) + " · " + (thuis ? "thuis" : "uit"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ClubNaam(club: thuis ? m.away : m.home, maat: 18).font(.subheadline)
                }
                Spacer()
                Text("\(s.0)-\(s.1)").font(.headline.monospacedDigit())
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opent het wedstrijdverslag")
    }
}

private struct Uitkomst: View {
    let voor: Int
    let tegen: Int

    var body: some View {
        let letter = voor > tegen ? "W" : (voor < tegen ? "V" : "G")
        let kleur: Color = voor > tegen ? .green : (voor < tegen ? .red : Color(.systemGray))
        Text(letter)
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(kleur, in: .rect(cornerRadius: 6))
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
            VStack(alignment: .leading, spacing: 2) {
                Text("Ronde \(r) · " + (thuis ? "thuis" : "uit"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ClubNaam(club: thuis ? m.away : m.home, maat: 18).font(.subheadline)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Tijd.datumKort(m.date)).font(.subheadline.weight(.semibold))
                Text(Tijd.klok(Tijd.aftrap(m))).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

private struct SelectieKaart: View {
    @Environment(PouleData.self) private var data
    let club: String

    var body: some View {
        let groepen = data.selecties[slug(club)] ?? []
        Kaart {
            if groepen.isEmpty {
                Text("De selectie is nog niet bekend.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(groepen.enumerated()), id: \.offset) { _, g in
                Text(g.groep)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
                ForEach(g.namen, id: \.self) { n in
                    HStack {
                        Text(n).font(.subheadline)
                        Spacer()
                        let goals = data.topscorers.first { zelfdeNaam($0.naam, n) && $0.club == club }?.goals ?? 0
                        if goals > 0 {
                            Label("\(goals)", systemImage: "soccerball")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
