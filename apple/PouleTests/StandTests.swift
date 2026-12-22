import Foundation
import JavaScriptCore
import Testing
@testable import Poule

/// Het klassement van de app moet gelijk zijn aan `ranking` uit punten.mjs (dat ook de meldingentaak gebruikt).
@MainActor
struct StandTests {
    private func jsStand(_ D: [String: Any], tot: Int, nu: Double) throws -> [[String: Any]] {
        let url = try #require(([Bundle.main] + Bundle.allBundles).lazy
            .compactMap { $0.url(forResource: "punten", withExtension: "mjs") }.first)
        let bron = try String(contentsOf: url, encoding: .utf8)
        let ctx = try #require(JSContext())
        ctx.evaluateScript(PouleKern.zonderExport(bron))
        ctx.evaluateScript("function __test(D, upto, now) { D.kickoff = m => m._ko; return makeScoring(D).ranking(upto, true, now); }")
        let r = ctx.objectForKeyedSubscript("__test").call(withArguments: [D, tot, nu])
        return try #require(r?.toArray() as? [[String: Any]])
    }

    @Test func klassementGelijkAanPuntenMjs() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let laatste = data.laatsteAfgeslotenRonde()
        #expect(laatste == 8, "proefgegevens: ronde 5 t/m 8 zijn gespeeld")
        #expect(data.rondesBezig() == [9])

        for tot in [5, 6, 8] {
            let app = data.stand(tot: tot, extras: true)
            let js = try jsStand(data.scoringGegevens(live: false), tot: tot, nu: Tijd.nuMs())
            #expect(app.count == js.count)
            for (a, b) in zip(app, js) {
                #expect(a.p == b["p"] as? String, "ronde \(tot)")
                #expect(a.pts == (b["pts"] as? NSNumber)?.intValue, "\(a.p) na ronde \(tot)")
                #expect(a.medals == (b["medals"] as? NSNumber)?.intValue, "\(a.p) na ronde \(tot)")
                #expect(a.rank == (b["rank"] as? NSNumber)?.intValue, "\(a.p) na ronde \(tot)")
            }
        }
    }

    @Test func liveTeltMeeInDeTussenstand() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        #expect(data.ietsLive())
        let officieel = data.stand(tot: 8, extras: true)
        let live = data.stand(tot: 99, extras: true, live: true)
        let totaalOfficieel = officieel.reduce(0) { $0 + $1.pts }
        let totaalLive = live.reduce(0) { $0 + $1.pts }
        #expect(totaalLive >= totaalOfficieel)
        // live punten van ronde 9 zijn de som van de punten per wedstrijd (met live stand)
        for p in Proef.spelers {
            let som = data.wedstrijden(9).reduce(0) { $0 + (data.punten(9, $1, p)?.pts ?? 0) }
            #expect(data.rondePunten(9, p, live: true) == som, "\(p)")
        }
        // Zoeken en de deelnemerspagina tonen dezelfde stand als Thuis en Stand
        #expect(data.standNu().map(\.pts) == live.map(\.pts))
        #expect(data.standVan("Speler 1")?.pts == live.first { $0.p == "Speler 1" }?.pts)
    }
}
