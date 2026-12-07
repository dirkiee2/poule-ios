import Testing
@testable import Poule

struct WoordfilterTests {
    @Test func bevatScheldwoord() {
        #expect(Woordfilter.bevat("KLOOTZAK!"))
        #expect(Woordfilter.bevat("wat een klootzak"))
        #expect(Woordfilter.bevat("Kl\u{00F6}\u{00F6}tzak? nee: tyfus"))
    }

    @Test func alleenHeleWoorden() {
        #expect(!Woordfilter.bevat("kuttenberg"))
        #expect(!Woordfilter.bevat("Rikkert scoorde"))
        #expect(!Woordfilter.bevat("Speler 1"))
    }

    @Test func maskeert() {
        #expect(Woordfilter.maskeer("wat een klootzak!") == "wat een k*******!")
        #expect(Woordfilter.maskeer("Rikkert scoorde") == "Rikkert scoorde")
        #expect(Woordfilter.maskeer("Fuck dit") == "F*** dit")
    }
}
