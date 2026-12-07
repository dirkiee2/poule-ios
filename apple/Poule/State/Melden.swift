import SwiftUI
import Foundation
import FirebaseAuth

/// Een opmerking, bijnaam of foto die een deelnemer meldt (`POST <hulpUrl>/melden`).
struct InhoudMelding: Sendable, Equatable {
    let soort: String        // opmerking | bijnaam | foto
    let van: String          // de deelnemer over wie het gaat
    let ronde: Int?
    let wedstrijd: String?
    let tekst: String?
}

/// Gegooid als een opmerking of bijnaam een scheldwoord bevat.
enum InhoudFout: Error { case scheldwoord }

/// Melden lukte niet; `tekst` is gewoon Nederlands en kan zo getoond worden.
struct MeldFout: Error, LocalizedError {
    let tekst: String
    var errorDescription: String? { tekst }
}

extension PouleData {
    static let meldBedankt = "Bedankt voor je melding. De beheerder kijkt er binnen 24 uur naar."
    static let meldMislukt = "Melden lukte niet. Controleer je verbinding en probeer het later opnieuw."
    static let verbergTeVeel = "Je kunt hooguit 20 deelnemers verbergen. Toon eerst iemand weer in Instellingen."
    static let maxVerborgen = 20

    /// Meldt inhoud bij de beheerder. Proefmodus: meteen klaar, zonder netwerk.
    func meld(_ m: InhoudMelding) async throws {
        if proef { return }
        guard let basis = hulpUrl, !basis.isEmpty,
              let url = URL(string: (basis.hasSuffix("/") ? String(basis.dropLast()) : basis) + "/melden"),
              let user = Auth.auth().currentUser,
              let tok = try? await user.getIDToken() else { throw MeldFout(tekst: Self.meldMislukt) }
        var body: [String: Any] = ["soort": m.soort, "van": m.van]
        if let r = m.ronde { body["ronde"] = r }
        if let w = m.wedstrijd { body["wedstrijd"] = w }
        if let t = m.tekst { body["tekst"] = t }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue("Bearer " + tok, forHTTPHeaderField: "authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (d, antwoord) = try? await URLSession.shared.data(for: req),
              let st = (antwoord as? HTTPURLResponse)?.statusCode else { throw MeldFout(tekst: Self.meldMislukt) }
        if st == 200 { return }
        let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
        throw MeldFout(tekst: (j?["fout"] as? String) ?? Self.meldMislukt)
    }

    /// Melden en de tekst voor het venstertje teruggeven (bedankt of wat er misging).
    func meldMetUitleg(_ m: InhoudMelding) async -> String {
        do {
            try await meld(m)
            return Self.meldBedankt
        } catch {
            return (error as? MeldFout)?.tekst ?? Self.meldMislukt
        }
    }

    /// Verbergt of toont een deelnemer. Direct zichtbaar en bewaard via de sessie (`users/<uid>`, of op het toestel
    /// als de database het weigert; proefmodus alleen lokaal). `false` als er al 20 verborgen zijn.
    @discardableResult
    func verberg(_ p: String, _ aan: Bool) async -> Bool {
        var nieuw = verborgen
        if aan {
            if !nieuw.contains(p) && nieuw.count >= Self.maxVerborgen { return false }
            nieuw.insert(p)
        } else {
            nieuw.remove(p)
        }
        guard nieuw != verborgen else { return true }
        verborgen = nieuw
        await bewaarVerborgen?(nieuw)
        return true
    }

    /// Voor het venstertje na verbergen: leeg als het gelukt is, anders de uitleg.
    func verbergMetUitleg(_ p: String, _ aan: Bool) async -> String? {
        await verberg(p, aan) ? nil : Self.verbergTeVeel
    }
}

extension View {
    /// Venstertje na melden of verbergen (de tekst komt uit `meldMetUitleg`/`verbergMetUitleg`).
    func meldAlert(_ tekst: Binding<String?>) -> some View {
        alert("Melden en verbergen",
              isPresented: Binding(get: { tekst.wrappedValue != nil }, set: { if !$0 { tekst.wrappedValue = nil } })) {
            Button("Oké", role: .cancel) {}
        } message: {
            Text(tekst.wrappedValue ?? "")
        }
    }
}
