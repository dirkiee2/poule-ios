import SwiftUI
import UserNotifications
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore
@preconcurrency import FirebaseMessaging

/// Pushmeldingen voor de app. De webapp en de automatische taken sturen dezelfde meldingen naar elk toestel in
/// `pushapp/<token>` (Firebase Cloud Messaging → Apple). Hier: toestemming vragen, het token van dit toestel
/// opslaan voor de ingelogde deelnemer, en bij tikken op een melding het juiste scherm openen (de link in `url`).
@MainActor
@Observable
final class Meldingen {
    static let shared = Meldingen()

    private(set) var status: UNAuthorizationStatus = .notDetermined
    private(set) var token: String?
    /// Lukt aanmelden bij Apple niet (bijv. ontbrekend recht in deze versie), dan staat de reden hier.
    var registratieFout: String?
    /// Verzoek uit een aangetikte melding; AppShell voert het uit en maakt het weer leeg.
    var verzoek: LinkVerzoek?

    private var speler: String?
    private var bewaard: String?
    private static let tokenSleutel = "pouleFcmToken"
    /// Ingelogde deelnemer, ook bewaard voor als iOS de app op de achtergrond start (Live Activity).
    static let spelerSleutel = "pouleMeldingSpeler"

    var aan: Bool { status == .authorized || status == .provisional || status == .ephemeral }

    func ververs() async {
        status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Na het inloggen: de eerste keer om toestemming vragen, daarna alleen aanmelden bij Apple.
    func ingelogd(_ p: String) async {
        speler = p
        UserDefaults.standard.set(p, forKey: Self.spelerSleutel)
        await ververs()
        if Proef.aan { return }
        if status == .notDetermined && !UserDefaults.standard.bool(forKey: "pouleMeldingGevraagd") {
            UserDefaults.standard.set(true, forKey: "pouleMeldingGevraagd")
            await vraagToestemming()
        } else if aan {
            UIApplication.shared.registerForRemoteNotifications()
        }
        await bewaar()
    }

    func vraagToestemming() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await ververs()
        if aan { UIApplication.shared.registerForRemoteNotifications() }
    }

    func nieuwToken(_ t: String?) {
        token = t
        if t != nil { registratieFout = nil }
        Task {
            await bewaar()
            await LiveActiviteit.shared.bewaar()
        }
    }

    /// Dit toestel opslaan in `pushapp/<token>` (zelfde velden als de databaseregels toestaan).
    func bewaar() async {
        guard !Proef.aan, Instellingen.heeftFirebase, aan, let t = token, let p = speler,
              let uid = Auth.auth().currentUser?.uid else { return }
        let sleutel = "\(t)|\(p)|\(uid)"
        guard bewaard != sleutel else { return }
        let velden: [String: Any] = ["uid": uid, "player": p, "token": t, "platform": "ios",
                                     "ua": "iPhone-app", "updatedAt": FieldValue.serverTimestamp()]
        let db = Firestore.firestore()
        do {
            try await Self.zet(db.collection("pushapp").document(t), velden)
            bewaard = sleutel
            let oud = UserDefaults.standard.string(forKey: Self.tokenSleutel)
            if let oud, oud != t { try? await Self.weg(db.collection("pushapp").document(oud)) }
            UserDefaults.standard.set(t, forKey: Self.tokenSleutel)
        } catch {
            // lukt het nu niet (geen verbinding, regels nog niet gepubliceerd), dan de volgende keer opnieuw
        }
    }

    /// Bij uitloggen: dit toestel afmelden, zodat de vorige deelnemer hier geen meldingen meer krijgt.
    func afmelden() async {
        defer { speler = nil; bewaard = nil }
        UserDefaults.standard.removeObject(forKey: Self.spelerSleutel)
        guard !Proef.aan, Instellingen.heeftFirebase, let t = token else { return }
        try? await Self.weg(Firestore.firestore().collection("pushapp").document(t))
        try? await Self.weg(Firestore.firestore().collection("liveact").document(t))
    }

    // MARK: - Knoppen in de melding

    /// Soorten meldingen met knoppen. De server zet `aps.category` (`scripts/appbericht.mjs` in poule-app).
    nonisolated static let categorieInvullen = "invullen"
    nonisolated static let actieInvullen = "invullen"
    nonisolated static let actieLater = "later"

    nonisolated static func registreerKnoppen() {
        let invullen = UNNotificationAction(identifier: actieInvullen, title: "Invullen",
                                            options: [.foreground], icon: UNNotificationActionIcon(systemImageName: "pencil"))
        let later = UNNotificationAction(identifier: actieLater, title: "Herinner me over 1 uur",
                                         options: [], icon: UNNotificationActionIcon(systemImageName: "clock"))
        let cat = UNNotificationCategory(identifier: categorieInvullen, actions: [invullen, later], intentIdentifiers: [],
                                         options: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat])
    }

    /// "Herinner me over 1 uur": dezelfde melding over een uur nog een keer, op dit toestel.
    nonisolated static func later(_ c: UNNotificationContent) {
        let n = UNMutableNotificationContent()
        n.title = c.title
        n.body = c.body
        n.sound = .default
        n.userInfo = c.userInfo
        n.categoryIdentifier = c.categoryIdentifier
        n.threadIdentifier = c.threadIdentifier
        n.interruptionLevel = .timeSensitive
        let id = "later-" + (c.threadIdentifier.isEmpty ? UUID().uuidString : c.threadIdentifier)
        let verzoek = UNNotificationRequest(identifier: id, content: n,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false))
        UNUserNotificationCenter.current().add(verzoek, withCompletionHandler: nil)
    }

    private static func zet(_ ref: DocumentReference, _ velden: [String: Any]) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.setData(velden) { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }

    private static func weg(_ ref: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            ref.delete { fout in
                if let fout { c.resume(throwing: fout) } else { c.resume() }
            }
        }
    }
}

