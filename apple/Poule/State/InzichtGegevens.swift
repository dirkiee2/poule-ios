import Foundation
import UIKit
import UserNotifications
@preconcurrency import FirebaseFirestore

/// Beheer → Inzicht, zoals `markSeen`, `betrokkenheid`, `feitenCard`, `kostenCard` en `claudeCard` in de webapp.
/// Alles behalve `markeerGezien` is alleen voor de beheerder (de databaseregels laten anderen niet lezen).
extension PouleData {
    // MARK: - Laatst actief (`gezien/<naam>`)

    /// Hooguit eens per uur per toestel, of eerder als toestel of meldingen veranderen (`markSeen`).
    func markeerGezien(meldingen status: UNAuthorizationStatus, nu: Date = .now) {
        guard !proef, spelers.contains(ik) else { return }
        let meld = Self.meldingTekst(status)
        let toestel = UIDevice.current.userInterfaceIdiom == .pad ? "iPad-app" : "iPhone-app"
        let scherm = "eigen app"
        let k = "\(ik)|\(toestel)|\(scherm)|\(meld)"
        let d = UserDefaults.standard
        if d.string(forKey: "pouleGezienK") == k, nu.timeIntervalSince1970 - d.double(forKey: "pouleGezienAt") < 3600 { return }
        d.set(k, forKey: "pouleGezienK")
        d.set(nu.timeIntervalSince1970, forKey: "pouleGezienAt")
        let gegevens: [String: Any] = ["at": FieldValue.serverTimestamp(), "toestel": toestel, "scherm": scherm,
                                       "meldingen": meld, "toestellen": [toestel: FieldValue.serverTimestamp()]]
        Firestore.firestore().collection("gezien").document(ik).setData(gegevens, merge: true, completion: nil)
    }

    nonisolated static func meldingTekst(_ s: UNAuthorizationStatus) -> String {
        switch s {
        case .authorized, .provisional, .ephemeral: "aan"
        case .denied: "geblokkeerd"
        default: "uit"
        }
    }

    // MARK: - Inzicht laden (alleen beheerder)

    struct Gezien: Sendable {
        let at: Double          // seconden sinds 1970, 0 = nooit
        let toestel: String
        let scherm: String
        let meldingen: String
        let toestellen: [String: Double]
    }

    struct Inzicht: Sendable {
        var gezien: [String: Gezien] = [:]
        /// Per deelnemer de e-mail en uid van het gekoppelde account (`players/<naam>`).
        var eigen: [String: [String]] = [:]
        /// `beheer/kosten.m`: maand → taak → (aantal, cent).
        var kosten: [String: [String: (n: Int, cent: Double)]] = [:]
        var claude = ClaudeInstelling()
    }

    struct ClaudeInstelling: Sendable, Equatable {
        var overOns = ""
        var tip = ""
        var tipVoor = 0
        var toon = "knipoog"
        var bijgewerkt: Date?
    }

    func laadInzicht() async {
        if proef {
            inzicht = Self.proefInzicht(spelers, ik: ik)
            return
        }
        let db = Firestore.firestore()
        var uit = Inzicht()
        let gq = db.collection("gezien")
        uit.gezien = await withCheckedContinuation { (c: CheckedContinuation<[String: Gezien], Never>) in
            gq.getDocuments { snap, _ in
                var d: [String: Gezien] = [:]
                for x in snap?.documents ?? [] { d[x.documentID] = Self.leesGezien(x.data()) }
                c.resume(returning: d)
            }
        }
        let pq = db.collection("players")
        uit.eigen = await withCheckedContinuation { (c: CheckedContinuation<[String: [String]], Never>) in
            pq.getDocuments { snap, _ in
                var d: [String: [String]] = [:]
                for x in snap?.documents ?? [] { d[x.documentID] = Self.leesEigen(x.data()) }
                c.resume(returning: d)
            }
        }
        let kref = db.collection("beheer").document("kosten")
        uit.kosten = await withCheckedContinuation { (c: CheckedContinuation<[String: [String: (n: Int, cent: Double)]], Never>) in
            kref.getDocument { snap, _ in c.resume(returning: Self.leesKosten(snap?.data() ?? [:])) }
        }
        let cref = db.collection("beheer").document("claude")
        uit.claude = await withCheckedContinuation { (c: CheckedContinuation<ClaudeInstelling, Never>) in
            cref.getDocument { snap, _ in c.resume(returning: Self.leesClaude(snap?.data() ?? [:])) }
        }
        inzicht = uit
    }

