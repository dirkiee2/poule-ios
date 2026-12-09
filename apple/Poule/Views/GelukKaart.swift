import SwiftUI

/// Luck-index in Weetjes (`luckCard` in de webapp): per speler de punten die gelukstreffers opleverden of kostten.
/// Effen kaart; een rij openen toont per wedstrijd wat er gebeurde (`luckModal`).
struct GelukKaart: View {
    @Environment(PouleData.self) private var data
    let volgorde: [String]
    @State private var gekozen: GelukKeuze?

    var body: some View {
        let g = data.geluk()
        Kaart {
            Text("Luck-index").font(.headline)
            Text("Punten die je kreeg (+) of misliep (−) door gelukstreffers: eigen doelpunten, late gelijkmakers, late goals en strafschoppen.")
                .font(.caption)
                .foregroundStyle(.secondary)
            DisclosureGroup("Hoe werkt dit?") {
                Text("Late goals zijn de laatste vijf minuten (vanaf de 86e minuut). Per wedstrijd rekenen we de uitslag terug zonder die doelpunten. Het gaat alleen om de punten voor de uitslag: de bonus voor de doelpuntenmaker telt niet mee.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .font(.subheadline)
            if g.gebruikt == 0 {
                Text("Nog geen wedstrijdverslagen met doelpunten.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                tabel(g)
                feiten(g)
                Text("Gebaseerd op \(g.gebruikt) van de \(g.totaal) gespeelde wedstrijden met een volledig verslag.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .sheet(item: $gekozen) { k in GelukVenster(speler: k.id) }
        .onAppear {
            // schermafbeeldingen: `-pouleGeluk "Speler 1"` opent het venster
            if let p = UserDefaults.standard.string(forKey: "pouleGeluk"), data.spelers.contains(p) { gekozen = GelukKeuze(id: p) }
        }
    }

    private func rijen(_ g: PouleData.Geluk) -> [String] {
        volgorde.enumerated().sorted { x, y in
            let a = g.spelers[x.element]?.netto ?? 0, b = g.spelers[y.element]?.netto ?? 0
            return a != b ? a > b : x.offset < y.offset
        }.map(\.element)
    }

    private func tabel(_ g: PouleData.Geluk) -> some View {
        let lijst = rijen(g)
        return VStack(spacing: 0) {
            HStack(spacing: 5) {
                Text("Speler")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Eigen").frame(width: 36, alignment: .trailing)
                Text("Gelijk").frame(width: 38, alignment: .trailing)
                Text("Laat").frame(width: 32, alignment: .trailing)
                Text("Str.").frame(width: 30, alignment: .trailing)
                Text("Netto").frame(width: 40, alignment: .trailing)
                Color.clear.frame(width: 8, height: 1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .padding(.bottom, 6)
            ForEach(Array(lijst.enumerated()), id: \.element) { i, p in
                let q = g.spelers[p] ?? PouleData.GelukSpeler()
                let ik = p == data.ik
                if i > 0 && !ik && lijst[i - 1] != data.ik { Divider() }
                Button { gekozen = GelukKeuze(id: p) } label: {
                    HStack(spacing: 5) {
                        Text(ik ? "Jij" : data.naam(p))
                            .font(.subheadline.weight(ik ? .bold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        GelukGetal(n: q.eigen).frame(width: 36, alignment: .trailing)
                        GelukGetal(n: q.gelijk).frame(width: 38, alignment: .trailing)
                        GelukGetal(n: q.laat).frame(width: 32, alignment: .trailing)
                        GelukGetal(n: q.pen).frame(width: 30, alignment: .trailing)
                        GelukGetal(n: q.netto, vet: true).frame(width: 40, alignment: .trailing)
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary).frame(width: 8)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 4)
                    .background(ik ? Color.pouleZacht : .clear, in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(RijKnopStijl(metVlak: !ik))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(ik ? "Jij" : data.naam(p)): netto \(metTeken(q.netto))")
                .accessibilityHint("Toont de gelukstreffers")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { gekozen = GelukKeuze(id: p) }
            }
        }
    }

    @ViewBuilder
    private func feiten(_ g: PouleData.Geluk) -> some View {
        let r = rijen(g)
        let hoog: String? = r.first.flatMap { (g.spelers[$0]?.netto ?? 0) > 0 ? $0 : nil }
        let laag: String? = r.last.flatMap { (g.spelers[$0]?.netto ?? 0) < 0 ? $0 : nil }
        if hoog != nil || laag != nil {
            HStack(spacing: 10) {
                if let hoog { feit("Gelukzak", hoog, g.spelers[hoog]?.netto ?? 0, icoon: "arrow.up.right.circle.fill", kleur: .green) }
                if let laag { feit("Pechvogel", laag, g.spelers[laag]?.netto ?? 0, icoon: "cloud.rain.fill", kleur: .red) }
            }
        }
    }

    private func feit(_ titel: String, _ p: String, _ n: Int, icoon: String, kleur: Color) -> some View {
        Button { gekozen = GelukKeuze(id: p) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Image(systemName: icoon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(kleur)
                    Text(titel.uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(kleur)
                }
                HStack(spacing: 6) {
                    Letter(speler: p, maat: 22)
                    Text(p == data.ik ? "Jij" : data.naam(p))
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                Text("\(metTeken(n)) punten door gelukstreffers")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.vlak, in: .rect(cornerRadius: KaartHoek.binnen, style: .continuous))
            .contentShape(.rect(cornerRadius: KaartHoek.binnen, style: .continuous))
        }
        .buttonStyle(RijKnopStijl(metVlak: false))
    }
}

struct GelukKeuze: Identifiable, Hashable {
    let id: String
}

/// Getal met kleur: groen = geluk, rood = pech.
private struct GelukGetal: View {
    let n: Int
    var vet = false
    var lettertype: Font = .subheadline

    var body: some View {
        Text(n == 0 ? "0" : metTeken(n))
            .font(lettertype.weight(vet ? .bold : .regular).monospacedDigit())
            .foregroundStyle(n > 0 ? Color.green : (n < 0 ? Color.red : Color.secondary))
    }
}

/// Per deelnemer: bij welke wedstrijden en op welke momenten een gelukstreffer punten opleverde of kostte.
struct GelukVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    let speler: String

    var body: some View {
        let q = data.geluk().spelers[speler] ?? PouleData.GelukSpeler()
        let raak = q.items.filter { $0.netto != 0 }.sorted { x, y in
            x.r != y.r ? x.r > y.r : x.m.nr > y.m.nr
        }
        let nul = q.items.count - raak.count
        let plus = raak.filter { $0.netto > 0 }.reduce(0) { $0 + $1.netto }
        let pech = raak.filter { $0.netto < 0 }.reduce(0) { $0 + $1.netto }
        PouleStapel {
            List {
                Section {
                    HStack {
                        totaal(plus, "geluk")
                        totaal(pech, "pech")
                        totaal(q.netto, "netto")
                    }
                }
                if raak.isEmpty {
                    Section {
                        Text("Geen enkele gelukstreffer heeft de punten van \(speler == data.ik ? "jou" : data.naam(speler)) veranderd.")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(Array(raak.enumerated()), id: \.offset) { _, i in
                    Section {
                        GelukWedstrijd(i: i)
                    } header: {
                        Text("Ronde \(i.r) · \(Tijd.datumKort(i.m.date))")
                    }
                }
                Section {
                    EmptyView()
                } footer: {
                    Text(voetTekst(nul))
                }
            }
            .navigationTitle(speler == data.ik ? "Jouw gelukstreffers" : "Gelukstreffers van \(data.naam(speler))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
    }

    private func voetTekst(_ nul: Int) -> String {
        var t = "Alleen punten voor de uitslag, zonder bonus voor de doelpuntenmaker."
        if nul == 1 { t += " Bij 1 andere wedstrijd viel een gelukstreffer zonder dat het punten scheelde." }
        if nul > 1 { t += " Bij \(nul) andere wedstrijden viel een gelukstreffer zonder dat het punten scheelde." }
        return t
    }

    private func totaal(_ n: Int, _ onder: String) -> some View {
        VStack(spacing: 2) {
            GelukGetal(n: n, vet: true, lettertype: .title3)
            Text(onder).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct GelukWedstrijd: View {
    let i: PouleData.GelukItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(i.m.home) \(i.uitslag.0)-\(i.uitslag.1) \(i.m.away)")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                GelukGetal(n: i.netto, vet: true)
            }
            Text(uitleg)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(i.momenten.enumerated()), id: \.offset) { _, g in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(g.doelpunt.minTekst.isEmpty ? "?" : g.doelpunt.minTekst)'")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 34, alignment: .leading)
                    Text(momentTekst(g.doelpunt)).font(.caption)
                    Spacer(minLength: 0)
                    if g.d == 0 {
                        Text("±0").font(.caption).foregroundStyle(.secondary)
                    } else {
                        GelukGetal(n: g.d, vet: true, lettertype: .caption)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 2)
    }

    private var uitleg: String {
        let was = i.was == 1 ? "1 punt" : "\(i.was) punten"
        let zonder = i.zonder == 1 ? "1 punt" : "\(i.zonder) punten"
        return "Voorspeld \(i.voorspeld.0)-\(i.voorspeld.1): \(was). Zonder de gelukstreffers was het \(i.anders.0)-\(i.anders.1) geworden (\(zonder))."
    }

    private func momentTekst(_ g: PouleData.GelukDoelpunt) -> String {
        let ploeg = g.voor == "h" ? i.m.home : i.m.away
        let soort = PouleData.gelukNaam[g.soort ?? "pen"] ?? ""
        if g.soort == "eigen" {
            return "\(soort) van \(g.wie.isEmpty ? "een speler" : g.wie), goed voor \(ploeg)"
        }
        return "\(soort) voor \(ploeg)" + (g.wie.isEmpty ? "" : " (\(g.wie))")
    }
}
