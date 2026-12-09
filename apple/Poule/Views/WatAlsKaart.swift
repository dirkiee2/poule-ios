import SwiftUI

/// "Als het seizoen nu stopt" onder het klassement (`watAlsCard` in de webapp).
/// Inhoudslaag: een effen kaart, geen glas.
struct WatAlsKaart: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    @Environment(\.vensters) private var vensters
    let w: PouleData.WatAls

    var body: some View {
        Kaart {
            Text("WAT ALS")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Als het seizoen nu stopt")
                .font(.headline)
            Text(uitleg)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer().frame(height: 4)
            HStack(spacing: 6) {
                Text("#").frame(width: 28, alignment: .leading)
                Spacer().frame(width: 30)
                Text("Speler")
                Spacer(minLength: 4)
                Text("Nu").frame(width: 40, alignment: .trailing)
                Text("Extra").frame(width: 44, alignment: .trailing)
                Text("Totaal").frame(width: 48, alignment: .trailing)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            ForEach(w.rijen) { x in regel(x) }
            Text(slot)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    private var uitleg: String {
        var t = "Inclusief de extra punten voor eindstand en topscorer"
        if !w.leiders.isEmpty {
            let namen = w.leiders.joined(separator: ", ")
            t += " (topscorer nu: \(namen), \(w.topGoals) doelpunten)"
        }
        return t + "."
    }

    private var slot: String {
        if w.rondesOver == 0 { return "Alle rondes zijn gespeeld; wachten op de eindstand van de beheerder." }
        let rondes = w.rondesOver == 1 ? "ronde" : "rondes"
        return "Nog \(w.rondesOver) \(rondes) te spelen: per deelnemer nog maximaal \(w.maxOver) punten te verdienen, plus de extra punten. Er kan dus nog van alles gebeuren."
    }

    private func regel(_ x: PouleData.WatAlsRij) -> some View {
        let ik = x.p == data.ik
        return HStack(spacing: 6) {
            Text("\(x.rank)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 28, alignment: .leading)
            Group {
                if x.verschil > 0 {
                    Text("▲\(x.verschil)").foregroundStyle(.green)
                } else if x.verschil < 0 {
                    Text("▼\(-x.verschil)").foregroundStyle(.red)
                } else {
                    Text("=").foregroundStyle(.tertiary)
                }
            }
            .font(.caption.weight(.semibold).monospacedDigit())
            .frame(width: 30, alignment: .leading)
            Text(ik ? "\(data.naam(x.p)) (jij)" : data.naam(x.p))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text("\(x.nu)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 40, alignment: .trailing)
            Text("+\(x.extra)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 44, alignment: .trailing)
            Text("\(x.pts)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 48, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .background(ik ? Color.poule.opacity(0.10) : .clear, in: .rect(cornerRadius: 10))
        .contentShape(.rect)
        .onTapGesture { vensters.deelnemer?(x.p) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toegankelijk(x))
        .accessibilityAddTraits(.isButton)
    }

    private func toegankelijk(_ x: PouleData.WatAlsRij) -> String {
        var t = "Plek \(x.rank), \(data.naam(x.p)), nu \(x.nu) punten, extra \(x.extra)"
        t += " (eindstand \(x.eindstand)"
        if x.topscorer > 0 { t += ", topscorer 30" }
        t += "), totaal \(x.pts)"
        if x.verschil > 0 { t += ", \(x.verschil) omhoog" } else if x.verschil < 0 { t += ", \(-x.verschil) omlaag" }
        return t
    }
}
