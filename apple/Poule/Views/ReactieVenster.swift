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
            .buttonBorderShape(.capsule)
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
    @State private var bezig = false
    /// "Geplaatst" en dergelijke, kort te zien na het opslaan.
    @State private var gelukt: String?
    @State private var emojiFout: String?
    @State private var openSpeler: String?
    @State private var bezigSpeler: String?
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
                            .disabled(bezig)
                        if bezig {
                            ProgressView().accessibilityLabel("Bezig met opslaan")
                        } else {
                            Button(eigen.isEmpty ? "Plaats" : "Wijzig") { plaats() }
                                .buttonStyle(.borderless)
                                .disabled(tekst.trimmingCharacters(in: .whitespacesAndNewlines) == eigen)
                        }
                    }
                } header: {
                    Text("Opmerkingen")
                } footer: {
                    if let fout {
                        Label(fout, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.red)
                    } else if let gelukt {
                        Label(gelukt, systemImage: "checkmark.circle.fill").foregroundStyle(Color.green)
                    } else {
                        Text("Hooguit 140 tekens. Maak het veld leeg en tik op Wijzig om je opmerking weg te halen.")
                    }
                }
                Section {
                    ForEach(data.spelers, id: \.self) { p in
                        VoorspellingReactie(
                            ronde: ronde,
                            wedstrijd: wedstrijd,
                            speler: p,
                            live: isLive,
                            open: openSpeler == p,
                            bezig: bezigSpeler == p,
                            wisselOpen: {
                                withAnimation(.snappy(duration: 0.25)) {
                                    openSpeler = openSpeler == p ? nil : p
                                }
                            },
                            kies: { e in kies(p, e) }
                        )
                    }
                } header: {
                    Text("De voorspellingen")
                } footer: {
                    Text(emojiFout ?? "Tik op het gezichtje om te reageren. Nog een keer tikken op je emoji haalt hem weg.")
                        .foregroundStyle(emojiFout == nil ? Color.secondary : Color.red)
                }
            }
            .sensoryFeedback(trigger: gelukt) { _, n in n == nil ? nil : SensoryFeedback.success }
            .sensoryFeedback(trigger: fout) { _, n in n == nil ? nil : SensoryFeedback.error }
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
        .task(id: gelukt) {
            guard gelukt != nil else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { gelukt = nil }
        }
    }

    private func titel(_ s: (Int, Int)?) -> String {
        let midden = s.map { "\($0.0)-\($0.1)" } ?? "–"
        return "\(wedstrijd.home) \(midden) \(wedstrijd.away)"
    }

    private func plaats() {
        typen = false
        fout = nil
        gelukt = nil
        bezig = true
        let t = tekst
        let was = data.reacties[ronde]?[data.ik]?.c[wedstrijd.id] != nil
        let leeg = t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        Task {
            do {
                let bevestigd = try await data.zetOpmerking(ronde, wedstrijd.id, t)
                bezig = false
                if !bevestigd {
                    gelukt = "Bewaard op je telefoon. Hij wordt geplaatst zodra je weer internet hebt."
                } else if leeg {
                    gelukt = "Opmerking weggehaald"
                } else {
                    gelukt = was ? "Opmerking gewijzigd" : "Opmerking geplaatst"
                }
            } catch InhoudFout.scheldwoord {
                bezig = false
                fout = "Dit woord mag niet."
            } catch {
                bezig = false
                fout = "Opslaan lukte niet. Probeer het opnieuw."
            }
        }
    }

    private func kies(_ p: String, _ e: String) {
        guard bezigSpeler == nil else { return }
        emojiFout = nil
        bezigSpeler = p
        Task {
            defer { bezigSpeler = nil }
            do {
                try await data.zetEmoji(ronde, wedstrijd.id, naar: p, e)
                withAnimation(.snappy(duration: 0.25)) {
                    if openSpeler == p { openSpeler = nil }
                }
            } catch {
                emojiFout = "Opslaan lukte niet. Probeer het opnieuw."
            }
        }
    }
}

