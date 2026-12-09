import SwiftUI

/// Wie en welke versie ("half" of "eind") van "Jouw seizoen".
struct SeizoenKeuze: Identifiable, Hashable {
    var id: String { "\(p)|\(soort)|\(tot)" }
    let p: String
    let soort: String
    let tot: Int
}

/// "Jouw seizoen" (`openWrapped`/`wrSlides` in de webapp): schermvullende verhalen die vanzelf verder gaan
/// (8 seconden), tikken = verder (links = terug), vasthouden = pauze. Eigen kleurvlakken, geen glas behalve de knoppen.
struct SeizoenVerhaal: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    @Environment(\.accessibilityReduceMotion) private var minderBeweging
    let keuze: SeizoenKeuze
    @State private var dias: [SeizoenDia] = []
    @State private var i = 0
    @State private var voortgang: Double = 0
    @State private var pauze = false

    static let duur: Double = 8

    var body: some View {
        ZStack {
            if dias.indices.contains(i) {
                let d = dias[i]
                LinearGradient(colors: [kleur(d.kleuren.0), kleur(d.kleuren.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.4), value: i)
                WoordPatroon(woord: d.woord, beweeg: !minderBeweging)
                    .ignoresSafeArea()
                    .id("p\(i)")
                SeizoenDiaInhoud(dia: d, keuze: keuze, accent: kleur(d.accent))
                    .id(i)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .padding(.horizontal, 24)
                    .padding(.top, 56)
                    .padding(.bottom, 24)
                if d.soort == .slot && d.d.plek <= 3 {
                    Confetti().ignoresSafeArea()
                }
            }
            // tikken: links terug, rechts verder; vasthouden: pauze (op het slotscherm blijft de Deel-knop vrij)
            if dias.indices.contains(i), dias[i].soort != .slot {
                HStack(spacing: 0) {
                    Color.clear.contentShape(.rect).onTapGesture { stap(-1) }
                        .frame(maxWidth: .infinity)
                    Color.clear.contentShape(.rect).onTapGesture { stap(1) }
                        .frame(maxWidth: .infinity)
                }
                .onLongPressGesture(minimumDuration: 0.25, maximumDistance: 30) {
                } onPressingChanged: { pauze = $0 }
                .accessibilityHidden(true)
            } else if dias.indices.contains(i) {
                HStack(spacing: 0) {
                    Color.clear.contentShape(.rect).onTapGesture { stap(-1) }
                        .frame(width: 64)
                    Spacer()
                }
                .accessibilityHidden(true)
            }
            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(dias.indices, id: \.self) { k in
                        GeometryReader { g in
                            Capsule().fill(.white.opacity(0.3))
                            Capsule().fill(.white)
                                .frame(width: g.size.width * (k < i ? 1 : (k == i ? voortgang : 0)))
                        }
                        .frame(height: 3)
                    }
                }
                HStack {
                    Spacer()
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .sensoryFeedback(.impact(weight: .light), trigger: i)
        .onAppear { if dias.isEmpty { dias = SeizoenDia.maak(data, keuze) } }
        .task { data.volgSeizoen(PouleData.prijzenId(keuze.soort)) }
        .task(id: i) { await loop() }
        .accessibilityAction(named: "Volgende") { stap(1) }
        .accessibilityAction(named: "Vorige") { stap(-1) }
    }

    private func stap(_ d: Int) {
        let n = i + d
        if n < 0 { voortgang = 0; return }
        if n >= dias.count { sluit(); return }
        withAnimation(.easeInOut(duration: 0.3)) { i = n }
        voortgang = 0
    }

    /// Vanzelf verder na 8 seconden; niet met VoiceOver en niet op het slotscherm.
    private func loop() async {
        voortgang = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            if pauze || UIAccessibility.isVoiceOverRunning { continue }
            if i == dias.count - 1 { voortgang = 1; return }
            voortgang += 0.05 / Self.duur
            if voortgang >= 1 { stap(1); return }
        }
    }

    private func kleur(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

/// Eén scherm van het verhaal (dezelfde kleuren en woorden als de webapp).
struct SeizoenDia: Identifiable {
    enum Soort { case welkom, punten, top3, exact, lieveling, clubs, geluk, maten, claude, slot }
    var id: Int { nr }
    let nr: Int
    let soort: Soort
    let kleuren: (UInt32, UInt32)
    let accent: UInt32
    let woord: String
    let d: PouleData.JouwSeizoen

    @MainActor
    static func maak(_ data: PouleData, _ k0: SeizoenKeuze) -> [SeizoenDia] {
        // tot = 0: de versie die er nu is
        let k = k0.tot > 0 ? k0 : SeizoenKeuze(p: k0.p, soort: k0.soort, tot: data.seizoenBeschikbaar()?.tot ?? data.seizoenHelft())
        let d = data.jouwSeizoen(k.p, tot: k.tot)
        var uit: [SeizoenDia] = []
        func voeg(_ s: Soort, _ a: UInt32, _ b: UInt32, _ acc: UInt32, _ w: String) {
            uit.append(SeizoenDia(nr: uit.count, soort: s, kleuren: (a, b), accent: acc, woord: w, d: d))
        }
        voeg(.welkom, 0x1d1b4b, 0x5b21b6, 0xc4f042, data.naam(k.p))
        voeg(.punten, 0x064e3b, 0x0f766e, 0xfde047, "punten")
        if !d.top3.isEmpty { voeg(.top3, 0x7c2d12, 0xbe123c, 0xfbbf24, "top 3") }
        voeg(.exact, 0x713f12, 0xa16207, 0xfff7ae, "raak")
        if let l = d.lieveling { voeg(.lieveling, 0x1e1b4b, 0x0369a1, 0x67e8f9, l.uitslag) }
        if let l = d.lief, d.hekel != nil { voeg(.clubs, 0x14532d, 0x7f1d1d, 0xbef264, l.club) }
        if let g = d.geluk {
            let woord = g.netto > 0 ? "geluk" : (g.netto < 0 ? "pech" : "quitte")
            if g.netto < 0 { voeg(.geluk, 0x1f2937, 0x7f1d1d, 0xfca5a5, woord) } else { voeg(.geluk, 0x052e16, 0x0e7490, 0x86efac, woord) }
        }
        if d.tweeling != nil || d.tegenpool != nil { voeg(.maten, 0x831843, 0x4c1d95, 0xf9a8d4, "jij & ik") }
        let c = data.seizoenClaude(k.p, soort: k.soort)
        if c.plaag != nil || c.compliment != nil { voeg(.claude, 0x3b0764, 0xc2410c, 0xfdba74, "gezegd") }
        voeg(.slot, 0x1d1b4b, 0xbe185d, 0xc4f042, data.seizoenTitel(k.p, tot: k.tot))
        return uit
    }
}

/// Achtergrond: een woord dat zich herhaalt en langzaam schuift.
/// Gebruikt `Color.clear.overlay` zodat het brede tekstpatroon nooit de ZStack breder maakt dan het scherm.
private struct WoordPatroon: View {
    let woord: String
    let beweeg: Bool
    @State private var schuif = false

    var body: some View {
        let rij = Array(repeating: woord.uppercased(), count: 8).joined(separator: " · ")
        Color.clear
            .overlay {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(0..<9, id: \.self) { k in
                        Text(rij + " · " + rij)
                            .font(.system(size: 44, weight: .black))
                            .lineLimit(1)
                            .fixedSize()
                            .offset(x: (k % 2 == 0 ? -1 : 1) * (schuif ? 120 : 0) - 200)
                    }
                }
                .foregroundStyle(.white.opacity(0.07))
                .rotationEffect(.degrees(-12))
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard beweeg else { return }
                withAnimation(.linear(duration: 16).repeatForever(autoreverses: true)) { schuif = true }
            }
    }
}

/// Getal dat optelt (`wrNum`), eventueel pas na een pauze ("raad eens").
private struct TelOp: View {
    let waarde: Int
    var teken = ""
    var vertraging: Double = 0
    var grootte: CGFloat = 96
    @State private var nu = 0

    var body: some View {
        Text("\(teken)\(nu)")
            .font(.system(size: grootte, weight: .black).monospacedDigit())
            .contentTransition(.numericText(value: Double(nu)))
            .task {
                try? await Task.sleep(for: .seconds(vertraging + 0.2))
                withAnimation(.easeOut(duration: 1.2)) { nu = abs(waarde) }
            }
            .accessibilityLabel("\(teken)\(abs(waarde))")
    }
}

/// Komt pas na 1,6 seconde tevoorschijn (het antwoord bij "raad eens").
private struct Onthul<Inhoud: View>: View {
    var vertraging: Double = 1.6
    @ViewBuilder let inhoud: Inhoud
    @State private var zicht = false

    var body: some View {
        inhoud
            .opacity(zicht ? 1 : 0)
            .offset(y: zicht ? 0 : 12)
            .task {
                try? await Task.sleep(for: .seconds(vertraging))
                withAnimation(.spring(duration: 0.5)) { zicht = true }
            }
    }
}

private struct SeizoenDiaInhoud: View {
    @Environment(PouleData.self) private var data
    let dia: SeizoenDia
    let keuze: SeizoenKeuze
    let accent: Color

    private var d: PouleData.JouwSeizoen { dia.d }
    private var N: Int { data.spelers.count }

    var body: some View {
        GeometryReader { g in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    Spacer(minLength: 0)
                    inhoud
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func oog(_ t: String) -> some View {
        Text(t.uppercased()).font(.subheadline.weight(.bold)).tracking(1.5).foregroundStyle(accent)
    }

    private func kop(_ t: String) -> some View {
        Text(t).font(.system(size: 34, weight: .heavy)).fixedSize(horizontal: false, vertical: true)
    }

    private func zin(_ t: String) -> some View {
        Text(t).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
    }

    private func klein(_ t: String) -> some View {
        Text(t).font(.subheadline).opacity(0.85).fixedSize(horizontal: false, vertical: true)
    }

    private func wedstrijd(_ m: Wedstrijd) -> String { "\(m.home) – \(m.away)" }

    @ViewBuilder
    private var inhoud: some View {
        switch dia.soort {
        case .welkom:
            Letter(speler: d.p, maat: 120)
            oog(PouleData.seizoenNaam[keuze.soort] ?? "Jouw seizoen")
            Text("\(Text(data.naam(d.p) + ",").font(.system(size: 40, weight: .black)))\n\(Text(keuze.soort == "half" ? "dit was jouw eerste seizoenshelft" : "dit was jouw seizoen").font(.system(size: 34, weight: .heavy)).foregroundStyle(accent))")
                .fixedSize(horizontal: false, vertical: true)
            klein("Tot en met ronde \(d.tot). Tik om verder te gaan, houd vast om te pauzeren.")
        case .punten:
            oog("Je punten")
            TelOp(waarde: d.pts, grootte: 110)
            Text("Goed voor \(Text("plek \(d.plek)").foregroundStyle(accent)) van \(N).").font(.title3.weight(.semibold))
            if d.pad.count > 1 {
                PlekLijn(pad: d.pad, aantal: N)
                    .frame(height: 120)
                klein("Zo ging je plek per ronde. De lijn bovenin is plek 1.")
            }
        case .top3:
            oog("Je beste rondes")
            kop("Jouw top \(d.top3.count)")
            let mx = max(1, d.top3.map(\.v).max() ?? 1)
            ForEach(Array(d.top3.enumerated()), id: \.offset) { k, x in
                HStack(spacing: 12) {
                    Text("\(k + 1)").font(.title.weight(.black)).foregroundStyle(accent).frame(width: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("Ronde \(x.r)").font(.headline)
                            if x.winst { Circle().fill(PuntenBol.goud).frame(width: 10, height: 10).accessibilityLabel("rondewinst") }
                        }
                        GeometryReader { g in
                            Capsule().fill(accent).frame(width: g.size.width * CGFloat(x.v) / CGFloat(mx))
                        }
                        .frame(height: 8)
                    }
                    Text("\(x.v)").font(.title2.weight(.black).monospacedDigit())
                }
            }
            klein(d.winsten > 0 ? "Je won \(d.winsten) \(d.winsten == 1 ? "ronde" : "rondes"). Het gouden bolletje = rondewinst." : "Een rondewinst zat er nog niet in.")
        case .exact:
            oog("Raad eens…")
            kop("Hoe vaak had jij de exacte uitslag?")
            Onthul {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        TelOp(waarde: d.exact, vertraging: 1.6)
                        Text("keer").font(.title2.weight(.bold))
                    }
                    if let t = d.mooiste {
                        let ook = t.ook == 0 ? "Alleen jij had hem!" : (t.ook == 1 ? "Eén ander had hem ook." : "\(t.ook) anderen hadden hem ook.")
                        Text("Mooiste: \(Text("\(wedstrijd(t.m)) \(t.uitslag.0)-\(t.uitslag.1)").foregroundStyle(accent)) in ronde \(t.r). \(ook)")
                            .font(.title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        zin("Volgende keer beter!")
                    }
                }
            }
        case .lieveling:
            if let l = d.lieveling {
                oog("Je lievelingsuitslag")
                Text(l.uitslag).font(.system(size: 130, weight: .black)).foregroundStyle(accent)
                    .minimumScaleFactor(0.5).lineLimit(1)
                Text("Je voorspelde hem \(Text("\(l.n) keer").foregroundStyle(accent)).").font(.title3.weight(.semibold))
                klein(l.raak > 0 ? "\(l.raak) keer werd het ook echt \(l.uitslag)." : "Het werd nog nooit \(l.uitslag). Volhouden!")
            }
        case .clubs:
            if let lief = d.lief, let hekel = d.hekel {
                oog("Lieveling en hoofdpijn")
                HStack(alignment: .top, spacing: 12) {
                    clubVak("Lieveling", lief).rotationEffect(.degrees(-3))
                    clubVak("Hoofdpijn", hekel).rotationEffect(.degrees(3))
                }
                klein("Gemiddeld over de wedstrijden van die club (minstens 3).")
            }
        case .geluk:
            if let g = d.geluk {
                let teken = g.netto > 0 ? "+" : (g.netto < 0 ? "−" : "")
                oog("Geluk of pech?")
                kop("Late goals, eigen doelpunten en strafschoppen leverden jou…")
                Onthul {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .lastTextBaseline, spacing: 8) {
                            TelOp(waarde: g.netto, teken: teken, vertraging: 1.6)
                            Text("punten").font(.title2.weight(.bold))
                        }
                        zin(g.netto > 0 ? "Gelukzak!" : (g.netto < 0 ? "Pech! Het zat je niet mee." : "Geluk en pech hielden elkaar precies in evenwicht."))
                        if let b = g.groot {
                            klein("Grootste moment: \(wedstrijd(b.m)) in ronde \(b.r) (\(metTeken(b.netto))).")
                        }
                    }
                }
            }
        case .maten:
            oog("Jij en de anderen")
            if let t = d.tweeling {
                maat("Tweelingziel", t, "\(t.zelfde) keer precies dezelfde voorspelling")
            }
            if let o = d.tegenpool {
                maat("Tegenpool", o, "in \(Int((Double(o.anders) / Double(max(1, o.n)) * 100).rounded()))% van de wedstrijden een andere uitkomst")
            }
        case .claude:
            let c = data.seizoenClaude(d.p, soort: keuze.soort)
            oog("Over jouw seizoen")
            kop("Uit de terugblikken en voorbeschouwingen")
            if let x = c.plaag { citaat("🔥 Leukste plaagstoot", x, licht: false).rotationEffect(.degrees(-2)) }
            if let x = c.compliment { citaat("💛 Mooiste compliment", x, licht: true).rotationEffect(.degrees(2)) }
        case .slot:
            SeizoenSlot(d: d, soort: keuze.soort, titel: dia.woord, accent: accent)
        }
    }

    private func clubVak(_ label: String, _ c: PouleData.ClubGem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(.caption.weight(.bold)).foregroundStyle(accent)
            Text(c.club).font(.headline).fixedSize(horizontal: false, vertical: true)
            Text("\(String(format: "%.1f", c.gem).replacingOccurrences(of: ".", with: ",")) punten per wedstrijd").font(.subheadline)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.14), in: .rect(cornerRadius: 18))
    }

    private func maat(_ label: String, _ m: PouleData.Maat, _ tekst: String) -> some View {
        HStack(spacing: 14) {
            HStack(spacing: -12) {
                Letter(speler: d.p, maat: 52)
                Letter(speler: m.q, maat: 52)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(label.uppercased()).font(.caption.weight(.bold)).foregroundStyle(accent)
                Text(m.q == data.ik ? "Jij" : data.naam(m.q)).font(.title3.weight(.heavy))
                Text(tekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.14), in: .rect(cornerRadius: 18))
    }

    private func citaat(_ label: String, _ c: PouleData.Citaat, licht: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption.weight(.bold))
            Text("“\(c.t)”").font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Text("\(c.bron == "voorbeschouwing" ? "Voorbeschouwing" : "Terugblik") ronde \(c.r)").font(.caption).opacity(0.75)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(licht ? Color.black : Color.white)
        .background(licht ? Color.white.opacity(0.92) : Color.black.opacity(0.3), in: .rect(cornerRadius: 18))
    }
}

