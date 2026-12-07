import ActivityKit
import SwiftUI
import WidgetKit

/// Widgets van de poule (thuisscherm en vergrendelscherm) en de Live Activity van een ronde.
/// De inhoud komt van de app (`WidgetMoment` in de gedeelde sleutelhanger); alleen de live stand haalt een widget
/// zelf op (`LiveOphalen`), zodat die ook klopt als de app dicht is.
@main
struct PouleWidgets: WidgetBundle {
    var body: some Widget {
        RondeWidget()
        StandWidget()
        LiveWidget()
        RondeLiveActivity()
    }
}

// MARK: - Tijdlijn

struct MomentEntry: TimelineEntry {
    let date: Date
    let moment: WidgetMoment?
}

struct MomentProvider: TimelineProvider {
    /// Ook de live stand ophalen (alleen de live-widget; de andere widgets hebben genoeg aan de app).
    var live = false

    func placeholder(in context: Context) -> MomentEntry { MomentEntry(date: .now, moment: .voorbeeld) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (MomentEntry) -> Void) {
        let m = context.isPreview ? WidgetMoment.voorbeeld : GedeeldeOpslag.lees(WidgetMoment.self, GedeeldeOpslag.momentSleutel)
        completion(MomentEntry(date: .now, moment: m ?? .voorbeeld))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<MomentEntry>) -> Void) {
        let live = self.live
        Task {
            var m = GedeeldeOpslag.lees(WidgetMoment.self, GedeeldeOpslag.momentSleutel)
            if live, let x = m { m = await LiveOphalen.vernieuw(x) }
            completion(Timeline(entries: [MomentEntry(date: .now, moment: m)], policy: .after(Self.volgende(m, live: live))))
        }
    }

    /// Wanneer opnieuw kijken: elke 5 minuten tijdens een wedstrijd, anders bij de volgende aftrap of na 2 uur.
    static func volgende(_ m: WidgetMoment?, live: Bool) -> Date {
        let nu = Date.now
        if live, let w = m?.wedstrijd, w.st < 4, w.aftrap < nu.addingTimeInterval(10 * 60),
           w.aftrap > nu.addingTimeInterval(-4 * 3600) {
            return nu.addingTimeInterval(5 * 60)
        }
        var kandidaten = [nu.addingTimeInterval(2 * 3600)]
        if let s = m?.slot { kandidaten.append(Date(timeIntervalSince1970: s + 60)) }
        if live, let w = m?.wedstrijd, w.st == 1 { kandidaten.append(w.aftrap.addingTimeInterval(60)) }
        return kandidaten.filter { $0 > nu }.min() ?? nu.addingTimeInterval(2 * 3600)
    }
}

/// Achtergrond van een widget op het thuisscherm: effen, met een zachte gloed in de accentkleur.
struct WidgetAchtergrond: View {
    let m: WidgetMoment?

    var body: some View {
        let accent = m.map(Color.widgetAccent) ?? .blue
        LinearGradient(colors: [accent.opacity(0.16), Color(uiColor: .systemBackground)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Nog niet ingelogd in de app.
struct NogNietIngelogd: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "soccerball").font(.title2)
            Text("Open de app om in te loggen").font(.caption).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Widgets

struct RondeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ronde", provider: MomentProvider()) { e in
            RondeEntryView(e: e)
                .containerBackground(for: .widget) { WidgetAchtergrond(m: e.moment) }
                .widgetURL(WidgetLink.url("ronde"))
        }
        .configurationDisplayName("Volgende ronde")
        .description("Hoe lang je nog kunt invullen, en wie al klaar is.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct RondeEntryView: View {
    @Environment(\.widgetFamily) private var familie
    let e: MomentEntry

    var body: some View {
        if let m = e.moment { RondeWidgetWeergave(m: m, familie: familie, nu: e.date) } else { NogNietIngelogd() }
    }
}

struct StandWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "stand", provider: MomentProvider()) { e in
            StandEntryView(e: e)
                .containerBackground(for: .widget) { WidgetAchtergrond(m: e.moment) }
                .widgetURL(WidgetLink.url("stand"))
        }
        .configurationDisplayName("Jouw stand")
        .description("Jouw plek en punten in het klassement.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct StandEntryView: View {
    @Environment(\.widgetFamily) private var familie
    let e: MomentEntry

    var body: some View {
        if let m = e.moment { StandWidgetWeergave(m: m, familie: familie) } else { NogNietIngelogd() }
    }
}

struct LiveWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "live", provider: MomentProvider(live: true)) { e in
            LiveEntryView(e: e)
                .containerBackground(for: .widget) { WidgetAchtergrond(m: e.moment) }
                .widgetURL(WidgetLink.url("thuis"))
        }
        .configurationDisplayName("Wedstrijd van de Dag")
        .description("De live stand van de Wedstrijd van de Dag (of een andere wedstrijd die nu bezig is) en jouw voorspelling.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct LiveEntryView: View {
    @Environment(\.widgetFamily) private var familie
    let e: MomentEntry

    var body: some View {
        if let m = e.moment { LiveWidgetWeergave(m: m, familie: familie) } else { NogNietIngelogd() }
    }
}

// MARK: - Live Activity

struct RondeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RondeLiveAttributes.self) { ctx in
            RondeLiveVergrendel(ronde: ctx.attributes.ronde, staat: ctx.state, accent: Self.accent)
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color(red: 0.08, green: 0.11, blue: 0.16).opacity(0.90))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(WidgetLink.url("ronde"))
        } dynamicIsland: { ctx in
            let s = ctx.state
            let accent = Self.accent
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Ronde \(ctx.attributes.ronde)").font(.caption).foregroundStyle(.secondary)
                        Text("\(s.pt) pt").font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(accent)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("plek").font(.caption).foregroundStyle(.secondary)
                        Text("\(s.pl)e van \(s.n)").font(.title3.weight(.bold).monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 4) {
                        ForEach(s.w.prefix(3)) { w in LiveRegel(w: w, accent: accent) }
                    }
                    .padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 3) {
                    Image(systemName: "soccerball")
                    Text("\(s.pt)").monospacedDigit()
                }
                .foregroundStyle(accent)
            } compactTrailing: {
                if let h = s.hoofd, h.s != nil {
                    Text(h.standTekst).monospacedDigit()
                } else {
                    Text("\(s.pl)e")
                }
            } minimal: {
                Text("\(s.pt)").monospacedDigit().foregroundStyle(accent)
            }
            .widgetURL(WidgetLink.url("ronde"))
            .keylineTint(accent)
        }
    }

    /// Accentkleur van de deelnemer (uit de momentopname van de app).
    static var accent: Color {
        GedeeldeOpslag.lees(WidgetMoment.self, GedeeldeOpslag.momentSleutel).map(Color.widgetAccent) ?? .blue
    }
}
