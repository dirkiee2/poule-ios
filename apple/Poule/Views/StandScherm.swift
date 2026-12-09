import SwiftUI

/// Tabblad Stand, deel Klassement (`vKlassement` in de webapp).
/// Loopt er een ronde, dan kies je tussen Live (zoals het nu staat) en Officieel.
/// Inhoudslaag: effen kaarten. De keuze Live/Officieel is een gewone systeemknop (segmenten).
struct StandScherm: View {
    @Environment(PouleData.self) private var data
    /// `-pouleStand officieel` voor de schermafbeeldingen.
    @State private var modus: Modus = UserDefaults.standard.string(forKey: "pouleStand") == "officieel" ? .officieel : .live
    /// Eerdere stand bekijken ("Zo stond het na ronde 5"); nil = de huidige.
    @State private var tot: Int?

    enum Modus: Hashable { case live, officieel }
    enum Deel: String, Hashable { case klassement, statistieken, weetjes }
    /// `-pouleStandDeel statistieken|weetjes` voor de schermafbeeldingen.
    @State private var deel: Deel = Deel(rawValue: UserDefaults.standard.string(forKey: "pouleStandDeel") ?? "") ?? .klassement

    var body: some View {
        let laatste = data.laatsteAfgeslotenRonde()
        let bezig = tot == nil ? data.rondesBezig() : []
        let toonLive = !bezig.isEmpty && modus == .live
        ScrollView {
            VStack(spacing: 14) {
                if !data.geladen {
                    LaadSkelet(kaarten: 2)
                } else {
                    Picker("Onderdeel", selection: $deel) {
                        Text("Klassement").tag(Deel.klassement)
                        Text("Statistieken").tag(Deel.statistieken)
                        Text("Weetjes").tag(Deel.weetjes)
                    }
                    .pickerStyle(.segmented)
                    switch deel {
                    case .klassement: klassement(laatste: laatste, bezig: bezig, toonLive: toonLive)
                    case .statistieken:
                        ForEach(["eind", "half"], id: \.self) { k in
                            if let pz = data.prijzen(k) { PrijzenKaart(prijzen: pz) }
                        }
                        StatistiekenDeel()
                            .task {
                                data.volgSeizoen(PouleData.prijzenId("half"))
                                data.volgSeizoen(PouleData.prijzenId("eind"))
                            }
                    case .weetjes: WeetjesDeel()
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .pouleAchtergrond()
        .navigationTitle("Stand")
        .animation(.snappy(duration: 0.25), value: modus)
        .animation(.snappy(duration: 0.25), value: deel)
        .sensoryFeedback(.selection, trigger: modus)
        .sensoryFeedback(.selection, trigger: deel)
    }

    @ViewBuilder
    private func klassement(laatste: Int, bezig: [Int], toonLive: Bool) -> some View {
        if toonLive {
            LiveStandKaart(bezig: bezig, laatste: laatste, modus: $modus)
        } else {
            OfficieleStandKaart(laatste: laatste, tot: $tot, bezig: bezig, modus: $modus)
        }
        MedailleUitleg()
        PuntenPerRonde(tot: tot ?? laatste)
        if tot == nil, let w = data.watAls() {
            WatAlsKaart(w: w)
        }
    }
}

/// Compacte wissel tussen Live/Tussenstand en Officieel in de kop van de klassementskaart (geen dubbele balk erboven).
private struct StandModusWissel: View {
    @Binding var modus: StandScherm.Modus
    let liveLabel: String

    var body: some View {
        Picker("Welke stand", selection: $modus) {
            Text(liveLabel).tag(StandScherm.Modus.live)
            Text("Officieel").tag(StandScherm.Modus.officieel)
        }
        .pickerStyle(.segmented)
        .controlSize(.small)
        .fixedSize()
    }
}

// MARK: - Live / tussenstand

private struct LiveStandKaart: View {
    @Environment(PouleData.self) private var data
    let bezig: [Int]
    let laatste: Int
    @Binding var modus: StandScherm.Modus

    var body: some View {
        let live = data.ietsLive()
        let officieel = data.stand(tot: laatste, extras: true)
        let plekNu = Dictionary(uniqueKeysWithValues: officieel.map { ($0.p, $0.rank) })
        let rijen = data.stand(tot: 99, extras: true, live: true)
        let rondes = bezig.map(String.init).joined(separator: ", ")
        let kopTitel = live ? "Als het zo blijft" : "Tussenstand ronde \(rondes)"
        let liveLabel = live ? "Live" : "Tussenstand"
        Kaart {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    Text(kopTitel).font(.headline).lineLimit(1)
                    Spacer(minLength: 4)
                    StandModusWissel(modus: $modus, liveLabel: liveLabel)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(kopTitel).font(.headline)
                    StandModusWissel(modus: $modus, liveLabel: liveLabel)
                }
            }
            Text(uitleg(live: live, rondes: rondes))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.bottom, 6)
            StandKop(kolommen: ["R" + bezig.map(String.init).joined(separator: "+R")])
            ForEach(Array(rijen.enumerated()), id: \.element.id) { i, x in
                if i > 0 && x.p != data.ik && rijen[i - 1].p != data.ik {
                    Divider().padding(.leading, 32)
                }
                StandRegel(rij: x, verschil: (plekNu[x.p] ?? x.rank) - x.rank, toonVerschil: true,
                           kolommen: ["+\(livePunten(x.p))"])
            }
        }
    }
}

extension LiveStandKaart {
    private func livePunten(_ p: String) -> Int {
        var t = 0
        for r in bezig { t += data.rondePunten(r, p, live: true) }
        return t
    }

