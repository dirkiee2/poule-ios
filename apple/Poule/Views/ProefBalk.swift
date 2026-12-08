import SwiftUI

/// Kaartje bovenaan Thuis zolang "Probeer de app" aanstaat. Inhoud, geen glas: effen kaart.
/// Stoppen kan ook bij Instellingen ("Voorbeeld stoppen").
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
        .padding(.vertical, 10)
        .background(Color.kaart, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .contain)
    }
}
