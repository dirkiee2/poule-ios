import Foundation
import Testing
import UserNotifications
@preconcurrency import FirebaseFirestore
@testable import Poule

/// Beheer → Inzicht (`betrokkenheid`, `feitenCard`, `kostenCard`, `claudeCard`, `markSeen`).
@MainActor
struct InzichtTests {
    @Test func urenTekstZoalsDeWebapp() {
        #expect(PouleData.urenTekst(0.01) == "1 minuten")
        #expect(PouleData.urenTekst(0.5) == "30 minuten")
        #expect(PouleData.urenTekst(1.9) == "114 minuten")
        #expect(PouleData.urenTekst(2) == "2 uur")
        #expect(PouleData.urenTekst(47.4) == "47 uur")
        #expect(PouleData.urenTekst(48) == "2 dagen")
        #expect(PouleData.urenTekst(80) == "3 dagen")
    }

    @Test func meldingTekst() {
        #expect(PouleData.meldingTekst(.authorized) == "aan")
        #expect(PouleData.meldingTekst(.denied) == "geblokkeerd")
        #expect(PouleData.meldingTekst(.notDetermined) == "uit")
    }

    @Test func kostenLezen() {
        let k = PouleData.leesKosten(["m": ["2026-11": ["terugblik": ["n": 3, "cent": 120.5], "vraag": ["n": 1, "cent": 9]]]])
        #expect(k["2026-11"]?["terugblik"]?.n == 3)
        #expect(k["2026-11"]?["terugblik"]?.cent == 120.5)
        #expect(k["2026-11"]?["vraag"]?.cent == 9)
        #expect(PouleData.maandNaam("2026-11") == "november 2026")
        #expect(PouleData.dollar(129.5) == "$1,30" || PouleData.dollar(129.5) == "$1,29")
        #expect(PouleData.dollar(5) == "$0,05")
    }

    @Test func claudeLezen() {
        let c = PouleData.leesClaude(["overOns": "x", "tip": "y", "tipVoor": 9, "toon": "plagen",
                                      "updatedAt": Timestamp(date: Date(timeIntervalSince1970: 1000))])
        #expect(c.overOns == "x" && c.tip == "y" && c.tipVoor == 9 && c.toon == "plagen")
        #expect(c.bijgewerkt == Date(timeIntervalSince1970: 1000))
        #expect(PouleData.leesClaude([:]).toon == "knipoog")
    }

    @Test func gezienLezen() {
        let g = PouleData.leesGezien(["at": Timestamp(date: Date(timeIntervalSince1970: 50)), "toestel": "iPhone",
                                      "scherm": "in de browser", "meldingen": "aan",
                                      "toestellen": ["iPhone": Timestamp(date: Date(timeIntervalSince1970: 50)),
                                                     "iPhone-app": Timestamp(date: Date(timeIntervalSince1970: 20))]])
        #expect(g.at == 50 && g.toestel == "iPhone" && g.toestellen["iPhone-app"] == 20)
    }

    @Test func betrokkenheidEnFeitenMetProefgegevens() async {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        await data.laadInzicht()
        #expect(data.inzicht?.gezien.count == Proef.spelers.count)
        let b = data.betrokkenheid()
        #expect(b.n > 0 && b.n <= 8)
        for p in Proef.spelers {
            let x = b.per[p]
            #expect(x != nil)
            #expect((x?.vol ?? -1) >= 0 && (x?.vol ?? 99) <= b.n)
            #expect((x?.laat ?? 0) + (x?.na ?? 0) <= b.n)
        }
        let f = data.seizoensfeiten()
        #expect(f.first?.0 == "Gespeeld")
        #expect(f.contains { $0.0 == "Voorsprong van nummer 1" })
    }

    @Test func claudeOpslaanInProef() async throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        await data.laadInzicht()
        var c = PouleData.ClaudeInstelling()
        c.overOns = "  hallo  "
        c.tip = "tip"
        c.toon = "netjes"
        try await data.slaClaudeOp(c)
        #expect(data.inzicht?.claude.tipVoor == data.openRonde())
        #expect(data.inzicht?.claude.toon == "netjes")
    }
}
