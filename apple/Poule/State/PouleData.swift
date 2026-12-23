import Foundation
import Observation
import UIKit
@preconcurrency import FirebaseFirestore

/// Alle gegevens van de poule die de app laat zien, en het opslaan van voorspellingen.
/// Leest en schrijft precies zoals de webapp (`subscribe`, `syncMatchPredsSub`, `savePreds` in public/app.js):
/// - `preds` (oude opslag, hele seizoen) + `matchpreds` (eigen voorspellingen, en die van anderen van
///   begonnen wedstrijden van de laatste 14 dagen) worden samengevoegd;
/// - opslaan gaat naar `preds` én `matchpreds` + `predstatus`.
@MainActor
@Observable
final class PouleData {
    let ik: String
    let spelers: [String]
    let email: String
    let proef: Bool

    private(set) var rondes: [Int: Ronde] = [:] { didSet { versie &+= 1 } }
    private(set) var geladen = false
    private(set) var laadFout: String?
    private(set) var predStatus: [String: (filled: Set<String>, scOk: Set<String>)] = [:]
    private(set) var selecties: [String: [(groep: String, namen: [String])]] = [:]
    private(set) var bijnamen: [String: String] = [:]
    /// Lievelingsclub per deelnemer (`profiles/<naam>.fav`).
    private(set) var lievelingsclubs: [String: String] = [:]
    /// Eigen profiel (`profiles/<naam>`): bijnaam, lievelingsclub, startTab, …
    private(set) var mijnProfiel: [String: Any] = [:]
    private(set) var liveFs: [String: [String: Any]] = [:] { didSet { versie &+= 1 } }
    private(set) var handmatigLive = false { didSet { versie &+= 1 } }
    private(set) var handmatig: [String: [String: [String: Any]]] = [:] { didSet { versie &+= 1 } }
    /// Voorspelling eindstand + topscorer per deelnemer (`extras/<naam>`) en de echte eindstand (`season/final`).
    private(set) var extras: [String: [String: Any]] = [:] { didSet { versie &+= 1 } }
    private(set) var finale: [String: Any]? { didSet { versie &+= 1 } }
    /// Om de minuut opnieuw rekenen (aftellen, op slot gaan, live minuut).
    private(set) var tik = Date.now { didSet { versie &+= 1 } }
    /// Losse documenten uit `season/` (terugblik, voorbeschouwing, …), pas geladen als een scherm erom vraagt.
    private(set) var seizoen: [String: [String: Any]] = [:]
    @ObservationIgnored private var seizoenVolg: [String: ListenerRegistration] = [:]
    /// Reacties per ronde en deelnemer (`reacties/09_Dirk`), zie ReactieGegevens.swift.
    var reacties: [Int: [String: Reactie]] = [:]
    @ObservationIgnored var reactieVolg: [Int: [ListenerRegistration]] = [:]
    /// Telt op bij elke wijziging van de gegevens; berekeningen (stand) worden per versie onthouden.
    @ObservationIgnored private(set) var versie = 0
    @ObservationIgnored var overzichtCache: (versie: Int, o: PouleKern.Overzicht)?
    @ObservationIgnored var verloopCache: [Int: (versie: Int, v: [VerloopMoment])] = [:]
    @ObservationIgnored var gelukCache: (sleutel: String, g: Geluk)?
    /// Kleine profielfoto per deelnemer (`profiles/<naam>.foto`, jpeg als tekst), zie FotoGegevens.swift.
    var fotos: [String: String] = [:]
    @ObservationIgnored var fotoBeelden: [String: (k: String, img: UIImage)] = [:]
    /// Verborgen deelnemers (hooguit 20): zelfde lijst als `Sessie.keuzes.verborgen` (`users/<uid>`), zie Melden.swift.
    /// `IngelogdScherm` houdt ze gelijk; `verberg` bewaart via `bewaarVerborgen`.
    var verborgen: Set<String> = [] { didSet { versie &+= 1 } }
    @ObservationIgnored var bewaarVerborgen: (@MainActor (Set<String>) async -> Void)?
    /// Beheerder (mag `beheer/` lezen; zo staat er geen e-mailadres in de app), zie BeheerGegevens.swift.
    var isBeheerder = false
    /// Webadres van poule-hulp bij Cloudflare (`season/app.hulpUrl`), voor herinneringen en testmeldingen.
    var hulpUrl: String?
    /// Beheer → Inzicht, geladen zodra de beheerder het opent.
    var inzicht: Inzicht?
    /// Wedstrijden zoals ze in de database staan, zodat opslaan door de beheerder geen velden kwijtraakt.
    @ObservationIgnored var ruweWedstrijden: [Int: [[String: Any]]] = [:]

    // samengevoegde voorspellingen, sleutel "08_Speler 1"
    private(set) var voorspellingen: [String: Voorspelling] = [:] { didSet { versie &+= 1 } }
    private var ruwPreds: [String: Voorspelling] = [:]
    private var mpEigen: [String: [String: Any]] = [:]
    private var mpBegonnen: [String: [String: Any]] = [:]

    // concept: wat de speler zelf heeft aangeraakt en nog niet is opgeslagen
    struct Concept: Equatable {
        var scores: [String: (String, String)] = [:]
        var makers: [String: Voorspelling.Makers] = [:]
        static func == (a: Concept, b: Concept) -> Bool {
            a.makers == b.makers && a.scores.keys == b.scores.keys
                && a.scores.allSatisfy { k, v in b.scores[k].map { $0 == v } ?? false }
        }
    }
    private(set) var concepten: [Int: Concept] = [:]

