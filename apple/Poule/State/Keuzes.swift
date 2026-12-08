import Foundation
@preconcurrency import FirebaseFirestore

/// De keuzes van één deelnemer uit het eerste scherm (`users/<uid>`): akkoord met de spelregels, mag Claude de naam
/// gebruiken, en wie je hebt verborgen. Zelfde velden als in de webapp.
struct Keuzes: Equatable, Sendable {
    /// Versie van de spelregels. Verandert die, dan vraagt de app opnieuw om akkoord.
    static let versie = "2026-12"

    var akkoord: String?
    var ai: Bool?
    var verborgen: Set<String> = []
    /// `verborgen` is bewust gezet (ook als de lijst leeg is): dan gaat hij altijd mee naar de database en wint hij
    /// van een oudere lijst op de server.
    var verborgenGezet = false

    init(_ d: [String: Any]? = nil) {
        akkoord = d?["akkoord"] as? String
        ai = d?["ai"] as? Bool
        verborgen = Set((d?["verborgen"] as? [String]) ?? [])
        verborgenGezet = d?["verborgen"] != nil
    }

    /// Alles ingevuld: akkoord met de huidige spelregels en een keuze voor Claude.
    var klaar: Bool { akkoord == Self.versie && ai != nil }

    /// Alleen de gezette velden, om samen te voegen in `users/<uid>`. `serverAi` = wat de database nu als `ai` heeft
    /// (`nil` = nog niets). `aiAt` (servertijd) gaat alleen mee als `ai` verandert of voor het eerst gezet wordt:
    /// de databaseregel eist dat `aiAt`, als hij verandert, precies de servertijd is.
    func velden(serverAi: Bool?) -> [String: Any] {
        var v: [String: Any] = [:]
        if let akkoord { v["akkoord"] = akkoord }
        if let ai {
            v["ai"] = ai
            if ai != serverAi { v["aiAt"] = FieldValue.serverTimestamp() }
        }
        if verborgenGezet || !verborgen.isEmpty { v["verborgen"] = verborgen.sorted() }
        return v
    }

    // MARK: - Lokaal bewaren (proefmodus, of als de database het (nog) weigert)

    /// JSON met dezelfde vorm als het document (zonder `aiAt`).
    var json: Data? {
        var v: [String: Any] = [:]
        if let akkoord { v["akkoord"] = akkoord }
        if let ai { v["ai"] = ai }
        if verborgenGezet || !verborgen.isEmpty { v["verborgen"] = verborgen.sorted() }
        return try? JSONSerialization.data(withJSONObject: v)
    }

    init(json: Data?) {
        let d = json.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        self.init(d)
    }

    /// Lokale keuzes samengevoegd met het serverdocument: de server wint als hij het veld heeft, behalve voor
    /// `verborgen` als dat lokaal bewust gezet is maar de database het nog niet heeft aangenomen.
    static func samen(lokaal: Keuzes, server: [String: Any]?) -> Keuzes {
        let s = Keuzes(server)
        var k = lokaal
        if let a = s.akkoord { k.akkoord = a }
        if let a = s.ai { k.ai = a }
        if !lokaal.verborgenGezet, server?["verborgen"] != nil { k.verborgen = s.verborgen }
        return k
    }
}
