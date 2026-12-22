import SwiftUI

/// Tabblad Thuis (`vThuis` in de webapp). Dezelfde kaarten; alleen de volgorde gaat mee met het moment:
/// vooraf (invullen), live, een half gespeelde ronde (bezig) of na afloop.
/// Inhoudslaag: effen kaarten. Knoppen in de kaarten zijn gewone (niet-glazen) knoppen.
struct ThuisScherm: View {
    @Environment(PouleData.self) private var data
    let naam: String
    @State private var leesTekst: TekstKeuze?
    @Namespace private var tekstZoom

    struct TekstKeuze: Identifiable, Hashable {
        let id: String
        let r: Int
        let soort: String   // "Terugblik" of "Voorbeschouwing"
    }

    enum Blok: Hashable { case live, volgende, stand, verloop, vorige, jouwronde, terugblik, voorbeschouwing, inhaal, nieuws, prijzen, seizoen }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !data.geladen {
                    LaadSkelet(kaarten: 3)
                } else {
                    // Probeer de app: bovenaan Thuis zeggen dat dit voorbeeldgegevens zijn (niet in de navigatiebalk: daar verdwijnt de groet)
                    if Proef.viaKnop { ProefBalk() }
                    ForEach(volgorde(), id: \.self) { k in
                        kaart(k)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .pouleAchtergrond()
        // grote systeemtitel met een groet; eronder de naam van de poule en het seizoen
        .navigationTitle("\(Tijd.groet(data.tik)), \(data.naam(naam))")
        .navigationSubtitle("Tweede Divisie Poule" + (data.seizoenJaren.map { " · \($0)" } ?? ""))
        .task(id: data.rondeNummers) { volgTeksten() }
        .sheet(item: $leesTekst) { keuze in
            TekstScherm(keuze: keuze)
                .navigationTransition(.zoom(sourceID: keuze.id, in: tekstZoom))
        }
    }

    // MARK: - Volgorde

    private var terugblikRonde: Int? {
        let rs = data.rondeNummers.filter(data.rondeHeeftUitslag).suffix(2).reversed()
        return rs.first { data.tekst(PouleData.terugblikId($0)) != nil }
    }

    private var voorbeschouwingRonde: Int? {
        let r = data.openRonde()
        guard data.tekst(PouleData.voorbeschouwingId(r)) != nil,
              data.wedstrijden(r).contains(where: { !Tijd.opSlot($0, nu: data.tik) }) else { return nil }
        return r
    }

    private func volgTeksten() {
        for r in data.rondeNummers.filter(data.rondeHeeftUitslag).suffix(2) { data.volgSeizoen(PouleData.terugblikId(r)) }
        data.volgSeizoen(PouleData.voorbeschouwingId(data.openRonde()))
        if data.laatsteAfgeslotenRonde() > 0 { data.volgSeizoen(PouleData.jouwrondeId(data.laatsteAfgeslotenRonde())) }
        data.volgSeizoen(PouleData.nieuwsId)
        data.volgSeizoen(PouleData.prijzenId("half"))
        data.volgSeizoen(PouleData.prijzenId("eind"))
    }

    /// Zelfde volgorde als `vThuis`: eerst het belangrijkste blok voor dit moment, dan de rest.
    private func volgorde() -> [Blok] {
        let r = data.openRonde()
        let nu = Tijd.nuMs(data.tik)
        let tweeDagen: Double = 48 * 3_600_000
        let binnenkort = data.wedstrijden(r).contains { !Tijd.opSlot($0, nu: data.tik) && Tijd.aftrap($0) - nu <= tweeDagen }
        let bezig = data.rondesBezig()
        let live = !data.liveWedstrijden().isEmpty
        var lijst: [Blok]
        if live {
            lijst = [.live, .stand, .verloop, .inhaal, .volgende, .voorbeschouwing, .terugblik, .prijzen, .nieuws, .vorige]
        } else if !bezig.isEmpty {
            lijst = bezig.contains(r) ? [.volgende, .stand, .verloop] : [.stand, .verloop, .volgende]
            lijst += [.inhaal, .voorbeschouwing, .terugblik, .prijzen, .nieuws, .vorige]
        } else if data.laatsteAfgeslotenRonde() > 0 && !binnenkort {
            lijst = [.vorige, .terugblik, .stand, .inhaal, .volgende, .voorbeschouwing, .prijzen, .nieuws]
        } else {
            lijst = [.volgende, .inhaal, .voorbeschouwing, .terugblik, .prijzen, .stand, .nieuws, .vorige]
        }
        // "Jouw seizoen" direct onder het belangrijkste blok (`homeWrapped`)
        lijst.insert(.seizoen, at: 1)
        // "Jouw ronde" (Claude) direct na de vorige ronde
        if let i = lijst.firstIndex(of: .vorige) { lijst.insert(.jouwronde, at: i + 1) }
        // `-pouleThuisBoven jouwronde`: bovenaan (schermafbeeldingen)
        if UserDefaults.standard.string(forKey: "pouleThuisBoven") == "jouwronde" {
            lijst.removeAll { $0 == .jouwronde }; lijst.insert(.jouwronde, at: 0)
        }
        return lijst
    }

    @ViewBuilder
    private func kaart(_ k: Blok) -> some View {
        switch k {
        case .live: ThuisLive()
        case .volgende: ThuisVolgende()
        case .stand: ThuisStand()
        case .nieuws: NieuwsKaart()
        case .prijzen:
            if let pz = data.prijzenVoorThuis() { PrijzenKaart(prijzen: pz) }
        case .seizoen:
            if let a = data.seizoenVoorThuis() { SeizoenKaart(soort: a.soort, tot: a.tot) }
        case .verloop:
            if let r = data.rondesBezig().last { VerloopKaart(ronde: r) }
        case .vorige: ThuisVorige()
        case .jouwronde:
            if data.laatsteAfgeslotenRonde() > 0 { JouwRondeKaart(ronde: data.laatsteAfgeslotenRonde()) }
        case .inhaal: ThuisInhaal()
        case .terugblik:
            if let r = terugblikRonde, let t = data.tekst(PouleData.terugblikId(r)) {
                let id = PouleData.terugblikId(r)
                TekstKaart(soort: "Terugblik", r: r, tekst: t) {
                    leesTekst = TekstKeuze(id: id, r: r, soort: "Terugblik")
                }
                .matchedTransitionSource(id: id, in: tekstZoom)
            }
        case .voorbeschouwing:
            if let r = voorbeschouwingRonde, let t = data.tekst(PouleData.voorbeschouwingId(r)) {
                let id = PouleData.voorbeschouwingId(r)
                TekstKaart(soort: "Voorbeschouwing", r: r, tekst: t) {
                    leesTekst = TekstKeuze(id: id, r: r, soort: "Voorbeschouwing")
                }
                .matchedTransitionSource(id: id, in: tekstZoom)
            }
        }
    }
}

/// Klein grijs kopje boven een kaart ("Volgende ronde · ronde 9").
struct Bovenkop: View {
    let tekst: String

