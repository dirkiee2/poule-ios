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
