import SwiftUI
import WebKit

/// Wedstrijdverslag (`verslagModal` in de webapp): uitslag, tabbladen Verslag / Opstelling / Statistieken.
/// Verslag = tijdlijn (doelpunten, kaarten, wissels) met video's van Eyecons; Opstelling = een voetbalveld met
/// beide elftallen en de banken (`lineupView`); Statistieken van Flashscore (`statsView`).
/// Systeemvel (glas van het systeem); de inhoud is effen. Clubs en spelers zijn aan te tikken.
struct VerslagVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let r: Int
    let mid: String
    /// `-pouleVerslagTab opstelling|statistieken` (schermafbeeldingen).
    @State private var tab: Tab? = Tab(rawValue: UserDefaults.standard.string(forKey: "pouleVerslagTab") ?? "")

    enum Tab: String, Hashable { case verloop, opstelling, statistieken }

    var body: some View {
        let m = data.wedstrijden(r).first { $0.id == mid }
        PouleStapel {
            ScrollView {
                if let m {
                    inhoud(m)
                        .padding(.horizontal)
                        .padding(.bottom, 20)
                } else {
                    ContentUnavailableView("Wedstrijd niet gevonden", systemImage: "questionmark.circle")
                }
            }
            .pouleAchtergrond()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
        .task {
            data.volgSeizoen(PouleData.verslagId(r))
            data.volgSeizoen(PouleData.videoId(r))
            data.volgSeizoen(PouleData.statsId(r))
        }
    }

    /// Welk tabblad staat open (`vsTab`): zelf gekozen, anders vóór de aftrap de opstelling (als die er is), anders het verslag.
    private func gekozen(_ m: Wedstrijd, _ v: PouleData.Verslag?) -> Tab {
        let opSlot = Tijd.opSlot(m, nu: data.tik)
        switch tab {
        case .opstelling? where v?.opstelling != nil: return .opstelling
        case .statistieken? where opSlot: return .statistieken
        case .verloop?: return .verloop
        default: return v?.opstelling != nil && !opSlot ? .opstelling : .verloop
        }
    }

    @ViewBuilder
    private func inhoud(_ m: Wedstrijd) -> some View {
        let v = data.verslag(r, m)
        let vids = data.videos(r, m)
        let opSlot = Tijd.opSlot(m, nu: data.tik)
        let nu = gekozen(m, v)
        VStack(spacing: 14) {
            VerslagKop(r: r, m: m, v: v)
            if v?.opstelling != nil || opSlot {
                Picker("Onderdeel", selection: Binding(get: { nu }, set: { tab = $0 })) {
                    Text("Verslag").tag(Tab.verloop)
                    if v?.opstelling != nil { Text("Opstelling").tag(Tab.opstelling) }
                    if opSlot { Text("Statistieken").tag(Tab.statistieken) }
                }
                .pickerStyle(.segmented)
            }
            switch nu {
            case .opstelling:
                if let v, let o = v.opstelling {
                    VeldKaart(m: m, o: o, ev: v.gebeurtenissen)
                    BankKaart(club: m.home, o: o.h, ev: v.gebeurtenissen, kant: "h")
                    BankKaart(club: m.away, o: o.a, ev: v.gebeurtenissen, kant: "a")
                }
            case .statistieken:
                StatistiekenTab(m: m, staat: data.wedstrijdStats(r, m))
            case .verloop:
                if !vids.isEmpty { VideoKaart(videos: vids) }
                Verloop(m: m, v: v, opSlot: opSlot)
            }
            if nu != .statistieken {
                Text(bronTekst(v))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animation(.snappy(duration: 0.25), value: nu)
    }

    private func bronTekst(_ v: PouleData.Verslag?) -> String {
        guard let v else { return "Bron: VI.nl." }
        if v.live { return "Live: wordt elke minuut bijgewerkt. Na de wedstrijd komt het verslag van VI.nl. Bron: Flashscore." }
        if v.bron == "Flashscore" { return "VI.nl heeft geen verslag van deze wedstrijd, daarom komt dit van Flashscore." }
        return (v.staat == "bezig" ? "Wordt elk uur bijgewerkt. " : "") + "Bron: VI.nl."
    }
}

// MARK: - Kop

private struct VerslagKop: View {
    @Environment(\.vensters) private var vensters
    let r: Int
    let m: Wedstrijd
    let v: PouleData.Verslag?
    @ScaledMetric(relativeTo: .largeTitle) private var scoreMaat: CGFloat = 40

    var body: some View {
        let s = v?.score ?? parseScore(m.result)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if m.isWvdD { WvddTag() }
                Text("Ronde \(r) · " + Tijd.datumKort(m.date) + " · " + Tijd.klok(Tijd.aftrap(m)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .center, spacing: 8) {
                ploeg(m.home)
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(s.map { "\($0.0)" } ?? "–")
                        Text("–").font(.title.weight(.regular)).foregroundStyle(.secondary)
                        Text(s.map { "\($0.1)" } ?? "–")
                    }
                    .font(.system(size: scoreMaat, weight: .heavy, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    let st = statusTekst
                    if !st.isEmpty {
                        Text(st)
                            .font(.caption.weight(bezig ? .bold : .regular))
                            .foregroundStyle(bezig ? Color.red : Color.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .layoutPriority(1)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                ploeg(m.away)
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var bezig: Bool { v?.live == true || v?.staat == "bezig" }

    private func ploeg(_ club: String) -> some View {
        Button { vensters.club(club) } label: {
            VStack(spacing: 6) {
                ClubLogo(club: club, maat: 32)
                Text(club)
                    .font(.subheadline.weight(.bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opent de club")
    }

    private var statusTekst: String {
        guard let v else { return "" }
        switch v.staat {
        case "klaar": return "Afgelopen"
        case "rust": return "Rust"
        case "bezig": return v.live ? (v.minuut.isEmpty ? "Bezig" : "Bezig · " + v.minuut) : "Bezig"
        case "uitgesteld": return "Uitgesteld"
        case "gestaakt": return "Gestaakt"
        default: return ""
        }
    }
}

// MARK: - Verslag (tijdlijn)

private struct Verloop: View {
    let m: Wedstrijd
    let v: PouleData.Verslag?
    let opSlot: Bool

    var body: some View {
        let ev = v?.gebeurtenissen ?? []
        if ev.isEmpty {
            Text(leeg)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
        } else {
            VStack(spacing: 0) {
                let rijen = regels(ev)
                ForEach(Array(rijen.enumerated()), id: \.element.id) { i, x in
                    switch x.soort {
                    case .scheiding(let tekst):
                        Scheiding(tekst: tekst)
                    case .gebeurtenis(let e, let stand, let eerste):
                        GebeurtenisRegel(e: e, m: m, stand: stand, eerste: eerste)
                        if i + 1 < rijen.count, case .gebeurtenis = rijen[i + 1].soort, stand == nil {
                            Divider()
                        }
                    }
                }
            }
            .padding(12)
            .kaartStijl()
        }
    }

    private var leeg: String {
        guard let v else { return "Nog geen verslag. Vanaf de aftrap wordt dit elk uur bijgewerkt met de gegevens van VI.nl." }
        if v.live { return "Nog geen doelpunten of kaarten." }
        if v.staat == "bezig" { return "Nog geen doelpunten, kaarten of wissels." }
        if !opSlot { return "De wedstrijd is nog niet begonnen." }
        if v.staat == "gepland" { return "Nog geen verslag. Dit wordt elk uur bijgewerkt met de gegevens van VI.nl." }
        return "VI.nl heeft geen gebeurtenissen bij deze wedstrijd."
    }

    struct Regel: Identifiable {
        enum Soort { case scheiding(String), gebeurtenis(PouleData.Gebeurtenis, String?, Bool) }
        let id: String
        let soort: Soort
    }

    private func regels(_ ev: [PouleData.Gebeurtenis]) -> [Regel] {
        var uit: [Regel] = []
        var h = 0, a = 0
        var rust = false
        var eerste = Set<String>()
        for e in ev {
            if !rust && e.minuut >= 46 {
                rust = true
                let t = (v?.rust ?? "").isEmpty ? "Rust" : "Rust · " + (v?.rust ?? "")
                uit.append(Regel(id: "rust", soort: .scheiding(t)))
            }
            var stand: String?
            var isEerste = false
            if e.isDoelpunt {
                if e.voor == "h" { h += 1 } else { a += 1 }
                stand = "\(h)-\(a)"
                if m.isWvdD && !eerste.contains(e.voor) {
                    eerste.insert(e.voor)
                    isEerste = true
                }
            }
            uit.append(Regel(id: "e\(e.id)", soort: .gebeurtenis(e, stand, isEerste)))
        }
        if v?.staat == "klaar" {
            let s = v?.score
            let t = s.map { "Einde · \($0.0)-\($0.1)" } ?? "Einde"
            uit.append(Regel(id: "einde", soort: .scheiding(t)))
        }
        return uit
    }
}

/// "Rust · 1-0" als pilletje in het midden (`.vs-div`).
private struct Scheiding: View {
    let tekst: String

    var body: some View {
        Text(tekst)
            .font(.caption.weight(.bold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color.vlak, in: .capsule)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .padding(.bottom, 6)
    }
}

/// Eén gebeurtenis (`.vs-ev`): thuisploeg links, minuut (en stand) in het midden, uitploeg rechts.
private struct GebeurtenisRegel: View {
    @Environment(\.vensters) private var vensters
    let e: PouleData.Gebeurtenis
    let m: Wedstrijd
    let stand: String?
    let eerste: Bool

    var body: some View {
        let thuis = e.s != "a"
        HStack(alignment: .center, spacing: 0) {
            Group {
                if thuis {
                    HStack(spacing: 8) {
                        tekst(.trailing)
                        GebeurtenisIcoon(k: e.k)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
            VStack(spacing: 4) {
                Text(e.t)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .frame(minWidth: 44)
                    .background(Color.vlak, in: .capsule)
                if let stand {
                    Text(stand)
                        .font(.footnote.weight(.heavy).monospacedDigit())
                        .foregroundStyle(Color.poule)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1)
                        .background(Color.pouleZacht, in: .rect(cornerRadius: 6))
                }
            }
            .frame(width: 62)
            Group {
                if !thuis {
                    HStack(spacing: 8) {
                        GebeurtenisIcoon(k: e.k)
                        tekst(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, stand != nil ? 4 : 0)
        .background(stand != nil ? Color.poule.opacity(0.06) : .clear, in: .rect(cornerRadius: 12))
        .padding(.vertical, stand != nil ? 2 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(toegankelijk)
    }

    private var club: String { e.s == "a" ? m.away : m.home }

    private func tekst(_ uitlijning: HorizontalAlignment) -> some View {
        Button {
            if !e.p.isEmpty { vensters.speler(club, e.p) }
        } label: {
            VStack(alignment: uitlijning, spacing: 1) {
                Text(e.p.isEmpty ? "–" : e.p)
                    .font(.subheadline.weight(stand != nil ? .heavy : .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                if !onder.isEmpty || eerste {
                    HStack(spacing: 4) {
                        if !onder.isEmpty {
                            Text(onder).font(.caption).foregroundStyle(.secondary)
                        }
                        if eerste {
                            Text("1e goal")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .background(Color.poule, in: .capsule)
                        }
                    }
                }
            }
            .multilineTextAlignment(uitlijning == .trailing ? .trailing : .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(e.p.isEmpty)
    }

    /// Tekst onder de naam (`sub` in `verslagModal`): bij een wissel wie eruit ging.
    private var onder: String {
        switch e.k {
        case "goal": return e.x.isEmpty ? "" : "assist " + e.x
        case "pen": return "penalty"
        case "eigen": return "eigen doelpunt"
        case "mis": return "penalty gemist"
        case "geelrood": return "tweede gele kaart"
        case "rood": return "rode kaart"
        case "wissel": return e.x
        default: return ""
        }
    }

    private var toegankelijk: String {
        let soort: String
        switch e.k {
        case "goal": soort = "doelpunt"
        case "pen": soort = "doelpunt uit een penalty"
        case "eigen": soort = "eigen doelpunt"
        case "mis": soort = "penalty gemist"
        case "geel": soort = "gele kaart"
        case "rood": soort = "rode kaart"
        case "geelrood": soort = "tweede gele kaart"
        case "wissel": soort = "wissel, erin"
        default: soort = e.k
        }
        var t = "Minuut \(e.t), \(club), \(soort), \(e.p)"
        if !e.x.isEmpty { t += e.k == "wissel" ? ", eruit \(e.x)" : ", assist \(e.x)" }
        if let stand { t += ", stand \(stand)" }
        if eerste { t += ", eerste doelpunt" }
        return t
    }
}

/// Icoon per soort gebeurtenis (`VS_ICON` in de webapp).
struct GebeurtenisIcoon: View {
    let k: String

    var body: some View {
        Group {
            switch k {
            case "goal":
                Image(systemName: "soccerball").font(.system(size: 19))
            case "eigen":
                Image(systemName: "soccerball").font(.system(size: 19)).foregroundStyle(Color(red: 0.9, green: 0.28, blue: 0.30))
            case "pen":
                PenaltyIcoon()
            case "mis":
                PenaltyIcoon().foregroundStyle(Color(red: 0.9, green: 0.28, blue: 0.30))
            case "geel":
                Kaartje(kleur: .geelKaart)
            case "rood":
                Kaartje(kleur: .roodKaart)
            case "geelrood":
                HStack(spacing: -5) { Kaartje(kleur: .geelKaart); Kaartje(kleur: .roodKaart).rotationEffect(.degrees(10)) }
            case "wissel":
                WisselIcoon()
            default:
                Color.clear
            }
        }
        .frame(width: 24)
        .accessibilityHidden(true)
    }
}

/// Wissel: rood pijltje omlaag (eruit), groen pijltje omhoog (erin), zoals `VS_ICON.sub`.
struct WisselIcoon: View {
    var maat: CGFloat = 18

    var body: some View {
        HStack(spacing: maat * 0.08) {
            Image(systemName: "arrow.down").foregroundStyle(Color(red: 0.90, green: 0.28, blue: 0.30))
                .offset(y: -maat * 0.06)
            Image(systemName: "arrow.up").foregroundStyle(Color(red: 0.13, green: 0.64, blue: 0.35))
                .offset(y: maat * 0.06)
        }
        .font(.system(size: maat * 0.78, weight: .bold))
    }
}

/// Penalty: een doel met een bal erin.
private struct PenaltyIcoon: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            UnevenRoundedRectangle(topLeadingRadius: 1.5, topTrailingRadius: 1.5)
                .stroke(lineWidth: 1.6)
                .frame(width: 21, height: 16)
            Image(systemName: "soccerball")
                .font(.system(size: 11, weight: .semibold))
                .padding(.bottom, 1)
        }
        .frame(height: 20)
    }
}

extension Color {
    static let geelKaart = Color(red: 0xF5 / 255, green: 0xC5 / 255, blue: 0x18 / 255)
    static let roodKaart = Color(red: 0xE5 / 255, green: 0x48 / 255, blue: 0x4D / 255)
}

struct Kaartje: View {
    let kleur: Color
    var klein = false

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(kleur)
            .frame(width: klein ? 7 : 11, height: klein ? 10 : 15)
            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
    }
}

// MARK: - Opstelling op een veld (`lineupView`)

/// Wat deed een speler in deze wedstrijd (doelpunten, kaart, wissel)?
private struct Kenmerken {
    var goals = 0, geel = false, rood = false
    var eruit = "", erin = ""

    init(_ naam: String, _ kant: String, _ ev: [PouleData.Gebeurtenis]) {
        for e in ev where e.s == kant {
            let t = e.t.replacingOccurrences(of: "'", with: "")
            if (e.k == "goal" || e.k == "pen") && zelfdeNaam(e.p, naam) { goals += 1 }
            if e.k == "geel" && zelfdeNaam(e.p, naam) { geel = true }
            if (e.k == "rood" || e.k == "geelrood") && zelfdeNaam(e.p, naam) { rood = true }
            if e.k == "wissel" && zelfdeNaam(e.x, naam) { eruit = t }
            if e.k == "wissel" && zelfdeNaam(e.p, naam) { erin = t }
        }
    }
}

/// Spelers over de linies volgens het systeem (4231 → 4,2,3,1), keeper eerst (`lineupRows`).
func linies(_ o: PouleData.Opstelling) -> [[PouleData.Opstelling.Speler]] {
    let xi = o.basis
    guard let gk = xi.first(where: { $0.p == "K" }) ?? xi.first else { return [] }
    let rest = xi.filter { $0.n != gk.n }
    let delen = o.formatie.compactMap { $0.wholeNumberValue }.filter { $0 > 0 }
    if delen.reduce(0, +) != rest.count {
        let v = rest.filter { $0.p == "V" }, mi = rest.filter { $0.p == "M" }
        let a = rest.filter { $0.p != "V" && $0.p != "M" }
        return [[gk]] + [v, mi, a].filter { !$0.isEmpty }
    }
    var rijen = [[gk]]
    var i = 0
    for n in delen {
        rijen.append(Array(rest[i..<i + n]))
        i += n
    }
    return rijen
}

/// "Mitchel Michaelis" → "M. Michaelis".
func korteNaam(_ n: String) -> String {
    let w = n.split(separator: " ")
    guard w.count > 1, let eerste = w.first?.first else { return String(w.first ?? "") }
    return "\(eerste). " + w.dropFirst().joined(separator: " ")
}

private struct VeldKaart: View {
    let m: Wedstrijd
    let o: (h: PouleData.Opstelling, a: PouleData.Opstelling)
    let ev: [PouleData.Gebeurtenis]
    @Environment(\.colorScheme) private var schema

    var body: some View {
        VStack(spacing: 0) {
            label(m.home, o.h.formatie).padding(.bottom, 8)
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                ZStack(alignment: .topLeading) {
                    veld
                    VeldLijnen()
                        .stroke(Color.white.opacity(0.55), lineWidth: 1)
                        .padding(.horizontal, w * 0.02)
                        .padding(.vertical, h * 0.015)
                    spelers(o.h, kant: "h", boven: true, w: w, h: h)
                    spelers(o.a, kant: "a", boven: false, w: w, h: h)
                }
            }
            .aspectRatio(68 / 116, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 16))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Opstelling \(m.home) tegen \(m.away)")
            label(m.away, o.a.formatie).padding(.top, 8)
        }
        .padding(10)
        .kaartStijl()
    }

    private var veld: some View {
        let donker = schema == .dark
        return ZStack {
            LinearGradient(colors: donker ? [Color(red: 0x1F / 255, green: 0x6B / 255, blue: 0x45 / 255), Color(red: 0x18 / 255, green: 0x5A / 255, blue: 0x3A / 255)]
                                          : [Color(red: 0x3F / 255, green: 0xA6 / 255, blue: 0x6B / 255), Color(red: 0x2E / 255, green: 0x8F / 255, blue: 0x59 / 255)],
                           startPoint: .top, endPoint: .bottom)
            // gemaaide banen
            GeometryReader { g in
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { _ in
                        Color.white.opacity(donker ? 0.04 : 0.06).frame(height: g.size.height * 0.095)
                        Color.clear.frame(height: g.size.height * 0.095)
                    }
                }
            }
        }
    }

    private func label(_ club: String, _ f: String) -> some View {
        HStack(spacing: 6) {
            ClubKnop(club: club, maat: 20)
                .font(.subheadline.weight(.bold))
            Spacer(minLength: 4)
            if !f.isEmpty {
                Text(f.map(String.init).joined(separator: "-"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
    }

    private func spelers(_ op: PouleData.Opstelling, kant: String, boven: Bool, w: CGFloat, h: CGFloat) -> some View {
        let rijen = linies(op)
        let n = rijen.count
        let stap = (43.0 - 7.0) / Double(max(1, n - 1))
        let club = kant == "h" ? m.home : m.away
        return ForEach(Array(rijen.enumerated()), id: \.offset) { i, rij in
            let y = boven ? 7 + Double(i) * stap : 93 - Double(i) * stap
            let omgekeerd = Array(rij.reversed())
            ForEach(Array(omgekeerd.enumerated()), id: \.element.id) { j, s in
                let x = Double(j + 1) / Double(rij.count + 1) * 100
                let breed = min(26, 100 / Double(rij.count + 1) - 1)
                VeldSpeler(s: s, club: club, kant: kant, k: Kenmerken(s.n, kant, ev))
                    .frame(width: w * breed / 100)
                    .position(x: w * x / 100, y: h * y / 100)
            }
        }
    }
}

/// Lijnen van het veld (viewBox 68 × 105, net als in de webapp), uitgerekt over het hele vlak.
private struct VeldLijnen: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 68, sy = r.height / 105
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: r.minX + x * sx, y: r.minY + y * sy, width: w * sx, height: h * sy)
        }
        var p = Path()
        p.addRoundedRect(in: rect(1, 1, 66, 103), cornerSize: CGSize(width: 2 * sx, height: 2 * sy))
        p.move(to: CGPoint(x: r.minX + 1 * sx, y: r.minY + 52.5 * sy))
        p.addLine(to: CGPoint(x: r.minX + 67 * sx, y: r.minY + 52.5 * sy))
        p.addEllipse(in: rect(34 - 9.15, 52.5 - 9.15, 18.3, 18.3))
        p.addEllipse(in: rect(34 - 0.6, 52.5 - 0.6, 1.2, 1.2))
        p.addRect(rect(13.85, 1, 40.3, 16.5))
        p.addRect(rect(24.85, 1, 18.3, 5.5))
        p.addRect(rect(13.85, 87.5, 40.3, 16.5))
        p.addRect(rect(24.85, 98.5, 18.3, 5.5))
        return p
    }
}

private struct VeldSpeler: View {
    @Environment(\.vensters) private var vensters
    let s: PouleData.Opstelling.Speler
    let club: String
    let kant: String
    let k: Kenmerken

    var body: some View {
        Button { vensters.speler(club, s.n) } label: {
            VStack(spacing: 1) {
                Text(s.nr)
                    .font(.system(size: 12.5, weight: .heavy).monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background {
                        Circle().fill(kant == "h"
                            ? AnyShapeStyle(LinearGradient(colors: [Color.poule.mix(with: .white, by: 0.12), Color.poule], startPoint: .top, endPoint: .bottom))
                            : AnyShapeStyle(LinearGradient(colors: [Color(red: 0x3B / 255, green: 0x45 / 255, blue: 0x60 / 255), Color(red: 0x1C / 255, green: 0x22 / 255, blue: 0x35 / 255)], startPoint: .top, endPoint: .bottom)))
                    }
                    .overlay { Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2) }
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
                    // doelpunt en kaart rechtsboven, uitgewisseld rechtsonder
                    .overlay(alignment: .topTrailing) {
                        HStack(spacing: 2) {
                            if k.goals > 0 {
                                VeldBadge {
                                    Image(systemName: "soccerball").font(.system(size: 9, weight: .semibold))
                                    if k.goals > 1 { Text("\(k.goals)").font(.system(size: 7.5, weight: .heavy)).baselineOffset(3) }
                                }
                            }
                            if k.rood { VeldBadge { Kaartje(kleur: .roodKaart, klein: true).shadow(radius: 0) } }
                            else if k.geel { VeldBadge { Kaartje(kleur: .geelKaart, klein: true).shadow(radius: 0) } }
                        }
                        .fixedSize()
                        .offset(x: 18, y: -6)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if !k.eruit.isEmpty {
                            VeldBadge { Text("▼\(k.eruit)'").foregroundStyle(Color(red: 0.78, green: 0.16, blue: 0.16)) }
                                .fixedSize()
                                .offset(x: 22, y: 2)
                        }
                    }
                Text(korteNaam(s.n))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .truncationMode(.tail)
                    .padding(.horizontal, 5)
                    .background(Color.black.opacity(0.32), in: .rect(cornerRadius: 5))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(toegankelijk)
        .accessibilityHint("Opent de speler")
    }

    private var toegankelijk: String {
        var t = "\(s.nr), \(s.n)"
        if k.goals > 0 { t += ", \(k.goals) \(k.goals == 1 ? "doelpunt" : "doelpunten")" }
        if k.rood { t += ", rode kaart" } else if k.geel { t += ", gele kaart" }
        if !k.eruit.isEmpty { t += ", gewisseld in minuut \(k.eruit)" }
        return t
    }
}

/// Wit pilletje op het veld (`.lu-b`).
private struct VeldBadge<Inhoud: View>: View {
    @ViewBuilder let inhoud: Inhoud

    var body: some View {
        HStack(spacing: 1) { inhoud }
            .font(.system(size: 9.5, weight: .heavy).monospacedDigit())
            .foregroundStyle(Color(red: 0x14 / 255, green: 0x21 / 255, blue: 0x3A / 255))
            .padding(.horizontal, 3)
            .frame(height: 14)
            .background(Color.white.opacity(0.95), in: .capsule)
            .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
    }
}

/// "Bank <club>": wissels die erin kwamen eerst, op minuut (`bench`).
private struct BankKaart: View {
    @Environment(\.vensters) private var vensters
    let club: String
    let o: PouleData.Opstelling
    let ev: [PouleData.Gebeurtenis]
    let kant: String

    var body: some View {
        Kaart {
            Text("Bank \(club)").font(.title3.weight(.bold))
            if o.bank.isEmpty {
                Text("Geen bank bekend.").font(.subheadline).foregroundStyle(.secondary)
            }
            let rijen = o.bank.map { ($0, Kenmerken($0.n, kant, ev)) }
                .sorted { a, b in
                    let ia = !a.1.erin.isEmpty, ib = !b.1.erin.isEmpty
                    if ia != ib { return ia }
                    return PouleData.Gebeurtenis.minuut(a.1.erin) < PouleData.Gebeurtenis.minuut(b.1.erin)
                }
            ForEach(Array(rijen.enumerated()), id: \.element.0.id) { i, x in
                if i > 0 { Divider() }
                Button { vensters.speler(club, x.0.n) } label: {
                    HStack(spacing: 8) {
                        Text(x.0.nr)
                            .font(.subheadline.weight(.heavy).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 24)
                        Text(x.0.n)
                            .font(.subheadline.weight(x.1.erin.isEmpty ? .regular : .bold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !x.1.erin.isEmpty {
                            BankBadge { Text("▲\(x.1.erin)'").foregroundStyle(Color(red: 0.08, green: 0.48, blue: 0.26)) }
                        }
                        if x.1.goals > 0 {
                            BankBadge {
                                Image(systemName: "soccerball")
                                if x.1.goals > 1 { Text("\(x.1.goals)") }
                            }
                        }
                        if x.1.rood { BankBadge { Kaartje(kleur: .roodKaart, klein: true) } }
                        else if x.1.geel { BankBadge { Kaartje(kleur: .geelKaart, klein: true) } }
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 5)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct BankBadge<Inhoud: View>: View {
    @ViewBuilder let inhoud: Inhoud

    var body: some View {
        HStack(spacing: 2) { inhoud }
            .font(.caption.weight(.heavy).monospacedDigit())
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(Color.vlak, in: .capsule)
    }
}

// MARK: - Statistieken (`statsView`)

private struct StatistiekenTab: View {
    let m: Wedstrijd
    let staat: PouleData.StatsStaat

    var body: some View {
        switch staat {
        case .niet:
            leeg("Deze wedstrijd is niet gevonden bij Flashscore.")
            bron("")
        case .geen:
            leeg("Flashscore heeft (nog) geen statistieken van deze wedstrijd.")
            bron("")
        case .wacht(let bezig):
            leeg("De statistieken zijn er nog niet. " + (bezig ? "Tijdens de wedstrijd komen ze om de 5 minuten binnen." : "Ze worden elk uur bijgewerkt; kijk later nog eens."))
            bron("")
        case .ok(let groepen, let live, _, let bij):
            ForEach(Array(groepen.enumerated()), id: \.offset) { i, g in
                Kaart {
                    Text(g.titel).font(.title3.weight(.bold)).padding(.bottom, 2)
                    if i == 0 {
                        HStack {
                            ClubKnop(club: m.home, maat: 20)
                            Spacer(minLength: 12)
                            ClubKnop(club: m.away, maat: 20, logoRechts: true)
                        }
                        .font(.footnote.weight(.semibold))
                        .padding(.bottom, 4)
                    }
                    ForEach(Array(g.rijen.enumerated()), id: \.element.id) { j, x in
                        if j > 0 { Divider() }
                        StatRegel(x: x)
                    }
                }
            }
            bron((live ? "Live: wordt om de 5 minuten bijgewerkt. " : "") + (bij.isEmpty ? "" : bij + " "))
        }
    }

    private func leeg(_ t: String) -> some View {
        Text(t)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
    }

    private func bron(_ voor: String) -> some View {
        Text(voor + "Bron: Flashscore.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StatRegel: View {
    let x: PouleData.WedstrijdStat
    @Environment(\.accessibilityReduceMotion) private var minderBeweging
    @State private var zichtbaar = false

    var body: some View {
        let t = x.hv + x.av
        let hp = t > 0 ? x.hv / t : 0.5
        let hWint = x.hv > x.av, aWint = x.av > x.hv
        let schaal: Double = (zichtbaar || minderBeweging) ? 1 : 0
        VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                waarde(x.h, wint: hWint).frame(minWidth: 64, alignment: .leading)
                Text(x.label)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                waarde(x.a, wint: aWint).frame(minWidth: 64, alignment: .trailing)
            }
            HStack(spacing: 4) {
                balk(t > 0 ? hp * schaal : 0, wint: hWint, rechts: true)
                balk(t > 0 ? (1 - hp) * schaal : 0, wint: aWint, rechts: false)
            }
            .frame(height: 6)
            .animation(minderBeweging ? nil : .spring(duration: 0.45, bounce: 0.08), value: zichtbaar)
        }
        .padding(.vertical, 7)
        .onAppear { zichtbaar = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(x.label): \(x.h) tegen \(x.a)")
    }

    /// "24/53 (45%)" → 45% groot met 24/53 klein eronder; "0.44" → "0,44".
    @ViewBuilder
    private func waarde(_ v: String, wint: Bool) -> some View {
        let delen = v.wholeMatch(of: /(\d+)\/(\d+)\s*\((\d+)%\)/)
        VStack(alignment: .center, spacing: 0) {
            if let d = delen {
                Text("\(d.3)%").font(.cijfer(.callout))
                Text("\(d.1)/\(d.2)").font(.caption2).foregroundStyle(.secondary)
            } else {
                Text(v.replacing(/^(\d+)\.(\d+)$/) { "\($0.1),\($0.2)" })
                    .font(.cijfer(.callout))
            }
        }
        .foregroundStyle(wint ? Color.primary : Color.secondary)
    }

    private func balk(_ deel: Double, wint: Bool, rechts: Bool) -> some View {
        GeometryReader { g in
            ZStack(alignment: rechts ? .trailing : .leading) {
                Capsule().fill(Color.vlak)
                Capsule()
                    .fill(wint ? Color.poule : Color.secondary.opacity(0.55))
                    .frame(width: g.size.width * deel)
            }
        }
    }
}

private struct VideoKaart: View {
    let videos: [PouleData.Video]
    @State private var speelt: PouleData.Video?
    @Namespace private var zoom

    private var hoofd: PouleData.Video {
        videos.first { $0.soort == "samenvatting" && !$0.lang } ?? videos[0]
    }

    var body: some View {
        let h = hoofd
        let rest = videos.filter { $0.slug != h.slug }
        Kaart {
            Text("Video").font(.headline)
            Button { speelt = h } label: {
                ZStack {
                    // donkere reserve zolang er (nog) geen plaatje is
                    LinearGradient(colors: [Color(white: 0.28), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
                    AsyncImage(url: h.plaatje(720)) { fase in
                        if let beeld = fase.image { beeld.resizable().scaledToFill() }
                    }
                    // donkere laag zodat de afspeelknop op elk plaatje leesbaar blijft
                    LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .center, endPoint: .bottom)
                    Image(systemName: "play.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .glassEffect(.clear.interactive(), in: .circle)
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    if !h.duur.isEmpty {
                        Text(h.duur)
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(.black.opacity(0.6), in: .capsule)
                            .padding(8)
                    }
                }
                .clipShape(.rect(cornerRadius: 16))
                .contentShape(.rect(cornerRadius: 16))
                .matchedTransitionSource(id: h.slug, in: zoom)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(h.label) afspelen")
            VStack(alignment: .leading, spacing: 2) {
                Text(h.label).font(.subheadline.weight(.semibold))
                if !h.titel.isEmpty {
                    Text(h.titel).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            ForEach(rest) { v in
                Button { speelt = v } label: {
                    HStack(spacing: 10) {
                        AsyncImage(url: v.plaatje(320)) { fase in
                            if let beeld = fase.image { beeld.resizable().scaledToFill() } else { Color(white: 0.22) }
                        }
                        .frame(width: 96, height: 54)
                        .clipShape(.rect(cornerRadius: 8))
                        .overlay {
                            Image(systemName: "play.fill").font(.caption).foregroundStyle(.white)
                                .shadow(radius: 2)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(v.label).font(.subheadline.weight(.semibold))
                            if !v.titel.isEmpty {
                                Text(v.titel).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 4)
                        if !v.duur.isEmpty {
                            Text(v.duur).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(.rect)
                    .matchedTransitionSource(id: v.slug, in: zoom)
                }
                .buttonStyle(.plain)
            }
            Text("Video's van Eyecons. Eyecons kan vooraf reclame tonen.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .sheet(item: $speelt) { v in
            VideoSpeler(video: v).navigationTransition(.zoom(sourceID: v.slug, in: zoom))
        }
    }
}

/// Speelt een video van Eyecons af in de app (de ingesloten speler, zoals `playVideo` in de webapp).
private struct VideoSpeler: View {
    let video: PouleData.Video
    @Environment(\.dismiss) private var sluit

    var body: some View {
        NavigationStack {
            Group {
                if let url = video.embed {
                    WebView(url: url)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .frame(maxHeight: .infinity, alignment: .center)
                } else {
                    ContentUnavailableView("Video niet gevonden", systemImage: "film")
                }
            }
            .navigationTitle(video.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
                if let url = video.url {
                    ToolbarItem(placement: .topBarTrailing) {
                        Link(destination: url) { Label("Open bij Eyecons", systemImage: "safari") }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
