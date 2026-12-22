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

    /// Het webadres van de poule (`https://<projectID>.web.app`), bij het bouwen ingevuld. De opstartparameter
    /// `pouleWebadres` (voor tests) gaat voor.
    static var webadres: URL? {
        if let t = UserDefaults.standard.string(forKey: "pouleWebadres"), !t.isEmpty { return URL(string: t) }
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
        /// Ingelogd, maar je gegevens ophalen lukte niet (geen internet of een storing): opnieuw proberen.
        case laadfout
        case koppelen
        /// Gekoppeld, maar het eerste scherm (spelregels en keuze voor Claude) is nog niet afgerond.
        case toestemming(naam: String)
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
    /// Keuzes uit `users/<uid>` (akkoord, Claude, verborgen), samengevoegd met wat lokaal bewaard is.
    private(set) var keuzes = Keuzes()
    /// Wat `users/<uid>.ai` in de database nu is (`nil` = nog niets): `aiAt` gaat alleen mee als `ai` daarvan afwijkt.
    private var serverAi: Bool?
    private var luisteraar: AuthStateDidChangeListenerHandle?

    private static let codeOkSleutel = "poule.codeOk"
    private static let proefKeuzesSleutel = "poule.proef.keuzes"
    private static func keuzesSleutel(_ uid: String) -> String { "poule.keuzes.\(uid)" }
    private static func leesLokaal(_ uid: String) -> Keuzes {
        Keuzes(json: UserDefaults.standard.data(forKey: keuzesSleutel(uid)))
    }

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
            case "laadfout":
                keuzes = Keuzes(["akkoord": Keuzes.versie, "ai": false])
                fase = .laadfout
                fout = Self.laadfoutUitleg
            case "koppelen": fase = .koppelen
            case "toestemming":
                keuzes = Keuzes()   // altijd als nieuwe keurder
                fase = .toestemming(naam: Proef.spelers[0])
            default:
                // schermafbeeldingen en tests slaan het toestemmingsscherm over
                let bewaard = Keuzes(json: UserDefaults.standard.data(forKey: Self.proefKeuzesSleutel))
                keuzes = bewaard.klaar ? bewaard : Keuzes(["akkoord": Keuzes.versie, "ai": false])
                fase = .ingelogd(naam: Proef.spelers[0])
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
            serverAi = nil
            if fase == .laadfout { fout = nil }
            fase = .uitgelogd
            return
        }
        fase = .laden
        do {
            let doc = try await Firestore.firestore().collection("users").document(uid).getDocument()
            if let naam = doc.data()?["player"] as? String, !naam.isEmpty {
                let k = Keuzes.samen(lokaal: Self.leesLokaal(uid), server: doc.data())
                serverAi = Keuzes(doc.data()).ai
                keuzes = k
                fase = k.klaar ? .ingelogd(naam: naam) : .toestemming(naam: naam)
                // de database weigerde het eerder (regels nog niet gepubliceerd): nu nog eens proberen
                if k.klaar, !Keuzes(doc.data()).klaar || k.verborgen != Keuzes(doc.data()).verborgen { Task { await self.bewaarKeuzes(k) } }
            } else {
                fase = .koppelen
            }
        } catch {
            // niet naar "kies je naam": dan lijkt het of je koppeling weg is
            Foutmelder.shared.stap("gegevens ophalen mislukt: \(Self.tekst(error))")
            fout = Self.laadfoutUitleg
            fase = .laadfout
        }
    }

    private static let laadfoutUitleg = "Controleer je internetverbinding en probeer het opnieuw. Je account en je voorspellingen zijn gewoon bewaard."

    /// Knop "Probeer opnieuw" na een mislukte start.
    func probeerOpnieuw() async {
        fout = nil
        if Proef.aan {
            fase = .ingelogd(naam: Proef.spelers[0])
            return
        }
        guard Instellingen.heeftFirebase, FirebaseApp.app() != nil, let user = Auth.auth().currentUser else {
            fase = Instellingen.heeftFirebase ? .uitgelogd : .nietIngesteld
            return
        }
        await accountVeranderd(uid: user.uid, email: user.email ?? "")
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

    /// "Probeer de app": voorbeeldgegevens zonder account, eerst met het toestemmingsscherm (elke keer als nieuwe keurder).
    func startProef() {
        Proef.zetKnop(true)
        spelers = Proef.spelers
        email = "speler1@voorbeeld.nl"
        fout = nil
        melding = nil
        UserDefaults.standard.removeObject(forKey: Self.proefKeuzesSleutel)
        keuzes = Keuzes()
        fase = .toestemming(naam: Proef.spelers[0])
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
        keuzes = Keuzes()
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

    /// Wist het account. Volgorde staat vast (beslissingen in `VerwijderPlan`): voorbeeldmodus verlaten (alleen als er
    /// een echt account is), webadres van poule-hulp controleren, opnieuw inloggen, `users/<uid>` van de server lezen
    /// (mislukt dat: stoppen), server (alleen met koppeling), pas daarna dit toestel afmelden, Apple intrekken,
    /// account wissen, uitloggen. Geeft `true` als het account weg is.
    func verwijderAccount(hulpUrl: String?, ookVoorspellingen: Bool, wachtwoord: String?) async -> Bool {
        verwijderFout = nil
        verwijderBezig = true
        defer { verwijderBezig = false }
        let proef = Proef.aan
        let heeftFirebase = Instellingen.heeftFirebase && FirebaseApp.app() != nil
        let echteUser: User? = heeftFirebase ? Auth.auth().currentUser : nil
        var basis = hulpUrl
        if (basis ?? "").isEmpty, echteUser != nil, !proef { basis = await leesHulpUrl() }
        var proefVerlaten = false
        switch VerwijderPlan.begin(proef: proef, echteGebruiker: echteUser != nil,
                                   gekoppeld: !proef && Self.isGekoppeld(fase), hulpUrl: basis) {
        case .alleenProefWissen:
            stopProef()
            melding = "Je account is verwijderd."
            return true
        case .fout:
            verwijderFout = Self.verwijderMislukt
            return false
        case .doorgaan(let verlaten):
            proefVerlaten = verlaten
        }
        guard let user = echteUser else {
            verwijderFout = Self.verwijderMislukt
            return false
        }
        // Mislukt of afgebroken: terug naar de voorbeeldmodus als we die hierboven verlaten hebben.
        func afbreken() -> Bool {
            if proefVerlaten { herstelProef() }
            return false
        }
        if proefVerlaten {
            // Het echte account wissen; de voorbeeldmodus gaat eruit zonder het scherm te verversen (anders sluit dit venster).
            verlaatProefStil(user)
            if (basis ?? "").isEmpty { basis = await leesHulpUrl() }
        }
        // opnieuw inloggen (afbreken: niets gewist, geen fouttekst)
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
            if error is CancellationError { return afbreken() }
            if (error as? ASAuthorizationError)?.code == .canceled { return afbreken() }
            if (error as NSError).domain == kGIDSignInErrorDomain,
               (error as NSError).code == GIDSignInError.canceled.rawValue { return afbreken() }
            verwijderFout = Self.tekst(error)
            return afbreken()
        }
        // Verse gegevens van de server: hoort dit account bij een deelnemer? Lukt lezen niet, dan niets wissen.
        var leesGelukt = true
        var speler: String?
        do {
            let snap = try await Firestore.firestore().collection("users").document(user.uid).getDocument(source: .server)
            speler = snap.data()?["player"] as? String
        } catch {
            leesGelukt = false
        }
        guard let stappen = VerwijderPlan.volgorde(VerwijderPlan.server(leesGelukt: leesGelukt, speler: speler),
                                                   appleCode: appleCode != nil) else {
            verwijderFout = Self.verwijderMislukt
            return afbreken()
        }
        if stappen.contains(.server), (basis ?? "").isEmpty {
            basis = await leesHulpUrl()
            if (basis ?? "").isEmpty {
                verwijderFout = Self.verwijderMislukt
                return afbreken()
            }
        }
        for stap in stappen {
            switch stap {
            case .server:
                // server eerst: weigert die, dan is er nog niets gewist en blijven de meldingen van dit toestel werken
                guard await verwijderOpServer(hulpUrl: basis, ookVoorspellingen: ookVoorspellingen, user: user) else { return afbreken() }
            case .afmelden:
                // dit toestel afmelden: meldingen, widgets, Live Activity en Siri-momentopname
                await Meldingen.shared.afmelden()
                Buitenkant.shared.afmelden()
            case .intrekken:
                if let appleCode {
                    try? await Auth.auth().revokeToken(withAuthorizationCode: appleCode)
                }
            case .verwijderen:
                do { try await user.delete() } catch {
                    verwijderFout = Self.tekst(error)
                    return afbreken()
                }
            }
        }
        // uitloggen en melden
        GIDSignIn.sharedInstance.signOut()
        for sleutel in VerwijderPlan.opruimSleutels(uid: user.uid) { UserDefaults.standard.removeObject(forKey: sleutel) }
        codeOk = Self.leesCodeOk()
        keuzes = Keuzes()
        serverAi = nil
        spelers = Instellingen.spelers
        email = ""
        fase = .uitgelogd
        melding = "Je account is verwijderd."
        return true
    }

    /// Voorbeeldmodus uitzetten zonder `fase` te veranderen (alleen voor het verwijderen van het echte account).
    private func verlaatProefStil(_ user: User) {
        Proef.zetKnop(false)
        spelers = Instellingen.spelers
        email = user.email ?? ""
    }

    /// Terug naar de voorbeeldmodus na een mislukte of afgebroken poging.
    private func herstelProef() {
        Proef.zetKnop(true)
        spelers = Proef.spelers
        email = "speler1@voorbeeld.nl"
    }

    /// Hoort dit account al bij een deelnemer? Ook tijdens het toestemmingsscherm.
    private static func isGekoppeld(_ f: Fase) -> Bool {
        switch f {
        case .ingelogd, .toestemming: return true
        default: return false
        }
    }

    /// Webadres van poule-hulp (`season/app.hulpUrl`), voor het scherm waar nog geen gegevens geladen zijn.
    func leesHulpUrl() async -> String? {
        if Proef.aan || !Instellingen.heeftFirebase || FirebaseApp.app() == nil { return nil }
        let doc = try? await Firestore.firestore().collection("season").document("app").getDocument()
        return doc?.data()?["hulpUrl"] as? String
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
        let uid = user.uid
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
            let k = Self.leesLokaal(uid)
            self.keuzes = k
            self.fase = k.klaar ? .ingelogd(naam: naam) : .toestemming(naam: naam)
        }
    }

    // MARK: - Keuzes (spelregels, Claude, verborgen)

    /// Verborgen deelnemers vervangen en bewaren; ook een lege lijst gaat naar de database.
    func zetVerborgen(_ v: Set<String>) async {
        var k = keuzes
        k.verborgen = v
        k.verborgenGezet = true
        await bewaarKeuzes(k)
    }

    /// Bewaart de keuzes. Proefmodus: alleen op het toestel. Anders samenvoegen in `users/<uid>`; lukt dat niet
    /// (bijvoorbeeld omdat de databaseregels nog niet zijn bijgewerkt), dan bewaart de app ze op dit toestel en
    /// probeert hij het bij de volgende start opnieuw. Na het eerste scherm gaat `.toestemming` naar `.ingelogd`.
    func bewaarKeuzes(_ k: Keuzes) async {
        keuzes = k
        if Proef.aan {
            UserDefaults.standard.set(k.json, forKey: Self.proefKeuzesSleutel)
        } else if let uid = Auth.auth().currentUser?.uid {
            let gelukt = await Self.schrijfKeuzes(uid: uid, velden: k.velden(serverAi: serverAi))
            if gelukt {
                serverAi = k.ai ?? serverAi
                UserDefaults.standard.removeObject(forKey: Self.keuzesSleutel(uid))
            } else {
                UserDefaults.standard.set(k.json, forKey: Self.keuzesSleutel(uid))
            }
        }
        if case .toestemming(let naam) = fase, k.klaar { fase = .ingelogd(naam: naam) }
    }

    /// Schrijft en geeft `true` als de database het binnen 8 seconden bevestigt. Zonder verbinding wacht Firestore
    /// eindeloos; dan blijft de schrijfactie wel in de wachtrij van het toestel staan.
    private nonisolated static func schrijfKeuzes(uid: String, velden: [String: Any]) async -> Bool {
        nonisolated(unsafe) let v = velden
        return await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            let eenmalig = Eenmalig(c)
            Firestore.firestore().collection("users").document(uid).setData(v, merge: true) { fout in
                eenmalig.klaar(fout == nil)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { eenmalig.klaar(false) }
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
            case .adminRestrictedOperation: return "Nieuwe accounts maken staat nu uit. Vraag de beheerder van de poule om hulp."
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