    enum OpslagStatus: Equatable {
        case rust, bezig, opgeslagen(Date), half(Int), fout(String), offline
    }
    private(set) var opslag: OpslagStatus = .rust
    /// Er staat al langer dan 5 seconden iets klaar dat de database nog niet heeft bevestigd (geen internet).
    /// Apart van `opslag`, want die verandert bij elk volgend cijfer.
    private(set) var wachtOpInternet = false
    /// Schrijfacties die de database nog niet heeft bevestigd (nummers uit `opslagNr`).
    private var onderweg = Set<Int>()

    /// Aftrap per wedstrijd precies zoals in de database (`rounds/rXX.kickoffs`): de databaseregels eisen
    /// dat `matchpreds.kickoff` daar exact gelijk aan is, dus niet omrekenen via milliseconden.
    private var aftrapTs: [Int: [String: Timestamp]] = [:]
    private var opslagNr = 0
    private var luisteraars: [ListenerRegistration] = []
    private var begonnenLuisteraar: ListenerRegistration?
    private var begonnenSleutel: Double = 0
    private var klok: Timer?
    private var opslaanTaak: Task<Void, Never>?

    static let mpDagen: Double = 14 * 864e5
    static let mpVertraging: Double = 2 * 60e3

    init(ik: String, spelers: [String], email: String, proef: Bool) {
        self.ik = ik
        self.spelers = spelers
        self.email = email
        self.proef = proef
        if proef {
            Proefdata.vul(self)
            // in de proefmodus is de eerste speler beheerder (zoals de webapp)
            isBeheerder = ik == spelers.first
            proefOpslag()
        } else {
            luister()
            controleerBeheerder()
        }
        // de timer loopt op de hoofdthread
        klok = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tikNu() }
        }
    }

    /// Schermafbeeldingen en tests: `-pouleOpslag fout|offline` toont de melding onderaan Ronde,
    /// `-pouleOpslag vinkjes` vult in ronde 10 drie wedstrijden in en bij de vierde maar één vakje.
    private func proefOpslag() {
        switch UserDefaults.standard.string(forKey: "pouleOpslag") {
        case "fout":
            opslag = .fout("De database gaf een fout (14).")
        case "offline":
            opslag = .offline
            wachtOpInternet = true
        case "vinkjes":
            for (i, m) in wedstrijden(10).filter({ !$0.isWvdD }).prefix(4).enumerated() {
                zetScore(10, m, thuis: "2")
                if i < 3 { zetScore(10, m, uit: "1") }
            }
        default:
            break
        }
    }

    private func tikNu() {
        tik = .now
        syncBegonnen()
    }

    /// Proefmodus: een door de beheerder opgeslagen ronde alleen op het toestel bijwerken.
    func zetRondeLokaal(_ r: Int, _ ms: [Wedstrijd]) {
        guard var ronde = rondes[r] else { return }
        ronde.matches = ms
        for m in ms { ronde.kickoffs[m.id] = Tijd.slotMoment(m) }
        rondes[r] = ronde
    }

    func stop() {
        luisteraars.forEach { $0.remove() }
        luisteraars = []
        begonnenLuisteraar?.remove()
        begonnenLuisteraar = nil
        seizoenVolg.values.forEach { $0.remove() }
        seizoenVolg = [:]
        reactieVolg.values.forEach { $0.forEach { $0.remove() } }
        reactieVolg = [:]
        klok?.invalidate()
    }

    // MARK: - Hulp voor de schermen

    var rondeNummers: [Int] { rondes.keys.sorted() }

    func wedstrijden(_ r: Int) -> [Wedstrijd] {
        (rondes[r]?.matches ?? []).sorted {
            let a = $0.date + ($0.time.isEmpty ? Tijd.standaardAftrap : $0.time)
            let b = $1.date + ($1.time.isEmpty ? Tijd.standaardAftrap : $1.time)
            return a == b ? $0.nr < $1.nr : a < b
        }
    }

    static func sleutel(_ r: Int, _ p: String) -> String { pad2(r) + "_" + p }

    func voorspelling(_ r: Int, _ p: String) -> Voorspelling? { voorspellingen[Self.sleutel(r, p)] }

    func naam(_ p: String) -> String {
        if verborgen.contains(p) { return p }
        let n = (bijnamen[p] ?? "").trimmingCharacters(in: .whitespaces)
        return n.isEmpty || Woordfilter.bevat(n) ? p : n
    }

    /// De ronde met de eerstvolgende open wedstrijd (`openRound`).
    func openRonde() -> Int {
        var beste: Int?
        var bk = Double.infinity
        for r in rondeNummers {
            for m in wedstrijden(r) where !Tijd.opSlot(m, nu: tik) && !Tijd.uitgesteld(m) {
                let k = Tijd.aftrap(m)
                if k < bk { bk = k; beste = r }
            }
        }
        return beste ?? rondeNummers.last ?? 1
    }

    /// Wordt deze ronde nu gespeeld? Wedstrijd vandaag of in de laatste 4 uur begonnen (`playingNow`).
    func wordtGespeeld(_ r: Int) -> Bool {
        let nu = Tijd.nuMs(tik), vandaag = Tijd.dag(nu)
        return wedstrijden(r).contains { m in
            let k = Tijd.aftrap(m)
            return k <= nu && (Tijd.dag(k) == vandaag || nu - k < 14_400_000)
        }
    }

    /// Ronde waar het tabblad Ronde op opent (`startRound`): de open ronde, of de vorige als die nog bezig is.
    func startRonde() -> Int {
        let o = openRonde()
        if wedstrijden(o).contains(where: { Tijd.opSlot($0, nu: tik) }) { return o }
        let rs = rondeNummers
        if let i = rs.firstIndex(of: o), i > 0 {
            // vorige ronde wordt nu gespeeld: wedstrijd vandaag of in de laatste 4 uur begonnen (`playingNow`)
            let nu = Tijd.nuMs(tik), vandaag = Tijd.dag(nu)
            let bezig = wedstrijden(rs[i - 1]).contains { m in
                let k = Tijd.aftrap(m)
                let vierUur: Double = 14_400_000
                let zelfdeDag: Bool = Tijd.dag(k) == vandaag
                return k <= nu && (zelfdeDag || nu - k < vierUur)
            }
            if bezig { return rs[i - 1] }
        }
        return o
    }

    /// Live stand (alleen voor begonnen wedstrijden zonder uitslag), zoals `liveScore`.
    func live(_ r: Int, _ m: Wedstrijd) -> LiveStand? {
        guard parseScore(m.result) == nil, Tijd.begonnen(m, nu: tik) else { return nil }
        if handmatigLive {
            guard let l = handmatig[Ronde.docId(r)]?[m.id], let s = l["score"] as? String, parseScore(s) != nil else { return nil }
            if let at = (l["at"] as? Timestamp)?.dateValue(), at.timeIntervalSince1970 * 1000 < Tijd.aftrap(m) - 60000 { return nil }
            return LiveStand(score: s, minuut: "", status: "bezig", sh: l["sh"] as? String ?? "", sa: l["sa"] as? String ?? "")
        }
        guard let f = liveFs[m.id], let s = f["score"] as? String, parseScore(s) != nil,
              let st = (f["st"] as? NSNumber)?.intValue, st >= 2 else { return nil }
        let stage = (f["stage"] as? NSNumber)?.intValue ?? 0
        let status = st == 3 ? "klaar" : stage == 38 ? "rust" : "bezig"
        var minuut = ""
        if st == 2, let dd = (f["dd"] as? NSNumber)?.doubleValue, stage == 12 || stage == 13 {
            let sec: Double = Tijd.nuMs(tik) / 1000 - dd
            let el: Int = max(0, Int(sec / 60)) + 1
            let basis: Int = stage == 13 ? 45 : 0
            let cap: Int = stage == 13 ? 90 : 45
            let tot: Int = basis + el
            minuut = tot > cap ? "\(cap)+'" : "\(tot)'"
        }
        let (sh, sa) = eersteMakers(f["ev"] as? [[String: Any]] ?? [], m)
        return LiveStand(score: s, minuut: minuut, status: status, sh: sh, sa: sa)
    }

    /// Eerste doelpuntenmaker per ploeg uit het live verloop (`firstScorers` + `fsName`).
    private func eersteMakers(_ ev: [[String: Any]], _ m: Wedstrijd) -> (String, String) {
        var o: [String: String] = [:]
        for e in ev {
            let k = e["k"] as? String ?? "", s = e["s"] as? String ?? ""
            guard k == "goal" || k == "pen" || k == "eigen" else { continue }
            let voor = k == "eigen" ? (s == "h" ? "a" : "h") : s
            if o[voor] != nil { continue }
            o[voor] = k == "eigen" ? "Eigen doelpunt" : volledigeNaam(e["p"] as? String ?? "", club: s == "a" ? m.away : m.home)
        }
        return (o["h"] ?? "", o["a"] ?? "")
    }

    /// "de Beste L." → naam uit de selectie, anders "L. de Beste" (`fsName`).
    private func volledigeNaam(_ n: String, club: String) -> String {
        let t = n.trimmingCharacters(in: .whitespaces)
        guard let re = try? NSRegularExpression(pattern: #"^(.*\S)\s+((?:[A-Z][a-z]?\.-?)+)$"#),
              let hit = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)),
              let r1 = Range(hit.range(at: 1), in: t), let r2 = Range(hit.range(at: 2), in: t) else { return t }
        let achter = normaal(String(t[r1]))
        let ini = normaal(String(t[r2])).filter { $0.isLetter }.first.map(String.init) ?? ""
        let kandidaten = selectie(club).filter { x in
            let w = normaal(x)
            return w.hasSuffix(" " + achter) && (ini.isEmpty || w.hasPrefix(ini))
        }
        return kandidaten.count == 1 ? kandidaten[0] : "\(t[r2]) \(t[r1])"
    }

    private func normaal(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    func selectie(_ club: String) -> [String] { (selecties[slug(club)] ?? []).flatMap(\.namen) }

    /// Wedstrijd met de live stand als uitslag (`withLive`), om live punten te rekenen.
    func metLive(_ r: Int, _ m: Wedstrijd) -> (Wedstrijd, Bool) {
        guard parseScore(m.result) == nil, let l = live(r, m) else { return (m, false) }
        var x = m
        x.result = l.score
        x.scorerHome = m.isWvdD ? l.sh : ""
        x.scorerAway = m.isWvdD ? l.sa : ""
        return (x, true)
    }

    func punten(_ r: Int, _ m: Wedstrijd, _ p: String, live: Bool = true) -> PouleKern.Uitkomst? {
        let mm = live ? metLive(r, m).0 : m
        guard parseScore(mm.result) != nil else { return nil }
        return PouleKern.gedeeld.uitleg(wedstrijd: mm.alsJS, voorspelling: voorspelling(r, p)?.alsJS)
    }

    /// Punten van een speler in een ronde (`roundPoints`); live = met de live standen.
    func rondePunten(_ r: Int, _ p: String, live: Bool = true) -> Int {
        let o = overzicht()
        return (live ? o.rpLive : o.rp)[r]?[p] ?? 0
    }

    /// Heeft speler p deze wedstrijd ingevuld? (ook zonder de voorspelling zelf te kunnen lezen: `predstatus`)
    func ingevuld(_ r: Int, _ p: String, _ mid: String) -> Bool {
        if parseScore(voorspelling(r, p)?.scores[mid]) != nil { return true }
        return predStatus[Self.sleutel(r, p)]?.filled.contains(mid) ?? false
    }

    // MARK: - Concept (invullen)

    /// Wat er in de vakjes staat: het concept als je iets hebt aangeraakt, anders wat is opgeslagen.
    func vakjes(_ r: Int, _ m: Wedstrijd) -> (String, String) {
        if let c = concepten[r]?.scores[m.id] { return c }
        if let s = parseScore(voorspelling(r, ik)?.scores[m.id]) { return (String(s.0), String(s.1)) }
        return ("", "")
    }

    func heeftConcept(_ r: Int, _ mid: String) -> Bool {
        concepten[r]?.scores[mid] != nil || concepten[r]?.makers[mid] != nil
    }

    func makerKeuze(_ r: Int, _ m: Wedstrijd) -> Voorspelling.Makers {
        if let c = concepten[r]?.makers[m.id] { return c }
        return voorspelling(r, ik)?.makers(m) ?? .init()
    }

    func zetScore(_ r: Int, _ m: Wedstrijd, thuis: String? = nil, uit: String? = nil) {
        guard !Tijd.opSlot(m, nu: .now) else { return }
        var (h, a) = vakjes(r, m)
        if let thuis { h = String(thuis.filter(\.isNumber).prefix(2)) }
        if let uit { a = String(uit.filter(\.isNumber).prefix(2)) }
        concepten[r, default: Concept()].scores[m.id] = (h, a)
        planOpslaan()
    }

    func zetMaker(_ r: Int, _ m: Wedstrijd, thuis: String? = nil, uit: String? = nil) {
        guard !Tijd.opSlot(m, nu: .now) else { return }
        var k = makerKeuze(r, m)
        if let thuis { k.h = thuis }
        if let uit { k.a = uit }
        concepten[r, default: Concept()].makers[m.id] = k
        planOpslaan(direct: true)
    }

    func planOpslaan(direct: Bool = false) {
        opslaanTaak?.cancel()
        opslaanTaak = Task { [weak self] in
            if !direct { try? await Task.sleep(for: .milliseconds(900)) }
            guard !Task.isCancelled else { return }
            await self?.slaOp()
        }
    }

    // MARK: - Opslaan (zelfde schrijfacties als savePreds in de webapp)

    func slaOp() async {
        // na een fout staat er niets meer klaar (bijvoorbeeld zelf teruggezet): dan is er ook geen fout meer
        if concepten.isEmpty && opslag.isFout { opslag = rustigeStatus }
        for (r, concept) in concepten {
            await slaOp(ronde: r, concept: concept)
        }
    }

    /// Wat er verandert als `scores`/`makers` de voorspelling van `huidig` worden (zelfde regels als `savePreds`).
    struct VoorspellingVerschil {
        /// nieuwe uitslag per wedstrijd; `.some(nil)` = verwijderen
        var nieuweScores: [String: String?] = [:]
        var sc: [String: Voorspelling.Makers] = [:]
        var gewijzigd = Set<String>()
        /// wedstrijden met maar één vakje ingevuld (die worden niet opgeslagen)
        var half = 0
        /// wat na het opslaan uit het concept mag
        var afgehandeld = Concept()
    }

    /// Pure verschilberekening. Met `negeerSlot` (beheerder) telt ook een wedstrijd die al op slot staat mee.
    static func verschil(huidig cur: Voorspelling, wedstrijden ms: [Wedstrijd],
                         scores: [String: (String, String)], makers: [String: Voorspelling.Makers],
                         negeerSlot: Bool = false, nu: Date = .now) -> VoorspellingVerschil {
        var v = VoorspellingVerschil()
        v.afgehandeld.makers = makers
        let open: (Wedstrijd) -> Bool = { negeerSlot || !Tijd.opSlot($0, nu: nu) }

        for m in ms where open(m) {
            guard let paar = scores[m.id] else { continue }
            let (h, a) = paar
            if h.isEmpty && a.isEmpty {
                v.afgehandeld.scores[m.id] = paar
                if cur.scores[m.id] != nil { v.nieuweScores[m.id] = .some(nil); v.gewijzigd.insert(m.id) }
                continue
            }
            guard let hi = Int(h), let ai = Int(a) else { v.half += 1; continue }
            v.afgehandeld.scores[m.id] = paar
            let s = "\(hi)-\(ai)"
            if cur.scores[m.id] != s { v.nieuweScores[m.id] = s; v.gewijzigd.insert(m.id) }
        }
        let wvs = ms.filter(\.isWvdD)
        for m in wvs where open(m) {
            guard let k = makers[m.id] else { continue }
            let nv = Voorspelling.Makers(h: k.h.trimmingCharacters(in: .whitespaces), a: k.a.trimmingCharacters(in: .whitespaces))
            let ov = cur.makers(m)
            if nv.h != ov.h.trimmingCharacters(in: .whitespaces) || nv.a != ov.a.trimmingCharacters(in: .whitespaces) {
                v.sc[m.id] = nv
                v.gewijzigd.insert(m.id)
            }
        }
        // oud document met alleen sh/sa: bij de eerste wijziging alle doelpuntenmakers overzetten naar sc
        if !v.sc.isEmpty && !cur.heeftSc { for m in wvs where v.sc[m.id] == nil { v.sc[m.id] = cur.makers(m) } }
        return v
    }

    /// Voorspelling lokaal bijwerken (proefmodus).
    private func zetLokaal(_ r: Int, _ p: String, _ cur: Voorspelling, _ v: VoorspellingVerschil) {
        var n = cur
        for (mid, s) in v.nieuweScores { n.scores[mid] = s ?? nil }
        for (mid, k) in v.sc { n.sc[mid] = k }
        if !v.sc.isEmpty { n.heeftSc = true }
        voorspellingen[Self.sleutel(r, p)] = n
    }

    /// De schrijfacties voor één speler en ronde: de batch voor `preds` en de losse schrijfacties voor
    /// `matchpreds` en `predstatus` (die los gaan: wordt er één geweigerd, dan blijft de rest staan).
    private struct Schrijfplan {
        let batch: WriteBatch
        let losse: () -> Void
    }

    private func schrijfplan(ronde r: Int, speler p: String, wedstrijden ms: [Wedstrijd],
                             huidig cur: Voorspelling, verschil v: VoorspellingVerschil) -> Schrijfplan {
        let db = Firestore.firestore()
        let wvs = ms.filter(\.isWvdD)
        let nieuweScores = v.nieuweScores, sc = v.sc, gewijzigd = v.gewijzigd
        let eerste = wvs.first
        let fsc = eerste.map { sc[$0.id] ?? cur.makers($0) } ?? .init()
        var scores: [String: Any] = [:]
        for (mid, s) in nieuweScores { scores[mid] = s.map { $0 as Any } ?? FieldValue.delete() }
        var docData: [String: Any] = [
            "rk": pad2(r), "round": r, "player": p,
            "sh": fsc.h, "sa": fsc.a,
            "updatedAt": FieldValue.serverTimestamp(),
            "updatedBy": email.isEmpty ? ik : email,
        ]
        // alleen meesturen wat er is: een lege lijst zou met merge alle opgeslagen uitslagen wissen
        if !scores.isEmpty { docData["scores"] = scores }
        if !sc.isEmpty { docData["sc"] = sc.mapValues { ["h": $0.h, "a": $0.a] } }

        // samengevoegd beeld na deze wijziging (voor matchpreds en predstatus)
        var samenScores = cur.scores
        for (mid, s) in nieuweScores { samenScores[mid] = s ?? nil }
        var samenSc: [String: Voorspelling.Makers] = [:]
        for m in wvs { samenSc[m.id] = sc[m.id] ?? cur.makers(m) }

        let batch = db.batch()
        batch.setData(docData, forDocument: db.collection("preds").document(Self.sleutel(r, p)), merge: true)

        let losse: () -> Void = {
            for mid in gewijzigd {
                guard let m = ms.first(where: { $0.id == mid }) else { continue }
                let ko = self.aftrapTs[r]?[mid]
                    ?? Timestamp(date: Date(timeIntervalSince1970: Tijd.slotMoment(m) / 1000))
                let s = samenScores[mid] ?? ""
                let mk = m.isWvdD ? (samenSc[mid] ?? .init()) : .init()
                let ref = db.collection("matchpreds").document("\(mid)_\(p)")
                if s.isEmpty && mk.h.isEmpty && mk.a.isEmpty {
                    ref.delete()
                } else {
                    var d: [String: Any] = [
                        "round": r, "rk": pad2(r), "matchId": mid, "player": p,
                        "kickoff": ko, "score": s, "updatedAt": FieldValue.serverTimestamp(),
                    ]
                    if m.isWvdD { d["scH"] = mk.h; d["scA"] = mk.a }
                    ref.setData(d, merge: true)
                }
            }
            var filled: [String] = [], scOk: [String] = []
            for m in ms {
                guard let pr = parseScore(samenScores[m.id]) else { continue }
                filled.append(m.id)
                if m.isWvdD {
                    let mk = samenSc[m.id] ?? .init()
                    if (pr.0 == 0 || !mk.h.isEmpty) && (pr.1 == 0 || !mk.a.isEmpty) { scOk.append(m.id) }
                }
            }
            db.collection("predstatus").document(Self.sleutel(r, p)).setData(
                ["round": r, "rk": pad2(r), "player": p, "filled": filled, "scOk": scOk,
                 "updatedAt": FieldValue.serverTimestamp()], merge: true)
        }
        return Schrijfplan(batch: batch, losse: losse)
    }

    /// Er is niets nieuws te versturen: opgeslagen, tenzij een eerdere wijziging nog onderweg is.
    private var rustigeStatus: OpslagStatus {
        if onderweg.isEmpty { return .opgeslagen(.now) }
        return wachtOpInternet ? .offline : .bezig
    }

    private func slaOp(ronde r: Int, concept: Concept) async {
        let ms = wedstrijden(r)
        let cur = voorspelling(r, ik) ?? Voorspelling()
        let v = Self.verschil(huidig: cur, wedstrijden: ms, scores: concept.scores, makers: concept.makers)
        let half = v.half
        let afgehandeld = v.afgehandeld

        if v.nieuweScores.isEmpty && v.sc.isEmpty {
            wisConcept(r, afgehandeld)
            // de aftrap was eerder dan het opslaan: dan is er niets opgeslagen en zeggen we dat ook niet
            let teLaat = ms.contains { concept.scores[$0.id] != nil && Tijd.opSlot($0, nu: .now) }
            opslag = half > 0 ? .half(half) : (cur.scores.isEmpty || teLaat ? .rust : rustigeStatus)
            return
        }
        if proef {
            zetLokaal(r, ik, cur, v)
            wisConcept(r, afgehandeld)
            opslag = half > 0 ? .half(half) : .opgeslagen(.now)
            return
        }

        opslag = .bezig
        let plan = schrijfplan(ronde: r, speler: ik, wedstrijden: ms, huidig: cur, verschil: v)

        // het toestel bewaart het meteen (ook zonder verbinding); de database bevestigt later.
        // Zonder internet komt die bevestiging pas veel later: na 5 seconden zeggen we dat het op het toestel staat.
        wisConcept(r, afgehandeld)
        opslagNr += 1
        let nr = opslagNr
        onderweg.insert(nr)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, self.onderweg.contains(nr) else { return }
            self.wachtOpInternet = true
            if self.opslagNr == nr, self.opslag == .bezig { self.opslag = .offline }
        }
        plan.losse()
        do {
            try await plan.batch.commit()
            onderweg.remove(nr)
            if onderweg.isEmpty { wachtOpInternet = false }
            // matchpreds/predstatus apart: als die (nog) worden geweigerd, blijft de voorspelling in preds staan
            if opslagNr == nr { opslag = half > 0 ? .half(half) : .opgeslagen(.now) }
        } catch {
            onderweg.remove(nr)
            let ns = error as NSError
            if ns.domain == FirestoreErrorDomain && ns.code == FirestoreErrorCode.unavailable.rawValue {
                opslag = .offline
                wachtOpInternet = true
            } else {
                if onderweg.isEmpty { wachtOpInternet = false }
                // concept terugzetten, zodat "Opnieuw proberen" het nog eens stuurt
                var c = concepten[r] ?? Concept()
                for (k, v) in concept.scores where c.scores[k] == nil { c.scores[k] = v }
                for (k, v) in concept.makers where c.makers[k] == nil { c.makers[k] = v }
                concepten[r] = c
                opslag = .fout(Sessie.tekst(error))
            }
        }
    }

    /// Beheerder: voorspellingen van een andere deelnemer invullen of aanpassen, ook na de aftrap
    /// (`actSel` in de webapp). Geen controle op slot; de databaseregels laten de beheerder alles schrijven.
    /// Raakt `opslag` en de concepten van de eigen voorspellingen niet. Wacht tot `preds` bevestigd is.
    func slaOpVoor(speler p: String, ronde r: Int, scores: [String: (String, String)],
                   makers: [String: Voorspelling.Makers]) async throws {
        let ms = wedstrijden(r)
        let cur = voorspelling(r, p) ?? Voorspelling()
        let v = Self.verschil(huidig: cur, wedstrijden: ms, scores: scores, makers: makers, negeerSlot: true)
        if v.half > 0 { throw BeheerFout.melding("Vul bij elke wedstrijd beide vakjes in (of laat ze allebei leeg).") }
        if v.nieuweScores.isEmpty && v.sc.isEmpty { return }
        if proef { zetLokaal(r, p, cur, v); return }
        let plan = schrijfplan(ronde: r, speler: p, wedstrijden: ms, huidig: cur, verschil: v)
        plan.losse()
        try await plan.batch.commit()
    }

    private func wisConcept(_ r: Int, _ verstuurd: Concept) {
        guard var c = concepten[r] else { return }
        for (k, v) in verstuurd.scores where c.scores[k].map({ $0 == v }) ?? false { c.scores[k] = nil }
        for (k, v) in verstuurd.makers where c.makers[k] == v { c.makers[k] = nil }
        concepten[r] = (c.scores.isEmpty && c.makers.isEmpty) ? nil : c
    }

    // MARK: - Lezen

    private func luister() {
        let db = Firestore.firestore()
        func op(_ q: Query, _ verwerk: @escaping @MainActor (QuerySnapshot) -> Void) {
            luisteraars.append(q.addSnapshotListener { [weak self] snap, fout in
                MainActor.assumeIsolated {
                    if let snap { verwerk(snap) } else if let fout { self?.fout(fout) }
                }
            })
        }
        func opDoc(_ ref: DocumentReference, _ verwerk: @escaping @MainActor ([String: Any]?) -> Void) {
            luisteraars.append(ref.addSnapshotListener { snap, _ in
                MainActor.assumeIsolated { verwerk(snap?.data()) }
            })
        }

        op(db.collection("rounds")) { [weak self] s in
            guard let self else { return }
            if s.metadata.isFromCache && s.isEmpty { return }
            var o: [Int: Ronde] = [:]
            var aftrap: [Int: [String: Timestamp]] = [:]
            var ruw: [Int: [[String: Any]]] = [:]
            for d in s.documents {
                let x = d.data()
                guard let r = (x["round"] as? NSNumber)?.intValue else { continue }
                ruw[r] = x["matches"] as? [[String: Any]] ?? []
                // volgorde zoals opgeslagen, als reserve wanneer twee wedstrijden dezelfde aftrap hebben
                let ms = (x["matches"] as? [[String: Any]] ?? []).enumerated().compactMap { i, d -> Wedstrijd? in
                    guard var w = Wedstrijd(database: d) else { return nil }
                    if w.nr == 0 { w.nr = i + 1 }
                    return w
                }
                var ko: [String: Double] = [:]
                var ts: [String: Timestamp] = [:]
                for (k, v) in x["kickoffs"] as? [String: Any] ?? [:] {
                    if let t = v as? Timestamp { ko[k] = t.dateValue().timeIntervalSince1970 * 1000; ts[k] = t }
                }
                o[r] = Ronde(round: r, matches: ms, kickoffs: ko)
                aftrap[r] = ts
            }
            self.ruweWedstrijden = ruw
            self.rondes = o
            self.aftrapTs = aftrap
            self.geladen = true
            self.syncBegonnen()
        }
        op(db.collection("preds")) { [weak self] s in
            guard let self else { return }
            var o: [String: Voorspelling] = [:]
            for d in s.documents { o[d.documentID] = Self.leesPreds(d.data(with: .estimate)) }
            self.ruwPreds = o
            self.voegSamen()
        }
        op(db.collection("predstatus")) { [weak self] s in
            guard let self else { return }
            var o: [String: (filled: Set<String>, scOk: Set<String>)] = [:]
            for d in s.documents {
                let x = d.data()
                o[d.documentID] = (Set(x["filled"] as? [String] ?? []), Set(x["scOk"] as? [String] ?? []))
            }
            self.predStatus = o
        }
        op(db.collection("profiles")) { [weak self] s in
            guard let self else { return }
            var o: [String: String] = [:]
            var mijn: [String: Any] = [:]
            var fo: [String: String] = [:]
            var lc: [String: String] = [:]
            for d in s.documents {
                o[d.documentID] = d.data()["nick"] as? String ?? ""
                if let f = d.data()["fav"] as? String, !f.isEmpty { lc[d.documentID] = f }
                if let f = d.data()["foto"] as? String, Self.geldigeFoto(f) { fo[d.documentID] = f }
                if d.documentID == self.ik { mijn = d.data() }
            }
            self.bijnamen = o
            if self.lievelingsclubs != lc { self.lievelingsclubs = lc }
            if self.fotos != fo { self.fotos = fo }
            self.mijnProfiel = mijn
            Weergave.shared.neem(profiel: mijn)
            if let st = mijn["startTab"] as? String { UserDefaults.standard.set(st, forKey: "pouleStartTab") }
        }
        op(db.collection("squads")) { [weak self] s in
            guard let self else { return }
            var o: [String: [(groep: String, namen: [String])]] = [:]
            for d in s.documents { o[d.documentID] = Self.leesSelectie(d.data()) }
            self.selecties = o
        }
        op(db.collection("live")) { [weak self] s in
            guard let self else { return }
            var o: [String: [String: [String: Any]]] = [:]
            for d in s.documents { o[d.documentID] = d.data()["scores"] as? [String: [String: Any]] ?? [:] }
            self.handmatig = o
        }
        opDoc(db.collection("season").document("live-fs")) { [weak self] d in
            self?.liveFs = d?["m"] as? [String: [String: Any]] ?? [:]
        }
        op(db.collection("extras")) { [weak self] s in
            guard let self else { return }
            var o: [String: [String: Any]] = [:]
            for d in s.documents { o[d.documentID] = d.data() }
            self.extras = o
        }
        opDoc(db.collection("season").document("final")) { [weak self] d in
            self?.finale = d
        }
        opDoc(db.collection("season").document("app")) { [weak self] d in
            self?.handmatigLive = d?["manualLive"] as? Bool ?? false
            self?.hulpUrl = d?["hulpUrl"] as? String
        }
        op(db.collection("matchpreds").whereField("player", isEqualTo: ik)) { [weak self] s in
            guard let self else { return }
            self.mpEigen = Dictionary(uniqueKeysWithValues: s.documents.map { ($0.documentID, $0.data(with: .estimate)) })
            self.voegSamen()
        }
    }

    /// Begonnen wedstrijden van anderen (laatste 14 dagen, tot 2 minuten geleden); opnieuw bij elke nieuwe aftrap.
    private func syncBegonnen() {
        guard !proef, geladen else { return }
        let grens = Tijd.nuMs() - Self.mpVertraging
        var laatste: Double = 0
        for r in rondeNummers { for m in wedstrijden(r) { let k = Tijd.slotMoment(m); if k <= grens && k > laatste { laatste = k } } }
        if laatste == begonnenSleutel && begonnenLuisteraar != nil { return }
        begonnenSleutel = laatste
        let oud = begonnenLuisteraar
        let van = Timestamp(date: Date(timeIntervalSince1970: (Tijd.nuMs() - Self.mpDagen) / 1000))
        let tot = Timestamp(date: Date(timeIntervalSince1970: grens / 1000))
        begonnenLuisteraar = Firestore.firestore().collection("matchpreds")
            .whereField("kickoff", isGreaterThanOrEqualTo: van)
            .whereField("kickoff", isLessThanOrEqualTo: tot)
            .addSnapshotListener { [weak self] snap, _ in
                MainActor.assumeIsolated {
                    guard let self, let snap else { return }
                    self.mpBegonnen = Dictionary(uniqueKeysWithValues: snap.documents.map { ($0.documentID, $0.data(with: .estimate)) })
                    self.voegSamen()
                }
            }
        oud?.remove()
    }

    private func voegSamen() {
        var uit = ruwPreds
        let mp = mpBegonnen.merging(mpEigen) { _, eigen in eigen }
        for d in mp.values {
            guard let mid = d["matchId"] as? String, let p = d["player"] as? String,
                  let r = (d["round"] as? NSNumber)?.intValue else { continue }
            let k = (d["rk"] as? String ?? pad2(r)) + "_" + p
            let mpTs = (d["updatedAt"] as? Timestamp)?.dateValue().timeIntervalSince1970 ?? 0
            var cur = uit[k] ?? Voorspelling()
            // nieuwere waarde in de oude opslag (ouder toestel) wint
            if cur.scores[mid] != nil, cur.bijgewerkt > 0, mpTs > 0, cur.bijgewerkt > mpTs { continue }
            let s = d["score"] as? String ?? ""
            cur.scores[mid] = s.isEmpty ? nil : s
            if d["scH"] != nil || d["scA"] != nil {
                if !cur.heeftSc {
                    cur.heeftSc = true
                }
                cur.sc[mid] = .init(h: d["scH"] as? String ?? "", a: d["scA"] as? String ?? "")
            }
            cur.bijgewerkt = max(cur.bijgewerkt, mpTs)
            uit[k] = cur
        }
        voorspellingen = uit
    }

    static func leesPreds(_ x: [String: Any]) -> Voorspelling {
        var v = Voorspelling()
        v.scores = x["scores"] as? [String: String] ?? [:]
        if let sc = x["sc"] as? [String: [String: Any]] {
            v.heeftSc = true
            v.sc = sc.mapValues { .init(h: $0["h"] as? String ?? "", a: $0["a"] as? String ?? "") }
        }
        v.sh = x["sh"] as? String ?? ""
        v.sa = x["sa"] as? String ?? ""
        v.bijgewerkt = (x["updatedAt"] as? Timestamp)?.dateValue().timeIntervalSince1970 ?? 0
        v.door = x["updatedBy"] as? String ?? ""
        return v
    }

    static func leesSelectie(_ d: [String: Any]) -> [(groep: String, namen: [String])] {
        let sorteer: ([String]) -> [String] = { $0.sorted { achternaamSleutel($0) < achternaamSleutel($1) } }
        if let pos = d["pos"] as? [String: [String]] {
            return [("K", "Keepers"), ("V", "Verdedigers"), ("M", "Middenvelders"), ("A", "Aanvallers")]
                .compactMap { k, l in
                    let n = sorteer(pos[k] ?? [])
                    return n.isEmpty ? nil : (l, n)
                }
        }
        let n = sorteer(d["players"] as? [String] ?? [])
        return n.isEmpty ? [] : [("Spelers", n)]
    }

    /// Sorteren op achternaam zonder tussenvoegsel (`surnameKey`).
    nonisolated static func achternaamSleutel(_ n: String) -> String {
        let tussen: Set<String> = ["van", "de", "der", "den", "ten", "ter", "te", "het", "t", "la", "le", "da", "di", "dos", "du", "el", "al", "op", "in"]
        let w = n.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !w.isEmpty else { return "" }
        var i = 1
        while i < w.count - 1 && tussen.contains(w[i].lowercased()) { i += 1 }
        let achter = w.count > 1 ? w[i...].joined(separator: " ") : w.joined(separator: " ")
        return (achter + " " + w[0]).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }

    private func fout(_ error: Error) {
        let ns = error as NSError
        if ns.domain == FirestoreErrorDomain && ns.code == FirestoreErrorCode.permissionDenied.rawValue {
            laadFout = "Geen toegang tot de database."
        } else if ns.domain == FirestoreErrorDomain && ns.code == FirestoreErrorCode.resourceExhausted.rawValue {
            laadFout = "Het dagelijkse maximum van de database is bereikt."
        } else {
            laadFout = ns.localizedDescription
        }
    }

    /// Eigen profiel bijwerken (`saveProfile` in de webapp): alleen velden die de databaseregels toestaan.
    func slaProfielOp(_ velden: [String: Any]) async throws {
        if let n = velden["nick"] as? String, Woordfilter.bevat(n) { throw InhoudFout.scheldwoord }
        var nieuw = mijnProfiel
        for (k, v) in velden { nieuw[k] = v }
        mijnProfiel = nieuw
        if let n = velden["nick"] as? String { bijnamen[ik] = n }
        if let f = velden["foto"] as? String { fotos[ik] = f } else if velden["foto"] != nil { fotos[ik] = nil }
        if let st = velden["startTab"] as? String { UserDefaults.standard.set(st, forKey: "pouleStartTab") }
        guard !proef else { return }
        var data = velden
        data["updatedAt"] = FieldValue.serverTimestamp()
        let ref = Firestore.firestore().collection("profiles").document(ik)
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(data, merge: true) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }

    /// Begin met luisteren naar `season/<id>` (één keer); de inhoud komt in `seizoen[id]`.
    func volgSeizoen(_ id: String) {
        guard !proef, seizoenVolg[id] == nil else { return }
        seizoenVolg[id] = Firestore.firestore().collection("season").document(id).addSnapshotListener { [weak self] snap, _ in
            MainActor.assumeIsolated {
                self?.seizoen[id] = snap?.data()
            }
        }
    }

    // MARK: - Voor de proefmodus

    func vulProef(rondes: [Int: Ronde], voorspellingen: [String: Voorspelling],
                  selecties: [String: [(groep: String, namen: [String])]], liveFs: [String: [String: Any]],
                  seizoen: [String: [String: Any]] = [:], extras: [String: [String: Any]] = [:]) {
        self.seizoen = seizoen
        self.extras = extras
        self.rondes = rondes
        self.voorspellingen = voorspellingen
        self.selecties = selecties
        self.liveFs = liveFs
        self.geladen = true
    }

    /// Teksten die uit de gegevens hierboven zijn uitgerekend (`Proefteksten`).
    func vulProefTeksten(_ x: [String: [String: Any]]) {
        for (id, inhoud) in x { seizoen[id] = inhoud }
    }
}
