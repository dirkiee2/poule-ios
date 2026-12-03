import Foundation
@preconcurrency import FirebaseFirestore

/// Beheer → Uitslagen (`beheerUitslagen`/`saveAdmin`/`syncPredKickoffs` in de webapp).
/// Alleen voor de beheerder; de databaseregels laten anders niemand `rounds/` schrijven.
struct BeheerWedstrijd: Identifiable, Equatable, Sendable {
    let id: String
    let home: String
    let away: String
    var wvdd: Bool
    var h: String
    var a: String
    var scorerHome: String
    var scorerAway: String
    var date: String
    var time: String
    var status: String          // "", "uitgesteld" of "gestaakt"
    var origDate: String
    var origTime: String
    var lockAt: Double?

    init(_ m: Wedstrijd) {
        id = m.id; home = m.home; away = m.away
        wvdd = m.isWvdD
        let s = parseScore(m.result)
        h = s.map { String($0.0) } ?? ""
        a = s.map { String($0.1) } ?? ""
        scorerHome = m.scorerHome; scorerAway = m.scorerAway
        date = m.date; time = m.time
        status = m.status; origDate = m.origDate; origTime = m.origTime; lockAt = m.lockAt
    }

    /// Uitgesteld aan/uit (`data-apost`): de oorspronkelijke datum is die zoals opgeslagen.
    mutating func zetUitgesteld(_ aan: Bool, opgeslagen: Wedstrijd?) {
        if aan {
            let was = opgeslagen
            status = "uitgesteld"
            origDate = (was?.origDate.isEmpty == false ? was?.origDate : was?.date) ?? date
            let wt = (was?.origTime.isEmpty == false ? was?.origTime : was?.time) ?? time
            origTime = wt.isEmpty ? Tijd.standaardAftrap : wt
            lockAt = nil
        } else {
            status = ""; origDate = ""; origTime = ""; lockAt = nil
        }
    }

    /// Niet begonnen of gestaakt (`data-astat`); gestaakt = op slot vanaf de oorspronkelijke aftrap.
    mutating func zetSoort(_ k: String) {
        status = k
        if k == "gestaakt" {
            let d = origDate.isEmpty ? date : origDate
            let t = origTime.isEmpty ? (time.isEmpty ? Tijd.standaardAftrap : time) : origTime
            lockAt = Tijd.ams(d, t)
        } else {
            lockAt = nil
        }
    }
}

enum BeheerFout: LocalizedError {
    case melding(String)
    var errorDescription: String? {
        switch self { case .melding(let t): t }
    }
}

extension PouleData {
    static let eigenDoelpunt = "Eigen doelpunt"

    /// Wie beheerder is, beslist de database: alleen een beheerder mag `beheer/claude` lezen.
    func controleerBeheerder() {
        Firestore.firestore().collection("beheer").document("claude").getDocument { [weak self] _, fout in
            let ok = fout == nil
            Task { @MainActor in self?.isBeheerder = ok }
        }
    }

    /// De wedstrijden van een ronde in de opgeslagen volgorde, als concept om te bewerken.
    func beheerConcept(_ r: Int) -> [BeheerWedstrijd] {
        if let ruw = ruweWedstrijden[r] {
            return ruw.compactMap { Wedstrijd(database: $0) }.map { BeheerWedstrijd($0) }
        }
        return (rondes[r]?.matches ?? []).map { BeheerWedstrijd($0) }
    }

