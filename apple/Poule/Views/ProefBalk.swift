import SwiftUI

/// Dunne balk bovenaan zolang "Probeer de app" aanstaat. Inhoud, geen glas: effen systeemvlak.
struct ProefBalk: View {
    @Environment(Sessie.self) private var sessie

    var body: some View {
        HStack(spacing: 8) {
            Text("Voorbeeldgegevens")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            Text("·").foregroundStyle(.tertiary)
            Button("Stoppen") { sessie.stopProef() }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.borderless)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.kaart)
        .accessibilityElement(children: .contain)
    }
}
