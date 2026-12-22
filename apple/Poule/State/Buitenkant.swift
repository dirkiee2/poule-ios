import ActivityKit
import Foundation
import WidgetKit
@preconcurrency import FirebaseCore
@preconcurrency import FirebaseAuth
@preconcurrency import FirebaseFirestore

// Alles wat de app buiten zichzelf laat zien: de widgets (thuisscherm en vergrendelscherm) en de Live Activity
// van een ronde (vergrendelscherm en Dynamic Island). De app rekent alles uit met dezelfde gegevens als de
// schermen (`PouleData`) en zet het klaar; de widgets en de Live Activity rekenen zelf niets.

extension PouleData {
    /// Een wedstrijd zoals de widgets en de Live Activity hem tonen (stand, helft, jouw voorspelling en punten).
    func liveWedstrijd(_ r: Int, _ m: Wedstrijd) -> LiveWedstrijd {
        func netjes(_ s: String?) -> String? { parseScore(s).map { "\($0.0)-\($0.1)" } }
        var s: String?
        var st = 1, stage = 0
        var dd: Double = 0
        if let u = netjes(m.result) {
            s = u; st = 4
        } else if let l = live(r, m) {
            s = netjes(l.score)
            st = l.status == "klaar" ? 3 : 2
            if !handmatigLive, let f = liveFs[m.id] {
                stage = (f["stage"] as? NSNumber)?.intValue ?? 0
                dd = (f["dd"] as? NSNumber)?.doubleValue ?? 0
            }
        }
        let v = netjes(voorspelling(r, ik)?.scores[m.id])
        let p = v == nil ? nil : punten(r, m, ik)?.pts
        return LiveWedstrijd(id: m.id, h: m.home, a: m.away, s: s, st: st, stage: stage, dd: dd,
                             ko: Tijd.aftrap(m) / 1000, v: v, p: p, wvdd: m.isWvdD)
    }

    /// Wat "Volgende ronde" laat zien: nu (het eerste), en na elk van de komende aftrappen (hooguit 12, ruim een
    /// ronde vooruit). Zo klopt de widget ook als de app dicht blijft.
    private func rondeMomenten() -> [RondeMoment] {
        let nu = Tijd.nuMs(tik)
        var open: [(r: Int, k: Double)] = []
        for r in rondeNummers {
            for m in wedstrijden(r) where !Tijd.opSlot(m, nu: tik) && !Tijd.uitgesteld(m) {
                open.append((r, Tijd.aftrap(m)))
            }
        }
        open.sort { a, b in a.k == b.k ? a.r < b.r : a.k < b.k }
        let tijden: [Double] = [nu] + Set(open.map(\.k)).sorted().prefix(12)
        return tijden.map { t in
            let vanaf = t / 1000
            guard let eerste = open.first(where: { $0.k > t }) else {
                return RondeMoment(vanaf: vanaf, ronde: nil, slot: nil, klaar: 0, ikIngevuld: 0, ikTotaal: 0, ikKlaar: false)
            }
            let ks = klaarStatus(eerste.r, nu: Date(timeIntervalSince1970: vanaf))
            let mijn = ks.first { $0.p == ik }
            return RondeMoment(vanaf: vanaf, ronde: eerste.r, slot: eerste.k / 1000,
                               klaar: ks.filter(\.klaar).count, ikIngevuld: mijn?.n ?? 0, ikTotaal: mijn?.totaal ?? 0,
                               ikKlaar: mijn?.klaar ?? false)
        }
    }

