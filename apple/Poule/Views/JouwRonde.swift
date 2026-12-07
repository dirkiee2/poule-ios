import Charts
import SwiftUI

/// Kaart "Jouw ronde": kop + blokken die Claude per deelnemer koos (generatieve UI). Elk blok is een vaste
/// bouwsteen die de app zelf tekent; Claude bepaalt alleen welke, in welke volgorde en met welke tekst.
/// Dezelfde lijst bouwstenen staat in scripts/jouwronde.mjs (`BLOKKEN`) in poule-app.
struct JouwRondeKaart: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    @State private var zichtbaar = false
    @Environment(\.accessibilityReduceMotion) private var minderBeweging

    var body: some View {
        if let k = data.jouwRonde(ronde, data.ik) {
            Kaart {
                Bovenkop(tekst: "Jouw ronde · ronde \(ronde)")
                Text(k.kop)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(k.blokken.enumerated()), id: \.element.id) { i, b in
                        JouwBlokWeergave(ronde: ronde, blok: b)
                            .opacity(zichtbaar ? 1 : 0)
                            .offset(y: zichtbaar || minderBeweging ? 0 : 12)
                            .animation(.spring(duration: 0.5, bounce: 0.2).delay(Double(i) * 0.08), value: zichtbaar)
                    }
                }
            }
            .onAppear { zichtbaar = true }
        }
    }
}

/// Eén bouwsteen. Een blok waarvan de gegevens ontbreken (bijv. een onbekende wedstrijd) tekent niets.
struct JouwBlokWeergave: View {
    @Environment(PouleData.self) private var data
    @Environment(\.vensters) private var vensters
    let ronde: Int
    let blok: PouleData.JouwBlok
    @ScaledMetric(relativeTo: .largeTitle) private var cijferMaat: CGFloat = 44
    @ScaledMetric(relativeTo: .largeTitle) private var standMaat: CGFloat = 40

    var body: some View {
        switch blok.soort {
        case .tekst:
            Text(blok.tekst).font(.body)
        case .citaat:
            citaat
        case .cijfer:
            cijfer
        case .wedstrijd:
            if let m = data.wedstrijden(ronde).first(where: { $0.id == blok.wedstrijd }) { wedstrijd(m) }
        case .stand:
            stand
        case .verloop:
            verloop
        case .duel:
            if data.spelers.contains(blok.speler) { duel(blok.speler) }
        }
    }

    private var toonKleur: Color {
        switch blok.toon {
        case .positief: .green
        case .negatief: .orange
        case .neutraal: Color.poule
        }
    }

    private var bijschrift: some View {
        Group {
            if !blok.tekst.isEmpty {
                Text(blok.tekst).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var citaat: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(toonKleur).frame(width: 4)
            Text(blok.tekst)
                .font(.callout.weight(.medium))
                .italic()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(toonKleur.opacity(0.1), in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
    }

    private var cijfer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(blok.getal ?? 0)")
                .font(.system(size: cijferMaat, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(toonKleur)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.numericText(value: Double(blok.getal ?? 0)))
            Text(blok.label)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func wedstrijd(_ m: Wedstrijd) -> some View {
        let v = data.voorspelling(ronde, data.ik)?.scores[m.id]
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    clubRegel(m.home)
                    clubRegel(m.away)
                }
                Spacer(minLength: 6)
                Text(m.result.replacingOccurrences(of: "-", with: "–"))
                    .font(.title2.weight(.bold).monospacedDigit())
            }
            HStack(spacing: 8) {
                Text("Jij").font(.subheadline).foregroundStyle(.secondary)
                Text(v.flatMap { parseScore($0) }.map { "\($0.0)–\($0.1)" } ?? "niet ingevuld")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                Spacer()
                PuntenBol(uitkomst: data.punten(ronde, m, data.ik, live: false))
            }
            bijschrift
        }
        .padding(12)
        .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
    }

    private func clubRegel(_ c: String) -> some View {
        Button { vensters.club(c) } label: {
            HStack(spacing: 8) {
                ClubLogo(club: c, maat: 22)
                Text(c).font(.subheadline).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
    }

    private var stand: some View {
        let l = data.plekken(data.ik, tot: ronde)
        let nu = l.last?.plek
        let was = l.dropLast().last?.plek
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if let nu {
                    Text("\(nu)e")
                        .font(.system(size: standMaat, weight: .heavy, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Text("in het klassement").font(.headline).foregroundStyle(.secondary)
                Spacer()
                if let nu, let was, nu != was {
                    Label("\(abs(was - nu))", systemImage: nu < was ? "arrow.up" : "arrow.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(nu < was ? .green : .red)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background((nu < was ? Color.green : Color.red).opacity(0.12), in: .capsule)
                        .accessibilityLabel(nu < was ? "\(was - nu) plekken gestegen" : "\(nu - was) plekken gezakt")
                }
            }
            bijschrift
        }
    }

    private var verloop: some View {
        let l = data.plekken(data.ik, tot: ronde)
        let n = max(data.spelers.count, 1)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Jouw plek per ronde").font(.subheadline.weight(.semibold))
            Chart(l, id: \.r) { x in
                LineMark(x: .value("Ronde", x.r), y: .value("Plek", x.plek))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Color.poule)
                PointMark(x: .value("Ronde", x.r), y: .value("Plek", x.plek))
                    .foregroundStyle(Color.poule)
                    .symbolSize(x.r == ronde ? 80 : 24)
            }
            .chartYScale(domain: [n, 1])
            .chartYAxis { AxisMarks(values: [1, n]) }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 6)) }
            .frame(height: 120)
            .accessibilityLabel("Jouw plek per ronde, nu \(l.last?.plek ?? 0)e")
            bijschrift
        }
    }

    private func duel(_ q: String) -> some View {
        let a = data.rondePunten(ronde, data.ik, live: false)
        let b = data.rondePunten(ronde, q, live: false)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                duelKant(p: data.ik, naam: "Jij", pts: a, wint: a > b)
                Text("vs").font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.horizontal, 8)
                duelKant(p: q, naam: data.naam(q), pts: b, wint: b > a)
            }
            bijschrift
        }
        .padding(12)
        .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
    }

    private func duelKant(p: String, naam: String, pts: Int, wint: Bool) -> some View {
        Button { vensters.deelnemer?(p) } label: {
            VStack(spacing: 4) {
                Letter(speler: p, maat: 40)
                Text(naam).font(.caption).lineLimit(1)
                Text("\(pts)")
                    .font(.title2.weight(.heavy).monospacedDigit())
                    .foregroundStyle(wint ? Color.green : .primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(naam): \(pts) punten")
    }
}
