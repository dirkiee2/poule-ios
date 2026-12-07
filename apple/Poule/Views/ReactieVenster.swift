import SwiftUI

/// Onder een begonnen wedstrijd: de laatste twee opmerkingen en de knop naar het venster (`rxBar`).
struct ReactieBalk: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    let wedstrijd: Wedstrijd
    @State private var open = false

    var body: some View {
        let cs = data.opmerkingen(ronde, wedstrijd.id)
        let n = data.aantalReacties(ronde, wedstrijd.id)
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(cs.suffix(2).enumerated()), id: \.offset) { _, x in
                OpmerkingRegel(p: x.p, t: x.t, ronde: ronde, mid: wedstrijd.id)
            }
            Button {
                open = true
            } label: {
                Label(n > 0 ? "Reacties (\(n))" : "Reageer", systemImage: "bubble.left.and.bubble.right")
                    .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.top, 6)
        .task(id: ronde) { data.volgReacties(ronde) }
        .onAppear {
            // schermafbeeldingen: `-pouleReacties 08-1` opent het venster van die wedstrijd
            if UserDefaults.standard.string(forKey: "pouleReacties") == wedstrijd.id { open = true }
        }
        .sheet(isPresented: $open) {
            ReactieVenster(ronde: ronde, wedstrijd: wedstrijd)
        }
    }
}

/// Kleine emoji's achter een naam (`rxMini`): 😂2🔥
struct ReactieMini: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    let mid: String
    let naar: String

    var body: some View {
        let l = data.reactiesOp(ronde, mid, naar: naar)
        if !l.isEmpty {
            Text(l.map { $0.emoji + ($0.van.count > 1 ? "\($0.van.count)" : "") }.joined())
                .font(.caption2)
                .accessibilityLabel("Reacties: " + l.map { "\($0.emoji) \($0.van.count)" }.joined(separator: ", "))
        }
    }
}

private struct OpmerkingRegel: View {
    @Environment(PouleData.self) private var data
    let p: String
    let t: String
    let ronde: Int
    let mid: String
    @State private var uitleg: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(Text(p == data.ik ? "Jij" : data.naam(p)).bold()) \(t)")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if p != data.ik {
                Spacer(minLength: 0)
                Menu {
                    Button("Melden", systemImage: "exclamationmark.bubble") { meld() }
                    Button("Verberg \(data.naam(p))", systemImage: "eye.slash") {
                        Task { uitleg = await data.verbergMetUitleg(p, true) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 24)
                        .contentShape(.rect)
                        .accessibilityHidden(true)
                }
                .accessibilityLabel("Meer")
            }
        }
        .meldAlert($uitleg)
    }

    private func meld() {
        // de echte tekst melden, niet de afgeschermde
        let echt = data.reacties[ronde]?[p]?.c[mid]?.t ?? t
        let m = InhoudMelding(soort: "opmerking", van: p, ronde: ronde, wedstrijd: mid, tekst: echt)
        Task { uitleg = await data.meldMetUitleg(m) }
    }
}

/// Venster met alle opmerkingen en de voorspellingen van iedereen, met emoji's (`rxModal`).
struct ReactieVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let ronde: Int
    let wedstrijd: Wedstrijd
    @State private var tekst = ""
    @State private var begonnen = false
    @State private var fout: String?
    @FocusState private var typen: Bool

    var body: some View {
        let (metLive, isLive) = data.metLive(ronde, wedstrijd)
        let stand = parseScore(metLive.result)
        let cs = data.opmerkingen(ronde, wedstrijd.id)
        let eigen = data.reacties[ronde]?[data.ik]?.c[wedstrijd.id]?.t ?? ""
        PouleStapel {
            List {
                Section {
                    if cs.isEmpty {
                        Text("Nog geen opmerkingen.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(cs.enumerated()), id: \.offset) { _, x in
                        OpmerkingRegel(p: x.p, t: x.t, ronde: ronde, mid: wedstrijd.id)
                    }
                    HStack {
                        TextField("Jouw opmerking", text: $tekst, axis: .vertical)
                            .focused($typen)
                            .lineLimit(1...3)
                            .onChange(of: tekst) { _, n in if n.count > 140 { tekst = String(n.prefix(140)) } }
                        Button(eigen.isEmpty ? "Plaats" : "Wijzig") { plaats() }
                            .buttonStyle(.borderless)
                            .disabled(tekst.trimmingCharacters(in: .whitespaces) == eigen)
                    }
                } header: {
                    Text("Opmerkingen")
                } footer: {
                    Text(fout ?? "Hooguit 140 tekens. Maak het veld leeg en tik op Wijzig om je opmerking weg te halen.")
                }
                Section {
                    ForEach(data.spelers, id: \.self) { p in
                        VoorspellingReactie(ronde: ronde, wedstrijd: wedstrijd, speler: p, live: isLive) { e in
                            kies(p, e)
                        }
                    }
                } header: {
                    Text("De voorspellingen")
                } footer: {
                    Text("Nog een keer tikken haalt je emoji weg.")
                }
            }
            .navigationTitle(titel(stand))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
        .onAppear {
            if !begonnen { tekst = eigen; begonnen = true }
        }
        .task { data.volgReacties(ronde) }
    }

    private func titel(_ s: (Int, Int)?) -> String {
        let midden = s.map { "\($0.0)-\($0.1)" } ?? "–"
        return "\(wedstrijd.home) \(midden) \(wedstrijd.away)"
    }

    private func plaats() {
        typen = false
        fout = nil
        let t = tekst
        Task {
            do {
                try await data.zetOpmerking(ronde, wedstrijd.id, t)
            } catch InhoudFout.scheldwoord {
                fout = "Dit woord mag niet."
            } catch {
                fout = "Opslaan lukte niet. Probeer het opnieuw."
            }
        }
    }

    private func kies(_ p: String, _ e: String) {
        fout = nil
        Task {
            do { try await data.zetEmoji(ronde, wedstrijd.id, naar: p, e) } catch { fout = "Opslaan lukte niet. Probeer het opnieuw." }
        }
    }
}

private struct VoorspellingReactie: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    let wedstrijd: Wedstrijd
    let speler: String
    let live: Bool
    let kies: (String) -> Void

    var body: some View {
        let ik = speler == data.ik
        let score = parseScore(data.voorspelling(ronde, speler)?.scores[wedstrijd.id])
        let ontvangen = data.reactiesOp(ronde, wedstrijd.id, naar: speler)
        let mijn = data.mijnEmoji(ronde, wedstrijd.id, naar: speler)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(ik ? "Jij" : data.naam(speler)).font(.subheadline.weight(ik ? .semibold : .regular))
                Spacer()
                Text(score.map { "\($0.0)-\($0.1)" } ?? "–")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(score == nil ? Color.secondary : Color.primary)
                PuntenBol(uitkomst: data.punten(ronde, wedstrijd, speler), live: live)
            }
            if !ontvangen.isEmpty {
                Text(ontvangen.map { x in x.emoji + " " + x.van.map { $0 == data.ik ? "jij" : data.naam($0) }.joined(separator: ", ") }
                    .joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !ik {
                HStack(spacing: 6) {
                    ForEach(PouleData.reactieEmoji, id: \.self) { e in
                        Button {
                            kies(e)
                        } label: {
                            Text(e)
                                .font(.title3)
                                .frame(width: 40, height: 34)
                                .background(mijn == e ? Color.poule.opacity(0.22) : Color.vlak,
                                            in: .rect(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Reageer met \(e)")
                        .accessibilityAddTraits(mijn == e ? .isSelected : [])
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}