/// Lijntje met je plek per ronde (1 = boven), tekent zichzelf.
private struct PlekLijn: View {
    let pad: [Int]
    let aantal: Int
    @State private var deel: CGFloat = 0

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let x: (Int) -> CGFloat = { CGFloat($0) * (w - 20) / CGFloat(max(1, pad.count - 1)) + 10 }
            let y: (Int) -> CGFloat = { CGFloat($0 - 1) * (h - 24) / CGFloat(max(1, aantal - 1)) + 12 }
            ZStack {
                Path { p in p.move(to: CGPoint(x: 10, y: 12)); p.addLine(to: CGPoint(x: w - 10, y: 12)) }
                    .stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                Path { p in
                    for (k, r) in pad.enumerated() {
                        let pt = CGPoint(x: x(k), y: y(r))
                        if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                }
                .trim(from: 0, to: deel)
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                Circle().fill(.white).frame(width: 16, height: 16)
                    .position(x: x(pad.count - 1), y: y(pad.last ?? 1))
                    .opacity(deel >= 1 ? 1 : 0)
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.4)) { deel = 1 } }
        .accessibilityElement()
        .accessibilityLabel("Plek per ronde: " + pad.map(String.init).joined(separator: ", "))
    }
}

/// Slotscherm: titel, de vier cijfers, de zin van Claude en delen als plaatje (`wrCanvas`).
private struct SeizoenSlot: View {
    @Environment(PouleData.self) private var data
    let d: PouleData.JouwSeizoen
    let soort: String
    let titel: String
    let accent: Color
    @State private var plaatje: Image?

