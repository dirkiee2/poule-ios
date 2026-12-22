import Foundation
@preconcurrency import FirebaseFirestore

/// Reacties van één deelnemer in één ronde (`reacties/09_Dirk` in de webapp):
/// emoji's bij voorspellingen van anderen (`e` {"09-1|Daan": "😂"}) en opmerkingen per wedstrijd (`c` {"09-1": {t, at}}).
struct Reactie: Sendable, Equatable {
    var e: [String: String] = [:]
    var c: [String: Opmerking] = [:]

    struct Opmerking: Sendable, Equatable {
        let t: String
        let at: Date?
    }

    init(e: [String: String] = [:], c: [String: Opmerking] = [:]) {
        self.e = e
        self.c = c
    }

    init(_ d: [String: Any]) {
        e = (d["e"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
        for (mid, v) in d["c"] as? [String: Any] ?? [:] {
            guard let x = v as? [String: Any], let t = x["t"] as? String, !t.isEmpty else { continue }
            c[mid] = Opmerking(t: t, at: (x["at"] as? Timestamp)?.dateValue())
        }
    }
}

extension PouleData {
    /// De zes emoji's van de webapp (`RX_EMOJI`).
    static let reactieEmoji = ["😂", "🔥", "👏", "🙈", "🤡", "😱"]

    static func reactieId(_ r: Int, _ p: String) -> String { String(format: "%02d_", r) + p }

    /// Luisteren naar de reacties van een ronde (hooguit twee rondes tegelijk, zoals `watchRx`).
    func volgReacties(_ r: Int) {
        guard !proef, reactieVolg[r] == nil else { return }
        if reactieVolg.count >= 2, let oud = reactieVolg.keys.first(where: { $0 != r }) {
            reactieVolg[oud]?.forEach { $0.remove() }
            reactieVolg[oud] = nil
            reacties[oud] = nil
        }
        let db = Firestore.firestore()
        reactieVolg[r] = spelers.map { p in
            db.collection("reacties").document(Self.reactieId(r, p)).addSnapshotListener { [weak self] snap, _ in
                let d = snap?.data()
                MainActor.assumeIsolated {
                    guard let self else { return }
                    var ronde = self.reacties[r] ?? [:]
                    ronde[p] = d.map { Reactie($0) }
                    self.reacties[r] = ronde
                }
            }
        }
    }

    /// Emoji's op de voorspelling van `naar` bij wedstrijd `mid`, in de vaste volgorde (`rxOn`). Emoji van
    /// verborgen deelnemers ontbreken.
    func reactiesOp(_ r: Int, _ mid: String, naar: String) -> [(emoji: String, van: [String])] {
        var per: [String: [String]] = [:]
        for p in spelers where !verborgen.contains(p) {
            if let e = reacties[r]?[p]?.e["\(mid)|\(naar)"] { per[e, default: []].append(p) }
        }
        var uit: [(emoji: String, van: [String])] = []
        for e in Self.reactieEmoji {
            if let van = per[e] { uit.append((emoji: e, van: van)) }
        }
        return uit
    }

    /// Opmerkingen bij een wedstrijd, oudste eerst (`rxComments`). Verborgen deelnemers ontbreken, scheldwoorden
    /// zijn afgeschermd met sterretjes.
    func opmerkingen(_ r: Int, _ mid: String) -> [(p: String, t: String, at: Date?)] {
        let lijst: [(p: String, t: String, at: Date?)] = spelers.compactMap { p in
            guard !verborgen.contains(p) else { return nil }
            guard let o = reacties[r]?[p]?.c[mid] else { return nil }
            return (p, Woordfilter.maskeer(o.t), o.at)
        }
        return lijst.sorted { ($0.at ?? .distantFuture) < ($1.at ?? .distantFuture) }
    }

    /// Aantal reacties (opmerkingen + emoji's) bij een wedstrijd, voor de knop.
    func aantalReacties(_ r: Int, _ mid: String) -> Int {
        opmerkingen(r, mid).count + spelers.reduce(0) { t, p in t + reactiesOp(r, mid, naar: p).reduce(0) { $0 + $1.van.count } }
    }

    func mijnEmoji(_ r: Int, _ mid: String, naar: String) -> String? {
        reacties[r]?[ik]?.e["\(mid)|\(naar)"]
    }

    /// Emoji zetten; dezelfde nog een keer haalt hem weg.
    func zetEmoji(_ r: Int, _ mid: String, naar: String, _ emoji: String) async throws {
        let sleutel = "\(mid)|\(naar)"
        let weg = mijnEmoji(r, mid, naar: naar) == emoji
        var mijn = reacties[r]?[ik] ?? Reactie()
        mijn.e[sleutel] = weg ? nil : emoji
        zetLokaal(r, mijn)
        let waarde: Any
        if weg { waarde = FieldValue.delete() } else { waarde = emoji }
        try await schrijfReactie(r, ["e": [sleutel: waarde]])
    }

    /// Opmerking plaatsen of wijzigen (hooguit 140 tekens); leeg = weghalen. `false` = nog niet bevestigd (geen
    /// verbinding): de opmerking staat op het toestel en gaat vanzelf mee zodra er internet is.
    @discardableResult
    func zetOpmerking(_ r: Int, _ mid: String, _ tekst: String) async throws -> Bool {
        let t = String(tekst.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140))
        if Woordfilter.bevat(t) { throw InhoudFout.scheldwoord }
        var mijn = reacties[r]?[ik] ?? Reactie()
        let oud = mijn.c[mid]
        mijn.c[mid] = t.isEmpty ? nil : Reactie.Opmerking(t: t, at: .now)
        zetLokaal(r, mijn)
        let waarde: Any
        if t.isEmpty {
            waarde = FieldValue.delete()
        } else {
            let o: [String: Any] = ["t": t, "at": FieldValue.serverTimestamp()]
            waarde = o
        }
        do {
            return try await schrijfReactie(r, ["c": [mid: waarde]])
        } catch {
            // geweigerd: niet doen alsof hij er staat
            var terug = reacties[r]?[ik] ?? Reactie()
            terug.c[mid] = oud
            zetLokaal(r, terug)
            throw error
        }
    }

    private func zetLokaal(_ r: Int, _ mijn: Reactie) {
        var ronde = reacties[r] ?? [:]
        ronde[ik] = mijn
        reacties[r] = ronde
    }

    /// `true` = de database heeft het bevestigd; `false` = na 8 seconden nog geen antwoord (geen verbinding).
    @discardableResult
    private func schrijfReactie(_ r: Int, _ velden: [String: Any]) async throws -> Bool {
        guard !proef else { return true }
        var data = velden
        data["round"] = r
        data["updatedAt"] = FieldValue.serverTimestamp()
        let ref = Firestore.firestore().collection("reacties").document(Self.reactieId(r, ik))
        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<Bool, Error>) in
            let eenmalig = Eenmalig(c)
            ref.setData(data, merge: true) { fout in
                if let fout { eenmalig.mislukt(fout) } else { eenmalig.klaar(true) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { eenmalig.klaar(false) }
        }
    }
}