    private func uitleg(live: Bool, rondes: String) -> String {
        let met: String = live ? "de live standen en " : ""
        let na: String = laatste == 0 ? "–" : String(laatste)
        return "Met \(met)de uitslagen van ronde \(rondes) die er al zijn. Pijltjes: verschil met de officiële stand na ronde \(na)."
    }
}

// MARK: - Officiële stand

private struct OfficieleStandKaart: View {
    @Environment(PouleData.self) private var data
    let laatste: Int
    @Binding var tot: Int?
    let bezig: [Int]
    @Binding var modus: StandScherm.Modus

    var body: some View {
        let eerder = tot.flatMap { $0 < laatste ? $0 : nil }
        let na = eerder ?? laatste
        let metExtras = eerder == nil && data.heeftExtraPunten
        let rijen = data.stand(tot: na, extras: eerder == nil)
        let vorige = Dictionary(uniqueKeysWithValues: data.stand(tot: na - 1, extras: false).map { ($0.p, $0.rank) })
        let liveLabel = data.ietsLive() ? "Live" : "Tussenstand"
        Kaart {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    rondeKop(na: na)
                    Spacer(minLength: 4)
                    rechtsKop(eerder: eerder, liveLabel: liveLabel)
                }
                VStack(alignment: .leading, spacing: 8) {
                    rondeKop(na: na)
                    rechtsKop(eerder: eerder, liveLabel: liveLabel)
                }
            }
            if let uitleg = uitleg(eerder: eerder, na: na) {
                Text(uitleg)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer().frame(height: 6)
            StandKop(kolommen: kopjes(na: na, metExtras: metExtras))
            ForEach(Array(rijen.enumerated()), id: \.element.id) { i, x in
                if i > 0 && x.p != data.ik && rijen[i - 1].p != data.ik {
                    Divider().padding(.leading, 32)
                }
                StandRegel(rij: x, verschil: (vorige[x.p] ?? x.rank) - x.rank, toonVerschil: na > 1,
                           kolommen: cellen(x, na: na, metExtras: metExtras))
            }
        }
    }

    @ViewBuilder
    private func rondeKop(na: Int) -> some View {
        if na > 0 {
            Menu {
                ForEach(data.rondeNummers.filter { $0 <= laatste }.reversed(), id: \.self) { r in
                    Button("Na ronde \(r)") { tot = r == laatste ? nil : r }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("Na ronde \(na)").lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                }
                .font(.headline)
            }
            .foregroundStyle(.primary)
        } else {
            Text("Nog geen uitslagen")
                .font(.headline)
        }
    }

    @ViewBuilder
    private func rechtsKop(eerder: Int?, liveLabel: String) -> some View {
        if eerder != nil {
            Button("Huidige stand") { tot = nil }
                .font(.subheadline)
        } else if !bezig.isEmpty {
            StandModusWissel(modus: $modus, liveLabel: liveLabel)
        }
    }

    private func kopjes(na: Int, metExtras: Bool) -> [String] {
        var k: [String] = []
        if na > 0 { k.append("R\(na)") }
        if metExtras { k.append("Extra") }
        return k
    }

