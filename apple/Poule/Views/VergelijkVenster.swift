import SwiftUI

/// Wie vergelijken we in welke ronde (`S.h2hA`, `S.h2hB` in de webapp).
struct VergelijkKeuze: Identifiable, Hashable {
    var id: String { "\(r)|\(a)|\(b ?? "")" }
    let r: Int
    let a: String
    let b: String?
}

/// Twee spelers naast elkaar: per wedstrijd van de ronde en over het seizoen (`vH2H`). Systeemvel, effen inhoud.
struct VergelijkVenster: View {
    @Environment(PouleData.self) private var data
    @Environment(\.dismiss) private var sluit
    @State private var r: Int
    @State private var a: String
    @State private var b: String?

    init(keuze: VergelijkKeuze) {
        _r = State(initialValue: keuze.r)
        _a = State(initialValue: keuze.a)
        _b = State(initialValue: keuze.b)
    }

    var body: some View {
        let tegen = (b.flatMap { $0 != a ? $0 : nil }) ?? data.standaardTegenstander(a)
        let seizoen = data.vergelijkSeizoen(a, tegen)
        PouleStapel {
            ScrollView {
                VStack(spacing: 14) {
                    Kaart {
                        HStack {
                            spelerKeuze($a, uitgezonderd: tegen, label: "Eerste speler")
                            Text("tegen").font(.subheadline).foregroundStyle(.secondary)
                            spelerKeuze(Binding(get: { tegen }, set: { b = $0 }), uitgezonderd: a, label: "Tweede speler")
                        }
                    }
                    RondeVergelijk(r: r, a: a, b: tegen)
                    SeizoenVergelijk(a: a, b: tegen, s: seizoen, huidig: r) { r = $0 }
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .pouleAchtergrond()
            .navigationTitle("Ronde \(r)")
            .navigationBarTitleDisplayMode(.inline)
            .animation(.snappy(duration: 0.25), value: r)
            .animation(.snappy(duration: 0.25), value: a)
            .animation(.snappy(duration: 0.25), value: tegen)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Vorige ronde", systemImage: "chevron.left") { stap(-1) }
                        .disabled(data.rondeNummers.first.map { r <= $0 } ?? true)
                    Button("Volgende ronde", systemImage: "chevron.right") { stap(1) }
                        .disabled(data.rondeNummers.last.map { r >= $0 } ?? true)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sluiten", systemImage: "xmark") { sluit() }
                }
            }
        }
    }

    private func stap(_ d: Int) {
        let rs = data.rondeNummers
        guard let i = rs.firstIndex(of: r), rs.indices.contains(i + d) else { return }
        r = rs[i + d]
    }