    nonisolated static func leesEigen(_ x: [String: Any]) -> [String] {
        [x["email"] as? String, x["uid"] as? String].compactMap { $0?.lowercased() }.filter { !$0.isEmpty }
    }

    nonisolated static func seconden(_ v: Any?) -> Double {
        if let t = v as? Timestamp { return t.dateValue().timeIntervalSince1970 }
        if let d = v as? Date { return d.timeIntervalSince1970 }
        return 0
    }

    nonisolated static func leesGezien(_ x: [String: Any]) -> Gezien {
        var t: [String: Double] = [:]
        for (k, v) in x["toestellen"] as? [String: Any] ?? [:] { t[k] = seconden(v) }
        return Gezien(at: seconden(x["at"]), toestel: x["toestel"] as? String ?? "", scherm: x["scherm"] as? String ?? "",
                      meldingen: x["meldingen"] as? String ?? "", toestellen: t)
    }

    nonisolated static func leesKosten(_ x: [String: Any]) -> [String: [String: (n: Int, cent: Double)]] {
        var uit: [String: [String: (n: Int, cent: Double)]] = [:]
        for (maand, taken) in x["m"] as? [String: Any] ?? [:] {
            var t: [String: (n: Int, cent: Double)] = [:]
            for (taak, v) in taken as? [String: Any] ?? [:] {
                let d = v as? [String: Any] ?? [:]
                t[taak] = ((d["n"] as? NSNumber)?.intValue ?? 0, (d["cent"] as? NSNumber)?.doubleValue ?? 0)
            }
            uit[maand] = t
        }
        return uit
    }

    nonisolated static func leesClaude(_ x: [String: Any]) -> ClaudeInstelling {
        var c = ClaudeInstelling()
        c.overOns = x["overOns"] as? String ?? ""
        c.tip = x["tip"] as? String ?? ""
        c.tipVoor = (x["tipVoor"] as? NSNumber)?.intValue ?? Int(x["tipVoor"] as? String ?? "") ?? 0
        c.toon = x["toon"] as? String ?? "knipoog"
        let s = seconden(x["updatedAt"])
        c.bijgewerkt = s > 0 ? Date(timeIntervalSince1970: s) : nil
        return c
    }

    // MARK: - Betrokkenheid (`betrokkenheid`)

    struct Betrokken: Sendable, Equatable {
        var vol = 0         // rondes helemaal ingevuld
        var n = 0           // afgesloten rondes bekeken
        var mediaan: Double?    // uren voor de eerste aftrap (laatste wijziging)
        var laat = 0        // laatste wijziging in de 2 uur voor de eerste aftrap
        var na = 0          // nog na de eerste aftrap bijgewerkt
    }

    func betrokkenheid() -> (n: Int, per: [String: Betrokken]) {
        let rs = Array(rondeNummers.filter { r in
            let ms = wedstrijden(r)
            return !ms.isEmpty && ms.allSatisfy { Tijd.opSlot($0, nu: tik) }
        }.suffix(8))
        var per: [String: Betrokken] = [:]
        let eigen = inzicht?.eigen ?? [:]
        let status = Dictionary(uniqueKeysWithValues: rs.map { r in (r, klaarStatus(r)) })
        for p in spelers {
            var b = Betrokken(n: rs.count)
            var voorsprong: [Double] = []
            let mijn = eigen[p] ?? []
            for r in rs {
                let alles = status[r]?.first { $0.p == p }?.alles ?? false
                if alles { b.vol += 1 }
                guard alles, let v = voorspelling(r, p), v.bijgewerkt > 0 else { continue }
                let door = v.door.lowercased()
                if door == "import" || (!door.isEmpty && !mijn.contains(door)) { continue }
                guard let eerste = wedstrijden(r).map(Tijd.aftrap).min() else { continue }
                let uren = (eerste - v.bijgewerkt * 1000) / 3600e3
                if uren < 0 { b.na += 1 } else {
                    voorsprong.append(uren)
                    if uren < 2 { b.laat += 1 }
                }
            }
            voorsprong.sort()
            b.mediaan = voorsprong.isEmpty ? nil : voorsprong[voorsprong.count / 2]
            per[p] = b
        }
        return (rs.count, per)
    }

