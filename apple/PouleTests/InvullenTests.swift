import Foundation
import Testing
@testable import Poule

/// Invullen zoals in de app: eerst het thuisvakje, dan door naar het uitvakje.
/// Draait in de proefmodus (verzonnen gegevens, geen database).
@MainActor
struct InvullenTests {
    private func openWedstrijd(_ data: PouleData) throws -> (Int, Wedstrijd) {
        // ronde 10 van de proefgegevens staat volgende week: alles nog open
        let m = try #require(data.wedstrijden(10).first { !Tijd.opSlot($0) })
        return (10, m)
    }

    @Test func halfIngevuldBlijftStaanTotHetTweedeVakje() async throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let (r, m) = try openWedstrijd(data)

        data.zetScore(r, m, thuis: "2")
        await data.slaOp()          // gebeurt ook als je naar het volgende vakje springt
        #expect(data.vakjes(r, m) == ("2", ""), "het eerste cijfer mag niet verdwijnen")
        #expect(data.opslag == .half(1))

        data.zetScore(r, m, uit: "1")
        await data.slaOp()
        #expect(data.vakjes(r, m) == ("2", "1"))
        #expect(data.voorspelling(r, "Speler 1")?.scores[m.id] == "2-1")
        #expect(!data.heeftConcept(r, m.id))
    }

    /// Eerst lege uitslagen, daarna de eerste doelpuntenmakers van de Wedstrijd van de Dag.
    @Test func ontbrekendInVolgorde() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let ms = data.wedstrijden(10)
        #expect(data.ontbreekt(10).count == ms.count * 2, "alles leeg: twee vakjes per wedstrijd")
        let dag = try #require(ms.first { $0.isWvdD })
        for m in ms { data.zetScore(10, m, thuis: "2"); data.zetScore(10, m, uit: "0") }
        #expect(data.ontbreekt(10) == [.maker(mid: dag.id, uit: false)], "alleen de thuisploeg scoort")
        data.zetScore(10, dag, uit: "")
        #expect(data.ontbreekt(10).first == .score(mid: dag.id, uit: true))
    }

    /// Gaat het opslaan goed, dan komt er geen melding in beeld; alleen bij een fout of zonder internet.
    @Test func meldingAlleenAlsErIetsIs() {
        func na(_ nu: OpslagMelding?, _ s: PouleData.OpslagStatus, wacht: Bool = false) -> OpslagMelding? {
            OpslagMelding.volgende(nu, status: s, wachtOpInternet: wacht)
        }
        for s: PouleData.OpslagStatus in [.rust, .bezig, .opgeslagen(.now), .half(1)] {
            #expect(na(nil, s) == nil)
        }
        // fout → opnieuw proberen → gelukt
        #expect(na(nil, .fout("x")) == .fout("x"))
        #expect(na(.fout("x"), .bezig) == .opnieuw)
        #expect(na(.opnieuw, .fout("y")) == .fout("y"))
        #expect(na(.opnieuw, .opgeslagen(.now)) == .gelukt)
        // zonder internet blijft de melding staan terwijl je verder invult
        #expect(na(nil, .offline, wacht: true) == .offline)
        #expect(na(.offline, .half(1), wacht: true) == .offline)
        #expect(na(.offline, .bezig, wacht: true) == .offline)
        #expect(na(.offline, .opgeslagen(.now)) == .gelukt)
        // te laat (wedstrijd begonnen): niet zeggen dat het is opgeslagen
        #expect(na(.fout("x"), .rust) == nil)
    }

    @Test func eerstUitDanThuis() async throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let (r, m) = try openWedstrijd(data)

        data.zetScore(r, m, uit: "0")
        await data.slaOp()
        #expect(data.vakjes(r, m) == ("", "0"))
        data.zetScore(r, m, thuis: "3")
        await data.slaOp()
        #expect(data.voorspelling(r, "Speler 1")?.scores[m.id] == "3-0")
    }

    @Test func wissenHaaltDeVoorspellingWeg() async throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let (r, m) = try openWedstrijd(data)

        data.zetScore(r, m, thuis: "1")
        data.zetScore(r, m, uit: "1")
        await data.slaOp()
        #expect(data.voorspelling(r, "Speler 1")?.scores[m.id] == "1-1")
        data.zetScore(r, m, thuis: "")
        data.zetScore(r, m, uit: "")
        await data.slaOp()
        #expect(data.voorspelling(r, "Speler 1")?.scores[m.id] == nil)
        #expect(data.vakjes(r, m) == ("", ""))
    }
}
