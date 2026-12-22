import SwiftUI

/// Eén keer na het koppelen (en weer als de spelregels een nieuwe versie krijgen): akkoord met de spelregels en
/// de keuze of Claude je naam mag gebruiken. Teksten gelijk aan de webapp (bijlage G van het plan).
/// De keuze staat bovenaan, zodat Ja en Nee allebei meteen in beeld zijn; de spelregels staan eronder.
/// Inhoudslaag: een gewone lijst. "Verder" zweeft onderaan, zodat hij ook zonder scrollen te zien is.
struct ToestemmingScherm: View {
    let naam: String
    @Environment(Sessie.self) private var sessie
    @Environment(\.openURL) private var openURL
    @State private var ai: Bool?
    @State private var bezig = false
    @State private var hulpUrl: String?
    @State private var toonVerwijderen = false

    private var kanVerder: Bool { ai != nil && !bezig }

    /// "Met Verder ga je akkoord met de spelregels en voorwaarden." met een link op het laatste stuk.
    private var akkoordTekst: AttributedString {
        var tekst = AttributedString("Met Verder ga je akkoord met de spelregels en voorwaarden.")
        if let url = Instellingen.link(.voorwaarden), let bereik = tekst.range(of: "spelregels en voorwaarden") {
            tekst[bereik].link = url
        }
        return tekst
    }

    var body: some View {
        List {
            Section {
                Text("Voordat je begint")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
            }

            Section {
                Text("Sommige teksten in de app schrijft Claude, een AI van het bedrijf Anthropic: de voorbeschouwing, de terugblik, je rondebericht, Jouw ronde en de seizoensprijzen. Daarvoor stuurt de poule je (bij)naam, je voorspellingen en je punten naar Anthropic. Vind je dat goed?")
                keuze("Ja, dat is goed", waar: true, id: "aiJa")
                keuze("Nee, noem mij niet bij naam", waar: false, id: "aiNee")
                if let url = Instellingen.link(.privacy) {
                    Button("Privacybeleid") { openURL(url) }
                }
            } header: {
                Text("Teksten van Claude")
            } footer: {
                Text("Kies je nee, dan krijgt Claude alleen \"Deelnemer A\" in plaats van je naam. In de app zie je de teksten gewoon met je eigen naam. Je kunt dit altijd wijzigen bij Instellingen → Privacy.")
            }

            Section {
                Text("In deze poule gaan we netjes met elkaar om: geen scheldwoorden, beledigingen, discriminatie of ongepaste foto's. Zie je iets wat niet kan, meld het dan. De beheerder kijkt binnen 24 uur, haalt ongepaste inhoud weg en kan iemand uit de poule zetten. Je kunt ook iemand verbergen.")
            } header: {
                Text("Spelregels")
            }

            // altijd een uitweg, ook voor de keurder van Apple
            Section {
                Button(Proef.viaKnop ? "Stoppen" : "Uitloggen", role: .destructive) { sessie.uitloggen() }
                    .accessibilityIdentifier("tmUitloggen")
                Button("Account verwijderen", role: .destructive) { toonVerwijderen = true }
                    .accessibilityIdentifier("tmVerwijderen")
            }
        }
        .safeAreaBar(edge: .bottom) { onderbalk }
        .disabled(bezig)
        .task {
            ai = sessie.keuzes.ai
            hulpUrl = await sessie.leesHulpUrl()
        }
        .sheet(isPresented: $toonVerwijderen) {
            AccountVerwijderen(hulpUrl: hulpUrl, metSchakelaar: true)
        }
    }

    private var onderbalk: some View {
        VStack(spacing: 8) {
            Text(akkoordTekst)
                .font(.footnote)
                .multilineTextAlignment(.center)
            Button(action: verder) {
                HStack(spacing: 8) {
                    if bezig { ProgressView() }
                    Text(ai == nil ? "Kies eerst ja of nee" : "Verder")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(!kanVerder)
            .accessibilityIdentifier("tmVerder")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    /// Eén antwoord: een rondje dat vol wordt en een gekleurde rij, zodat je meteen ziet wat je gekozen hebt.
    private func keuze(_ tekst: String, waar: Bool, id: String) -> some View {
        let gekozen = ai == waar
        return Button {
            withAnimation(.snappy) { ai = waar }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: gekozen ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(gekozen ? Color.poule : Color.secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
                Text(tekst)
                    .fontWeight(gekozen ? .semibold : .regular)
                    .foregroundStyle(Color.primary)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(Color(.secondarySystemGroupedBackground).overlay(Color.poule.opacity(gekozen ? 0.16 : 0)))
        .sensoryFeedback(.selection, trigger: gekozen)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(gekozen ? .isSelected : [])
    }

    private func verder() {
        guard let ai else { return }
        bezig = true
        Task {
            var k = sessie.keuzes
            k.akkoord = Keuzes.versie
            k.ai = ai
            await sessie.bewaarKeuzes(k)
            bezig = false
        }
    }
}
