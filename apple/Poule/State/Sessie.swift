import Foundation
import Observation
import UIKit
import AuthenticationServices
import CryptoKit
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
@preconcurrency import GoogleSignIn

/// Instellingen die pas bij het bouwen in de app komen (uit GitHub-geheimen), nooit in de openbare code.
enum Instellingen {
    /// De pagina's die op de website van de poule staan (zie `public/privacy.html` e.d. van de webapp).
    enum Pagina: String { case privacy, voorwaarden, contact }

    /// De deelnemers, in dezelfde volgorde als `players` in `public/config.js` van de webapp.
    static var spelers: [String] { bestand?.spelers ?? [] }

    /// Het webadres van de poule (`https://<projectID>.web.app`), bij het bouwen ingevuld.
    static var webadres: URL? {
        guard let tekst = bestand?.webadres, !tekst.isEmpty else { return nil }
        return URL(string: tekst)
    }

    /// Adres van een pagina op de website, of `nil` zonder webadres.
    static func link(_ p: Pagina, basis: URL? = webadres) -> URL? {
        basis?.appendingPathComponent("\(p.rawValue).html")
    }

    /// Afdruk van de uitnodigingscode (de code zelf staat nooit in de app). Eerst de opstartparameter
    /// `pouleCodeHash` (voor tests), dan `PouleInstellingen.json`.
    static var codeHash: String? {
        if let h = UserDefaults.standard.string(forKey: "pouleCodeHash"), !h.isEmpty { return h }
        guard let h = bestand?.codeHash, !h.isEmpty else { return nil }
        return h
    }

