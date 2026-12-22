import SwiftUI

/// Tabblad Competitie (`vCompetitieHub` in de webapp): de stand van de Tweede Divisie, de topscorers
/// en de extra voorspellingen (eindstand + topscorer). Inhoudslaag: effen kaarten; de keuzes zijn systeemknoppen.
struct CompetitieScherm: View {
    @Environment(PouleData.self) private var data
    /// `-pouleCompetitie topscorers|extra` voor de schermafbeeldingen.
    @State private var weergave: Weergave = Weergave(rawValue: UserDefaults.standard.string(forKey: "pouleCompetitie") ?? "") ?? .clubs

    enum Weergave: String, Hashable { case clubs, topscorers, extra }

    var body: some View {
        ScrollViewReader { lezer in scherm(lezer) }
    }

    private func scherm(_ lezer: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Picker("Onderdeel", selection: $weergave) {
                    Text("Clubs").tag(Weergave.clubs)
                    Text("Topscorers").tag(Weergave.topscorers)
                    Text("Extra").tag(Weergave.extra)
                }
                .onderdelenKeuze()
                .id("boven")
                if !data.geladen {
                    LaadSkelet(kaarten: 2)
                } else {
                    switch weergave {
                    case .clubs: ClubStand()
                    case .topscorers: TopscorerLijst()
                    case .extra:
                        // een rij in het overzicht onderaan verandert wat bovenaan staat: daarheen schuiven
                        ExtraVoorspellingen { withAnimation(.snappy) { lezer.scrollTo("boven", anchor: .top) } }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .pouleAchtergrond()
        .navigationTitle("Competitie")
        .task { data.volgSeizoen("topscorers") }
    }
}

// MARK: - Clubs

private struct ClubStand: View {
    @Environment(PouleData.self) private var data
    @State private var soort: PouleData.StandSoort = .totaal
    @State private var live = true

    var body: some View {
        let ietsLive = data.ietsLive()
        let metLive = ietsLive && live
        let rijen = data.competitieStand(live: metLive, soort: soort)
        let basis = metLive ? plekken(data.competitieStand(live: false, soort: soort)) : [:]
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let jaren = data.seizoenJaren { Bovenkop(tekst: "Tweede Divisie \(jaren)") }
                Text(titel)
                    .font(.title2.weight(.bold))
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            ViewThatFits(in: .horizontal) {
                HStack {
                    soortPicker
                    Spacer(minLength: 8)
                    if ietsLive { liveKnop }
                }
                VStack(alignment: .leading, spacing: 8) {
                    soortPicker
                    if ietsLive { liveKnop }
                }
            }
            if metLive {
                Text("Inclusief de live standen van de wedstrijden die nu bezig zijn.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            Kaart {
                ClubKop()
                ForEach(rijen) { x in
                    let oud: Int = basis[x.club] ?? x.pos
                    ClubRegel(rij: x, verschil: metLive ? oud - x.pos : 0)
                    if x.pos < rijen.count { Divider() }
                }
            }
            Text("Berekend uit de uitslagen in de poule. Bij gelijke punten gaat de club met minder gespeelde wedstrijden voor, daarna telt het doelsaldo en dan het aantal gemaakte doelpunten. Puntenaftrek door de KNVB zit er niet in.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
        .animation(.snappy(duration: 0.25), value: soort)
    }

    private var soortPicker: some View {
        Picker("Soort stand", selection: $soort) {
            Text("Totaal").tag(PouleData.StandSoort.totaal)
            Text("Thuis").tag(PouleData.StandSoort.thuis)
            Text("Uit").tag(PouleData.StandSoort.uit)
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    /// Rood met pulserend stipje wanneer live aanstaat, zodat live overal in de app dezelfde kleurtaal heeft.
    private var liveKnop: some View {
        Button {
            withAnimation(.snappy) { live.toggle() }
        } label: {
            HStack(spacing: 6) {
                if live {
                    LiveStipje(maat: 7)
                } else {
                    Circle().fill(Color.secondary.opacity(0.45)).frame(width: 7, height: 7)
                }
                Text("Live")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(live ? Color.red : Color.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(live ? Color.red.opacity(0.14) : Color.vlak, in: .capsule)
            .overlay {
                if live { Capsule().strokeBorder(Color.red.opacity(0.35), lineWidth: 1) }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(RijKnopStijl(metVlak: false))
        .accessibilityLabel("Live stand")
        .accessibilityValue(live ? "aan" : "uit")
        .accessibilityAddTraits(live ? .isSelected : [])
        .accessibilityHint("Wisselt tussen de stand met en zonder de wedstrijden die nu bezig zijn")
    }

    private var titel: String {
        let soortTekst: String
        switch soort {
        case .totaal: soortTekst = "Stand"
        case .thuis: soortTekst = "Thuisstand"
        case .uit: soortTekst = "Uitstand"
        }
        let r = data.laatsteRondeMetUitslag()
        return r > 0 ? soortTekst + " na ronde \(r)" : soortTekst
    }

    private func plekken(_ rijen: [PouleData.ClubRij]) -> [String: Int] {
        var uit: [String: Int] = [:]
        for x in rijen { uit[x.club] = x.pos }
        return uit
    }
}

private enum ClubMaat {
    static let plek: CGFloat = 32
    static let getal: CGFloat = 24
    static let saldo: CGFloat = 34
    static let punten: CGFloat = 36
    static let pijl: CGFloat = 8
}

private struct ClubKop: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("#").frame(width: ClubMaat.plek, alignment: .leading)
            Text("Club")
            Spacer()
            Text("GS").frame(width: ClubMaat.getal, alignment: .trailing)
            Text("DS").frame(width: ClubMaat.saldo, alignment: .trailing)
            Text("Ptn").frame(width: ClubMaat.punten, alignment: .trailing)
            Color.clear.frame(width: ClubMaat.pijl, height: 1)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}

/// Vorm in bolletjes (laatste 5, oudste links): groen = gewonnen, grijs = gelijk, rood = verloren.
struct VormBolletjes: View {
    let vorm: [Character]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(vorm.enumerated()), id: \.offset) { _, u in
                Circle()
                    .fill(kleur(u))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityHidden(true)
    }

    private func kleur(_ u: Character) -> Color {
        switch u {
        case "W": .green
        case "V": .red
        default: Color.secondary.opacity(0.5)
        }
    }
}

private struct ClubRegel: View {
    @Environment(\.vensters) private var vensters
    let rij: PouleData.ClubRij
    let verschil: Int

    var body: some View {
        Button { vensters.club(rij.club) } label: {
            HStack(spacing: 6) {
                Text("\(rij.pos)")
                    .font(.cijfer(.title3))
                    .foregroundStyle(rij.pos == 1 ? PodiumKleur.goud : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(width: ClubMaat.plek, alignment: .leading)
                ClubLogo(club: rij.club, maat: 24)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(rij.club)
                            .font(.subheadline.weight(rij.pos == 1 ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                        if rij.live { LivePil() }
                    }
                    HStack(spacing: 6) {
                        VormBolletjes(vorm: Array(rij.vorm.suffix(5)))
                        if verschil > 0 {
                            Text("▲\(verschil)").font(.caption2.weight(.semibold)).foregroundStyle(.green)
                        } else if verschil < 0 {
                            Text("▼\(-verschil)").font(.caption2.weight(.semibold)).foregroundStyle(.red)
                        }
                    }
                }
                Spacer(minLength: 2)
                Text("\(rij.gs)")
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: ClubMaat.getal, alignment: .trailing)
                Text(saldoTekst)
                    .font(.caption.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: ClubMaat.saldo, alignment: .trailing)
                    .foregroundStyle(.secondary)
                Text("\(rij.pts)")
                    .font(.cijfer(.title3))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(width: ClubMaat.punten, alignment: .trailing)
                    .contentTransition(.numericText(value: Double(rij.pts)))
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .frame(width: ClubMaat.pijl)
            }
            .font(.subheadline.monospacedDigit())
            .padding(.vertical, 7)
            .padding(.horizontal, 6)
            .background(rij.pos == 1 ? Color.pouleZacht : .clear, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
            .overlay(alignment: .leading) {
                if rij.live {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.red.opacity(0.75)).frame(width: 3).padding(.vertical, 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(RijKnopStijl(metVlak: rij.pos != 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toegankelijk)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { vensters.club(rij.club) }
    }

    private var saldoTekst: String {
        let d = rij.saldo
        return d > 0 ? "+\(d)" : "\(d)"
    }

    private var toegankelijk: String {
        var t = "Plek \(rij.pos), \(rij.club), \(rij.pts) punten uit \(rij.gs) wedstrijden, doelsaldo \(saldoTekst)"
        if rij.live { t += ", speelt nu" }
        return t
    }
}

/// Klein rood "LIVE"-label achter een club die nu speelt.
private struct LivePil: View {
    var body: some View {
        Text("LIVE")
            .font(.system(size: 9, weight: .bold))
            .tracking(0.4)
            .foregroundStyle(.red)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.red.opacity(0.12), in: .capsule)
            .accessibilityHidden(true)
    }
}

// MARK: - Topscorers

private struct TopscorerLijst: View {
    @Environment(PouleData.self) private var data
    @State private var zoek = ""
    @State private var club = ""
    @State private var alles = false

    var body: some View {
        let lijst = data.topscorers
        if lijst.isEmpty {
            Kaart {
                Text("Topscorers")
                    .font(.headline)
                Text("De lijst is er nog niet. Hij wordt elke ochtend bijgewerkt vanaf VI.nl.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            let gefilterd = filter(lijst)
            let beperkt = !alles && club.isEmpty && zoek.isEmpty && gefilterd.count > 10
            let rijen: [PouleData.Topscorer] = beperkt ? Array(gefilterd.prefix(10)) : gefilterd
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Menu {
                        Picker("Club", selection: $club) {
                            Text("Alle clubs").tag("")
                            ForEach(clubs(lijst), id: \.self) { Text($0).tag($0) }
                        }
                    } label: {
                        Label(club.isEmpty ? "Alle clubs" : club, systemImage: "line.3.horizontal.decrease")
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        TextField("Zoek speler", text: $zoek)
                            .font(.subheadline)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.words)
                        if !zoek.isEmpty {
                            Button("Wis", systemImage: "xmark.circle.fill") { zoek = "" }
                                .labelStyle(.iconOnly)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                }
                Kaart {
                    TopKop()
                    if rijen.isEmpty {
                        Text("Geen spelers gevonden.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(rijen) { x in
                        TopRegel(rij: x, door: data.voorspeldDoor(x.naam))
                        if x.id != rijen.last?.id { Divider() }
                    }
                    if beperkt {
                        Button("Toon meer (\(gefilterd.count - 10))") { alles = true }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 6)
                    } else if alles && club.isEmpty && zoek.isEmpty && gefilterd.count > 10 {
                        Button("Toon alleen top 10") { alles = false }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 6)
                    }
                }
                Text(voetnoot(lijst.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func filter(_ lijst: [PouleData.Topscorer]) -> [PouleData.Topscorer] {
        let q = norm(zoek)
        return lijst.filter { x in
            (club.isEmpty || x.club == club) && (q.isEmpty || norm(x.naam).contains(q))
        }
    }

    private func clubs(_ lijst: [PouleData.Topscorer]) -> [String] {
        Set(lijst.map(\.club)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private func voetnoot(_ n: Int) -> String {
        var t = "\(n) spelers met minstens één goal of assist. Gesorteerd op goals, bij gelijk aantal op assists."
        let bij = data.topscorersBijgewerkt
        if !bij.isEmpty { t += " Bijgewerkt \(bij)." }
        return t + " Bron: VI.nl."
    }
}

private struct TopKop: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("#").frame(width: 28, alignment: .leading)
            Text("Speler")
            Spacer()
            Text("Goals").frame(width: 44, alignment: .trailing)
            Text("Assists").frame(width: 50, alignment: .trailing)
            Color.clear.frame(width: 10)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}

private struct TopRegel: View {
    @Environment(PouleData.self) private var data
    @Environment(\.vensters) private var vensters
    let rij: PouleData.Topscorer
    let door: [String]

    var body: some View {
        let mijn = door.contains(data.ik)
        Button { vensters.speler(rij.club, rij.naam) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(rij.plek)")
                    .font(.cijfer(.subheadline, weight: .semibold))
                    .foregroundStyle(PodiumKleur.voor(rij.plek) ?? Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 28, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rij.naam)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    HStack(spacing: 5) {
                        ClubLogo(club: rij.club, maat: 16)
                        Text(rij.club)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    if !door.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.poule)
                            Text(door.map { naam($0) }.joined(separator: ", "))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.poule)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 1)
                    }
                }
                Spacer(minLength: 4)
                Text("\(rij.goals)")
                    .font(.cijfer(.subheadline))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 44, alignment: .trailing)
                Text("\(rij.assists)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 50, alignment: .trailing)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary).frame(width: 10)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 6)
            .background(mijn ? Color.pouleZacht : .clear, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(RijKnopStijl(metVlak: !mijn))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { vensters.speler(rij.club, rij.naam) }
        .accessibilityLabel("Plek \(rij.plek), \(rij.naam), \(rij.club), \(rij.goals) goals, \(rij.assists) assists"
                            + (door.isEmpty ? "" : ", voorspeld door \(door.map { naam($0) }.joined(separator: ", "))"))
    }

    private func naam(_ p: String) -> String { p == data.ik ? "jou" : data.naam(p) }
}

// MARK: - Extra voorspellingen

private struct ExtraVoorspellingen: View {
    @Environment(PouleData.self) private var data
    let naarBoven: () -> Void
    @State private var gekozen: String?

    var body: some View {
        let sel = gekozen ?? (data.spelers.contains(data.ik) ? data.ik : data.spelers.first ?? "")
        let definitief = data.heeftEindstand
        let volgorde = data.extraVergelijkVolgorde()
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Extra voorspellingen")
                    .font(.title2.weight(.bold))
                Text(uitleg(definitief: definitief, vergelijk: !volgorde.isEmpty))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
            .padding(.top, 4)
            let spelerVolgorde: [String] = data.spelers.contains(data.ik)
                ? [data.ik] + data.spelers.filter { $0 != data.ik }
                : data.spelers
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(spelerVolgorde, id: \.self) { p in
                        SpelerChip(
                            naam: p == data.ik ? "Jij" : data.naam(p),
                            kleur: spelerKleur(p, data.spelers),
                            aan: p == sel
                        ) {
                            gekozen = p
                        }
                    }
                }
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            ExtraTopscorer(p: sel, definitief: definitief)
            ExtraEindstand(p: sel, volgorde: volgorde, definitief: definitief)
            if !volgorde.isEmpty || !data.topscorers.isEmpty {
                ExtraOverzicht(gekozen: sel, definitief: definitief) { p in
                    gekozen = p
                    naarBoven()
                }
            }
        }
        .animation(.snappy, value: sel)
    }

    private func uitleg(definitief: Bool, vergelijk: Bool) -> String {
        if definitief {
            return "De werkelijke eindstand en topscorer zijn ingevoerd. Dit zijn de definitieve extra punten."
        }
        let r = data.laatsteRondeMetUitslag()
        let basis = "Topscorer en eindstand, ingevuld voor de start van het seizoen."
        if vergelijk {
            return basis + " Hieronder zie je wat het zou opleveren als het seizoen nu was afgelopen (stand na ronde \(r))."
        }
        return basis + " Zodra er uitslagen zijn, zie je hier wat het zou opleveren."
    }
}

private struct ExtraPunten: View {
    let punten: Int
    let onder: String
    let goud: Bool

    var body: some View {
        // gekleurd blokje met de punten (`ex-pts` in de webapp)
        VStack(spacing: 0) {
            Text("\(punten)")
                .font(.cijfer(.title))
                .contentTransition(.numericText(value: Double(punten)))
            Text(onder.uppercased())
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(punten > 0 ? (goud ? Color(red: 0.23, green: 0.16, blue: 0) : Color.white) : Color.secondary)
        .frame(minWidth: 58, minHeight: 58)
        .background(achter, in: .rect(cornerRadius: 12, style: .continuous))
    }

    private var achter: Color {
        if punten <= 0 { return Color.vlak }
        return goud ? PuntenBol.goud : Color.poule
    }
}

private struct ExtraTopscorer: View {
    @Environment(PouleData.self) private var data
    let p: String
    let definitief: Bool

    var body: some View {
        let t = data.topscorerVoorspelling(p)
        let lijst = data.topscorers
        let gevonden = lijst.first { zelfdeNaam($0.naam, t) || data.voorspeldDoor($0.naam).contains(p) }
        let raak = isRaak(t, gevonden)
        Kaart {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Bovenkop(tekst: "Topscorer")
                    if t.isEmpty {
                        Text("Nog niet ingevuld")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(t).font(.title3.weight(.bold))
                    }
                    let sub = onderschrift(t, gevonden)
                    if !sub.isEmpty {
                        Text(sub)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if definitief || !lijst.isEmpty {
                    ExtraPunten(punten: raak ? 30 : 0, onder: definitief ? "punten" : "nu", goud: raak)
                }
            }
        }
    }

    private func isRaak(_ t: String, _ x: PouleData.Topscorer?) -> Bool {
        if definitief {
            let echt = data.finale?["topscorer"] as? String ?? ""
            return !echt.isEmpty && zelfdeNaam(t, echt)
        }
        guard let x else { return false }
        let maxG = data.topscorers.map(\.goals).max() ?? 0
        return x.goals == maxG && maxG > 0
    }

    private func onderschrift(_ t: String, _ x: PouleData.Topscorer?) -> String {
        if definitief {
            let echt = data.finale?["topscorer"] as? String ?? ""
            return echt.isEmpty ? "" : "Werkelijk: " + echt
        }
        if let x {
            let goals = x.goals == 1 ? "1 goal" : "\(x.goals) goals"
            return goals + " · \(x.plek)e in de topscorerslijst"
        }
        return !t.isEmpty && !data.topscorers.isEmpty ? "Staat nog niet in de topscorerslijst" : ""
    }
}

private struct ExtraEindstand: View {
    @Environment(PouleData.self) private var data
    let p: String
    let volgorde: [String]
    let definitief: Bool

    var body: some View {
        let voorspeld = data.eindstandVoorspelling(p)
        let vergelijk = !volgorde.isEmpty
        let totaal = PouleData.eindstandPunten(voorspeld, volgorde)
        Kaart {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(p == data.ik ? "Eindstand van jou" : "Eindstand van \(data.naam(p))")
                        .font(.title3.weight(.bold))
                    Text(regels(vergelijk))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if vergelijk {
                    ExtraPunten(punten: totaal, onder: definitief ? "punten" : "nu", goud: false)
                }
            }
            if voorspeld.contains(where: { !$0.isEmpty }) {
                EindstandKop(vergelijk: vergelijk, definitief: definitief)
                    .padding(.top, 6)
                ForEach(0..<max(18, voorspeld.count), id: \.self) { i in
                    if i > 0 { Divider() }
                    EindstandRegel(i: i, voorspeld: voorspeld, volgorde: volgorde)
                }
            } else {
                Text(p == data.ik ? "Je hebt nog geen eindstand ingevuld." : "\(data.naam(p)) heeft nog geen eindstand ingevuld.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func regels(_ vergelijk: Bool) -> String {
        let basis = "Kampioen 30, juiste plek 10, één ernaast 6, twee ernaast 2"
        if !vergelijk { return basis }
        return (definitief ? "Vergeleken met de werkelijke eindstand. " : "Vergeleken met de stand van nu. ") + basis
    }
}

private struct EindstandKop: View {
    let vergelijk: Bool
    let definitief: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text("#").frame(width: 32, alignment: .leading)
            Text("Voorspelling")
            Spacer()
            if vergelijk {
                Text(definitief ? "Werkelijk" : "Nu").frame(width: 62, alignment: .trailing)
                Text("Pnt").frame(width: 34, alignment: .trailing)
            }
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}

private struct EindstandRegel: View {
    let i: Int
    let voorspeld: [String]
    let volgorde: [String]

    var body: some View {
        let club: String = i < voorspeld.count ? voorspeld[i] : ""
        let q: Int? = club.isEmpty ? nil : volgorde.firstIndex(of: club)
        let pts: Int? = PouleData.regelPunten(voorspeld, volgorde, i)
        HStack(spacing: 6) {
            Text("\(i + 1)")
                .font(.cijfer(.title3))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: 32, alignment: .leading)
            if club.isEmpty {
                Text("–").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ClubKnop(club: club, maat: 22).font(.subheadline)
            }
            Spacer(minLength: 2)
            if !volgorde.isEmpty {
                plekNu(q)
                    .frame(width: 62, alignment: .trailing)
                puntenChip(pts)
                    .frame(width: 34, alignment: .trailing)
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func plekNu(_ q: Int?) -> some View {
        if let q {
            let d = q - i
            HStack(spacing: 3) {
                Text("\(q + 1)").fontWeight(.semibold)
                if d == 0 {
                    Text("✓").foregroundStyle(.green)
                } else if d < 0 {
                    Text("▲\(-d)").font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text("▼\(d)").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.monospacedDigit())
        } else {
            Text("–").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func puntenChip(_ pts: Int?) -> some View {
        if let pts {
            Text("\(pts)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(pts > 0 ? Color.white : Color.secondary)
                .frame(minWidth: 26, minHeight: 20)
                .background(kleur(pts), in: .capsule)
        }
    }

    private func kleur(_ pts: Int) -> Color {
        if pts >= 10 { return PuntenBol.goud }
        if pts >= 6 { return .green }
        if pts >= 2 { return .blue }
        return Color(.systemGray5)
    }
}

private struct ExtraOverzicht: View {
    @Environment(PouleData.self) private var data
    let gekozen: String
    let definitief: Bool
    let kies: (String) -> Void

    var body: some View {
        let rijen = gesorteerd()
        Kaart {
            Text(definitief ? "Extra punten" : "Als het seizoen nu was afgelopen")
                .font(.headline)
            Text("Eindstand en topscorer samen.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
            ForEach(rijen, id: \.p) { x in
                Button { kies(x.p) } label: { regel(x) }
                    .buttonStyle(RijKnopStijl(metVlak: x.p != gekozen))
            }
        }
    }

    private func regel(_ x: (p: String, pts: Int, rank: Int)) -> some View {
        let ingevuld = data.heeftExtraIngevuld(x.p)
        let ik = x.p == data.ik
        return HStack(spacing: 8) {
            Text(ingevuld ? "\(x.rank)" : "")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 26, alignment: .leading)
            Letter(speler: x.p)
            Text(ik ? "Jij" : data.naam(x.p))
                .font(.subheadline.weight(ik ? .semibold : .regular))
            Spacer()
            if ingevuld {
                Text("\(x.pts)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
            } else {
                Text("niet ingevuld")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            // pijltje omhoog: de voorspelling verschijnt bovenaan dit scherm (geen nieuwe pagina)
            Image(systemName: "chevron.up")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 6)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Toont deze voorspelling bovenaan")
        .background(x.p == gekozen ? Color.poule.opacity(0.10) : .clear, in: .rect(cornerRadius: 10))
    }

    private func gesorteerd() -> [(p: String, pts: Int, rank: Int)] {
        var rijen: [(p: String, pts: Int, rank: Int)] = data.spelers.map { ($0, data.extraProjectie($0), 0) }
        let volg = data.spelers
        rijen.sort { a, b in
            if a.pts != b.pts { return a.pts > b.pts }
            return (volg.firstIndex(of: a.p) ?? 0) < (volg.firstIndex(of: b.p) ?? 0)
        }
        var rank = 0
        for i in rijen.indices {
            if i == 0 || rijen[i].pts != rijen[i - 1].pts { rank = i + 1 }
            rijen[i].rank = rank
        }
        return rijen
    }
}