    /// Momentopname voor de widgets.
    func widgetMoment() -> WidgetMoment {
        let accent = Weergave.accenten.first { $0.id == Weergave.shared.accent } ?? Weergave.accenten[0]

        // volgende ronde: alleen als er nog iets open is
        let momenten = rondeMomenten()
        let nu = momenten[0]

        // jouw stand (zoals Thuis): met live standen zolang een ronde bezig is
        let laatste = laatsteAfgeslotenRonde()
        let live = !rondesBezig().isEmpty
        var plek: Int?, pts: Int?, achter: Int?, koploper: String?
        if laatste > 0 || live {
            let rijen = live ? stand(tot: 99, extras: true, live: true) : stand(tot: laatste, extras: true)
            if let x = rijen.first(where: { $0.p == ik }), let top = rijen.first {
                plek = x.rank
                pts = x.pts
                achter = top.pts - x.pts
                if top.p != ik { koploper = naam(top.p) }
            }
        }

        // live-widget: een wedstrijd die nu bezig is (Wedstrijd van de Dag eerst), anders de WvdD van de ronde
        var w: LiveWedstrijd?, wr: Int?
        let nuLive = liveWedstrijden()
        if let x = nuLive.first(where: { $0.m.isWvdD }) ?? nuLive.first {
            w = liveWedstrijd(x.r, x.m); wr = x.r
        } else {
            let sr = startRonde()
            if let m = wedstrijden(sr).first(where: \.isWvdD) {
                w = liveWedstrijd(sr, m); wr = sr
            }
        }

        return WidgetMoment(
            bijgewerkt: Date.now.timeIntervalSince1970, speler: naam(ik),
            accentLicht: accent.licht, accentDonker: accent.donker,
            ronde: nu.ronde, slot: nu.slot,
            klaar: nu.klaar, deelnemers: spelers.count,
            ikIngevuld: nu.ikIngevuld, ikTotaal: nu.ikTotaal, ikKlaar: nu.ikKlaar,
            plek: plek, punten: pts, achter: achter, standLive: live, koploper: koploper,
            wedstrijd: w, wedstrijdRonde: wr, later: Array(momenten.dropFirst()))
    }

    /// Ronde die vandaag gespeeld wordt: vanaf een uur voor de eerste aftrap van vandaag tot alle wedstrijden
    /// van vandaag klaar zijn (uitslag of eindsignaal + een kwartier).
    func speeldag() -> Int? {
        let nu = Tijd.nuMs(tik), vandaag = Tijd.dag(nu)
        for r in rondeNummers {
            let ms = wedstrijden(r).filter { Tijd.dag(Tijd.aftrap($0)) == vandaag && !Tijd.geenNieuweDatum($0) }
            guard let eerste = ms.map(Tijd.aftrap).min(), nu >= eerste - 3_600_000 else { continue }
            let nogBezig = ms.contains { m in
                if parseScore(m.result) != nil { return false }
                if let l = live(r, m), l.status == "klaar" {
                    let at = (liveFs[m.id]?["at"] as? NSNumber)?.doubleValue ?? nu
                    return nu - at < 15 * 60_000
                }
                return nu - Tijd.aftrap(m) < 4 * 3_600_000
            }
            if nogBezig { return r }
        }
        return nil
    }

    /// Inhoud van de Live Activity voor ronde r: wedstrijden van vandaag, jouw punten en plek in de ronde.
    func rondeLiveStaat(_ r: Int) -> RondeLiveAttributes.ContentState {
        let vandaag = Tijd.dag(Tijd.nuMs(tik))
        let ws = wedstrijden(r)
            .filter { Tijd.dag(Tijd.aftrap($0)) == vandaag || live(r, $0) != nil }
            .map { liveWedstrijd(r, $0) }
        // eerst wat bezig is, dan wat nog komt, dan wat al klaar is
        func volgorde(_ w: LiveWedstrijd) -> Int { w.st == 2 ? 0 : w.st == 1 ? 1 : 2 }
        let gesorteerd = ws.enumerated().sorted { a, b in
            let x = volgorde(a.element), y = volgorde(b.element)
            return x != y ? x < y : a.offset < b.offset
        }.map(\.element)
        let punten = spelers.map { rondePunten(r, $0, live: true) }
        let mijn = rondePunten(r, ik, live: true)
        return RondeLiveAttributes.ContentState(
            w: gesorteerd, pt: mijn, pl: 1 + punten.filter { $0 > mijn }.count, n: spelers.count, top: punten.max() ?? 0)
    }
}

/// Houdt de widgets en de Live Activity bij terwijl de app open is.
@MainActor
final class Buitenkant {
    static let shared = Buitenkant()

