import Charts
import SwiftUI

/// Stand → Statistieken (verloop + tabel per speler) en Weetjes (`vStats` in de webapp).
/// Effen kaarten in de inhoudslaag.
struct StatistiekenDeel: View {
    @Environment(PouleData.self) private var data
    @State private var modus: GrafiekModus = .plek
    @State private var aan: Set<String> = []
    @State private var gekozenRonde: Int?

    enum GrafiekModus: Hashable { case plek, punten }

    var body: some View {
        let st = data.statistieken()
        if st.aantal == 0 {
            Kaart { Text("Nog geen uitslagen, dus nog geen statistieken.").foregroundStyle(.secondary) }
        } else {
            let volgorde = data.stand(tot: 99, extras: false).map(\.p)
            let chipVolgorde: [String] = data.spelers.contains(data.ik)
                ? [data.ik] + volgorde.filter { $0 != data.ik }
                : volgorde
            let gekozen = aan.isEmpty ? Set([data.spelers.contains(data.ik) ? data.ik : (volgorde.first ?? "")]) : aan
            Kaart {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Bovenkop(tekst: "Verloop")
                        Text(modus == .plek ? "Positie per ronde" : "Punten per ronde")
                            .font(.title2.weight(.bold))
                    }
                    Spacer(minLength: 8)
                    Picker("Grafiek", selection: $modus) {
                        Text("Positie").tag(GrafiekModus.plek)
                        Text("Punten").tag(GrafiekModus.punten)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .fixedSize()
                }
                SpelerKeuzes(volgorde: chipVolgorde, gekozen: gekozen) { p in
                    var s = gekozen
                    if s.contains(p) { if s.count > 1 { s.remove(p) } } else { s.insert(p) }
                    aan = s
                }
                VerloopGrafiek(modus: modus, gekozen: gekozen, volgorde: chipVolgorde, gekozenRonde: $gekozenRonde)
            }
            Kaart {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Per speler").font(.title3.weight(.bold))
                        Text("Alleen bevestigde uitslagen.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Veeg →")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                SpelerTabel(st: st, volgorde: volgorde)
            }
        }
    }
}