private struct VoorspellingReactie: View {
    @Environment(PouleData.self) private var data
    let ronde: Int
    let wedstrijd: Wedstrijd
    let speler: String
    let live: Bool
    let open: Bool
    let bezig: Bool
    let wisselOpen: () -> Void
    let kies: (String) -> Void

    var body: some View {
        let ik = speler == data.ik
        let score = parseScore(data.voorspelling(ronde, speler)?.scores[wedstrijd.id])
        let ontvangen = data.reactiesOp(ronde, wedstrijd.id, naar: speler)
        let mijn = data.mijnEmoji(ronde, wedstrijd.id, naar: speler)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Letter(speler: speler, maat: 24)
                Text(ik ? "Jij" : data.naam(speler))
                    .font(.subheadline.weight(ik ? .semibold : .regular))
                Spacer()
                Text(score.map { "\($0.0)-\($0.1)" } ?? "–")
                    .font(.cijfer(.subheadline, weight: .semibold))
                    .foregroundStyle(score == nil ? Color.secondary : Color.primary)
                PuntenBol(uitkomst: data.punten(ronde, wedstrijd, speler), live: live)
            }
            if !ontvangen.isEmpty || !ik {
                FlowRegels(ruimte: 6) {
                    ForEach(Array(ontvangen.enumerated()), id: \.offset) { _, x in
                        let eigen = mijn == x.emoji
                        if ik {
                            pilLabel(x.emoji, aantal: x.van.count, eigen: false)
                        } else {
                            Button {
                                kies(x.emoji)
                            } label: {
                                pilLabel(x.emoji, aantal: x.van.count, eigen: eigen)
                            }
                            .buttonStyle(.borderless)
                            .disabled(bezig)
                            .accessibilityLabel(eigen ? "Haal \(x.emoji) weg" : "Reageer ook met \(x.emoji)")
                            .accessibilityAddTraits(eigen ? .isSelected : [])
                        }
                    }
                    if !ik {
                        Button(action: wisselOpen) {
                            Image(systemName: open ? "xmark" : "face.smiling")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(open ? Color.primary : Color.secondary)
                                .frame(minWidth: 38, minHeight: 32)
                                .background(Color.vlak, in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(.borderless)
                        .disabled(bezig)
                        .accessibilityLabel(open ? "Sluit emoji-keuze" : "Reageer op \(data.naam(speler))")
                    }
                }
            }
            if !ontvangen.isEmpty {
                Text(ontvangen.map { x in x.emoji + " " + x.van.map { $0 == data.ik ? "jij" : data.naam($0) }.joined(separator: ", ") }
                    .joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !ik && open {
                HStack(spacing: 6) {
                    ForEach(PouleData.reactieEmoji, id: \.self) { e in
                        Button {
                            kies(e)
                        } label: {
                            Text(e)
                                .font(.title3)
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(mijn == e ? Color.poule.opacity(0.22) : Color.vlak,
                                            in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                                .overlay {
                                    if mijn == e {
                                        RoundedRectangle(cornerRadius: KaartHoek.klein, style: .continuous)
                                            .strokeBorder(Color.poule.opacity(0.45), lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(.borderless)
                        .disabled(bezig)
                        .accessibilityLabel("Reageer met \(e)")
                        .accessibilityAddTraits(mijn == e ? .isSelected : [])
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
        }
        .padding(.vertical, 3)
        .sensoryFeedback(.selection, trigger: mijn)
    }

    private func pilLabel(_ emoji: String, aantal: Int, eigen: Bool) -> some View {
        HStack(spacing: 4) {
            Text(emoji).font(.subheadline)
            if aantal > 1 {
                Text("\(aantal)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(eigen ? Color.poule : Color.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 32)
        .background(eigen ? Color.poule.opacity(0.18) : Color.vlak, in: .capsule)
        .overlay {
            if eigen { Capsule().strokeBorder(Color.poule.opacity(0.45), lineWidth: 1) }
        }
    }
}