    /// "40 minuten", "5 uur", "2 dagen" (`hoursText`).
    nonisolated static func urenTekst(_ h: Double) -> String {
        if h < 2 { return "\(max(1, Int((h * 60).rounded()))) minuten" }
        if h < 48 { return "\(Int(h.rounded())) uur" }
        return "\(Int((h / 24).rounded())) dagen"
    }

    // MARK: - Seizoensfeiten (`feitenCard`)

    func seizoensfeiten() -> [(String, String)] {
        let st = statistieken()
        guard st.aantal > 0 else { return [] }
        func nl(_ x: Double, _ d: Int = 1) -> String {
            String(format: "%.\(d)f", x).replacingOccurrences(of: ".", with: ",")
        }
        var L: [(String, String)] = []
        let rs = rondeNummers.filter { r in
            let ms = wedstrijden(r)
            return !ms.isEmpty && ms.allSatisfy { parseScore($0.result) != nil }
        }
        let preds = spelers.reduce(0) { $0 + (st.spelers[$1]?.n ?? 0) }
        let exact = spelers.reduce(0) { $0 + (st.spelers[$1]?.exact ?? 0) }
        let rondes = rs.count == 1 ? "ronde" : "rondes"
        L.append(("Gespeeld", "\(st.aantal) wedstrijden in \(rs.count) afgeronde \(rondes)"))
        let pct = preds > 0 ? nl(Double(exact) / Double(preds) * 100, 0) : "0"
        L.append(("Voorspellingen", "\(preds) ingevuld, daarvan \(exact) exact goed (\(pct)%)"))
        var echt = 0
        for r in rondeNummers {
            for m in wedstrijden(r) { if let x = parseScore(m.result) { echt += x.0 + x.1 } }
        }
        let gA = Double(echt) / Double(st.aantal)
        let gP = Double(spelers.reduce(0) { $0 + (st.spelers[$1]?.goals ?? 0) }) / Double(max(1, preds))
        L.append(("Doelpunten per wedstrijd", "echt \(nl(gA)), de poule voorspelt gemiddeld \(nl(gP))"))
        if let v = st.meestVoorspeld.first, let u = st.meestUitgekomen.first {
            L.append(("Populairste uitslag", "\(v.0) wordt het vaakst voorspeld (\(v.1)×); \(u.0) komt het vaakst uit (\(u.1)×)"))
        }
        if !rs.isEmpty {
            func gem(_ r: Int) -> Double {
                Double(spelers.reduce(0) { $0 + rondePunten(r, $1, live: false) }) / Double(max(1, spelers.count))
            }
            let opGem = rs.sorted { gem($0) > gem($1) }
            if let a = opGem.first, let z = opGem.last {
                L.append(("Beste en moeilijkste ronde", "ronde \(a) (gemiddeld \(nl(gem(a))) punten) en ronde \(z) (\(nl(gem(z))))"))
            }
            func spreiding(_ r: Int) -> Int {
                let v = spelers.map { rondePunten(r, $0, live: false) }
                return (v.max() ?? 0) - (v.min() ?? 0)
            }
            let opSpr = rs.sorted { spreiding($0) < spreiding($1) }
            if let a = opSpr.first, let z = opSpr.last {
                L.append(("Strakste en ruimste ronde", "ronde \(a) (\(spreiding(a)) punten tussen eerste en laatste) en ronde \(z) (\(spreiding(z)))"))
            }
            func exacten(_ r: Int) -> Int {
                wedstrijden(r).reduce(0) { t, m in
                    t + spelers.filter { punten(r, m, $0, live: false)?.perfect == true }.count
                }
            }
            if let a = rs.sorted(by: { exacten($0) > exacten($1) }).first {
                L.append(("Meeste exacte uitslagen in één ronde", "\(exacten(a)) (ronde \(a))"))
            }
        }
        let laatste = laatsteAfgeslotenRonde()
        let rk = laatste > 0 ? stand(tot: laatste, extras: true) : []
        if rk.count > 1 {
            let d = rk[0].pts - rk[1].pts
            L.append(("Voorsprong van nummer 1", "\(naam(rk[0].p)) heeft \(d) \(d == 1 ? "punt" : "punten") meer dan \(naam(rk[1].p))"))
        }
        return L
    }