private struct SpelerKeuzes: View {
    @Environment(PouleData.self) private var data
    let volgorde: [String]
    let gekozen: Set<String>
    let wissel: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(volgorde, id: \.self) { p in
                    SpelerChip(
                        naam: p == data.ik ? "Jij" : data.naam(p),
                        kleur: spelerKleur(p, data.spelers),
                        aan: gekozen.contains(p)
                    ) {
                        wissel(p)
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

private struct VerloopGrafiek: View {
    @Environment(PouleData.self) private var data
    let modus: StatistiekenDeel.GrafiekModus
    let gekozen: Set<String>
    let volgorde: [String]
    @Binding var gekozenRonde: Int?
    @State private var sleepRonde: Int?

    var body: some View {
        let punten = data.verloop()
        let rondes = Set(punten.map(\.r)).sorted()
        if rondes.count < 2 {
            Text("De grafiek verschijnt zodra er twee rondes gespeeld zijn.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            let actief: Int? = (sleepRonde ?? gekozenRonde).flatMap { dichtstbij($0, in: rondes) }
            let lijst = punten.sorted { a, b in (gekozen.contains(a.p) ? 1 : 0) < (gekozen.contains(b.p) ? 1 : 0) }
            let uitgelicht = punten.filter { gekozen.contains($0.p) }
            let achtergrond = punten.filter { !gekozen.contains($0.p) }
            let toonVlak = modus == .punten && gekozen.count == 1
            let xLabels = asRondes(rondes)

            VStack(alignment: .leading, spacing: 8) {
                leesBalk(actief: actief, punten: punten, laatste: rondes.last ?? 1)
                Chart {
                    achtergrondLijnen(achtergrond)
                    if toonVlak {
                        vlakOnder(uitgelicht)
                    }
                    gekozenLijnen(uitgelicht, actief: actief)
                    if let actief {
                        RuleMark(x: .value("Gekozen", actief))
                            .foregroundStyle(Color.secondary.opacity(0.45))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .chartForegroundStyleScale(domain: data.spelers, range: data.spelers.map { spelerKleur($0, data.spelers) })
                .chartLegend(.hidden)
                .chartXAxis {
                    AxisMarks(values: xLabels) { v in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Color.secondary.opacity(0.18))
                        AxisValueLabel(anchor: .top, collisionResolution: .disabled) {
                            if let r = v.as(Int.self) { Text("R\(r)").font(.caption2) }
                        }
                    }
                }
                .chartYAxis {
                    if modus == .plek {
                        AxisMarks(position: .leading, values: plekWaarden) { v in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.secondary.opacity(0.22))
                            AxisValueLabel { if let n = v.as(Int.self) { Text("\(-n)").font(.caption2) } }
                        }
                    } else {
                        AxisMarks(position: .leading) { v in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                .foregroundStyle(Color.secondary.opacity(0.22))
                            AxisValueLabel { if let n = v.as(Int.self) { Text("\(n)").font(.caption2) } }
                        }
                    }
                }
                .chartXScale(domain: (rondes.first ?? 0)...(rondes.last ?? 1), range: .plotDimension(padding: 14))
                .chartYScale(domain: modus == .plek ? plekDomein : puntDomein(lijst), range: .plotDimension(padding: 8))
                .chartXSelection(value: $sleepRonde)
                .frame(height: 250)
                .animation(.snappy(duration: 0.25), value: modus)
                .animation(.snappy(duration: 0.25), value: gekozen)
                .onChange(of: sleepRonde) { _, nieuw in
                    if let nieuw, let r = dichtstbij(nieuw, in: rondes) {
                        gekozenRonde = r
                    }
                }
                .sensoryFeedback(.selection, trigger: actief)
                .accessibilityLabel(modus == .plek ? "Grafiek van de positie per ronde" : "Grafiek van de punten per ronde")
            }
        }
    }

    @ChartContentBuilder
    private func achtergrondLijnen(_ punten: [PouleData.VerloopPunt]) -> some ChartContent {
        let methode: InterpolationMethod = modus == .plek ? .linear : .monotone
        ForEach(punten) { x in
            LineMark(x: .value("Ronde", x.r), y: .value(modus == .plek ? "Positie" : "Punten", waarde(x)),
                     series: .value("Speler", x.p))
                .foregroundStyle(Color.gray.opacity(0.24))
                .lineStyle(StrokeStyle(lineWidth: 1))
                .interpolationMethod(methode)
        }
    }

    @ChartContentBuilder
    private func vlakOnder(_ punten: [PouleData.VerloopPunt]) -> some ChartContent {
        if let eerste = punten.first {
            let k = spelerKleur(eerste.p, data.spelers)
            ForEach(punten) { x in
                AreaMark(x: .value("Ronde", x.r), y: .value("Punten", waarde(x)))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(
                        LinearGradient(colors: [k.opacity(0.22), k.opacity(0.0)],
                                       startPoint: .top, endPoint: .bottom)
                    )
            }
        }
    }

    @ChartContentBuilder
    private func gekozenLijnen(_ punten: [PouleData.VerloopPunt], actief: Int?) -> some ChartContent {
        // Posities blijven rechte lijnen (discrete momentopnames per ronde); punten mogen vloeiend meebewegen.
        let methode: InterpolationMethod = modus == .plek ? .linear : .monotone
        ForEach(punten) { x in
            LineMark(x: .value("Ronde", x.r), y: .value(modus == .plek ? "Positie" : "Punten", waarde(x)),
                     series: .value("Speler", x.p))
                .foregroundStyle(by: .value("Speler", x.p))
                .lineStyle(StrokeStyle(lineWidth: x.p == data.ik ? 3 : 2.2))
                .interpolationMethod(methode)
            PointMark(x: .value("Ronde", x.r), y: .value(modus == .plek ? "Positie" : "Punten", waarde(x)))
                .foregroundStyle(by: .value("Speler", x.p))
                .symbolSize(x.r == actief ? 70 : (x.p == data.ik ? 34 : 24))
        }
    }

    private struct LeesWaarde: Identifiable {
        let id: String
        let pt: PouleData.VerloopPunt
    }

    @ViewBuilder
    private func leesBalk(actief: Int?, punten: [PouleData.VerloopPunt], laatste: Int) -> some View {
        let toonRonde = actief ?? laatste
        let waarden: [LeesWaarde] = volgorde.filter { gekozen.contains($0) }.compactMap { p in
            guard let pt = punten.first(where: { $0.r == toonRonde && $0.p == p }) else { return nil }
            return LeesWaarde(id: p, pt: pt)
        }
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(actief == nil ? "Stand na ronde \(toonRonde)" : "Ronde \(toonRonde)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(actief == nil ? Color.secondary : Color.primary)
                Spacer()
                if actief != nil {
                    Button("Laatste") { gekozenRonde = nil }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                } else {
                    Text("Sleep voor details")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            if !waarden.isEmpty {
                FlowRegels(ruimte: 10) {
                    ForEach(waarden) { item in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(spelerKleur(item.id, data.spelers))
                                .frame(width: 7, height: 7)
                            Text(item.id == data.ik ? "Jij" : data.naam(item.id))
                                .font(.caption.weight(.semibold))
                            Text(modus == .plek ? "\(item.pt.plek)e" : "\(item.pt.pts) pt")
                                .font(.cijfer(.caption, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
    }

    private func dichtstbij(_ r: Int, in rondes: [Int]) -> Int? {
        rondes.min { abs($0 - r) < abs($1 - r) }
    }

    /// Hooguit 7 rondelabels op de X-as, zodat ze ook later in het seizoen nooit op elkaar botsen.
    private func asRondes(_ rondes: [Int]) -> [Int] {
        guard rondes.count > 7 else { return rondes }
        let stap = max(1, Int((Double(rondes.count - 1) / 5.0).rounded()))
        var uit = stride(from: 0, to: rondes.count, by: stap).map { rondes[$0] }
        if let laatste = rondes.last, uit.last != laatste { uit.append(laatste) }
        return uit
    }

    /// Positie 1 bovenaan: we tekenen min de positie en zetten het minteken weer weg in de labels.
    private var plekDomein: ClosedRange<Int> { -max(data.spelers.count, 2)...(-1) }
    private var plekWaarden: [Int] { (1...max(data.spelers.count, 1)).map { -$0 } }

    private func puntDomein(_ p: [PouleData.VerloopPunt]) -> ClosedRange<Int> {
        0...max(p.map(\.pts).max() ?? 1, 1)
    }

    private func waarde(_ x: PouleData.VerloopPunt) -> Int {
        modus == .plek ? -x.plek : x.pts
    }
}

private struct SpelerTabel: View {
    @Environment(PouleData.self) private var data
    let st: PouleData.Statistieken
    let volgorde: [String]
    @ScaledMetric(relativeTo: .subheadline) private var rijHoogte: CGFloat = 32
    @ScaledMetric(relativeTo: .caption) private var kopHoogte: CGFloat = 24

    private let kolommen: [(String, CGFloat)] = [("Exact", 48), ("Toto", 48), ("WvdD", 48), ("Solo", 42),
                                                  ("Beste", 64), ("Slechtste", 68), ("Gelijk", 48), ("Goals/vsp", 72)]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Vastgezette spelerskolom links met exact dezelfde meeschalende rijhoogte als de cijferkolommen rechts.
            VStack(alignment: .leading, spacing: 0) {
                Text("Speler")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: kopHoogte, maxHeight: kopHoogte, alignment: .leading)
                Divider()
                ForEach(volgorde, id: \.self) { p in
                    let ik = p == data.ik
                    Text(ik ? "Jij" : data.naam(p))
                        .font(.subheadline.weight(ik ? .bold : .semibold))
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
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        ForEach(Array(kolommen.enumerated()), id: \.offset) { _, k in
                            Text(k.0)
                                .frame(width: k.1, alignment: .trailing)
                                .lineLimit(1)
                        }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 8)
                    .padding(.trailing, 6)
                    .frame(minHeight: kopHoogte, maxHeight: kopHoogte)
                    Divider()
                    ForEach(volgorde, id: \.self) { p in
                        rij(p, st.spelers[p] ?? PouleData.SpelerStat())
                    }
                }
            }
            .scrollIndicators(.hidden)
            .clipped()
        }
        .padding(.vertical, 4)
    }

    private func rij(_ p: String, _ q: PouleData.SpelerStat) -> some View {
        let ik = p == data.ik
        let cellen: [String] = [
            "\(q.exact)", "\(q.totoProcent)%", "\(q.wvdd)", "\(q.solo)",
            q.beste.map { "\($0.v) · R\($0.r)" } ?? "–",
            q.slechtste.map { "\($0.v) · R\($0.r)" } ?? "–",
            "\(q.gelijk)", q.n > 0 ? komma(Double(q.goals) / Double(q.n)) : "–",
        ]
        return HStack(spacing: 10) {
            ForEach(Array(cellen.enumerated()), id: \.offset) { i, c in
                Text(c)
                    .font(.subheadline.weight(ik ? .semibold : .regular).monospacedDigit())
                    .lineLimit(1)
                    .frame(width: kolommen[i].1, alignment: .trailing)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(minHeight: rijHoogte, maxHeight: rijHoogte)
        .background(
            ik ? Color.pouleZacht : Color.clear,
            in: UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: 8, topTrailingRadius: 8, style: .continuous)
        )
    }
}

// MARK: - Weetjes

struct WeetjesDeel: View {
    @Environment(PouleData.self) private var data

    var body: some View {
        let st = data.statistieken()
        if st.aantal == 0 {
            Kaart { Text("Nog geen uitslagen, dus nog geen weetjes.").foregroundStyle(.secondary) }
        } else {
            let volgorde = data.stand(tot: 99, extras: false).map(\.p)
            Text("Weetjes")
                .font(.title3.weight(.bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            raster(feiten(st))
            GroepKaart(st: st)
            WedstrijdenKaart(st: st)
            raster(data.extraWeetjes())
            GelukKaart(volgorde: volgorde)
                .task(id: data.rondeNummers) {
                    for r in data.rondeNummers where data.wedstrijden(r).contains(where: { parseScore($0.result) != nil }) {
                        data.volgSeizoen(PouleData.verslagId(r))
                    }
                }
            ClubKaart(st: st, volgorde: volgorde)
        }
    }

    private func feiten(_ st: PouleData.Statistieken) -> [PouleData.Weetje] {
        func leider(_ k: (PouleData.SpelerStat) -> Double) -> (String, Double) {
            var beste: (String, Double)?
            for p in data.spelers {
                let v = k(st.spelers[p] ?? PouleData.SpelerStat())
                if beste == nil || v > beste!.1 { beste = (p, v) }
            }
            return beste ?? ("", 0)
        }
        let ex = leider { Double($0.exact) }
        let tt = leider { $0.n > 0 ? Double($0.toto) / Double($0.n) : 0 }
        let so = leider { Double($0.solo) }
        let wv = leider { Double($0.wvdd) }
        // een weetje met 0 (nog niemand) laten we weg
        var uit: [PouleData.Weetje] = []
        if ex.1 > 0 { uit.append(.init(titel: "Het Orakel", p: ex.0, tekst: "\(Int(ex.1)) exacte uitslagen")) }
        if tt.1 > 0 { uit.append(.init(titel: "Toto-koning", p: tt.0, tekst: "\(Int((tt.1 * 100).rounded()))% juiste uitkomst")) }
        if so.1 > 0 { uit.append(.init(titel: "Eigen koers", p: so.0, tekst: "\(Int(so.1))× als enige de juiste uitkomst")) }
        if wv.1 > 0 { uit.append(.init(titel: "WvdD-expert", p: wv.0, tekst: "\(Int(wv.1)) punten uit Wedstrijden van de Dag")) }
        return uit
    }

    private func raster(_ lijst: [PouleData.Weetje]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(lijst) { f in
                WeetjeKaart(w: f)
            }
        }
    }
}

private struct WeetjeKaart: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    @Environment(\.vensters) private var vensters
    let w: PouleData.Weetje

    var body: some View {
        let icoon = symbool(w.titel)
        Button { vensters.deelnemer?(w.p) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: icoon.naam)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(icoon.kleur)
                    Text(w.titel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 7) {
                    Letter(speler: w.p, maat: 24)
                    Text(w.p == data.ik ? "Jij" : data.naam(w.p))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Text(w.tekst)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .padding(14)
            .kaartStijl()
            .contentShape(.rect(cornerRadius: KaartHoek.buiten, style: .continuous))
        }
        .buttonStyle(RijKnopStijl(metVlak: false))
    }

    @MainActor
    private func symbool(_ titel: String) -> (naam: String, kleur: Color) {
        switch titel {
        case "Het Orakel": ("sparkles", PodiumKleur.goud)
        case "Toto-koning": ("crown.fill", .orange)
        case "Eigen koers": ("safari.fill", .blue)
        case "WvdD-expert": ("star.fill", Color.poule)
        case "Optimist": ("sun.max.fill", .orange)
        case "Realist": ("equal.circle.fill", .teal)
        default: ("rosette", Color.poule)
        }
    }
}

private struct GroepKaart: View {
    let st: PouleData.Statistieken

    var body: some View {
        Kaart {
            Text("Groep tegen werkelijkheid").font(.headline)
            HStack(alignment: .top) {
                lijst("Meest voorspeld", st.meestVoorspeld)
                lijst("Meest uitgekomen", st.meestUitgekomen)
            }
            Text("De groep voorspelt in \(pct(st.voorspeldThuis))% van de gevallen thuiswinst; in werkelijkheid won de thuisploeg \(pct(st.echtThuis))% van de wedstrijden.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    private func pct(_ x: Double) -> Int { Int((x * 100).rounded()) }

    private func lijst(_ titel: String, _ l: [(String, Int)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titel).font(.caption).foregroundStyle(.secondary)
            ForEach(Array(l.enumerated()), id: \.offset) { _, x in
                HStack(spacing: 6) {
                    Text(x.0).font(.title3.weight(.bold).monospacedDigit())
                    Text("\(x.1)×").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WedstrijdenKaart: View {
    let st: PouleData.Statistieken

    var body: some View {
        Kaart {
            Text("Moeilijkste en makkelijkste wedstrijd").font(.headline)
            regel("Moeilijkst", st.moeilijkst)
            regel("Makkelijkst", st.makkelijkst)
        }
    }

    @ViewBuilder
    private func regel(_ titel: String, _ x: PouleData.WedstrijdGemiddelde?) -> some View {
        if let x {
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text("\(x.m.home) – \(x.m.away)").font(.subheadline)
                let eenheid = komma(x.gem) == "1,0" ? "punt" : "punten"
                Text("Ronde \(x.r), \(x.m.result) · gemiddeld \(komma(x.gem)) \(eenheid) per speler")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
    }
}

private struct ClubKaart: View {
    @Environment(PouleData.self) private var data
    let st: PouleData.Statistieken
    let volgorde: [String]

    var body: some View {
        Kaart {
            Text("Lievelingsclub en hekelclub").font(.headline)
            Text("Gemiddelde punten per wedstrijd van die club (minimaal 3 wedstrijden).")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(volgorde, id: \.self) { p in
                let q = st.spelers[p] ?? PouleData.SpelerStat()
                VStack(alignment: .leading, spacing: 3) {
                    Text(p == data.ik ? "Jij" : data.naam(p)).font(.subheadline.weight(.semibold))
                    clubRegel("Lieveling", q.lieveling, .green)
                    clubRegel("Hekel", q.hekel, .red)
                }
                .padding(.vertical, 4)
                if p != volgorde.last { Divider() }
            }
        }
    }

    private func clubRegel(_ label: String, _ c: PouleData.ClubGemiddelde?, _ kleur: Color) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(kleur)
                .frame(width: 62, alignment: .leading)
            if let c {
                ClubKnop(club: c.club, maat: 18).font(.subheadline)
            } else {
                Text("–").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if let c {
                Text(komma(c.gem)).font(.subheadline.monospacedDigit())
                Text("gem.").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
