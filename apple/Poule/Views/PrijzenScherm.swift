import SwiftUI

/// Kaart van de seizoensprijzen (`pzCard`): op Thuis (14 dagen) en bovenaan Statistieken.
struct PrijzenKaart: View {
    @Environment(PouleData.self) private var data
    let prijzen: PouleData.Prijzen
    @State private var open = false

    var body: some View {
        let mijn = prijzen.prijzen.filter { $0.winnaars.contains(data.ik) }.map(\.naam)
        Button { open = true } label: {
            Kaart {
                Label(prijzen.naam, systemImage: "trophy.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                Text(prijzen.titel).font(.headline).multilineTextAlignment(.leading)
                if !mijn.isEmpty {
                    Text("Jij wint: \(Text(mijn.joined(separator: ", ")).bold()).")
                        .font(.subheadline)
                } else if let eerste = prijzen.inleiding.first {
                    Text(eerste).font(.subheadline).foregroundStyle(.secondary).lineLimit(3).multilineTextAlignment(.leading)
                }
                Text("Bekijk de prijzen")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 2)
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) { PrijzenVenster(prijzen: prijzen) }
    }
}

/// Alle prijzen met winnaars en de tekst van Claude (`pzModal`).
struct PrijzenVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let prijzen: PouleData.Prijzen

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(prijzen.titel).font(.title2.weight(.bold))
                    ForEach(Array(prijzen.inleiding.enumerated()), id: \.offset) { _, p in
                        Text(p)
                    }
                    Text("De prijzen").font(.headline).padding(.top, 4)
                    ForEach(prijzen.prijzen) { z in
                        prijs(z)
                    }
                    Text("Wie een prijs wint, is uitgerekend met alle voorspellingen t/m ronde \(prijzen.upto). De teksten zijn geschreven door Claude (AI).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(prijzen.soort == "eind" ? "Eindprijzen" : "Prijzen halverwege")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
    }

    private func prijs(_ z: PouleData.Prijs) -> some View {
        let mijn = z.winnaars.contains(data.ik)
        return Kaart {
            HStack(alignment: .top, spacing: 10) {
                Text("🏆").font(.title2).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(z.naam).font(.headline)
                    if !z.uitleg.isEmpty { Text(z.uitleg).font(.caption).foregroundStyle(.secondary) }
                }
            }
            HStack {
                Text(z.winnaars.map { $0 == data.ik ? "Jij" : data.naam($0) }.joined(separator: ", "))
                    .font(.subheadline.weight(.bold))
                if !z.waarde.isEmpty {
                    Text(z.waarde)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(.tertiarySystemFill), in: .capsule)
                }
            }
            if !z.tekst.isEmpty { Text(z.tekst).font(.subheadline) }
        }
        .overlay {
            if mijn {
                RoundedRectangle(cornerRadius: 20).strokeBorder(Color.orange.opacity(0.6), lineWidth: 1.5)
            }
        }
    }
}

/// Venster vanuit een melding: wacht tot het document er is.
struct PrijzenVensterLaden: View {
    @Environment(PouleData.self) private var data
    let soort: String

    var body: some View {
        Group {
            if let pz = data.prijzen(soort) {
                PrijzenVenster(prijzen: pz)
            } else {
                ProgressView("Laden…")
            }
        }
        .task { data.volgSeizoen(PouleData.prijzenId(soort)) }
    }
}
