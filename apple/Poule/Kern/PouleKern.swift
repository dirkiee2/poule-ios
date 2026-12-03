import Foundation
import JavaScriptCore

/// De puntentelling van de poule. Rekent met `kern/punten.mjs`: een letterlijke kopie van
/// `scripts/punten.mjs` uit de webapp-repository, uitgevoerd met JavaScriptCore.
/// Zo rekent de iPhone met precies dezelfde code als de meldingentaak. Nooit zelf in Swift overtypen.
@MainActor
final class PouleKern {
    static let gedeeld = PouleKern()

    struct Uitkomst: Equatable, Sendable {
        let pts: Int
        let base: Int
        var hitH = false
        var hitA = false
        /// Goud: exacte uitslag (bij de Wedstrijd van de Dag ook de doelpuntenmakers goed).
        var perfect = false
        var cat = ""

        enum Niveau: Sendable { case exact, goed, iets, niets }
        /// Kleur van het puntenbolletje (`tier` in de webapp).
        var niveau: Niveau { perfect ? .exact : base >= 5 ? .goed : pts > 0 ? .iets : .niets }
        var bonus: Int { pts - base }
    }

    /// Punten per ronde per speler, rondewinnaars en extra punten, met `makeScoring` uit punten.mjs.
    /// `D` zoals punten.mjs hem verwacht; elke wedstrijd heeft `_ko` (aftrap in ms) voor `D.kickoff`.
    static let overzichtJS = """
    function __overzicht(D, Dlive, now) {
      D.kickoff = m => m._ko; Dlive.kickoff = m => m._ko;
      const s = makeScoring(D), sl = makeScoring(Dlive);
      const rp = {}, rpLive = {}, winnaars = {};
      for (const r of s.roundNums()) {
        rp[r] = {}; rpLive[r] = {};
        for (const p of D.players) { rp[r][p] = s.roundPoints(r, p); rpLive[r][p] = sl.roundPoints(r, p); }
        winnaars[r] = s.medalWinners(r, now);
      }
      const ex = {};
      for (const x of s.ranking(0, true, now)) ex[x.p] = x.ex;
      return { rp, rpLive, winnaars, ex };
    }
    """

    struct Overzicht: Sendable {
        var rp: [Int: [String: Int]] = [:]
        var rpLive: [Int: [String: Int]] = [:]
        var winnaars: [Int: [String]] = [:]
        var extra: [String: Int] = [:]
    }

    func overzicht(officieel: [String: Any], live: [String: Any], nu: Double) -> Overzicht {
        var o = Overzicht()
        guard let r = overzichtFn.call(withArguments: [officieel, live, nu]), r.isObject,
              let d = r.toDictionary() as? [String: Any] else { return o }
        func per(_ x: Any?) -> [Int: [String: Int]] {
            var u: [Int: [String: Int]] = [:]
            for (k, v) in x as? [String: Any] ?? [:] {
                guard let rn = Int(k), let pv = v as? [String: Any] else { continue }
                u[rn] = pv.compactMapValues { ($0 as? NSNumber)?.intValue }
            }
            return u
        }
        o.rp = per(d["rp"])
        o.rpLive = per(d["rpLive"])
        for (k, v) in d["winnaars"] as? [String: Any] ?? [:] {
            if let rn = Int(k) { o.winnaars[rn] = v as? [String] ?? [] }
        }
        for (k, v) in d["ex"] as? [String: Any] ?? [:] {
            if let n = v as? NSNumber { o.extra[k] = n.intValue }
        }
        return o
    }

    /// Alleen voor de weergave (categorie en kleur), zelfde regels als `calc` in public/app.js.
    /// Gebruikt de functies uit punten.mjs; de punten zelf komen altijd uit `calc` van punten.mjs.
    static let uitlegJS = """
    function __uitleg(m, p) {
      const c = calc(m, p); if (!c) return null;
      const r = parseScore(m.result), w = m.type === 'WvdD';
      const ps = p && p.scores ? parseScore(p.scores[m.id]) : null;
      let cat = 'Niet ingevuld';
      if (ps) {
        const sg = x => Math.sign(x[0] - x[1]);
        if (ps[0] === r[0] && ps[1] === r[1]) cat = 'Exacte uitslag';
        else if (sg(ps) === sg(r)) cat = sg(r) === 0 ? 'Gelijkspel goed' : (ps[0] === r[0] || ps[1] === r[1]) ? 'Winnaar + goals van één ploeg' : 'Winnaar goed';
        else if (ps[0] === r[0]) cat = 'Goals thuisploeg goed';
        else if (ps[1] === r[1]) cat = 'Goals uitploeg goed';
        else cat = 'Niets goed';
      }
      let hitH = false, hitA = false;
      if (w && p) { const sp = scPred(p, m), none = x => !String(x || '').trim(); hitH = r[0] > 0 ? sameScorer(sp.h, m.scorerHome) : !!ps && none(sp.h); hitA = r[1] > 0 ? sameScorer(sp.a, m.scorerAway) : !!ps && none(sp.a); }
      const perfect = c.base >= 10 && (!w || ((r[0] === 0 || hitH) && (r[1] === 0 || hitA)));
      return { pts: c.pts, base: c.base, hitH, hitA, perfect, cat };
    }
    """

