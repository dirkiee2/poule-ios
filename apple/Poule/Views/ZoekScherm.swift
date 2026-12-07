import SwiftUI

/// Centraal iOS 26-zoektabblad: snelle keuzes, deelnemers en topscorers bij een leeg zoekveld;
/// directe treffers op deelnemers, clubs, voetballers en wedstrijden zodra je typt.
struct ZoekScherm: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    @Environment(\.vensters) private var vensters
    @Binding var zoek: String
    @State private var chipTik = 0

    var body: some View {
        let schoon = zoek.trimmingCharacters(in: .whitespacesAndNewlines)
        List {
            if schoon.isEmpty {
                leegInhoud
            } else {
                resultatenInhoud(schoon)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .navigationTitle("Zoeken")
        .sensoryFeedback(.selection, trigger: chipTik)
        .task { data.volgSeizoen("topscorers") }
    }

    // MARK: - Leeg zoekveld

    @ViewBuilder
    private var leegInhoud: some View {
        Section {
            snelleChips
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
        }
        deelnemersSectie
        if !data.topscorers.isEmpty {
            Section("Topscorers") {
                ForEach(Array(data.topscorers.prefix(5))) { t in
                    topscorerRij(t)
                }
            }
        }
    }

    private var snelleChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if let live = data.liveBalkInfo() {
                    Button {
                        chipTik += 1
                        nav.openRonde(live.ronde)
                    } label: {
                        HStack(spacing: 6) {
                            LiveStipje(maat: 6)
                            Text("Nu live")
                        }
                        .font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
                if data.openTeVullenAantal() > 0 {
                    let r = data.openRonde()
                    Button("Ronde \(r) invullen") {
                        chipTik += 1
                        nav.openRonde(r)
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
                if let fav = data.lievelingsclubs[data.ik], !fav.isEmpty {
                    Button(fav) {
                        chipTik += 1
                        vensters.club(fav)
                    }
                    .font(.subheadline)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                }
                Button("Klassement") {
                    chipTik += 1
                    nav.tab = .stand
                }
                .font(.subheadline)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                Button("Competitie") {
                    chipTik += 1
                    nav.tab = .competitie
                }
                .font(.subheadline)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var deelnemersSectie: some View {
        if data.geladen {
            let rijen = data.stand(tot: data.laatsteAfgeslotenRonde(), extras: true)
            if !rijen.isEmpty {
                Section("Deelnemers") {
                    ForEach(rijen) { x in
                        deelnemerRij(x.p, plek: x.rank, punten: x.pts)
                    }
                }
            }
        } else if !data.spelers.isEmpty {
            Section("Deelnemers") {
                ForEach(data.spelers, id: \.self) { p in
                    deelnemerRij(p, plek: nil, punten: nil)
                }
            }
        }
    }

    // MARK: - Zoekresultaten

    @ViewBuilder
    private func resultatenInhoud(_ schoon: String) -> some View {
        let uit = data.zoek(schoon)
        if uit.isLeeg {
            ContentUnavailableView.search(text: zoek)
                .listRowBackground(Color.clear)
        } else {
            if !uit.deelnemers.isEmpty {
                Section("Deelnemers") {
                    ForEach(uit.deelnemers, id: \.self) { p in
                        let rij = data.standVan(p)
                        deelnemerRij(p, plek: rij?.rank, punten: rij?.pts)
                    }
                }
            }
            if !uit.clubs.isEmpty {
                Section("Clubs") {
                    ForEach(uit.clubs, id: \.self) { c in
                        Button { vensters.club(c) } label: {
                            HStack(spacing: 10) {
                                ClubNaam(club: c, maat: 24)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            }
            if !uit.spelers.isEmpty {
                Section("Voetballers") {
                    ForEach(uit.spelers) { s in
                        Button { vensters.speler(s.club, s.naam) } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.naam).font(.subheadline.weight(.semibold))
                                    HStack(spacing: 5) {
                                        ClubLogo(club: s.club, maat: 14)
                                        Text(s.club).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            }
            if !uit.wedstrijden.isEmpty {
                Section("Wedstrijden") {
                    ForEach(uit.wedstrijden) { t in
                        wedstrijdRij(t)
                    }
                }
            }
        }
    }

    // MARK: - Rijen

    private func deelnemerRij(_ p: String, plek: Int?, punten: Int?) -> some View {
        let weergave = data.naam(p)
        return Button { vensters.deelnemer?(p) } label: {
            HStack(spacing: 10) {
                Letter(speler: p, maat: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p == data.ik ? "\(weergave) (jij)" : weergave)
                        .font(.subheadline.weight(.semibold))
                    if weergave != p {
                        Text(p).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                if let plek, let punten {
                    Text("\(plek)e · \(punten) pt")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
        }
    }

    private func topscorerRij(_ t: PouleData.Topscorer) -> some View {
        Button { vensters.speler(t.club, t.naam) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.naam).font(.subheadline.weight(.semibold))
                    HStack(spacing: 5) {
                        ClubLogo(club: t.club, maat: 14)
                        Text(t.club).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text("\(t.goals)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
        }
    }

    private func wedstrijdRij(_ t: WedstrijdTreffer) -> some View {
        let uitslag = parseScore(t.m.result)
        let live = data.live(t.r, t.m)
        return Button { nav.openRonde(t.r) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(t.m.home) – \(t.m.away)")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("Ronde \(t.r) · \(Tijd.datumKort(t.m.date))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if let uitslag {
                    Text("\(uitslag.0)–\(uitslag.1)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                } else if let live {
                    Text(live.score.replacingOccurrences(of: "-", with: "–"))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.red)
                } else {
                    Text(t.m.time.isEmpty ? Tijd.standaardAftrap : t.m.time)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
        }
    }
}
