import SwiftUI
@preconcurrency import GoogleSignIn

@main
struct PouleApp: App {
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
            AppShell(naam: naam, start: AppTab.vanStart(UserDefaults.standard.string(forKey: "pouleTab")))
        }
    }
}
