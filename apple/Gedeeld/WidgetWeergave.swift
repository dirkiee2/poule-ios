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
                Text(m.standLive ? "Stand (live)" : "Stand").font(.headline).widgetAccentable()
                Text(m.plek.map { "\($0)e · \(m.punten ?? 0) punten" } ?? "Nog geen stand").font(.caption)
                Text(achterTekst).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text(m.standLive ? "STAND · LIVE" : "JOUW STAND")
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
                Text(achterTekst)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
/// Vergrendelscherm-weergave van de Live Activity (ook gebruikt als voorbeeld in de app).
struct RondeLiveVergrendel: View {
    let ronde: Int
    let staat: RondeLiveAttributes.ContentState
    var accent: Color = .blue

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label("Ronde \(ronde)", systemImage: "soccerball")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Text("\(staat.pt) pt")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(accent)
                Text("· \(staat.pl)e van \(staat.n)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ForEach(staat.w.prefix(4)) { w in
                LiveRegel(w: w, accent: accent)
            }
            if staat.w.count > 4 {
                Text("+ \(staat.w.count - 4) andere wedstrijden")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
    }
}

/// Eén wedstrijd in de Live Activity: ploegen, stand, klok en jouw punten.
struct LiveRegel: View {
    let w: LiveWedstrijd
    let accent: Color

    var body: some View {
        HStack(spacing: 8) {
            Text("\(w.h) – \(w.a)")
                .font(.caption.weight(w.wvdd ? .bold : .regular))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(w.s == nil ? "" : w.standTekst)
                .font(.subheadline.weight(.bold).monospacedDigit())
            LiveKlok(w: w)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(w.bezig ? .red : .secondary)
                .frame(width: 46, alignment: .trailing)
            Text(puntTekst)
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(kleur)
                .frame(width: 34, alignment: .trailing)
        }
    }

    private var puntTekst: String {
        guard w.v != nil else { return "–" }
        guard w.s != nil, let p = w.p else { return w.v ?? "" }
        return "+\(p)"
    }

    private var kleur: Color {
        guard let p = w.p, w.s != nil else { return .secondary }
        return p >= 10 ? .orange : p > 0 ? accent : .secondary
    }
}
#endif
