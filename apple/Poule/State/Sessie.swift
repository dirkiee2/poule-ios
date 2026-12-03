import Foundation
import Observation
import UIKit
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
@preconcurrency import GoogleSignIn

/// Instellingen die pas bij het bouwen in de app komen (uit GitHub-geheimen), nooit in de openbare code.
enum Instellingen {
    /// De deelnemers, in dezelfde volgorde als `players` in `public/config.js` van de webapp.
    static let spelers: [String] = {
        guard let url = Bundle.main.url(forResource: "PouleInstellingen", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONDecoder().decode(Bestand.self, from: data) else { return [] }
        return json.spelers
    }()

    /// Is het Firebase-bestand bij het bouwen meegegeven?
    static var heeftFirebase: Bool {
        Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil
    }

    private struct Bestand: Decodable { let spelers: [String] }
}

/// Opstartparameters voor de schermafbeeldingen in de simulator (verzonnen gegevens, geen database).
enum Proef {
    static var aan: Bool { UserDefaults.standard.bool(forKey: "pouleProef") }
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

    let spelers: [String]
    private var luisteraar: AuthStateDidChangeListenerHandle?

    init() {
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

    func uitloggen() {
        if Proef.aan { fase = .uitgelogd; return }
        GIDSignIn.sharedInstance.signOut()
        do { try Auth.auth().signOut() } catch { fout = "Uitloggen lukte niet: \(Self.tekst(error))" }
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
