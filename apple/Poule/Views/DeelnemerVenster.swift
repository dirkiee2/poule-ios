import Charts
import SwiftUI

/// Venster van één deelnemer (`playerModal` in de webapp): plek, punten, vorm, beste en slechtste ronde,
/// verdeling van de voorspellingen, typische voorspelling, mooiste voltreffer en alle rondes.
/// Het venster is een systeemvel (krijgt zelf het glas); de inhoud is effen.
struct DeelnemerVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    let p: String
    @State private var uitleg: String?

    var body: some View {
        let st = data.deelnemerStats(p)
        let rij = data.standVan(p)
        Group {
            ScrollView {
                VStack(spacing: 14) {
                    DeelnemerKop(p: p, rij: rij, exact: st.exact)
                    actieKnoppen(seizoen: data.seizoenBeschikbaar())
                    Kaart {
                        Text(vormTitel(st)).font(.title3.weight(.bold))
                        VormRij(p: p, rondes: Array(st.rondes.filter(\.iets).suffix(5)))
                    }
                    Kaart {
                        Text("Beste en slechtste ronde").font(.title3.weight(.bold))
                        BesteSlechtste(p: p, beste: st.beste, slechtste: st.slechtste)
                    }
                    Kaart {
                        Text("Verdeling van de voorspellingen").font(.title3.weight(.bold))
                        Verdeling(soorten: st.soorten)
                    }
                    Kaart {
                        Text("Typische voorspelling").font(.title3.weight(.bold))
                        Typisch(st: st)
                    }
                    Kaart {
                        Text("Mooiste voltreffer").font(.title3.weight(.bold))
                        if let v = st.voltreffer {
                            VoltrefferRegel(v: v)
                        } else {
                            Text("Nog geen exacte uitslag goed. Komt vast nog!")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Kaart {
                        Text("Alle rondes").font(.title3.weight(.bold))
                        AlleRondes(p: p, rondes: st.rondes.reversed())
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .pouleAchtergrond()
            .scrollTitel(data.naam(p))
            .toolbar {
                if p != data.ik {
                    ToolbarItem(placement: .topBarTrailing) { meerMenu }
                }
            }
            .meldAlert($uitleg)
            .navigationDestination(for: RondeKeuze.self) { k in
                DeelnemerRondeScherm(p: k.p, r: k.r)
            }
        }
    }

    /// Bijnaam of foto melden, of deze deelnemer verbergen of weer tonen.
    private var meerMenu: some View {
        let verborgen = data.verborgen.contains(p)
        return Menu {
            let bijnaam = (data.bijnamen[p] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !bijnaam.isEmpty {
                Button("Bijnaam melden", systemImage: "exclamationmark.bubble") {
                    let m = InhoudMelding(soort: "bijnaam", van: p, ronde: nil, wedstrijd: nil, tekst: bijnaam)
                    Task { uitleg = await data.meldMetUitleg(m) }
                }
            }
            if data.fotos[p] != nil {
                Button("Foto melden", systemImage: "exclamationmark.bubble") {
                    let m = InhoudMelding(soort: "foto", van: p, ronde: nil, wedstrijd: nil, tekst: nil)
                    Task { uitleg = await data.meldMetUitleg(m) }
                }
            }
            if verborgen {
                Button("Toon \(data.naam(p)) weer", systemImage: "eye") {
                    Task { uitleg = await data.verbergMetUitleg(p, false) }
                }
            } else {
                Button("Verberg \(data.naam(p))", systemImage: "eye.slash") {
                    Task { uitleg = await data.verbergMetUitleg(p, true) }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .accessibilityHidden(true)
        }
        .accessibilityLabel("Meer")
    }

    @ViewBuilder
    private func actieKnoppen(seizoen a: (soort: String, tot: Int)?) -> some View {
        if p != data.ik, let a {
            // Naast elkaar in standaardweergave, onder elkaar zodra tekst groter staat (Dynamic Type).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    vergelijkKnop(compact: true)
                    seizoenKnop(a, compact: true)
                }
                VStack(spacing: 10) {
                    vergelijkKnop(compact: false)
                    seizoenKnop(a, compact: false)
                }
            }
        } else if p != data.ik {
            vergelijkKnop(compact: false)
        } else if let a {
            seizoenKnop(a, compact: false)
        }
    }

    private func vergelijkKnop(compact: Bool) -> some View {
        Button {
            nav.vergelijkVanuitDeelnemer(data.startRonde(), data.ik, p)
        } label: {
            Label("Vergelijk met mij", systemImage: "person.2")
                .font(.subheadline.weight(.semibold))
                .lineLimit(compact ? 1 : 2)
                .fixedSize(horizontal: compact, vertical: false)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(compact ? .regular : .large)
    }

    private func seizoenKnop(_ a: (soort: String, tot: Int), compact: Bool) -> some View {
        let titel = p == data.ik ? "Jouw seizoen" : (compact ? "Seizoen" : "Seizoen van \(data.naam(p))")
        return Button {
            nav.seizoenVanuitDeelnemer(SeizoenKeuze(p: p, soort: a.soort, tot: a.tot))
        } label: {
            Label(titel, systemImage: "book.pages")
                .font(.subheadline.weight(.semibold))
                .lineLimit(compact ? 1 : 2)
                .fixedSize(horizontal: compact, vertical: false)
                .frame(maxWidth: compact ? nil : .infinity)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(compact ? .regular : .large)
        .accessibilityLabel(p == data.ik ? "Jouw seizoen" : "Seizoen van \(data.naam(p))")
    }

    private func vormTitel(_ st: PouleData.DeelnemerStats) -> String {
        let n = st.rondes.filter(\.iets).suffix(5).count
        return "Vorm · laatste \(n == 0 ? 5 : n) rondes"
    }
}

/// Doel om naar de voorspellingen van één deelnemer in één ronde te gaan.
struct RondeKeuze: Hashable {
    let p: String
    let r: Int
}

private struct DeelnemerKop: View {
    @Environment(PouleData.self) private var data
    let p: String
    let rij: PouleData.StandRij?
    let exact: Int
    @State private var fotoOpen = false
    @Namespace private var fotoZoom

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let rij {
                let soort = data.rondesBezig().isEmpty ? "Stand" : "Voorlopige stand"
                Bovenkop(tekst: "\(soort) · \(rij.rank)e plaats")
            }
            HStack(spacing: 14) {
                if data.fotoBeeld(p) != nil {
                    Button { fotoOpen = true } label: { Letter(speler: p, maat: 64) }
                        .buttonStyle(.plain)
                        .matchedTransitionSource(id: "foto", in: fotoZoom)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Profielfoto van \(data.naam(p)) groter bekijken")
                        .sheet(isPresented: $fotoOpen) {
                            FotoVenster(speler: p)
                                .navigationTransition(.zoom(sourceID: "foto", in: fotoZoom))
                        }
                } else {
                    Letter(speler: p, maat: 64)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.naam(p))
                        .font(.title.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    let fav = data.lievelingsclubs[p] ?? ""
                    if data.naam(p) != p || !fav.isEmpty {
                        HStack(spacing: 6) {
                            if data.naam(p) != p { Text(p).foregroundStyle(.secondary) }
                            if data.naam(p) != p && !fav.isEmpty { Text("·").foregroundStyle(.secondary) }
                            if !fav.isEmpty { ClubKnop(club: fav, maat: 18).foregroundStyle(.secondary) }
                        }
                        .font(.subheadline)
                    } else if p == data.ik {
                        Text("Dat ben jij").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            HStack(spacing: 10) {
                Tegel(waarde: "\(rij?.pts ?? 0)", onder: "punten")
                Tegel(waarde: "\(exact)", onder: exact == 1 ? "exacte uitslag" : "exacte uitslagen")
                Tegel(waarde: "\(rij?.medals ?? 0)", onder: rij?.medals == 1 ? "medaille" : "medailles")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

/// Wit tegeltje met een groot getal (`ts-stats` in de webapp).
struct Tegel: View {
    let waarde: String
    let onder: String

    var body: some View {
        VStack(spacing: 2) {
            Text(waarde)
                .font(.cijfer(.title2))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(onder)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.vertical, 6)
        .kaartStijl(hoek: 16)
        .accessibilityElement(children: .combine)
    }
}

private struct VormRij: View {
    let p: String
    let rondes: [PouleData.DeelnemerRonde]

    var body: some View {
        if rondes.isEmpty {
            Text("Nog geen uitslagen.").font(.subheadline).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 8) {
                ForEach(rondes) { x in
                    NavigationLink(value: RondeKeuze(p: p, r: x.r)) {
                        VStack(spacing: 2) {
                            Text("\(x.pts)").font(.cijfer(.headline))
                            Text("R\(x.r)").font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(achtergrond(x), in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                    }
                    .buttonStyle(RijKnopStijl(metVlak: false))
                    .accessibilityLabel("Ronde \(x.r): \(x.pts) punten" + (x.medaille ? ", rondewinst" : ""))
                }
            }
        }
    }

    private func achtergrond(_ x: PouleData.DeelnemerRonde) -> Color {
        x.medaille ? PuntenBol.goud.opacity(0.55) : Color.vlak
    }
}

private struct BesteSlechtste: View {
    let p: String
    let beste: PouleData.DeelnemerRonde?
    let slechtste: PouleData.DeelnemerRonde?

    var body: some View {
        if let beste {
            HStack(spacing: 10) {
                blok("Beste ronde", beste, Color.green)
                if let slechtste, slechtste.r != beste.r {
                    blok("Slechtste ronde", slechtste, Color.primary)
                }
            }
        } else {
            Text("Zodra een ronde helemaal gespeeld is, zie je hier de beste en slechtste ronde.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func blok(_ titel: String, _ x: PouleData.DeelnemerRonde, _ kleur: Color) -> some View {
        NavigationLink(value: RondeKeuze(p: p, r: x.r)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.caption).foregroundStyle(.secondary)
                Text("\(x.pts)").font(.cijfer(.largeTitle)).foregroundStyle(kleur)
                Text("ronde \(x.r)").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
        }
        .buttonStyle(RijKnopStijl(metVlak: false))
    }
}

private struct Verdeling: View {
    let soorten: [PouleData.Soort: Int]
    @State private var gekozen: PouleData.Soort?
    @State private var hoekKeuze: Int?

    var body: some View {
        let lijst = PouleData.Soort.allCases.filter { (soorten[$0] ?? 0) > 0 }
        let totaal = lijst.reduce(0) { $0 + (soorten[$1] ?? 0) }
        if totaal == 0 {
            Text("Nog geen uitslagen.").font(.subheadline).foregroundStyle(.secondary)
        } else {
            let actiefAantal = gekozen.map { soorten[$0] ?? 0 } ?? totaal
            let actiefLabel: String = {
                guard let k = gekozen else { return "voorspellingen" }
                let pct = Int((Double(actiefAantal) / Double(totaal) * 100).rounded())
                return "\(pct)% · \(k.titel)"
            }()
            Chart(lijst, id: \.self) { k in
                let isActief = gekozen == nil || gekozen == k
                SectorMark(
                    angle: .value("Aantal", soorten[k] ?? 0),
                    innerRadius: .ratio(0.62),
                    outerRadius: .ratio(isActief ? 1.0 : 0.91),
                    angularInset: 1.5
                )
                .cornerRadius(4)
                .foregroundStyle(kleur(k))
                .opacity(isActief ? 1 : 0.42)
            }
            .chartAngleSelection(value: $hoekKeuze)
            .chartBackground { _ in
                VStack(spacing: 1) {
                    Text("\(actiefAantal)")
                        .font(.cijfer(.title2))
                        .contentTransition(.numericText(value: Double(actiefAantal)))
                    Text(actiefLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 96)
                }
            }
            .frame(height: 175)
            .frame(maxWidth: .infinity)
            .animation(.snappy(duration: 0.25), value: gekozen)
            .onChange(of: hoekKeuze) { oud, waarde in
                guard let waarde, let soort = soortBij(waarde, in: lijst) else { return }
                if oud == nil {
                    gekozen = gekozen == soort ? nil : soort
                } else {
                    gekozen = soort
                }
            }
            .sensoryFeedback(.selection, trigger: gekozen)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(lijst, id: \.self) { k in
                    let n = soorten[k] ?? 0
                    let pct = Int((Double(n) / Double(totaal) * 100).rounded())
                    let isGekozen = gekozen == k
                    Button {
                        withAnimation(.snappy(duration: 0.25)) {
                            gekozen = isGekozen ? nil : k
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Circle().fill(kleur(k)).frame(width: 10, height: 10)
                            Text(k.titel)
                                .font(.subheadline.weight(isGekozen ? .semibold : .regular))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(n)")
                                .font(.cijfer(.subheadline, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("\(pct)%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .trailing)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 6)
                        .background(isGekozen ? kleur(k).opacity(0.14) : .clear,
                                    in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                        .opacity(gekozen == nil || isGekozen ? 1 : 0.65)
                        .contentShape(.rect)
                    }
                    .buttonStyle(RijKnopStijl(metVlak: !isGekozen))
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isGekozen ? .isSelected : [])
                }
            }
            .padding(.top, 4)
        }
    }

    private func soortBij(_ waarde: Int, in lijst: [PouleData.Soort]) -> PouleData.Soort? {
        var som = 0
        for k in lijst {
            som += soorten[k] ?? 0
            if waarde <= som { return k }
        }
        return lijst.last
    }

    private func kleur(_ k: PouleData.Soort) -> Color {
        switch k {
        case .exact: PuntenBol.goud
        case .plus: .green
        case .winnaar: .green.opacity(0.6)
        case .half: .blue
        case .niets: Color(.systemGray3)
        case .leeg: Color(.systemGray5)
        }
    }
}

private struct Typisch: View {
    let st: PouleData.DeelnemerStats

    var body: some View {
        if let v = st.vaakst {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(v.score).font(.cijfer(.largeTitle))
                Text("vaakst voorspeld (\(v.n)× van \(st.aantal))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 0) {
                deel(st.thuis, "thuiswinst")
                deel(st.gelijk, "gelijkspel")
                deel(st.uit, "uitwinst")
            }
            .padding(.top, 4)
        } else {
            Text("Nog geen voorspellingen van begonnen wedstrijden.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func deel(_ n: Int, _ tekst: String) -> some View {
        let pct: Int = st.aantal > 0 ? Int((Double(n) / Double(st.aantal) * 100).rounded()) : 0
        return VStack(spacing: 2) {
            Text("\(pct)%").font(.headline.monospacedDigit())
            Text(tekst).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct VoltrefferRegel: View {
    let v: PouleData.Voltreffer

    var body: some View {
        let s = parseScore(v.m.result)
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("Ronde \(v.r) · \(Tijd.datumKort(v.m.date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ClubKnop(club: v.m.home, maat: 18).font(.subheadline)
                ClubKnop(club: v.m.away, maat: 18).font(.subheadline)
                Text(v.goals >= 4 ? "Precies goed voorspeld · \(v.goals) doelpunten!" : "Precies goed voorspeld")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(s.map { "\($0.0)–\($0.1)" } ?? "–")
                .font(.title2.weight(.bold).monospacedDigit())
            PuntenBol(uitkomst: v.uitkomst)
        }
    }
}

private struct AlleRondes: View {
    let p: String
    let rondes: [PouleData.DeelnemerRonde]

    var body: some View {
        if rondes.isEmpty {
            Text("Nog geen uitslagen.").font(.subheadline).foregroundStyle(.secondary)
        }
        ForEach(rondes) { x in
            NavigationLink(value: RondeKeuze(p: p, r: x.r)) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ronde \(x.r)").font(.subheadline.weight(.semibold))
                        let sub = onder(x)
                        if !sub.isEmpty {
                            Text(sub).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if x.medaille { Medaille(aantal: 1) }
                    Spacer()
                    if x.iets {
                        Text("\(x.pts)").font(.cijfer(.headline))
                        Text(x.pts == 1 ? "punt" : "punten").font(.caption).foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 4)
                .contentShape(.rect)
            }
            .buttonStyle(RijKnopStijl())
            if x.id != rondes.last?.id { Divider() }
        }
    }

    private func onder(_ x: PouleData.DeelnemerRonde) -> String {
        if !x.iets { return "Nog geen uitslagen" }
        return x.klaar ? "" : "Nog bezig"
    }
}

/// De voorspellingen van één deelnemer in één ronde naast de uitslagen (`predRoundModal`).
struct DeelnemerRondeScherm: View {
    @Environment(PouleData.self) private var data
    let p: String
    let r: Int

    var body: some View {
        let ms = data.wedstrijden(r)
        let getoond = ms.filter { Tijd.opSlot($0, nu: data.tik) }
        let verborgen = ms.count - getoond.count
        // met de live standen, net als in Ronde en Stand
        let live = data.rondeHeeftLive(r)
        let pts = data.rondePunten(r, p, live: true)
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(pts) \(pts == 1 ? "punt" : "punten")")
                            .font(.title2.weight(.bold))
                            .contentTransition(.numericText(value: Double(pts)))
                        if live {
                            Text("Inclusief de live standen, dus voorlopig.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if data.rondeWinnaars(r).contains(p) {
                        Medaille(aantal: 1)
                        Text("rondewinst").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Kaart {
                    if getoond.isEmpty {
                        Text("Nog geen begonnen wedstrijden.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(getoond) { m in
                        VoorspellingRegel(p: p, r: r, m: m)
                        if m.id != getoond.last?.id { Divider() }
                    }
                }
                if verborgen > 0 {
                    Text(verborgen == 1
                         ? "1 wedstrijd is nog niet begonnen; die voorspelling blijft geheim tot de aftrap."
                         : "\(verborgen) wedstrijden zijn nog niet begonnen; die voorspellingen blijven geheim tot de aftrap.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 20)
        }
        .pouleAchtergrond()
        .navigationTitle("\(data.naam(p)) · ronde \(r)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct VoorspellingRegel: View {
    @Environment(PouleData.self) private var data
    let p: String
    let r: Int
    let m: Wedstrijd

    var body: some View {
        let v = data.voorspelling(r, p)
        let (nu, live) = data.metLive(r, m)
        let c = data.punten(r, m, p)
        let ps = parseScore(v?.scores[m.id])
        let res = parseScore(nu.result)
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(kop)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ClubKnop(club: m.home, maat: 18).font(.subheadline)
                ClubKnop(club: m.away, maat: 18).font(.subheadline)
                Text(onder(ps, v, c, bekend: res != nil))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if live { LiveLabel() }
                Text(res.map { "\($0.0)–\($0.1)" } ?? "–")
                    .font(.title3.weight(.bold).monospacedDigit())
            }
            PuntenBol(uitkomst: c, live: live)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var kop: String {
        let t = Tijd.datumKort(m.date) + " · " + Tijd.klok(Tijd.aftrap(m))
        return m.isWvdD ? t + " · Wedstrijd van de Dag" : t
    }

    private func onder(_ ps: (Int, Int)?, _ v: Voorspelling?, _ c: PouleKern.Uitkomst?, bekend: Bool) -> String {
        var t = "Voorspeld " + (ps.map { "\($0.0)-\($0.1)" } ?? "–")
        if m.isWvdD, let v {
            let k = v.makers(m)
            if !k.h.isEmpty || !k.a.isEmpty { t += " · \(k.h.isEmpty ? "–" : k.h) / \(k.a.isEmpty ? "–" : k.a)" }
        }
        if let c {
            t += " · " + c.cat
            if c.bonus > 0 { t += " +\(c.bonus)" }
        } else if !bekend {
            t += " · nog geen uitslag"
        }
        return t
    }
}
