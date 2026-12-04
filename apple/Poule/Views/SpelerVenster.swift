import SwiftUI

/// Venster van een voetballer (`squadPlayerModal` in de webapp): positie, rugnummer, club, plek in de
/// topscorerslijst, wie hem als topscorer koos, en per wedstrijd minuten, doelpunten, assists en kaarten.
/// Systeemvel; de inhoud is effen.
struct SpelerVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let club: String
    let naam: String

    var body: some View {
        let seizoen = data.spelerSeizoen(club, naam)
        let pos = data.spelerPositie(club, naam)
        let keeper = pos.lowercased().hasPrefix("keeper")
        let top = data.topscorers.first { zelfdeNaam($0.naam, naam) }
        // de topscorerslijst van VI.nl is vollediger (ook rondes zonder verslag)
        let goals = max(seizoen.goals, top?.goals ?? 0)
        let assists = max(seizoen.assists, top?.assists ?? 0)
        let nr = seizoen.rijen.reversed().first { !($0.st?.nr ?? "").isEmpty }?.st?.nr ?? ""
        let tips = data.voorspeldDoor(naam)
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Bovenkop(tekst: (pos.isEmpty ? "Speler" : pos) + (nr.isEmpty ? "" : " · rugnummer \(nr)"))
                        Text(naam)
                            .font(.title.weight(.bold))
                            .accessibilityAddTraits(.isHeader)
                        HStack(spacing: 6) {
                            ClubKnop(club: club, maat: 20)
                            if let top {
                                Text("· \(top.plek)e in de topscorerslijst").foregroundStyle(.secondary)
                            }
                        }
                        .font(.subheadline)
                        if !tips.isEmpty {
                            HStack(spacing: 6) {
                                Text("Voorspeld door")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.poule)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.pouleZacht, in: .capsule)
                                ForEach(Array(tips.enumerated()), id: \.element) { i, p in
                                    VensterKnop(actie: { $0.deelnemer?(p) }) {
                                        Text(data.naam(p) + (i < tips.count - 1 ? "," : ""))
                                            .font(.subheadline)
                                            .foregroundStyle(.primary)
                                    }
                                }
                            }
                        }
                        HStack(spacing: 10) {
                            if keeper {
                                Tegel(waarde: "\(seizoen.deNul)", onder: "de nul gehouden")
                            } else {
                                Tegel(waarde: "\(goals) / \(assists)", onder: "goals / assists")
                            }
                            Tegel(waarde: "\(seizoen.gespeeld)",
                                  onder: (seizoen.gespeeld == 1 ? "wedstrijd" : "wedstrijden")
                                    + (seizoen.opstellingen > 0 ? " · \(seizoen.basis)× basis" : ""))
                            kaartTegel(seizoen)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)

                    let rijen = Array(seizoen.rijen.reversed())
                    if rijen.isEmpty {
                        Text("Nog geen uitslagen.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 24)
                    } else {
                        Kaart {
                            ForEach(Array(rijen.enumerated()), id: \.element.id) { i, x in
                                if i > 0 { Divider() }
                                SpelerWedstrijdRegel(club: club, x: x, keeper: keeper)
                            }
                        }
                    }
                    if let top, top.goals > seizoen.goals {
                        let n = top.goals - seizoen.goals
                        voet("Van \(n == 1 ? "1 goal" : "\(n) goals") is de wedstrijd niet bekend (geen wedstrijdverslag).")
                    }
                    voet("Uit de opstellingen en wedstrijdverslagen van VI.nl (of Flashscore als VI.nl er geen heeft)."
                         + (seizoen.bekend > seizoen.opstellingen
                            ? " Bij wedstrijden zonder opstelling tellen minuten alleen als de speler scoorde, een assist of kaart kreeg of gewisseld werd."
                            : ""))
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
            .vensterLaag()
        }
        .task {
            for r in data.rondeNummers where data.rondeHeeftUitslag(r) { data.volgSeizoen(PouleData.verslagId(r)) }
        }
    }

    private func kaartTegel(_ s: PouleData.SpelerSeizoen) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Kaartje(kleur: .geelKaart)
                Text("\(s.geel)")
                Kaartje(kleur: .roodKaart).padding(.leading, 4)
                Text("\(s.rood)")
            }
            .font(.title3.weight(.bold).monospacedDigit())
            Text("kaarten").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .kaartStijl(hoek: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(s.geel) gele en \(s.rood) rode kaarten")
    }

    private func voet(_ t: String) -> some View {
        Text(t)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Eén wedstrijd in het spelersvenster (`shMatch` met chips): uitslag, W/G/V en wat de speler deed.
private struct SpelerWedstrijdRegel: View {
    @Environment(PouleData.self) private var data
    let club: String
    let x: PouleData.SpelerSeizoen.Rij
    let keeper: Bool

    var body: some View {
        let s = parseScore(x.m.result) ?? (0, 0)
        let thuis = x.m.home == club
        Button { data.volgSeizoen(PouleData.verslagId(x.r)); verslag = true } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Ronde \(x.r) · " + Tijd.datumKort(x.m.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        ClubKnop(club: x.m.home, maat: 20, knop: x.m.home != club).fontWeight(x.m.home == club ? .bold : .regular)
                        ClubKnop(club: x.m.away, maat: 20, knop: x.m.away != club).fontWeight(x.m.away == club ? .bold : .regular)
                    }
                    .font(.subheadline)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(s.0)–\(s.1)").font(.title2.weight(.bold).monospacedDigit())
                        Uitkomst(voor: thuis ? s.0 : s.1, tegen: thuis ? s.1 : s.0)
                    }
                }
                chips
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $verslag) { VerslagVenster(r: x.r, mid: x.m.id) }
    }

    @State private var verslag = false

    @ViewBuilder
    private var chips: some View {
        HStack(spacing: 4) {
            if let st = x.st {
                if !st.gespeeld {
                    chip { Text(st.opstelling ? (st.bank ? "bank" : "niet gespeeld") : "–") }.foregroundStyle(.secondary)
                } else {
                    chip { Text("\(st.minuten)'") }
                    if st.erin != nil { chip { Text("▲") }.foregroundStyle(Color(red: 0.08, green: 0.48, blue: 0.26)) }
                    if st.eruit != nil { chip { Text("▼") }.foregroundStyle(Color(red: 0.78, green: 0.16, blue: 0.16)) }
                    if st.goals > 0 {
                        chip {
                            Image(systemName: "soccerball")
                            if st.goals > 1 { Text("\(st.goals)") }
                        }
                    }
                    if st.assists > 0 { chip { Text("A" + (st.assists > 1 ? "\(st.assists)" : "")) } }
                    if st.geel > 0 { chip { Kaartje(kleur: .geelKaart, klein: true) } }
                    if st.rood > 0 { chip { Kaartje(kleur: .roodKaart, klein: true) } }
                    if keeper && st.deNul { chip { Text("de nul") }.foregroundStyle(.green) }
                }
            } else {
                chip { Text("geen verslag") }.foregroundStyle(.secondary)
            }
        }
    }

    private func chip<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 2) { c() }
            .font(.caption.weight(.bold).monospacedDigit())
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Color.vlak, in: .capsule)
            .overlay { Capsule().strokeBorder(Color.lijn, lineWidth: 1) }
    }
}
