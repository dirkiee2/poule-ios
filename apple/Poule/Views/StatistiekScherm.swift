import Charts
import SwiftUI

/// Stand → Statistieken (verloop + tabel per speler) en Weetjes (`vStats` in de webapp).
/// Effen kaarten in de inhoudslaag.
struct StatistiekenDeel: View {
    @Environment(PouleData.self) private var data
    @State private var modus: GrafiekModus = .plek
    @State private var aan: Set<String> = []

    enum GrafiekModus: Hashable { case plek, punten }

    var body: some View {
        let st = data.statistieken()
        if st.aantal == 0 {
            Kaart { Text("Nog geen uitslagen, dus nog geen statistieken.").foregroundStyle(.secondary) }
        } else {
            let volgorde = data.stand(tot: 99, extras: false).map(\.p)
            let gekozen = aan.isEmpty ? Set([data.spelers.contains(data.ik) ? data.ik : (volgorde.first ?? "")]) : aan
            Kaart {
                Bovenkop(tekst: "Verloop")
                Text(modus == .plek ? "Positie per ronde" : "Punten per ronde")
                    .font(.title2.weight(.bold))
                Picker("Grafiek", selection: $modus) {
                    Text("Positie").tag(GrafiekModus.plek)
                    Text("Punten").tag(GrafiekModus.punten)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .padding(.vertical, 4)
                SpelerKeuzes(volgorde: volgorde, gekozen: gekozen) { p in
                    var s = gekozen
                    if s.contains(p) { if s.count > 1 { s.remove(p) } } else { s.insert(p) }
                    aan = s
                }
                VerloopGrafiek(modus: modus, gekozen: gekozen, volgorde: volgorde)
            }
            Kaart {
                Text("Per speler").font(.title3.weight(.bold))
                Text("Alleen bevestigde uitslagen.").font(.caption).foregroundStyle(.secondary)
                SpelerTabel(st: st, volgorde: volgorde)
            }
        }
    }
}

/// Vaste kleur per deelnemer (`pcol`), in licht en donker goed te zien.
func spelerKleur(_ p: String, _ spelers: [String]) -> Color {
    let kleuren: [Color] = [.blue, .orange, .green, .yellow, .pink, Color(red: 0, green: 0.5, blue: 0), .indigo, .red]
    let i = spelers.firstIndex(of: p) ?? 0
    return kleuren[i % kleuren.count]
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
                    let on = gekozen.contains(p)
                    Button { wissel(p) } label: {
                        HStack(spacing: 6) {
                            Circle().fill(spelerKleur(p, data.spelers).opacity(on ? 1 : 0.35)).frame(width: 9, height: 9)
                            Text(p == data.ik ? "Jij" : data.naam(p))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(on ? Color.primary : Color.secondary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.kaart, in: .capsule)
                        .overlay { Capsule().strokeBorder(on ? Color.primary : Color.lijn, lineWidth: on ? 1.5 : 1) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

private struct VerloopGrafiek: View {
    @Environment(PouleData.self) private var data
    let modus: StatistiekenDeel.GrafiekModus
    let gekozen: Set<String>
    let volgorde: [String]

    var body: some View {
        let punten = data.verloop()
        let rondes = Set(punten.map(\.r)).sorted()
        if rondes.count < 2 {
            Text("De grafiek verschijnt zodra er twee rondes gespeeld zijn.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            // eerst de uitgezette spelers (grijs), dan de gekozen erbovenop
            let lijst = punten.sorted { a, b in (gekozen.contains(a.p) ? 1 : 0) < (gekozen.contains(b.p) ? 1 : 0) }
            Chart(lijst) { x in
                if gekozen.contains(x.p) {
                    LineMark(x: .value("Ronde", x.r), y: .value(modus == .plek ? "Positie" : "Punten", waarde(x)),
                             series: .value("Speler", x.p))
                        .foregroundStyle(by: .value("Speler", x.p))
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        .interpolationMethod(.linear)
                } else {
                    // de anderen grijs op de achtergrond, zoals in de webapp
                    LineMark(x: .value("Ronde", x.r), y: .value(modus == .plek ? "Positie" : "Punten", waarde(x)),
                             series: .value("Speler", x.p))
                        .foregroundStyle(Color.gray.opacity(0.3))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .interpolationMethod(.linear)
                }
                if gekozen.contains(x.p) {
                    PointMark(x: .value("Ronde", x.r), y: .value(modus == .plek ? "Positie" : "Punten", waarde(x)))
                        .foregroundStyle(by: .value("Speler", x.p))
                        .symbolSize(30)
                }
            }
            .chartForegroundStyleScale(domain: data.spelers, range: data.spelers.map { spelerKleur($0, data.spelers) })
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: rondes) { v in
                    AxisGridLine()
                    AxisValueLabel(anchor: .top, collisionResolution: .disabled) { if let r = v.as(Int.self) { Text("R\(r)") } }
                }
            }
            .chartYAxis {
                if modus == .plek {
                    AxisMarks(position: .leading, values: plekWaarden) { v in
                        AxisGridLine()
                        AxisValueLabel { if let n = v.as(Int.self) { Text("\(-n)") } }
                    }
                } else {
                    AxisMarks(position: .leading)
                }
            }
            .chartXScale(domain: (rondes.first ?? 0)...(rondes.last ?? 1), range: .plotDimension(padding: 14))
            .chartYScale(domain: modus == .plek ? plekDomein : puntDomein(punten), range: .plotDimension(padding: 6))
            .frame(height: 260)
            .accessibilityLabel(modus == .plek ? "Grafiek van de positie per ronde" : "Grafiek van de punten per ronde")
        }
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

    private let kolommen: [(String, CGFloat)] = [("Exact", 46), ("Toto", 46), ("WvdD", 46), ("Solo", 40),
                                                  ("Beste", 58), ("Slechtste", 66), ("Gelijk", 46), ("Goals/vsp", 70)]

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Speler").gridColumnAlignment(.leading)
                    ForEach(Array(kolommen.enumerated()), id: \.offset) { _, k in
                        Text(k.0).frame(minWidth: k.1, alignment: .trailing)
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(volgorde, id: \.self) { p in
                    rij(p, st.spelers[p] ?? PouleData.SpelerStat())
                }
            }
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
    }

    private func rij(_ p: String, _ q: PouleData.SpelerStat) -> some View {
        let ik = p == data.ik
        let cellen: [String] = [
            "\(q.exact)", "\(q.totoProcent)%", "\(q.wvdd)", "\(q.solo)",
            q.beste.map { "\($0.v) · R\($0.r)" } ?? "–",
            q.slechtste.map { "\($0.v) · R\($0.r)" } ?? "–",
            "\(q.gelijk)", q.n > 0 ? komma(Double(q.goals) / Double(q.n)) : "–",
        ]
        return GridRow {
            Text(ik ? "Jij" : data.naam(p))
                .font(.subheadline.weight(ik ? .bold : .semibold))
                .lineLimit(1)
            ForEach(Array(cellen.enumerated()), id: \.offset) { _, c in
                Text(c).font(.subheadline.monospacedDigit())
            }
        }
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
    let w: PouleData.Weetje

    var body: some View {
        Button { nav.openDeelnemer(w.p) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(w.titel.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                Text(w.p == data.ik ? "Jij" : data.naam(w.p))
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(w.tekst)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
            .padding(16)
            .kaartStijl()
        }
        .buttonStyle(.plain)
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
