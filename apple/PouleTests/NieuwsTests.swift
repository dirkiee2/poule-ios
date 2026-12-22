import Foundation
import Testing
@testable import Poule

/// Nieuws (`season/nieuws`) en de korte tijd erbij (`whenShort`).
@MainActor
struct NieuwsTests {
    @Test func lijstEnFilter() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        #expect(data.nieuws().count == 5)
        #expect(data.nieuws(club: Proefdata.clubs[0]).count == 2)
        #expect(data.nieuws(club: "Bestaat niet").isEmpty)
        #expect(data.nieuws().first?.samenvatting.contains("\n") == true)
    }

    @Test func wanneer() throws {
        let nu = try #require(Tijd.ams("2026-12-03", "15:00"))
        let d = Date(timeIntervalSince1970: nu / 1000)
        #expect(Tijd.wanneer(nu - 3_600_000, nu: d) == "vandaag 14:00")
        #expect(Tijd.wanneer(nu - 24 * 3_600_000, nu: d) == "gisteren 15:00")
        #expect(Tijd.wanneer(nu - 20 * 24 * 3_600_000, nu: d).hasPrefix("13 nov"))
    }
}

/// Seizoensprijzen (`season/prijzen-half`).
@MainActor
struct PrijzenTests {
    @Test func prijzenGelezen() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let pz = try #require(data.prijzen("half"))
        #expect(pz.upto == 8)
        #expect(pz.prijzen.count == 2)
        let stand = data.stand(tot: 8, extras: true)
        let kampioen = try #require(stand.first)
        #expect(pz.prijzen[0].waarde == String(kampioen.pts), "getal wordt tekst, en klopt met de stand")
        #expect(pz.prijzen[0].winnaars == stand.filter { $0.rank == 1 }.map(\.p))
        #expect(!pz.prijzen[1].winnaars.isEmpty)
        #expect(data.prijzen("eind") == nil)
        #expect(data.prijzenVoorThuis()?.soort == "half", "twee dagen oud: nog op Thuis")
    }
}
