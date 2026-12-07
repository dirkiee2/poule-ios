import SwiftUI

/// Eén keer na het koppelen (en weer als de spelregels een nieuwe versie krijgen): akkoord met de spelregels en
/// de keuze of Claude je naam mag gebruiken. Teksten gelijk aan de webapp (bijlage G van het plan).
/// Inhoudslaag: een gewone lijst, geen eigen glas.
struct ToestemmingScherm: View {
    let naam: String
    @Environment(Sessie.self) private var sessie
    @Environment(\.openURL) private var openURL
    @State private var akkoord = false
    @State private var ai: Bool?
    @State private var bezig = false
    @State private var hulpUrl: String?
    @State private var toonVerwijderen = false

    private var kanVerder: Bool { akkoord && ai != nil && !bezig }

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
                Text("In deze poule gaan we netjes met elkaar om. Scheldwoorden, beledigingen, discriminatie en ongepaste foto's zijn niet toegestaan. Zie je iets wat niet kan, meld het dan: de beheerder bekijkt elke melding binnen 24 uur, haalt ongepaste inhoud weg en kan een deelnemer uit de poule zetten. Je kunt ook iemand verbergen: dan zie jij zijn opmerkingen, bijnaam en foto niet meer.")
                Toggle("Ik ga akkoord met de spelregels en voorwaarden", isOn: $akkoord)
                    .accessibilityIdentifier("tmAkkoord")
                if let url = Instellingen.link(.voorwaarden) {
                    Button("Spelregels en voorwaarden lezen") { openURL(url) }
                }
            } header: {
                Text("Spelregels")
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
                Button(action: verder) {
                    Text("Verder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(!kanVerder)
                .accessibilityIdentifier("tmVerder")
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            // altijd een uitweg, ook voor de keurder van Apple
            Section {
                Button(Proef.viaKnop ? "Stoppen" : "Uitloggen", role: .destructive) { sessie.uitloggen() }
                    .accessibilityIdentifier("tmUitloggen")
                Button("Account verwijderen", role: .destructive) { toonVerwijderen = true }
                    .accessibilityIdentifier("tmVerwijderen")
            }
        }
        .disabled(bezig)
        .task {
            akkoord = sessie.keuzes.akkoord == Keuzes.versie
            ai = sessie.keuzes.ai
            hulpUrl = await sessie.leesHulpUrl()
        }
        .sheet(isPresented: $toonVerwijderen) {
            AccountVerwijderen(hulpUrl: hulpUrl, metSchakelaar: false)
        }
    }

    private func keuze(_ tekst: String, waar: Bool, id: String) -> some View {
        Button {
            ai = waar
        } label: {
            HStack {
                Text(tekst).foregroundStyle(.primary)
                Spacer()
                if ai == waar {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(ai == waar ? .isSelected : [])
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
