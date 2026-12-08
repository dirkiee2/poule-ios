import Foundation
import Testing
@testable import Poule

/// Reacties bij begonnen wedstrijden (`reacties/08_Speler 2`): emoji's en opmerkingen.
@MainActor
struct ReactieTests {
    @Test func emojiInVasteVolgorde() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        let op = data.reactiesOp(8, "08-1", naar: "Speler 1")
        #expect(op.map(\.emoji) == ["🔥", "👏"])
        #expect(op.first?.van == ["Speler 2", "Speler 3"])
        #expect(data.opmerkingen(8, "08-1").map(\.p) == ["Speler 2", "Speler 3"], "oudste eerst")
        #expect(data.aantalReacties(8, "08-1") == 2 + 4)
    }

    @Test func nogEenKeerTikkenHaaltWeg() async throws {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        try await data.zetEmoji(8, "08-2", naar: "Speler 4", "😂")
        #expect(data.mijnEmoji(8, "08-2", naar: "Speler 4") == "😂")
        try await data.zetEmoji(8, "08-2", naar: "Speler 4", "😱")
        #expect(data.mijnEmoji(8, "08-2", naar: "Speler 4") == "😱")
        try await data.zetEmoji(8, "08-2", naar: "Speler 4", "😱")
        #expect(data.mijnEmoji(8, "08-2", naar: "Speler 4") == nil)
        try await data.zetOpmerking(8, "08-2", "  " + String(repeating: "a", count: 200))
        #expect(data.opmerkingen(8, "08-2").first?.t.count == 140)
        try await data.zetOpmerking(8, "08-2", "")
        #expect(data.opmerkingen(8, "08-2").isEmpty)
    }

    @Test func verborgenSpeler() {
        let d = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { d.stop() }
        d.verborgen = ["Speler 2"]
        #expect(d.opmerkingen(8, "08-1").allSatisfy { $0.p != "Speler 2" })
        #expect(d.opmerkingen(8, "08-1").map(\.p) == ["Speler 3"])
        #expect(d.naam("Speler 2") == "Speler 2")
        #expect(d.fotoBeeld("Speler 2") == nil)
    }

    @Test func emojiVanVerborgenSpelerTelenNietMee() {
        let d = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { d.stop() }
        let voor = d.aantalReacties(8, "08-1")
        var vanTwee = 0
        for naar in Proef.spelers {
            for groep in d.reactiesOp(8, "08-1", naar: naar) where groep.van.contains("Speler 2") { vanTwee += 1 }
        }
        #expect(vanTwee > 0, "de proefgegevens hebben emoji van Speler 2")
        d.verborgen = ["Speler 2"]
        for naar in Proef.spelers {
            #expect(d.reactiesOp(8, "08-1", naar: naar).allSatisfy { !$0.van.contains("Speler 2") })
        }
        // de opmerking van Speler 2 valt ook weg
        let opmerkingVanTwee = 1
        #expect(d.aantalReacties(8, "08-1") == voor - vanTwee - opmerkingVanTwee)
    }

    @Test func scheldwoordGeweigerd() async {
        let d = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { d.stop() }
        await #expect(throws: InhoudFout.scheldwoord) { try await d.zetOpmerking(8, "08-1", "wat een klootzak") }
        await #expect(throws: InhoudFout.scheldwoord) { try await d.slaProfielOp(["nick": "Klootzak"]) }
    }

    @Test func verbergenHooguitTwintig() async {
        let d = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { d.stop() }
        d.verborgen = Set((1...20).map { "Naam \($0)" })
        #expect(await d.verberg("Speler 2", true) == false)
        #expect(!d.verborgen.contains("Speler 2"))
        #expect(await d.verberg("Naam 1", false))
        #expect(await d.verberg("Speler 2", true))
        #expect(d.verborgen.contains("Speler 2"))
    }

    @Test func documentnaam() {
        #expect(PouleData.reactieId(8, "Speler 2") == "08_Speler 2")
        #expect(PouleData.reactieId(12, "X") == "12_X")
    }
}