    private var laatsteVersie = -1
    private var laatsteMoment: WidgetMoment?
    private var lus: Task<Void, Never>?

    /// Mag de app een Live Activity starten? (Instellingen → Meldingen, standaard aan)
    static var liveAan: Bool {
        get { UserDefaults.standard.object(forKey: "pouleLiveActivity") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "pouleLiveActivity") }
    }

    /// Start de controle (elke 15 seconden, alleen als er iets veranderd is) zolang de app open is.
    func volg(_ data: PouleData) {
        lus?.cancel()
        laatsteVersie = -1
        lus = Task { [weak self] in
            while !Task.isCancelled {
                self?.controleer(data)
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    func stop() {
        lus?.cancel()
        lus = nil
    }

    func controleer(_ data: PouleData) {
        // pas iets doen als de gegevens geladen zijn
        guard !data.rondeNummers.isEmpty else { return }
        // ook de tijd telt mee (aftellen, klok): minstens elke minuut opnieuw
        let v = data.versie &+ Int(Date.now.timeIntervalSince1970 / 60)
        guard v != laatsteVersie else { return }
        laatsteVersie = v
        bewaarMoment(data.widgetMoment())
        bewaarToegang()
        LiveActiviteit.shared.bijwerken(data)
    }

    private func bewaarMoment(_ m: WidgetMoment) {
        var vergelijk = m
        vergelijk.bijgewerkt = laatsteMoment?.bijgewerkt ?? 0
        // niets veranderd: hooguit elke 10 minuten opnieuw, zodat de widget weet dat de stand nog klopt
        guard vergelijk != laatsteMoment || m.bijgewerkt - vergelijk.bijgewerkt > 600 else { return }
        laatsteMoment = m
        GedeeldeOpslag.bewaar(m, GedeeldeOpslag.momentSleutel)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Zodat een widget zelf de live stand kan ophalen (alleen lezen, met het account van de deelnemer).
    private func bewaarToegang() {
        guard !Proef.aan, let o = FirebaseApp.app()?.options, let pid = o.projectID,
              let ververs = Auth.auth().currentUser?.refreshToken else { return }
        let t = WidgetToegang(project: pid, sleutel: o.apiKey ?? "", bundel: Bundle.main.bundleIdentifier ?? "", ververs: ververs)
        if let oud = GedeeldeOpslag.lees(WidgetToegang.self, GedeeldeOpslag.toegangSleutel),
           oud.ververs == t.ververs, oud.project == t.project { return }
        GedeeldeOpslag.bewaar(t, GedeeldeOpslag.toegangSleutel)
    }

    /// Bij uitloggen: niets meer van de vorige deelnemer in de widgets.
    func afmelden() {
        stop()
        laatsteMoment = nil
        GedeeldeOpslag.weg(GedeeldeOpslag.momentSleutel)
        GedeeldeOpslag.weg(GedeeldeOpslag.toegangSleutel)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await LiveActiviteit.shared.stopAlles() }
    }
}

/// De Live Activity van de ronde. Start op een speeldag als de app open is (of door de server, "push-to-start"),
/// wordt bijgewerkt door de app zelf en, als de app dicht is, door poule-hulp bij Cloudflare via Firebase.
/// De sleutels voor die pushberichten staan in `liveact/<FCM-token>` (zie de databaseregels in poule-app).
@MainActor
final class LiveActiviteit {
    static let shared = LiveActiviteit()

    private var gevolgd = Set<String>()
    private var startGevolgd = false
    private var laatsteStaat: [String: RondeLiveAttributes.ContentState] = [:]
    /// sleutels die nog in de database moeten
    private var startSleutel: String?
    private var activiteitSleutel: (r: Int, token: String)?

    /// Bij het opstarten van de app (ook als iOS de app op de achtergrond start voor een nieuwe sleutel).
    func begin() {
        for a in Activity<RondeLiveAttributes>.activities { volg(a) }
        Task {
            for await a in Activity<RondeLiveAttributes>.activityUpdates { volg(a) }
        }
        guard !startGevolgd else { return }
        startGevolgd = true
        Task {
            for await d in Activity<RondeLiveAttributes>.pushToStartTokenUpdates {
                startSleutel = d.map { String(format: "%02x", $0) }.joined()
                await bewaar()
            }
        }
    }

    private func volg(_ a: Activity<RondeLiveAttributes>) {
        guard !gevolgd.contains(a.id) else { return }
        gevolgd.insert(a.id)
        let r = a.attributes.ronde
        Task {
            for await d in a.pushTokenUpdates {
                activiteitSleutel = (r, d.map { String(format: "%02x", $0) }.joined())
                await bewaar()
            }
        }
    }

    /// Starten, bijwerken of beëindigen aan de hand van de gegevens van nu.
    func bijwerken(_ data: PouleData) {
        let lopend = Activity<RondeLiveAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        let r = data.speeldag()
        for a in lopend where a.attributes.ronde != r || a.attributes.speler != data.naam(data.ik) {
            // andere ronde of andere deelnemer: afsluiten met de laatste stand
            let staat = data.rondeLiveStaat(a.attributes.ronde), id = a.id
            Task { await Self.sluit(id, staat) }
        }
        guard let r else { return }
        let staat = data.rondeLiveStaat(r)
        if let a = lopend.first(where: { $0.attributes.ronde == r && $0.attributes.speler == data.naam(data.ik) }) {
            guard laatsteStaat[a.id] != staat else { return }
            laatsteStaat[a.id] = staat
            let id = a.id
            Task { await Self.werkBij(id, staat) }
        } else if Buitenkant.liveAan, !data.proef, ActivityAuthorizationInfo().areActivitiesEnabled,
                  UserDefaults.standard.string(forKey: "pouleLiveGestart") != "\(r)|\(Tijd.dag(Tijd.nuMs()))" {
            // één keer per speeldag; wie hem wegveegt, krijgt hem die dag niet opnieuw
            UserDefaults.standard.set("\(r)|\(Tijd.dag(Tijd.nuMs()))", forKey: "pouleLiveGestart")
            let attr = RondeLiveAttributes(ronde: r, speler: data.naam(data.ik))
            if let a = try? Activity.request(attributes: attr, content: ActivityContent(state: staat, staleDate: .now.addingTimeInterval(20 * 60)),
                                             pushType: .token) {
                laatsteStaat[a.id] = staat
                volg(a)
            }
        }
    }

    /// De activiteit zelf mag niet van thread wisselen (Swift 6): alleen het id doorgeven en hem daar opnieuw opzoeken.
    nonisolated private static func werkBij(_ id: String, _ staat: RondeLiveAttributes.ContentState) async {
        guard let a = Activity<RondeLiveAttributes>.activities.first(where: { $0.id == id }) else { return }
        await a.update(ActivityContent(state: staat, staleDate: .now.addingTimeInterval(20 * 60)))
    }

    nonisolated private static func sluit(_ id: String, _ staat: RondeLiveAttributes.ContentState) async {
        guard let a = Activity<RondeLiveAttributes>.activities.first(where: { $0.id == id }) else { return }
        await a.end(ActivityContent(state: staat, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(3600)))
    }

    nonisolated func stopAlles() async {
        for a in Activity<RondeLiveAttributes>.activities {
            await a.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Sleutels opslaan in `liveact/<FCM-token>`, zodat poule-hulp de Live Activity kan starten en bijwerken.
    func bewaar() async {
        guard !Proef.aan, Instellingen.heeftFirebase, let fcm = Meldingen.shared.token,
              let p = UserDefaults.standard.string(forKey: Meldingen.spelerSleutel),
              let uid = Auth.auth().currentUser?.uid else { return }
        var velden: [String: Any] = ["uid": uid, "player": p, "fcm": fcm, "updatedAt": FieldValue.serverTimestamp()]
        if let s = startSleutel { velden["start"] = s }
        if let a = activiteitSleutel { velden["act"] = a.token; velden["r"] = a.r }
        try? await Firestore.firestore().collection("liveact").document(fcm).setData(velden, merge: true)
    }
}
