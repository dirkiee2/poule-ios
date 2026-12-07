import Charts
import SwiftUI

/// Eén blok van het antwoord op "Vraag het de poule" (`vraagBlok` in de webapp, `cloudflare/antwoord.mjs`).
/// De getallen komen uit Claudes berekening met code; een blok zonder bruikbare gegevens tekent niets.
struct VraagBlokWeergave: View {
    @Environment(PouleData.self) private var data
    let blok: PouleData.VraagBlok
    @ScaledMetric(relativeTo: .largeTitle) private var getalMaat: CGFloat = 40

    var body: some View {
        switch blok.soort {
        case "tekst":
            if let t = blok.tekst, !t.isEmpty { opgemaakt(t) }
        case "getal":
            if let g = blok.getal {
                VStack(alignment: .leading, spacing: 2) {
                    kop
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(getal(g))
                            .font(.system(size: getalMaat, weight: .heavy, design: .rounded).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(blok.label ?? "").font(.headline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    onderschrift
                }
            }
        case "tabel":
            if let k = blok.kolommen, let r = blok.rijen, !k.isEmpty, !r.isEmpty { tabel(k, r) }
        case "staaf":
            if let i = blok.items, i.count >= 2 { staaf(i) }
        case "lijn":
            if let l = blok.labels, let r = blok.reeksen?.filter({ $0.punten.count == l.count }), l.count >= 2, !r.isEmpty { lijn(l, r) }
        default:
            EmptyView()
        }
    }

    private var kop: some View {
        Group { if let t = blok.titel, !t.isEmpty { Text(t).font(.subheadline.weight(.bold)) } }
    }

    private var onderschrift: some View {
        Group { if let t = blok.tekst, !t.isEmpty { Text(t).font(.footnote).foregroundStyle(.secondary) } }
    }

    private func opgemaakt(_ t: String) -> some View {
        Text((try? AttributedString(markdown: t, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(t))
            .textSelection(.enabled)
    }

    private func getal(_ g: Double) -> String {
        g == g.rounded() ? String(Int(g)) : String(format: "%.2f", g).replacingOccurrences(of: ".", with: ",")
    }

    /// Naam uit het antwoord (bijnaam of echte naam) → deelnemer, voor letter en kleur.
    private func speler(_ n: String) -> String? {
        data.spelers.first { $0 == n || data.naam($0) == n }
    }

    private func kleur(_ n: String, _ i: Int) -> Color {
        // Deelnemers: dezelfde vaste kleur als in Statistieken (`spelerKleur`).
        if let p = speler(n) { return spelerKleur(p, data.spelers) }
        let palet: [Color] = [.blue, .orange, .green, .pink, .purple, .teal, .indigo, .red]
        return palet[i % palet.count]
    }

    private func tabel(_ k: [String], _ r: [[String]]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            kop
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    ForEach(Array(k.enumerated()), id: \.offset) { i, t in
                        Text(t).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .gridColumnAlignment(i == 0 ? .leading : .trailing)
                    }
                }
                Divider()
                ForEach(Array(r.enumerated()), id: \.offset) { _, rij in
                    GridRow {
                        ForEach(Array(k.indices), id: \.self) { i in
                            let c = i < rij.count ? rij[i] : ""
                            if i == 0, let p = speler(c) {
                                HStack(spacing: 6) { Letter(speler: p, maat: 20); Text(c).fontWeight(.semibold) }
                            } else {
                                Text(c).monospacedDigit()
                            }
                        }
                    }
                    .font(.subheadline)
                }
            }
            onderschrift
        }
    }

    private func staaf(_ items: [PouleData.VraagBlok.Staaf]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            kop
            Chart(Array(items.enumerated()), id: \.offset) { i, x in
                BarMark(x: .value("Waarde", x.waarde), y: .value("Naam", x.label))
                    .foregroundStyle(kleur(x.label, i))
                    .cornerRadius(5)
                    .annotation(position: .trailing) {
                        Text(getal(x.waarde)).font(.caption.weight(.bold)).monospacedDigit()
                    }
            }
            .chartXAxis(.hidden)
            .frame(height: CGFloat(items.count) * 30 + 10)
            onderschrift
        }
    }

    private func lijn(_ labels: [String], _ reeksen: [PouleData.VraagBlok.Reeks]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            kop
            Chart {
                ForEach(Array(reeksen.enumerated()), id: \.offset) { k, r in
                    ForEach(Array(r.punten.enumerated()), id: \.offset) { i, v in
                        LineMark(x: .value("Moment", labels[i]), y: .value("Waarde", v), series: .value("Naam", r.naam))
                            .foregroundStyle(kleur(r.naam, k))
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                    }
                }
            }
            .chartLegend(.hidden)
            .frame(height: 180)
            HStack(spacing: 12) {
                ForEach(Array(reeksen.enumerated()), id: \.offset) { k, r in
                    HStack(spacing: 5) {
                        Circle().fill(kleur(r.naam, k)).frame(width: 9, height: 9)
                        Text(r.naam).font(.caption)
                    }
                }
            }
            onderschrift
        }
    }
}