    private func spelerKeuze(_ s: Binding<String>, uitgezonderd: String, label: String) -> some View {
        Picker(label, selection: s) {
            ForEach(data.spelers.filter { $0 != uitgezonderd }, id: \.self) { p in
                Text(p == data.ik ? "Jij" : data.naam(p)).tag(p)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .frame(maxWidth: .infinity)
    }
}

private struct RondeVergelijk: View {
    @Environment(PouleData.self) private var data
    let r: Int
    let a: String
    let b: String

    var body: some View {
        let ms = data.wedstrijden(r)
        let getoond = ms.filter { Tijd.opSlot($0, nu: data.tik) }
        let pa = data.rondePunten(r, a), pb = data.rondePunten(r, b)
        Kaart {
            HStack {
                kant(a, pa, voor: pa > pb, rechts: false)
                VStack(spacing: 2) {
                    Text(data.rondeHeeftLive(r) ? "Ronde \(r) · live" : "Ronde \(r)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(metTeken(pa - pb))
                        .font(.cijfer(.title3))
                        .foregroundStyle(kleur(pa - pb))
                        .contentTransition(.numericText(value: Double(pa - pb)))
                }
                kant(b, pb, voor: pb > pa, rechts: true)
            }
        }
        if getoond.isEmpty {
            Kaart {
                Text("Deze ronde is nog niet begonnen. De voorspellingen zijn pas zichtbaar na de aftrap.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else {
            Kaart {
                ForEach(Array(getoond.enumerated()), id: \.element.id) { i, m in
                    VergelijkRegel(r: r, m: m, a: a, b: b)
                    if i < getoond.count - 1 { Divider() }
                }
                let nog = ms.count - getoond.count
                if nog > 0 {
                    Text(nog == 1 ? "1 wedstrijd nog niet begonnen" : "\(nog) wedstrijden nog niet begonnen")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                }
            }
        }
    }

    private func kant(_ p: String, _ pts: Int, voor: Bool, rechts: Bool) -> some View {
        VStack(alignment: rechts ? .trailing : .leading, spacing: 2) {
            Text(p == data.ik ? "Jij" : data.naam(p)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Text("\(pts)")
                .font(.cijfer(.title, weight: voor ? .bold : .regular))
                .contentTransition(.numericText(value: Double(pts)))
        }
        .frame(maxWidth: .infinity, alignment: rechts ? .trailing : .leading)
    }
}

private struct VergelijkRegel: View {
    @Environment(PouleData.self) private var data
    let r: Int
    let m: Wedstrijd
    let a: String
    let b: String

    var body: some View {
        let (mm, isLive) = data.metLive(r, m)
        let stand = parseScore(mm.result)
        let ua = data.punten(r, m, a), ub = data.punten(r, m, b)
        let d = (ua?.pts ?? 0) - (ub?.pts ?? 0)
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                if m.isWvdD { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.orange) }
                Text("\(m.home) – \(m.away)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if let stand {
                    Text("\(stand.0)-\(stand.1)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(isLive ? Color.red : Color.primary)
                } else {
                    Text("bezig").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                voorspelling(a, ua, isLive, rechts: false)
                Text(stand == nil ? "" : metTeken(d))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(kleur(d))
                    .frame(minWidth: 36)
                voorspelling(b, ub, isLive, rechts: true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func voorspelling(_ p: String, _ u: PouleKern.Uitkomst?, _ live: Bool, rechts: Bool) -> some View {
        let s = parseScore(data.voorspelling(r, p)?.scores[m.id])
        let tekst = s.map { "\($0.0)-\($0.1)" } ?? "–"
        return HStack(spacing: 6) {
            if rechts { PuntenBol(uitkomst: u, live: live) }
            Text(tekst).font(.subheadline.weight(.semibold).monospacedDigit())
            if !rechts { PuntenBol(uitkomst: u, live: live) }
        }
        .frame(maxWidth: .infinity, alignment: rechts ? .trailing : .leading)
    }
}

private struct SeizoenVergelijk: View {
    @Environment(PouleData.self) private var data
    let a: String
    let b: String
    let s: PouleData.VergelijkSeizoen
    let huidig: Int
    let kies: (Int) -> Void

    var body: some View {
        let na = a == data.ik ? "Jij" : data.naam(a)
        let nb = b == data.ik ? "Jij" : data.naam(b)
        Kaart {
            Text("Seizoen").font(.headline)
            Text("Rondes gewonnen").font(.caption).foregroundStyle(.secondary)
            HStack {
                cijfer(s.winA, na)
                cijfer(s.gelijk, "gelijk")
                cijfer(s.winB, nb)
            }
            Divider()
            HStack {
                Text("Punten dit seizoen").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text("\(s.totA) – \(s.totB)").font(.subheadline.weight(.semibold).monospacedDigit())
                Text(metTeken(s.totA - s.totB))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(kleur(s.totA - s.totB))
            }
            if !s.perRonde.isEmpty {
                ScrollView(.horizontal) {
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(Array(s.perRonde.enumerated()), id: \.offset) { _, x in
                            Button { kies(x.r) } label: {
                                VStack(spacing: 2) {
                                    Text(metTeken(x.d))
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(kleur(x.d))
                                    Text("R\(x.r)").font(.caption2).foregroundStyle(.secondary)
                                }
                                .frame(minWidth: 40)
                                .padding(.vertical, 6)
                                .background(x.r == huidig ? Color.poule.opacity(0.15) : Color.vlak,
                                            in: .rect(cornerRadius: KaartHoek.klein, style: .continuous))
                            }
                            .buttonStyle(RijKnopStijl(metVlak: x.r != huidig))
                            .accessibilityLabel("Ronde \(x.r): \(metTeken(x.d))")
                        }
                    }
                }
                .scrollIndicators(.hidden)
                Text("Verschil per ronde vanuit \(na).").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func cijfer(_ n: Int, _ onder: String) -> some View {
        VStack(spacing: 2) {
            Text("\(n)")
                .font(.cijfer(.title2))
                .contentTransition(.numericText(value: Double(n)))
            Text(onder).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private func kleur(_ d: Int) -> Color { d > 0 ? .green : (d < 0 ? .red : .secondary) }
