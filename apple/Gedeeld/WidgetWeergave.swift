import SwiftUI
import WidgetKit

// Hoe de widgets eruitzien. Staat in de gedeelde map, zodat de app ze in de proefmodus ook kan tekenen
// (schermafbeeldingen in de simulator: `-pouleWidgets YES`). Effen inhoud, geen glas: een widget is inhoud.

// MARK: - Volgende ronde

/// "Ronde 10 · sluit over 2 dagen · jij 6 van 9 · 3 van 8 klaar"
struct RondeWidgetWeergave: View {
    let m: WidgetMoment
    let familie: WidgetFamily
    var nu: Date = .now

    var body: some View {
        let accent = Color.widgetAccent(m)
        switch familie {
        case .accessoryCircular:
            if let r = m.ronde {
                Gauge(value: Double(m.ikIngevuld), in: 0...Double(max(m.ikTotaal, 1))) {
                    Text("R\(r)")
                } currentValueLabel: {
                    if m.ikKlaar { Image(systemName: "checkmark") } else { Text("\(m.ikIngevuld)") }
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            } else {
                Image(systemName: "soccerball")
            }
        case .accessoryInline:
            if let r = m.ronde, let slot = slotDatum {
                Text("Ronde \(r) sluit \(slot, style: .relative)")
            } else {
                Text("Geen ronde open")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                if let r = m.ronde {
                    Text("Ronde \(r)").font(.headline).widgetAccentable()
                    if let slot = slotDatum {
                        Text("op slot \(slot, style: .relative)").font(.caption)
                    }
                    Text(m.ikKlaar ? "Jij bent klaar · \(m.klaar)/\(m.deelnemers)" : "Jij \(m.ikIngevuld)/\(m.ikTotaal) · \(m.klaar)/\(m.deelnemers) klaar")
                        .font(.caption)
                } else {
                    Text("Poule").font(.headline)
                    Text("Geen ronde open").font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            VStack(alignment: .leading, spacing: 6) {
                kop(accent)
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 16) {
                    voortgang(accent)
                    Spacer(minLength: 0)
                    klaarRegel
                }
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                kop(accent)
                Spacer(minLength: 0)
                voortgang(accent)
                klaarRegel
            }
        }
    }

    private var slotDatum: Date? {
        guard let s = m.slot else { return nil }
        let d = Date(timeIntervalSince1970: s)
        return d > nu ? d : nil
    }

    @ViewBuilder
    private func kop(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("VOLGENDE RONDE")
                .font(.caption2.weight(.bold))
                .foregroundStyle(accent)
            if let r = m.ronde {
                Text("Ronde \(r)")
                    .font(.title2.weight(.bold))
                if let slot = slotDatum {
                    Text("Op slot \(slot, style: .relative)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            } else {
                Text("Geen ronde open")
                    .font(.headline)
            }
        }
    }

    @ViewBuilder
    private func voortgang(_ accent: Color) -> some View {
        if m.ronde != nil {
            if m.ikKlaar {
                Label("Alles ingevuld", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Jij: \(m.ikIngevuld) van \(m.ikTotaal)")
                        .font(.caption.weight(.semibold))
                    ProgressView(value: Double(m.ikIngevuld), total: Double(max(m.ikTotaal, 1)))
                        .tint(accent)
                }
            }
        }
    }

    @ViewBuilder
    private var klaarRegel: some View {
        if m.ronde != nil {
            Text("\(m.klaar) van \(m.deelnemers) klaar")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Jouw stand

struct StandWidgetWeergave: View {
    let m: WidgetMoment
    let familie: WidgetFamily
    var nu: Date = .now

    /// Er is na deze stand weer gespeeld terwijl de app dicht was.
    private var oud: Bool { m.standOudVanaf.map { $0 <= nu } ?? false }
    private var live: Bool { m.standLive && !oud }

    var body: some View {
        let accent = Color.widgetAccent(m)
        switch familie {
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text(m.plek.map { "\($0)e" } ?? "–").font(.title3.weight(.bold))
                Text("plek").font(.caption2)
            }
            .widgetAccentable()
        case .accessoryInline:
            Text(m.plek.map { "Poule: \($0)e met \(m.punten ?? 0) punten" } ?? "Poule: nog geen stand")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(live ? "Stand (live)" : "Stand").font(.headline).widgetAccentable()
                Text(m.plek.map { "\($0)e · \(m.punten ?? 0) punten" } ?? "Nog geen stand").font(.caption)
                Text(onderTekst).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text(live ? "STAND · LIVE" : "JOUW STAND")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(accent)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(m.plek.map(String.init) ?? "–")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("e").font(.title3.weight(.bold))
                }
                Text("\(m.punten ?? 0) punten")
                    .font(.subheadline.weight(.semibold))
                Text(onderTekst)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var onderTekst: String {
        guard oud, m.plek != nil else { return achterTekst }
        return "Stand van " + LiveWedstrijd.dagUur.string(from: Date(timeIntervalSince1970: m.bijgewerkt))
    }

    private var achterTekst: String {
        guard let a = m.achter, m.plek != nil else { return "" }
        if a == 0 { return "Koploper" }
        return "\(a) achter \(m.koploper ?? "de koploper")"
    }
}

// MARK: - Live wedstrijd

/// De Wedstrijd van de Dag (of een wedstrijd die nu bezig is): stand, klok, jouw voorspelling en punten.
struct LiveWidgetWeergave: View {
    let m: WidgetMoment
    let familie: WidgetFamily

    var body: some View {
        let accent = Color.widgetAccent(m)
        if let w = m.wedstrijd {
            switch familie {
            case .accessoryCircular:
                VStack(spacing: 0) {
                    Text(w.standTekst).font(.headline.monospacedDigit())
                    LiveKlok(w: w).font(.caption2)
                }
                .widgetAccentable()
            case .accessoryInline:
                Text("\(w.h) \(w.standTekst) \(w.a)")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    HStack {
                        Text(w.standTekst).font(.headline.monospacedDigit()).widgetAccentable()
                        LiveKlok(w: w).font(.caption)
                    }
                    Text("\(w.h) – \(w.a)").font(.caption).lineLimit(1)
                    if let v = w.v { Text("Jij: \(v)" + (w.p.map { " · \($0) pt" } ?? "")).font(.caption) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium:
                VStack(alignment: .leading, spacing: 8) {
                    kopRegel(w, accent)
                    Spacer(minLength: 0)
                    HStack(alignment: .center, spacing: 10) {
                        Text(w.h).font(.subheadline.weight(.semibold)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                        Text(w.standTekst)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .fixedSize()
                        Text(w.a).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    Spacer(minLength: 0)
                    jouwRegel(w, accent)
                }
            default:
                VStack(alignment: .leading, spacing: 4) {
                    kopRegel(w, accent)
                    Spacer(minLength: 0)
                    Text(w.h).font(.caption.weight(.semibold)).lineLimit(1)
                    Text(w.a).font(.caption.weight(.semibold)).lineLimit(1)
                    Text(w.standTekst)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    jouwRegel(w, accent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: 4) {
                Image(systemName: "soccerball").font(.title2).foregroundStyle(accent)
                Text("Geen wedstrijd").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func kopRegel(_ w: LiveWedstrijd, _ accent: Color) -> some View {
        HStack(spacing: 6) {
            Text(w.wvdd ? "WEDSTRIJD VAN DE DAG" : "LIVE")
                .font(.caption2.weight(.bold))
                .foregroundStyle(accent)
                .lineLimit(1)
            Spacer(minLength: 0)
            if w.bezig && !w.rust {
                Circle().fill(.red).frame(width: 6, height: 6)
            }
            LiveKlok(w: w)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(w.bezig ? .red : .secondary)
        }
    }

    @ViewBuilder
    private func jouwRegel(_ w: LiveWedstrijd, _ accent: Color) -> some View {
        if let v = w.v {
            HStack(spacing: 4) {
                Text("Jij: \(v)").font(.caption)
                if let p = w.p, w.s != nil {
                    Text("\(p) pt")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(p >= 10 ? Color.orange : p > 0 ? accent : .secondary)
                }
            }
        } else if w.st == 1 {
            Text("Nog niet ingevuld").font(.caption).foregroundStyle(.orange)
        }
    }
}

/// Klok die vanzelf doorloopt tijdens een helft ("67:12"), anders de status ("Rust", "za 14:30").
struct LiveKlok: View {
    let w: LiveWedstrijd

    var body: some View {
        if let start = w.klokStart {
            Text(timerInterval: start...start.addingTimeInterval(3 * 3600), countsDown: false, showsHours: false)
                .monospacedDigit()
        } else {
            Text(w.statusTekst)
        }
    }
}

// MARK: - Live Activity (vergrendelscherm)

#if canImport(ActivityKit)
/// Rondje met beginletters van een club (geen netwerk, geen logo's: dit moet op het vergrendelscherm werken).
struct LiveRondje: View {
    let club: String
    var maat: CGFloat = 22

    var body: some View {
        Text(clubBeginletters(club))
            .font(.system(size: maat * 0.38, weight: .bold))
            .foregroundStyle(.white)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .frame(width: maat, height: maat)
            .background(.white.opacity(0.14), in: .circle)
            .accessibilityHidden(true)
    }
}

/// Puntenchipje van een wedstrijd: "–" zonder voorspelling, niets zolang er geen stand is, anders "+5".
struct LivePuntenChip: View {
    let w: LiveWedstrijd
    let accent: Color
    var klein = false

    var body: some View {
        if w.v == nil {
            chip("–", voor: .secondary, achter: .white.opacity(0.10))
        } else if w.s != nil, let p = w.p {
            if p >= 10 {
                chip("+\(p)", voor: .black, achter: .orange)
            } else if p > 0 {
                chip("+\(p)", voor: accent, achter: accent.opacity(0.22))
            } else {
                chip("+0", voor: .secondary, achter: .white.opacity(0.10))
            }
        }
    }

    private func chip(_ t: String, voor: Color, achter: Color) -> some View {
        Text(t)
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(voor)
            .padding(.horizontal, 6)
            .padding(.vertical, klein ? 1 : 2)
            .background(achter, in: .capsule)
    }
}

/// Klok of status van een wedstrijd, kleur erbij: bezig rood, rust oranje, de rest grijs.
struct LiveStatus: View {
    let w: LiveWedstrijd

    var body: some View {
        if w.rust {
            Text("Rust").foregroundStyle(.orange)
        } else if w.bezig {
            HStack(spacing: 3) {
                Circle().fill(.red).frame(width: 6, height: 6)
                LiveKlok(w: w)
            }
            .foregroundStyle(.red)
        } else {
            Text(w.statusTekst).foregroundStyle(.secondary)
        }
    }
}

/// Vergrendelscherm-weergave van de Live Activity (ook gebruikt als voorbeeld in de app).
struct RondeLiveVergrendel: View {
    let ronde: Int
    let staat: RondeLiveAttributes.ContentState
    var accent: Color = .blue

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            kop
            if let h = staat.hoofd {
                scorebord(h)
                overigeRij
            } else {
                Text("Geen wedstrijden meer vandaag")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: Kop

    private var kop: some View {
        HStack(spacing: 10) {
            Image(systemName: "soccerball")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(accent.gradient, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text("Ronde \(ronde)").font(.subheadline.weight(.bold))
                ondertitel
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(staat.pt)")
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                        .contentTransition(.numericText())
                    Text("pt").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                }
                if staat.pl == 1 {
                    Label("Koploper ronde", systemImage: "crown.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .labelStyle(KroonLabel())
                } else {
                    Text(staat.plekTekst)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    @ViewBuilder
    private var ondertitel: some View {
        if staat.aantalBezig > 0 {
            HStack(spacing: 4) {
                Circle().fill(.red).frame(width: 6, height: 6)
                Text("\(staat.aantalBezig) live")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        } else if let uur = staat.volgendUur {
            Text("Volgende om \(uur)").font(.caption2).foregroundStyle(.secondary)
        } else {
            Text("Alles gespeeld").font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Scorebord

    private func scorebord(_ w: LiveWedstrijd) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 6) {
                LiveRondje(club: w.h, maat: 22)
                Text(w.h)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if w.s != nil {
                    Text(w.standTekst)
                        .font(.system(.title3, design: .rounded).weight(.bold).monospacedDigit())
                        .contentTransition(.numericText())
                } else {
                    Text(w.standTekst)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(w.a)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                LiveRondje(club: w.a, maat: 22)
            }
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Text(w.v.map { "Jij \($0)" } ?? "Niet ingevuld").foregroundStyle(.secondary)
                    if w.wvdd {
                        Image(systemName: "star.fill").foregroundStyle(.yellow)
                        Text("WvdD").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LiveStatus(w: w)
                LivePuntenChip(w: w, accent: accent)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption2.monospacedDigit())
            .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: 14))
    }

    // MARK: Overige wedstrijden

    @ViewBuilder
    private var overigeRij: some View {
        let rest = staat.overige
        if !rest.isEmpty {
            let toon = rest.count > 3 ? Array(rest.prefix(2)) : rest
            HStack(spacing: 6) {
                ForEach(toon) { w in miniKaart(w) }
                if rest.count > 3 {
                    Text("+\(rest.count - 2) meer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .padding(.horizontal, 6)
                        .background(.white.opacity(0.06), in: .rect(cornerRadius: 10))
                }
            }
        }
    }

    private func miniKaart(_ w: LiveWedstrijd) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 3) {
                Text(clubBeginletters(w.h)).font(.caption2).foregroundStyle(.secondary)
                Text(w.standTekst).font(.caption.weight(.bold).monospacedDigit())
                Text(clubBeginletters(w.a)).font(.caption2).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Group {
                if w.bezig {
                    HStack(spacing: 3) {
                        Circle().fill(.red).frame(width: 5, height: 5)
                        LiveKlok(w: w)
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.red)
                } else {
                    LivePuntenChip(w: w, accent: accent, klein: true)
                }
            }
            .frame(minHeight: 15)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 10))
    }
}

/// Label met een geel kroontje.
private struct KroonLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.foregroundStyle(.yellow)
            configuration.title
        }
    }
}

// MARK: - Dynamic Island

/// Uitgeklapt, links: thuisploeg.
struct LiveEilandLinks: View {
    let staat: RondeLiveAttributes.ContentState

    var body: some View {
        if let h = staat.hoofd {
            VStack(spacing: 2) {
                LiveRondje(club: h.h, maat: 28)
                Text(h.h).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}

/// Uitgeklapt, rechts: uitploeg.
struct LiveEilandRechts: View {
    let staat: RondeLiveAttributes.ContentState

    var body: some View {
        if let h = staat.hoofd {
            VStack(spacing: 2) {
                LiveRondje(club: h.a, maat: 28)
                Text(h.a).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}

/// Uitgeklapt, midden: de stand groot met klok of status eronder (zonder wedstrijd: de ronde).
struct LiveEilandMidden: View {
    let ronde: Int
    let staat: RondeLiveAttributes.ContentState

    var body: some View {
        if let h = staat.hoofd {
            VStack(spacing: 1) {
                Text(h.standTekst)
                    .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
                LiveStatus(w: h).font(.caption2.monospacedDigit())
            }
        } else {
            Text("Ronde \(ronde)").font(.headline)
        }
    }
}

/// Uitgeklapt, onderaan: jouw voorspelling en punten, en de punten en plek in de ronde.
struct LiveEilandOnder: View {
    let staat: RondeLiveAttributes.ContentState
    var accent: Color = .blue

    var body: some View {
        HStack(spacing: 6) {
            if let h = staat.hoofd {
                Text(h.v.map { "Jij \($0)" } ?? "Niet ingevuld")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LivePuntenChip(w: h, accent: accent)
            }
            Spacer(minLength: 4)
            Text("\(staat.pt) pt")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(accent)
                .contentTransition(.numericText())
            if staat.hoofd != nil {
                Text("· \(staat.plekKort)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// Compact links: bal in accentkleur en de stand (of het aftrapuur).
struct LiveEilandCompactLinks: View {
    let staat: RondeLiveAttributes.ContentState
    var accent: Color = .blue

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "soccerball").foregroundStyle(accent)
            if let h = staat.hoofd {
                Text(h.standTekst)
                    .font(.system(.footnote, design: .default).weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
            }
        }
    }
}

/// Compact rechts: jouw punten.
struct LiveEilandCompactRechts: View {
    let staat: RondeLiveAttributes.ContentState
    var accent: Color = .blue

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("\(staat.pt)")
                .font(.system(.footnote, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(accent)
                .contentTransition(.numericText())
            Text("pt").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
        }
    }
}

/// Minimaal: alleen jouw punten.
struct LiveEilandMinimaal: View {
    let staat: RondeLiveAttributes.ContentState
    var accent: Color = .blue

    var body: some View {
        Text("\(staat.pt)")
            .font(.system(.footnote, design: .rounded).weight(.bold))
            .monospacedDigit()
            .foregroundStyle(accent)
            .contentTransition(.numericText())
    }
}
#endif