    var body: some View {
        let zin = data.seizoenZin(d.p, soort: soort)
        VStack(alignment: .leading, spacing: 18) {
            Text((PouleData.seizoenNaam[soort] ?? "Jouw seizoen").uppercased())
                .font(.subheadline.weight(.bold)).tracking(1.5).foregroundStyle(accent)
            SeizoenSamenvatting(d: d, titel: titel, zin: zin, accent: accent)
            if let plaatje {
                ShareLink(item: plaatje, preview: SharePreview(PouleData.seizoenNaam[soort] ?? "Jouw seizoen", image: plaatje)) {
                    Label("Delen", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
            }
        }
        .task { maakPlaatje(zin) }
    }

    private func maakPlaatje(_ zin: String) {
        let kaart = SeizoenSamenvatting(d: d, titel: titel, zin: zin, accent: accent)
            .padding(28)
            .frame(width: 400)
            .background(LinearGradient(colors: [Color(red: 0.11, green: 0.11, blue: 0.29), Color(red: 0.75, green: 0.09, blue: 0.36)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing))
            .foregroundStyle(.white)
            .environment(data)
        let r = ImageRenderer(content: kaart)
        r.scale = 3
        if let ui = r.uiImage { plaatje = Image(uiImage: ui) }
    }
}

private struct SeizoenSamenvatting: View {
    @Environment(PouleData.self) private var data
    let d: PouleData.JouwSeizoen
    let titel: String
    let zin: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Letter(speler: d.p, maat: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(data.naam(d.p)).font(.title2.weight(.heavy))
                    Text(titel).font(.headline).foregroundStyle(accent)
                }
            }
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    cijfer("\(d.pts)", "punten")
                    cijfer("\(d.plek)e", "plek")
                }
                GridRow {
                    cijfer("\(d.exact)", "exact")
                    cijfer("\(d.beste?.v ?? 0)", "beste ronde")
                }
            }
            if !zin.isEmpty {
                Text("“\(zin)”").font(.body.weight(.semibold)).italic().fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .background(.white.opacity(0.14), in: .rect(cornerRadius: 22))
    }

