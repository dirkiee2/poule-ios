import SwiftUI
@preconcurrency import FirebaseFirestore

/// Beheer → Inzicht: gemelde inhoud (`beheer/meldingen`). Per open melding twee knoppen: Weghalen en Niets aan doen.
/// Zonder meldingen staat er niets. In de proefmodus verandert alleen het voorbeeld op het toestel.
struct GemeldSectie: View {
    @Environment(PouleData.self) private var data
    @State private var lijst: [GemeldItem] = []
    @State private var geladen = false
    @State private var bezig: String?
    @State private var fout: String?
    @State private var luisteraar: ListenerRegistration?

    var body: some View {
        let open = lijst.filter { !$0.klaar }
        let klaar = lijst.filter(\.klaar)
        Section {
            if !geladen {
                ProgressView()
            } else {
                ForEach(open) { rij($0, open: true) }
                if !klaar.isEmpty {
                    DisclosureGroup("Afgehandeld (\(klaar.count))") {
                        ForEach(klaar) { rij($0, open: false) }
                    }
                }
                if let fout { Text(fout).font(.footnote).foregroundStyle(.red) }
            }
        } header: {
            if geladen && !lijst.isEmpty { Text("Gemelde inhoud") }
        } footer: {
            if geladen && !open.isEmpty { Text("Haal gemelde inhoud binnen 24 uur weg.") }
        }
        .onAppear { volg() }
        .onDisappear { stop() }
    }

    private func soortNaam(_ s: String) -> String {
        switch s {
        case "opmerking": "Opmerking"
        case "bijnaam": "Bijnaam"
        case "foto": "Profielfoto"
        default: s
        }
    }

    @ViewBuilder
    private func rij(_ m: GemeldItem, open: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(soortNaam(m.soort)) van \(data.naam(m.van))").font(.subheadline.weight(.semibold))
            Text(["gemeld door \(data.naam(m.door))", m.at.map { Tijd.wanneer($0.timeIntervalSince1970 * 1000, nu: data.tik) },
                  m.ronde.map { "ronde \($0)" }].compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(.secondary)
            if let t = m.tekst, !t.isEmpty { Text(t).font(.callout) }
            if open {
                HStack {
                    Button("Weghalen", role: .destructive) { Task { await afhandelen(m, weghalen: true) } }
                        .buttonStyle(.bordered)
                    Button("Niets aan doen") { Task { await afhandelen(m, weghalen: false) } }
                        .buttonStyle(.bordered)
                }
                .buttonBorderShape(.capsule)
                .disabled(bezig != nil)
            }
        }
        .padding(.vertical, 2)
    }

    private func afhandelen(_ m: GemeldItem, weghalen: Bool) async {
        bezig = m.id
        fout = nil
        defer { bezig = nil }
        do {
            if weghalen {
                switch m.soort {
                case "opmerking":
                    if let r = m.ronde, let w = m.wedstrijd { try await data.wisOpmerking(ronde: r, wedstrijd: w, van: m.van) }
                case "bijnaam": try await data.wisBijnaam(van: m.van)
                case "foto": try await data.wisFoto(van: m.van)
                default: break
                }
            }
            try await data.markeerKlaar(m.id)
            if data.proef {
                lijst = lijst.map { $0.id == m.id ? m.afgehandeld : $0 }
                lijst = GemeldItem.lees(["lijst": lijst.map(\.ruw)])
            }
            // buiten de proefmodus komt de nieuwe stand vanzelf binnen via de luisteraar
        } catch {
            self.fout = "Dat lukte niet. Probeer het nog eens."
        }
    }

    /// Luistert naar `beheer/meldingen`, zodat nieuwe meldingen en afgehandelde meldingen meteen verschijnen.
    private func volg() {
        if data.proef {
            if !geladen { lijst = GemeldItem.lees(Self.proef) }
            geladen = true
            return
        }
        guard luisteraar == nil else { return }
        luisteraar = Firestore.firestore().collection("beheer").document("meldingen").addSnapshotListener { snap, _ in
            let d = snap?.data()
            MainActor.assumeIsolated {
                lijst = GemeldItem.lees(d)
                geladen = true
            }
        }
    }

    private func stop() {
        luisteraar?.remove()
        luisteraar = nil
    }

    /// Nepvoorbeeld voor de proefmodus.
    static let proef: [String: Any] = {
        let nu = Date.now.timeIntervalSince1970 * 1000
        return ["lijst": [
            ["id": "p1", "soort": "opmerking", "van": "Speler 4", "ronde": 8, "wedstrijd": "08-1", "tekst": "Voorbeeld van een gemelde opmerking",
             "door": "Speler 2", "uid": "u2", "at": nu - 3600e3, "klaar": false] as [String: Any],
            ["id": "p2", "soort": "bijnaam", "van": "Speler 5", "tekst": "Voorbeeldbijnaam", "door": "Speler 3", "uid": "u3",
             "at": nu - 7200e3, "klaar": false],
            ["id": "p3", "soort": "foto", "van": "Speler 6", "door": "Speler 1", "uid": "u1", "at": nu - 86400e3, "klaar": true],
        ]]
    }()
}

private extension GemeldItem {
    var afgehandeld: GemeldItem {
        GemeldItem(id: id, soort: soort, van: van, door: door, ronde: ronde, wedstrijd: wedstrijd, tekst: tekst, at: at, klaar: true)
    }

    /// Terug naar de vorm van het document (alleen voor het voorbeeld in de proefmodus).
    var ruw: [String: Any] {
        var x: [String: Any] = ["id": id, "soort": soort, "van": van, "door": door, "klaar": klaar]
        if let ronde { x["ronde"] = ronde }
        if let wedstrijd { x["wedstrijd"] = wedstrijd }
        if let tekst { x["tekst"] = tekst }
        if let at { x["at"] = at.timeIntervalSince1970 * 1000 }
        return x
    }
}