    private let context: JSContext
    private let calcFn: JSValue
    private let uitlegFn: JSValue
    private let overzichtFn: JSValue
    private let sameScorerFn: JSValue
    private let isEdFn: JSValue

    init(bron: String? = nil) {
        let tekst = bron ?? PouleKern.laadBron()
        guard let ctx = JSContext() else { fatalError("JavaScriptCore start niet") }
        ctx.exceptionHandler = { _, fout in
            print("PouleKern JS-fout: \(fout?.toString() ?? "?")")
        }
        // punten.mjs is een module ("export function …"); JavaScriptCore draait hem als gewoon script
        ctx.evaluateScript(PouleKern.zonderExport(tekst))
        ctx.evaluateScript(PouleKern.uitlegJS)
        ctx.evaluateScript(PouleKern.overzichtJS)
        context = ctx
        calcFn = ctx.objectForKeyedSubscript("calc")
        uitlegFn = ctx.objectForKeyedSubscript("__uitleg")
        overzichtFn = ctx.objectForKeyedSubscript("__overzicht")
        sameScorerFn = ctx.objectForKeyedSubscript("sameScorer")
        isEdFn = ctx.objectForKeyedSubscript("isEd")
    }

    static func zonderExport(_ tekst: String) -> String {
        tekst.replacingOccurrences(of: #"(?m)^export\s+"#, with: "", options: .regularExpression)
    }

    private static func laadBron() -> String {
        for bundel in [Bundle.main] + Bundle.allBundles {
            if let url = bundel.url(forResource: "punten", withExtension: "mjs"),
               let tekst = try? String(contentsOf: url, encoding: .utf8) {
                return tekst
            }
        }
        fatalError("punten.mjs ontbreekt in de app")
    }

    /// Punten voor één wedstrijd. `wedstrijd` en `voorspelling` in de vorm van de database
    /// (zoals `m` en `p` in punten.mjs). Geen uitslag → nil.
    func calc(wedstrijd: [String: Any], voorspelling: [String: Any]?) -> Uitkomst? {
        let p: Any = voorspelling ?? NSNull()
        guard let r = calcFn.call(withArguments: [wedstrijd, p]), r.isObject,
              let pts = r.objectForKeyedSubscript("pts")?.toInt32(),
              let base = r.objectForKeyedSubscript("base")?.toInt32() else { return nil }
        return Uitkomst(pts: Int(pts), base: Int(base))
    }

    /// Punten met categorie en kleur, voor de schermen.
    func uitleg(wedstrijd: [String: Any], voorspelling: [String: Any]?) -> Uitkomst? {
        let p: Any = voorspelling ?? NSNull()
        guard let r = uitlegFn.call(withArguments: [wedstrijd, p]), r.isObject,
              let pts = r.objectForKeyedSubscript("pts")?.toInt32(),
              let base = r.objectForKeyedSubscript("base")?.toInt32() else { return nil }
        return Uitkomst(pts: Int(pts), base: Int(base),
                        hitH: r.objectForKeyedSubscript("hitH")?.toBool() ?? false,
                        hitA: r.objectForKeyedSubscript("hitA")?.toBool() ?? false,
                        perfect: r.objectForKeyedSubscript("perfect")?.toBool() ?? false,
                        cat: r.objectForKeyedSubscript("cat")?.toString() ?? "")
    }

    func zelfdeMaker(_ a: String, _ b: String) -> Bool {
        sameScorerFn.call(withArguments: [a, b])?.toBool() ?? false
    }

    func isEigenDoelpunt(_ naam: String) -> Bool {
        isEdFn.call(withArguments: [naam])?.toBool() ?? false
    }
}