    private func cijfer(_ v: String, _ onder: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.system(size: 34, weight: .black).monospacedDigit())
            Text(onder).font(.subheadline).opacity(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Confetti voor de top 3 (niet bij "minder beweging").
private struct Confetti: View {
    @Environment(\.accessibilityReduceMotion) private var minderBeweging
    @State private var val = false
    private let stukjes: [(x: CGFloat, kleur: Color, draai: Double, vertraging: Double)] = (0..<36).map { k in
        let kleuren: [Color] = [.yellow, .pink, .green, .orange, .cyan, .white]
        return (CGFloat((k * 37) % 100) / 100, kleuren[k % kleuren.count], Double((k * 53) % 360), Double(k % 9) * 0.08)
    }

    var body: some View {
        if !minderBeweging {
            GeometryReader { g in
                ForEach(Array(stukjes.enumerated()), id: \.offset) { _, s in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(s.kleur)
                        .frame(width: 8, height: 14)
                        .rotationEffect(.degrees(val ? s.draai + 540 : s.draai))
                        .position(x: s.x * g.size.width, y: val ? g.size.height + 40 : -40)
                        .animation(.easeIn(duration: 2.6).delay(s.vertraging), value: val)
                }
                .frame(width: g.size.width, height: g.size.height)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { val = true }
        }
    }
}

/// Kaart op Thuis (`homeWrapped`): opvallende maar smaakvolle verhaal-kaart met kleurverloop.
struct SeizoenKaart: View {
    @Environment(PouleData.self) private var data
    @Environment(Navigatie.self) private var nav
    let soort: String
    let tot: Int

    private var verloop: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.14, green: 0.12, blue: 0.34),
                Color(red: 0.36, green: 0.15, blue: 0.68),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        Button {
            nav.seizoen = SeizoenKeuze(p: data.ik, soort: soort, tot: tot)
        } label: {
            HStack(spacing: 14) {
                Letter(speler: data.ik, maat: 48)
                    .overlay {
                        Circle().strokeBorder(.white.opacity(0.35), lineWidth: 2)
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Label(soort == "eind" ? "Het seizoen zit erop" : "Halverwege het seizoen", systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(red: 0.77, green: 0.94, blue: 0.26))
                    Text(PouleData.seizoenNaam[soort] ?? "Jouw seizoen")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Je punten, je beste ronde, je geluk en je tweelingziel in de poule.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.84))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(verloop, in: .rect(cornerRadius: KaartHoek.buiten, style: .continuous))
            .contentShape(.rect(cornerRadius: KaartHoek.buiten, style: .continuous))
            .environment(\.colorScheme, .dark)
        }
        .buttonStyle(RijKnopStijl(metVlak: false))
    }
}
