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
                .onOpenURL { url in
                    if let v = LinkVerzoek.vanURL(url) {
                        Meldingen.shared.verzoek = v
                    } else {
                        _ = GIDSignIn.sharedInstance.handle(url)
                    }
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activiteit in
                    if let url = activiteit.webpageURL, let v = LinkVerzoek.vanURL(url) {
                        Meldingen.shared.verzoek = v
                    }
                }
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
        case .laadfout:
            LaadfoutScherm()
        case .koppelen:
            KoppelScherm()
        case .toestemming(let naam):
            ToestemmingScherm(naam: naam)
        case .ingelogd(let naam):
            IngelogdScherm(naam: naam, spelers: sessie.spelers, email: sessie.email)
                .id(naam)
        }
    }
}

/// Wel ingelogd, maar de gegevens ophalen lukte niet: opnieuw proberen, of uitloggen.
private struct LaadfoutScherm: View {
    @Environment(Sessie.self) private var sessie
    @State private var bezig = false

    var body: some View {
        ContentUnavailableView {
            Label("Ophalen lukte niet", systemImage: "wifi.exclamationmark")
        } description: {
            Text(sessie.fout ?? "")
        } actions: {
            Button {
                bezig = true
                Task {
                    await sessie.probeerOpnieuw()
                    bezig = false
                }
            } label: {
                Text("Probeer opnieuw").font(.headline).padding(.horizontal, 12)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(bezig)
            .accessibilityIdentifier("probeerOpnieuw")
            Button("Uitloggen", role: .destructive) { sessie.uitloggen() }
                .padding(.top, 8)
        }
        .pouleAchtergrond()
    }
}

/// Na het inloggen: de gegevens van de poule laden (één keer per deelnemer) en de tabbladen tonen.
struct IngelogdScherm: View {
    let naam: String
    @State private var data: PouleData
    @Environment(Sessie.self) private var sessie
    @Environment(\.scenePhase) private var fase
    /// De vorige keer liep de app vast: één keer "Sorry" laten zien.
    @State private var sorry = Foutmelder.shared.vorigeKeerVastgelopen

    init(naam: String, spelers: [String], email: String) {
        self.naam = naam
        _data = State(initialValue: PouleData(ik: naam, spelers: spelers, email: email, proef: Proef.aan))
    }

    var body: some View {
        Group {
            if data.proef && !(UserDefaults.standard.string(forKey: "pouleWidgets") ?? "").isEmpty {
                WidgetVoorbeeld()
            } else {
                AppShell(naam: naam, start: AppTab.bijOpenen())
            }
        }
            .environment(data)
            .onDisappear {
                data.stop()
                Buitenkant.shared.stop()
            }
            .task { await Meldingen.shared.ingelogd(naam) }
            // verborgen deelnemers: één lijst voor de sessie (`users/<uid>`) en de gegevens van de poule
            .onChange(of: sessie.keuzes.verborgen, initial: true) { _, v in
                if data.verborgen != v { data.verborgen = v }
            }
            .task { data.bewaarVerborgen = { [sessie] v in await sessie.zetVerborgen(v) } }
            // crashmeldingen versturen zodra het adres van poule-hulp bekend is
            .task(id: data.hulpUrl) { await Foutmelder.shared.verstuur(hulpUrl: data.hulpUrl) }
            .alert("Sorry, de app liep vast", isPresented: $sorry) {
                Button("Oké") { Foutmelder.shared.gezien() }
            } message: {
                Text("De vorige keer ging er iets mis en sloot de app zich. Dit is automatisch gemeld aan de beheerder, samen met wat je aan het doen was, zodat het opgelost kan worden. Je hoeft zelf niets te doen.")
            }
            .onChange(of: fase, initial: true) { _, f in
                // crashmelder: alleen een crash op de voorgrond laat de vlag staan
                if f == .active { Foutmelder.shared.voorgrond(true) } else if f == .background { Foutmelder.shared.voorgrond(false) }
                if f == .active { Task { await Foutmelder.shared.verstuur(hulpUrl: data.hulpUrl) } }
                // widgets en Live Activity bijhouden zolang de app open is; bij weggaan nog één keer bijwerken
                if f == .active { Buitenkant.shared.volg(data) } else { Buitenkant.shared.controleer(data); Buitenkant.shared.stop() }
                guard f == .active else { return }
                // laatst actief (`gezien/<naam>`), alleen zichtbaar voor de beheerder
                Task {
                    let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    data.markeerGezien(meldingen: s)
                }
            }
    }
}
