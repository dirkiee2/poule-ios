import FirebaseAuth
import Foundation
import MetricKit
import UIKit

/// Crashmelder (`beheer/fouten` via poule-hulp `POST /fout`).
///
/// 1. **Laatste stappen**: de app onthoudt de laatste 20 dingen die je deed (tabblad, venster, deelnemer…).
/// 2. **Vastgelopen?** Zolang de app op de voorgrond staat, staat er een vlag aan. Staat die bij het openen nog aan,
///    dan is de app de vorige keer niet netjes weggegaan (crash of door iOS gestopt): de speler ziet een melding
///    en de laatste stappen gaan naar de beheerder. De vlag gaat pas aan als de app echt in beeld is: iOS start de app
///    ook zelf op de achtergrond (Live Activity) en stopt hem daarna weer; dat is geen crash.
/// 3. **Crashrapport van Apple** (MetricKit): iOS levert het rapport bij een volgende start; dat gaat er ook heen.
/// Meldingen die nog niet verstuurd konden worden (geen verbinding, nog niet ingelogd) blijven bewaard.
@MainActor
final class Foutmelder: NSObject {
    static let shared = Foutmelder()

    private let d = UserDefaults.standard
    private static let kStappen = "poule.fout.stappen"
    private static let kActief = "poule.fout.inbeeld"   // nieuwe naam sinds 1.1.1: de oude vlag kon onterecht aan staan
    private static let kWachtrij = "poule.fout.wachtrij"
    fileprivate static let kVorige = "poule.fout.vorige"
    private static let maxStappen = 20

    /// De vorige keer is de app vastgelopen: toon "Sorry" (één keer).
    private(set) var vorigeKeerVastgelopen = false
    private var gestart = false
    private var bezig = false

