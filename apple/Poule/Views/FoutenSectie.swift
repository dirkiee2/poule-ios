import SwiftUI
@preconcurrency import FirebaseFirestore

/// Beheer → Inzicht: crashes van de iPhone-app en fouten in de webapp (`beheer/fouten`, gezet door poule-hulp).
/// Per melding: wie, wanneer, welk toestel en versie, de laatste stappen en (bij een crash) waar het misging.
struct FoutenSectie: View {
    @Environment(PouleData.self) private var data
    @State private var lijst: [Fout] = []
    @State private var geladen = false

    struct Fout: Identifiable, Sendable {
        let id: Int
        let at: Double
        let bron: String
        let soort: String
        let tekst: String
        let stappen: [String]
        let speler: String
        let versie: String
        let toestel: String

        static func lees(_ d: [String: Any]?) -> [Fout] {
            ((d?["lijst"] as? [[String: Any]]) ?? []).enumerated().map { i, x in
                Fout(id: i, at: PouleData.tijdMs(x["at"]) ?? 0, bron: x["bron"] as? String ?? "ios",
                     soort: x["soort"] as? String ?? "?", tekst: x["tekst"] as? String ?? "",
                     stappen: x["stappen"] as? [String] ?? [], speler: x["speler"] as? String ?? "",
                     versie: x["versie"] as? String ?? "", toestel: x["toestel"] as? String ?? "")
            }
        }
    }

    var body: some View {
        let recent = lijst.filter { Tijd.nuMs(data.tik) - $0.at < 3 * 864e5 }
        Section {
            if !geladen {
                ProgressView()
            } else if lijst.isEmpty {
                Text("Nog geen crashes of fouten gemeld.").foregroundStyle(.secondary)
            } else {
                ForEach(lijst.prefix(15)) { f in
                    DisclosureGroup {
                        if !f.stappen.isEmpty {
                            Text("Laatste stappen").font(.footnote.weight(.semibold))
                            Text(f.stappen.joined(separator: "\n")).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        if !f.tekst.isEmpty {
                            Text("Wat er misging").font(.footnote.weight(.semibold))
                            Text(f.tekst).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(f.bron == "web" ? "Webapp" : "iPhone-app") · \(f.soort)").font(.subheadline.weight(.semibold))
                            Text([f.speler.isEmpty ? nil : data.naam(f.speler), Tijd.wanneer(f.at), f.toestel.isEmpty ? nil : f.toestel,
                                  f.versie.isEmpty ? nil : "versie \(f.versie)"].compactMap { $0 }.joined(separator: " · "))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } header: {
            Text("Crashes en fouten")
        } footer: {
            if geladen {
                Text(recent.isEmpty ? "Geen crashes of fouten in de afgelopen 3 dagen."
                                    : "\(recent.count) \(recent.count == 1 ? "melding" : "meldingen") in de afgelopen 3 dagen.")
                    .foregroundStyle(recent.isEmpty ? Color.green : Color.red)
            }
        }
        .task { await laad() }
    }

    private func laad() async {
        if data.proef {
            lijst = Fout.lees(Self.proef)
        } else if let d = try? await Firestore.firestore().collection("beheer").document("fouten").getDocument() {
            lijst = Fout.lees(d.data())
        }
        geladen = true
    }

    /// Nepvoorbeeld voor de proefmodus.
    static let proef: [String: Any] = ["lijst": [[
        "at": Date.now.addingTimeInterval(-3600).timeIntervalSince1970 * 1000, "bron": "ios", "soort": "EXC_BREAKPOINT",
        "tekst": "Exception: EXC_BREAKPOINT (6)\nSignaal: SIGTRAP (5)\nVastgelopen draad:\n  Poule +123456 ABCDEF12",
        "stappen": ["20:01:02 app geopend", "20:01:10 tabblad stand", "20:01:14 pagina deelnemer Speler 3", "20:01:16 venster vergelijk r10 Speler 1 – Speler 3"],
        "speler": "Speler 2", "versie": "0.1.0 (60)", "toestel": "iPhone17,1",
    ] as [String: Any]]]
}
