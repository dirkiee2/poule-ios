import SwiftUI
import UserNotifications
@preconcurrency import GoogleSignIn

@main
struct PouleApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var sessie = Sessie()

    var body: some Scene {
        WindowGroup {
            StartScherm()
                .environment(sessie)
                .onOpenURL { url in _ = GIDSignIn.sharedInstance.handle(url) }
        }
    }
}

/// Kiest het scherm bij de stand van het inloggen.
struct StartScherm: View {
    @Environment(Sessie.self) private var sessie

    var body: some View {
        inhoud
            .tint(Color.poule)
            .preferredColorScheme(Weergave.shared.schema)
    }

    @ViewBuilder
    private var inhoud: some View {
        switch sessie.fase {
        case .laden:
            ProgressView("Even laden…")
        case .nietIngesteld:
            ContentUnavailableView("Nog niet ingesteld",
                                   systemImage: "gearshape.2",
                                   description: Text("Deze versie van de app is gebouwd zonder de gegevens van de database."))
        case .uitgelogd:
            LoginScherm()
        case .koppelen:
            KoppelScherm()
        case .ingelogd(let naam):
            IngelogdScherm(naam: naam, spelers: sessie.spelers, email: sessie.email)
                .id(naam)
        }
    }
}

/// Na het inloggen: de gegevens van de poule laden (één keer per deelnemer) en de tabbladen tonen.
struct IngelogdScherm: View {
    let naam: String
    @State private var data: PouleData
    @Environment(\.scenePhase) private var fase

    init(naam: String, spelers: [String], email: String) {
        self.naam = naam
        _data = State(initialValue: PouleData(ik: naam, spelers: spelers, email: email, proef: Proef.aan))
    }

    var body: some View {
        AppShell(naam: naam, start: AppTab.bijOpenen())
            .environment(data)
            .onDisappear { data.stop() }
            .task { await Meldingen.shared.ingelogd(naam) }
            .onChange(of: fase, initial: true) { _, f in
                guard f == .active else { return }
                // laatst actief (`gezien/<naam>`), alleen zichtbaar voor de beheerder
                Task {
                    let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    data.markeerGezien(meldingen: s)
                }
            }
    }
}