/// Wat een aangetikte melding, widget of weblink moet openen (`?tab=…&r=9&tb=9&vb=10&pz=half`).
struct LinkVerzoek: Equatable, Sendable {
    let id = UUID()
    let tab: AppTab
    /// Specifieke ronde om direct te openen (`r=9`).
    let ronde: Int?
    /// Terugblik (`tb`) of voorbeschouwing (`vb`) van deze ronde openen.
    let terugblik: Int?
    let voorbeschouwing: Int?
    /// Seizoensprijzen (`pz=half` of `pz=eind`).
    let prijzen: String?

    private static let bekendeSleutels: Set<String> = ["tab", "r", "tb", "vb", "pz"]

    init(link: String) {
        let delen = URLComponents(string: link.replacingOccurrences(of: "./", with: "https://poule.app/"))?.queryItems ?? []
        self.init(queryItems: delen, standaardTab: nil)
    }

    private init(queryItems delen: [URLQueryItem], standaardTab: String?) {
        func waarde(_ naam: String) -> String? { delen.first { $0.name == naam }?.value }
        let r = waarde("r").flatMap(Int.init)
        ronde = r
        let tabTekst = waarde("tab") ?? standaardTab
        if let tabTekst {
            tab = tabTekst == "invullen" ? .ronde : (AppTab(rawValue: tabTekst) ?? .thuis)
        } else if r != nil {
            tab = .ronde
        } else {
            tab = .thuis
        }
        terugblik = waarde("tb").flatMap(Int.init)
        voorbeschouwing = waarde("vb").flatMap(Int.init)
        prijzen = waarde("pz").flatMap { $0 == "half" || $0 == "eind" ? $0 : nil }
    }

    /// Link uit een melding, bijv. `./?tab=thuis&tb=9`. De herinneringen wijzen alleen naar het tabblad Ronde; het
    /// rondenummer staat dan in de groep van de melding (`ronde-10`, zie `appSoort` in scripts/appbericht.mjs).
    static func vanMelding(link: String, thread: String) -> LinkVerzoek {
        let v = LinkVerzoek(link: link)
        guard v.tab == .ronde, v.ronde == nil, thread.hasPrefix("ronde-"), let r = Int(thread.dropFirst(6)) else { return v }
        return LinkVerzoek(link: "./?tab=ronde&r=\(r)")
    }

    /// Herkent `poule://…` (widgets, Live Activity) en webadressen met poule-parameters (`tab`, `r`, `tb`, `vb`, `pz`).
    static func vanURL(_ url: URL) -> LinkVerzoek? {
        guard let schema = url.scheme?.lowercased() else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if schema == "poule" {
            let host = url.host()?.lowercased()
            let standaard = (host?.isEmpty == false) ? host : nil
            return LinkVerzoek(queryItems: items, standaardTab: standaard)
        }
        if schema == "https" || schema == "http" {
            let heeftBekend = items.contains { Self.bekendeSleutels.contains($0.name) }
            guard heeftBekend else { return nil }
            return LinkVerzoek(queryItems: items, standaardTab: nil)
        }
        return nil
    }
}

/// Ontvangt het token van Apple/Firebase en de aangetikte meldingen.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // crashmelder: was de app de vorige keer vastgelopen? (en crashrapporten van Apple opvangen)
        MainActor.assumeIsolated { Foutmelder.shared.start() }
        UNUserNotificationCenter.current().delegate = self
        Meldingen.registreerKnoppen()
        if Instellingen.heeftFirebase && !Proef.aan {
            if FirebaseApp.app() == nil { FirebaseApp.configure() }
            Messaging.messaging().delegate = self
        }
        // Live Activity: sleutels opvangen, ook als iOS de app hiervoor op de achtergrond start
        MainActor.assumeIsolated { LiveActiviteit.shared.begin() }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        if FirebaseApp.app() != nil { Messaging.messaging().apnsToken = deviceToken }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Meldingen.shared.registratieFout = error.localizedDescription
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        Task { @MainActor in Meldingen.shared.nieuwToken(fcmToken) }
    }

    // Let op: bewust de varianten met completionHandler en niet `async`. Bij `nonisolated … async` roept Swift de
    // afronding van iOS op een achtergronddraad aan; UIKit maakt dan een momentopname van het scherm en stopt de app
    // (crash bij het aantikken van een melding, december 2026). Hier roepen we hem direct aan, op de draad van iOS.

    /// Ook een melding laten zien als de app open is (zoals de webapp).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let inhoud = response.notification.request.content
        switch response.actionIdentifier {
        case Meldingen.actieLater:
            Meldingen.later(inhoud)
        case Meldingen.actieInvullen:
            let v = LinkVerzoek.vanMelding(link: "./?tab=ronde", thread: inhoud.threadIdentifier)
            Task { @MainActor in Meldingen.shared.verzoek = v }
        case UNNotificationDismissActionIdentifier:
            break
        default:
            let v = LinkVerzoek.vanMelding(link: inhoud.userInfo["url"] as? String ?? "", thread: inhoud.threadIdentifier)
            Task { @MainActor in Meldingen.shared.verzoek = v }
        }
        completionHandler()
    }
}