    /// Bij het opstarten van de app, één keer.
    func start() {
        guard !gestart else { return }
        gestart = true
        let vastgelopen = Self.nieuweStart(d)
        // proefmodus (tests, rondgang, schermafbeeldingen): die sluiten de app hard af; dat is geen crash
        if vastgelopen, !Self.inTest, !Proef.aan {
            vorigeKeerVastgelopen = true
            zetInWachtrij(soort: "Vastgelopen", tekst: "De app ging de vorige keer niet netjes dicht (crash of gestopt door iOS).",
                          stappen: d.stringArray(forKey: Self.kVorige) ?? [])
        }
        // `-pouleSorry YES`: de melding laten zien (schermafbeeldingen)
        if d.bool(forKey: "pouleSorry") { vorigeKeerVastgelopen = true }
        MXMetricManager.shared.add(self)
        stap("app gestart")
        let centrum = NotificationCenter.default
        centrum.addObserver(self, selector: #selector(inBeeld), name: UIApplication.didBecomeActiveNotification, object: nil)
        centrum.addObserver(self, selector: #selector(uitBeeld), name: UIApplication.didEnterBackgroundNotification, object: nil)
        centrum.addObserver(self, selector: #selector(uitBeeld), name: UIApplication.willTerminateNotification, object: nil)
    }

    /// Begin van een nieuwe start: was de app de vorige keer in beeld toen hij stopte? Bewaart de stappen van toen
    /// (voor het crashrapport van Apple dat later binnenkomt) en begint schoon, met de vlag uit.
    static func nieuweStart(_ d: UserDefaults) -> Bool {
        let vastgelopen = d.bool(forKey: kActief)
        d.set(d.stringArray(forKey: kStappen) ?? [], forKey: kVorige)
        d.set([String](), forKey: kStappen)
        d.set(false, forKey: kActief)
        return vastgelopen
    }

    /// De vlag "in beeld": alleen een crash op de voorgrond laat hem staan.
    static func zetVlag(_ aan: Bool, _ d: UserDefaults) { d.set(aan, forKey: kActief) }

    /// De speler heeft de melding gezien.
    func gezien() { vorigeKeerVastgelopen = false }

    @objc private func inBeeld() {
        Self.zetVlag(true, d)
        stap("app in beeld")
    }

    @objc private func uitBeeld() {
        Self.zetVlag(false, d)
        stap("app weg")
    }

    /// Eén stap onthouden, met tijd ("14:03:12 venster Vergelijk").
    func stap(_ s: String) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        var lijst = stappen
        lijst.append(f.string(from: .now) + " " + String(s.prefix(110)))
        d.set(Array(lijst.suffix(Self.maxStappen)), forKey: Self.kStappen)
    }

    var stappen: [String] { d.stringArray(forKey: Self.kStappen) ?? [] }

    var wachtrij: [[String: Any]] { (d.array(forKey: Self.kWachtrij) as? [[String: Any]]) ?? [] }

    func zetInWachtrij(soort: String, tekst: String, stappen: [String]) {
        var m: [String: Any] = [
            "bron": "ios", "soort": soort, "tekst": tekst, "stappen": stappen,
            "at": Int(Date.now.timeIntervalSince1970 * 1000),
            "versie": Self.versie, "toestel": Self.toestel, "os": "iOS " + UIDevice.current.systemVersion,
        ]
        m = m.filter { !(($0.value as? String)?.isEmpty ?? false) }
        d.set(Array((wachtrij + [m]).suffix(10)), forKey: Self.kWachtrij)
    }

    /// Verstuur wat in de wachtrij staat (zodra poule-hulp bekend is en de speler is ingelogd).
    func verstuur(hulpUrl: String?) async {
        guard !bezig, !wachtrij.isEmpty, let basis = hulpUrl, !basis.isEmpty,
              let url = URL(string: (basis.hasSuffix("/") ? String(basis.dropLast()) : basis) + "/fout"),
              let gebruiker = Auth.auth().currentUser else { return }
        bezig = true
        defer { bezig = false }
        guard let tok = try? await gebruiker.getIDToken() else { return }
        var rest: [[String: Any]] = []
        for m in wachtrij {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 20
            req.setValue("application/json", forHTTPHeaderField: "content-type")
            req.setValue("Bearer " + tok, forHTTPHeaderField: "authorization")
            req.httpBody = try? JSONSerialization.data(withJSONObject: m)
            let st = ((try? await URLSession.shared.data(for: req))?.1 as? HTTPURLResponse)?.statusCode ?? 0
            // 200 = bewaard, 4xx = niet opnieuw proberen (geweigerd/te veel); geen verbinding of 5xx = later opnieuw
            if st == 0 || st >= 500 { rest.append(m) }
        }
        d.set(rest, forKey: Self.kWachtrij)
    }

    // MARK: - Crashrapport van Apple (MetricKit)

    /// Een crashrapport van MetricKit als tekst: soort, reden en de bovenste regels van de vastgelopen draad.
    nonisolated static func tekst(_ c: MXCrashDiagnostic) -> (soort: String, tekst: String) {
        var soort = "Crash"
        var regels: [String] = []
        if let t = c.exceptionType { soort = Self.exceptionNaam(t.int32Value); regels.append("Exception: \(soort) (\(t))") }
        if let s = c.signal { regels.append("Signaal: \(Self.signaalNaam(s.int32Value)) (\(s))") }
        if let r = c.terminationReason { regels.append("Reden: \(r)") }
        if #available(iOS 17.0, *), let e = c.exceptionReason {
            regels.append("Uitleg: \(e.className) \(e.exceptionName): \(e.composedMessage)")
        }
        regels.append("Versie: \(c.applicationVersion)")
        regels.append(contentsOf: Self.draad(c.callStackTree.jsonRepresentation()))
        return (soort, regels.joined(separator: "\n"))
    }

    /// De vastgelopen draad uit de JSON van MetricKit: per regel bestand + afstand (symboliseren kan met de dSYM).
    nonisolated static func draad(_ json: Data) -> [String] {
        guard let j = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let draden = j["callStacks"] as? [[String: Any]] else { return [] }
        let gekozen = draden.first { ($0["threadAttributed"] as? Bool) == true } ?? draden.first
        var uit = ["Vastgelopen draad:"]
        var frames = (gekozen?["callStackRootFrames"] as? [[String: Any]]) ?? []
        // de boom van MetricKit: elk frame heeft subFrames (de aanroeper); plat maken, hooguit 30
        var n = 0
        while let f = frames.first, n < 30 {
            let naam = f["binaryName"] as? String ?? "?"
            let off = (f["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue ?? 0
            let uuid = (f["binaryUUID"] as? String).map { String($0.prefix(8)) } ?? ""
            uit.append("  \(naam) +\(off) \(uuid)")
            frames = (f["subFrames"] as? [[String: Any]]) ?? []
            n += 1
        }
        return uit
    }

    nonisolated static func exceptionNaam(_ t: Int32) -> String {
        switch t {
        case 1: "EXC_BAD_ACCESS"
        case 2: "EXC_BAD_INSTRUCTION"
        case 3: "EXC_ARITHMETIC"
        case 6: "EXC_BREAKPOINT"
        case 10: "EXC_CRASH"
        case 11: "EXC_RESOURCE"
        case 12: "EXC_GUARD"
        default: "Exception \(t)"
        }
    }

    nonisolated static func signaalNaam(_ s: Int32) -> String {
        switch s {
        case 4: "SIGILL"
        case 5: "SIGTRAP"
        case 6: "SIGABRT"
        case 9: "SIGKILL"
        case 10: "SIGBUS"
        case 11: "SIGSEGV"
        default: "signaal \(s)"
        }
    }

    nonisolated static var versie: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }

    nonisolated static var toestel: String {
        var s = utsname()
        uname(&s)
        return withUnsafeBytes(of: &s.machine) { b in String(decoding: b.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// In unit-tests nooit "vastgelopen" melden.
    private static var inTest: Bool { NSClassFromString("XCTestCase") != nil }
}

extension Foutmelder: MXMetricManagerSubscriber {
    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let rapporten = payloads.flatMap { $0.crashDiagnostics ?? [] }.map { Foutmelder.tekst($0) }
        guard !rapporten.isEmpty else { return }
        Task { @MainActor in
            for r in rapporten {
                let vorige = UserDefaults.standard.stringArray(forKey: Foutmelder.kVorige) ?? []
                Foutmelder.shared.zetInWachtrij(soort: r.soort, tekst: r.tekst, stappen: vorige)
            }
        }
    }
}
