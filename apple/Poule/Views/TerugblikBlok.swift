import SwiftUI

/// Eén blok tussen de alinea's van de terugblik (`tbBlok` in de webapp, `BLOKKEN` in scripts/terugblik.mjs).
/// De cijfers komen uit de taak (niet van Claude); een blok zonder bruikbare gegevens tekent niets.
struct TerugblikBlokWeergave: View {
    @Environment(PouleData.self) private var data
    @Environment(\.vensters) private var vensters
    let ronde: Int
    let blok: PouleData.TerugblikBlok
    @ScaledMetric(relativeTo: .largeTitle) private var cijferMaat: CGFloat = 44

    var body: some View {
        switch blok.soort {
        case .wedstrijd:
            if let m = data.wedstrijden(ronde).first(where: { $0.id == blok.wedstrijd }), parseScore(m.result) != nil {
                kaart { wedstrijd(m) }
            }
        case .stand:
            if !blok.rijen.isEmpty {
                kaart { tabel(titel: "Competitiestand na ronde \(ronde)", rijen: blok.rijen, clubs: true) }
            }
        case .klassement:
            let rijen = blok.rijen.filter { data.spelers.contains($0.naam) }
            if !rijen.isEmpty {
                kaart { tabel(titel: "Klassement van de poule na ronde \(ronde)", rijen: rijen, clubs: false) }
            }
        case .verloop:
            VerloopKaart(ronde: ronde)
        case .cijfer:
            if let g = blok.getal {
                kaart {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(g)")
                            .font(.system(size: cijferMaat, weight: .heavy, design: .rounded).monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(blok.label).font(.headline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func kaart(@ViewBuilder _ inhoud: () -> some View) -> some View {
        Kaart {
            inhoud()
            if !blok.tekst.isEmpty {
                Text(blok.tekst).font(.subheadline).foregroundStyle(.secondary).padding(.top, 2)
            }
        }
    }

    private func wedstrijd(_ m: Wedstrijd) -> some View {
        let ex = blok.exact.filter { data.spelers.contains($0) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ClubKnop(club: m.home)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(m.result.replacingOccurrences(of: "-", with: "–"))
                    .font(.cijfer(.title2))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                ClubKnop(club: m.away, logoRechts: true)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if ex.isEmpty {
                Text("Niemand had hem exact goed.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    Text("Exact goed:").font(.subheadline).foregroundStyle(.secondary)
                    ForEach(ex, id: \.self) { p in
                        Button { vensters.deelnemer?(p) } label: {
                            HStack(spacing: 5) {
                                Letter(speler: p, maat: 20)
                                Text(p == data.ik ? "Jij" : data.naam(p)).font(.subheadline.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func tabel(titel: String, rijen: [PouleData.TerugblikBlok.Rij], clubs: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titel).font(.subheadline.weight(.bold))
            ForEach(rijen) { r in
                let uitgelicht = clubs ? r.naam == blok.club : r.naam == data.ik
                Button {
                    if clubs { vensters.club(r.naam) } else { vensters.deelnemer?(r.naam) }
                } label: {
                    HStack(spacing: 8) {
                        Text("\(r.plek)").font(.subheadline.weight(.bold)).foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: 26, alignment: .trailing)
                        beweging(r)
                        if clubs { ClubLogo(club: r.naam, maat: 22) } else { Letter(speler: r.naam, maat: 22) }
                        Text(clubs ? r.naam : (r.naam == data.ik ? "Jij" : data.naam(r.naam)))
                            .font(.subheadline.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(clubs ? "\(r.gespeeld)" : "+\(r.ronde)").font(.caption).foregroundStyle(.secondary)
                        Text("\(r.punten)").font(.subheadline.weight(.bold)).frame(minWidth: 30, alignment: .trailing)
                    }
                    .monospacedDigit()
                    .padding(.vertical, 6)
                    .padding(.horizontal, 6)
                    .background(uitgelicht ? Color.poule.opacity(0.12) : .clear, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(RijKnopStijl(metVlak: !uitgelicht))
            }
        }
    }

    @ViewBuilder
    private func beweging(_ r: PouleData.TerugblikBlok.Rij) -> some View {
        if let was = r.was, was != r.plek {
            let op = r.plek < was
            Text("\(op ? "▲" : "▼")\(abs(was - r.plek))")
                .font(.caption.weight(.bold))
                .foregroundStyle(op ? Color.green : Color.red)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background((op ? Color.green : Color.red).opacity(0.12), in: .capsule)
                .frame(width: 40)
                .accessibilityLabel(op ? "\(abs(was - r.plek)) plekken gestegen" : "\(abs(was - r.plek)) plekken gezakt")
        } else {
            Color.clear.frame(width: 40, height: 1)
        }
    }
}