    private func cellen(_ x: PouleData.StandRij, na: Int, metExtras: Bool) -> [String] {
        var k: [String] = []
        if na > 0 { k.append("+\(data.rondePunten(na, x.p, live: false))") }
        if metExtras {
            if let ex = x.ex { k.append(String(ex)) } else { k.append("–") }
        }
        return k
    }

    private func uitleg(eerder: Int?, na: Int) -> String? {
        if let eerder { return "Zo stond het na ronde \(eerder)." }
        if na > 0 && data.wedstrijden(na).contains(where: { parseScore($0.result) == nil }) {
            return "Nog niet alle uitslagen van ronde \(na) zijn bekend."
        }
        if !bezig.isEmpty {
            return "Ronde \(bezig.map(String.init).joined(separator: ", ")) telt mee zodra alle uitslagen zijn ingevuld."
        }
        return nil
    }
}

// MARK: - Regels van de tabel

private enum Maat {
    static let plek: CGFloat = 32
    static let verschil: CGFloat = 30
    static let kolom: CGFloat = 44
    static let totaal: CGFloat = 48
}

private struct StandKop: View {
    let kolommen: [String]

    var body: some View {
        HStack(spacing: 6) {
            Text("#").frame(width: Maat.plek, alignment: .leading)
            Spacer().frame(width: Maat.verschil)
            Text("Speler")
            Spacer()
            ForEach(kolommen, id: \.self) { k in
                Text(k).frame(width: Maat.kolom, alignment: .trailing)
            }
            Text("Totaal").frame(width: Maat.totaal + 6, alignment: .trailing)
            Color.clear.frame(width: 7, height: 1)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .foregroundStyle(.secondary)
        .padding(.bottom, 2)
        .accessibilityHidden(true)
    }
}

private struct StandRegel: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    @Environment(\.vensters) private var vensters
    let rij: PouleData.StandRij
    let verschil: Int
    let toonVerschil: Bool
    let kolommen: [String]

    var body: some View {
        let ik = rij.p == data.ik
        Button { vensters.deelnemer?(rij.p) } label: {
            HStack(spacing: 6) {
                Text("\(rij.rank)")
                    .font(.cijfer(.title3))
                    .foregroundStyle(PodiumKleur.voor(rij.rank) ?? Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(width: Maat.plek, alignment: .leading)
                VerschilLabel(verschil: verschil, tonen: toonVerschil)
                    .frame(width: Maat.verschil, alignment: .leading)
                Letter(speler: rij.p)
                Text(data.naam(rij.p))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if rij.medals > 0 {
                    Medaille(aantal: rij.medals)
                }
                Spacer(minLength: 4)
                ForEach(Array(kolommen.enumerated()), id: \.offset) { _, k in
                    Text(k)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: Maat.kolom, alignment: .trailing)
                }
                Text("\(rij.pts)")
                    .font(.cijfer(.title3))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(width: Maat.totaal, alignment: .trailing)
                    .contentTransition(.numericText(value: Double(rij.pts)))
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 6)
            .background(ik ? Color.pouleZacht : .clear, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(RijKnopStijl(metVlak: !ik))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toegankelijk)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { vensters.deelnemer?(rij.p) }
        .contextMenu {
            Button("Bekijk \(ik ? "jezelf" : data.naam(rij.p))", systemImage: "person.crop.circle") { vensters.deelnemer?(rij.p) }
            if !ik {
                Button("Vergelijk met mij", systemImage: "person.2") { nav.openVergelijk(data.startRonde(), data.ik, rij.p) }
            }
        }
    }

    private var toegankelijk: String {
        var t = "Plek \(rij.rank), \(data.naam(rij.p)), \(rij.pts) punten"
        if rij.medals > 0 { t += ", \(rij.medals) \(rij.medals == 1 ? "ronde" : "rondes") gewonnen" }
        if toonVerschil && verschil != 0 { t += verschil > 0 ? ", \(verschil) omhoog" : ", \(-verschil) omlaag" }
        return t
    }
}

private struct VerschilLabel: View {
    let verschil: Int
    let tonen: Bool

    var body: some View {
        if !tonen {
            Text("–").foregroundStyle(.tertiary)
        } else if verschil > 0 {
            Text("▲\(verschil)").foregroundStyle(.green)
        } else if verschil < 0 {
            Text("▼\(-verschil)").foregroundStyle(.red)
        } else {
            Text("=").foregroundStyle(.tertiary)
        }
    }
}

/// Rondje met de profielfoto, of anders de eerste letter in de eigen spelerkleur (`ava` in de webapp).
struct Letter: View {
    @Environment(PouleData.self) private var data
    let speler: String
    var maat: CGFloat = 26

