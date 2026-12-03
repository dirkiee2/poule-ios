import Testing
import UIKit
@testable import Poule

/// Profielfoto's: zelfde controle en sleutel als de webapp en de databaseregels.
@MainActor
struct FotoTests {
    @Test func controle() {
        #expect(PouleData.geldigeFoto("data:image/jpeg;base64,QUJD+/="))
        #expect(!PouleData.geldigeFoto("data:image/jpeg;base64,"))
        #expect(!PouleData.geldigeFoto("data:image/png;base64,QUJD"))
        #expect(!PouleData.geldigeFoto("data:image/jpeg;base64,QU JD"))
        #expect(!PouleData.geldigeFoto("data:image/jpeg;base64,QUJD\"><script>"))
    }

    @Test func sleutelZoalsFotoKey() {
        // fotoKey(f) = f.length + ':' + f.slice(-24)
        let f = "data:image/jpeg;base64," + String(repeating: "A", count: 30) + "xyz"
        #expect(PouleData.fotoSleutel(f) == "\(f.count):" + String(repeating: "A", count: 21) + "xyz")
    }

    @Test func maakFotoBinnenDeGrens() throws {
        let img = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600)).image { c in
            for i in 0..<30 {
                UIColor(hue: CGFloat(i) / 30, saturation: 0.8, brightness: 0.9, alpha: 1).setFill()
                c.fill(CGRect(x: i * 30, y: (i * 37) % 500, width: 60, height: 100))
            }
        }
        let klein = try #require(PouleData.maakFoto(img, maat: 240, grens: 18_000, start: 0.82))
        #expect(klein.utf8.count <= 18_000)
        #expect(PouleData.geldigeFoto(klein))
        let terug = try #require(PouleData.beeld(klein))
        #expect(terug.size.width * terug.scale == 240)
        #expect(terug.size.height * terug.scale == 240)
    }

    @Test func proefHeeftFotos() {
        let data = PouleData(ik: "Speler 1", spelers: Proef.spelers, email: "", proef: true)
        defer { data.stop() }
        #expect(data.fotos.count == 3)
        #expect(data.fotoBeeld(Proef.spelers[1]) != nil)
        #expect(data.fotoBeeld("Speler 1") == nil)
    }
}
