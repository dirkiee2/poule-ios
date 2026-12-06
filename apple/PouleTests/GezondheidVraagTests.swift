import Foundation
import Testing
@preconcurrency import FirebaseFirestore
@testable import Poule

/// Gezondheid (`taskState`, `liveCfState`, `startseinState`) en Vraag het de poule (`vraagData`).
@MainActor
struct GezondheidVraagTests {
    @Test func gezondheidMetProefgegevens() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let rijen = data.gezondheid()
        #expect(rijen.count == PouleData.automatischeTaken.count + 2)
        #expect(rijen.filter { $0.staat == .bad }.map(\.naam) == ["Controle met VI.nl"])
        #expect(PouleData.gezondheidKop(rijen) == "1 ding is mislukt")
    }

    @Test func liveEnStartsein() {
        let nu = Tijd.nuMs()
        let oud = Timestamp(date: Date(timeIntervalSince1970: (nu - 10 * 6e4) / 1000))
        #expect(PouleData.liveStaat(nil, actief: false, nu: nu).staat == .none)
        #expect(PouleData.liveStaat(["at": oud], actief: true, nu: nu).staat == .bad)
        #expect(PouleData.liveStaat(["at": oud], actief: false, nu: nu).staat == .ok)
        #expect(PouleData.startseinStaat(["at": oud, "uitkomst": "mislukt", "fout": "403"], nu: nu).tekst == "mislukt (403)")
        #expect(PouleData.startseinStaat(["at": oud, "uitkomst": "loopt al"], nu: nu).tekst == "de taak liep al")
        #expect(PouleData.gezondheidKop([]) == "Alles draait")
        // stempel van Cloudflare is tekst met duizendsten (toISOString)
        #expect(PouleData.tijdMs("2026-12-06T14:00:00.123Z") == 1_796_565_600_123)
        #expect(PouleData.tijdMs("2026-12-06T14:00:00Z") == 1_796_565_600_000)
    }

    @Test func csvVelden() {
        #expect(PouleData.csvVeld("Quick Boys") == "Quick Boys")
        #expect(PouleData.csvVeld("a,b") == "\"a,b\"")
        #expect(PouleData.csvVeld("zei \"hoi\"") == "\"zei \"\"hoi\"\"\"")
    }

    @Test func vraagGegevensZoalsDeWebapp() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let g = data.vraagGegevens()
        let regels = g.csv.split(separator: "\n")
        let wedstrijden = data.rondeNummers.reduce(0) { $0 + data.wedstrijden($1).count }
        #expect(regels.count == 1 + wedstrijden * Proef.spelers.count)
        #expect(regels.first?.hasPrefix("ronde,wedstrijd,datum,thuis,uit") == true)
        // open wedstrijden: alleen je eigen voorspelling
        for r in data.rondeNummers {
            for m in data.wedstrijden(r) where !Tijd.opSlot(m) {
                for p in Proef.spelers where p != "Speler 1" {
                    let regel = regels.first { $0.hasPrefix("\(r),\(m.id),") && $0.contains(",\(data.naam(p)),") }
                    let velden = regel.map { $0.split(separator: ",", omittingEmptySubsequences: false) } ?? []
                    #expect(velden.count >= 9 && velden[8].isEmpty, "\(m.id) \(p)")
                }
            }
        }
        let json = try JSONSerialization.data(withJSONObject: g.poule)
        #expect(json.count > 100)
        #expect((g.poule["klassement"] as? [[String: Any]])?.count == Proef.spelers.count)
        #expect((g.poule["competitiestand"] as? [[String: Any]])?.count == 18)
    }

    @Test func vraagInProefWordtBewaard() async {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        UserDefaults.standard.removeObject(forKey: "pouleVragen")
        defer { UserDefaults.standard.removeObject(forKey: "pouleVragen") }
        if case .failure = await data.vraagHetDePoule("   ") {} else { Issue.record("lege vraag moet weigeren") }
        if case .success(let a) = await data.vraagHetDePoule("Wie wint?") {
            #expect(a.vraag == "Wie wint?")
        } else {
            Issue.record("proefvraag mislukt")
        }
        #expect(PouleData.eerdereVragen().count == 1)
    }
}
