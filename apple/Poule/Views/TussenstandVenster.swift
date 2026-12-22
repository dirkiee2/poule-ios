import SwiftUI

/// Tussenstand invullen (`liveCell`/`saveLive`), alleen als de beheerder live standen op handmatig heeft gezet.
struct TussenstandVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let ronde: Int
    let wedstrijd: Wedstrijd
    @State private var h = ""
    @State private var a = ""
    @State private var sh = ""
    @State private var sa = ""
    @State private var bezig = false
    @State private var fout: String?

    var body: some View {
        let m = wedstrijd
        PouleStapel {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Text(m.home).frame(maxWidth: .infinity, alignment: .trailing)
                        TextField("–", text: $h)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 44)
                            .accessibilityLabel("Tussenstand \(m.home)")
                        Text("–").foregroundStyle(.secondary)
                        TextField("–", text: $a)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 44)
                            .accessibilityLabel("Tussenstand \(m.away)")
                        Text(m.away).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.headline)
                } footer: {
                    Text("Laat beide vakjes leeg om de tussenstand te wissen.")
                }
                if m.isWvdD {
                    Section("Eerste doelpuntenmaker") {
                        makerKeuze(m.home, $sh, actief: (Int(h) ?? 0) > 0)
                        makerKeuze(m.away, $sa, actief: (Int(a) ?? 0) > 0)
                    }
                }
                if let fout {
                    Section { Text(fout).foregroundStyle(.red) }
                }
            }
            .cijferVervangt()
            .navigationTitle("Tussenstand invullen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren") { sluit() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(bezig ? "Opslaan…" : "Stand opslaan") { Task { await opslaan() } }
                        .disabled(bezig)
                }
            }
            .onAppear {
                let c = data.tussenstandConcept(ronde, m)
                h = c.h; a = c.a; sh = c.sh; sa = c.sa
            }
        }
    }

    private func makerKeuze(_ club: String, _ waarde: Binding<String>, actief: Bool) -> some View {
        Picker(club, selection: waarde) {
            Text("–").tag("")
            ForEach(data.selectie(club), id: \.self) { n in Text(n).tag(n) }
            Text(PouleData.eigenDoelpunt).tag(PouleData.eigenDoelpunt)
            if !waarde.wrappedValue.isEmpty && !data.selectie(club).contains(waarde.wrappedValue)
                && waarde.wrappedValue != PouleData.eigenDoelpunt {
                Text(waarde.wrappedValue).tag(waarde.wrappedValue)
            }
        }
        .disabled(!actief)
    }

    private func opslaan() async {
        bezig = true
        defer { bezig = false }
        do {
            try await data.slaTussenstandOp(ronde, wedstrijd, h: h, a: a, sh: sh, sa: sa)
            sluit()
        } catch {
            fout = "Bijwerken lukte niet: \(error.localizedDescription)"
        }
    }
}
