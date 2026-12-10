import SwiftUI
import WidgetKit

/// Alleen voor de schermafbeeldingen (`-pouleWidgets YES`, proefmodus): de widgets en de Live Activity zoals ze
/// met de gegevens van nu op het thuisscherm en vergrendelscherm staan. Widgets zelf kun je in de simulator niet
/// fotograferen; zo zie je toch of ze kloppen.
struct WidgetVoorbeeld: View {
    @Environment(PouleData.self) private var data
    /// `-pouleWidgets vergrendel`: alleen het vergrendelscherm en de Live Activity (past dan op één scherm)
    private var alleenVergrendel: Bool { UserDefaults.standard.string(forKey: "pouleWidgets") == "vergrendel" }

    var body: some View {
        let m = data.widgetMoment()
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !alleenVergrendel {
                Text("Widgets").font(.title.weight(.bold))
                HStack(spacing: 14) {
                    vak(170, 170) { RondeWidgetWeergave(m: m, familie: .systemSmall) }
                    vak(170, 170) { StandWidgetWeergave(m: m, familie: .systemSmall) }
                }
                vak(354, 170) { LiveWidgetWeergave(m: m, familie: .systemMedium) }
                HStack(spacing: 14) {
                    vak(170, 170) { LiveWidgetWeergave(m: m, familie: .systemSmall) }
                    Spacer(minLength: 0)
                }
                vak(354, 170) { RondeWidgetWeergave(m: m, familie: .systemMedium) }
                }
                Text("Vergrendelscherm").font(.headline)
                HStack(spacing: 10) {
                    slot(72, 72) { RondeWidgetWeergave(m: m, familie: .accessoryCircular) }
                    slot(72, 72) { StandWidgetWeergave(m: m, familie: .accessoryCircular) }
                    slot(160, 72) { LiveWidgetWeergave(m: m, familie: .accessoryRectangular) }
                }
                slot(354, 24) { RondeWidgetWeergave(m: m, familie: .accessoryInline) }
                Text("Live Activity").font(.headline)
                let r = data.speeldag() ?? data.startRonde()
                let staat = data.rondeLiveStaat(r)
                let accent = Color.widgetAccent(m)
                RondeLiveVergrendel(ronde: r, staat: staat, accent: accent)
                    .background(Color(red: 0.08, green: 0.11, blue: 0.16).opacity(0.90), in: .rect(cornerRadius: 22))
                    .environment(\.colorScheme, .dark)
                Text("Dynamic Island").font(.headline)
                HStack(spacing: 0) {
                    LiveEilandCompactLinks(staat: staat, accent: accent)
                    Spacer(minLength: 0).frame(width: 120)
                    LiveEilandCompactRechts(staat: staat, accent: accent)
                }
                .padding(.horizontal, 14)
                .frame(width: 250, height: 37)
                .background(.black, in: .capsule)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                VStack(spacing: 8) {
                    HStack(alignment: .center) {
                        LiveEilandLinks(staat: staat).frame(maxWidth: .infinity)
                        LiveEilandMidden(ronde: r, staat: staat).frame(maxWidth: .infinity)
                        LiveEilandRechts(staat: staat).frame(maxWidth: .infinity)
                    }
                    LiveEilandOnder(staat: staat, accent: accent)
                }
                .padding(16)
                .frame(width: 354)
                .background(.black, in: .rect(cornerRadius: 40))
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
            }
            .padding()
        }
        .pouleAchtergrond()
    }

    private func vak<C: View>(_ b: CGFloat, _ h: CGFloat, @ViewBuilder _ c: () -> C) -> some View {
        c()
            .padding(16)
            .frame(width: b, height: h, alignment: .topLeading)
            .background {
                LinearGradient(colors: [Color.widgetAccent(data.widgetMoment()).opacity(0.16), Color(uiColor: .systemBackground)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .clipShape(.rect(cornerRadius: 22))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
    }

    private func slot<C: View>(_ b: CGFloat, _ h: CGFloat, @ViewBuilder _ c: () -> C) -> some View {
        c()
            .frame(width: b, height: h)
            .foregroundStyle(.white)
            .background(.black.opacity(0.55), in: .rect(cornerRadius: 14))
            .environment(\.colorScheme, .dark)
    }
}