    var body: some View {
        let tint = spelerKleur(speler, data.spelers)
        Group {
            if let img = data.fotoBeeld(speler) {
                Image(uiImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                Text(String(data.naam(speler).prefix(1)).uppercased())
                    .font(.system(size: maat * 0.46, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(tint.opacity(0.18))
            }
        }
        .frame(width: maat, height: maat)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }
}

/// Profielfoto groot (`showFoto`): eerst de kleine, dan de scherpe uit `fotos/<naam>`. Systeemvel.
struct FotoVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let speler: String
    @State private var groot: UIImage?

    var body: some View {
        PouleStapel {
            VStack {
                if let img = groot ?? data.fotoBeeld(speler) {
                    Image(uiImage: img)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 24))
                        .padding()
                        .accessibilityLabel("Profielfoto van \(data.naam(speler))")
                }
                Spacer(minLength: 0)
            }
            .navigationTitle(data.naam(speler))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task(id: speler) { groot = await data.groteFoto(speler) }
    }
}

/// Gouden bolletje met het aantal gewonnen rondes.
struct Medaille: View {
    let aantal: Int

    var body: some View {
        HStack(spacing: 2) {
            Circle()
                .fill(PuntenBol.goud)
                .frame(width: 9, height: 9)
            Text("\(aantal)")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }
}

private struct MedailleUitleg: View {
    @Environment(PouleData.self) private var data

    var body: some View {
        if data.rondeNummers.contains(where: { !data.rondeWinnaars($0).isEmpty }) {
            HStack(spacing: 6) {
                Medaille(aantal: 3)
                Text("= aantal rondes gewonnen (de meeste punten van die ronde).")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Punten per ronde

private struct PuntenPerRonde: View {
    @Environment(PouleData.self) private var data
    let tot: Int
    @ScaledMetric(relativeTo: .subheadline) private var rijHoogte: CGFloat = 32
    @ScaledMetric(relativeTo: .caption) private var kopHoogte: CGFloat = 24

    var body: some View {
        let rondes = data.rondeNummers.filter { $0 <= tot && data.rondeHeeftUitslag($0) }
        if !rondes.isEmpty {
            let volgorde = data.stand(tot: tot, extras: false).map(\.p)
            Kaart {
                HStack {
                    Text("Punten per ronde")
                        .font(.headline)
                    Spacer()
                    if rondes.count > 4 {
                        Text("Veeg ←")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.bottom, 4)
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(" ").font(.caption).frame(height: kopHoogte)
                        ForEach(volgorde, id: \.self) { p in
                            let ik = p == data.ik
                            Text(ik ? "Jij" : data.naam(p))
                                .font(.subheadline.weight(ik ? .semibold : .regular))
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .frame(maxWidth: .infinity, minHeight: rijHoogte, maxHeight: rijHoogte, alignment: .leading)
                                .background(
                                    ik ? Color.pouleZacht : Color.clear,
                                    in: UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8, bottomTrailingRadius: 0, topTrailingRadius: 0, style: .continuous)
                                )
                        }
                    }
                    .frame(width: 96, alignment: .leading)
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(Color.lijn).frame(width: 0.5)
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing: 0) {
                            ForEach(rondes, id: \.self) { r in
                                kolom(r, volgorde, laatste: r == rondes.last)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .defaultScrollAnchor(.trailing)
                    .clipped()
                }
            }
        }
    }

    private func kolom(_ r: Int, _ volgorde: [String], laatste: Bool) -> some View {
        let winnaars = data.rondeWinnaars(r)
        return VStack(spacing: 0) {
            Text("R\(r)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(height: kopHoogte)
            ForEach(volgorde, id: \.self) { p in
                let ik = p == data.ik
                HStack(spacing: 3) {
                    if winnaars.contains(p) {
                        Circle().fill(PuntenBol.goud).frame(width: 7, height: 7)
                    }
                    Text("\(data.rondePunten(r, p, live: false))")
                        .font(.subheadline.weight(ik ? .semibold : .regular).monospacedDigit())
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: rijHoogte, maxHeight: rijHoogte)
                .background(
                    ik ? Color.pouleZacht : Color.clear,
                    in: UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: laatste ? 8 : 0,
                        topTrailingRadius: laatste ? 8 : 0,
                        style: .continuous
                    )
                )
            }
        }
        .frame(width: 48)
    }
}
