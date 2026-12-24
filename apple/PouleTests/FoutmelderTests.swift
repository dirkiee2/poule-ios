import Foundation
import Testing
@testable import Poule

@MainActor
struct FoutmelderTests {
    @Test func stappenHooguitTwintig() {
        let f = Foutmelder.shared
        for i in 0..<30 { f.stap("stap \(i)") }
        #expect(f.stappen.count == 20)
        #expect(f.stappen.last?.hasSuffix("stap 29") == true)
        #expect(f.stappen.first?.hasSuffix("stap 10") == true)
    }

    @Test func wachtrijHooguitTien() {
        let f = Foutmelder.shared
        UserDefaults.standard.removeObject(forKey: "poule.fout.wachtrij")
        for i in 0..<15 { f.zetInWachtrij(soort: "Crash \(i)", tekst: "t", stappen: ["a"]) }
        #expect(f.wachtrij.count == 10)
        #expect(f.wachtrij.last?["soort"] as? String == "Crash 14")
        #expect(f.wachtrij.last?["bron"] as? String == "ios")
        #expect((f.wachtrij.last?["stappen"] as? [String]) == ["a"])
        UserDefaults.standard.removeObject(forKey: "poule.fout.wachtrij")
    }

    /// iOS start de app ook zelf op de achtergrond (Live Activity) en stopt hem weer: dat is geen crash.
    @Test func alleenVastgelopenAlsDeAppInBeeldWas() throws {
        let naam = "foutmelder-test"
        let d = try #require(UserDefaults(suiteName: naam))
        d.removePersistentDomain(forName: naam)
        defer { d.removePersistentDomain(forName: naam) }
        #expect(!Foutmelder.nieuweStart(d))   // allereerste start
        #expect(!Foutmelder.nieuweStart(d))   // alleen op de achtergrond gestart, daarna gestopt door iOS
        Foutmelder.zetVlag(true, d)
        Foutmelder.zetVlag(false, d)
        #expect(!Foutmelder.nieuweStart(d))   // netjes weggegaan
        Foutmelder.zetVlag(true, d)
        d.set(["10:00:00 app in beeld"], forKey: "poule.fout.stappen")
        #expect(Foutmelder.nieuweStart(d))    // gestopt terwijl hij in beeld was
        #expect(d.stringArray(forKey: "poule.fout.vorige") == ["10:00:00 app in beeld"])
        #expect(!Foutmelder.nieuweStart(d))   // één keer melden is genoeg
    }

    @Test func draadUitMetricKit() throws {
        let json = """
        {"callStacks":[{"threadAttributed":false,"callStackRootFrames":[{"binaryName":"libsystem","offsetIntoBinaryTextSegment":1}]},
        {"threadAttributed":true,"callStackRootFrames":[{"binaryName":"Poule","offsetIntoBinaryTextSegment":4242,"binaryUUID":"ABCDEF12-0000",
          "subFrames":[{"binaryName":"SwiftUI","offsetIntoBinaryTextSegment":77}]}]}]}
        """
        let r = Foutmelder.draad(Data(json.utf8))
        #expect(r == ["Vastgelopen draad:", "  Poule +4242 ABCDEF12", "  SwiftUI +77 "])
        #expect(Foutmelder.draad(Data("kapot".utf8)).isEmpty)
    }

    @Test func namen() {
        #expect(Foutmelder.exceptionNaam(6) == "EXC_BREAKPOINT")
        #expect(Foutmelder.signaalNaam(5) == "SIGTRAP")
        #expect(!Foutmelder.toestel.isEmpty)
    }
}