    // MARK: - Kosten van Claude (`kostenCard`)

    static let kostenNaam: [String: String] = [
        "rondebericht": "Persoonlijke zin bij \"Ronde klaar\"", "jouwronde": "Jouw ronde", "terugblik": "Terugblik", "voorbeschouwing": "Voorbeschouwing",
        "prijzen": "Seizoensprijzen", "nieuws": "Nieuws", "vireserve": "VI.nl-reserve", "vraag": "Vraag het de poule", "overig": "Overig",
    ]

    nonisolated static func dollar(_ cent: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "nl_NL")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return "$" + (f.string(from: NSNumber(value: cent / 100)) ?? "0,00")
    }

    nonisolated static func maandNaam(_ m: String) -> String {
        let d = m.split(separator: "-").compactMap { Int($0) }
        guard d.count == 2 else { return m }
        let namen = ["januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus", "september", "oktober", "november", "december"]
        return (1...12).contains(d[1]) ? "\(namen[d[1] - 1]) \(d[0])" : m
    }

    // MARK: - Claude sturen (`beheer/claude`)

    func slaClaudeOp(_ c: ClaudeInstelling) async throws {
        let gegevens: [String: Any] = [
            "overOns": String(c.overOns.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4000)),
            "tip": String(c.tip.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600)),
            "tipVoor": openRonde(), "toon": c.toon, "updatedAt": FieldValue.serverTimestamp(),
        ]
        if proef {
            var n = c
            n.tipVoor = openRonde()
            n.bijgewerkt = .now
            inzicht?.claude = n
            return
        }
        let ref = Firestore.firestore().collection("beheer").document("claude")
        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
            ref.setData(gegevens) { fout in
                if let fout { k.resume(throwing: fout) } else { k.resume() }
            }
        }
        var n = c
        n.tipVoor = openRonde()
        n.bijgewerkt = .now
        inzicht?.claude = n
    }

    // MARK: - Proefgegevens

    static func proefInzicht(_ spelers: [String], ik: String) -> Inzicht {
        var uit = Inzicht()
        let nu = Date.now.timeIntervalSince1970
        for (i, p) in spelers.enumerated() {
            let at = nu - Double(i * i) * 3 * 3600
            let toestel = i % 3 == 0 ? "iPhone-app" : i % 3 == 1 ? "iPhone" : "Computer (Windows)"
            let scherm = toestel == "iPhone-app" ? "eigen app" : i % 2 == 0 ? "app op beginscherm" : "in de browser"
            var t = [toestel: at]
            if i == 1 { t["Computer (Mac)"] = nu - 5 * 86400 }
            uit.gezien[p] = Gezien(at: at, toestel: toestel, scherm: scherm, meldingen: i == 5 ? "geblokkeerd" : "aan", toestellen: t)
        }
        uit.kosten = [
            "2026-12": ["terugblik": (1, 41), "voorbeschouwing": (1, 37), "rondebericht": (1, 18), "nieuws": (9, 22)],
            "2026-11": ["terugblik": (4, 160), "voorbeschouwing": (4, 151), "rondebericht": (4, 70), "nieuws": (40, 96), "vraag": (2, 23)],
        ]
        uit.claude = ClaudeInstelling(overOns: "Speler 2 is fan van FC Duinrand en voorspelt die club altijd te hoog.", tip: "", tipVoor: 0,
                                      toon: "knipoog", bijgewerkt: nil)
        return uit
    }
}
