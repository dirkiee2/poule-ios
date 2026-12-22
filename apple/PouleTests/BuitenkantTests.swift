import Foundation
import Testing
@testable import Poule

/// Widgets en Live Activity: wat de app klaarzet, en de afspraak met de server (poule-hulp stuurt dezelfde JSON).
@MainActor
struct BuitenkantTests {
    @Test func momentVoorDeWidgets() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let m = data.widgetMoment()
        #expect(m.deelnemers == 8)
        #expect(m.klaar >= 0 && m.klaar <= 8)
        if let r = m.ronde {
            #expect(m.ikTotaal == data.wedstrijden(r).count)
            #expect(m.ikIngevuld <= m.ikTotaal)
            #expect(m.slot != nil)
        }
        if let plek = m.plek {
            #expect(plek >= 1 && plek <= 8)
            #expect((m.achter ?? -1) >= 0)
        }
        // momentopname moet heen en terug door JSON kunnen (zo staat hij in de sleutelhanger)
        let terug = try? JSONDecoder().decode(WidgetMoment.self, from: JSONEncoder().encode(m))
        #expect(terug == m)
    }

    /// "Volgende ronde" schuift vanzelf door na een aftrap, ook als de app dicht blijft.
    @Test func momentSchuiftDoor() throws {
        var m = WidgetMoment.voorbeeld
        m.bijgewerkt = 1000
        m.standLive = false
        m.slot = 2000
        m.later = [
            RondeMoment(vanaf: 2000, ronde: 10, slot: 5000, klaar: 4, ikIngevuld: 7, ikTotaal: 9, ikKlaar: false),
            RondeMoment(vanaf: 5000, ronde: 11, slot: 9000, klaar: 0, ikIngevuld: 0, ikTotaal: 9, ikKlaar: false),
        ]
        #expect(m.op(Date(timeIntervalSince1970: 1500)) == m)
        #expect(m.op(Date(timeIntervalSince1970: 2000)).slot == 5000)
        let laatst = m.op(Date(timeIntervalSince1970: 9999))
        #expect(laatst.ronde == 11 && laatst.slot == 9000 && laatst.ikIngevuld == 0)
        #expect(laatst.punten == m.punten, "punten rekent alleen de app uit")
        // vanaf 10 minuten na de eerste aftrap staat er bij van wanneer de stand is
        #expect(laatst.standOudVanaf == Date(timeIntervalSince1970: 2600))
        m.standLive = true
        #expect(m.standOudVanaf == Date(timeIntervalSince1970: 1900))
    }

    /// Een momentopname van een oudere versie (zonder `later`) blijft leesbaar.
    @Test func oudeMomentopname() throws {
        var m = WidgetMoment.voorbeeld
        m.later = nil
        let json = try JSONEncoder().encode(m)
        #expect(!String(decoding: json, as: UTF8.self).contains("later"))
        #expect(try JSONDecoder().decode(WidgetMoment.self, from: json) == m)
    }

    @Test func momentenVooruit() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let later = try #require(data.widgetMoment().later)
        #expect(!later.isEmpty && later.count <= 12)
        #expect(later.map(\.vanaf) == later.map(\.vanaf).sorted())
        #expect(later.allSatisfy { ($0.slot ?? .infinity) > $0.vanaf })
    }

    @Test func liveStaatVanEenRonde() throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let r = data.speeldag() ?? data.startRonde()
        let s = data.rondeLiveStaat(r)
        #expect(s.pt == data.rondePunten(r, "Speler 1", live: true))
        #expect(s.n == 8)
        #expect(s.pl >= 1 && s.pl <= 8)
        #expect(s.top >= s.pt)
        // eerst wat bezig is
        if let i = s.w.firstIndex(where: { $0.st != 2 }) {
            #expect(!s.w[i...].contains { $0.st == 2 })
        }
        // Apple staat hooguit 4 kB toe voor de inhoud
        #expect(try JSONEncoder().encode(s).count < 4000)
    }

    @Test func serverJsonTeLezen() throws {
        let json = """
        {"w":[{"id":"10-2","h":"C","a":"D","st":1,"stage":0,"dd":0,"ko":1700003600,"wvdd":false},
              {"id":"10-1","h":"A","a":"B","s":"1-0","st":2,"stage":13,"dd":1700000000,"ko":1699994000,"v":"2-1","p":5,"wvdd":true}],
         "pt":5,"pl":2,"n":8,"top":7}
        """
        let s = try JSONDecoder().decode(RondeLiveAttributes.ContentState.self, from: Data(json.utf8))
        #expect(s.w.count == 2)
        #expect(s.w[0].s == nil && s.w[0].v == nil && s.w[0].p == nil)
        let h = try #require(s.hoofd)
        #expect(h.id == "10-1")
        #expect(h.standTekst == "1–0")
        // tweede helft: de klok begint 45 minuten eerder
        #expect(h.klokStart == Date(timeIntervalSince1970: 1_700_000_000 - 45 * 60))
        #expect(s.w[0].klokStart == nil)
    }

    @Test func statusTeksten() {
        var w = LiveWedstrijd(id: "1", h: "A", a: "B", s: "2-2", st: 2, stage: 38, dd: 0, ko: 0, v: nil, p: nil, wvdd: false)
        #expect(w.statusTekst == "Rust")
        #expect(w.rust)
        w.st = 3
        #expect(w.statusTekst == "Afgelopen")
        w.st = 4
        #expect(w.statusTekst == "Uitslag")
    }

    @Test func linkUitWidget() {
        let v = LinkVerzoek(link: "./?tab=" + (WidgetLink.url("stand").host() ?? ""))
        #expect(v.tab == .stand)
        let r = LinkVerzoek.vanURL(WidgetLink.url("ronde", ronde: 9))
        #expect(r?.tab == .ronde && r?.ronde == 9)
    }
}