    var body: some View {
        Text(tekst)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

// MARK: - Live

private struct ThuisLive: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav

    var body: some View {
        let rijen = data.liveWedstrijden()
        if !rijen.isEmpty {
            Kaart {
                HStack(spacing: 8) {
                    LiveLabel()
                    Text("Nu bezig").font(.headline)
                }
                .padding(.bottom, 4)
                ForEach(rijen, id: \.m.id) { x in
                    Button { nav.openRonde(x.r) } label: { regel(x.r, x.m) }
                        .buttonStyle(RijKnopStijl())
                    if x.m.id != rijen.last?.m.id { Divider() }
                }
                Text("Jouw punten zijn voorlopig, op basis van de live stand.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
    }

    private func regel(_ r: Int, _ m: Wedstrijd) -> some View {
        let l = data.live(r, m)
        let stand = parseScore(l?.score)
        let status: String = statusTekst(l)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                ClubKnop(club: m.home)
                ClubKnop(club: m.away)
            }
            .font(.subheadline.weight(.medium))
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(stand.map { "\($0.0)–\($0.1)" } ?? "–")
                    .font(.cijfer(.headline))
                    .contentTransition(.numericText())
                Text(status)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.red)
            }
            PuntenBol(uitkomst: l == nil ? nil : data.punten(r, m, data.ik), live: true)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
    }
}

extension ThuisLive {
    fileprivate func statusTekst(_ l: LiveStand?) -> String {
        guard let l else { return "stand volgt" }
        if !l.minuut.isEmpty { return l.minuut }
        if l.status == "rust" { return "rust" }
        if l.status == "klaar" { return "afgelopen" }
        return ""
    }
}

// MARK: - Volgende ronde

private struct ThuisVolgende: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav

