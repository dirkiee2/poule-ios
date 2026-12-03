import Foundation
@preconcurrency import FirebaseFirestore

/// Wedstrijdverslagen (`season/verslag-rXX`, van VI.nl of als reserve Flashscore) en tijdens de wedstrijd het live
/// verloop van Flashscore (`season/live-fs`), zoals `vsRep`, `verslagModal` en `lineupView` in de webapp.
extension PouleData {
    struct Gebeurtenis: Identifiable, Sendable {
        let id: Int
        let t: String        // minuut zoals "45+2'"
        let k: String        // goal, pen, eigen, mis, geel, rood, geelrood, wissel
        let s: String        // h of a
        let p: String
        let x: String        // assist, of wie eruit ging bij een wissel

        var isDoelpunt: Bool { k == "goal" || k == "pen" || k == "eigen" }
        /// Voor welke ploeg telt het doelpunt (een eigen doelpunt telt voor de tegenstander).
        var voor: String { k == "eigen" ? (s == "h" ? "a" : "h") : s }
        var minuut: Double { Self.minuut(t) }

        /// "45+2'" → 45,02 (`vsMin`).
        static func minuut(_ t: String) -> Double {
            let delen = t.split(separator: "+", maxSplits: 1)
            let hoofd = Double(delen.first.map { $0.filter(\.isNumber) } ?? "") ?? 0
            let extra = delen.count > 1 ? (Double(delen[1].filter(\.isNumber)) ?? 0) : 0
            return hoofd + extra / 100
        }
    }

    struct Opstelling: Sendable {
        struct Speler: Identifiable, Sendable {
            var id: String { n }
            let n: String
            let nr: String
        }
        let basis: [Speler]
        let bank: [Speler]
        let formatie: String
    }

    struct Verslag: Sendable {
        let staat: String            // klaar, bezig, gepland, uitgesteld, gestaakt
        let score: (Int, Int)?
        let rust: String
        let gebeurtenissen: [Gebeurtenis]
        let opstelling: (h: Opstelling, a: Opstelling)?
        let bron: String              // "VI.nl" of "Flashscore"
        let url: String
        let live: Bool
        let minuut: String            // alleen live
    }

    static func verslagId(_ r: Int) -> String { "verslag-r" + pad2(r) }
    static func videoId(_ r: Int) -> String { "video-r" + pad2(r) }

    /// Het verslag van een wedstrijd; tijdens de wedstrijd (live automatisch) het verloop van Flashscore.
    func verslag(_ r: Int, _ m: Wedstrijd) -> Verslag? {
        let ruw = (seizoen[Self.verslagId(r)]?["m"] as? [String: Any])?[m.id] as? [String: Any]
        let vi: [String: Any]? = (ruw?["state"] as? String) == "niet gevonden" ? nil : ruw
        let opst = opstelling(vi)
        // live: Flashscore, zolang VI.nl de wedstrijd nog niet als klaar heeft
        if !handmatigLive, Tijd.begonnen(m, nu: tik), parseScore(m.result) == nil,
           let f = liveFs[m.id], let sc = f["score"] as? String, (num(f["st"]) ?? 0) >= 2,
           (vi?["state"] as? String) != "klaar" {
            let st = num(f["st"]) ?? 0
            let stage = num(f["stage"]) ?? 0
            let staat: String = st == 3 ? "klaar" : (stage == 38 ? "rust" : "bezig")
            let l = live(r, m)
            return Verslag(staat: staat, score: parseScore(sc), rust: "", gebeurtenissen: gebeurtenissen(f["ev"]),
                           opstelling: opst, bron: "Flashscore", url: "", live: true, minuut: l?.minuut ?? "")
        }
        guard let vi else { return nil }
        let src = vi["src"] as? String == "fs" ? "Flashscore" : "VI.nl"
        return Verslag(staat: vi["state"] as? String ?? "", score: parseScore(vi["score"] as? String ?? m.result),
                       rust: vi["ht"] as? String ?? "", gebeurtenissen: gebeurtenissen(vi["ev"]), opstelling: opst,
                       bron: src, url: vi["url"] as? String ?? "", live: false, minuut: "")
    }

    /// Is er iets te laten zien (verslag, live verloop, opstelling of video)? (`vsBtn`)
    func heeftVerslag(_ r: Int, _ m: Wedstrijd) -> Bool {
        guard let v = verslag(r, m) else { return !videos(r, m).isEmpty }
        return v.live || !v.gebeurtenissen.isEmpty || v.score != nil || v.opstelling != nil || !videos(r, m).isEmpty
    }

    struct Video: Identifiable, Sendable {
        var id: String { slug }
        let slug: String
        let titel: String
        let soort: String     // samenvatting, interview
        let lang: Bool
        let duur: String

        var label: String { soort == "interview" ? "Interview" : (lang ? "Lange samenvatting" : "Samenvatting") }
        var url: URL? { URL(string: "https://www.eyecons.com/videos/" + (slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug)) }
    }

    /// Samenvattingen en interviews van Eyecons (`season/video-rXX`).
    func videos(_ r: Int, _ m: Wedstrijd) -> [Video] {
        let lijst = (seizoen[Self.videoId(r)]?["m"] as? [String: Any])?[m.id] as? [[String: Any]] ?? []
        return lijst.compactMap { v in
            guard let slug = v["slug"] as? String, !slug.isEmpty else { return nil }
            return Video(slug: slug, titel: v["title"] as? String ?? "", soort: v["cat"] as? String ?? "",
                         lang: v["lang"] as? Bool ?? false, duur: v["len"] as? String ?? "")
        }
    }

    private func gebeurtenissen(_ ruw: Any?) -> [Gebeurtenis] {
        let lijst = ruw as? [[String: Any]] ?? []
        return lijst.enumerated().map { i, e in
            Gebeurtenis(id: i, t: e["t"] as? String ?? "", k: e["k"] as? String ?? "", s: e["s"] as? String ?? "h",
                        p: e["p"] as? String ?? "", x: e["x"] as? String ?? "")
        }
    }

    private func opstelling(_ vi: [String: Any]?) -> (h: Opstelling, a: Opstelling)? {
        guard let lu = vi?["lu"] as? [String: Any],
              let h = kant(lu["h"]), let a = kant(lu["a"]), !h.basis.isEmpty || !a.basis.isEmpty else { return nil }
        return (h, a)
    }

    private func kant(_ ruw: Any?) -> Opstelling? {
        guard let d = ruw as? [String: Any] else { return nil }
        func spelers(_ x: Any?) -> [Opstelling.Speler] {
            (x as? [[String: Any]] ?? []).map { s in
                let nr: String
                if let n = s["nr"] as? NSNumber { nr = n.stringValue } else { nr = s["nr"] as? String ?? "" }
                return Opstelling.Speler(n: s["n"] as? String ?? "", nr: nr)
            }
        }
        return Opstelling(basis: spelers(d["xi"]), bank: spelers(d["bank"]), formatie: d["f"] as? String ?? "")
    }

    private func num(_ x: Any?) -> Int? { (x as? NSNumber)?.intValue }
}