    /// sha256 (hex, kleine letters) van de code zonder spaties aan begin en eind, in kleine letters.
    static func hash(_ code: String) -> String {
        let schoon = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return SHA256.hash(data: Data(schoon.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Is het Firebase-bestand bij het bouwen meegegeven?
    static var heeftFirebase: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    private static let bestand: Bestand? = {
        guard let url = Bundle.main.url(forResource: "PouleInstellingen", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Bestand.self, from: data)
    }()

    private struct Bestand: Decodable {
        let spelers: [String]
        let webadres: String?
        let codeHash: String?
    }
}

/// Opstartparameters voor de schermafbeeldingen in de simulator (verzonnen gegevens, geen database).
enum Proef {
    /// Opstartparameter `-pouleProef YES` (tests en schermafbeeldingen): geen balk, geen Stoppen.
    static var opstart: Bool { UserDefaults.standard.bool(forKey: "pouleProef") }
    /// Aangezet met de knop "Probeer de app" op het inlogscherm (bewaard onder `poule.proefKnop`).
    static var viaKnop: Bool { UserDefaults.standard.bool(forKey: "poule.proefKnop") }
    static func zetKnop(_ aan: Bool) { UserDefaults.standard.set(aan, forKey: "poule.proefKnop") }
    /// Verzonnen gegevens in gebruik, door de opstartparameter of door de knop. Wordt telkens opnieuw gelezen.
    static var aan: Bool { opstart || viaKnop }
    static var scherm: String { UserDefaults.standard.string(forKey: "pouleScherm") ?? "" }
    static let spelers = (1...8).map { "Speler \($0)" }
}

/// Wie is er ingelogd, en aan welke deelnemer is dat account gekoppeld?
@MainActor
@Observable
final class Sessie {
    enum Fase: Equatable {
        case laden
        case nietIngesteld
        case uitgelogd
        case koppelen
        case ingelogd(naam: String)
    }

    private(set) var fase: Fase = .laden
    private(set) var email: String = ""
    var bezig = false
    var fout: String?
    var melding: String?

    private(set) var spelers: [String]
    /// Is de uitnodigingscode op dit toestel ingevuld? Altijd `true` zonder code in de app. Anders bewaren we de
    /// afdruk van de goede code (`poule.codeOk`); verandert de code in een nieuwe versie, dan vraagt de app er weer om.
    private(set) var codeOk = true
    private var luisteraar: AuthStateDidChangeListenerHandle?

    private static let codeOkSleutel = "poule.codeOk"

    private static func leesCodeOk() -> Bool {
        guard let nu = Instellingen.codeHash else { return true }
        return UserDefaults.standard.string(forKey: codeOkSleutel) == nu
    }

    /// Klopt de code? Zo ja, dan onthoudt de app dat op dit toestel.
    @discardableResult
    func controleerCode(_ code: String) -> Bool {
        guard let nu = Instellingen.codeHash else { codeOk = true; return true }
        guard Instellingen.hash(code) == nu else { return false }
        UserDefaults.standard.set(nu, forKey: Self.codeOkSleutel)
        codeOk = true
        return true
    }

    init() {
        // de opstartparameter `pouleCodeHash` is alleen voor tests: begin dan altijd zonder onthouden code
        if let h = UserDefaults.standard.string(forKey: "pouleCodeHash"), !h.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.codeOkSleutel)
        }
        codeOk = Self.leesCodeOk()
        // de knop geldt alleen zolang de app open is: bij een nieuwe start weer het gewone inlogscherm
        if !Proef.opstart { Proef.zetKnop(false) }
        if Proef.aan {
            spelers = Proef.spelers
            email = "speler1@voorbeeld.nl"
            switch Proef.scherm {
            case "login": fase = .uitgelogd
            case "koppelen": fase = .koppelen
            default: fase = .ingelogd(naam: Proef.spelers[0])
            }
            return
        }
        spelers = Instellingen.spelers
        guard Instellingen.heeftFirebase else {
            fase = .nietIngesteld
            return
        }
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        if let clientID = FirebaseApp.app()?.options.clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }
        luisteraar = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let uid = user?.uid
            let mail = user?.email ?? ""
            Task { @MainActor in await self?.accountVeranderd(uid: uid, email: mail) }
        }
    }

    // MARK: - Na inloggen: welke deelnemer?

    private func accountVeranderd(uid: String?, email: String) async {
        if Proef.viaKnop { return }   // tijdens "Probeer de app" blijft het account buiten beeld
        self.email = email
        guard let uid else {
            fase = .uitgelogd
            return
        }
        fase = .laden
        do {
            let doc = try await Firestore.firestore().collection("users").document(uid).getDocument()
            if let naam = doc.data()?["player"] as? String, !naam.isEmpty {
                fase = .ingelogd(naam: naam)
            } else {
                fase = .koppelen
            }
        } catch {
            fout = "Je gegevens ophalen lukte niet: \(Self.tekst(error))"
            fase = .koppelen
        }
    }

    // MARK: - Inloggen

    func inloggen(email: String, wachtwoord: String) async {
        await doe { _ = try await Auth.auth().signIn(withEmail: email, password: wachtwoord) }
    }

    func accountMaken(email: String, wachtwoord: String) async {
        await doe { _ = try await Auth.auth().createUser(withEmail: email, password: wachtwoord) }
    }

    func herstelmail(email: String) async {
        await doe {
            try await Auth.auth().sendPasswordReset(withEmail: email)
            self.melding = "We hebben een mail gestuurd naar \(email). Volg de link om een nieuw wachtwoord te kiezen."
        }
    }

    func inloggenMetGoogle() async {
        guard let venster = Self.bovensteScherm() else {
            fout = "Inloggen met Google lukte niet: geen scherm gevonden."
            return
        }
        await doe {
            let resultaat = try await GIDSignIn.sharedInstance.signIn(withPresenting: venster)
            guard let idToken = resultaat.user.idToken?.tokenString else {
                throw NSError(domain: "Poule", code: 1, userInfo: [NSLocalizedDescriptionKey: "Google gaf geen inlogbewijs terug."])
            }
            let bewijs = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: resultaat.user.accessToken.tokenString)
            _ = try await Auth.auth().signIn(with: bewijs)
        }
    }

    func inloggenMetApple() async {
        await doe {
            let antwoord = try await AppleLogin().vraag()
            _ = try await Auth.auth().signIn(with: antwoord.bewijs)
        }
    }

    /// "Probeer de app": voorbeeldgegevens zonder account (Taak 12 zet hier eerst een toestemmingsscherm voor).
    func startProef() {
        Proef.zetKnop(true)
        spelers = Proef.spelers
        email = "speler1@voorbeeld.nl"
        fout = nil
        melding = nil
        fase = .ingelogd(naam: Proef.spelers[0])
    }

    /// Stoppen: terug naar de gewone stand (meestal het inlogscherm), zonder voorbeeldgegevens.
    func stopProef() {
        Proef.zetKnop(false)
        if Proef.opstart {
            fase = .uitgelogd   // opstartparameter (tests): spelers blijven de verzonnen namen
            return
        }
        spelers = Instellingen.spelers
        email = ""
        guard Instellingen.heeftFirebase, FirebaseApp.app() != nil, let user = Auth.auth().currentUser else {
            fase = Instellingen.heeftFirebase ? .uitgelogd : .nietIngesteld
            return
        }
        let uid = user.uid, mail = user.email ?? ""
        fase = .laden
        Task { await accountVeranderd(uid: uid, email: mail) }
    }

    func uitloggen() {
        if Proef.viaKnop { stopProef(); return }
        if Proef.aan { fase = .uitgelogd; return }
        GIDSignIn.sharedInstance.signOut()
        do { try Auth.auth().signOut() } catch { fout = "Uitloggen lukte niet: \(Self.tekst(error))" }
    }

    // MARK: - Account verwijderen (regel 5.1.1(v) van de App Store)

    enum HerinlogSoort: Equatable { case apple, google, wachtwoord, geen }

    /// Hoe moet dit account opnieuw bewijzen wie het is? De eerste die past uit apple.com, google.com, password.
    static func herinlogSoort(_ providers: [String]) -> HerinlogSoort {
        if providers.contains("apple.com") { return .apple }
        if providers.contains("google.com") { return .google }
        if providers.contains("password") { return .wachtwoord }
        return .geen
    }

    /// Hoe dit account is aangemeld (voor het venster Account verwijderen).
    var herinlog: HerinlogSoort {
        guard !Proef.aan, Instellingen.heeftFirebase, FirebaseApp.app() != nil, let user = Auth.auth().currentUser else { return .geen }
        return Self.herinlogSoort(user.providerData.map(\.providerID))
    }

    /// Fout van de laatste poging om het account te verwijderen (voor het venster zelf).
    var verwijderFout: String?
    var verwijderBezig = false

    private static let verwijderMislukt = "Verwijderen lukte nu niet. Probeer het zo nog eens."

    /// Wist het account. Volgorde staat vast: proef, opnieuw inloggen, toestel afmelden, server (alleen met koppeling),
    /// Apple intrekken, account wissen, uitloggen. Geeft `true` als het account weg is.
    func verwijderAccount(hulpUrl: String?, ookVoorspellingen: Bool, wachtwoord: String?) async -> Bool {
        verwijderFout = nil
        if Proef.aan {
            stopProef()
            melding = "Je account is verwijderd."
            return true
        }
        guard let user = Auth.auth().currentUser else {
            verwijderFout = Self.verwijderMislukt
            return false
        }
        verwijderBezig = true
        defer { verwijderBezig = false }
        // 2. opnieuw inloggen (afbreken: niets gewist, geen fouttekst)
        var appleCode: String?
        do {
            switch herinlog {
            case .apple:
                let antwoord = try await AppleLogin().vraag()
                appleCode = antwoord.code
                try await user.reauthenticate(with: antwoord.bewijs)
            case .google:
                guard let venster = Self.bovensteScherm() else { throw NSError(domain: "Poule", code: 4, userInfo: [NSLocalizedDescriptionKey: "Opnieuw inloggen met Google lukte niet: geen scherm gevonden."]) }
                let resultaat = try await GIDSignIn.sharedInstance.signIn(withPresenting: venster)
                guard let idToken = resultaat.user.idToken?.tokenString else {
                    throw NSError(domain: "Poule", code: 1, userInfo: [NSLocalizedDescriptionKey: "Google gaf geen inlogbewijs terug."])
                }
                try await user.reauthenticate(with: GoogleAuthProvider.credential(withIDToken: idToken, accessToken: resultaat.user.accessToken.tokenString))
            case .wachtwoord:
                guard let mail = user.email, let wachtwoord, !wachtwoord.isEmpty else {
                    throw NSError(domain: "Poule", code: 5, userInfo: [NSLocalizedDescriptionKey: "Vul je wachtwoord in."])
                }
                try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: mail, password: wachtwoord))
            case .geen:
                break
            }
        } catch {
            if error is CancellationError { return false }
            if (error as? ASAuthorizationError)?.code == .canceled { return false }
            if (error as NSError).domain == kGIDSignInErrorDomain,
               (error as NSError).code == GIDSignInError.canceled.rawValue { return false }
            verwijderFout = Self.tekst(error)
            return false
        }
        // 3. dit toestel afmelden: meldingen, widgets, Live Activity en Siri-momentopname
        await Meldingen.shared.afmelden()
        Buitenkant.shared.afmelden()
        // 4. server: alleen als het account aan een deelnemer gekoppeld is
        if case .ingelogd = fase {
            guard await Self.verwijderOpServer(hulpUrl: hulpUrl, ookVoorspellingen: ookVoorspellingen, user: user) else { return false }
        }
        // 5. Apple: de koppeling intrekken
        if let appleCode {
            try? await Auth.auth().revokeToken(withAuthorizationCode: appleCode)
        }
        // 6. het account zelf
        do { try await user.delete() } catch {
            verwijderFout = Self.tekst(error)
            return false
        }
        // 7. uitloggen en melden
        GIDSignIn.sharedInstance.signOut()
        fase = .uitgelogd
        melding = "Je account is verwijderd."
        return true
    }

    /// `POST <hulpUrl>/verwijder`; toont de `fout` van de server als die er is, anders de algemene tekst.
    private func verwijderOpServer(hulpUrl: String?, ookVoorspellingen: Bool, user: User) async -> Bool {
        guard let basis = hulpUrl, !basis.isEmpty,
              let url = URL(string: (basis.hasSuffix("/") ? String(basis.dropLast()) : basis) + "/verwijder"),
              let tok = try? await user.getIDToken() else {
            verwijderFout = Self.verwijderMislukt
            return false
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue("Bearer " + tok, forHTTPHeaderField: "authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["ookVoorspellingen": ookVoorspellingen])
        guard let (d, antwoord) = try? await URLSession.shared.data(for: req),
              let st = (antwoord as? HTTPURLResponse)?.statusCode else {
            verwijderFout = Self.verwijderMislukt
            return false
        }
        if st == 200 { return true }
        let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any]
        verwijderFout = (j?["fout"] as? String) ?? Self.verwijderMislukt
        return false
    }

    // MARK: - Naam koppelen (zelfde schrijfacties als `claim` in de webapp)

    func koppel(_ naam: String) async {
        if Proef.aan { fase = .ingelogd(naam: naam); return }
        guard let user = Auth.auth().currentUser else { return }
        await doe {
            let db = Firestore.firestore()
            let batch = db.batch()
            batch.setData(["uid": user.uid, "email": user.email ?? "", "claimedAt": FieldValue.serverTimestamp()],
                          forDocument: db.collection("players").document(naam))
            batch.setData(["player": naam], forDocument: db.collection("users").document(user.uid))
            do {
                try await batch.commit()
            } catch {
                throw NSError(domain: "Poule", code: 2, userInfo: [NSLocalizedDescriptionKey:
                    "\(naam) is al aan een ander account gekoppeld, of je mag dit niet. Vraag de beheerder om hulp."])
            }
            self.fase = .ingelogd(naam: naam)
        }
    }

    // MARK: - Hulp

    private func doe(_ werk: @MainActor () async throws -> Void) async {
        bezig = true
        fout = nil
        melding = nil
        defer { bezig = false }
        do { try await werk() } catch {
            if error is CancellationError { return }
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            if (error as NSError).domain == kGIDSignInErrorDomain,
               (error as NSError).code == GIDSignInError.canceled.rawValue { return }
            fout = Self.tekst(error)
        }
    }

    static func tekst(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == "Poule" { return ns.localizedDescription }
        if ns.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: ns.code) {
            switch code {
            case .wrongPassword, .invalidCredential, .userNotFound: return "E-mailadres of wachtwoord klopt niet."
            case .invalidEmail: return "Dit is geen geldig e-mailadres."
            case .emailAlreadyInUse: return "Er is al een account met dit e-mailadres. Log in of kies Wachtwoord vergeten."
            case .weakPassword: return "Kies een wachtwoord van minstens 6 tekens."
            case .networkError: return "Geen verbinding. Probeer het zo nog eens."
            case .tooManyRequests: return "Te veel pogingen. Wacht even en probeer het opnieuw."
            case .accountExistsWithDifferentCredential: return "Dit e-mailadres hoort bij een andere manier van inloggen. Probeer de andere knop."
            default: break
            }
        }
        if ns.domain == FirestoreErrorDomain { return "De database gaf een fout (\(ns.code))." }
        return ns.localizedDescription
    }

    private static func bovensteScherm() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var vc = scene?.keyWindow?.rootViewController
        while let volgende = vc?.presentedViewController { vc = volgende }
        return vc
    }
}