    var body: some View {
        let r = data.openRonde()
        let ms = data.wedstrijden(r)
        let open = ms.filter { !Tijd.opSlot($0, nu: data.tik) }
        if let eerste = open.min(by: { Tijd.aftrap($0) < Tijd.aftrap($1) }) {
            let st = data.klaarStatus(r)
            let mijn = st.first { $0.p == data.ik }
            let nietKlaar = st.filter { !$0.klaar }
            let deels = ms.contains { Tijd.opSlot($0, nu: data.tik) }
            Kaart {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Bovenkop(tekst: kopTekst(r: r, open: open.count, deels: deels))
                        Text(Tijd.totTekst(Tijd.aftrap(eerste), nu: data.tik))
                            .font(.cijfer(.title))
                            .padding(.top, 2)
                        Text(wanneerTekst(eerste, deels: deels))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if let mijn, mijn.totaal > 0 {
                        // eigen voortgang als ronde meter (zoals in de apps van Apple)
                        Gauge(value: Double(mijn.n), in: 0...Double(mijn.totaal)) {
                            Text("Ingevuld")
                        } currentValueLabel: {
                            if mijn.klaar {
                                Image(systemName: "checkmark").font(.body.weight(.bold))
                            } else {
                                Text("\(mijn.n)/\(mijn.totaal)").font(.caption.weight(.semibold).monospacedDigit())
                            }
                        }
                        .gaugeStyle(.accessoryCircularCapacity)
                        .tint(mijn.klaar ? Color.green : Color.orange)
                        .animation(.snappy, value: mijn.n)
                        .accessibilityLabel("\(mijn.n) van \(mijn.totaal) ingevuld")
                    }
                }
                if let mijn {
                    statusRegel(mijn, open: open, deels: deels, r: r)
                        .padding(.top, 4)
                    Group {
                        if mijn.klaar {
                            Button("Bekijk je voorspellingen") { nav.openRonde(r) }
                                .buttonStyle(.bordered)
                        } else {
                            Button("Invullen", systemImage: "square.and.pencil") { nav.openRonde(r) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                    .buttonBorderShape(.capsule)
                    .padding(.top, 6)
                }
                if let wv = open.first(where: \.isWvdD) {
                    Divider().padding(.vertical, 6)
                    WvddTag()
                    HStack(spacing: 8) {
                        ClubKnop(club: wv.home)
                        Text("–")
                        ClubKnop(club: wv.away, logoRechts: true)
                    }
                    .font(.subheadline.weight(.semibold))
                    Text("\(Tijd.datumKort(wv.date)) · \(wv.time.isEmpty ? Tijd.standaardAftrap : wv.time)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider().padding(.vertical, 6)
                HStack(spacing: 8) {
                    HStack(spacing: 3) {
                        ForEach(st, id: \.p) { x in
                            Circle()
                                .fill(x.klaar ? Color.green : Color.vlak)
                                .frame(width: 8, height: 8)
                        }
                    }
                    .accessibilityHidden(true)
                    Text(klaarTekst(st, nietKlaar))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func kopTekst(r: Int, open: Int, deels: Bool) -> String {
        guard deels else { return "Volgende ronde · ronde \(r)" }
        let woord: String = open == 1 ? "wedstrijd" : "wedstrijden"
        return "Ronde \(r) · bezig · nog \(open) \(woord)"
    }

    private func wanneerTekst(_ m: Wedstrijd, deels: Bool) -> String {
        let volgende: String = deels ? "volgende " : ""
        let tijd: String = m.time.isEmpty ? Tijd.standaardAftrap : m.time
        return "tot de \(volgende)aftrap · \(Tijd.datumLang(m.date)) om \(tijd)"
    }

    @ViewBuilder
    private func statusRegel(_ mijn: PouleData.KlaarStatus, open: [Wedstrijd], deels: Bool, r: Int) -> some View {
        if mijn.klaar {
            Label("Je hebt alles ingevuld", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.green)
        } else {
            Text(todoTekst(mijn, open: open, deels: deels, r: r))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.orange)
        }
    }

    private func todoTekst(_ mijn: PouleData.KlaarStatus, open: [Wedstrijd], deels: Bool, r: Int) -> String {
        let mist = open.filter { parseScore(data.voorspelling(r, data.ik)?.scores[$0.id]) == nil }.count
        let makers = "Vul nog de doelpuntenmakers van de Wedstrijd van de Dag in"
        if deels {
            return mist > 0 ? "Nog \(mist) \(mist == 1 ? "wedstrijd" : "wedstrijden") in te vullen" : makers
        }
        if mijn.n == 0 { return "Je hebt nog niets ingevuld" }
        if mijn.n == mijn.totaal && mijn.makersOntbreken { return makers }
        return "Je hebt \(mijn.n) van de \(mijn.totaal) wedstrijden ingevuld"
    }

    private func klaarTekst(_ st: [PouleData.KlaarStatus], _ nietKlaar: [PouleData.KlaarStatus]) -> String {
        guard !nietKlaar.isEmpty else { return "Iedereen heeft alles ingevuld" }
        let namen = nietKlaar.map { $0.p == data.ik ? "jij" : data.naam($0.p) }.joined(separator: ", ")
        return "\(st.count - nietKlaar.count) van \(st.count) klaar · nog niet: \(namen)"
    }
}

// MARK: - Jouw stand

private struct ThuisStand: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    @Environment(\.vensters) private var vensters

    var body: some View {
        let laatste = data.laatsteAfgeslotenRonde()
        let bezig = data.rondesBezig()
        let live = !bezig.isEmpty
        if laatste > 0 || live {
            let nu = live ? data.stand(tot: 99, extras: true, live: true) : data.stand(tot: laatste, extras: true)
            let was = live ? data.stand(tot: laatste, extras: true) : data.stand(tot: laatste - 1, extras: false)
            let plekWas = Dictionary(uniqueKeysWithValues: was.map { ($0.p, $0.rank) })
            Kaart {
                Bovenkop(tekst: kop(live: live, bezig: bezig, laatste: laatste))
                if let mijn = nu.first(where: { $0.p == data.ik }) {
                    mijnRegel(mijn, nu: nu, was: was, live: live, bezig: bezig, plekWas: plekWas)
                        .padding(.vertical, 6)
                    Divider().padding(.vertical, 2)
                }
                ForEach(nu.filter { $0.rank <= 3 }.prefix(4)) { x in
                    Button { vensters.deelnemer?(x.p) } label: {
                        HStack(spacing: 8) {
                            Text("\(x.rank)")
                                .font(.cijfer(.subheadline))
                                .foregroundStyle(PodiumKleur.voor(x.rank) ?? Color.primary)
                                .frame(width: 20, alignment: .leading)
                            Letter(speler: x.p)
                            Text(x.p == data.ik ? "Jij" : data.naam(x.p))
                                .font(.subheadline.weight(x.p == data.ik ? .semibold : .regular))
                                .foregroundStyle(.primary)
                            Verplaatsing(verschil: (plekWas[x.p] ?? x.rank) - x.rank, tonen: live || laatste > 1)
                            Spacer()
                            Text("\(x.pts)")
                                .font(.cijfer(.subheadline))
                                .foregroundStyle(.primary)
                                .contentTransition(.numericText(value: Double(x.pts)))
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 5)
                        .padding(.horizontal, 4)
                        .contentShape(.rect)
                    }
                    .buttonStyle(RijKnopStijl())
                }
                if live {
                    Text(voorlopigTekst(bezig))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
                KaartLink(tekst: "Hele klassement") { nav.openTab(.stand) }
                    .padding(.top, 4)
            }
        }
    }

    private func voorlopigTekst(_ bezig: [Int]) -> String {
        let live: String = data.ietsLive() ? " en de live standen" : ""
        let rondes: String = bezig.map(String.init).joined(separator: ", ")
        return "Voorlopig: inclusief de ingevulde uitslagen\(live) van ronde \(rondes)."
    }

    private func kop(live: Bool, bezig: [Int], laatste: Int) -> String {
        if data.ietsLive() { return "Klassement · voorlopig" }
        if live { return "Tussenstand · ronde " + bezig.map(String.init).joined(separator: ", ") }
        return "Klassement · na ronde \(laatste)"
    }

    private func mijnRegel(_ mijn: PouleData.StandRij, nu: [PouleData.StandRij], was: [PouleData.StandRij],
                           live: Bool, bezig: [Int], plekWas: [String: Int]) -> some View {
        let gedeeld = nu.filter { $0.rank == mijn.rank }.count > 1
        return HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text("\(mijn.rank)")
                    .font(.cijfer(.largeTitle))
                    .contentTransition(.numericText(value: Double(mijn.rank)))
                Text(gedeeld ? "gedeeld" : "plek")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(Color.poule)
            .frame(minWidth: 60, minHeight: 64)
            .background(Color.pouleZacht, in: .rect(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(mijn.pts) punten")
                    .font(.cijfer(.headline))
                    .contentTransition(.numericText(value: Double(mijn.pts)))
                Text(afstand(mijn, nu: nu, was: was, live: live, bezig: bezig))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Verplaatsing(verschil: (plekWas[mijn.p] ?? mijn.rank) - mijn.rank, tonen: live || data.laatsteAfgeslotenRonde() > 1)
        }
    }

    private func afstand(_ mijn: PouleData.StandRij, nu: [PouleData.StandRij], was: [PouleData.StandRij],
                         live: Bool, bezig: [Int]) -> String {
        var t = ""
        let punt: (Int) -> String = { $0 == 1 ? "punt" : "punten" }
        if mijn.rank == 1 {
            if let tweede = nu.first(where: { $0.p != mijn.p && $0.rank >= mijn.rank }) ?? nu.first(where: { $0.p != mijn.p }) {
                let d = mijn.pts - tweede.pts
                t = "\(d) \(punt(d)) voor \(data.naam(tweede.p))"
            }
        } else if let leider = nu.first {
            let d = leider.pts - mijn.pts
            t = "\(d) \(punt(d)) achter \(data.naam(leider.p))"
        }
        if live {
            let erbij = mijn.pts - (was.first { $0.p == mijn.p }?.pts ?? 0)
            t += " · +\(erbij) in ronde " + bezig.map(String.init).joined(separator: ", ")
        }
        return t
    }
}

struct Verplaatsing: View {
    let verschil: Int
    let tonen: Bool

    var body: some View {
        if tonen && verschil > 0 {
            Text("▲\(verschil)").font(.caption.weight(.semibold)).foregroundStyle(.green)
        } else if tonen && verschil < 0 {
            Text("▼\(-verschil)").font(.caption.weight(.semibold)).foregroundStyle(.red)
        }
    }
}

// MARK: - Vorige ronde

private struct ThuisVorige: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav

    var body: some View {
        let r = data.laatsteAfgeslotenRonde()
        if r > 0 {
            let s = data.samenvatting(r)
            let mijn = s.punten.first { $0.p == data.ik }
            Kaart {
                Bovenkop(tekst: "Vorige ronde · ronde \(r)")
                if !s.winnaars.isEmpty {
                    HStack(spacing: 10) {
                        Circle().fill(PuntenBol.goud).frame(width: 14, height: 14)
                        Text(winnaarTekst(s))
                            .font(.subheadline)
                    }
                    .padding(.vertical, 4)
                }
                if let mijn {
                    let plek = s.punten.filter { $0.pts > mijn.pts }.count + 1
                    Text("Jij haalde **\(mijn.pts)** punten\(mijn.pts > 0 ? " (\(plek)e van de ronde)" : "").")
                        .font(.subheadline)
                }
                if let tekst = besteTekst(s) {
                    Text(tekst)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
                KaartLink(tekst: "Bekijk ronde") { nav.openRonde(r) }
                    .padding(.top, 4)
            }
        }
    }

    private func winnaarTekst(_ s: PouleData.RondeSamenvatting) -> AttributedString {
        let namen = s.winnaars.map { $0 == data.ik ? "Jij" : data.naam($0) }.joined(separator: " en ")
        var a = AttributedString(namen)
        a.font = .subheadline.weight(.semibold)
        let wint: String = s.winnaars.count > 1 ? "winnen" : "wint"
        let rest = AttributedString(" \(wint) met \(s.top) punten")
        return a + rest
    }

    private func besteTekst(_ s: PouleData.RondeSamenvatting) -> String? {
        guard !s.beste.isEmpty else { return nil }
        // de wedstrijd waar de beste voorspelling door de minste mensen werd gedaan
        let perWedstrijd = Dictionary(grouping: s.beste, by: { $0.m.id })
        guard let groep = perWedstrijd.values.min(by: { $0.count < $1.count }), let eerste = groep.first else { return nil }
        let wie = groep.map { $0.p == data.ik ? "jij" : data.naam($0.p) }
        let lijst: String
        if wie.count > 3 { lijst = wie.prefix(3).joined(separator: ", ") + " en nog \(wie.count - 3)" }
        else if wie.count > 1 { lijst = wie.dropLast().joined(separator: ", ") + " en " + (wie.last ?? "") }
        else { lijst = wie[0] }
        return "Beste voorspelling: \(eerste.score) bij \(eerste.m.home) – \(eerste.m.away) (\(eerste.pts) punten), van \(lijst)."
    }
}

// MARK: - Inhaalwedstrijd

private struct ThuisInhaal: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav

    var body: some View {
        ForEach(data.inhaalWedstrijden(), id: \.m.id) { x in
            let s = data.voorspelling(x.r, data.ik)?.scores[x.m.id]
            Kaart {
                Bovenkop(tekst: "Inhaalwedstrijd · ronde \(x.r)")
                Text("\(x.m.home) – \(x.m.away)")
                    .font(.headline)
                Text(Tijd.totTekst(Tijd.aftrap(x.m), nu: data.tik))
                    .font(.title2.weight(.bold))
                Text(inhaalTekst(x.m))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if Tijd.opSlot(x.m, nu: data.tik) {
                    Text("Jouw voorspelling: \(s ?? "niet ingevuld")")
                        .font(.subheadline)
                } else if let s {
                    Label("Jouw voorspelling: \(s)", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                    Button("Aanpassen") { nav.openRonde(x.r) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                } else {
                    Text("Nog niet ingevuld")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.orange)
                    Button("Invullen") { nav.openRonde(x.r) }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                }
            }
        }
    }
}

extension ThuisInhaal {
    fileprivate func inhaalTekst(_ m: Wedstrijd) -> String {
        let tijd: String = m.time.isEmpty ? Tijd.standaardAftrap : m.time
        let gestaakt: String = m.status == "gestaakt" ? " · eerder gestaakt" : ""
        return "tot de aftrap · \(Tijd.datumLang(m.date)) om \(tijd)\(gestaakt)"
    }
}

// MARK: - Teksten van Claude

struct TekstKaart: View {
    let soort: String
    let r: Int
    let tekst: PouleData.Tekst
    let lees: () -> Void

    var body: some View {
        Button(action: lees) {
            Kaart {
                Bovenkop(tekst: "\(soort) · ronde \(r)")
                Text(tekst.titel)
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.leading)
                    .padding(.top, 2)
                if let eerste = tekst.inleiding.first {
                    Text(eerste)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 4) {
                    Text("Lees verder")
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.poule)
                .padding(.top, 4)
            }
        }
        .buttonStyle(RijKnopStijl(metVlak: false))
    }
}

/// Terugblik of voorbeschouwing in een venster.
struct TekstScherm: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let keuze: ThuisScherm.TekstKeuze
    @State private var verslag: VerslagKeuze?
    /// Na een paar seconden nog niets: dan zeggen we dat, in plaats van eindeloos te laden.
    @State private var duurtLang = false

    var body: some View {
        let isTerugblik = keuze.soort == "Terugblik"
        PouleStapel {
            ScrollViewReader { lezer in
            ScrollView {
                if let t = data.tekst(keuze.id) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(t.titel)
                            .font(.title.weight(.bold))
                        ForEach(Array(t.inleiding.enumerated()), id: \.offset) { i, alinea in
                            Text(alinea)
                            // blokken na deze alinea (een te hoog nummer komt na de laatste)
                            ForEach(t.blokken.filter { $0.na == i || (i == t.inleiding.count - 1 && $0.na > i) }) { b in
                                TerugblikBlokWeergave(ronde: keuze.r, blok: b)
                                    .id("blok\(b.id)")
                            }
                        }
                        if !t.poule.isEmpty {
                            Kaart {
                                Text("In de poule").font(.headline)
                                ForEach(Array(t.poule.enumerated()), id: \.offset) { _, alinea in
                                    Text(alinea).padding(.top, 2)
                                }
                            }
                        }
                        Text("De wedstrijden")
                            .font(.title3.weight(.bold))
                            .padding(.top, 6)
                        ForEach(data.wedstrijden(keuze.r).filter {
                            t.wedstrijden[$0.id] != nil || (isTerugblik && parseScore($0.result) != nil)
                        }) { m in
                            TekstWedstrijdKaart(
                                ronde: keuze.r,
                                wedstrijd: m,
                                stuk: t.wedstrijden[m.id],
                                isTerugblik: isTerugblik
                            ) {
                                verslag = VerslagKeuze(r: keuze.r, mid: m.id)
                            }
                        }
                        Text(keuze.soort == "Voorbeschouwing"
                             ? "Geschreven door Claude (AI). Claude voorspelt bewust geen uitslagen. Er kan een foutje in staan."
                             : "Geschreven door Claude (AI). Er kan een foutje in staan.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                } else if duurtLang {
                    ContentUnavailableView("\(keuze.soort) niet gevonden", systemImage: "newspaper",
                                           description: Text("Er is nog geen tekst voor ronde \(keuze.r), of je hebt nu geen internet. Hij verschijnt hier vanzelf zodra hij er is."))
                        .padding(.top, 60)
                } else {
                    ProgressView("Laden…")
                        .frame(maxWidth: .infinity)
                        .padding(.top, 120)
                }
            }
            .onAppear {
                // `-pouleTerugblikBlok 2`: meteen naar dat blok (schermafbeeldingen)
                let b = UserDefaults.standard.string(forKey: "pouleTerugblikBlok").flatMap { Int($0) }
                if let b { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { lezer.scrollTo("blok\(b)", anchor: .top) } }
            }
            }
            .pouleAchtergrond()
            .navigationTitle("\(keuze.soort) · ronde \(keuze.r)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { sluit() }
                }
            }
            .sheet(item: $verslag) { k in
                VerslagVenster(r: k.r, mid: k.mid)
            }
        }
        .task(id: keuze.id) {
            data.volgSeizoen(keuze.id)
            duurtLang = false
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { duurtLang = true }
        }
        .task(id: keuze.r) {
            if isTerugblik {
                data.volgSeizoen(PouleData.verslagId(keuze.r))
                data.volgSeizoen(PouleData.videoId(keuze.r))
            }
        }
    }
}

/// Eén wedstrijdkaart in de terugblik of voorbeschouwing, met bij een terugblik het compacte wedstrijdverslag
/// (doelpunten en rode kaarten met tussenstand) en een knop naar het volledige wedstrijdverslag (zoals in de webapp).
private struct TekstWedstrijdKaart: View {
    @Environment(PouleData.self) private var data
    @Environment(\.vensters) private var vensters
    let ronde: Int
    let wedstrijd: Wedstrijd
    let stuk: PouleData.Tekst.Stuk?
    let isTerugblik: Bool
    let openVerslag: () -> Void

    var body: some View {
        let m = wedstrijd
        let stand = parseScore(m.result)
        let regels = isTerugblik ? data.compactVerslag(ronde, m) : []
        Kaart {
            HStack(spacing: 8) {
                ClubKnop(club: m.home)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(midden(m, stand))
                    .font(stand != nil ? .cijfer(.title2) : .subheadline.weight(.bold).monospacedDigit())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                ClubKnop(club: m.away, logoRechts: true)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if m.isWvdD {
                WvddTag().padding(.top, 4)
            }
            if let stuk {
                Text(stuk.titel).font(.headline).padding(.top, 4)
                Text(stuk.tekst).font(.subheadline)
            }
            if !regels.isEmpty {
                Divider().padding(.top, 4)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(regels) { r in
                        compacteRegel(r)
                    }
                }
                .padding(.top, 2)
            }
            if isTerugblik && data.heeftVerslag(ronde, m) {
                Button(action: openVerslag) {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet.rectangle")
                        Text("Wedstrijdverslag")
                        if !data.videos(ronde, m).isEmpty {
                            Label("Video", systemImage: "play.fill").font(.caption.weight(.semibold))
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(RijKnopStijl(metVlak: false))
                .padding(.top, 4)
            }
        }
    }

    private func midden(_ m: Wedstrijd, _ stand: (Int, Int)?) -> String {
        if let stand { return "\(stand.0)–\(stand.1)" }
        let tijd: String = m.time.isEmpty ? Tijd.standaardAftrap : m.time
        return "\(Tijd.datumKort(m.date)) \(tijd)"
    }

    private func compacteRegel(_ r: PouleData.CompactVerslagRegel) -> some View {
        Button {
            if !r.speler.isEmpty { vensters.speler(r.club, r.speler) }
        } label: {
            HStack(spacing: 8) {
                Text(r.minuut)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 46, alignment: .trailing)
                ClubLogo(club: r.club, maat: 20)
                if r.soort == "rood" {
                    Kaartje(kleur: .roodKaart, klein: true)
                        .accessibilityHidden(true)
                } else if r.soort == "geelrood" {
                    HStack(spacing: -3) {
                        Kaartje(kleur: .geelKaart, klein: true)
                        Kaartje(kleur: .roodKaart, klein: true).rotationEffect(.degrees(10))
                    }
                    .accessibilityHidden(true)
                }
                Text(spelerTekst(r))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !r.stand.isEmpty {
                    Text(r.stand)
                        .font(.cijfer(.subheadline))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 4)
            .contentShape(.rect)
        }
        .buttonStyle(RijKnopStijl())
        .disabled(r.speler.isEmpty)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toegankelijk(r))
        .accessibilityAddTraits(r.speler.isEmpty ? [] : .isButton)
    }

    private func spelerTekst(_ r: PouleData.CompactVerslagRegel) -> AttributedString {
        var a = AttributedString(r.speler.isEmpty ? "–" : r.speler)
        a.font = .subheadline
        a.foregroundColor = Color.primary
        if r.soort == "pen" {
            var extra = AttributedString(" (strafschop)")
            extra.font = .caption
            extra.foregroundColor = Color.secondary
            a += extra
        } else if r.soort == "eigen" {
            var extra = AttributedString(" (eigen doelpunt)")
            extra.font = .caption
            extra.foregroundColor = Color.secondary
            a += extra
        }
        return a
    }

    private func toegankelijk(_ r: PouleData.CompactVerslagRegel) -> String {
        let soort: String
        switch r.soort {
        case "pen": soort = "strafschop"
        case "eigen": soort = "eigen doelpunt"
        case "rood": soort = "rode kaart"
        case "geelrood": soort = "tweede gele kaart"
        default: soort = "doelpunt"
        }
        var t = "Minuut \(r.minuut), \(r.club), \(soort), \(r.speler.isEmpty ? "onbekend" : r.speler)"
        if !r.stand.isEmpty { t += ", stand \(r.stand)" }
        return t
    }
}
