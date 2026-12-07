import Foundation
import Testing
@testable import Poule

/// Tests voor de iOS 26-verfijningen: Ronde-badge, live-onderbalk, centraal zoeken en Siri-teksten.
@MainActor
struct VerfijningTests {
    @Test func openTeVullenAantalDaaltNaInvullen() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let voor = data.openTeVullenAantal()
        #expect(voor > 0)

        let r = data.openRonde()
        let openLeeg = try #require(data.wedstrijden(r).first { m in
            !Tijd.opSlot(m, nu: data.tik) && !Tijd.uitgesteld(m) && !m.isWvdD && parseScore(data.voorspelling(r, data.ik)?.scores[m.id]) == nil
        })
        data.zetScore(r, openLeeg, thuis: "2")
        data.zetScore(r, openLeeg, uit: "1")
        #expect(data.openTeVullenAantal() == voor - 1)
    }

    @Test func liveBalkInfoOpProefdata() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let info = try #require(data.liveBalkInfo())
        #expect(info.ronde == 9)
        #expect(info.aantal >= 1)
        #expect(!info.kop.isEmpty)
        #expect(info.punten.hasPrefix("+"))
        #expect(info.punten.hasSuffix(" pt"))
        #expect(!info.sub.isEmpty)
        #expect(!info.kort.isEmpty)
    }

    @Test func centraalZoeken() async throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        try await data.slaProfielOp(["nick": "Proefbijnaam"])

        // deelnemer op echte naam en op bijnaam
        let opNaam = data.zoek("Speler 2")
        #expect(opNaam.deelnemers.contains("Speler 2"))

        let opBijnaam = data.zoek("proefbijnaam")
        #expect(opBijnaam.deelnemers.contains("Speler 1"))

        // club + wedstrijden van die club
        let opClub = data.zoek("duinrand")
        #expect(opClub.clubs.contains("FC Duinrand"))
        #expect(!opClub.wedstrijden.isEmpty)

        // voetballer uit selectie
        let eersteVoetballer = try #require(data.selectie("FC Duinrand").first)
        let opVoetballer = data.zoek(eersteVoetballer)
        #expect(opVoetballer.spelers.contains { $0.club == "FC Duinrand" && $0.naam == eersteVoetballer })

        // ronde via "ronde 8" en via "8"
        let opRondeTekst = data.zoek("ronde 8")
        #expect(opRondeTekst.wedstrijden.count == data.wedstrijden(8).count)
        #expect(opRondeTekst.wedstrijden.allSatisfy { $0.r == 8 })

        let opRondeGetal = data.zoek("8")
        #expect(opRondeGetal.wedstrijden.count == data.wedstrijden(8).count)
        #expect(opRondeGetal.wedstrijden.allSatisfy { $0.r == 8 })

        // onbekende tekst en leeg
        #expect(data.zoek("bestaathelemaalnietxyz").isLeeg)
        #expect(data.zoek("   ").isLeeg)
    }

    @Test func siriStandAntwoord() {
        #expect(PouleSiriTekst.standAntwoord(nil) == "Open eerst de Poule-app om je stand op te halen.")

        let eerste = WidgetMoment(
            bijgewerkt: 0, speler: "Speler 1", accentLicht: 0x0A66E0, accentDonker: 0x5AA9FF,
            ronde: 10, slot: nil, klaar: 8, deelnemers: 8, ikIngevuld: 9, ikTotaal: 9, ikKlaar: true,
            plek: 1, punten: 150, achter: 0, standLive: false, koploper: nil,
            wedstrijd: nil, wedstrijdRonde: nil
        )
        #expect(PouleSiriTekst.standAntwoord(eerste) == "Je staat 1e met 150 punten.")

        let tweedeLive = WidgetMoment(
            bijgewerkt: 0, speler: "Speler 1", accentLicht: 0x0A66E0, accentDonker: 0x5AA9FF,
            ronde: 10, slot: nil, klaar: 3, deelnemers: 8, ikIngevuld: 6, ikTotaal: 9, ikKlaar: false,
            plek: 2, punten: 142, achter: 7, standLive: true, koploper: "Speler 4",
            wedstrijd: nil, wedstrijdRonde: nil
        )
        #expect(
            PouleSiriTekst.standAntwoord(tweedeLive)
                == "Je staat 2e (live) met 142 punten, 7 punten achter Speler 4. Voor ronde 10 heb je 6 van de 9 wedstrijden ingevuld."
        )
    }
}
