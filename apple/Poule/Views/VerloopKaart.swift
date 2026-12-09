import Charts
import SwiftUI

/// Kaart "Verloop van de ronde" (`tlCard` in de webapp): rondepunten of plek per speler door de middag.
/// Effen kaart; de x-as telt de momenten (aftrap, doelpunt, einde), zodat een nacht ertussen geen lege ruimte geeft.
struct VerloopKaart: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    @State private var plekModus = false
    @State private var aan: Set<String>?
    @State private var gekozen: Int?
    @State private var slepen: Int?

    var body: some View {
        let v = data.rondeVerloop(ronde)
        if v.count >= 2 {
            inhoud(v)
                .task(id: ronde) { data.volgSeizoen(PouleData.verslagId(ronde)) }
        }
    }

    @ViewBuilder
    private func inhoud(_ v: [PouleData.VerloopMoment]) -> some View {
        let hl = aan ?? data.verloopStandaard(v)
        let si = min(slepen ?? gekozen ?? v.count - 1, v.count - 1)
        let eind = v.last ?? v[si]
        // Vaste chip-volgorde op basis van het laatste moment van de ronde, zodat chips niet verspringen tijdens het slepen.
        let volgorde = data.spelers.enumerated().sorted { x, y in
            let a = eind.punten[x.element] ?? 0, b = eind.punten[y.element] ?? 0
            return a != b ? a > b : x.offset < y.offset
        }.map(\.element)
        let chipVolgorde: [String] = data.spelers.contains(data.ik)
            ? [data.ik] + volgorde.filter { $0 != data.ik }
            : volgorde
        let wie: String? = hl.contains(data.ik) ? data.ik : volgorde.first { hl.contains($0) }
        Kaart {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ronde \(ronde)").font(.caption).foregroundStyle(.secondary)
                    Text("Verloop van de ronde").font(.headline)
                }
                Spacer()
                Picker("Weergave", selection: $plekModus) {
                    Text("Punten").tag(false)
                    Text("Plek").tag(true)
                }
                .pickerStyle(.segmented)
                .controlSize(.small)
                .fixedSize()
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(chipVolgorde, id: \.self) { p in
                        SpelerChip(
                            naam: p == data.ik ? "Jij" : data.naam(p),
                            kleur: spelerKleur(p, data.spelers),
                            aan: hl.contains(p)
                        ) {
                            var n = hl
                            if hl.contains(p) { n.remove(p) } else { n.insert(p) }
                            aan = n
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            grafiek(v, hl, si, wie: wie)
                .frame(height: 215)
                .padding(.top, 24)
            momentTekst(v, si, wie)
            grootsteMomenten(v, wie)
            DisclosureGroup("Hoe werkt dit?") {
                Text("De app speelt de ronde na met de doelpunten uit het wedstrijdverslag. De tijden zijn geschat (aftrap + minuut, plus een kwartier rust), dus een doelpunt kan een paar minuten verschoven staan. Het laatste punt is altijd de echte stand.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .font(.subheadline)
        }
        .sensoryFeedback(.selection, trigger: plekModus)
        .sensoryFeedback(.selection, trigger: aan)
        .sensoryFeedback(.selection, trigger: gekozen)
    }

    private func waarde(_ m: PouleData.VerloopMoment, _ p: String) -> Int {
        plekModus ? -(m.plek[p] ?? 0) : (m.punten[p] ?? 0)
    }

    private func grafiek(_ v: [PouleData.VerloopMoment], _ hl: Set<String>, _ si: Int, wie: String?) -> some View {
        let lijnen = data.spelers.filter { hl.contains($0) }
        let stappen = Set(asLabels(v.count))
        let q = v[si]
        let delta = (wie != nil && q.soort == "goal") ? PouleData.verloopVerschil(v, si, wie!) : 0
        return Chart {
            ForEach(lijnen, id: \.self) { p in
                ForEach(v) { m in
                    LineMark(x: .value("Moment", m.nr), y: .value(plekModus ? "Plek" : "Punten", waarde(m, p)),
                             series: .value("Speler", p))
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(by: .value("Speler", p))
                        .lineStyle(StrokeStyle(lineWidth: p == data.ik ? 3 : 2))
                }
                PointMark(x: .value("Moment", q.nr), y: .value(plekModus ? "Plek" : "Punten", waarde(q, p)))
                    .foregroundStyle(by: .value("Speler", p))
                    .symbolSize(p == data.ik ? 64 : 44)
            }
            ForEach(v.filter { $0.soort == "goal" }) { m in
                PointMark(x: .value("Moment", m.nr), y: .value("Doelpunt", plekModus ? -(data.spelers.count) - 1 : -1))
                    .symbol(.circle)
                    .symbolSize(m.nr == si ? 60 : 24)
                    .foregroundStyle(m.nr == si ? Color.poule : Color.secondary)
            }
            RuleMark(x: .value("Gekozen", si))
                .foregroundStyle(Color.secondary.opacity(0.45))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .annotation(position: .top, spacing: 4,
                            overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                    HStack(spacing: 4) {
                        Text(Tijd.klok(q.t))
                            .font(.caption2.weight(.semibold).monospacedDigit())
                        if delta != 0 {
                            Text(metTeken(delta))
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(delta > 0 ? Color.green : Color.red)
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.vlak, in: .capsule)
                }
        }
        .chartForegroundStyleScale(domain: data.spelers, range: data.spelers.map { spelerKleur($0, data.spelers) })
        .chartLegend(.hidden)
        .chartXScale(domain: 0...max(1, v.count - 1))
        .chartXAxis {
            AxisMarks(values: Array(stappen).sorted()) { x in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.secondary.opacity(0.18))
                AxisValueLabel(anchor: .top, collisionResolution: .disabled) {
                    if let i = x.as(Int.self), v.indices.contains(i) {
                        Text(Tijd.klok(v[i].t)).font(.caption2)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { y in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.secondary.opacity(0.22))
                AxisValueLabel {
                    if let n = y.as(Int.self), n >= (plekModus ? -data.spelers.count : 0) {
                        Text("\(abs(n))").font(.caption2)
                    }
                }
            }
        }
        .chartXSelection(value: $slepen)
        .onChange(of: slepen) { _, n in if let n { gekozen = n } }
        .accessibilityLabel("Grafiek van de \(plekModus ? "plek" : "punten") per speler door de ronde")
    }

    /// Hooguit vier tijden onder de as, gelijk verdeeld.
    private func asLabels(_ n: Int) -> [Int] {
        guard n > 1 else { return [0] }
        let stuks = min(4, n)
        return (0..<stuks).map { Int((Double($0) * Double(n - 1) / Double(stuks - 1)).rounded()) }
    }

    @ViewBuilder
    private func momentTekst(_ v: [PouleData.VerloopMoment], _ si: Int, _ wie: String?) -> some View {
        let q = v[si]
        let d = (wie != nil && q.soort == "goal") ? PouleData.verloopVerschil(v, si, wie!) : 0
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if d != 0 {
                Text(metTeken(d))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(d > 0 ? Color.green : Color.red)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(q.label).font(.subheadline)
                if let wie {
                    let pts = q.punten[wie] ?? 0
                    Text("\(wie == data.ik ? "Jij" : data.naam(wie)): \(pts) \(pts == 1 ? "punt" : "punten"), \(q.plek[wie] ?? 0)e")
                        .font(.subheadline.weight(.semibold))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func grootsteMomenten(_ v: [PouleData.VerloopMoment], _ wie: String?) -> some View {
        if let wie {
            let groot: [(i: Int, d: Int)] = v.indices
                .compactMap { i -> (i: Int, d: Int)? in
                    let d = v[i].soort == "goal" ? PouleData.verloopVerschil(v, i, wie) : 0
                    return d == 0 ? nil : (i: i, d: d)
                }
                .sorted { x, y in abs(x.d) != abs(y.d) ? abs(x.d) > abs(y.d) : x.i < y.i }
                .prefix(3)
                .sorted { $0.i < $1.i }
            if !groot.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(wie == data.ik ? "Grootste momenten" : "Grootste momenten van \(data.naam(wie))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(Array(groot.enumerated()), id: \.offset) { _, x in
                        Button {
                            gekozen = x.i
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(metTeken(x.d))
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(x.d > 0 ? Color.green : Color.red)
                                    .frame(minWidth: 30, alignment: .leading)
                                Text(v[x.i].label).font(.subheadline).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 8)
                            .background(gekozen == x.i ? Color.poule.opacity(0.12) : Color.clear, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                            .contentShape(.rect)
                        }
                        .buttonStyle(RijKnopStijl(metVlak: gekozen != x.i))
                    }
                }
            }
        }
    }
}