    /// Het concept omzetten naar de velden van de database (`saveAdmin`): controleren en netjes maken.
    /// Onbekende velden van een wedstrijd blijven bewaard.
    static func beheerWedstrijden(_ c: [BeheerWedstrijd], ruw: [[String: Any]]) throws -> (database: [[String: Any]], wedstrijden: [Wedstrijd]) {
        let kern = PouleKern.gedeeld
        var uit: [[String: Any]] = []
        var ws: [Wedstrijd] = []
        for (i, b) in c.enumerated() {
            let h = b.h.trimmingCharacters(in: .whitespaces), a = b.a.trimmingCharacters(in: .whitespaces)
            let isGetal: (String) -> Bool = { $0.count >= 1 && $0.count <= 2 && $0.allSatisfy { $0.isASCII && $0.isNumber } }
            var result = ""
            if h.isEmpty && a.isEmpty {
                result = ""
            } else if isGetal(h) && isGetal(a) {
                result = "\(Int(h) ?? 0)-\(Int(a) ?? 0)"
            } else {
                throw BeheerFout.melding("Uitslag van \(b.home) – \(b.away) is niet compleet.")
            }
            if b.date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) == nil {
                throw BeheerFout.melding("Datum van \(b.home) – \(b.away) ontbreekt.")
            }
            var sh = b.wvdd ? b.scorerHome.trimmingCharacters(in: .whitespaces) : ""
            var sa = b.wvdd ? b.scorerAway.trimmingCharacters(in: .whitespaces) : ""
            if kern.isEigenDoelpunt(sh) { sh = eigenDoelpunt }
            if kern.isEigenDoelpunt(sa) { sa = eigenDoelpunt }
            // een ploeg zonder doelpunt heeft geen doelpuntenmaker
            if let s = parseScore(result) {
                if s.0 == 0 { sh = "" }
                if s.1 == 0 { sa = "" }
            }
            var d: [String: Any] = ruw.first { ($0["id"] as? String) == b.id } ?? ["id": b.id, "home": b.home, "away": b.away, "nr": i + 1]
            d["type"] = b.wvdd ? "WvdD" : "Normaal"
            d["result"] = result
            d["scorerHome"] = sh
            d["scorerAway"] = sa
            d["date"] = b.date
            d["time"] = b.time
            if b.status.isEmpty {
                d.removeValue(forKey: "status"); d.removeValue(forKey: "origDate")
                d.removeValue(forKey: "origTime"); d.removeValue(forKey: "lockAt")
            } else {
                d["status"] = b.status
                d["origDate"] = b.origDate
                d["origTime"] = b.origTime
                if let l = b.lockAt { d["lockAt"] = Int64(l.rounded()) } else { d.removeValue(forKey: "lockAt") }
            }
            uit.append(d)
            if let w = Wedstrijd(database: d) { ws.append(w) }
        }
        return (uit, ws)
    }

    nonisolated static func tijdstempel(_ ms: Double) -> Timestamp {
        let s = (ms / 1000).rounded(.down)
        return Timestamp(seconds: Int64(s), nanoseconds: Int32(((ms - s * 1000) * 1_000_000).rounded()))
    }

    nonisolated static func ms(_ t: Timestamp) -> Double {
        (Double(t.seconds) * 1000 + (Double(t.nanoseconds) / 1_000_000).rounded())
    }

    /// `kickoffBounds`: eerste en laatste aftrap en het slotmoment per wedstrijd.
    static func aftrapGrenzen(_ ws: [Wedstrijd]) -> (eerste: Double, laatste: Double, slot: [String: Double]) {
        let t = ws.map { Tijd.aftrap($0) }.filter { !$0.isNaN }
        var slot: [String: Double] = [:]
        for m in ws {
            let k = Tijd.slotMoment(m)
            if !k.isNaN { slot[m.id] = k }
        }
        return (t.min() ?? 0, t.max() ?? 0, slot)
    }

    /// Ronde opslaan; geeft het aantal bijgewerkte voorspellingen terug (of -1 als dat niet lukte).
    @discardableResult
    func slaRondeOp(_ r: Int, _ c: [BeheerWedstrijd]) async throws -> Int {
        let (velden, ws) = try Self.beheerWedstrijden(c, ruw: ruweWedstrijden[r] ?? [])
        if proef {
            zetRondeLokaal(r, ws)
            return 0
        }
        let g = Self.aftrapGrenzen(ws)
        var kickoffs: [String: Timestamp] = [:]
        for (k, v) in g.slot { kickoffs[k] = Self.tijdstempel(v) }
        let doc: [String: Any] = ["round": r, "matches": velden, "firstKickoff": Self.tijdstempel(g.eerste),
                                  "lastKickoff": Self.tijdstempel(g.laatste), "kickoffs": kickoffs]
        let ref = Firestore.firestore().collection("rounds").document(Ronde.docId(r))
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(doc) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
        return await zetAftrapInVoorspellingen(r, g.slot)
    }

    /// `syncPredKickoffs`: na een gewijzigde aftrap ook `kickoff` in de al ingevulde `matchpreds` van die ronde,
    /// want daarop beslist de database wanneer anderen ze mogen zien. Schrijft alleen wat afwijkt.
    func zetAftrapInVoorspellingen(_ r: Int, _ slot: [String: Double]) async -> Int {
        let db = Firestore.firestore()
        let q = db.collection("matchpreds").whereField("rk", isEqualTo: pad2(r))
        let wijzig: [(String, Double)]? = await withCheckedContinuation { (c: CheckedContinuation<[(String, Double)]?, Never>) in
            q.getDocuments(source: .server) { snap, fout in
                guard let snap, fout == nil else { c.resume(returning: nil); return }
                var o: [(String, Double)] = []
                for d in snap.documents {
                    let x = d.data()
                    guard let mid = x["matchId"] as? String, let ko = slot[mid] else { continue }
                    let nu = (x["kickoff"] as? Timestamp).map(PouleData.ms)
                    if nu != ko { o.append((d.documentID, ko)) }
                }
                c.resume(returning: o)
            }
        }
        guard let wijzig else { return -1 }
        if wijzig.isEmpty { return 0 }
        let b = db.batch()
        for (id, ko) in wijzig {
            b.setData(["kickoff": Self.tijdstempel(ko)], forDocument: db.collection("matchpreds").document(id), merge: true)
        }
        let ok: Bool = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            b.commit { fout in c.resume(returning: fout == nil) }
        }
        return ok ? wijzig.count : -1
    }
}
