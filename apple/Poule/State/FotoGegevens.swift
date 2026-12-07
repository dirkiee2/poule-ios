import UIKit
@preconcurrency import FirebaseFirestore

/// Profielfoto's zoals de webapp (`fotoOf`, `fotoGroot`, `pickFoto`):
/// - klein: 240×240 jpeg als tekst in `profiles/<naam>.foto` (hooguit 20.000 tekens, de app maakt hem ≤ 18.000);
/// - groot: 720×720 in `fotos/<naam>` {f, k}, alleen geladen als iemand op de foto tikt.
///   `k` hoort bij de kleine foto, zodat een oude grote foto nooit bij een nieuwe kleine verschijnt.
extension PouleData {
    enum FotoFout: Error { case lukteNiet }

    private static let fotoBegin = "data:image/jpeg;base64,"

    /// Zelfde controle als de databaseregels: `^data:image/jpeg;base64,[A-Za-z0-9+/=]+$`.
    static func geldigeFoto(_ f: String) -> Bool {
        guard f.hasPrefix(fotoBegin), f.utf8.count > fotoBegin.utf8.count else { return false }
        return f.utf8.dropFirst(fotoBegin.utf8.count).allSatisfy { b in
            (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b == 43 || b == 47 || b == 61
        }
    }

    /// `fotoKey`: lengte + de laatste 24 tekens.
    static func fotoSleutel(_ f: String) -> String { "\(f.utf16.count):\(String(f.suffix(24)))" }

    static func beeld(_ f: String) -> UIImage? {
        guard geldigeFoto(f), let d = Data(base64Encoded: String(f.dropFirst(fotoBegin.count))) else { return nil }
        return UIImage(data: d)
    }

    /// De kleine foto als plaatje (onthouden zolang de foto hetzelfde is).
    func fotoBeeld(_ p: String) -> UIImage? {
        guard !verborgen.contains(p), let f = fotos[p] else { return nil }
        let k = Self.fotoSleutel(f)
        if let c = fotoBeelden[p], c.k == k { return c.img }
        guard let img = Self.beeld(f) else { return nil }
        fotoBeelden[p] = (k, img)
        return img
    }

    /// De scherpe versie uit `fotos/<naam>`, alleen als hij bij de huidige kleine foto hoort.
    func groteFoto(_ p: String) async -> UIImage? {
        guard !proef, !verborgen.contains(p), let f = fotos[p] else { return nil }
        let k = Self.fotoSleutel(f)
        let ref = Firestore.firestore().collection("fotos").document(p)
        let groot: String? = await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            ref.getDocument { snap, _ in
                let x = snap?.data()
                let ok = (x?["k"] as? String) == k
                c.resume(returning: ok ? x?["f"] as? String : nil)
            }
        }
        guard let groot else { return nil }
        return Self.beeld(groot)
    }

    /// Vierkant uitsnijden (midden), verkleinen en als jpeg-tekst maken die binnen `grens` tekens blijft.
    static func maakFoto(_ img: UIImage, maat: CGFloat, grens: Int, start: CGFloat) -> String? {
        let w = img.size.width, h = img.size.height
        let zijde = min(w, h)
        guard zijde > 0 else { return nil }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let vierkant = UIGraphicsImageRenderer(size: CGSize(width: maat, height: maat), format: fmt).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: maat, height: maat))
            let s = maat / zijde
            img.draw(in: CGRect(x: -(w - zijde) / 2 * s, y: -(h - zijde) / 2 * s, width: w * s, height: h * s))
        }
        var q = start
        while q > 0.35 {
            if let d = vierkant.jpegData(compressionQuality: q) {
                let u = fotoBegin + d.base64EncodedString()
                if u.utf8.count <= grens { return u }
            }
            q -= 0.08
        }
        return nil
    }

    /// Nieuwe eigen profielfoto (`pickFoto`).
    func zetFoto(_ img: UIImage) async throws {
        guard let klein = Self.maakFoto(img, maat: 240, grens: 18_000, start: 0.82) else { throw FotoFout.lukteNiet }
        if !proef, let groot = Self.maakFoto(img, maat: 720, grens: 150_000, start: 0.85) {
            let ref = Firestore.firestore().collection("fotos").document(ik)
            let velden: [String: Any] = ["f": groot, "k": Self.fotoSleutel(klein)]
            // lukt de grote niet, dan blijft de kleine gewoon werken (zoals in de webapp)
            _ = try? await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                ref.setData(velden) { fout in
                    if let fout { c.resume(throwing: fout) } else { c.resume() }
                }
            }
        }
        try await slaProfielOp(["foto": klein])
    }

    func verwijderFoto() async throws {
        if !proef { Firestore.firestore().collection("fotos").document(ik).delete(completion: nil) }
        try await slaProfielOp(["foto": FieldValue.delete()])
    }

    /// Proefmodus: een paar verzonnen foto's (gekleurd vlak met een letter).
    func zetProefFotos(_ spelers: [String]) {
        let kleuren: [UIColor] = [.systemTeal, .systemOrange, .systemPurple]
        for (i, p) in spelers.prefix(3).enumerated() {
            let r = UIGraphicsImageRenderer(size: CGSize(width: 240, height: 240))
            let img = r.image { _ in
                kleuren[i].setFill()
                UIRectFill(CGRect(x: 0, y: 0, width: 240, height: 240))
                let tekst = NSAttributedString(string: String(p.suffix(1)), attributes: [
                    .font: UIFont.systemFont(ofSize: 120, weight: .heavy), .foregroundColor: UIColor.white,
                ])
                let m = tekst.size()
                tekst.draw(at: CGPoint(x: (240 - m.width) / 2, y: (240 - m.height) / 2))
            }
            if let f = Self.maakFoto(img, maat: 240, grens: 18_000, start: 0.82) { fotos[p] = f }
        }
    }
}
